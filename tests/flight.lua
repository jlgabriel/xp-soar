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
