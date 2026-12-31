-- Whose task is followed with XP-Gliding there (both.lua, link.lua): XP-Gliding is made up here by its datarefs, as its nav/link.py writes them.
local X = assert(loadstring(bytes_of("tests/xplane.lua"), "@xplane.lua"))()
local GAP = { ["gap.cup"] = bytes_of("installer/tasks/gap-short-triangle.cup") }

local there -- XP-Gliding's datarefs, or nil: it is not there
local function text_of(name) return there[name] end
XPLMGetDatab = function(name, out, from, most)
    local s = text_of(name)
    local n = math.max(0, math.min(most, #s - from))
    for i = 1, n do out[i] = s:byte(from + i) end
    return n
end
XPLMSetDatai = function(name, v) if name == "ask" then there.asked = there.asked + 1 end end
local real_get = XPLMGetDatai
XPLMGetDatai = function(name) if there and type(there[name]) == "number" then return there[name] end return real_get(name) end

local function find(name)
    local short = name:match("^xp_gliding/link/(.*)$")
    return there and there[short] ~= nil and short or nil
end

local TASK = "task\t%d\t20000\ta.cup\t%s\n"
    .. "point\t0\tstart\t47.0\t11.0\t600\t-\t-\t0\tline 2 km\tHere\npoint\t1\tfinish\t47.2\t11.0\t600\t-\t-\t20000\tcylinder 500 m\tThere\n"
local function choose(rev, name, more) -- a task in use there: chosen, or only kept (more.chosen = 0); no name: none
    more = more or {}
    there.chosen = more.chosen or name and rev or 0
    there.task = name and TASK:format(rev, name) or "task\t" .. rev .. "\n"
    there.says = string.format("run\t%s\nflight\t%s.0\ntask_rev\t%d\ntasks_rev\t1\ntask_chosen\t%d\nadventure\t%d\n", more.run or "r1", more.run or "r1",
        rev, there.chosen ~= 0 and 1 or 0, more.adventure and 1 or 0)
        .. (name and "nav_index\t0\nnav_started\t1\ntarget_index\t0\n" or "")
end

local both, own
local function start()
    there = { version = 3, ask = 0, asked = 0, seq = 0, chosen = 0, state = "", task = "task\t0\n", tasks = "tasks\t1\t0\t-\n", says = "" }
    choose(0)
    own = X.start(GAP)
    local clock = function() return X.now end
    both = part("both", own, part("link", find, clock, print), clock, function() end)
    X.nav = both
end
local function go(seconds) -- XP-Gliding makes a new state each time, if it is there and not stopped
    for _ = 1, math.max(1, math.floor((seconds or 0.2) / 0.2 + 0.5)) do
        if there and not there.stopped then
            there.seq = there.seq + 1
            there.state = "seq\t" .. there.seq .. "\n" .. there.says
        end
        X.tick(0.2)
    end
end
local function name() return both.task and both.task.last and both.task.name or nil end
local function begin() -- its own task, over the start line
    local T, p = part("task"), own.task.points
    local course = T.bearing(p[0].lat, p[0].lon, p[1].lat, p[1].lon)
    for _, way in ipairs({ course + 180, course }) do
        X.sim.lat, X.sim.lon = T.destination(p[0].lat, p[0].lon, way, 10)
        go()
    end
    same(own.st.nav_started, 1, "begun")
end

test("its own until one is chosen there, and its own list again after it is cleared", function()
    start()
    go(1)
    same(both.theirs, nil) same(there.asked, 0, "asked for nothing")
    X.load(1)
    local mine = name()
    choose(1, "Kept", { chosen = 0 })
    go(1)
    same(name(), mine, "one only kept there")
    choose(2, "Theirs")
    go(1)
    same(both.theirs, true) same(name(), "Theirs")
    choose(3)
    go(1)
    same(both.theirs, nil) same(name(), nil, "cleared")
    same(#both.tasks.rows, 1, "its own list")
end)

test("one of its own being flown is left only by the pilot", function()
    start()
    go(1)
    X.load(1)
    begin()
    choose(1, "Theirs")
    go(1)
    same(both.theirs, nil) same(both.offer.task.name, "Theirs")
    go(31)
    same(both.offer, nil) same(own.st.nav_started, 1) same(both.theirs, nil, "nobody answered")
    choose(2, "Theirs")
    go(1)
    both.accept()
    same(both.theirs, nil, "not before XP-Gliding's next readings")
    go()
    same(name(), "Theirs") same(both.theirs, true)
    choose(2, "Theirs", { adventure = true })
    go()
    choose(3) -- the adventure is over, and XP-Gliding has no task of its own
    go()
    same(both.theirs, nil) same(both.st.nav_started, 0, "its own again, to be started")
end)

test("a yes is for the task that was on the screen, and for no other", function()
    local function offered()
        start()
        go(1)
        X.load(1)
        begin()
        choose(1, "Theirs")
        go(1)
        both.accept()
    end
    local function stayed(what)
        same(both.theirs, nil, what) same(own.st.nav_started, 1, what)
    end
    for what, change in pairs({
        another = function() choose(2, "Another") end,
        cleared = function() choose(2) end,
        gone = function() there = nil end,
        ["another start of XP-Gliding"] = function() choose(1, "Another", { run = "r2" }) end,
        ["no news"] = function() there.stopped = true end,
    }) do
        offered()
        change()
        go(3)
        stayed(what)
    end
    offered()
    go()
    same(both.theirs, true, "nothing changed")
end)

test("a task of its own loaded, or let go, is a no to the one offered", function()
    for _, act in ipairs({ function() X.ask("load", "1", tostring(own.tasks.rev), tostring(own.task.rev)) end, function() own.put_away() end }) do
        start()
        go(1)
        X.load(1)
        begin()
        choose(1, "Theirs")
        go(1)
        same(both.offer.task.name, "Theirs")
        act()
        go(3)
        same(both.theirs, nil) same(both.offer, nil)
        choose(2, "Another")
        go(1)
        same(name(), "Another", "a new choice there")
    end
end)

test("a no holds while XP-Gliding cannot be read, and is for that start of it", function()
    start()
    choose(1, "Theirs")
    go(1)
    local was = there
    there = nil
    go(3)
    same(both.lost.task.name, "Theirs")
    both.let_go()
    go(1)
    there = was
    go(3)
    same(both.theirs, nil, "the same choice")
    local asked = there.asked
    go(2)
    same(there.asked, asked, "and it is let rest")
    there = nil
    go(1)
    there = was
    choose(1, "Another", { run = "r2" })
    go(1)
    same(name(), "Another", "the same number, of another start")
    start()
    go(1)
    X.load(1)
    begin()
    choose(1, "Theirs")
    go(32)
    same(both.offer, nil)
    there = nil
    was.seq = 0 -- started again between two looks
    there = was
    choose(1, "Another", { run = "r2" })
    go(1)
    same(both.offer.task.name, "Another")
end)

test("another flight begun as XP-Gliding goes takes nothing of the one before", function()
    for _, gone in ipairs({ true, false }) do
        start()
        choose(1, "Theirs")
        go(1)
        there.seq = there.seq + 1 -- one more of the flight before, not read yet
        there.state = "seq\t" .. there.seq .. "\n" .. there.says
        if gone then there = nil else there.stopped = true end
        both.moved(false)
        go(3)
        same(both.theirs, nil) same(both.lost, nil)
    end
end)

test("the link lost keeps the way, and nothing else; the same flight takes it up", function()
    start()
    choose(1, "Theirs")
    go(1)
    there.stopped = true
    go(1)
    same(both.on, true, "a second without news")
    go(2)
    same(both.on, false) same(both.st, nil) same(both.lost.task.name, "Theirs")
    there.stopped = false
    go()
    same(both.lost, nil) same(name(), "Theirs")
    there.says = "" -- turned off in its menu
    there.state, there.stopped = "", true
    there.seq = there.seq + 1
    go()
    same(both.lost.task.name, "Theirs") same(both.st, nil)
    both.let_go()
    go(1)
    same(both.lost, nil) same(both.theirs, nil) same(name(), nil)
    there.stopped = false
    choose(1, "Theirs")
    go(1)
    same(both.theirs, nil, "let go of")
    choose(2, "Another")
    go(1)
    same(name(), "Another")
end)

test("a long stop of X-Plane is not a link lost", function()
    start()
    choose(1, "Theirs")
    go(1)
    there.stopped = true
    X.tick(20)
    same(both.on, true) same(both.lost, nil)
end)

test("another flight, or another start of XP-Gliding, with the link lost", function()
    start()
    choose(1, "Theirs")
    go(1)
    there.stopped = true
    go(3)
    both.moved(false)
    same(both.theirs, nil) same(both.lost, nil)
    there.stopped = false
    go(1)
    same(name(), "Theirs")
    there.stopped = true
    go(3)
    there.stopped = false
    choose(1, "Theirs", { run = "r2", chosen = 0 })
    go(1)
    same(both.theirs, true, "the same task, kept there")
    there.stopped = true
    go(3)
    there.stopped = false
    choose(1, "Some other day's", { run = "r3", chosen = 0 })
    go(1)
    same(both.theirs, nil)
end)

test("an XP-Gliding with a link of another version is not there", function()
    start()
    there.version = 4
    choose(1, "Theirs")
    go(1)
    same(both.theirs, nil) same(there.asked, 0)
end)

XPLMGetDatai = real_get
