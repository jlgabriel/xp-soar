-- XP-Soar 7: its own total energy, netto, speed to fly and MacCready. Between the two marks it is
-- XPSoar.lua's, word for word, audited and flown in the ASK 21: correct it there and copy it here
-- (compared word for word).

return function(config, sim, log, metres, reach)

-- SAME AS XPSoar.lua FROM HERE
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
-- TO HERE

    return {
        own = own, follow = follow_air, read_polar = read_polar, polar = function() return polar end, forget_netto = forget_netto, MAX = MC_MAX, STEP = MC_STEP,
        change = change_mc,
        set = function(mc) own.mc = math.max(0, math.min(MC_MAX, mc)) set_stf() end,
    }
end
