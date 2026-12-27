-- XP-Soar: the known places, marks on the map and somewhere to fly to without a task. The same file in XPSoar and XPSoar7.
--
-- They are the airfields nearest to the glider, from X-Plane's own list, so they are there in any country, and the pilot's
-- own, from Output/xp-soar/map_points.txt in X-Plane's folder, which no update of the aircraft touches. A line of it: latitude,
-- longitude, name; without a name it is only a mark. Heliports, seaplane bases and closed airfields are left out: X-Plane's
-- list has [H], [S] or [X] before their names.
--
-- X-Plane tells of its airports one at a time, and there are some 39,000: they are gone through a little at each call, when
-- the flight begins and each time the glider has gone LOOK_M from there.

return function(S) -- root: X-Plane's folder; way: metres and bearing from one place to another; start(): 0, or else fly to the nearest at first; log

local P = { list = {}, goal = nil, busy = false } -- list: the nearest first; each with lat, lon, name, m, deg
local NEAREST = 50        -- of each kind, on the map
local AROUND_M = 150e3    -- the airfields kept
local LOOK_M = 50e3       -- gone so far, X-Plane's list is gone through again
local PICK_M = 2e3        -- and the nearest are chosen again
local JUMP_M = 20e3       -- from one call to the next: put somewhere else, not flown
local LONG = 14           -- letters of a name, by whole words
local SAME_M, SAME_NAME_M = 500, 5000 -- an airfield so near one of the pilot's points is not shown twice
local WORK_S, A_GO = 0.002, 50
local MOST = 1000         -- lines read of the pilot's file

local own, airfields = {}, {}
local here, spare, looked, picked
local search              -- going on: at, last, found; how many goes, and the seconds of the longest
local starting            -- the nearest is to be flown to, once they are known

local function finite(v) return v and v == v and math.abs(v) < math.huge end

local function whole_text(s) -- only well-formed UTF-8: X-Plane may cut a long name in the middle of a letter
    return (s:gsub("[\128-\255]+", function(run)
        return (run:gsub("[\128-\255][\128-\191]*", function(c)
            local b = c:byte()
            local n = b >= 0xC2 and b < 0xE0 and 2 or b >= 0xE0 and b < 0xF0 and 3 or b >= 0xF0 and b < 0xF5 and 4 or 0
            return #c == n and c or ""
        end))
    end))
end

local function apart(a, b) -- metres, near enough to choose by
    local north = (b.lat - a.lat) * 111195
    local east = ((b.lon - a.lon + 540) % 360 - 180) * 111195 * math.cos(math.rad((a.lat + b.lat) / 2))
    return math.sqrt(north * north + east * east)
end

function P.read() -- the pilot's own points, and begin again with them
    own, picked, P.goal, starting = {}, nil, nil, S.start() ~= 0
    local f = io.open(S.root:gsub("\\", "/"):gsub("/+$", "") .. "/Output/xp-soar/map_points.txt", "r")
    if not f then return end
    for text in f:lines() do
        local lat, lon, name = text:gsub("^\239\187\191", ""):match("^%s*(-?[%d.]+)%s+(-?[%d.]+)%s*(.-)%s*$")
        lat, lon = tonumber(lat), tonumber(lon)
        if lat and lon and math.abs(lat) <= 90 and math.abs(lon) <= 180 then own[#own + 1] = { lat = lat, lon = lon, name = whole_text(name) } end
        if #own >= MOST then break end
    end
    f:close()
end

-----------------------------------------------------------------------------
-- X-Plane's airfields
-----------------------------------------------------------------------------

local function begin_search()
    looked = { lat = here.lat, lon = here.lon }
    local first = XPLMFindFirstNavAidOfType(XPLMNavType.xplm_Nav_Airport)
    search = { at = first, last = XPLMFindLastNavAidOfType(XPLMNavType.xplm_Nav_Airport), found = {}, goes = 0, longest = 0 }
end

local function keep(info)
    local lat, lon, id, name = info.outLatitude, info.outLongitude, info.outID or "", info.outName or ""
    if not (finite(lat) and finite(lon)) or math.abs(lat - looked.lat) > 1.5 then return end
    local it = { lat = lat, lon = lon }
    if apart(looked, it) > AROUND_M or name:find("^%s*%[[HhSsXx]%]") then return end
    if #id > 0 and #id <= 4 then name = id -- longer ones are X-Plane's own, and no pilot knows them
    elseif #name > LONG then name = name:sub(1, LONG + 1):match("^(.+)%s") or name:sub(1, LONG) end
    it.name = whole_text(name):gsub("%s+$", "")
    search.found[#search.found + 1] = it
end

local function go_on() -- true when it is done
    local began = os.clock()
    repeat
        for _ = 1, A_GO do
            local at = search.at
            if not at or at == XPLM_NAV_NOT_FOUND then return true end
            keep(XPLMGetNavAidInfo(at))
            if at == search.last then return true end
            search.at = XPLMGetNextNavAid(at)
        end
    until os.clock() - began >= WORK_S
    search.goes, search.longest = search.goes + 1, math.max(search.longest, os.clock() - began)
    return false
end

-----------------------------------------------------------------------------
-- What is on the map
-----------------------------------------------------------------------------

local function by_distance(a, b) return a.m < b.m end -- never with a distance that is not a number

local function nearest(from, into)
    for _, p in ipairs(from) do p.m = apart(here, p) end
    table.sort(from, by_distance)
    for i = 1, math.min(NEAREST, #from) do into[#into + 1] = from[i] end
end

local function pick()
    picked = { lat = here.lat, lon = here.lon }
    local list, fields = {}, {}
    nearest(own, list)
    nearest(airfields, fields)
    local mine = #list
    for _, f in ipairs(fields) do
        local twice
        for i = 1, mine do twice = twice or list[i].name ~= "" and apart(list[i], f) < (list[i].name == f.name and SAME_NAME_M or SAME_M) end
        if not twice then list[#list + 1] = f end
    end
    if P.goal then -- the same place, in the new list; and there also from far away
        local was = P.goal
        P.goal = nil
        for _, p in ipairs(list) do if p.name == was.name and apart(p, was) < 1 then P.goal = p break end end
        if not P.goal then
            P.goal, was.m = was, apart(here, was)
            list[#list + 1] = was
        end
    end
    table.sort(list, by_distance)
    P.list = list
end

-- The next one with a name, further away (step 1) or nearer (-1), and round again: those without are only marks.
function P.choose(step)
    if P.list[1] and finite(P.list[1].m) then table.sort(P.list, by_distance) end -- as they are now, not when they were picked
    local n, from = #P.list, step > 0 and 0 or 1
    for i, p in ipairs(P.list) do if p == P.goal then from = i end end
    for i = 1, n do
        local p = P.list[(from + step * i - 1) % n + 1]
        if p.name ~= "" then P.goal, starting = p, false return end
    end
end

local function follow(lat, lon)
    local before = here
    here, spare = spare or {}, before
    here.lat, here.lon = lat, lon
    if before and apart(before, here) > JUMP_M then
        P.goal, looked, starting, airfields = nil, nil, S.start() ~= 0, {}
    end
    if not looked or apart(looked, here) > LOOK_M then begin_search() end
    if search and go_on() then
        S.log(string.format("known places: %d airfields within %.0f km, %d points of the pilot's; in %d refreshes of the screen, %.0f ms the longest",
            #search.found, AROUND_M / 1000, #own, search.goes + 1, search.longest * 1000))
        airfields, search, picked = search.found, nil, nil
    end
    P.busy = search ~= nil
    if not picked or apart(picked, here) > PICK_M then pick() end
    if starting and not search then
        for _, p in ipairs(P.list) do if p.name ~= "" then P.goal, starting = p, false break end end -- none yet: the first there is
    end
end

function P.moved() -- a new flight, also one that begins near the last: the nearest again
    P.goal, picked, starting = nil, nil, S.start() ~= 0
end

function P.follow(lat, lon) -- at each refresh, where the glider is
    if not (finite(lat) and finite(lon)) then -- then neither is the way: math.min and its like do not all pass that on
        for _, p in ipairs(P.list) do p.m, p.deg = 0 / 0, 0 / 0 end
        return
    end
    follow(lat, lon)
    for _, p in ipairs(P.list) do p.m, p.deg = S.way(lat, lon, p.lat, p.lon) end
end

P.read()
return P
end
