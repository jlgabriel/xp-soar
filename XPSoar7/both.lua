-- XP-Soar 7 with tasks of its own (nav.lua) and XP-Gliding's (link.lua), and no setting to choose between them: its own, until the pilot
-- chooses a task in XP-Gliding; that one from then on; its own again once XP-Gliding has none that was chosen. The
-- rest of the instrument sees one or the other, by the same names. Never both: the one not in use counts nothing.
--
-- XP-Gliding says which task was chosen, and not only kept from its last time, in xp_gliding/link/chosen. One without that
-- dataref, or with a link of another version, is as if it were not there.

return function(own, theirs, clock, log)

local OFFER_S = 30              -- how long a task of XP-Gliding's is offered over one of our own being flown
local ANSWER_S = 2              -- how long a yes to it waits for XP-Gliding's next readings (both counted at each look:
                                -- a yes to an offer still on the screen is good, and so are readings that come with the look)
local now = own                 -- the one in use
local L = setmetatable({}, { __index = function(_, k) return now[k] end })
local declined                  -- { run, rev } of a choice in XP-Gliding that the pilot did not want here; sure: nothing came between
local mine                      -- the task followed there, to know it again: file, name and metres
local adventure                 -- was one being flown there, at the last look?

local function mark(task) return table.concat({ tostring(task.file), tostring(task.name), tostring(task.total) }, "\t") end

local function enter()
    now, L.offer, L.accepting, declined, adventure = theirs, nil, nil, nil, false
    log("following XP-Gliding's task: " .. theirs.task.name)
end

local function leave()
    now, mine = own, nil
    log("back to the tasks of its own")
end

local function drop_offer(no) -- no: the pilot does not want it
    if no and L.offer then declined = { run = L.offer.run, rev = L.offer.rev, sure = true } end
    L.offer, L.accepting = nil, nil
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
    elseif not theirs.lost and theirs.silent() then leave() -- another flight, and nobody came in it
    end
    if now == theirs then own.aside() else own.follow() end
end

local function own_rev() return own.task and own.task.rev end

local function look_there()
    local chosen = theirs.chosen()
    if L.offer and L.offer.own ~= own_rev() then drop_offer(true) end -- the pilot chose another of our own, or none: that is an answer
    if declined and chosen ~= declined.rev and chosen then declined = nil end
    if declined then
        local count = theirs.count() or 0
        -- When it is back, is it the same one that chose? One started again counts its readings from 0.
        if not chosen or count < (declined.count or 0) then declined.sure = false end
        declined.count = count
    end
    if not chosen or chosen == 0 or declined and declined.sure then
        theirs.quit()
        drop_offer()
        return
    end
    theirs.follow()
    local st, task, offer = theirs.st, theirs.task, L.offer
    if offer and not (theirs.on and offer.rev == chosen and offer.run == st.run and offer.flight == st.flight) then
        drop_offer()
        offer = nil
    end
    if not (theirs.on and st.nav_index and st.task_rev == chosen and task and task.last) then return end
    if declined then
        if declined.run == st.run then declined.sure = true return end
        declined = nil
    end
    if not own.flying() then enter()
    elseif not offer then -- ours is being timed: only if the pilot says so
        L.offer = { run = st.run, flight = st.flight, rev = chosen, own = own_rev(), task = task, till = clock() + OFFER_S }
    elseif L.accepting then
        -- What XP-Gliding was asked before the yes is not in the readings there were then, but in the next ones.
        if st.seq > L.accepting.seq then enter()
        elseif clock() > L.accepting.till then drop_offer() end
    elseif clock() > offer.till then
        drop_offer(true)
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

function L.accept() -- the pilot's yes: done with the next readings, if all is still as it was on the screen
    local seq = L.offer and theirs.count()
    if seq and not L.accepting then L.accepting = { seq = seq, till = clock() + ANSWER_S } end
end

function L.let_go() -- of a task whose XP-Gliding is gone
    local st = theirs.lost and theirs.lost.st
    theirs.let_go()
    leave()
    declined = st and { run = st.run, rev = st.task_rev, sure = false }
    own.put_away()
end

function L.moved(same)
    own.moved(same)
    theirs.moved(same)
    if now == theirs and not same and theirs.silent() then leave() end -- nobody there to follow in it
end

function L.stop() own.stop() end

return L
end
