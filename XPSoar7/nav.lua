-- XP-Soar 7 on its own: the tasks folder, the task, its progress, the final glide and the climbs,
-- worked out here and not by XP-Gliding. The rest of the instrument sees what link.lua would give it, by the same names: st, task,
-- tasks, ask() and follow(). There is one owner of the task at a time: this file, or XP-Gliding while the pilot has a task
-- chosen there (both.lua).
--
-- The folder is Output/xp-soar/tasks, shared by the pilot's gliders. It is read when the instrument starts, on entering the
-- page of tasks and with REFRESH; never while drawing. The files are gone through a little at each refresh of the screen, and
-- the new list takes the old one's place only when it is whole. What was chosen is kept in Output/xp-soar/xpsoar7.txt.

return function(S)

local config, sim, log, air = S.config, S.sim, S.log, S.air
local L = { on = true, run = "own" }
local WORK_S = 0.002           -- of each refresh, for the files
local REFUSED_S, TAKEN_S = 15, 8
local JUMP_MS, GAP_S, HELD_M = 150, 2, 1 -- the last: in a pause the glider does not move at all
local GRAVITY = 9.80665
local GONE = "That task is no longer in its file: choose again."
local BEGUN = "Not loaded: your task has just begun."  -- short: there is one line for it
local OTHER = "Not loaded: the task in use has changed."

local fs = S.load_part("taskfiles", S.root)
-- LuaJIT, which is what flies, can rest inside a pcall. Plain Lua 5.1 cannot, and reads the files in one go.
local trial = coroutine.create(function() pcall(coroutine.yield) end)
coroutine.resume(trial)
local can_rest = coroutine.status(trial) == "suspended"
local function rest() if can_rest then coroutine.yield() end end
local readers = {}
readers.cup = S.load_part("cup", rest)
readers.pln = S.load_part("pln", readers.cup, rest)
local T = S.load_part("task")
local G = S.load_part("glide", T.distance)

local progress, task_rev, tasks_rev, flight, seq = nil, 1, 0, 1, 0
local ratio, climbs = G.ratio(), G.climbs()
local note                      -- for the next list
local told = {}                 -- refused, taken: { t, what }

local function finite(v) return v == v and math.abs(v) < math.huge end

-----------------------------------------------------------------------------
-- What is kept from one flight to the next: the task by its file and what it is, and the MacCready
-----------------------------------------------------------------------------

local SAVE_AFTER_S = 3
local kept_name = S.root:gsub("\\", "/"):gsub("/+$", "") .. "/Output/xp-soar/xpsoar7.txt"
local kept, save_at = {}, nil

local function mark(text) -- a short stand-in for a key: two sums over its bytes
    local a, b = 1, 0
    for i = 1, #text do
        a = (a * 31 + text:byte(i)) % 2147483629
        b = (b * 131 + text:byte(i)) % 2147483587
    end
    return string.format("%08x%08x", a, b)
end

local function read_kept()
    local f = io.open(kept_name, "r")
    if not f then return end
    for line in f:lines() do
        local k, v = line:match("^(%w+) = (.-)\r?$")
        if k then kept[k] = v end
    end
    f:close()
end

local function save()
    save_at = nil
    local f, why = io.open(kept_name, "w")
    if not f then log("the task chosen is not kept for the next flight: " .. tostring(why)) return end
    for _, k in ipairs({ "file", "task", "mc" }) do if kept[k] then f:write(k, " = ", kept[k], "\n") end end
    f:close()
end

local function keep(k, v)
    if kept[k] == v then return end
    kept[k], save_at = v, S.clock() + SAVE_AFTER_S
end

-----------------------------------------------------------------------------
-- The files, a piece at a time
-----------------------------------------------------------------------------

local work, job, waiting = nil, nil, {} -- a coroutine and what it does; and what is to be done after it
local goes, longest = 0, 0              -- how many times it was gone on with, and the seconds of the longest

local function read_file(name) -- its tasks, or nil and why
    local bytes, why = fs.read(name)
    if not bytes then return nil, why end
    return readers[name:sub(-3):lower()].read(bytes)
end

local function read_list()
    local names, why = fs.list()
    local list = { rows = {}, bad = {}, loaded = 0 }
    if not names then
        list.note = why
        names = {}
    end
    for _, name in ipairs(names) do
        rest()
        local ok, found, reason = pcall(read_file, name)
        if not ok then
            log(name .. ": " .. tostring(found))
            found, reason = nil, "not read"
        end
        if not found then list.bad[#list.bad + 1] = { file = name, why = reason }
        else
            local seen = {}
            for i, def in ipairs(found.tasks) do
                local key = T.key(def)
                seen[key] = (seen[key] or 0) + 1
                list.rows[#list.rows + 1] = { file = name, index = i, key = key, id = name .. "\t" .. seen[key] .. "\t" .. key,
                    name = T.title(def), points = #def.points, total = T.total(def) }
            end
            for _, text in ipairs(found.lost) do list.bad[#list.bad + 1] = { file = name, why = text } end
            if #found.tasks == 0 and #found.lost == 0 then list.bad[#list.bad + 1] = { file = name, why = "no tasks in this file" } end
        end
    end
    tasks_rev = tasks_rev + 1
    list.rev, list.note, note = tasks_rev, note or list.note, nil
    L.tasks = list
    log(string.format("tasks folder read: %d files, %d tasks, %d not read, in %d refreshes of the screen, %.0f ms the longest%s", #names, #list.rows,
        #list.bad, goes + 1, longest * 1000, list.note and "; " .. list.note or ""))
    for _, b in ipairs(list.bad) do log("not read: " .. b.file .. ": " .. b.why) end
end

local function set_task(task)
    task_rev = task_rev + 1
    if task then task.rev = task_rev end
    L.task, progress, told = task or { rev = task_rev, points = {}, remarks = {} }, task and T.progress(task), {}
end

local function why_not_over(over) -- over: the task the pilot said yes to replace, or nil
    if not progress then return nil end
    if over then return over ~= task_rev and OTHER or nil end
    return progress.started and not progress.finished and BEGUN or nil
end

-- file, index and key: of the row chosen, whose file is read again. kept_mark: of a task kept from the last flight instead.
-- wanted(): is it still, once the file is read?
local function load_task(file, index, key, over, kept_mark, wanted)
    local found, why = read_file(file)
    if wanted and not wanted() then log("task not loaded, " .. file .. ": no longer asked for") return end
    local at
    for i, def in ipairs(found and found.tasks or {}) do
        local k = T.key(def)
        if (k == key or kept_mark and mark(k) == kept_mark) and (not at or i == index) then at = i end
    end
    if not at then
        log("task not loaded, " .. file .. ": " .. tostring(why or "no longer as it was"))
        return GONE
    end
    local task = T.make(found.tasks[at], file)
    local no = why_not_over(over) -- asked now and not before: the file took its time
    if no then return no end
    set_task(task)
    for _, text in ipairs(found.notes) do log(file .. ", " .. text) end
    log(string.format("task %s from %s: %d points, %.1f km", task.name, file, task.last + 1, task.total / 1000))
    keep("file", file) keep("task", mark(task.key))
    return nil, true
end

local function begin_work(f) waiting[#waiting + 1] = f end
local function listing() -- being read, or about to be?
    if work and job == read_list then return true end
    for _, f in ipairs(waiting) do if f == read_list then return true end end
end

local function go_on() -- true: there is more to do
    if not work and #waiting == 0 then return false end
    local began = os.clock()
    local stop = began + WORK_S
    repeat
        if not work then
            job = table.remove(waiting, 1)
            if not job then return false end
            work, goes, longest = coroutine.create(job), 0, 0
        end
        local ok, why = coroutine.resume(work)
        if not ok then log("the tasks folder: " .. tostring(why)) end
        if coroutine.status(work) == "dead" then work = nil end
    until os.clock() >= stop
    goes, longest = goes + 1, math.max(longest, os.clock() - began)
    return work ~= nil or #waiting > 0
end

-----------------------------------------------------------------------------
-- The flight
-----------------------------------------------------------------------------

local now, last, second = {}, nil, nil -- this sample, the one before, and when the glide ratio had its last one

local function read_flight()
    now.t, now.lat, now.lon = XPLMGetDataf(sim.time), XPLMGetDatad(sim.lat), XPLMGetDatad(sim.lon)
    now.msl, now.tas = XPLMGetDatad(sim.height), XPLMGetDataf(sim.tas)
    now.vx, now.vy, now.vz = XPLMGetDataf(sim.vx), XPLMGetDataf(sim.vy), XPLMGetDataf(sim.vz)
    now.wx, now.wy, now.wz = XPLMGetDataf(sim.wind_x), XPLMGetDataf(sim.wind_y), XPLMGetDataf(sim.wind_z)
    now.whole = finite(now.lat) and finite(now.lon) and finite(now.msl) and finite(now.t)
end

local function tell(what, index, why)
    if what == "taken" then
        told = { taken = { now.t, index } }
        log(string.format("point %d taken: %s", index, L.task.points[index].name))
    elseif what then
        told.refused = { now.t, index .. " " .. why }
        log(string.format("point %d not taken, too %s: %s", index, why, L.task.points[index].name))
    end
end

local function forget_place()
    ratio.forget() climbs.forget()
    if progress then progress:forget_place() end
end

local placed, held -- put near a cloud, and not yet counted; in a pause, once what was flown up to it has counted
local function new_flight()
    flight = flight + 1
    if progress then progress = T.progress(L.task) end
    told, last, second, placed = {}, nil, nil, false
    forget_place()
    if progress then log("a new flight: the task is to be started") end
end

-- X-Plane began a flight, or XP-Gliding put the glider near a cloud. A new flight is one at once, whatever the readings are:
-- a file still being read for the one before must not become its task. The other waits for the clock, to go on from it.
function L.moved(same) if same then placed = true else new_flight() end end

local function look_from_here() -- from this place a line is crossed; from the next look on it would be lost
    if XPLMGetDatai(sim.replay) == 0 then progress:update(now.lat, now.lon, now.t, now.msl) end
end

local function keep_last()
    last = last or {}
    last.t, last.lat, last.lon, last.msl = now.t, now.lat, now.lon, now.msl
end

local function hold() -- in a pause: moved by hand, it goes on from the new place, and has flown nothing
    if not now.whole then return end
    if last and T.distance(last.lat, last.lon, now.lat, now.lon) <= HELD_M and math.abs(now.msl - last.msl) <= HELD_M then return end
    forget_place()
    if progress then look_from_here() end
    keep_last()
end

local function follow_flight()
    if XPLMGetDatai(sim.replay) ~= 0 then return end
    if placed and now.whole then
        placed = false
        log("put near a cloud: the task goes on")
        if last and progress then progress:clock_moved(now.t - last.t) end
        last, second, told = nil, nil, {}
        forget_place()
    end
    local paused = XPLMGetDatai(sim.paused) ~= 0
    if not paused then held = false
    elseif held or not last or now.t <= last.t then held = true hold() return end
    -- so the first look in a pause goes on: the glider flew up to it, and a LOAD in the pause would lose a start crossed there
    if last and now.t == last.t then return end
    if not now.whole then -- `last` stays: the next good place is held against it, as it may be another
        if progress then progress:forget_place() end
        return
    end
    if last then
        local dt = now.t - last.t
        local gone = dt > 0 and JUMP_MS * dt + 30 or 0
        if dt < 0 or dt > GAP_S or T.distance(last.lat, last.lon, now.lat, now.lon) > gone or math.abs(now.msl - last.msl) > gone then
            forget_place()
        end
    end
    keep_last()
    held = paused
    -- the energy of the speed through the air as the wind now makes it, so that a gust at either end is no climb
    local through = (now.vx - now.wx) ^ 2 + (now.vy - now.wy) ^ 2 + (now.vz - now.wz) ^ 2
    if finite(through) then climbs.add(now.t, now.msl + through / (2 * GRAVITY), S.circling() ~= 0) end
    if not second or now.t < second or now.t - second >= 1 then
        second = now.t
        ratio.add(now.t, now.lat, now.lon, now.msl)
    end
    if progress then tell(progress:update(now.lat, now.lon, now.t, now.msl)) end
end

-----------------------------------------------------------------------------
-- What the pilot asks for. Each request is of the flight it was asked in, and is done after the flight up to now has
-- counted: a start just crossed is not lost under a task loaded over it.
-----------------------------------------------------------------------------

local asked = {}

local DO, unloaded = {}, 0
function DO.list() if not listing() then begin_work(read_list) end end
function DO.target(step) if progress then progress:browse(tonumber(step)) end end
function DO.follow() if progress then progress:follow() end end
function DO.clear(rev)
    if not progress or rev and tonumber(rev) ~= task_rev then return end
    unloaded = unloaded + 1
    set_task(nil)
    keep("file", nil) keep("task", nil)
    log("task unloaded")
end
function DO.step(way, rev, at) -- with rev and at, only if the task still stands where the pilot saw it
    if not progress or rev and (tonumber(rev) ~= task_rev or tonumber(at) ~= progress:at()) then return end
    told = {}
    progress:step(tonumber(way), now.t)
    look_from_here()
end
function DO.load(row, rev, over)
    local chosen = L.tasks and L.tasks.rows[tonumber(row)]
    if not chosen or tonumber(rev) ~= L.tasks.rev then note = GONE DO.list() return end
    local mine, before = flight, unloaded
    local function wanted() return flight == mine and unloaded == before end
    begin_work(function()
        if not wanted() then return end
        local why, loaded = load_task(chosen.file, chosen.index, chosen.key, tonumber(over), nil, wanted)
        if loaded then look_from_here() elseif why then note = why begin_work(read_list) end
    end)
end

function L.ask(what, ...)
    if not DO[what] then return false end
    asked[#asked + 1] = { flight, what, ... }
    return true
end

local function do_asked()
    local all = asked
    asked = {}
    for _, a in ipairs(all) do if a[1] == flight then DO[a[2]](unpack(a, 3)) end end
end

-----------------------------------------------------------------------------
-- The readings, by link.lua's names; one not known is not there
-----------------------------------------------------------------------------

local function flag(v) return v and 1 or 0 end

local function predict(st, mc) -- the final glide to the target
    local polar, target = S.polar(), st.target_index
    local mass, ias = XPLMGetDataf(sim.mass), XPLMGetDataf(sim.ias) * 0.514444
    if not (polar and mc and mass > 0) or progress.finished and target ~= T.TAKEOFF then return end
    local task, floor, legs, spare = L.task, progress:floor(), progress:route(now.lat, now.lon), {}
    for i = 1, #legs - 1 do
        local low = task.points[progress.active + i - 1].min
        spare[i] = low and now.msl - low or false
    end
    local wind = math.sqrt(now.wx * now.wx + now.wz * now.wz)
    if not finite(wind) then return end
    local g = G.arrival(polar, mc, floor and now.msl - floor, legs, math.deg(math.atan2(-now.wx, now.wz)), wind, mass,
        ias > 10 and now.tas / ias or 1, spare)
    st.target_ddh_m, st.target_ttg_s, st.target_glide_ias_ms = g.height, g.time, g.ias and g.ias / 3.6
    if not g.spent then return end
    if g.climb_leg and g.climb_leg < #legs then
        st.target_needs_label, st.target_needs_m = task.points[progress.active + g.climb_leg - 1].label, g.climb
        return
    end
    local deepest = 0 -- the point whose ground the glide passes furthest under: it costs no time, but is worth a word
    for i = 1, #legs - 1 do
        local p = task.points[progress.active + i - 1]
        local under = p.elev and g.spent[i] - (now.msl - p.elev) or 0
        if under > deepest then deepest, st.target_under_label, st.target_under_m = under, p.label, under end
    end
end

local function make_state()
    seq = seq + 1
    local mc = S.mc()
    mc = mc and math.min(mc, air.MAX)
    local st = { seq = seq, run = L.run, flight = flight, task_rev = task_rev, tasks_rev = tasks_rev, mc_ms = mc,
        has_polar = flag(S.polar()), circling = S.circling(), ld = ratio.value(), thm_ms = climbs.average, thm_gain_m = climbs.gain,
        thm4_ms = climbs.recent }
    for key, seconds in pairs({ refused = REFUSED_S, taken = TAKEN_S }) do
        local it = told[key]
        if it and now.t >= it[1] and now.t - it[1] <= seconds then st[key] = it[2] end
    end
    L.st = st
    if not progress or not now.whole then return end
    local task, active = L.task, progress.active
    local p, legs, left = task.points[active], progress:route(now.lat, now.lon), progress:left(now.lat, now.lon)
    st.nav_index, st.nav_count, st.nav_name = active, task.last + 1, p.name
    st.nav_started, st.nav_finished = flag(progress.started), flag(progress.finished)
    st.nav_armed = flag(not progress.started and task.points[0].area:contains(now.lat, now.lon))
    st.nav_in_zone = flag(p.area:contains(now.lat, now.lon))
    st.nav_height = not progress.finished and p.area:height(now.msl) or nil
    st.nav_task_left_m = left
    st.nav_task_done = progress.started and task.total > 0 and math.max(0, math.min(1, 1 - left / task.total)) or 0
    st.nav_task_s, st.nav_task_speed_ms = progress:times(now.t, left)
    local target = progress:target()
    local at = target == T.TAKEOFF and task.takeoff or task.points[target]
    st.target_index, st.target_name, st.target_label = target, at.name, at.label or "T"
    st.target_dist_m, st.target_bearing_deg = 0, legs[1][2]
    for _, leg in ipairs(legs) do st.target_dist_m = st.target_dist_m + leg[1] end
    st.target_dh_m = at.elev and now.msl - at.elev
    local floor = progress:floor()
    st.target_req_ld = G.needed(st.target_dist_m, floor and now.msl - floor)
    local b = math.rad(legs[1][2])
    st.vmg_ms = now.vx * math.sin(b) - now.vz * math.cos(b) -- X-Plane's z goes south
    predict(st, mc)
end

-- While XP-Gliding's task is the one followed nothing is counted here: the files go on being read, and what is kept, kept.
local function house()
    L.busy = go_on()
    if config.own_vario ~= 0 then keep("mc", string.format("%.2f", air.own.mc)) end
    if save_at and S.clock() >= save_at then save() end
end
function L.aside() house() end
function L.flying() return progress and progress.started and not progress.finished end
function L.again() new_flight() end -- used again: nobody counted meanwhile, so the task is to be started
function L.put_away() -- no task, until one is chosen or the aircraft loads again: it stays kept
    unloaded = unloaded + 1
    set_task(nil)
    new_flight()
end

function L.follow()
    read_flight()
    follow_flight()
    do_asked()
    house()
    if L.tasks and L.task then
        local loaded = 0
        for i, r in ipairs(progress and L.tasks.rows or {}) do if r.file == L.task.file and r.key == L.task.key then loaded = i break end end
        L.tasks.loaded = loaded
    end
    make_state()
end

function L.stop()
    if save_at then save() end
end

-----------------------------------------------------------------------------
-- The start
-----------------------------------------------------------------------------

log("tasks: " .. fs.backend .. ", " .. fs.directory)
read_kept()
save_at = nil
if config.own_vario ~= 0 and tonumber(kept.mc) then air.set(tonumber(kept.mc)) end
set_task(nil)
DO.list()
if kept.file and kept.task then
    local file, was = kept.file, kept.task
    begin_work(function()
        if unloaded > 0 then return end
        local _, loaded = load_task(file, nil, nil, nil, was, function() return unloaded == 0 end)
        if loaded then look_from_here() end
    end)
end

return L
end
