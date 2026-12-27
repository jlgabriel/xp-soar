-- Distances, bearings and zones. The earth is a sphere of 6,371 km, as in the tasks of the soaring programs: 111,194.93 m a degree.
local T = part("task")
local DEGREE = 6371000 * math.pi / 180

local function task(points, zones)
    local def = { name = "x", points = {}, zones = zones or {}, remarks = {} }
    for i, p in ipairs(points) do def.points[i] = { name = "P" .. i, lat = p[1], lon = p[2], elev = p[3] } end
    return T.make(def, "x.cup")
end
local function at(p, bearing, metres) return T.destination(p.lat, p.lon, bearing, metres) end

test("distance and bearing", function()
    near(T.distance(0, 0, 1, 0), DEGREE, 0.01)
    near(T.distance(60, 10, 60, 10), 0, 0)
    near(T.distance(-17, 179.9, -17, -179.9), 21267.2, 0.1, "over the date line")
    near(T.distance(90, 0, 89, 137), DEGREE, 0.01, "from the pole")
    near(T.bearing(0, 0, 0, 1), 90, 1e-9)
    near(T.bearing(0, 0, -1, 0), 180, 1e-9)
    near(T.bearing(-17, 179.9, -17, -179.9), 90.03, 0.01, "east over the date line")
    same(T.bearing(10, 10, 10, 10), 0, "to the same place")
end)

test("there and back again, all over the earth", function()
    for _, lat in ipairs({ -84, -33.45, 0, 44.4, 78 }) do
        for _, lon in ipairs({ -179.99, -70.5, 0, 179.99 }) do
            for bearing = 0, 330, 30 do
                local a, b = T.destination(lat, lon, bearing, 40000)
                near(T.distance(lat, lon, a, b), 40000, 0.01)
                near((T.bearing(lat, lon, a, b) - bearing + 180) % 360 - 180, 0, 1e-6)
                assert(b >= -180 and b <= 180, "longitude " .. b)
            end
        end
    end
end)

test("a task without zones: a start line of 2 km, cylinders of 500 m, their elevations and lengths", function()
    local t = task({ { 45, 6, 600 }, { 45.2, 6, 900 }, { 45, 6, 600 } })
    near(t.total, 0.4 * DEGREE, 0.01)
    same(t.points[0].zone .. ", " .. t.points[1].zone .. ", " .. t.points[2].zone, "line 2 km, cylinder 500 m, cylinder 500 m")
    same(t.points[0].label .. t.points[1].label .. t.points[2].label, "S1F")
    local z = t.points[1].area
    assert(z:contains(at(t.points[1], 77, 499)) and not z:contains(at(t.points[1], 77, 501)))
end)

test("a start line: behind it, in front of it and beside it", function()
    local t = task({ { 45, 6 }, { 45.2, 6 }, { 45, 6 } }) -- the first leg goes north, so behind is south
    local s = t.points[0]
    near(s.area.axis, 180, 1e-6)
    assert(s.area:contains(at(s, 180, 10)) and not s.area:contains(at(s, 0, 10)))
    local lat, lon = at(s, 180, 10)
    assert(s.area:contains(T.destination(lat, lon, 90, 995)) and not s.area:contains(T.destination(lat, lon, 90, 1005)))
end)

test("a sector of 90 degrees points away from the turn", function()
    -- north to the point and then east: the inside of the turn is to the south-east, the sector to the north-west
    local t = task({ { 0, 0 }, { 0.3, 0 }, { 0.3, 0.3 } }, { [1] = { style = 1, r1 = 3000, a1 = 45 } })
    local p = t.points[1]
    near(p.area.axis, 315, 0.01)
    for bearing, inside in pairs({ [315] = true, [272] = true, [358] = true, [268] = false, [2] = false, [135] = false }) do
        same(p.area:contains(at(p, bearing, 2900)), inside, "bearing " .. bearing)
        same(p.area:contains(at(p, bearing, 3100)), false, "too far, " .. bearing)
    end
end)

test("a keyhole: the sector and a small cylinder", function()
    local t = task({ { 0, 0 }, { 0.3, 0 }, { 0.3, 0.3 } }, { [1] = { style = 1, r1 = 10000, a1 = 45, r2 = 500, a2 = 180 } })
    local p = t.points[1]
    assert(p.area:contains(at(p, 135, 490)) and not p.area:contains(at(p, 135, 510)) and p.area:contains(at(p, 315, 9900)))
end)

test("the five styles", function()
    local points = { { 0, 0 }, { 0.3, 0 }, { 0.3, 0.3 }, { 0, 0.3 } }
    for style, axis in pairs({ [0] = 200, [1] = 45, [2] = 0, [3] = 90, [4] = 45 }) do -- at the third point
        local t = task(points, { [2] = { style = style, a12 = 20, r1 = 1000, a1 = 45 } })
        near(t.points[2].area.axis, axis, 0.1, "style " .. style)
    end
end)

test("points on top of each other, and sizes that make no sense, are no error", function()
    local t = task({ { 5, 5 }, { 5, 5 }, { 5, 5 } }, { [1] = { style = 1, r1 = -3, a1 = 900, r2 = 1e12, a2 = -4 } })
    same(t.total, 0)
    for i = 0, 2 do for _, ring in ipairs(t.points[i].rings) do for _, p in ipairs(ring) do assert(p.lat == p.lat and p.lon == p.lon) end end end
end)

test("the rings drawn lie on the zone's edge", function()
    local t = task({ { 45, 6 }, { 45.3, 6 }, { 45.3, 6.4 } })
    for _, p in ipairs(t.points[1].rings[1]) do near(T.distance(45.3, 6, p.lat, p.lon), 500, 0.01) end
    local line = t.points[0].rings[1]
    near(T.distance(line[1].lat, line[1].lon, line[2].lat, line[2].lon), 2000, 0.01)
end)
