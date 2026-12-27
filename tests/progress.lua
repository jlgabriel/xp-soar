-- Along a task: what is taken, when, and what is not. The task goes north from 0 N 0 E: start at 0, a point at 0.2 and the finish at 0.4
-- degrees north. A degree of latitude is 111,194.93 m, so 9e-6 degrees are a metre.
local T = part("task")
local M = 180 / math.pi / 6371000 -- degrees in a metre

local function make(zones, minimum)
    local def = { name = "", points = { { name = "A", lat = 0, lon = 0 }, { name = "B", lat = 0.2, lon = 0 }, { name = "C", lat = 0.4, lon = 0 } }, zones = zones or {}, remarks = {} }
    return T.progress(T.make(def, "x"))
end
local function fly(p, places) -- { metres north of the start, seconds, height }: what each says
    local said = {}
    for _, a in ipairs(places) do
        local what, index, why = p:update(a[1] * M, (a[4] or 0) * M, a[2], a[3] or 1000)
        if what then said[#said + 1] = what .. index .. (why and " " .. why or "") end
    end
    return table.concat(said, ", ")
end
local POINT = 0.2 / M -- metres from the start to the point

test("the start is timed where the line is, between two samples", function()
    local p = make()
    same(fly(p, { { -30, 100 }, { 10, 101 } }), "taken0")
    near(p.start_t, 100.75, 1e-6)
    same(p.active, 1)
end)

test("a line crossed the wrong way, or beside it, is no start", function()
    same(fly(make(), { { 30, 0 }, { -10, 1 } }), "", "backwards")
    same(fly(make(), { { -30, 0, 1000, 1010 }, { 10, 1, 1000, 1010 } }), "", "beside it")
    same(fly(make(), { { -30, 0, 1000, 990 }, { 10, 1, 1000, 990 } }), "taken0", "just within it")
end)

test("the start can be flown again until the first point, and not after", function()
    local p = make()
    same(fly(p, { { -30, 0 }, { 10, 1 }, { -30, 2 }, { 10, 3 } }), "taken0, taken0")
    near(p.start_t, 2.75, 1e-6)
    p = make()
    same(fly(p, { { -30, 0 }, { 10, 1 } }), "taken0")
    p:step(1, 2) -- the point, by hand
    same(fly(p, { { -30, 3 }, { 10, 4 } }), "", "after the point")
end)

test("a point is taken on entering its cylinder, and the finish ends the clock", function()
    local p = make()
    same(fly(p, { { -30, 0 }, { 10, 1 }, { 100, 2 } }), "taken0")
    p:forget_place()
    same(fly(p, { { POINT - 520, 700 }, { POINT - 490, 701 } }), "taken1")
    p:forget_place()
    same(fly(p, { { 2 * POINT - 520, 1500 }, { 2 * POINT - 490, 1501 }, { 2 * POINT, 1510 } }), "taken2")
    same(p.finished, true)
    local seconds, speed = p:times(9999, 0)
    near(seconds, 1501 - 0.75, 1e-6)
    near(speed, 2 * POINT / seconds, 1e-9)
end)

test("put into a zone, not flown there, takes nothing until it is entered", function()
    local p = make()
    fly(p, { { -30, 0 }, { 10, 1 } })
    same(fly(p, { { POINT, 2 }, { POINT + 20, 3 } }), "", "a jump into it")
    same(fly(p, { { POINT + 520, 13 }, { POINT + 490, 14 } }), "taken1", "out and in again")
end)

test("a point too low is refused once each time, and taken when high enough inside", function()
    local p = make({ [1] = { style = 1, r1 = 500, min = 1500, max = 2000 } })
    fly(p, { { -30, 0 }, { 10, 1 } })
    p:forget_place()
    same(fly(p, { { POINT - 520, 700, 1400 }, { POINT - 490, 701, 1400 }, { POINT - 460, 702, 1450 } }), "refused1 low")
    same(fly(p, { { POINT - 430, 703, 1501 } }), "taken1")
end)

test("a start too high is refused, with the height at the line itself", function()
    local zone = { [0] = { style = 2, r1 = 1000, line = true, max = 1500 } }
    same(fly(make(zone), { { -30, 0, 1510 }, { 10, 1, 1490 } }), "taken0", "1,495 m at the line")
    same(fly(make(zone), { { -10, 0, 1510 }, { 30, 1, 1490 } }), "refused0 high", "1,505 m at the line")
end)

test("a start with a cylinder is taken on leaving it", function()
    local zone = { [0] = { style = 2, r1 = 500 } }
    same(fly(make(zone), { { -520, 0 }, { -480, 1 }, { 480, 30 }, { 520, 31 } }), "taken0")
end)

test("a finish line needs to be crossed forwards", function()
    local p = make({ [2] = { style = 3, r1 = 1000, line = true } })
    p:step(1, 0) p:step(1, 0)
    same(fly(p, { { 2 * POINT + 30, 10 }, { 2 * POINT - 10, 11 } }), "", "backwards")
    same(fly(p, { { 2 * POINT + 30, 12 } }), "taken2")
    near(p.finish_t, 11.25, 1e-6)
end)

test("a reading that is not a number is passed over", function()
    local p = make()
    fly(p, { { -30, 0 } })
    same(p:update(0 / 0, 0, 1, 1000), nil)
    same(p:update(10 * M, 0, 1, 1 / 0), nil)
    same(fly(p, { { 10, 2 } }), "", "the line was not seen crossed")
    same(fly(p, { { -30, 4 }, { 10, 5 } }), "taken0")
end)

test("the simulator's clock set back or forward does not change the task's", function()
    local p = make()
    fly(p, { { -30, 100 }, { 10, 101 }, { 40, 200 } })
    p:clock_moved(-195)
    near(p:times(5, 0), 200 - 100.75, 1e-6)
end)

test("by hand, there and back, and looking ahead does not change what is flown to", function()
    local p = make()
    p:browse(1) p:browse(1)
    same(p:target(), 2) same(p.active, 0)
    p:follow() same(p:target(), 0)
    p:browse(2) p:step(1, 50)
    same(p.active, 1) same(p:target(), 2)
    p:step(1, 60) p:step(1, 70)
    same(p.finished, true) near(p:times(999, 0), 20, 1e-9)
    p:step(-1, 80) same(p.finished, false)
    for _ = 1, 9 do p:step(-1, 90) end
    same(p.active, 0) same(p.started, false)
end)

test("what is left goes through every point still to be flown", function()
    local p = make()
    near(p:left(-0.1, 0), 0.5 / M, 0.01)
    p:step(1, 0) p:step(1, 0)
    near(p:left(0.1, 0), 0.3 / M, 0.01)
end)
