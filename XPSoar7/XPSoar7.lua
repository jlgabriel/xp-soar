--[[ XLua 2.0 ]]
-- XP-Soar 7: the 7 inch XP-Soar, for flying a task. The map is always there; under it six figures that PAGE
-- changes: task, final glide, thermal, air. Two more pages are lists: the route and the tasks to load.
--
-- The task, its progress and the final glide: XP-Soar's own (nav.lua), or XP-Gliding's, with no window of its own open
-- (link.lua). Both give the same names, so the rest seldom asks which (`link.theirs`); `link` is the one in use. With own_tasks = 1
-- that is its own until the pilot chooses a task in XP-Gliding (both.lua); with 2 always its own, with 0 always XP-Gliding's: then,
-- and with no XP-Gliding, the map, the thermal's track, the vario and the way to a known point go on.
--
-- The flight loop reads the simulator and prepares what is shown; the drawing only shows it. What is missing, not a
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
local DEVICE = "xpsoar7_display_1" -- the name in 3D/XPSoar7.obj
local STALE_S = 2.0 -- a sample older than this is not shown

local config = { power_bus = 0, power_min_volts = 10, refresh_hz = 5, thermal_hz = 10, start_page = 1, window = 0,
    aviation_units = 0, speed_in_knots = -1, auto_thermal = 1, thermal_width_km = 1, thermal_seconds = 90,
    map = 1, map_layers = 296, map_width_km = 20, map_track_up = 0, track_by_height = 0, start_point = 1,
    own_tasks = 1, own_vario = 0, gust_compensation = 0, polar_mass_kg = 0, polar_turn_ms = 0, mc = 1, log_sample = 0 }
local sim = {}   -- X-Plane's datarefs, always there
local view = {}  -- what is shown now, made by tick() and read by screen.lua
local air, link, track, places, screen, window -- the other files, loaded in XPluginStart
local folder, polar_line = nil, ""

local function log(msg) print("[XP-Soar 7] " .. msg) end

-- The glider flown from one place to another, or put there: metres to the east and north, and how far it can
-- have flown in dt seconds.
local JUMP_MS = 150 -- faster than any glider
local function metres(lat0, lon0, lat, lon)
    local a = math.rad(lat)
    return ((lon - lon0 + 540) % 360 - 180) * (111412.88 * math.cos(a) - 93.5 * math.cos(3 * a)), -- over the date line too
        (lat - lat0) * (111132.95 - 559.85 * math.cos(2 * a))
end
local function reach(dt) return JUMP_MS * dt + 30 end

local function clamp(v, low, high) return math.max(low, math.min(high, v)) end

-- A dataref that is there now, or nil. One left behind by a plugin that has gone answers 0, which
-- would pass for a reading, so it is checked each time and looked for again.
local refs = {}
local function find(name)
    local dr = refs[name]
    if not (dr and XPLMIsDataRefGood(dr)) then dr = XPLMFindDataRef(name) end
    refs[name] = dr
    return dr
end

local function number(v) if v and v == v and math.abs(v) <= 1e6 then return v end end

-----------------------------------------------------------------------------
-- The vario: B21's, read and never written, or with own_vario = 1 XP-Soar's own (air.lua). m/s, IAS in km/h
-----------------------------------------------------------------------------

local function b21_maccready() -- its knob, 0 to 15: half a unit a step; in knots, whole knots above 5 and 9.9 at the end
    local dr, units = find("b21/maccready_knob"), find("b21/units_vario")
    if not (dr and units) then return nil end
    local knob = XPLMGetDatai(dr)
    if XPLMGetDatai(units) == 1 then return knob / 2 end
    return (knob <= 10 and knob / 2 or knob <= 14 and knob - 5 or 9.9) * 0.514444
end

local B21 = { te = { "b21/total_energy_mps", 1 }, netto = { "b21/netto_fpm", 0.00508 }, stf = { "b21/stf_kts", 1.852 } }
local function vario(what)
    if config.own_vario ~= 0 then return number(air.own[what]) end
    if what == "mc" then return number(b21_maccready()) end
    local from = B21[what]
    local dr = from and find(from[1])
    return dr and number(XPLMGetDataf(dr) * from[2])
end

-----------------------------------------------------------------------------
-- Circling, as XP-Gliding tells it: banked and turning. After AUTO_IN_S one way the thermal page comes by itself, and
-- after AUTO_OUT_S straight the page before it, unless the pilot chose one meanwhile.
-----------------------------------------------------------------------------

local MIN_BANK, MIN_RATE, AUTO_IN_S, AUTO_OUT_S = 15, 5, 15, 20
local turn = { way = 0, rate = 0 }
local page, back = 1, nil
local TASK, GLIDE, THERMAL, AIR, ROUTE, TASKS = 1, 2, 3, 4, 5, 6
local FIGURE_PAGES, PAGES = 4, 6

local list_wanted -- the tasks folder to be read: { run, rev } as they were when it was asked for, and when; nil once it came
local function want_list() list_wanted = {} end

local width = { cruise = 20, thermal = 1 } -- km across the screen
local WIDTHS = { cruise = { 5, 10, 20, 50, 100 }, thermal = { 0.6, 1, 2 } }
local function near_view() return page == THERMAL end

local function show_page(p)
    if p == THERMAL and page ~= THERMAL then width.thermal = config.thermal_width_km end -- close again at each entry
    if p == TASKS and page ~= TASKS then view.cursor = nil want_list() end
    page, view.armed = p, nil
end

local function follow_turn()
    local t, psi, bank = XPLMGetDataf(sim.time), XPLMGetDataf(sim.heading), XPLMGetDataf(sim.bank)
    if not (number(t) and number(psi) and number(bank)) then return end -- one lost: on from the last good one
    local dt = turn.t and t - turn.t
    if not dt or dt < 0 or dt > 2 then
        turn.t, turn.psi, turn.rate, turn.way, turn.since, turn.straight = t, psi, 0, 0, nil, nil
        return
    end
    if dt == 0 then return end
    local step = (psi - turn.psi + 180) % 360 - 180
    turn.t, turn.psi = t, psi
    turn.rate = turn.rate + math.min(dt / 2, 1) * (step / dt - turn.rate)
    local way = math.abs(bank) >= MIN_BANK and math.abs(turn.rate) >= MIN_RATE and (turn.rate > 0 and 1 or -1) or 0
    if way ~= 0 then
        if way ~= turn.way or not turn.since then turn.since = t end
        turn.straight = nil
        if config.auto_thermal ~= 0 and not turn.auto and t - turn.since >= AUTO_IN_S then
            turn.auto = true
            back = page ~= THERMAL and page or nil
            if back then show_page(THERMAL) end
        end
    else
        turn.since, turn.straight = nil, turn.straight or t
        if turn.auto and t - turn.straight >= AUTO_OUT_S then
            turn.auto = nil
            if back and page == THERMAL then show_page(back) end
            back = nil
        end
    end
    turn.way = way
end

local function choose_page(p) back = nil show_page(p) end -- the pilot's choice stays

-----------------------------------------------------------------------------
-- MacCready: one for the pilot, and the cockpit's comes first. The one shown is given to XP-Gliding, which predicts with it: that
-- of the aircraft's own knob always; with our own vario when the link is made, and later a change made in XP-Gliding comes here
-- too. Only an instrument that has no other task but XP-Gliding's, and so keeps no MacCready, begins with the one kept there.
-----------------------------------------------------------------------------

local mc_sent, mc_known, mc_ours -- { run, seq } of the readings there were when the last was sent; is the link's one known; is the one shown the pilot's

local function give_mc(mc)
    local dr = find("xp_gliding/maccready_ms")
    if dr then
        XPLMSetDataf(dr, mc)
        mc_sent = link.st and { run = link.st.run, seq = link.count() or link.st.seq }
    end
end

local function follow_mc()
    local theirs = link.theirs and link.st and link.st.mc_ms -- nav.lua takes the one shown, and XP-Gliding keeps its own
    if not theirs then mc_known = nil return end
    if mc_sent and (link.st.run ~= mc_sent.run or link.st.seq > mc_sent.seq) then mc_sent = nil end
    local settled = not mc_sent -- else the readings are from before our change
    if config.own_vario ~= 0 then
        local differ = math.abs(theirs - air.own.mc) > 0.005
        if not mc_known and (mc_ours or config.own_tasks ~= 0) then if differ then give_mc(air.own.mc) end
        elseif differ and (not mc_known or settled) then air.set(theirs) end
        mc_known, mc_ours = true, true
    elseif settled then
        local mc = vario("mc")
        if mc and math.abs(math.min(mc, air.MAX) - theirs) > 0.005 then give_mc(math.min(mc, air.MAX)) end
    end
end

local function turn_mc(step)
    if config.own_vario == 0 then return end -- the aircraft's own knob sets it
    air.change(step)
    mc_ours = true
    if link.on and link.theirs then give_mc(air.own.mc) end
end

-----------------------------------------------------------------------------
-- The polar of config.ini, for a glider XP-Gliding has not measured
-----------------------------------------------------------------------------

local polar_sent
local function give_polar()
    if not (link.theirs and link.st and link.st.has_polar == 0 and config.own_vario ~= 0 and config.polar_mass_kg > 0) then return end
    local now = XPLMGetElapsedTime()
    if polar_sent and now - polar_sent < 5 then return end
    polar_sent = now
    local words = { "polar", config.polar_mass_kg, config.polar_turn_ms }
    for v, s in polar_line:gmatch("([%d.]+)%s+([%d.]+)") do words[#words + 1] = v words[#words + 1] = s end
    link.ask(unpack(words))
end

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

-----------------------------------------------------------------------------
-- Figures: numbers to text in the pilot's units; with own_tasks = 0 they are XP-Gliding's when it is there.
-- Distances in km or nautical miles, the wind always in knots, as X-Plane's weather gives it.
-----------------------------------------------------------------------------

local NONE = "---"
local U = {}
local function choose_units()
    local st = link.st
    local aviation, knots = config.aviation_units ~= 0, config.speed_in_knots
    if st and st.units and config.own_tasks == 0 then aviation, knots = st.units == "aviation", st.speed_units == "kt" and 1 or 0 end
    if knots < 0 then knots = aviation and 1 or 0 end
    U.climb, U.per_climb = aviation and "kt" or "m/s", aviation and 1 / 0.514444 or 1
    U.height, U.per_height, U.step = aviation and "ft" or "m", aviation and 1 / 0.3048 or 1, aviation and 10 or 1
    U.far, U.per_far = aviation and "nm" or "km", aviation and 1 / 1852 or 0.001
    U.speed, U.per_speed = knots ~= 0 and "kt" or "km/h", knots ~= 0 and 1 / 1.852 or 1 -- from km/h
end

local function round(v) return math.floor(v + 0.5) end
local F = {}
function F.climb(v) -- "+0.0", never "-0.0"
    if not number(v) then return NONE end
    local text = string.format("%+.1f", v * U.per_climb)
    return text == "-0.0" and "+0.0" or text
end
function F.height(v, signed)
    if not number(v) then return NONE end
    local n = round(v * U.per_height / U.step) * U.step
    return string.format(signed and n ~= 0 and "%+d" or "%d", n)
end
function F.speed(kmh, below_zero)
    if not number(kmh) then return NONE end
    return string.format("%d", round((below_zero and kmh or math.max(0, kmh)) * U.per_speed))
end
function F.far(m)
    if not (m and m == m) then return NONE end
    local v = m * U.per_far
    return string.format(v < 99.95 and "%.1f" or "%.0f", v)
end
function F.ratio(v) return number(v) and string.format("%d", round(v)) or NONE end
function F.time(s) -- minutes and seconds, or hours, minutes and seconds
    if not number(s) then return NONE end
    local t = math.max(0, round(s))
    if t < 3600 then return string.format("%d:%02d", math.floor(t / 60), t % 60) end
    return string.format("%d:%02d:%02d", math.floor(t / 3600), math.floor(t / 60) % 60, t % 60)
end

-----------------------------------------------------------------------------
-- The six figures under the map, for each page
-----------------------------------------------------------------------------

local boxes = {}
for i = 1, 6 do boxes[i] = {} end
local function box(i, label, unit, text, colour, note)
    local b = boxes[i]
    b.label, b.unit, b.text, b.colour, b.note = label, unit, text, colour or "text", note
end

-- Is a height missing on the way worth a word? If it does not read as 0: the band and the colour of ARRIVAL ask the same.
local function matters(m) return m and m * U.per_height >= U.step / 2 end

local STF_NEAR, STF_FAR = 5, 15 -- km/h: within the first nothing is said, past the second it is urgent
local function speed_box(i) -- the speed to fly now, for the air the glider is in; not while circling
    local stf, colour, note = turn.way == 0 and vario("stf") or nil, nil, nil
    if stf then
        local off = stf - view.ias
        if math.abs(off) >= STF_NEAR then
            colour = math.abs(off) >= STF_FAR and "bad" or "warn"
            note = string.format("%s %s", off > 0 and "FASTER" or "SLOWER", F.speed(math.abs(off)))
        end
    end
    box(i, "FLY NOW", U.speed, F.speed(stf), colour, note)
end

local function over_min(st) -- what XP-Gliding counts ARRIVAL and NEEDED from: the zone's minimum, when above the ground
    local p = link.task and link.task.points[st.target_index]
    return p and p.min and p.min > (p.elev or -1e9) and "over min"
end

local function arrival_box(i, st)
    local ddh = st.target_ddh_m
    -- not good yet, though enough at the end, when a point before it asks for a climb or lies above the glide
    local on_the_way = matters(st.target_needs_m) or matters(st.target_under_m)
    box(i, "ARRIVAL", U.height, F.height(ddh, true), ddh and (ddh < 0 and "bad" or on_the_way and "warn" or "good"),
        over_min(st) or st.mc_ms and "MC " .. string.format("%.1f", st.mc_ms * U.per_climb))
end

local NOTHING = {}
local FIGURES = {
    [TASK] = function(st)
        local finished = st.nav_finished == 1
        box(1, "TASK TIME", "", F.time(st.nav_task_s), finished and "good")
        box(2, "TASK SPEED", U.speed, F.speed(st.nav_task_speed_ms and st.nav_task_speed_ms * 3.6), finished and "good")
        box(3, "TASK LEFT", U.far, F.far(st.nav_task_left_m), nil,
            st.nav_task_done and string.format(st.nav_task_done < 1 and "%d%% done" or "%d%%", math.floor(st.nav_task_done * 100 + 1e-6)))
        box(4, "HEIGHT OVER", U.height, F.height(st.target_dh_m, true), nil, st.target_label)
        box(5, "GND SPEED", U.speed, F.speed(view.gs))
        box(6, "TOWARDS", U.speed, F.speed(st.vmg_ms and st.vmg_ms * 3.6, true))
    end,
    [GLIDE] = function(st)
        arrival_box(1, st)
        box(2, "TIME TO GO", "", F.time(st.target_ttg_s))
        box(3, "GLIDE NOW", "", F.ratio(st.ld), nil, "30 s")
        box(4, "NEEDED", "", F.ratio(st.target_req_ld), nil, over_min(st) or "no wind")
        speed_box(5)
        box(6, "PLANNED", U.speed, F.speed(st.target_glide_ias_ms and st.target_glide_ias_ms * 3.6), nil, "to arrive")
    end,
    [THERMAL] = function(st)
        local now = st.circling and st.circling ~= 0 -- grey while not circling: both stand still then
        box(1, "THIS CLIMB", U.climb, F.climb(st.thm_ms), not now and "past")
        box(2, "LAST 4", U.climb, F.climb(st.thm4_ms))
        box(3, "GAINED", U.height, F.height(st.thm_gain_m, true), not now and "past")
        if link.st and (st.target_index or link.theirs) then box(4, "HEIGHT OVER", U.height, F.height(st.target_dh_m, true), nil, st.target_label)
        else box(4, "HEIGHT", U.height, F.height(view.msl), nil, "MSL") end
        box(5, "VARIO", U.climb, F.climb(vario("te")), nil, config.gust_compensation ~= 0 and config.own_vario ~= 0 and "TE GC" or "TE")
        arrival_box(6, st)
    end,
    [AIR] = function()
        box(1, "VARIO", U.climb, F.climb(vario("te")), nil, config.gust_compensation ~= 0 and config.own_vario ~= 0 and "TE GC" or "TE")
        box(2, "NETTO", U.climb, F.climb(vario("netto")))
        speed_box(3)
        local mc = vario("mc")
        box(4, "MACCREADY", U.climb, mc and string.format("%.1f", mc * U.per_climb) or NONE)
        box(5, "AIRSPEED", U.speed, F.speed(view.ias), nil, "IAS")
        box(6, "ALTITUDE", U.height, F.height(view.msl), nil, "MSL")
    end,
}

-----------------------------------------------------------------------------
-- What there is to say about the task: one line over the map, the most pressing first
-----------------------------------------------------------------------------

local function say(text, colour, tail) view.message, view.message_colour, view.message_tail = text, colour, tail end -- the tail is never cut

local LOST_AFTER_S = 1 -- XP-Gliding rests a moment too after X-Plane loads something: that is not worth a word
local NOTICE_S = 6
local notice -- { task, till }: one that came from XP-Gliding a moment ago
local function choose_message(st)
    say(nil)
    view.on_lists = false -- is it one for the pages of lists too, which have no band?
    if link.lost then
        if view.now - link.lost.at >= LOST_AFTER_S then say(link.other and "LINK LOST: OTHER XP-GLIDING" or "LINK LOST: NO NEWS OF THE TASK", "bad") end
        return
    end
    if link.accepting then
        say("ONE MOMENT", "note")
        view.on_lists = true
        return
    end
    if link.offer then
        local again = view.armed and view.armed.what == "strip"
        if again then say("TOUCH AGAIN: LEAVE YOUR TASK", "bad") else say("TOUCH TOP TO FLY " .. link.offer.task.name, "note") end
        view.on_lists = true
        return
    end
    if not (st and st.nav_index) then return end
    local p = link.task and link.task.points[st.nav_index]
    local following = st.target_index == st.nav_index
    if st.refused then
        local index, why = tostring(st.refused):match("^(%d+) (%a+)$")
        local at = link.task and link.task.points[tonumber(index)]
        if at then say(at.label .. " TOO " .. why:upper() .. ", NOT TAKEN", "bad") return end
    end
    if st.nav_finished == 1 then say("FINISHED", "good") return end
    local flown = link.task and link.task.points[st.taken] -- by flying, a moment ago; its name last, where a long one is cut
    if flown then say(flown.label .. " TAKEN, " .. flown.name, "good") return end
    if notice and (notice.task ~= link.task or view.now > notice.till) then notice = nil end
    if notice then
        say("TASK " .. notice.task.name, "note", string.format(", %s %s", F.far(notice.task.total), U.far))
        view.on_lists = page == TASKS and not (link.tasks and link.tasks.note) -- the route has its name
        return
    end
    local climb = matters(st.target_needs_m)
    -- too low, on the way to it: what the glide needs says more, where it is known
    if st.nav_height and p and not (climb and st.nav_height == "low" and st.nav_in_zone ~= 1) then
        local limit = st.nav_height == "high" and p.max or p.min
        if limit then
            say(string.format("%s %s: %s %s %s", p.label, st.nav_height == "high" and "TOO HIGH" or "TOO LOW",
                st.nav_height == "high" and "max" or "min", F.height(limit), U.height), st.nav_in_zone == 1 and "bad" or "warn")
            return
        end
    end
    if following and st.nav_started ~= 1 then
        if st.nav_waits == 1 then say("START COUNTS AFTER RELEASE", "warn") -- an adventure's, on the tow
        elseif st.nav_armed == 1 then say("START READY", "good") else say("GO BEHIND THE START", "warn") end
        return
    end
    if climb then
        say(string.format("CLIMB %s %s MORE BEFORE %s", F.height(st.target_needs_m), U.height, st.target_needs_label), "bad")
    elseif matters(st.target_under_m) then
        say(string.format("GLIDE PASSES %s %s UNDER %s", F.height(st.target_under_m), U.height, st.target_under_label), "warn")
    end
end

-----------------------------------------------------------------------------
-- The strip on top: what is looked at, how far, and how many degrees to turn from the track over the ground
-----------------------------------------------------------------------------

local function turn_text(bearing)
    if not (number(bearing) and number(view.track) and view.gs >= 15) then return NONE, "" end -- slower the track says nothing
    local off = round((bearing - view.track + 180) % 360 - 180)
    return string.format("%d", math.abs(off)), off > 0 and "R" or off < 0 and "L" or ""
end

local function no_link(long) -- why there is nothing of XP-Gliding's
    if link.other then return long and "XP-Gliding is of another version" or "other XP-Gliding" end
    return long and "XP-Gliding is not running" or "No XP-Gliding"
end

local function prepare_strip(st)
    view.look, view.tag, view.about, view.about_bad = false, nil, nil, false
    local lost = link.lost
    if lost then -- still to where the pilot was going, from here; straight there, as the way to it is not counted any more
        local i = lost.st.target_index
        local p = i < 0 and lost.task.takeoff or lost.task.points[i]
        local m, deg = way(view.lat, view.lon, p.lat, p.lon)
        view.name, view.tag, view.far_text, view.course = p.name, p.label or "T", F.far(m), m >= 50 and deg or nil
        view.about, view.about_bad = "LINK LOST", true
    elseif st and st.target_index then
        view.name, view.tag = st.target_name, st.target_label
        view.far_text = F.far(st.target_dist_m)
        view.course = st.target_bearing_deg
        if st.target_index ~= st.nav_index then
            local active = link.task and link.task.points[st.nav_index]
            local first = active and active.label or ""
            view.look = true
            view.about = st.target_index < 0 and "LOOK direct, task at " .. first or "LOOK via " .. first
        elseif st.nav_finished ~= 1 then
            view.about = "TASK"
        end
    else
        local p = places.goal
        view.name = p and p.name or link.on and "No task" or "---"
        view.about = p and (link.on and "No task" or no_link()) or nil
        view.far_text, view.course = p and F.far(p.m) or NONE, p and p.m >= 50 and p.deg or nil
    end
    view.turn_text, view.turn_way = turn_text(view.course)
end

-----------------------------------------------------------------------------
-- The two lists
-----------------------------------------------------------------------------

local ROWS = 7
local rows = {}
for i = 1, ROWS do rows[i] = {} end
local function row(i, tag, title, about, colour, chosen)
    local r = rows[i]
    r.tag, r.title, r.about, r.colour, r.chosen = tag, title, about, colour, chosen
end

local function window_of(n, at) -- the first of ROWS to show so that `at` is among them
    return clamp(at - math.floor(ROWS / 2), 1, math.max(1, n - ROWS + 1))
end

local function limits_text(p)
    if p.min and p.max then return string.format("%s to %s %s", F.height(p.min), F.height(p.max), U.height) end
    if p.max then return string.format("max %s %s", F.height(p.max), U.height) end
    if p.min then return string.format("min %s %s", F.height(p.min), U.height) end
end

local function prepare_route(st)
    local task, lost = link.task, link.lost
    view.buttons = { "BACK 1", "FOLLOW", "SKIP 1" }
    if lost then st, task, view.buttons = lost.st, lost.task, { "", "", "" } end
    if not (st and st.target_index and task and task.last) then
        view.title, view.note, view.shown_rows = "No task", link.on and "Choose one on the next page" or no_link(true), 0
        return
    end
    view.title = task.name
    view.note = lost and "LINK LOST: the task as it last was" or task.remarks[1] or string.format("%s %s, %s", F.far(task.total), U.far, task.file)
    local first_index = task.takeoff and -1 or 0
    local n = task.last - first_index + 1
    local from = window_of(n, st.target_index - first_index + 1)
    view.shown_rows = math.min(ROWS, n)
    for i = 1, view.shown_rows do
        local index = first_index + from + i - 2
        local chosen = index == st.target_index
        if index < 0 then
            row(i, "T", task.takeoff.name, "takeoff, not timed", lost and "past" or "label", chosen)
        else
            local p = task.points[index]
            local done = index < st.nav_index or st.nav_finished == 1
            local parts = { done and "done" or index == st.nav_index and "ACTIVE" or nil }
            if index > 0 then parts[#parts + 1] = F.far(p.leg) .. " " .. U.far end
            parts[#parts + 1] = p.zone
            parts[#parts + 1] = limits_text(p)
            row(i, p.label, p.name, table.concat(parts, ", "),
                done and "past" or index == st.nav_index and (lost and "warn" or "active") or lost and "past" or "text", chosen)
        end
    end
end

-- The row chosen, a task or a file that was not read, is that one and not a place in the list: when the list is read again
-- it goes with it. With that one gone another row takes the mark, and a touch in the next second, still meant for the one
-- before, loads nothing.
local SETTLE_S = 1
local function row_of(list, k) -- the tasks first, and then what was not read; and which it is
    local r, b = list.rows[k], list.bad[k - #list.rows]
    return r, b, r and r.id or b and table.concat({ "not read", b.file, b.why }, "\t")
end

local function follow_chosen(list)
    if list.rev == view.list_rev then return end
    view.list_rev = list.rev
    if not (view.cursor and view.chosen_id) then return end
    for k = 1, #list.rows + #list.bad do
        local _, _, id = row_of(list, k)
        if id == view.chosen_id then view.cursor = k return end
    end
    view.slipped = view.now
end

local function prepare_tasks()
    local list = link.tasks
    view.buttons = { "UNLOAD", "REFRESH", "LOAD" }
    view.title = "Tasks"
    if link.lost then
        view.buttons = { "LET GO", "", "" }
        view.note, view.shown_rows, view.cursor = "LINK LOST: wait, or LET GO of it", 0, nil
        return
    end
    if not (list and list.rev ~= 0) then
        view.note, view.shown_rows, view.cursor = link.on and "Reading the folder" or no_link(true), 0, nil
        return
    end
    local n, all = #list.rows, #list.rows + #list.bad
    follow_chosen(list)
    if n > 0 and not view.cursor then view.cursor = math.max(1, list.loaded) end
    view.cursor = view.cursor and all > 0 and clamp(view.cursor, 1, all) or nil
    local _, unread, id = row_of(list, view.cursor or 0)
    view.chosen_id = id
    view.note = list.note or n .. (n == 1 and " task" or " tasks") .. (#list.bad > 0 and ", " .. #list.bad .. (link.theirs and " files without" or " not read") or "")
    if unread then view.note, view.buttons[3] = unread.why, "" end -- the reason, with more room than in its row; nothing to load
    local from = window_of(all, view.cursor or 1)
    view.shown_rows = math.min(ROWS, all)
    for i = 1, view.shown_rows do
        local k = from + i - 1
        local r, b = row_of(list, k)
        if r then
            row(i, k == list.loaded and "*" or "", r.name, string.format("%s %s, %d points, %s", F.far(r.total), U.far, r.points, r.file),
                k == list.loaded and "active" or "text", k == view.cursor)
        else
            row(i, "!", b.file, b.why, "past", k == view.cursor)
        end
    end
end

-----------------------------------------------------------------------------
-- What is done at the second touch only. The first is for the task as it stands then: once it has moved on, by a point
-- taken say, or XP-Gliding is gone or in another flight, a touch is a first one again.
-----------------------------------------------------------------------------

local CONFIRM_S = 4
local function standing(what) -- what the corner's button would act on, as a text; nil: nothing
    if what == "strip" then local o = not link.accepting and link.offer return o and table.concat({ "offer", o.run, o.flight, o.rev }, " ") or nil end
    if link.lost then return page == TASKS and what == "left" and "let go" or nil end
    local st = link.on and link.st
    if not st then return nil end
    local task = table.concat({ page, what, tostring(st.flight), tostring(st.task_rev) }, " ")
    if page == TASKS then return what == "right" and task .. " " .. tostring(link.tasks and link.tasks.rev) .. " " .. tostring(view.cursor) or task end
    return st.nav_index and task .. " " .. st.nav_index .. " " .. tostring(st.nav_finished)
end

local function still_armed(what)
    local a = view.armed
    return a and a.what == what and XPLMGetElapsedTime() <= a.till and a.on == standing(what)
end

local function twice(what, act)
    if still_armed(what) then
        view.armed = nil
        act()
    else
        local on = standing(what)
        view.armed = on and { what = what, till = XPLMGetElapsedTime() + CONFIRM_S, on = on } or nil
    end
end

-----------------------------------------------------------------------------
-- The sample
-----------------------------------------------------------------------------

local LIST_AGAIN_S = 3
local function ask_list() -- on the page of tasks, until the list comes: the page may be there before XP-Gliding is
    if not link.on or page ~= TASKS then return end
    local rev = link.tasks and link.tasks.rev
    if not list_wanted and (rev or 0) == 0 then want_list() end -- never read: XP-Gliding has just come, or started again
    if not list_wanted then return end
    if list_wanted.run == link.run and list_wanted.rev ~= rev then list_wanted = nil
    elseif list_wanted.run ~= link.run or view.now - list_wanted.at >= LIST_AGAIN_S then
        if link.ask("list") then list_wanted = { run = link.run, rev = rev, at = view.now } end
    end
end

local LOADING_S = 15 -- not come by then: it was refused, and the next one is not that one
local loading -- a task asked for: its route is shown when it comes

local source, announced -- which of the two is in use; and the task last told of
local function follow_task()
    local rev = link.task and link.task.rev
    if source ~= (link.theirs or false) then -- the other's list is another: the mark on it is of nothing here
        if source ~= nil then view.cursor, view.chosen_id, view.list_rev, view.armed, view.slipped, loading = nil, nil, nil, nil, view.now, nil end
        announced = source ~= nil and "" or announced
        source = link.theirs or false
    end
    local this = rev and link.task.last and tostring(link.run) .. " " .. rev
    if this and this ~= announced then
        -- one loaded on this screen shows its route instead
        if not (loading and loading.run == link.run) and (link.theirs or announced == "") then notice = { task = link.task, till = view.now + NOTICE_S } end
        announced = this
    end
    if loading and (loading.run ~= link.run or view.now - loading.at > LOADING_S) then loading = nil end
    if rev and loading and rev ~= loading.rev then
        loading = nil
        if link.task.last and page == TASKS then show_page(ROUTE) end
    end
end

local logged_at = -1e9
local function log_sample()
    local text = {}
    if page <= FIGURE_PAGES then for i = 1, 6 do text[i] = boxes[i].label .. " " .. boxes[i].text end
    else
        text[1] = (view.title or "") .. ": " .. (view.note or "")
        for i = 1, view.shown_rows or 0 do
            local r = rows[i]
            text[i + 1] = string.format("%s%s %s, %s", r.chosen and "> " or "", r.tag or "", r.title or "", r.about or "")
        end
    end
    log(string.format("page %d | %s%s %s %s%s | %s | %s%s", page, view.look and "LOOK " or "", view.name or "", view.far_text or "",
        view.turn_text or "", view.turn_way or "", table.concat(text, " | "), view.message or "", view.message_tail or ""))
end

local function shows_now() return view.t and XPLMGetElapsedTime() - view.t < STALE_S end -- else the screen has dashes

-- X-Plane's message for a flight that begins, and its clock starting again, come too when XP-Gliding puts the glider near
-- a cloud, which is the same flight: its command, if there is one, is the only thing that tells. X-Plane sends the message
-- from inside it, so in the same cycle; that of a flight begun right after it came in the next one (12.4.4, 2026-12-27).
local moved_at, placed_at, near_cloud -- the first two: X-Plane's cycles
local function was_placed(_, phase)
    if phase == XPLMCommandPhase.xplm_CommandBegin then placed_at = XPLMGetCycleNumber() end
    return true
end
local function follow_moved()
    if not moved_at then return end
    local same = moved_at == placed_at
    moved_at = nil
    if link.moved then link.moved(same) end
    if not same then places.moved() end
end

local function tick()
    if not shows_now() then view.armed = nil end -- its "touch again" went with the rest
    view.now = XPLMGetElapsedTime()
    follow_moved()
    air.follow()
    track.follow()
    follow_turn()
    link.follow()
    follow_mc()
    give_polar()
    choose_units()
    local st = link.st
    follow_task()
    ask_list()
    view.lat, view.lon = XPLMGetDatad(sim.lat), XPLMGetDatad(sim.lon)
    view.msl, view.agl = XPLMGetDatad(sim.height), XPLMGetDataf(sim.agl)
    view.heading, view.track = XPLMGetDataf(sim.heading), XPLMGetDataf(sim.track)
    view.ias = XPLMGetDataf(sim.ias) * 1.852
    local vx, vz = XPLMGetDataf(sim.vx), XPLMGetDataf(sim.vz)
    view.gs = math.sqrt(vx * vx + vz * vz) * 3.6
    local wx, wz = XPLMGetDataf(sim.wind_x), XPLMGetDataf(sim.wind_z)
    view.wind = math.sqrt(wx * wx + wz * wz) / 0.514444
    view.wind_from = math.deg(math.atan2(-wx, wz)) % 360
    -- X-Plane is given no corner that is not a number: without one of these there is no map
    view.lost = not (number(view.lat) and number(view.lon) and number(view.msl) and number(view.heading) and number(view.track)
        and number(view.gs) and number(view.wind) and number(view.wind_from))
    local clock = number(XPLMGetDataf(sim.clock)) or 0
    view.clock = string.format("%02d:%02d", math.floor(clock / 3600) % 24, math.floor(clock / 60) % 60)
    places.follow(view.lat, view.lon)

    view.page, view.near = page, near_view()
    view.width = near_view() and width.thermal or width.cruise
    view.up = not view.near and config.map_track_up ~= 0 and view.track or 0
    view.ground = config.map ~= 0 and not view.near and view.width >= 20
    view.places, view.goal = places.list, places.goal
    view.task, view.nav_index, view.target_index = nil, nil, nil
    if st and st.nav_index then
        view.task, view.nav_index, view.target_index = link.task, st.nav_index, st.target_index
        view.finished, view.armed_start, view.started = st.nav_finished == 1, st.nav_armed == 1, st.nav_started == 1
    end
    local lost = link.lost
    view.old = lost ~= nil -- the route is as it last was
    if lost then
        view.task, view.nav_index, view.target_index = lost.task, lost.st.nav_index, lost.st.target_index
        view.finished, view.armed_start, view.started = lost.st.nav_finished == 1, false, lost.st.nav_started == 1
    end
    prepare_strip(st)
    choose_message(st)
    if view.armed and not still_armed(view.armed.what) then view.armed = nil end
    if page == ROUTE then prepare_route(st)
    elseif page == TASKS then prepare_tasks()
    end
    view.note_colour = nil
    if page > FIGURE_PAGES then
        if view.message and view.on_lists then view.note, view.note_colour = view.message .. (view.message_tail or ""), view.message_colour end
        if link.lost then view.note_colour = "bad" end
    else FIGURES[page](st or NOTHING) end
    view.avg = near_view() and config.own_vario ~= 0 and F.climb(air.own.avg) or nil
    view.avg_whole = air.own.avg_whole
    view.unit_height, view.agl_text = U.height, F.height(view.agl)
    screen.prepare()
    view.t = view.now
    if config.log_sample ~= 0 and view.now - logged_at >= 1 then logged_at = view.now log_sample() end
    if screen.device then XPLMAvionicsNeedsDrawing(screen.device) window.follow() end
    if link.busy or places.busy then return -1 end -- reading the tasks folder, or X-Plane's airfields: a little each frame
    return 1 / (view.near and config.thermal_hz or config.refresh_hz)
end

-----------------------------------------------------------------------------
-- The pilot's hand: knobs, touches and commands
-----------------------------------------------------------------------------

local function with_task() return link.on and link.st and link.st.nav_index end

local function turn_point(step) -- POINT: what is looked at, never the task's progress
    if page == TASKS then
        local n = link.tasks and #link.tasks.rows + #link.tasks.bad or 0
        if n > 0 then view.cursor = clamp((view.cursor or 0) + step, 1, n) end
        view.armed = nil
    elseif with_task() then link.ask("target", step > 0 and "+1" or "-1")
    elseif link.lost then return -- nobody to look for it
    else places.choose(step) end
end

local function follow_again() -- back to the point flown to
    if with_task() then link.ask("follow") end
end

local function step_task(step) -- a command: at once, from wherever the task stands
    if with_task() then link.ask("step", step > 0 and "+1" or "-1") end
end

local function step_from_here(step) -- a button: from the point on the screen, if the glider has not taken it by then
    local st = link.st
    link.ask("step", step > 0 and "+1" or "-1", tostring(st.task_rev), tostring(st.nav_finished == 1 and st.nav_count or st.nav_index))
end

local function chosen_task() return link.tasks and view.cursor and link.tasks.rows[view.cursor] end -- not a file that was not read

-- Over a task being flown only at the second touch, and then over that task and no other. After a single one
-- XP-Gliding does not do it if the start was crossed meanwhile, and says so in the list's note.
local function load_chosen(confirmed)
    local tasks = link.tasks
    if not chosen_task() then return end
    if view.slipped and XPLMGetElapsedTime() - view.slipped < SETTLE_S then return end
    loading = { run = link.run, at = XPLMGetElapsedTime(), rev = link.task and link.task.rev }
    link.ask("load", tostring(view.cursor), tostring(tasks.rev), confirmed and tostring(link.st.task_rev) or nil)
end

local function flying_task() return with_task() and link.st.nav_started == 1 and link.st.nav_finished ~= 1 end

local function zoom(step) -- 1: closer
    local which = near_view() and "thermal" or "cruise"
    local list, now = WIDTHS[which], width[which]
    if step > 0 then
        for i = #list, 1, -1 do if list[i] < now then width[which] = list[i] return end end
    else
        for i = 1, #list do if list[i] > now then width[which] = list[i] return end end
    end
end

local function touch_figures() choose_page(page % FIGURE_PAGES + 1) end

local TOUCH = {}
function TOUCH.strip() if link.offer then twice("strip", link.accept) else follow_again() end end
function TOUCH.map() if page <= FIGURE_PAGES then config.map = config.map == 0 and 1 or 0 end end
function TOUCH.figures() if page <= FIGURE_PAGES then touch_figures() end end
function TOUCH.left()
    if page == ROUTE then twice("left", function() step_from_here(-1) end)
    elseif page == TASKS then if link.lost then twice("left", link.let_go) elseif link.task and link.task.last then twice("left", function() link.ask("clear", tostring(link.st.task_rev)) end) end
    else touch_figures() end
end
function TOUCH.middle()
    if page == ROUTE then follow_again()
    elseif page == TASKS then want_list()
    else touch_figures() end
end
function TOUCH.right()
    if page == ROUTE then twice("right", function() step_from_here(1) end)
    elseif page == TASKS then if not chosen_task() then return elseif flying_task() then twice("right", function() load_chosen(true) end) else load_chosen(false) end
    else touch_figures() end
end

-- Every touch, in the cockpit or in the window. On a screen that had stopped it only brings the screen back: the pilot
-- could not see what they were touching.
local function touch(where) if shows_now() then TOUCH[where]() end end

-- The knobs' places for 3D/XPSoar7.obj: 0 to 11, 30 degrees each, clockwise. MC's is -1, no knob there, where the
-- aircraft's own instruments set the MacCready.
local knobs = { page = 0, zoom = 0, point = 0, mc = 0 }

local function turn_page(step) choose_page((page - 1 + step) % PAGES + 1) end

local COMMANDS = { -- name, what it does, the function; and the knob it turns, and which way
    { "page_next", "next page", function() turn_page(1) end, "page", 1 },
    { "page_prev", "page before", function() turn_page(-1) end, "page", -1 },
    { "map_closer", "map: closer", function() zoom(1) end, "zoom", 1 },
    { "map_wider", "map: wider", function() zoom(-1) end, "zoom", -1 },
    { "point_next", "look at the next point (or the next task of the list)", function() turn_point(1) end, "point", 1 },
    { "point_prev", "look at the point before (or the task before)", function() turn_point(-1) end, "point", -1 },
    { "mc_up", "MacCready up, with own_vario = 1", function() turn_mc(air.STEP) end, "mc", 1 },
    { "mc_down", "MacCready down, with own_vario = 1", function() turn_mc(-air.STEP) end, "mc", -1 },
    { "follow", "look at the task's active point again", follow_again },
    { "thermal", "thermal page, and back", function() choose_page(page == THERMAL and GLIDE or THERMAL) end },
    { "task_skip", "task: skip the active point, at once", function() step_task(1) end },
    { "task_back", "task: back to the point before, at once", function() step_task(-1) end },
    { "map_ground", "map: X-Plane's ground or plain", function() config.map = config.map == 0 and 1 or 0 end },
    { "map_north_track", "map: north up or track up", function() config.map_track_up = 1 - math.min(1, config.map_track_up) end },
    { "track_colours", "track coloured by climb or by height", function() config.track_by_height = 1 - math.min(1, config.track_by_height) end },
    { "gust_compensation", "gust compensation on or off, with own_vario = 1", function()
        config.gust_compensation = config.gust_compensation == 0 and 1 or 0
    end },
    { "window", "window over the view, on or off", function() window.show() end },
    { "touch_strip", "touch: the strip on top", function() touch("strip") end },
    { "touch_map", "touch: the map", function() touch("map") end },
    { "touch_figures", "touch: the figures", function() touch("figures") end },
    { "touch_left", "touch: the lower left corner", function() touch("left") end },
    { "touch_middle", "touch: the middle, below", function() touch("middle") end },
    { "touch_right", "touch: the lower right corner", function() touch("right") end },
}

-----------------------------------------------------------------------------
-- Life of the plugin: everything made in Enable is undone in Disable
-----------------------------------------------------------------------------

local function load_part(name, ...)
    local f = assert(io.open(folder .. name .. ".lua", "r"), "not found: " .. folder .. name .. ".lua")
    local text = f:read("*a")
    f:close()
    return assert(loadstring(text, "=" .. name .. ".lua"))()(...)
end

local function read_config()
    local f = io.open(folder .. "config.ini", "r")
    if not f then log("config.ini not found, using defaults") return end
    for line in f:lines() do
        local key, value = line:gsub(";.*", ""):match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
        if key == "polar" then polar_line = value
        elseif key and config[key] and tonumber(value) then config[key] = tonumber(value)
        elseif key then log("config.ini: not used: " .. key .. " = " .. value) end
    end
    f:close()
end

local commands, shown, loop = {}, {}, nil

function XPluginStart()
    -- xLua's own script path is relative; the aircraft's is complete
    local acf = tostring(XPLMGetNthAircraftModel(0).outPath):gsub("\\", "/")
    folder = (acf:match("^(.*)/") or ".") .. "/plugins/xlua/scripts/XPSoar7/"
    read_config()
    local position, weather = "sim/flightmodel/position/", "sim/weather/aircraft/"
    for name, ref in pairs({
        lat = position .. "latitude", lon = position .. "longitude", height = position .. "elevation",
        agl = position .. "y_agl", track = position .. "hpath", heading = position .. "psi", bank = position .. "phi",
        tas = position .. "true_airspeed", ias = position .. "indicated_airspeed",
        vx = position .. "local_vx", vy = position .. "local_vy", vz = position .. "local_vz",
        wind_x = weather .. "wind_now_x_msc", wind_y = weather .. "wind_now_y_msc", wind_z = weather .. "wind_now_z_msc",
        mass = "sim/flightmodel/weight/m_total", on_ground = "sim/flightmodel/failures/onground_any",
        time = "sim/time/total_flight_time_sec", clock = "sim/time/local_time_sec", paused = "sim/time/paused",
        replay = "sim/time/is_in_replay", volts = "sim/cockpit2/electrical/bus_volts",
    }) do sim[name] = XPLMFindDataRef(ref) end
    air = load_part("air", config, sim, log, metres, reach)
    air.set(config.mc)
    if config.own_vario ~= 0 or config.own_tasks ~= 0 and polar_line ~= "" then air.read_polar(polar_line) end
    local theirs = config.own_tasks ~= 2 and load_part("link", find, XPLMGetElapsedTime, log)
    if config.own_tasks == 0 then link = theirs
    else
        link = load_part("nav", { config = config, sim = sim, log = log, air = air, load_part = load_part, root = XPLMGetSystemPath(),
            clock = XPLMGetElapsedTime, circling = function() return turn.way end, mc = function() return vario("mc") end,
            polar = function()
                local p = air.polar()
                return p and { cubic = p.cubic, slow = p.slow, fast = p.fast, mass = config.polar_mass_kg }
            end })
        if theirs then link = load_part("both", link, theirs, XPLMGetElapsedTime, log) end
    end
    track = load_part("track", config, sim, metres, reach, function() return vario("te") end)
    screen = load_part("screen", { config = config, sim = sim, view = view, track = track, link = link, boxes = boxes, rows = rows,
        DEVICE = DEVICE, STALE_S = STALE_S, log = log, height = F.height,
        touch = function(where) touch(where) tick() end, zoom = function(step) zoom(step) tick() end })
    width.cruise, width.thermal = config.map_width_km, config.thermal_width_km
    if FIGURES[config.start_page] or config.start_page == ROUTE or config.start_page == TASKS then page = config.start_page end
    window = load_part("window", 480, 800, { device = function() return screen.device end, config = config, log = log,
        root = XPLMGetSystemPath(), clock = XPLMGetElapsedTime })
    places = load_part("places", { root = XPLMGetSystemPath(), way = way, log = log, start = function() return config.start_point end })
    choose_units()
    screen.start()
    for _, c in ipairs(COMMANDS) do
        commands[c[1]] = {
            ref = XPLMCreateCommand("xpsoar7/" .. c[1], "XP-Soar 7: " .. c[2]),
            handler = function(_, phase)
                if phase == XPLMCommandPhase.xplm_CommandBegin then
                    c[3]()
                    if c[4] then knobs[c[4]] = (knobs[c[4]] + c[5]) % 12 end
                    tick()
                end
                return true
            end,
        }
    end
    return true
end

function XPluginStop() screen.stop() end

local function show_number(name, read) -- a whole number for the .obj, as xpsoar7/<name>
    shown[#shown + 1] = XPLMRegisterDataAccessor("xpsoar7/" .. name, XPLMDataTypeID.xplmType_Int, false, read, nil,
        nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil) -- xLua wants every one of them
end

function XPluginEnable()
    show_number("knob_page", function() return knobs.page end)
    show_number("knob_zoom", function() return knobs.zoom end)
    show_number("knob_point", function() return knobs.point end)
    show_number("knob_mc", function() return config.own_vario ~= 0 and knobs.mc or -1 end)
    show_number("window_open", function() return window.is_open() and 1 or 0 end)
    screen.enable()
    window.start()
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
    window.stop()
    screen.disable()
    if link.stop then link.stop() end
    for i = #shown, 1, -1 do XPLMUnregisterDataAccessor(shown[i]) shown[i] = nil end
    log("disabled")
end

function XPluginReceiveMessage(_, message, about)
    if message == XPLM_MSG_AIRPORT_LOADED or message == XPLM_MSG_PLANE_LOADED and about == 0 then moved_at = XPLMGetCycleNumber() end
end
