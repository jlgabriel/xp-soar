-- CUP and PLN files: the example tasks, with their lengths worked out apart (the angle between vectors), and damaged ones.
local T = part("task")
local rests = 0
local cup = part("cup", function() rests = rests + 1 end)
local pln = part("pln", cup, function() end)
local FT = 0.3048

local EXAMPLES = { -- metres of each leg
    ["installer/tasks/gap-short-triangle.cup"] = { "Gap short triangle", "Gap Tallard", 605, 24556.8, 24871.6, 20442.4 },
    ["installer/tasks/bitterwasser-triangle.cup"] = { "Bitterwasser triangle", "Bitterwasser", 1262, 36154.6, 42207.7, 59964.0 },
    ["installer/tasks/santiago-short-triangle.cup"] = { "Santiago short triangle", "Tobalaba", 650, 11504.0, 9294.7, 8671.1 },
}

test("the example tasks", function()
    for path, e in pairs(EXAMPLES) do
        local found = cup.read(bytes_of(path))
        same(#found.tasks, 1, path)
        same(#found.notes + #found.lost, 0, path .. ", notes")
        local t = T.make(found.tasks[1], path)
        same(t.name, e[1])
        same(t.points[0].name, e[2])
        same(t.points[0].elev, e[3])
        for i = 1, 3 do near(t.points[i].leg, e[3 + i], 0.5, e[1] .. ", leg " .. i) end
        near(t.total, e[4] + e[5] + e[6], 1)
    end
end)

test("zones, units, quotes, the date line, and a task that is lost says why", function()
    local found = cup.read(bytes_of("tests/tasks/zones.cup"))
    same(#found.tasks, 1)
    same(found.lost[1], "line 12: no waypoint Nowhere")
    assert(table.concat(found.notes, "\n"):find("line 7: options", 1, true) == nil)
    local t = T.make(found.tasks[1], "zones.cup")
    same(t.points[1].name, "East, over the date line")
    near(t.points[1].elev, 20 * FT, 1e-9)
    same(t.points[2].elev, nil, "no elevation given")
    near(t.points[1].leg, 21267.2, 0.1)
    near(t.points[2].leg, 56602.5, 0.1)
    same(t.points[0].zone, "line 6 km")
    same(t.points[1].zone, "sector 3 km")
    same(t.points[2].area.r2, 500)
    near(t.points[3].area.r1, 1852, 1e-9)
end)

test("a flight plan: heights in feet, sizes in metres, an assigned area", function()
    local found = pln.read(bytes_of("tests/tasks/minden-heights.pln"))
    same(#found.lost, 0)
    local def = found.tasks[1]
    local t = T.make(def, "minden.pln")
    same(t.name, "Minden, heights & an area")
    same(#def.points, 4)
    same(def.takeoff.name .. def.landing.name, "KMEVKMEV")
    local start, ridge, basin, finish = t.points[0], t.points[1], t.points[2], t.points[3]
    near(start.lat, 39.05, 1e-9) near(start.lon, -119.75, 1e-9)
    near(start.max, 9000 * FT, 1e-6)
    same(start.zone, "line 4 km")
    same(ridge.name, "Ridge")
    near(ridge.elev, 8000 * FT, 1e-6) near(ridge.max, 14000 * FT, 1e-6) near(ridge.min, 10000 * FT, 1e-6)
    same(ridge.zone, "cylinder 1.5 km")
    same(basin.zone, "cylinder 10 km")
    same(basin.min, nil)
    assert(t.remarks[1]:find("Basin", 1, true) and t.remarks[2]:find("1:30", 1, true))
    assert(finish.area.r1 == 2000 and finish.area.a1 == 90)
    near(t.total, 27798.7 + 43023.5 + 51287.3, 1)
end)

test("a flight plan with a place that is not understood is no shorter task", function()
    local bytes = bytes_of("tests/tasks/minden-heights.pln")
    local at = {} -- where the place of each waypoint begins
    for k in bytes:gmatch("()<WorldPosition>[NS]") do at[#at + 1] = k + #"<WorldPosition>" end
    same(#at, 6)
    local function spoiled(i) return pln.read(bytes:sub(1, at[i] - 1) .. "X" .. bytes:sub(at[i] + 1)) end
    for i, name in ipairs({ [2] = "Start", [3] = "Ridge", [4] = "Basin", [5] = "Finish" }) do
        local found = spoiled(i)
        same(#found.tasks, 0, name)
        same(found.lost[1], "place not understood: " .. name)
    end
    for i, left in pairs({ [1] = "landing", [6] = "takeoff" }) do -- the airfields before and after are no part of it
        local def = spoiled(i).tasks[1]
        same(#def.points, 4)
        same((def.takeoff or def.landing).name, "KMEV")
        same(def[left == "landing" and "takeoff" or "landing"], nil)
    end
end)

test("letters of older programs, line ends of any kind, and UTF-8 with its mark", function()
    local body = "name,code,country,lat,lon,elev\nPe\241a,P,CL,3300.000S,07000.000W,1m\nB,B,CL,3310.000S,07000.000W,1m\n"
        .. "-----Related Tasks-----\nT,,Pe\241a,B,Pe\241a,\n"
    local def = cup.read(body).tasks[1]
    same(def.points[1].name, "Pe\195\177a", "Windows-1252")
    same(#cup.read((body:gsub("\n", "\r\n"))).tasks, 1)
    same(#cup.read((body:gsub("\n", "\r"))).tasks, 1)
    same(cup.read("\239\187\191" .. body:gsub("\241", "\195\177")).tasks[1].points[1].name, "Pe\195\177a", "UTF-8")
end)

test("figures that are not figures", function()
    for _, bad in ipairs({ "3360.000S,07000.000W", "9100.000S,07000.000W", "3300.000X,07000.000W", "nan,inf", "0x10S,0x10W", "," }) do
        local found = cup.read("name,code,country,lat,lon,elev\nA,A,CL," .. bad .. ",1m\n")
        same(next(found.waypoints), nil, bad)
        same(#found.notes, 1, bad)
    end
    local w = cup.read("name,code,country,lat,lon,elev\nA,A,CL,3300.000S,07000.000W,1e999m\n").waypoints.A
    same(w.elev, nil, "an elevation without end")
end)

test("a flight plan that is not one is refused, in words", function()
    for bytes, why in pairs({
        [""] = "ends too soon", ["not a plan"] = "text outside", ["<a><b></a></b>"] = "do not match", ["<a>"] = "ends too soon", ["<a/>"] = "no flight plan",
        ["<!DOCTYPE x [<!ENTITY a 'b'>]><a>&a;</a>"] = "DOCTYPE", ["<a>&unknown;</a>"] = "entity", ["<a>\255</a>"] = "UTF%-8",
        [("<a>"):rep(60) .. ("</a>"):rep(60)] = "too deep", [("x"):rep(2000001)] = "too big",
    }) do
        local found = pln.read(bytes)
        same(#found.tasks, 0)
        assert(found.lost[1]:find(why), found.lost[1] .. ", and not " .. why)
    end
end)

test("the same plan in UTF-16", function()
    local plain = bytes_of("tests/tasks/minden-heights.pln"):gsub("\194\176", "\176")
    local wide = plain:gsub(".", "%0\0"):gsub("\r\0", "")
    same(#pln.read("\255\254" .. wide).tasks[1].points, 4)
end)

test("cut anywhere or with any byte changed, a file is never an error", function()
    local seed = 7
    local function random(n) seed = (seed * 16807) % 2147483647 return seed % n + 1 end
    for path, reader in pairs({ ["tests/tasks/zones.cup"] = cup, ["tests/tasks/minden-heights.pln"] = pln }) do
        local bytes = bytes_of(path)
        for _ = 1, 300 do
            local k = random(#bytes)
            for _, damaged in ipairs({ bytes:sub(1, k), bytes:sub(1, k - 1) .. string.char(random(256) - 1) .. bytes:sub(k + 1) }) do
                local found = reader.read(damaged)
                for _, def in ipairs(found.tasks) do
                    local t = T.make(def, path)
                    assert(t.total == t.total and t.total < 1e9)
                end
            end
        end
    end
end)

test("a big file is read a little at a time", function()
    local lines = { "name,code,country,lat,lon,elev" }
    for i = 1, 5000 do lines[#lines + 1] = string.format("W%d,,XX,%02d00.000N,00500.000E,1m", i, i % 80) end
    rests = 0
    cup.read(table.concat(lines, "\n"))
    same(rests, 50)
end)

test("the tasks folder of this computer: what is in it, and why there is nothing", function()
    if not jit then return end -- without LuaJIT there is no list of a folder, only index.txt
    local folder = part("taskfiles", ROOT .. "/tests/folder")
    same(table.concat(folder.list(), " "), "empty.cup good.cup")
    same(#cup.read(folder.read("good.cup")).tasks, 1)
    local bytes, why = folder.read("empty.cup")
    same(bytes, nil) same(why, "empty file")
    same(folder.read("notes.txt"), nil)
    local names
    names, why = part("taskfiles", ROOT .. "/tests/no such folder").list()
    same(names, nil) same(why, "there is no folder Output/xp-soar/tasks")
end)
