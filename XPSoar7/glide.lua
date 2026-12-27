-- XP-Soar 7: the final glide, the glide ratio flown and the climbs made. No X-Plane here. Ported from XP-Gliding's
-- xp_gliding/nav/glide.py and adapter/vario.py (ThermalAverage), against which the tests compare it.
--
-- The final glide, leg by leg: with a headwind h and a crosswind x (the wind at the glider, taken as the same all the way) the
-- glider flies at a true airspeed V, makes sqrt(V^2 - x^2) - h over the ground and sinks at w(V), its polar's at its mass and
-- in this air. MacCready's speed for the leg is the V with the least (w + MC) / ground speed. The air is taken as neither rising
-- nor sinking. A point with a minimum height on the way that the glide passes too low asks for a climb before it; the
-- largest such lack is the climb the route needs, and the time to go counts it at MC.

return function(distance)

local G = {}
local INF = math.huge
local WINDOW_S, MAX_GAP_S, MIN_LOSS, MAX_LD = 30, 5, 1, 300
local JUMP_MS = 150
local GOLDEN, STEPS = (math.sqrt(5) - 1) / 2, 22 -- 25 m/s of span to under 0.01 km/h

-----------------------------------------------------------------------------
-- The glide ratio of the last 30 s: ground flown against height lost
-----------------------------------------------------------------------------

function G.ratio()
    local R, past = {}, {}
    function R.forget() past = {} end
    function R.add(t, lat, lon, msl) -- once a second
        local last, flown = past[#past], 0
        if last and (t <= last.t or t - last.t > MAX_GAP_S) then past, last = {}, nil end
        if last then
            local step = distance(last.lat, last.lon, lat, lon)
            if step > JUMP_MS * (t - last.t) then past = {} else flown = last.flown + step end
        end
        past[#past + 1] = { t = t, lat = lat, lon = lon, msl = msl, flown = flown }
        while #past > 2 and t - past[2].t >= WINDOW_S do table.remove(past, 1) end
    end
    function R.value()
        local first, last = past[1], past[#past]
        if #past < 2 or last.t - first.t < WINDOW_S / 2 or first.msl - last.msl < MIN_LOSS then return nil end
        local ld = (last.flown - first.flown) / (first.msl - last.msl)
        return ld <= MAX_LD and ld or nil
    end
    return R
end

function G.needed(dist, height) -- no polar and no wind: the geometry alone
    if not height or height <= 0 or dist / height > MAX_LD then return nil end
    return dist / height
end

-----------------------------------------------------------------------------
-- The final glide. polar: cubic (sink in m/s from the speed in m/s, constant first), slow, fast (m/s) and mass, at sea level
-----------------------------------------------------------------------------

local function leg_speed(polar, mc, head, cross, mass, thin) -- IAS in km/h, ground speed, sink; none if no speed makes headway
    local scale = math.sqrt(mass / polar.mass)
    local k, cubic, cross2 = scale * math.max(thin, 0.5), polar.cubic, cross * cross
    local function sink(u) return k * (((cubic[4] * u + cubic[3]) * u + cubic[2]) * u + cubic[1]) end
    local function ground(u)
        local tas2 = k * u * k * u
        return tas2 > cross2 and math.sqrt(tas2 - cross2) - head or 0
    end
    local function cost(u)
        local g = ground(u)
        return g > 0 and (sink(u) + mc) / g or INF
    end
    local low, high = polar.slow, polar.fast
    local x1, x2 = high - GOLDEN * (high - low), low + GOLDEN * (high - low)
    local f1, f2 = cost(x1), cost(x2)
    for _ = 1, STEPS do
        if f1 <= f2 and f1 < INF then
            high, x2, f2 = x2, x1, f1
            x1 = high - GOLDEN * (high - low)
            f1 = cost(x1)
        else -- with both infinite too: only a faster one can make headway
            low, x1, f1 = x1, x2, f2
            x2 = low + GOLDEN * (high - low)
            f2 = cost(x2)
        end
    end
    local u = (low + high) / 2
    if cost(u) == INF then u = polar.fast end
    if cost(u) == INF then return nil end
    return u * 3.6 * scale, ground(u), sink(u)
end

-- legs: { metres, course }, from the glider to the target; height: above where it is to be reached, or none; spare: for each
-- leg's end but the last, the glider's height above its minimum, or false. thin: true airspeed over indicated.
function G.arrival(polar, mc, height, legs, wind_from, wind, mass, thin, spare)
    local need, time, climb, spent, climb_leg, ias = 0, 0, 0, {}, nil, nil
    for i, leg in ipairs(legs) do
        if leg[1] > 0 then
            local off = math.rad(wind_from - leg[2])
            local speed, ground, sink = leg_speed(polar, mc, wind * math.cos(off), wind * math.sin(off), mass, thin)
            if not speed then return {} end
            ias = ias or speed
            need, time = need + leg[1] * sink / ground, time + leg[1] / ground
        end
        spent[i] = need
        local left
        if i == #legs then left = height else left = spare[i] end
        if left and need - left > climb then climb, climb_leg = need - left, i end
    end
    if climb > 0 then time = mc > 0 and time + climb / mc or nil end
    return { height = height and height - need, time = time, climb = climb, climb_leg = climb_leg, ias = ias, spent = spent }
end

-----------------------------------------------------------------------------
-- The climbs: one from the first circle until 20 s straight; its average and gain by total energy; and the last four left
-----------------------------------------------------------------------------

local LEAVE_S, LEAST_S, RECENT = 20, 10, 4

function G.climbs()
    local C, start_t, start_h, last_t, recent = {}, 0, 0, -1e9, {}
    function C.forget() C.on, C.average, C.gain, C.seconds, C.recent, recent = false, nil, nil, nil, nil, {} end
    local function left()
        C.on = false
        if not C.average then return end
        recent[#recent + 1] = { C.gain, C.seconds }
        if #recent > RECENT then table.remove(recent, 1) end
        local gain, seconds = 0, 0
        for _, r in ipairs(recent) do gain, seconds = gain + r[1], seconds + r[2] end
        C.recent = gain / seconds
    end
    function C.add(t, height, circling) -- height: of the total energy
        if circling then
            if C.on and t - last_t > LEAVE_S then left() end
            if not C.on then C.on, C.average, C.gain, start_t, start_h = true, nil, nil, t, height end
            last_t = t
            if t - start_t >= LEAST_S then
                C.seconds, C.gain = t - start_t, height - start_h
                C.average = C.gain / C.seconds
            end
        elseif C.on and t - last_t > LEAVE_S then left() end
    end
    C.forget()
    return C
end

return G
end
