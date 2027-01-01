--[[ XLua 2.0 ]]
-- XP-Soar: one portrait screen, two pages of four numbers, the track in the thermal and the way to a
-- known point, over X-Plane's map or a plain page.
-- A touch on the screen turns the page; four knobs too: page, zoom, point and MacCready.
--
-- The flight loop reads the simulator and prepares one sample; the drawing only shows that
-- sample, so how often X-Plane draws never changes a value. A source that is missing, not a
-- number, or no longer read shows dashes, never an old figure.

require("XPLMDataAccess")
require("XPLMDisplay")
require("XPLMNavigation")
require("XPLMPanelGraphics")
require("XPLMPlanes")
require("XPLMPlugin")
require("XPLMProcessing")
require("XPLMUtilities")

local VERSION = "0.10" -- that of the file VERSION
local DEVICE = "xpsoar_display_1" -- the name in 3D/XPSoar.obj
local W, H = 480, 640
local BOX_H = H / 4
local STALE_S = 2.0 -- a sample older than this is not shown

local config = { power_bus = 0, power_min_volts = 10, refresh_hz = 5, start_page = 1,
    thermal_hz = 10, thermal_width_m = 600, thermal_seconds = 90, thermal_in_air = 1, test_pattern = 0, log_sample = 0,
    window = 0, map = 1, map_hz = 5, map_layers = 296, map_width_km = 50, map_track_up = 0, start_point = 1,
    own_vario = 0, gust_compensation = 0, polar_mass_kg = 0, polar_turn_ms = 0, mc = 1, size = 43 }
local sim = {} -- X-Plane's datarefs for the track, the map and our own vario, always there

-- Total energy, netto, speed to fly and MacCready are B21's, read and never written: his knob and
-- his polar rule. With own_vario = 1 they are XP-Soar's own instead, see follow_air.
local TE = { label = "TE", unit = "m/s", ref = "b21/total_energy_mps", own = "te", k = 1, fmt = "%+.1f" }
local AVG = { own = "avg", fmt = "%+.1f" } -- on the thermal page, only with own_vario = 1
local PAGES = {
    {
        { label = "IAS", unit = "km/h", ref = "sim/cockpit2/gauges/indicators/airspeed_kts_pilot", k = 1.852, fmt = "%.0f" },
        { label = "ALT", unit = "m", ref = "sim/cockpit2/gauges/indicators/altitude_ft_pilot", k = 0.3048, fmt = "%.0f" },
        { label = "VS", unit = "m/s", ref = "sim/flightmodel/position/vh_ind_fpm", k = 0.00508, fmt = "%+.1f" },
        { label = "GS", unit = "km/h", ref = "sim/cockpit2/gauges/indicators/ground_speed_kt", k = 1.852, fmt = "%.0f" },
    },
    {
        TE,
        { label = "NET", unit = "m/s", ref = "b21/netto_fpm", own = "netto", k = 0.00508, fmt = "%+.1f" },
        { label = "STF", unit = "km/h", ref = "b21/stf_kts", own = "stf", k = 1.852, fmt = "%.0f" },
        { label = "MC", unit = "m/s", ref = "b21/maccready_knob", own = "mc", int = true, fmt = "%.1f",
          units = "b21/units_vario", convert = "b21_maccready" },
    },
    { TE, thermal = true }, -- the track fills the rest
    { map = true },         -- its own screen, see draw_map
}

local device, loop, font_num, font_txt, bus_volts
local shown = {} -- the datarefs we register
local commands = {}
local page, logged_at = 1, -1e9
local sample = { t = -1e9, text = {} }
local color = {}

local function log(msg) print("[XP-Soar] " .. msg) end

-- The glider flown from one place to another, or put there: metres to the east and north, and how far it can
-- have flown in dt seconds.
local JUMP_MS = 150 -- faster than any glider
local function metres(lat0, lon0, lat, lon)
    local a = math.rad(lat)
    return ((lon - lon0 + 540) % 360 - 180) * (111412.88 * math.cos(a) - 93.5 * math.cos(3 * a)), -- over the date line too
        (lat - lat0) * (111132.95 - 559.85 * math.cos(2 * a))
end
local function reach(dt) return JUMP_MS * dt + 30 end

-----------------------------------------------------------------------------
-- XP-Soar's own total energy, netto, speed to fly and MacCready, for a glider without B21's
--
-- Total energy is the rate of height + TAS^2 / 2g, smoothed over a second; netto adds the glider's
-- still-air sink, from the polar in config.ini. The speed to fly is MacCready's, from a cubic fitted to the
-- polar from its least sink on (a tangent to a table's straight lines would jump from point to point), and
-- follows the netto more slowly, so that the pilot does not chase every gust.
--
-- Faster than the polar was measured the drag coefficient is taken to stay as it is at the last point, so the sink
-- grows as the cube of the speed. In the ASK 21 that is right within 0.2 m/s up to 230 km/h, 60 past its last point.
--
-- A gust along the flight changes the true airspeed at once and gives the glider nothing it can keep: total energy
-- jumps. With gust_compensation = 1 the speed is |V - W| instead, V the glider's velocity over the ground and W
-- X-Plane's wind, which has no gusts in it. In smooth air it is the true airspeed, in a steady wind too; V alone
-- would give a climb and a sink in every circle. The polar goes on with the true airspeed in both.
-----------------------------------------------------------------------------

local G, TE_TAU, STF_TAU = 9.80665, 1, 2
-- Beyond these the glider was moved, or given another speed or weather, not flown. The rate of energy says nothing of
-- that: in turbulence it goes over 100 m/s, from the airspeed alone, while the glider's own velocity hardly changes.
local MAX_GAP_S, MAX_CLIMB = 1, 60 -- s, m/s
local MAX_PULL = 20                -- m/s2, of the speed over the ground, and of the wind
local MAX_GUST = 40                -- m/s, between the true airspeed and |V - W|
local HELD_M = 1                  -- in a pause it does not move at all
local MC_STEP, MC_MAX = 0.5, 7.5
local own = { mc = 0 }            -- te, netto, slow, stf: nil while not known
local now = {}                    -- the readings of this sample; those of the one before are own.last
local polar                       -- km/h and m/s, level at sea level and polar_mass_kg; nil: none given

local function fit_cubic(from) -- least squares, u in m/s: a[1] + a[2] u + a[3] u^2 + a[4] u^3
    local m = {}
    for i = 1, 4 do
        m[i] = { 0, 0, 0, 0, 0 }
        for k = from, #polar do
            local u = polar[k][1] / 3.6
            for j = 1, 4 do m[i][j] = m[i][j] + u ^ (i + j - 2) end
            m[i][5] = m[i][5] + polar[k][2] * u ^ (i - 1)
        end
    end
    for c = 1, 4 do
        local best = c
        for r = c + 1, 4 do if math.abs(m[r][c]) > math.abs(m[best][c]) then best = r end end
        m[c], m[best] = m[best], m[c]
        for r = 1, 4 do
            local f = r ~= c and m[r][c] / m[c][c] or 0
            for j = 1, 5 do m[r][j] = m[r][j] - f * m[c][j] end
        end
    end
    return { m[1][5] / m[1][1], m[2][5] / m[2][2], m[3][5] / m[3][3], m[4][5] / m[4][4] }
end

local function read_polar(text) -- "80 0.86, 90 0.86, ...": speeds that grow, four from the least sink on
    polar = {}
    for v, s in text:gmatch("([%d.]+)%s+([%d.]+)") do polar[#polar + 1] = { tonumber(v), tonumber(s) } end
    local least, good = 1, config.polar_mass_kg > 0
    for i, p in ipairs(polar) do
        good = good and p[1] and p[2] and (i == 1 or p[1] > polar[i - 1][1])
        if good and p[2] <= polar[least][2] then least = i end
    end
    if not good or #polar - least < 3 then
        log("config.ini: polar not used, no NET and STF")
        polar = nil
        return
    end
    polar.cubic, polar.slow, polar.fast = fit_cubic(least), polar[least][1] / 3.6, polar[#polar][1] / 3.6
end

local function polar_sink(kmh, tas, bank, scale) -- m/s, down is positive
    local v, last, s = kmh / scale, polar[#polar][1], polar[#polar][2]
    if v <= polar[1][1] then s = polar[1][2] end
    if v > last then s = s * (v / last) ^ 3 end
    for i = 2, #polar do
        local a, b = polar[i - 1], polar[i]
        if v > a[1] and v <= b[1] then s = a[2] + (b[2] - a[2]) * (v - a[1]) / (b[1] - a[1]) end
    end
    local c = math.max(math.cos(math.rad(bank)), 0.26)
    return (s + config.polar_turn_ms * 90 / v * (1 / (c * c) - 1)) * scale * tas * 3.6 / kmh
end

local function set_stf() -- IAS in km/h, for the last netto; k: MacCready less netto, as the polar's own mass sees it
    if not (polar and own.slow) then own.stf = nil return end
    local a, low, high, k = polar.cubic, polar.slow, polar.fast, (own.mc - own.slow) / (own.scale * own.thin)
    for _ = 1, 24 do
        local u = (low + high) / 2
        if (2 * a[4] * u + a[3]) * u * u - a[1] < k then low = u else high = u end
    end
    own.stf = (low + high) / 2 * 3.6 * own.scale
end

local function change_mc(step) -- at once, in a pause too
    own.mc = math.max(0, math.min(MC_MAX, own.mc + step))
    set_stf()
end

local function forget_netto() own.netto, own.slow, own.stf = nil, nil, nil end

-- The average of total energy: the energy height gained in the last AVG_S seconds, over that time. It is always the
-- energy without the gusts, whatever gust_compensation says: a gust at either end would put it off by 1 m/s.
local AVG_S, AVG_LEAST_S = 30, 10          -- with less than the first behind it, all there is, from the second on
local PAST, PAST_STEP_S = 80, 0.5          -- points kept, and at least so far apart
local past = { n = 0, last = 0, t = {}, h = {} }
for i = 1, PAST do past.t[i], past.h[i] = 0, 0 end

local function forget_air()
    own.t, own.te, own.avg, past.n = nil, nil, nil, 0
    forget_netto()
end

local function follow_average(t, h)
    if past.n == 0 or t - past.t[past.last] >= PAST_STEP_S then
        past.last, past.n = past.last % PAST + 1, math.min(past.n + 1, PAST)
        past.t[past.last], past.h[past.last] = t, h
    end
    local i, from = past.last, t - AVG_S
    local t1, h1 = t, h                    -- the point after i
    for _ = 2, past.n do
        if past.t[i] <= from then break end
        t1, h1 = past.t[i], past.h[i]
        i = (i - 2) % PAST + 1
    end
    local t0, h0 = past.t[i], past.h[i]
    own.avg_whole = t0 <= from
    if own.avg_whole then t0, h0 = from, h0 + (h1 - h0) * (from - t0) / (t1 - t0) end
    own.avg = t - t0 >= AVG_LEAST_S and (h - h0) / (t - t0) or nil
end

local function read_air(a) -- energy: with the true airspeed; calm: without the gusts
    local vx, vy, vz = XPLMGetDataf(sim.vx), XPLMGetDataf(sim.vy), XPLMGetDataf(sim.vz)
    a.wx, a.wy, a.wz = XPLMGetDataf(sim.wind_x), XPLMGetDataf(sim.wind_y), XPLMGetDataf(sim.wind_z)
    a.t, a.lat, a.lon = XPLMGetDataf(sim.time), XPLMGetDatad(sim.lat), XPLMGetDatad(sim.lon)
    a.height, a.tas = XPLMGetDatad(sim.height), XPLMGetDataf(sim.tas)
    a.speed = math.sqrt(vx * vx + vy * vy + vz * vz)
    local calm = math.sqrt((vx - a.wx) ^ 2 + (vy - a.wy) ^ 2 + (vz - a.wz) ^ 2)
    a.gust = math.abs(a.tas - calm)
    a.energy, a.calm = a.height + a.tas * a.tas / (2 * G), a.height + calm * calm / (2 * G)
end

local function flown(a, b, dt) -- from one sample to the next; written so that a reading that is not a number fails
    local east, north = metres(a.lat, a.lon, b.lat, b.lon)
    return dt > 0 and dt <= MAX_GAP_S and math.abs(east) <= reach(dt) and math.abs(north) <= reach(dt)
        and math.abs(b.height - a.height) <= MAX_CLIMB * dt and math.abs(b.speed - a.speed) <= MAX_PULL * dt
        and math.abs(b.wx - a.wx) <= MAX_PULL * dt and math.abs(b.wy - a.wy) <= MAX_PULL * dt
        and math.abs(b.wz - a.wz) <= MAX_PULL * dt and a.gust <= MAX_GUST and b.gust <= MAX_GUST
end

local function follow_air()
    if config.own_vario == 0 then return end
    if XPLMGetDatai(sim.replay) ~= 0 then forget_air() return end
    read_air(now)
    if XPLMGetDatai(sim.paused) ~= 0 then -- the numbers stay, unless the glider is moved or given another speed
        if not own.held then own.held, own.held_lat, own.held_lon = now.energy, now.lat, now.lon end
        local east, north = metres(own.held_lat, own.held_lon, now.lat, now.lon)
        if math.max(math.abs(now.energy - own.held), math.abs(east), math.abs(north)) > HELD_M then forget_air() end
        return
    end
    own.held = nil
    if own.t and now.t == own.t then return end
    -- After a sample that fails, the next good one starts again. Each energy only ever follows itself, so that
    -- changing gust_compensation in flight is no climb.
    local last, dt = own.last, own.t and now.t - own.t
    if not (dt and flown(last, now, dt)) then forget_air() end
    local rate = own.t and (config.gust_compensation ~= 0 and now.calm - last.calm or now.energy - last.energy) / dt
    local tas = now.tas
    follow_average(now.t, now.calm)
    own.t, own.last, now = now.t, now, last or {}
    if not rate then return end
    own.te = (own.te or rate) + (own.te and 1 - math.exp(-dt / TE_TAU) or 0) * (rate - (own.te or rate))
    local kmh, mass, bank = XPLMGetDataf(sim.ias) * 1.852, XPLMGetDataf(sim.mass), XPLMGetDataf(sim.bank)
    if not (polar and kmh >= 20 and mass > 0 and bank == bank) then forget_netto() return end
    local scale = math.sqrt(mass / config.polar_mass_kg)
    local netto = rate + polar_sink(kmh, tas, bank, scale)
    if own.netto then -- one filter after the other, solved for any dt: the same speed to fly at any refresh rate
        local a, b, off = math.exp(-dt / TE_TAU), math.exp(-dt / STF_TAU), own.netto - netto
        own.slow = netto + b * (own.slow - netto) + TE_TAU / (STF_TAU - TE_TAU) * (b - a) * off
        own.netto = netto + a * off
    else
        own.netto, own.slow = netto, netto
    end
    own.scale, own.thin = scale, math.max(tas * 3.6 / kmh, 0.5)
    set_stf()
end

local folder -- this script's, with config.ini and places.lua
local function read_config()
    -- xLua's own script path is relative; the aircraft's is complete
    local acf = tostring(XPLMGetNthAircraftModel(0).outPath):gsub("\\", "/")
    local dir = acf:match("^(.*)/") or "."
    folder = dir .. "/plugins/xlua/scripts/XPSoar/"
    local f = io.open(folder .. "config.ini", "r")
    if not f then log("config.ini not found, using defaults") return end
    local curve = ""
    for line in f:lines() do
        local key, value = line:gsub(";.*", ""):match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
        if key == "polar" then curve = value
        elseif key and config[key] and tonumber(value) then config[key] = tonumber(value)
        elseif key then log("config.ini: not used: " .. key .. " = " .. value) end
    end
    f:close()
    own.mc = math.max(0, math.min(MC_MAX, config.mc))
    if own.mc ~= config.mc then log(string.format("config.ini: mc goes from 0 to %g, %.1f used", MC_MAX, own.mc)) end
    if config.own_vario ~= 0 then
        read_polar(curve)
        forget_netto() -- it was worked out with the polar before
    end
end

-----------------------------------------------------------------------------
-- Sample
-----------------------------------------------------------------------------

local volts_now = {}
local function volts()
    if not bus_volts then return 0 end
    XPLMGetDatavf(bus_volts, volts_now, config.power_bus, 1)
    return volts_now[1] or 0
end

-- A dataref that is there now, or nil. One left behind by a plugin that has gone answers 0, which
-- would pass for a reading, so it is checked each time and looked for again.
local refs = {}
local function find(name)
    local dr = refs[name]
    if not (dr and XPLMIsDataRefGood(dr)) then dr = XPLMFindDataRef(name) end
    refs[name] = dr
    return dr
end

local CONVERT = {
    -- B21's knob, 0 to 15, in m/s. Half a unit a step; in knots, whole knots above 5 and 9.9 at the end.
    b21_maccready = function(knob, units)
        if not units then return nil end
        if units == 1 then return knob / 2 end
        local kt = knob <= 10 and knob / 2 or knob <= 14 and knob - 5 or 9.9
        return kt * 0.514444
    end,
}

local function value_of(box)
    if box.own and config.own_vario ~= 0 then return own[box.own] end
    local dr = find(box.ref)
    if not dr then return nil end
    local v = box.int and XPLMGetDatai(dr) or not box.int and XPLMGetDataf(dr)
    if not box.convert then return v * box.k end
    local units = find(box.units)
    return CONVERT[box.convert](v, units and XPLMGetDatai(units))
end

local function good_value(box)
    local v = value_of(box)
    if v and v == v and math.abs(v) <= 1e6 then return v end
end

local function read_box(box)
    local v = good_value(box)
    if not v then return "---" end
    local text = string.format(box.fmt, v)
    if text == "-0" then text = "0" elseif text == "-0.0" then text = "+0.0" end
    return text
end

-----------------------------------------------------------------------------
-- The track in the thermal
--
-- One point a second, in a buffer made once. Metres to the east and north in the air mass: the wind's
-- drift is taken out, so circles in a thermal that goes with the wind lie on each other. Each piece has
-- the colour of the mean total energy while it was flown, whole for the first third of thermal_seconds
-- and then darker and darker until it is gone, so that old circles do not hide the last ones.
-----------------------------------------------------------------------------

local POINTS, POINT_S = 180, 1.0     -- also the longest thermal_seconds
local SHADES = 12                    -- steps from the whole colour to none
local MAP = H - BOX_H                -- the map's height; the glider is in its middle
local EDGES = { -1, 0, 1, 2, 3 }     -- m/s, between one colour and the next

local track = { n = 0, last = 0, x = {}, y = {}, t = {}, kind = {} } -- last: place of the newest point
local at = { x = 0, y = 0 }          -- the glider now, and what it was read from
local verts, vert_count = {}, 0
local glider = {}
local GLIDER = { 0, 24, 0, -20, -28, 4, 28, 4, -10, -17, 10, -17 } -- fuselage, wing, tail: px, nose up
for i = 1, POINTS do track.x[i], track.y[i], track.t[i], track.kind[i] = 0, 0, 0, 1 end
for i = 1, 2 * POINTS do verts[i] = { x = 0, y = 0, color = 0 } end
for i = 1, #GLIDER / 2 do glider[i] = { x = 0, y = 0 } end

local function climb_kind(te) -- its place in color.climb
    if not te then return #color.climb end
    local i = 1
    while EDGES[i] and te >= EDGES[i] do i = i + 1 end
    return i
end

local function shade(kind, age) -- nil: gone
    local left = (config.thermal_seconds - age) / config.thermal_seconds * 1.5 -- 1 at the end of the first third
    return color.climb[kind][math.max(1, SHADES + 1 - math.ceil(left * SHADES))]
end

local function mean_te() return at.te_n > 0 and at.te_sum / at.te_n or nil end

local function add_point()
    local te = mean_te()
    track.last = track.last % POINTS + 1
    track.n = math.min(track.n + 1, POINTS)
    track.x[track.last], track.y[track.last] = at.x, at.y
    track.t[track.last], track.kind[track.last] = at.t, climb_kind(te)
    if config.log_sample ~= 0 then
        log(string.format("point %.3f %.7f %.7f %.2f %.2f %s", at.t, at.lat, at.lon, at.x, at.y,
            te and string.format("%.3f", te) or "-"))
    end
    at.point_t, at.te_sum, at.te_n = at.t, 0, 0
end

local function finite(v) return v == v and math.abs(v) < math.huge end

local function follow_glider()
    if XPLMGetDatai(sim.replay) ~= 0 then return end
    if XPLMGetDatai(sim.on_ground) ~= 0 then track.n, at.t = 0, nil return end
    local t, lat, lon = XPLMGetDataf(sim.time), XPLMGetDatad(sim.lat), XPLMGetDatad(sim.lon)
    local height, wind_x, wind_z = XPLMGetDatad(sim.height), XPLMGetDataf(sim.wind_x), XPLMGetDataf(sim.wind_z)
    if not (finite(t) and finite(lat) and finite(lon) and finite(height) and finite(wind_x) and finite(wind_z)) then return end -- on from the last good place
    local east, north, dt = 0, 0, 0
    if at.t then
        dt = t - at.t
        east, north = metres(at.lat, at.lon, lat, lon)
        if dt < 0 or math.max(math.abs(north), math.abs(east), math.abs(height - at.height)) > reach(dt) then
            track.n, at.t = 0, nil
        end
    end
    if XPLMGetDatai(sim.paused) ~= 0 or at.t == t then return end
    local first = not at.t
    at.t, at.lat, at.lon, at.height = t, lat, lon, height
    if first then
        at.x, at.y, at.te_sum, at.te_n = 0, 0, 0, 0
        add_point()
        return
    end
    if config.thermal_in_air ~= 0 then -- X-Plane's z goes south
        east = east - wind_x * dt
        north = north + wind_z * dt
    end
    at.x, at.y = at.x + east, at.y + north
    local te = good_value(TE)
    if te then at.te_sum, at.te_n = at.te_sum + te, at.te_n + 1 end
    if t - at.point_t >= POINT_S then add_point() end
end

local function put_piece(x0, y0, x1, y1, c, scale)
    local a, b = verts[vert_count + 1], verts[vert_count + 2]
    a.x, a.y, a.color = W / 2 + (x0 - at.x) * scale, MAP / 2 + (y0 - at.y) * scale, c
    b.x, b.y, b.color = W / 2 + (x1 - at.x) * scale, MAP / 2 + (y1 - at.y) * scale, c
    vert_count = vert_count + 2
end

-- The picture of the track around the glider, north up, oldest first so that the newest is on top.
local function prepare_track()
    vert_count = 0
    if track.n == 0 then return end
    local scale = W / config.thermal_width_m
    local from = (track.last - track.n) % POINTS + 1
    for _ = 2, track.n do
        local to = from % POINTS + 1
        local c = shade(track.kind[to], at.t - track.t[to])
        if c then put_piece(track.x[from], track.y[from], track.x[to], track.y[to], c, scale) end
        from = to
    end
    if at.t > at.point_t then
        put_piece(track.x[from], track.y[from], at.x, at.y, color.climb[climb_kind(mean_te())][1], scale)
    end
end

-- cy: where it stands on the screen; up: the true heading that points up there
local function prepare_glider(cy, up)
    local a = math.rad(XPLMGetDataf(sim.heading) - up)
    local c, s = math.cos(a), math.sin(a)
    for i, v in ipairs(glider) do
        local x, y = GLIDER[2 * i - 1], GLIDER[2 * i]
        v.x, v.y = W / 2 + x * c + y * s, cy + y * c - x * s
    end
end

-----------------------------------------------------------------------------
-- The map page: the way to one known point
--
-- X-Plane draws the ground from GROUND_KM across up; closer in its relief is a few soft patches and the
-- page is plain. Lines, places and names are ours in both, put on the screen by their distance and
-- bearing from the glider, so they are there with X-Plane's map or without it.
-----------------------------------------------------------------------------

local WIDTHS_KM = { 5, 10, 20, 50, 100 }
local GROUND_KM = 20 -- never under 15: X-Plane 12.4.4 loads no new ground for a map closer than 14.8 km
local BAND = 120     -- the strip on top with the point's name, distance and bearing
local VIEW = H - BAND -- the map's height; the glider is in its middle
local NAME_PX = 26

local map -- X-Plane's map display
local map_info = { layers = 0, left = 0, top = VIEW, right = W, bottom = 0 }
local map_view = { datLat = 0, datLon = 0, centerX = W / 2, centerY = VIEW / 2, roseRadius = W / 2,
    mapRange = 1, orientation = 3, trueRotation = 0, terrainWarn = 0, terrainCaution = 0, acfAlt = 0,
    gearDown = 0, nearestRwyElev = 0, egpwsBrightness = 1, egpwsStyle = 0 }
local places -- places.lua: list, and goal, the one flown to; here each has x, y, name_x on the screen too

-- Metres and true bearing from one place to another, at sea level on the WGS84 ellipsoid: the straight
-- line through the earth, turned to the first place's east and north, and then bent to the earth's round.
local EARTH_A, EARTH_E2, EARTH_R = 6378137, 0.00669437999014, 6371000
local function way(lat1, lon1, lat2, lon2)
    local p, q, l = math.rad(lat1), math.rad(lat2), math.rad(lon2 - lon1)
    local n1 = EARTH_A / math.sqrt(1 - EARTH_E2 * math.sin(p) ^ 2)
    local n2 = EARTH_A / math.sqrt(1 - EARTH_E2 * math.sin(q) ^ 2)
    local out = n2 * math.cos(q) * math.cos(l) - n1 * math.cos(p) -- away from the earth's axis
    local east = n2 * math.cos(q) * math.sin(l)
    local up = (1 - EARTH_E2) * (n2 * math.sin(q) - n1 * math.sin(p)) -- along the axis
    local north = up * math.cos(p) - out * math.sin(p)
    local chord = math.sqrt(out * out + east * east + up * up)
    return 2 * EARTH_R * math.asin(math.min(1, chord / 2 / EARTH_R)), math.deg(math.atan2(east, north)) % 360
end

local function load_places()
    local f = assert(io.open(folder .. "places.lua", "r"), "not found: " .. folder .. "places.lua")
    local text = f:read("*a")
    f:close()
    return assert(loadstring(text, "=places.lua"))()({ root = XPLMGetSystemPath(), way = way, log = log, start = function() return config.start_point end })
end

-- Names must not run into each other, nor over a cross: one that finds no room is not shown.
local taken, taken_count = {}, 0 -- rectangles in use
local function take(x0, y0, x1, y1)
    taken_count = taken_count + 1
    local r = taken[taken_count] or {}
    taken[taken_count], r[1], r[2], r[3], r[4] = r, x0, y0, x1, y1
end

local function take_free(x0, y0, x1, y1)
    for i = 1, taken_count do
        local r = taken[i]
        if x0 < r[3] and x1 > r[1] and y0 < r[4] and y1 > r[2] then return false end
    end
    take(x0, y0, x1, y1)
    return true
end

local function place_name(p) -- to the right of its cross, or else to the left
    p.name_x = nil
    if p.name == "" or not (p.x > 0 and p.x < W and p.y > 0 and p.y < VIEW - 28) then return end
    p.wide = p.wide or XPLMFontMeasureString(font_txt, NAME_PX, p.name)
    local right, left = p.x + 12, p.x - 12 - p.wide
    if right + p.wide < W and take_free(right, p.y, right + p.wide, p.y + 28) then p.name_x = right
    elseif left > 0 and take_free(left, p.y, left + p.wide, p.y + 28) then p.name_x = left end
end

local function show_way() -- in figures, or dashes
    local p = places.goal
    sample.name, sample.km, sample.deg = p and p.name or "---", "---", "---"
    if not (p and p.m == p.m and p.deg == p.deg) then return end
    sample.km = string.format(p.m < 99950 and "%.1f" or "%.0f", p.m / 1000)
    if p.m >= 50 then -- right over it there is no bearing to fly
        local deg = math.floor(p.deg + 0.5) % 360
        sample.deg = string.format("%03d", deg == 0 and 360 or deg)
    end
end

local function prepare_map()
    local lat, lon = XPLMGetDatad(sim.lat), XPLMGetDatad(sim.lon)
    local up = config.map_track_up ~= 0 and XPLMGetDataf(sim.track) or 0
    map_info.layers = config.map_layers
    map_view.datLat, map_view.datLon, map_view.trueRotation = lat, lon, up
    map_view.mapRange = config.map_width_km / 2 / 1.852
    map_view.acfAlt = XPLMGetDatad(sim.height) / 0.3048
    for _, p in ipairs(places.list) do
        local px, a = p.m * W / (config.map_width_km * 1000), math.rad(p.deg - up)
        p.x, p.y = W / 2 + px * math.sin(a), VIEW / 2 + px * math.cos(a)
    end
    show_way()
    taken_count = 0
    take(W / 2 - 30, VIEW / 2 - 30, W / 2 + 30, VIEW / 2 + 30) -- the glider
    take(0, 0, 124, 60)                                        -- the scale
    take(W - 74, VIEW - 48, W, VIEW)                           -- N or TRK
    for _, p in ipairs(places.list) do take(p.x - 8, p.y - 8, p.x + 8, p.y + 8) end
    if places.goal then place_name(places.goal) end
    for _, p in ipairs(places.list) do
        if p ~= places.goal then place_name(p) end
    end
    prepare_glider(VIEW / 2, up)
end

-- For the tests: the view, and each place as X-Plane's map would put it and as we do.
local function log_map()
    if not map then return end
    log(string.format("map %.7f %.7f width %g up %.3f north %.3f px/m %.6f layers %d", map_view.datLat,
        map_view.datLon, config.map_width_km, map_view.trueRotation,
        XPLMMapDisplayGetNorthHeading(map, map_info, map_view, map_view.centerX, map_view.centerY),
        XPLMMapDisplayScaleMeter(map, map_info, map_view, map_view.centerX, map_view.centerY), map_info.layers))
    for _, p in ipairs(places.list) do
        local ok, at_px = XPLMMapDisplayProject(map, map_info, map_view, p.lat, p.lon)
        log(string.format("at %.7f %.7f %s %.3f %.3f %s", p.lat, p.lon,
            ok == 1 and string.format("%.3f %.3f", at_px.outX, at_px.outY) or "nan nan", p.x, p.y, p.name))
    end
    local p = places.goal
    log(string.format("to %s | %s | %s | %s", sample.name, sample.km, sample.deg,
        p and string.format("%.2f m %.5f deg", p.m, p.deg) or "-"))
end

-- A new flight flies to the nearest place again; put near a cloud by XP-Gliding, which X-Plane tells the same way, it is the
-- same flight: its command, if there is one, tells, as X-Plane sends the message from inside it, in the same cycle.
local moved_at, placed_at, near_cloud -- the first two: X-Plane's cycles
local function was_placed(_, phase)
    if phase == XPLMCommandPhase.xplm_CommandBegin then placed_at = XPLMGetCycleNumber() end
    return true
end
local function follow_moved()
    if not moved_at then return end
    if moved_at ~= placed_at then places.moved() end
    moved_at = nil
end

local function tick()
    follow_moved()
    follow_air()
    follow_glider()
    -- X-Plane is given no corner that is not a number: without one of these neither the map nor the track is drawn
    sample.lost = not (finite(XPLMGetDatad(sim.lat)) and finite(XPLMGetDatad(sim.lon)) and finite(XPLMGetDatad(sim.height))
        and finite(XPLMGetDataf(sim.heading)) and finite(XPLMGetDataf(sim.track)))
    if PAGES[page].thermal then prepare_track() prepare_glider(MAP / 2, 0) end
    places.follow(XPLMGetDatad(sim.lat), XPLMGetDatad(sim.lon)) -- on every page: the nearest is that of where the flight began
    if PAGES[page].map then prepare_map() end
    for i, box in ipairs(PAGES[page]) do sample.text[i] = read_box(box) end
    sample.avg = PAGES[page].thermal and config.own_vario ~= 0 and read_box(AVG) or nil
    sample.t = XPLMGetElapsedTime()
    if config.log_sample ~= 0 and sample.t - logged_at >= 1 then
        logged_at = sample.t
        log("page " .. page .. ": " .. table.concat(sample.text, " | ", 1, #PAGES[page])
            .. (sample.avg and " | AVG " .. sample.avg or ""))
        if PAGES[page].map then log_map() end
    end
    if device then XPLMAvionicsNeedsDrawing(device) end
    if places.busy then return -1 end -- X-Plane's airfields, a little each frame
    return 1 / (PAGES[page].thermal and config.thermal_hz or PAGES[page].map and config.map_hz
        or config.refresh_hz)
end

local function turn_page(step)
    page = (page - 1 + step) % #PAGES + 1
    tick()
end

-- The same screen in a window over the view, see-through where the screen is black.
local function show_window(on)
    if on then -- whole and clear of the left edge; the pilot can move it from there
        local b = XPLMGetScreenBoundsGlobal()
        XPLMSetAvionicsGeometry(device, b.outLeft + 240, b.outBottom + 40 + H, b.outLeft + 240 + W, b.outBottom + 40)
    end
    XPLMSetAvionicsPopupVisible(device, on)
end

local function next_width()
    local i = 1
    while WIDTHS_KM[i] and WIDTHS_KM[i] <= config.map_width_km do i = i + 1 end
    config.map_width_km = WIDTHS_KM[i] or WIDTHS_KM[1]
    tick()
end

-- The knob's: from the closest to the widest, and there it stops.
local function wider()
    if config.map_width_km < WIDTHS_KM[#WIDTHS_KM] then next_width() end
end
local function closer()
    local i = #WIDTHS_KM
    while i > 1 and WIDTHS_KM[i] >= config.map_width_km do i = i - 1 end
    config.map_width_km = WIDTHS_KM[i]
    tick()
end

-- The sizes of the unit in 3D/XPSoar.obj, which shows the one the dataref xpsoar/size names. The screen has the
-- same pixels in all.
local SIZES = { [43] = 54, [54] = 65, [65] = 43 } -- and the next one
local function read_size() return SIZES[config.size] and config.size or 43 end

-- The knobs' places for 3D/XPSoar.obj: 0 to 11, 30 degrees each, clockwise. MC's is -1, no knob there, where the
-- aircraft's own instruments set the MacCready.
local knobs = { page = 0, zoom = 0, point = 0, mc = 0 }
local KNOBS = {
    knob_page = function() return knobs.page end,
    knob_zoom = function() return knobs.zoom end,
    knob_point = function() return knobs.point end,
    knob_mc = function() return config.own_vario ~= 0 and knobs.mc or -1 end,
}

local COMMANDS = { -- name, what it does, the function; and the knob it turns, and which way
    { "page_next", "next page", function() turn_page(1) end, "page", 1 },
    { "page_prev", "page before", function() turn_page(-1) end, "page", -1 },
    { "window", "window over the view, on or off", function() show_window(not XPLMIsAvionicsPopupVisible(device)) end },
    { "size_next", "next size of the unit", function() config.size = SIZES[read_size()] end },
    { "map_range", "map: next width", next_width },
    { "map_closer", "map: closer, to 5 km", closer, "zoom", 1 },
    { "map_wider", "map: wider, to 100 km", wider, "zoom", -1 },
    { "map_north_track", "map: north up or track up", function()
        config.map_track_up = config.map_track_up == 0 and 1 or 0
        tick()
    end },
    { "point_next", "map: fly to the next point", function() places.choose(1) tick() end, "point", 1 },
    { "point_prev", "map: fly to the point before", function() places.choose(-1) tick() end, "point", -1 },
    { "mc_up", "MacCready up, with own_vario = 1", function() change_mc(MC_STEP) tick() end, "mc", 1 },
    { "mc_down", "MacCready down, with own_vario = 1", function() change_mc(-MC_STEP) tick() end, "mc", -1 },
    { "gust_compensation", "gust compensation on or off, with own_vario = 1", function()
        config.gust_compensation = config.gust_compensation == 0 and 1 or 0
        tick()
    end },
    { "read_config", "read config.ini again", function() read_config() places.read() tick() end },
}

-----------------------------------------------------------------------------
-- Screen: x to the right and y up, from the lower left corner
-----------------------------------------------------------------------------

local LEFT, CENTER, RIGHT

local quad, pair = { {}, {}, {}, {} }, { {}, {} } -- used again for every shape

local function fill(x0, y0, x1, y1, c)
    quad[1].x, quad[1].y, quad[2].x, quad[2].y = x0, y0, x0, y1
    quad[3].x, quad[3].y, quad[4].x, quad[4].y = x1, y1, x1, y0
    XPLMPolygon(c, quad, 4)
end

local function line(x0, y0, x1, y1, width, c)
    pair[1].x, pair[1].y, pair[2].x, pair[2].y = x0, y0, x1, y1
    XPLMLinesWithWidth(c, width, pair, 2)
end

local function draw_pattern()
    for i = 0, W, 40 do line(i, 0, i, H, i % 160 == 0 and 3 or 1, color.dim) end
    for i = 0, H, 40 do line(0, i, W, i, i % 160 == 0 and 3 or 1, color.dim) end
    local m = 2
    line(0, m, W, m, 4, color.text) line(0, H - m, W, H - m, 4, color.text)
    line(m, 0, m, H, 4, color.text) line(W - m, 0, W - m, H, 4, color.text)
    XPLMFontDrawString(font_txt, color.text, 40, 14, H - 48, "TOP L", LEFT)
    XPLMFontDrawString(font_txt, color.text, 40, W - 14, H - 48, "TOP R", RIGHT)
    XPLMFontDrawString(font_txt, color.text, 40, W / 2, H / 2 + 10, "480 x 640", CENTER)
    XPLMFontDrawString(font_txt, color.text, 40, W / 2, 20, "BOTTOM", CENTER)
end

local function draw_glider()
    XPLMLinesWithWidth(color.back, 11, glider, #glider) -- a dark edge, to stand out
    XPLMLinesWithWidth(color.text, 6, glider, #glider)
end

local function label(x, y, size, text, just, font, c) -- readable on any ground
    font = font or font_txt
    for dx = -2, 2, 2 do
        for dy = -2, 2, 2 do
            if dx ~= 0 or dy ~= 0 then XPLMFontDrawString(font, color.back, size, x + dx, y + dy, text, just) end
        end
    end
    XPLMFontDrawString(font, c or color.text, size, x, y, text, just)
end

local function draw_track()
    if vert_count > 0 then
        XPLMSetLineCap(XPLMLineCap_t.xplm_LineCapRound)
        XPLMLinescWithWidth(10, verts, vert_count)
        XPLMSetLineCap(XPLMLineCap_t.xplm_LineCapButt)
    end
    draw_glider()
    if sample.avg then -- upper left; blue until there are AVG_S seconds behind it
        label(16, MAP - 62, 38, "AVG", LEFT, font_txt, color.label)
        label(100, MAP - 62, 60, sample.avg, LEFT, font_num, own.avg_whole and color.text or color.label)
    end
    -- scale, lower left
    local m = config.thermal_width_m >= 1000 and 200 or 100
    local px = m * W / config.thermal_width_m
    line(16, 14, 16 + px, 14, 4, color.text)
    line(16, 8, 16, 24, 4, color.text)
    line(16 + px, 8, 16 + px, 24, 4, color.text)
    XPLMFontDrawString(font_txt, color.label, 32, 16, 32, m == 200 and "200 m" or "100 m", LEFT)
    -- north, upper right
    XPLMFontDrawString(font_txt, color.label, 38, W - 16, MAP - 46, "N", RIGHT)
    line(W - 28, MAP - 88, W - 28, MAP - 56, 4, color.label)
    line(W - 38, MAP - 68, W - 28, MAP - 56, 4, color.label)
    line(W - 18, MAP - 68, W - 28, MAP - 56, 4, color.label)
    -- colours, lower right, with the first and the last edge in m/s
    for i = 1, #EDGES + 1 do fill(W - 30, 10 + (i - 1) * 24, W - 14, 34 + (i - 1) * 24, color.climb[i][1]) end
    XPLMFontDrawString(font_txt, color.label, 32, W - 38, 23, "-1", RIGHT)
    XPLMFontDrawString(font_txt, color.label, 32, W - 38, 119, "+3", RIGHT)
end

local function draw_cross(x, y, r, c)
    line(x - r - 1, y, x + r + 1, y, 5, color.back) line(x, y - r - 1, x, y + r + 1, 5, color.back)
    line(x - r, y, x + r, y, 2, c) line(x, y - r, x, y + r, 2, c)
end

local function draw_map()
    local ground = map and config.map_width_km >= GROUND_KM
    if ground then XPLMMapDisplayDrawIn(map, map_info, map_view) end
    for _, p in ipairs(places.list) do
        if p ~= places.goal and p.x > 0 and p.x < W and p.y > 0 and p.y < VIEW then draw_cross(p.x, p.y, 8, color.text) end
    end
    local to = places.goal
    if to and to.x == to.x then -- from the glider to the point, or off the screen towards it
        local x, y = to.x - W / 2, to.y - VIEW / 2
        local k = math.min(1, 1000 / math.max(1, math.sqrt(x * x + y * y)))
        x, y = W / 2 + x * k, VIEW / 2 + y * k
        line(W / 2, VIEW / 2, x, y, 8, color.back)
        line(W / 2, VIEW / 2, x, y, 4, color.point)
        if k == 1 then draw_cross(x, y, 13, color.point) end
    end
    for _, p in ipairs(places.list) do
        if p.name_x then label(p.name_x, p.y + 6, NAME_PX, p.name, LEFT) end
    end
    draw_glider()
    if ground and XPLMMapDisplayScaleMeter(map, map_info, map_view, map_view.centerX, map_view.centerY) <= 0 then
        label(W / 2, VIEW / 4, 32, "map loading", CENTER)
    end
    -- scale, lower left: a fifth of the width
    line(15, 14, 17 + W / 5, 14, 8, color.back)
    line(16, 14, 16 + W / 5, 14, 4, color.text)
    label(16, 26, 32, string.format("%g km", config.map_width_km / 5), LEFT)
    label(W - 16, VIEW - 40, 32, config.map_track_up ~= 0 and "TRK" or "N", RIGHT)
end

local function draw_way(fresh)
    fill(0, VIEW, W, H, color.back)
    line(0, VIEW, W, VIEW, 2, color.dim)
    XPLMFontDrawString(font_txt, color.label, 38, 16, H - 42, sample.name or "---", LEFT)
    XPLMFontDrawString(font_num, color.text, 72, 212, VIEW + 16, fresh and sample.km or "---", RIGHT)
    XPLMFontDrawString(font_txt, color.label, 38, 222, VIEW + 16, "km", LEFT)
    XPLMFontDrawString(font_num, color.text, 72, W - 60, VIEW + 16, fresh and sample.deg or "---", RIGHT)
    XPLMFontDrawString(font_txt, color.label, 38, W - 54, VIEW + 16, "\194\176T", LEFT) -- degrees, true
end

local function draw()
    fill(0, 0, W, H, color.back)
    if config.test_pattern ~= 0 then draw_pattern() return end
    local fresh = XPLMGetElapsedTime() - sample.t < STALE_S
    local boxes = PAGES[page]
    if boxes.map then
        if fresh and not sample.lost then draw_map() end
        draw_way(fresh)
        return
    end
    if boxes.thermal then
        if fresh and not sample.lost then draw_track() end
        fill(0, MAP, W, H, color.back)
        line(0, MAP, W, MAP, 2, color.dim)
    end
    for i, box in ipairs(boxes) do
        local y = H - i * BOX_H
        if i > 1 then line(0, y + BOX_H, W, y + BOX_H, 2, color.dim) end
        XPLMFontDrawString(font_txt, color.label, 38, 16, y + BOX_H - 46,
            box == TE and config.own_vario ~= 0 and config.gust_compensation ~= 0 and "TE GC" or box.label, LEFT)
        XPLMFontDrawString(font_txt, color.label, 32, 16, y + 22, box.unit, LEFT)
        XPLMFontDrawString(font_num, color.text, 132, W - 18, y + 32, fresh and sample.text[i] or "---", RIGHT)
    end
end

local function brightness(rheo, ambient)
    if volts() < config.power_min_volts then return 0 end
    return math.max(0.02, math.min(1, ambient))
end

-----------------------------------------------------------------------------
-- Life of the plugin: everything made in Enable is undone in Disable
-----------------------------------------------------------------------------

local function add_font(file, chars)
    local font = XPLMCreateFont(XPLMCharSet_t[chars])
    if not XPLMFontAddFace(font, "Resources/fonts/" .. file) then log("font not loaded: " .. file) end
    return font
end

function XPluginStart()
    read_config()
    places = load_places()
    if PAGES[config.start_page] then page = config.start_page end
    LEFT = XPLMJustification_t.xplm_JustLeft
    CENTER = XPLMJustification_t.xplm_JustCenter
    RIGHT = XPLMJustification_t.xplm_JustRight
    color.back = XPLMMakeColor(0, 0, 0, 1)
    color.text = XPLMMakeColor(1, 1, 1, 1)
    color.label = XPLMMakeColor(0.45, 0.80, 1, 1)
    color.dim = XPLMMakeColor(0.35, 0.38, 0.42, 1)
    color.point = XPLMMakeColor(1, 0.1, 0.6, 1)
    color.climb = { { 0.20, 0.35, 1.00 }, { 0.35, 0.75, 1.00 }, { 0.90, 0.90, 0.90 }, { 1.00, 0.88, 0.15 },
        { 1.00, 0.52, 0.05 }, { 1.00, 0.15, 0.12 }, { 0.5, 0.5, 0.5 } } -- the last: no total energy to read
    for i, c in ipairs(color.climb) do -- darker, not see-through, which would show where the pieces overlap
        local dark = {}
        for k = 1, SHADES do
            local f = (SHADES + 1 - k) / SHADES
            dark[k] = XPLMMakeColor(c[1] * f, c[2] * f, c[3] * f, 1)
        end
        color.climb[i] = dark
    end
    bus_volts = XPLMFindDataRef("sim/cockpit2/electrical/bus_volts")
    local position = "sim/flightmodel/position/"
    sim.lat, sim.lon = XPLMFindDataRef(position .. "latitude"), XPLMFindDataRef(position .. "longitude")
    sim.track = XPLMFindDataRef(position .. "hpath")
    sim.height, sim.heading = XPLMFindDataRef(position .. "elevation"), XPLMFindDataRef(position .. "psi")
    sim.tas, sim.ias = XPLMFindDataRef(position .. "true_airspeed"), XPLMFindDataRef(position .. "indicated_airspeed")
    sim.bank, sim.mass = XPLMFindDataRef(position .. "phi"), XPLMFindDataRef("sim/flightmodel/weight/m_total")
    sim.vx, sim.vy = XPLMFindDataRef(position .. "local_vx"), XPLMFindDataRef(position .. "local_vy")
    sim.vz = XPLMFindDataRef(position .. "local_vz")
    sim.time = XPLMFindDataRef("sim/time/total_flight_time_sec")
    sim.paused, sim.replay = XPLMFindDataRef("sim/time/paused"), XPLMFindDataRef("sim/time/is_in_replay")
    sim.on_ground = XPLMFindDataRef("sim/flightmodel/failures/onground_any")
    sim.wind_x = XPLMFindDataRef("sim/weather/aircraft/wind_now_x_msc")
    sim.wind_y = XPLMFindDataRef("sim/weather/aircraft/wind_now_y_msc")
    sim.wind_z = XPLMFindDataRef("sim/weather/aircraft/wind_now_z_msc")
    for _, c in ipairs(COMMANDS) do
        commands[c[1]] = {
            ref = XPLMCreateCommand("xpsoar/" .. c[1], "XP-Soar: " .. c[2]),
            handler = function(_, phase)
                if phase == XPLMCommandPhase.xplm_CommandBegin then
                    c[3]()
                    if c[4] then knobs[c[4]] = (knobs[c[4]] + c[5]) % 12 end
                end
                return true
            end,
        }
    end
    font_num = add_font("Roboto-Bold.ttf", "xplm_CharSetASCII")
    font_txt = add_font("Roboto-Regular.ttf", "xplm_CharSetUnicode")
    return true
end

function XPluginStop()
    if font_num then XPLMDestroyFont(font_num) end
    if font_txt then XPLMDestroyFont(font_txt) end
    font_num, font_txt = nil, nil
end

local function show_number(name, read) -- a whole number for the .obj, as xpsoar/<name>
    shown[#shown + 1] = XPLMRegisterDataAccessor("xpsoar/" .. name, XPLMDataTypeID.xplmType_Int, false, read, nil,
        nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil) -- xLua wants every one of them
end

function XPluginEnable()
    show_number("size", read_size)
    for name, read in pairs(KNOBS) do show_number(name, read) end
    if config.map ~= 0 then map = XPLMCreateMapDisplay({ pilotIndex = 0 }) end
    device = XPLMCreateAvionicsEx({
        screenWidth = W, screenHeight = H, bezelWidth = W, bezelHeight = H,
        screenOffsetX = 0, screenOffsetY = 0, drawOnDemand = true,
        drawCallback = draw, brightnessCallback = brightness,
        deviceID = DEVICE, deviceName = "XP-Soar",
        contentType = XPLMWindowContentType.xplm_WindowContentTypePanelGraphics,
    })
    show_window(config.window ~= 0)
    loop = XPLMCreateFlightLoop({
        phase = XPLMFlightLoopPhaseType.xplm_FlightLoop_Phase_AfterFlightModel, callbackFunc = tick,
    })
    XPLMScheduleFlightLoop(loop, -1, true)
    near_cloud = XPLMFindCommand("xp_gliding/airstart/near_cloud")
    if near_cloud then XPLMRegisterCommandHandler(near_cloud, was_placed, true, 0) end
    for _, c in pairs(commands) do XPLMRegisterCommandHandler(c.ref, c.handler, true, 0) end
    log("version " .. VERSION .. " enabled")
    return true
end

function XPluginDisable()
    for _, c in pairs(commands) do XPLMUnregisterCommandHandler(c.ref, c.handler, true, 0) end
    if near_cloud then XPLMUnregisterCommandHandler(near_cloud, was_placed, true, 0) near_cloud = nil end
    if loop then XPLMDestroyFlightLoop(loop) loop = nil end
    if device then XPLMDestroyAvionics(device) device = nil end -- first the screen that draws the map
    if map then XPLMDestroyMapDisplay(map) map = nil end
    for i = #shown, 1, -1 do XPLMUnregisterDataAccessor(shown[i]) shown[i] = nil end
    log("disabled")
end

function XPluginReceiveMessage(_, message, about)
    if message == XPLM_MSG_AIRPORT_LOADED or message == XPLM_MSG_PLANE_LOADED and about == 0 then moved_at = XPLMGetCycleNumber() end
end
