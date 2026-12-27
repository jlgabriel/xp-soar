-- XP-Soar 7: PLN soaring tasks, MSFS flight plans whose waypoints' names hold the task, as B21 Task Planner's help
-- documents it and the SSC Task Generator and WeSimGlide's Task Builder write it. From a file's bytes to the same as cup.lua.
--
--   *Start+725|5000x5000     * the start and then the finish (or a name that begins with "start" or "finish");
--   WP 5+1500|9000/3500x3000 +N the point's elevation, |N the most height in its zone, /N the least, all in feet above the
--                            sea; xN the zone's diameter in metres; ;AAT an assigned area, flown here as a cylinder
--
-- The XML is read here, only what a flight plan uses: tags, attributes, text, comments and the five plain entities or a
-- character's number. A DOCTYPE, an entity of the file's own or tags that do not match and the file is not read. The same
-- rules as XP-Gliding's xp_gliding/nav/pln.py, against which the tests compare it.

return function(cup, rest)

local P = {}
local FT = 0.3048
local START_R, POINT_R, FINISH_R, FINISH_HALF = 2500, 500, 2000, 90 -- the planner's, for a point without a size
local MAX_BYTES, MAX_DEPTH, TAGS_A_GO = 2000000, 50, 100
local strip = cup.strip

-----------------------------------------------------------------------------
-- XML: a node has tag, attr, text (what comes before its first child) and its children in order
-----------------------------------------------------------------------------

local ENTITIES = { amp = "&", lt = "<", gt = ">", quot = '"', apos = "'" }
local function plain(s)
    if not s:find("&", 1, true) then return s end
    if s:gsub("&#?%w+;", ""):find("&", 1, true) then error("a loose &", 0) end
    return (s:gsub("&(#?)(%w+);", function(hash, name)
        if hash == "" then return ENTITIES[name] or error("the entity " .. name, 0) end
        local n = name:match("^x(%x+)$") and tonumber(name:sub(2), 16) or name:match("^%d+$") and tonumber(name)
        if not n or n < 1 or n > 0x10FFFF or n >= 0xD800 and n < 0xE000 then error("the character " .. name, 0) end
        return cup.utf8_char(n)
    end))
end

local function utf16(bytes, low, high) -- low, high: which byte of each pair is which
    local out, i, n = {}, 3, #bytes
    while i < n do
        local c = bytes:byte(i + low) + 256 * bytes:byte(i + high)
        i = i + 2
        if c >= 0xD800 and c < 0xDC00 and i < n then
            local d = bytes:byte(i + low) + 256 * bytes:byte(i + high)
            if d < 0xDC00 or d > 0xDFFF then error("not UTF-16", 0) end
            c, i = 0x10000 + (c - 0xD800) * 1024 + d - 0xDC00, i + 2
        elseif c >= 0xD800 and c < 0xE000 then error("not UTF-16", 0) end
        out[#out + 1] = cup.utf8_char(c)
        if #out % 20000 == 0 then rest() end
    end
    return table.concat(out)
end

local ONE_BYTE = { ["windows-1252"] = true, ["cp1252"] = true, ["iso-8859-1"] = true, ["latin-1"] = true, ["latin1"] = true }
local function decoded(bytes)
    if bytes:sub(1, 2) == "\255\254" then return utf16(bytes, 0, 1) end
    if bytes:sub(1, 2) == "\254\255" then return utf16(bytes, 1, 0) end
    local says = bytes:match("^%s*<%?xml[^>]-encoding%s*=%s*[\"']([^\"']+)")
    if says and ONE_BYTE[says:lower()] then return cup.from_1252(bytes) end
    if not cup.is_utf8(bytes) then error("not UTF-8", 0) end
    return (bytes:gsub("^\239\187\191", ""))
end

local NAME = "[%a_:\128-\255][%w_:.\128-\255-]*"
local function attributes(s)
    local attr, at = {}, 1
    while s:find("%S", at) do
        local _, last, name, quote = s:find("^%s*(" .. NAME .. ")%s*=%s*([\"'])", at)
        local close = last and s:find(quote, last + 1, true)
        if not close or attr[name] then error("an attribute", 0) end
        attr[name] = plain((s:sub(last + 1, close - 1):gsub("[\t\n]", " ")))
        at = close + 1
    end
    return attr
end

local function xml(text)
    local top, stack, at, count = {}, {}, 1, 0
    local function add_text(s) -- of a node, only what is before its first child is ever asked for
        local node = stack[#stack]
        if node and #node == 0 then node.text = node.text .. s
        elseif not node and s:find("%S") then error("text outside", 0) end
    end
    while true do
        local open = text:find("<", at, true)
        add_text(plain(text:sub(at, (open or 0) - 1)))
        if not open then break end
        count = count + 1
        if count % TAGS_A_GO == 0 then rest() end
        local function skip(ending) return (select(2, text:find(ending, open, true)) or error("a tag not closed", 0)) + 1 end
        if text:sub(open, open + 3) == "<!--" then at = skip("-->")
        elseif text:sub(open, open + 1) == "<?" then at = skip("?>")
        elseif text:sub(open, open + 8) == "<![CDATA[" then
            at = skip("]]>")
            add_text(text:sub(open + 9, at - 4))
        elseif text:sub(open, open + 1) == "</" then
            local name, last = text:match("^</(" .. NAME .. ")%s*>()", open)
            if not name or #stack == 0 or stack[#stack].tag ~= name then error("tags that do not match", 0) end
            stack[#stack], at = nil, last
        else
            local name, from = text:match("^<(" .. NAME .. ")()", open)
            if not name then error("a tag", 0) end
            local to = from
            while true do -- a > between quotes does not end the tag
                local stop = text:find("[\"'>]", to) or error("a tag not closed", 0)
                local c = text:sub(stop, stop)
                if c == ">" then to = stop break end
                to = (text:find(c, stop + 1, true) or error("a tag not closed", 0)) + 1
            end
            local inside = text:sub(from, to - 1)
            local alone = inside:sub(-1) == "/"
            local node = { tag = name, attr = attributes(alone and inside:sub(1, -2) or inside), text = "" }
            local parent = stack[#stack] or top
            if parent == top and #top > 0 then error("two documents", 0) end
            parent[#parent + 1] = node
            if not alone then
                if #stack >= MAX_DEPTH then error("too deep", 0) end
                stack[#stack + 1] = node
            end
            at = to + 1
        end
    end
    if #stack > 0 or #top ~= 1 then error("it ends too soon", 0) end
    return top[1]
end

local function child(node, tag)
    for _, c in ipairs(node) do if c.tag == tag then return c end end
end
local function text_of(node, tag)
    local c = child(node, tag)
    return c and strip(c.text) or ""
end

-----------------------------------------------------------------------------
-- What a waypoint says
-----------------------------------------------------------------------------

local function leading_number(s) -- the number a text begins with: "725|5000" is 725
    local n = tonumber(s:match("^%s*([-+]?%d+%.?%d*)") or s:match("^%s*([-+]?%.%d+)"))
    if n and math.abs(n) < math.huge then return n end
end

local function after_last(s, mark) return s:match("^.*%" .. mark .. "(.*)$") end

function P.decode_name(raw)
    local name = strip(raw)
    local c = { name = name }
    if name:find("^[NS|]%d?%d?%.") then return c end -- named by its place: the planner leaves it as it is
    local low = name:lower()
    if low:find("^start") then c.mark = "start"
    elseif low:find("^finish") then c.mark = "finish"
    elseif name:sub(1, 1) == "*" then c.mark, name = "*", name:sub(2) end
    local tail = after_last(name, "+")
    c.elev = tail and leading_number(tail)
    local bar = after_last(name, "|")
    c.max = bar and leading_number(bar)
    tail = bar or tail or "" -- the rest counts only there: "Box Hill" has no size
    local low_limit, size = after_last(tail, "/"), tail:match("^.*x(.*)$")
    c.min = low_limit and leading_number(low_limit)
    size = size and leading_number(size)
    c.diameter = size and size > 0 and size or nil
    local h, m = tail:match(";AAT(%d%d):(%d%d);")
    c.aat = tail:find(";AAT", 1, true) ~= nil
    c.aat_min = h and h * 60 + m or nil
    c.name = strip(name:match("^[^+|]*"))
    if c.name == "" then c.name = strip(name) end
    return c
end

local function angle(s, letters, limit) -- N57° 6' 8.03"
    local side, degrees, left = s:match("^%s*([" .. letters .. "])%s*(%d+%.?%d*)(.*)$")
    if not side then return nil end
    left = left:gsub("^%s*\194\176", "")
    local minutes, m_left = left:match("^%s*(%d+%.?%d*)%s*'(.*)$")
    left = m_left or left
    local seconds, s_left = left:match("^%s*(%d+%.?%d*)%s*\"(.*)$")
    left = s_left or left
    minutes, seconds = tonumber(minutes or 0), tonumber(seconds or 0)
    local value = tonumber(degrees) + minutes / 60 + seconds / 3600
    if left:find("%S") or minutes >= 60 or seconds >= 60 or value > limit then return nil end
    side = side:upper()
    return (side == "S" or side == "W") and -value or value
end

function P.position(s) -- latitude, longitude, feet above the sea or none
    local a, b, c = s:match("^([^,]*),([^,]*)(.*)$")
    local lat, lon = a and angle(a, "NSns", 90), b and angle(b, "EWew", 180)
    if not (lat and lon) then return nil end
    if c == "" then return lat, lon end
    local alt = c:match("^,%s*([-+]?%d+%.?%d*)%s*$")
    if not alt then return nil end
    return lat, lon, tonumber(alt)
end

-----------------------------------------------------------------------------
-- The file
-----------------------------------------------------------------------------

local function task_of(plan, title, entries)
    local function none(why) plan.notes[#plan.notes + 1] = "no task: " .. why plan.lost[#plan.lost + 1] = why end
    local count, start, finish = #entries, nil, nil
    if count < 2 then return none("it needs a start and a finish") end
    for i, e in ipairs(entries) do -- as the planner: a later mark counts over an earlier one
        local mark = e.code.mark
        if mark == "start" or mark == "*" and not start then start = i
        elseif mark == "finish" or mark == "*" then finish = i end
    end
    start = start or (count > 2 and 2 or 1)
    finish = finish or (count > 2 and count - 1 or count)
    if finish <= start then return none("its finish is not after its start") end
    for i = start, finish do -- without one of its points it would be another task, and shorter. The reason first, as a long name may be cut
        if not entries[i].point then return none("place not understood: " .. entries[i].name) end
    end
    local task = { name = title, points = {}, zones = {}, remarks = {},
        takeoff = start > 1 and entries[1].point or nil, landing = finish < count and entries[count].point or nil }
    for i = 2, count - 1 do
        if i < start or i > finish then plan.notes[#plan.notes + 1] = "not a task point, left out: " .. entries[i].name end
    end
    local areas = {}
    for i = start, finish do
        local p, c, k = entries[i].point, entries[i].code, i - start
        task.points[k + 1] = p
        local z = { style = 1, a1 = 180, r1 = POINT_R, line = false, max = c.max and c.max * FT, min = c.min and c.min * FT }
        if i == start then z.style, z.r1, z.line = 2, START_R, true
        elseif i == finish then z.style, z.r1, z.a1 = 3, FINISH_R, FINISH_HALF
        elseif c.aat then areas[#areas + 1] = p.name end
        z.r1 = c.diameter and c.diameter / 2 or z.r1
        task.zones[k] = z
    end
    if #areas > 0 then
        task.remarks[1] = "Assigned areas (AAT) flown as cylinders, to be entered: " .. table.concat(areas, ", ")
            .. ". The task is not scored as an AAT."
    end
    local least = entries[start].code.aat_min
    if least and least > 0 then
        task.remarks[#task.remarks + 1] = string.format("Minimum task time %d:%02d not used.", math.floor(least / 60), least % 60)
    end
    plan.tasks[1] = task
end

function P.read(bytes)
    local plan = { tasks = {}, notes = {}, lost = {} }
    local function refuse(why) plan.notes[1], plan.lost[1] = "not read: " .. why, why return plan end
    if #bytes > MAX_BYTES then return refuse("too big for a flight plan") end
    local head = bytes:sub(1, 4096):gsub("%z", ""):lower()
    if head:find("<!doctype", 1, true) or head:find("<!entity", 1, true) then return refuse("it has a DOCTYPE, which a flight plan has not") end
    local ok, root = pcall(function() return xml((decoded(bytes):gsub("\r\n?", "\n"))) end)
    if not ok then return refuse("not XML: " .. tostring(root)) end
    local fp = root.tag == "FlightPlan.FlightPlan" and root or child(root, "FlightPlan.FlightPlan")
    if not fp then return refuse("no flight plan in it") end
    local ends = { [text_of(fp, "DepartureID"):upper()] = true, [text_of(fp, "DestinationID"):upper()] = true }
    ends[""] = nil
    local entries, n = {}, 0
    for _, node in ipairs(fp) do
        if node.tag == "ATCWaypoint" then
            n = n + 1
            local raw = node.attr.id or ""
            local lat, lon, alt = P.position(text_of(node, "WorldPosition"))
            local c = P.decode_name(raw)
            local name = c.name ~= "" and c.name or "WP " .. n
            if not lat then
                plan.notes[#plan.notes + 1] = "waypoint " .. n .. " (" .. raw .. "): its place is not understood"
                entries[#entries + 1] = { code = c, name = name }
            else
                local icao = child(node, "ICAO")
                local ident = icao and text_of(icao, "ICAOIdent") or ""
                local airport = text_of(node, "ATCWaypointType"):lower() == "airport" or ends[ident:upper()]
                local feet = c.elev -- the name's, unless the place says the same more finely; there 0 is no height
                if feet then if alt and math.abs(feet - alt) <= 0.5 then feet = alt end
                elseif alt ~= 0 then feet = alt end
                entries[#entries + 1] = { code = c, name = name, point = { name = name, lat = lat, lon = lon, elev = feet and feet * FT,
                    code = airport and ident or "" } }
            end
        end
    end
    task_of(plan, text_of(fp, "Title"), entries)
    return plan
end

return P
end
