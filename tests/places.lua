-- The known places: X-Plane's airfields round the glider, and the pilot's own.
local X = assert(loadstring(bytes_of("tests/xplane.lua"), "@xplane.lua"))()
local T = part("task")
local OWN = "xp/Output/xp-soar/map_points.txt"

local function start(airports, own, first)
    X.airports, X.files[OWN] = airports, own
    return part("places", { root = "xp\\", log = function() end, start = function() return first or 1 end, way = function(a, b, c, d) return T.distance(a, b, c, d), T.bearing(a, b, c, d) end })
end
local function go(p, lat, lon) repeat p.follow(lat, lon) until not p.busy end
local function names(p)
    local out = {}
    for _, q in ipairs(p.list) do out[#out + 1] = q.name end
    return table.concat(out, " ")
end

test("the nearest first, in any country, without heliports, water or closed ones", function()
    for _, at in ipairs({ { 44.45, 6.04 }, { -23.9, 18 }, { -33.4, -70.6 }, { 65, -150 }, { 0, 0 } }) do
        local lat, lon = at[1], at[2]
        local p = start({ { lat + 0.3, lon, "FAR", "Far" }, { lat + 0.01, lon, "HELI", "[H] Hospital" }, { lat, lon + 0.1, "NEAR", "Near" }, { lat, lon, "OLD", "[X] Closed" },
            { lat, lon, "SEA", "[S] Bay" }, { lat + 5, lon, "AWAY", "Another country" }, { lat - 0.2, lon, "XLF00A7", "Saint Etienne en D\195\169voluy" } })
        go(p, lat, lon)
        same(names(p), "NEAR Saint Etienne FAR")
        same(p.goal.name, "NEAR")
        near(p.goal.deg, 90, 0.2)
    end
end)

test("a long name is cut between words", function()
    local p = start({ { 45, 6, "XLF00A9", "Colombe d'Eyguians" }, { 45, 6.1, "XLF009W", "La Motte du Caire" }, { 45, 6.2, "", "Llanfairpwllgwyngyll" }, { 45, 6.3, "XX00001", "Fourteen chars" } })
    go(p, 45, 6)
    same(names(p), "Colombe La Motte du Llanfairpwllgw Fourteen chars")
end)

test("over the date line", function()
    local p = start({ { -17, -179.95, "NFNX", "" }, { -17, 179.5, "NFNY", "" } })
    go(p, -17, 179.98)
    same(names(p), "NFNX NFNY")
    near(p.list[1].m, 0.07 * 111194.93 * math.cos(math.rad(17)), 1)
end)

test("the pilot's own points, with one twice, one without a name and lines that are not points", function()
    local p = start({ { 45, 6, "LFAA", "" }, { 45.03, 6, "LFBB", "" } }, "\239\187\191; mine\n45.001 6 Home field\r\n45.02 6\n1.2.3 6 broken\n95 6 nowhere\n45.05 6 Pe\195\177a\n")
    go(p, 45, 6)
    same(names(p), "Home field  LFBB Pe\195\177a")
    p.choose(1) same(p.goal.name, "LFBB", "past the one without a name")
    p.choose(1) p.choose(1) same(p.goal.name, "Home field", "and round")
    p.choose(-1) same(p.goal.name, "Pe\195\177a")
end)

test("the pilot's point at a runway's end is its airfield, by its name", function()
    local p = start({ { 45, 6, "LFAA", "" }, { 45.01, 6.01, "LFBB", "" } }, "45.012 6 LFAA\n")
    go(p, 45, 6)
    same(names(p), "LFAA LFBB") near(p.list[1].lat, 45.012, 0)
end)

test("a new flight near the last flies to the nearest again, and a flight that goes on keeps the pilot's choice", function()
    local p = start({ { 0, 0, "AAAA", "" }, { 0.05, 0, "BBBB", "" }, { 0.1, 0, "CCCC", "" } })
    go(p, 0, 0) p.choose(1) p.choose(1)
    go(p, 0.05, 0) same(p.goal.name, "CCCC")
    p.moved() go(p, 0.05, 0) same(p.goal.name, "BBBB")
end)

test("a place chosen outlasts a replay, or a glider put 22 km away, whatever start_point says", function()
    for _, first in ipairs({ 1, 0 }) do
        local p = start({ { 0, 0, "AAAA", "" }, { 0.2, 0, "BBBB", "" }, { 0.4, 0, "CCCC", "" } }, nil, first)
        go(p, 0, 0) p.choose(-1) same(p.goal.name, "CCCC")
        go(p, 0.2, 0) same(p.goal.name, "CCCC") near(p.goal.m, 0.2 * 111194.93, 1)
        go(p, 0, 0) same(p.goal.name, "CCCC")
        p.moved() go(p, 0.2, 0) same(p.goal and p.goal.name, first == 1 and "BBBB" or nil)
    end
end)

test("the next is by the distance now, not when they were last put in order", function()
    local p = start({ { 0, 0, "AAAA", "" }, { -0.02, 0, "BBBB", "" }, { 0.03, 0, "CCCC", "" } })
    go(p, 0, 0)
    for i = 1, 10 do go(p, i * 0.001, 0) end -- 1.1 km on: B is at 3.3 km and C at 2.2
    p.choose(1) same(p.goal.name, "CCCC")
    p.choose(1) same(p.goal.name, "BBBB")
    p.choose(-1) same(p.goal.name, "CCCC")
    p.follow(0 / 0, 0) p.choose(1) same(p.goal.name, "BBBB", "without a place, in the order there was")
end)

test("begun where there is no airfield, the first that comes near", function()
    local p = start({ { 1.5, 0, "AAAA", "" } })
    go(p, 0, 0) same(p.goal, nil)
    for i = 1, 6 do go(p, i * 0.1, 0) end
    same(p.goal.name, "AAAA")
end)

test("no file and no airports: nothing, and no error", function()
    local p = start({})
    go(p, 45, 6) p.choose(1) p.choose(-1)
    same(#p.list, 0) same(p.goal, nil)
end)

test("start_point = 0: none until one is asked for", function()
    local p = start({ { 45, 6, "LFAA", "" }, { 45.1, 6, "LFBB", "" } }, nil, 0)
    go(p, 45, 6) same(p.goal, nil)
    p.choose(-1) same(p.goal.name, "LFBB")
end)

test("the one flown to is the flight's: far away, or put somewhere else in it, it stays; in a new flight, the nearest there", function()
    local p = start({ { 45, 6, "LFAA", "" }, { 49, 6, "LFZZ", "" }, { -33, -70, "SCAA", "" } })
    go(p, 45, 6)
    for lat = 45, 49, 0.05 do go(p, lat, 6) end
    same(p.goal.name, "LFAA") near(p.goal.m, 4 * 111194.93, 6000) same(names(p), "LFZZ LFAA")
    go(p, -33.1, -70) same(p.goal.name, "LFAA") same(names(p), "SCAA LFAA")
    p.choose(1) same(p.goal.name, "SCAA", "the next after the furthest is the nearest")
    go(p, 45, 6) same(p.goal.name, "SCAA") same(names(p), "LFAA SCAA")
    p.moved() go(p, 45, 6) same(p.goal.name, "LFAA") same(names(p), "LFAA")
end)

test("only the 50 nearest of a crowd, and the search goes a little at a time", function()
    local crowd = {}
    for i = 1, 39000 do crowd[i] = { 45 + (i * 7919 % 1000) / 1000, 6 + (i * 104729 % 1000) / 1000, "A" .. i % 1000, "" } end
    local p = start(crowd)
    p.follow(45, 6)
    same(p.busy, true)
    go(p, 45, 6)
    same(#p.list, 50)
    for i = 2, 50 do assert(p.list[i].m >= p.list[i - 1].m - 5) end
end)

test("a reading that is not a number is not shown as a distance", function()
    local p = start({ { 45, 6, "LFAA", "" } })
    go(p, 45, 6)
    p.follow(0 / 0, 6)
    assert(p.goal.m ~= p.goal.m)
    p.follow(45.1, 6) near(p.goal.m, 11119.5, 1)
end)

test("a name cut in the middle of a letter", function()
    local p = start({ { 45, 6, "LONGID7", "Aerodrome d\195" }, { 45, 6.1, "LONGID8", "\255\254x" } })
    go(p, 45, 6)
    same(names(p), "Aerodrome d x")
end)
