-- XP-Soar 7: the link to XP-Gliding, which works out the task, its progress and the final glide (its
-- xp_gliding/nav/link.py says what each text holds). A reading not known has no entry here: nil, never 0.
--
-- What was read is kept only while XP-Gliding goes on: its count, xp_gliding/link/seq, must change at least
-- every STALE_S seconds. With the plugin gone, off, or stopped by an error the readings go too; the task being followed
-- then stays in `lost`, as it was, for the pilot to see where they were going, until XP-Gliding is back or the pilot lets go.

return function(find, clock, log)

local VERSION, STALE_S, CHUNK = 3, 2, 4096 -- the version of the link this file is written for
local L = { theirs = true } -- on: XP-Gliding is there; st: its readings; task, tasks: nil without one; other: it is there, but its
                        -- link is of another version, and is not used; lost: { st, task, at } of the last readings with a task
local bytes = {}        -- used again for every read
local seq
local quiet, looked = 0, nil -- seconds without a new count, and when it was last looked at
local HITCH_S = 0.5     -- the most a look adds to them: while X-Plane loads something XP-Gliding rests too

local function read_text(name)
    local dr = find("xp_gliding/link/" .. name)
    if not dr then return "" end
    local out, from = {}, 0
    repeat
        local n = XPLMGetDatab(dr, bytes, from, CHUNK)
        for i = 1, n, 200 do out[#out + 1] = string.char(unpack(bytes, i, math.min(n, i + 199))) end
        from = from + n
    until n < CHUNK
    return table.concat(out)
end

local function fields(line)
    local out = {}
    for word in (line .. "\t"):gmatch("(.-)\t") do out[#out + 1] = word end
    return out
end

local TEXTS = { run = true, flight = true, nav_name = true, nav_code = true, target_name = true, target_label = true, -- a point called "7" too
    target_needs_label = true, target_under_label = true }
local function read_state()
    local st = {}
    for key, value in read_text("state"):gmatch("([%w_]+)\t([^\n]*)\n") do
        st[key] = not TEXTS[key] and tonumber(value) or value
    end
    return st.seq and st or nil
end

local function shape_from(f, first) -- lat, lon, lat, lon... from field `first` on
    local ring = {}
    for i = first, #f - 1, 2 do ring[#ring + 1] = { lat = tonumber(f[i]), lon = tonumber(f[i + 1]) } end
    return ring
end

local CIRCLE = 48 -- sides
local function circle(lat, lon, r)
    local ring, k = {}, math.cos(math.rad(lat))
    for i = 0, CIRCLE do
        local a = 2 * math.pi * i / CIRCLE
        ring[#ring + 1] = { lat = lat + r * math.cos(a) / 111195, lon = lon + r * math.sin(a) / 111195 / k }
    end
    return ring
end

function L.parse_task(text)
    local task
    for line in text:gmatch("[^\n]+") do
        local f = fields(line)
        if f[1] == "task" then
            task = { rev = tonumber(f[2]), total = tonumber(f[3]), file = f[4], name = f[5], points = {}, remarks = {} }
        elseif f[1] == "remark" then task.remarks[#task.remarks + 1] = f[2]
        elseif f[1] == "takeoff" then
            task.takeoff = { lat = tonumber(f[2]), lon = tonumber(f[3]), elev = tonumber(f[4]), name = f[5] }
        elseif f[1] == "point" then -- by index, 0 the start
            task.last = tonumber(f[2])
            task.points[task.last] = { role = f[3], lat = tonumber(f[4]), lon = tonumber(f[5]), elev = tonumber(f[6]),
                min = tonumber(f[7]), max = tonumber(f[8]), leg = tonumber(f[9]), zone = f[10], name = f[11], rings = {},
                label = f[3] == "start" and "S" or f[3] == "finish" and "F" or f[2] }
        elseif f[1] == "circle" then
            local p = task.points[tonumber(f[2])]
            p.rings[#p.rings + 1] = circle(tonumber(f[3]), tonumber(f[4]), tonumber(f[5]))
        elseif f[1] == "line" or f[1] == "ring" then
            local p, ring = task.points[tonumber(f[2])], shape_from(f, 3)
            if f[1] == "ring" then ring[#ring + 1] = ring[1] end
            p.rings[#p.rings + 1] = ring
        end
    end
    return task
end

function L.parse_tasks(text)
    local list
    for line in text:gmatch("[^\n]+") do
        local f = fields(line)
        if f[1] == "tasks" then
            list = { rev = tonumber(f[2]), loaded = tonumber(f[3]), note = f[4] ~= "-" and f[4] or nil, rows = {}, bad = {} }
        elseif f[1] == "row" then
            list.rows[tonumber(f[2])] = { points = tonumber(f[3]), total = tonumber(f[4]), file = f[5], name = f[6], id = f[7] and f[5] .. "\t" .. f[7] }
        elseif f[1] == "bad" then list.bad[#list.bad + 1] = { file = f[2], why = f[3] } end
    end
    return list
end

local function let_be() L.on, L.st, L.task, L.tasks = false, nil, nil, nil end
local function forget()
    local st, task = L.st, L.task
    if st and st.nav_index and task and task.last then
        if st.nav_finished ~= 1 and task.points[st.nav_index] then st.target_index = st.nav_index end -- to the point flown to, whatever was looked at
        L.lost = { st = st, task = task, at = clock() }
    end
    let_be()
end

function L.let_go() L.lost = nil end
function L.silent() return not seq or quiet > STALE_S end -- nobody there, or no news for too long
function L.count() -- the readings there are now, read here or not yet
    local dr = find("xp_gliding/link/seq")
    return dr and XPLMGetDatai(dr)
end
function L.moved(same) -- another flight: it was not going there, and the readings of the one before are not this one's,
    if same then return end -- not even those not read yet
    L.lost, seq = nil, seq and L.count()
    let_be()
end
function L.quit() if L.on or L.lost or seq then forget() L.lost, seq = nil, nil end end -- not asked any more

function L.chosen() -- the number of the task the pilot chose in XP-Gliding since it started; 0: none; nil: nobody there to say
    local dr, version = find("xp_gliding/link/chosen"), find("xp_gliding/link/version")
    return dr and version and XPLMGetDatai(version) == VERSION and XPLMGetDatai(dr) or nil
end

function L.follow()
    local ask, count, version = find("xp_gliding/link/ask"), find("xp_gliding/link/seq"), find("xp_gliding/link/version")
    L.other = version and XPLMGetDatai(version) ~= VERSION
    if not (ask and count and version) or L.other then forget() seq = nil return end
    XPLMSetDatai(ask, 1)
    local n, now = XPLMGetDatai(count), clock()
    quiet, looked = quiet + math.min(now - (looked or now), HITCH_S), now
    if n == seq then
        if quiet > STALE_S then forget() end
        return
    end
    seq, quiet = n, 0
    local st = read_state()
    if not st then forget() return end
    -- XP-Gliding started again counts its revisions from the first: what was kept is another run's, whatever its number
    if L.run ~= st.run then L.run, L.task, L.tasks = st.run, nil, nil end
    L.on, L.st, L.lost = true, st, nil
    if not L.task or L.task.rev ~= st.task_rev then L.task = L.parse_task(read_text("task")) end
    if L.task and L.task.rev ~= st.task_rev then L.task = nil end -- newer than these readings: with the next ones
    if not L.tasks or L.tasks.rev ~= st.tasks_rev then L.tasks = L.parse_tasks(read_text("tasks")) end
end

function L.ask(...) -- a request, its words; XP-Gliding does it only in the flight read last, the one on the screen
    local dr = find("xp_gliding/link/do")
    if not (dr and L.on) then return false end
    local text = table.concat({ tostring(L.st.flight), ... }, "\t")
    local out = { text:byte(1, -1) }
    XPLMSetDatab(dr, out, 0, #out)
    return true
end

return L
end
