-- Whole flights in a made-up X-Plane: from the file in the folder to the finish, through nav.lua, as the instrument runs it.
local X = assert(loadstring(bytes_of("tests/xplane.lua"), "@xplane.lua"))()
local T = part("task")
local POLAR = { cubic = { 0.4, 0, 0.0008, 0 }, slow = 20, fast = 70, mass = 500 } -- sink 0.4 + 0.0008 v^2
local function example(name) return bytes_of("installer/tasks/" .. name .. ".cup") end

local function stand(p, bearing, metres) X.sim.lat, X.sim.lon = T.destination(p.lat, p.lon, bearing, metres) end

-- Straight to a place at v m/s through the air, which goes as X.sim says, a second at a time, sinking as the polar says; one more look on getting there.
local function fly_to(lat, lon, v, sink)
    local s = X.sim
    while true do
        local left, course = T.distance(s.lat, s.lon, lat, lon), T.bearing(s.lat, s.lon, lat, lon)
        if left < 0.01 then return end
        local e, n = math.sin(math.rad(course)), math.cos(math.rad(course))
        local with, across = s.wind_x * e - s.wind_z * n, s.wind_x * n + s.wind_z * e -- the wind along and to the right; z goes south
        local ground = math.sqrt(v * v - across * across) + with
        local dt = math.min(1, left / ground)
        s.tas, s.ias, s.vy = v, v / 0.514444, -sink
        s.vx, s.vz = ground * e, -ground * n
        s.lat, s.lon = T.destination(s.lat, s.lon, course, ground * dt)
        s.height = s.height - sink * dt
        X.tick(dt)
    end
end

for file, total in pairs({ ["gap-short-triangle"] = 69870.8, ["bitterwasser-triangle"] = 138326.3, ["santiago-short-triangle"] = 29469.8 }) do
    test("a whole task flown: " .. file, function()
        local nav = X.start({ [file .. ".cup"] = example(file) }, { polar = POLAR, mc = 1 })
        X.tick(0)
        same(#nav.tasks.rows, 1)
        X.load(1)
        local task = nav.task
        near(task.total, total, 1)
        local v = math.sqrt((0.4 + 1) / 0.0008) -- MacCready's speed at 1 m/s, and its sink
        local sink = 0.4 + 0.0008 * v * v
        stand(task.points[0], T.bearing(task.points[0].lat, task.points[0].lon, task.points[1].lat, task.points[1].lon) + 180, 1000)
        X.sim.height = 9000
        X.tick(1)
        same(nav.st.nav_armed, 1, "behind the start")
        nav.ask("target", "3") -- looking at the finish
        fly_to(task.points[0].lat, task.points[0].lon, v, sink)
        X.tick(0)
        local said, height, time
        for i = 1, 3 do
            fly_to(task.points[i].lat, task.points[i].lon, v, sink)
            if i == 1 then said, height, time = nav.st, X.sim.height, X.sim.time end
        end
        near(said.target_index, 3, 0)
        -- what it said over the first point, against what was flown: the finish is 500 m before its centre, the arrival at the centre
        near(said.target_ddh_m, X.sim.height - task.points[3].elev, 1, "arrival")
        near(said.target_ttg_s, X.sim.time - time, 1, "time to go")
        near(height - X.sim.height, sink * (X.sim.time - time), 0.01)
        same(nav.st.nav_finished, 1)
        near(nav.st.nav_task_s, (total - 500) / v, 1.5, "the task's time, to the finish's edge")
        near(nav.st.nav_task_speed_ms, total / ((total - 500) / v), 0.05, "and its speed")
    end)
end

local GAP = { ["gap.cup"] = example("gap-short-triangle") }
local function loaded(settings)
    local nav = X.start(GAP, settings or { polar = POLAR })
    X.tick(0)
    X.load(1)
    return nav, nav.task
end
local function begin(task) -- over the start line
    stand(task.points[0], 86, 20) -- the first leg goes west
    X.tick(1)
    stand(task.points[0], 266, 20)
    X.tick(1)
end

test("two legs in wind from the south-west, each at the speed it asks for, end at the height and time it said", function()
    local nav, task = loaded()
    stand(task.points[1], 90, 10)
    X.sim.wind_x, X.sim.wind_z, X.sim.height = 7, -5, 5000 -- to the east and to the north
    X.ask("step", "+1") X.ask("step", "+1")
    X.tick(1)
    X.ask("target", "1")
    same(nav.st.nav_index .. " " .. nav.st.target_index, "2 3")
    local said, time = nav.st, X.sim.time
    for i = 2, 3 do
        nav.ask("follow") X.tick(0)
        local v = nav.st.target_glide_ias_ms -- for the leg to the point flown to
        fly_to(task.points[i].lat, task.points[i].lon, v, 0.4 + 0.0008 * v * v)
    end
    near(said.target_ddh_m, X.sim.height - 605, 1, "arrival")
    near(said.target_ttg_s, X.sim.time - time, 1, "time")
end)

test("the arrival is over the point's elevation, or its zone's least height", function()
    local nav, task = loaded()
    stand(task.points[0], 86, 1000)
    X.sim.height = 2000
    X.tick(1)
    near(nav.st.target_dh_m, 2000 - 605, 1e-6)
    near(nav.st.target_req_ld, 1000 / (2000 - 605), 1e-3)
    nav = X.start({ ["m.pln"] = bytes_of("tests/tasks/minden-heights.pln") }, { polar = POLAR })
    X.tick(0) X.load(1)
    X.ask("target", "1")
    X.sim.height = 3500
    stand(nav.task.points[0], 180, 100)
    X.tick(1)
    near(nav.st.target_req_ld, nav.st.target_dist_m / (3500 - 10000 * 0.3048), 1e-6)
end)

test("without a polar the rest goes on", function()
    local nav, task = loaded({})
    begin(task)
    same(nav.st.nav_started, 1) same(nav.st.target_ddh_m, nil) same(nav.st.has_polar, 0)
    assert(nav.st.target_dist_m > 20000)
end)

test("a task being flown is not lost to one touch, and is to a confirmed one", function()
    local nav, task = loaded()
    begin(task)
    X.load(1)
    same(nav.st.nav_started, 1) same(nav.tasks.note, "Not loaded: your task has just begun.")
    X.ask("load", "1", tostring(nav.tasks.rev), tostring(nav.st.task_rev))
    same(nav.st.nav_started, 0)
end)

test("a request for a task that is no longer the one in use does nothing", function()
    local nav, task = loaded()
    local old = tostring(nav.st.task_rev)
    X.load(1)
    X.ask("clear", old) same(nav.st.nav_index, 0, "still there")
    X.ask("step", "+1", old, "0") same(nav.st.nav_index, 0)
    X.ask("clear", tostring(nav.st.task_rev)) same(nav.st.nav_index, nil)
end)

test("a new flight begins the task again; what was asked in the old one is not done", function()
    local nav, task = loaded()
    begin(task)
    same(nav.st.nav_index, 1)
    nav.ask("step", "+1")
    nav.moved()
    X.sim.time = 0
    X.tick(0)
    same(nav.st.nav_index, 0) same(nav.st.nav_started, 0)
end)

test("a pause, a replay and readings that are not numbers take nothing", function()
    local nav, task = loaded()
    stand(task.points[0], 86, 20) X.tick(1)
    X.sim.replay = 1 stand(task.points[0], 266, 20) X.tick(1)
    same(nav.st.nav_started, 0, "in a replay")
    X.sim.replay = 0
    stand(task.points[0], 86, 20) X.tick(5)
    X.sim.lat = 0 / 0 X.tick(1)
    same(nav.st.nav_index, nil)
    stand(task.points[0], 266, 20) X.tick(1)
    same(nav.st.nav_started, 0, "the line was not seen crossed")
    begin(task) same(nav.st.nav_started, 1)
end)

local function by_the_start(task, metres) stand(task.points[0], metres < 0 and 86 or 266, math.abs(metres)) end -- behind it below zero

test("loaded in a pause, or kept from the last flight, the first step over the line is the start", function()
    local nav, task = loaded()
    by_the_start(task, -3) X.tick(0.2)
    X.sim.paused = 1 X.load(1)
    X.sim.paused = 0 by_the_start(task, 3) X.tick(0.2)
    near(nav.st.nav_task_s, 0.1, 0.001)
    nav.stop()
    nav = X.start(GAP, { polar = POLAR })
    by_the_start(task, -3) X.tick(0)
    same(nav.st.nav_armed, 1)
    by_the_start(task, 3) X.tick(0.2)
    near(nav.st.nav_task_s, 0.1, 0.001)
end)

test("moved over the line in a pause is no start, and the flight goes on from there", function()
    for _, load_in_it in ipairs({ false, true }) do
        local nav, task = loaded()
        by_the_start(task, -3) X.tick(0.2)
        X.sim.paused = 1 X.tick(0)
        if load_in_it then X.load(1) end
        by_the_start(task, 10) X.tick(0)
        X.sim.paused = 0 by_the_start(task, 16) X.tick(0.2)
        same(nav.st.nav_started, 0)
        X.sim.paused = 1 X.tick(0)
        by_the_start(task, -3) X.tick(0)
        X.sim.paused = 0 by_the_start(task, 3) X.tick(0.2)
        near(nav.st.nav_task_s, 0.1, 0.001, "put behind it, and flown over it")
    end
end)

test("the line crossed just before a pause counts", function()
    local nav, task = loaded()
    by_the_start(task, -3) X.tick(0.2)
    X.sim.paused = 1 by_the_start(task, 2) X.tick(0.2) -- X-Plane's clock and the place stop together, after the last look
    near(nav.st.nav_task_s, 0.08, 0.001, "at once, in the pause")
    X.load(1)
    same(nav.task, task, "and one touch does not lose it") same(nav.tasks.note ~= nil, true)
    X.tick(0) near(nav.st.nav_task_s, 0.08, 0.001, "the clock stands")
    X.sim.paused = 0 by_the_start(task, 8) X.tick(0.2)
    near(nav.st.nav_task_s, 0.28, 0.001)
end)

test("put near a cloud the task's clock goes on, also after the glider was moved in a pause", function()
    for _, how in ipairs({ "flying", "paused", "moved", "moved twice", "a reading lost" }) do
        local nav, task = loaded()
        by_the_start(task, -3) X.tick(0.2) by_the_start(task, 3) X.tick(0.2)
        for _ = 1, 30 do X.tick(1) end
        near(nav.st.nav_task_s, 30.1, 0.001)
        if how ~= "flying" and how ~= "a reading lost" then X.sim.paused = 1 X.tick(0) end
        if how:find("moved") then by_the_start(task, 103) X.tick(0) end
        if how == "moved twice" then by_the_start(task, 500) X.tick(0) end
        nav.moved(true)
        X.sim.time = 0 X.sim.lat = X.sim.lat + 0.05
        local lat = X.sim.lat
        if how == "a reading lost" then X.sim.lat = 0 / 0 end
        X.tick(0) X.sim.lat = lat X.tick(0)
        X.sim.paused = 0 X.tick(1)
        near(nav.st.nav_task_s, 31.1, 0.001, how) same(nav.st.flight, 1) same(nav.st.nav_index, 1)
    end
end)

local function slowly(f) -- files gone on with once at each refresh, whatever this computer's speed
    local clock, was = 0, os.clock
    os.clock = function() clock = clock + 0.003 return clock end
    local ok, why = pcall(f)
    os.clock = was
    if not ok then error(why, 0) end
end

local extra = {}
for i = 1, 240 do extra[i] = string.format("Field%d,,FR,4427.212N,00602.191E,605m,5", i) end
local LONG = GAP["gap.cup"]:gsub("%-%-%-%-%-Related Tasks", function() return table.concat(extra, "\n") .. "\n-----Related Tasks" end, 1)

test("long files are read in any interpreter", function()
    local nav = X.start({ ["a.cup"] = LONG, ["b.pln"] = bytes_of("tests/tasks/minden-heights.pln") .. ("<!-- -->\n"):rep(300) })
    X.tick(0)
    same(#nav.tasks.rows .. " " .. #nav.tasks.bad, "2 0")
    X.load(1) same(nav.task.name, "Gap short triangle")
end)

test("a load still being read is not done in the next flight, nor after the task was unloaded", function()
    if not jit then return end -- plain Lua reads it in one go
    for _, what in ipairs({ "new flight", "unloaded", "neither" }) do
        local nav = X.start({ ["a.cup"] = example("santiago-short-triangle"), ["b.cup"] = LONG })
        X.tick(0) X.load(1)
        slowly(function()
            nav.ask("load", "2", tostring(nav.tasks.rev))
            nav.follow()
            assert(nav.busy and nav.task.name == "Santiago short triangle", "it should still be reading")
            if what == "new flight" then nav.moved() X.sim.time = 0 elseif what == "unloaded" then nav.ask("clear") end
            X.tick(0)
        end)
        same(tostring(nav.task.name), ({ ["new flight"] = "Santiago short triangle", unloaded = "nil", neither = "Gap short triangle" })[what], what)
        same(nav.tasks.note, nil)
    end
end)

test("a load of the flight before is not done, whatever X-Plane gives as the new flight begins", function()
    if not jit then return end -- plain Lua reads it in one go
    for _, how in ipairs({ "lat", "lon", "height", "time", "replay", "put near a cloud next" }) do
        local nav = X.start({ ["a.cup"] = example("santiago-short-triangle"), ["b.cup"] = LONG })
        X.tick(0) X.load(1)
        slowly(function()
            nav.ask("load", "2", tostring(nav.tasks.rev))
            nav.follow()
            assert(nav.busy and nav.task.name == "Santiago short triangle", "it should still be reading")
        end)
        nav.moved()
        X.sim.time = 0
        local lost = X.sim[how] and how or "lat"
        local was = X.sim[lost]
        X.sim[lost] = how == "replay" and 1 or 0 / 0
        if how == "put near a cloud next" then nav.moved(true) end
        X.tick(0) -- the file is read to its end here
        X.sim[lost] = was
        X.tick(0)
        same(nav.st.flight .. " " .. nav.task.name, "2 Santiago short triangle", how)
        X.load(2) same(nav.task.name, "Gap short triangle", how .. ", asked in the new flight")
    end
end)

test("an elevation corrected in the file is the one used, with the list read before", function()
    local files = { ["a.cup"] = GAP["gap.cup"] }
    local nav = X.start(files)
    X.tick(0)
    files["a.cup"] = GAP["gap.cup"]:gsub("605%.0m", "650.0m")
    X.load(1)
    same(nav.task.points[0].elev, 650)
end)

test("put somewhere else while the readings were not numbers, or in a pause, is no climb", function()
    for _, how in ipairs({ "lost", "paused" }) do
        local nav = X.start({}, {})
        X.circling = 1
        for _ = 1, 15 do X.tick(1) end
        same(nav.st.thm_ms, 0)
        if how == "lost" then
            X.sim.lat = 0 / 0 X.tick(0.2)
            X.sim.lat, X.sim.height = 1, 2500
        else
            X.sim.paused = 1 X.tick(0)
            X.sim.height = 1550 X.tick(0)
            X.sim.paused = 0
        end
        for _ = 1, 15 do X.tick(1) same(nav.st.thm_ms or 0, 0, how) end
    end
end)

test("one lost reading does not break a climb", function()
    local nav = X.start({}, {})
    X.circling = 1
    for i = 1, 40 do
        X.sim.height = X.sim.height + 0.4
        X.sim.lat = i == 20 and 0 / 0 or 0
        X.tick(0.2 * 2)
    end
    near(nav.st.thm_gain_m, 39 * 0.4, 1e-6)
end)

test("the task and MacCready are there at the next flight, unless the file's task changed", function()
    local nav = loaded()
    X.air.own.mc = 2.5
    X.tick(1)
    nav.stop()
    nav = X.start(GAP, { polar = POLAR, mc = 1 })
    X.tick(0)
    same(nav.task.name, "Gap short triangle") same(X.air.own.mc, 2.5)
    nav.stop()
    nav = X.start({ ["gap.cup"] = (GAP["gap.cup"]:gsub("4417.188N", "4417.189N")) }, { polar = POLAR })
    X.tick(0)
    same(nav.task.last, nil)
end)

test("a gust is no climb: total energy with the speed through the air", function()
    local nav = X.start({}, {})
    X.circling = 1
    X.tick(1)
    for i = 1, 60 do -- 1 m/s up, the wind and the glider's own speed over the ground changing together
        X.sim.height = X.sim.height + 1
        X.sim.wind_z = i % 7
        X.sim.vz = -30 + X.sim.wind_z
        X.tick(1)
    end
    near(nav.st.thm_ms, 1, 0.02)
end)

test("a damaged file is told of and the others stay", function()
    local nav = X.start({ ["a.cup"] = GAP["gap.cup"], ["b.pln"] = "nothing", ["c.cup"] = "" }, {})
    X.tick(0)
    same(#nav.tasks.rows, 1) same(#nav.tasks.bad, 2)
end)
