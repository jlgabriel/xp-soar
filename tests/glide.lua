-- The final glide against sums that can be done apart, and against flying it; the glide ratio, the climbs and total energy.
local T = part("task")
local G = part("glide", T.distance)

-- Sink w = a + b v^2: a glider whose MacCready speed is known without searching, v = sqrt((a + mc) / b) in still air.
local a, b = 0.4, 0.0008
local SIMPLE = { cubic = { a, 0, b, 0 }, slow = 20, fast = 70, mass = 500 }
-- A curve with every term, as the polar of a real glider gives.
local CURVED = { cubic = { 3.2, -0.21, 0.0049, 0 }, slow = 22, fast = 60, mass = 500 }
local function sink(polar, v) local c = polar.cubic return c[1] + c[2] * v + c[3] * v ^ 2 + c[4] * v ^ 3 end

test("MacCready's speed in still air", function()
    for _, mc in ipairs({ 0, 1, 2 }) do
        local g = G.arrival(SIMPLE, mc, 1000, { { 10000, 0 } }, 0, 0, 500, 1, {})
        local v = math.sqrt((a + mc) / b)
        near(g.ias / 3.6, v, 0.02, "speed at MC " .. mc)
        near(g.height, 1000 - 10000 * (a + b * v * v) / v, 0.01, "height")
        near(g.time, 10000 / v, 0.2, "time")
    end
end)

test("with wind, against trying every speed", function()
    for _, w in ipairs({ { 0, 15 }, { 180, 15 }, { 90, 12 }, { 45, 20 }, { 200, 9 } }) do
        local g = G.arrival(CURVED, 1.5, 2000, { { 20000, 0 } }, w[1], w[2], 500, 1, {})
        local head, cross = w[2] * math.cos(math.rad(w[1])), w[2] * math.sin(math.rad(w[1]))
        local best, cost = nil, 1e9
        for v = CURVED.slow, CURVED.fast, 0.002 do
            local ground = v > math.abs(cross) and math.sqrt(v * v - cross * cross) - head or 0
            if ground > 0 and (sink(CURVED, v) + 1.5) / ground < cost then best, cost = v, (sink(CURVED, v) + 1.5) / ground end
        end
        local ground = math.sqrt(best * best - cross * cross) - head
        near(g.ias / 3.6, best, 0.05, "speed, wind " .. w[1])
        near(g.height, 2000 - 20000 * sink(CURVED, best) / ground, 0.1, "height, wind " .. w[1])
    end
end)

test("flown as it says, in wind, over three legs, one arrives at the height and the time it says", function()
    local points = { { 45, 6 }, { 45.2, 6.1 }, { 45.1, 6.5 }, { 44.9, 6.2 } }
    local legs = {}
    for i = 2, 4 do
        local p, q = points[i - 1], points[i]
        legs[i - 1] = { T.distance(p[1], p[2], q[1], q[2]), T.bearing(p[1], p[2], q[1], q[2]) }
    end
    local from, wind, mc = 300, 8, 1
    local said = G.arrival(CURVED, mc, 5000, legs, from, wind, 500, 1, { false, false })
    local height, time = 5000, 0
    for _, leg in ipairs(legs) do
        local v = G.arrival(CURVED, mc, 0, { leg }, from, wind, 500, 1, {}).ias / 3.6
        local along, across, course = 0, 0, math.rad(leg[2])
        local wx, wy = -wind * math.sin(math.rad(from)), -wind * math.cos(math.rad(from)) -- where the air goes, east and north
        local drift = wx * math.cos(course) - wy * math.sin(course)                       -- to the right of the course
        local crab = math.asin(-drift / v)
        while along < leg[1] do -- a tenth of a second at a time
            along = along + 0.1 * (v * math.cos(crab) + wx * math.sin(course) + wy * math.cos(course))
            across = across + 0.1 * (v * math.sin(crab) + drift)
            height, time = height - 0.1 * sink(CURVED, v), time + 0.1
        end
        near(across, 0, 0.01, "kept on the course")
    end
    near(said.height, height, 1, "height")
    near(said.time, time, 0.5, "time")
end)

test("a heavier glider flies faster at the same angle; thin air changes the time and not the angle", function()
    local one = G.arrival(SIMPLE, 0, 1000, { { 10000, 0 } }, 0, 0, 500, 1, {})
    local heavy = G.arrival(SIMPLE, 0, 1000, { { 10000, 0 } }, 0, 0, 720, 1, {})
    near(heavy.ias, one.ias * 1.2, 0.1)
    near(heavy.height, one.height, 0.1)
    local high = G.arrival(SIMPLE, 0, 1000, { { 10000, 0 } }, 0, 0, 500, 1.25, {})
    near(high.height, one.height, 0.1)
    near(high.time, one.time / 1.25, 0.3)
end)

test("too low: the climb it asks for, where, and its time at MacCready", function()
    local v = math.sqrt((a + 2) / b)
    local need = 10000 * (a + b * v * v) / v
    local g = G.arrival(SIMPLE, 2, need - 100, { { 10000, 0 } }, 0, 0, 500, 1, {})
    near(g.climb, 100, 0.1) same(g.climb_leg, 1)
    near(g.time, 10000 / v + 50, 0.3)
    near(g.height, -100, 0.1)
    -- a least height half way that the glide passes 30 m under, though the end is reached
    g = G.arrival(SIMPLE, 2, need + 500, { { 5000, 0 }, { 5000, 0 } }, 0, 0, 500, 1, { need / 2 - 30 })
    near(g.climb, 30, 0.1) same(g.climb_leg, 1)
    same(G.arrival(SIMPLE, 0, 0, { { 10000, 0 } }, 0, 0, 500, 1, {}).time, nil, "at MC 0 a climb takes for ever")
end)

test("a wind that no speed beats says nothing, not a wrong figure", function()
    local g = G.arrival(SIMPLE, 1, 1000, { { 10000, 0 } }, 0, 80, 500, 1, {})
    same(g.height, nil) same(g.time, nil)
end)

test("the glide ratio of the last 30 s", function()
    local r = G.ratio()
    for t = 0, 60 do r.add(t, t * 30 * 180 / math.pi / 6371000, 0, 2000 - t) end
    near(r.value(), 30, 0.01)
    r.add(61, 1, 0, 1939) -- put somewhere else
    same(r.value(), nil)
    r = G.ratio()
    for t = 0, 60 do r.add(t, 0, 0, 1000 + t) end
    same(r.value(), nil, "climbing there is none")
end)

test("a climb: from the first circle, ended after 20 s straight, and the last four together", function()
    local c, t, h = G.climbs(), 0, 1000
    local function fly(seconds, up, circling)
        for _ = 1, seconds do t, h = t + 1, h + up c.add(t, h, circling) end
    end
    fly(1, 0, true) fly(8, 2, true)
    same(c.average, nil, "too soon to say")
    fly(92, 2, true)
    near(c.average, 2, 1e-9) near(c.gain, 200, 1e-9)
    fly(15, -1, false) same(c.on, true, "still the same climb")
    fly(10, -1, false) same(c.on, false)
    near(c.recent, 2, 1e-9)
    fly(1, 0, true) fly(300, 1, true) fly(30, -1, false)
    near(c.recent, (200 + 300) / (100 + 300), 1e-9, "by height and time, not by climbs")
end)
