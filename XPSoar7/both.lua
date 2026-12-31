-- XP-Soar 7 with tasks of its own (nav.lua) and XP-Gliding's (link.lua), and no setting to choose between them: its own, until the pilot
-- chooses a task in XP-Gliding; that one from then on; its own again once XP-Gliding has none that was chosen. The
-- rest of the instrument sees one or the other, by the same names. Never both: the one not in use counts nothing.
--
-- XP-Gliding says which task was chosen, and not only kept from its last time, in xp_gliding/link/chosen. One without that
-- dataref, or with a link of another version, is as if it were not there.

return function(own, theirs, clock, log)

local OFFER_S = 30              -- how long a task of XP-Gliding's is offered over one of our own being flown
local now = own                 -- the one in use
local L = setmetatable({}, { __index = function(_, k) return now[k] end })
local declined                  -- the number of a choice in XP-Gliding that the pilot did not want here
local mine                      -- the task followed there, to know it again: file, name and metres
local adventure                 -- was one being flown there, at the last look?

local function mark(task) return table.concat({ tostring(task.file), tostring(task.name), tostring(task.total) }, "\t") end

local function enter()
    now, L.offer, adventure = theirs, nil, false
    log("following XP-Gliding's task: " .. theirs.task.name)
end

local function leave()
    now, mine = own, nil
    log("back to the tasks of its own")
end

local function follow_theirs()
    theirs.follow()
    local st, task = theirs.st, theirs.task
    if theirs.on then
        if st.task_chosen == 1 then mine = task and task.last and mark(task) or mine
        elseif adventure and st.adventure ~= 1 then -- it is over: our own task, to be started
            leave()
            own.again()
        elseif not st.nav_index then -- the pilot took it away: no other comes in its place
            leave()
            own.put_away()
        elseif task and mark(task) ~= mine then -- the one kept from some other day
            leave()
            own.again()
        end -- else XP-Gliding started again, and has the same one: it goes on being that
        adventure = st.adventure == 1
    end
    if now == theirs then own.aside() else own.follow() end
end

local function look_there()
    local chosen = theirs.chosen()
    if chosen ~= declined then declined = nil end
    if chosen == 0 or declined then
        theirs.quit()
        L.offer = nil
        return
    end
    theirs.follow()
    local st, task = theirs.st, theirs.task
    if L.offer and (L.offer.rev ~= chosen or not theirs.on) then L.offer = nil end
    if not (theirs.on and st.nav_index and st.task_rev == chosen and task and task.last) then return end
    if not own.flying() then enter() return end
    if not L.offer then L.offer = { rev = chosen, task = task, till = clock() + OFFER_S } -- ours is being timed: only if the pilot says so
    elseif clock() > L.offer.till then
        L.offer, declined = nil, chosen
        log("its own task goes on, and not XP-Gliding's")
    end
end

function L.follow()
    if now == theirs then follow_theirs()
    else
        own.follow()
        look_there()
        if now == theirs then own.aside() end
    end
    L.busy = own.busy
end

function L.accept() if L.offer and theirs.on and theirs.task then enter() end end

function L.let_go() -- of a task whose XP-Gliding is gone
    declined = theirs.lost and theirs.lost.st.task_rev
    theirs.let_go()
    leave()
    own.put_away()
end

function L.moved(same)
    own.moved(same)
    local was = theirs.lost
    theirs.moved(same)
    if now == theirs and was and not theirs.lost then leave() end -- another flight, and nobody there to follow in it
end

function L.stop() own.stop() end

return L
end
