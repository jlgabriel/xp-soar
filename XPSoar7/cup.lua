-- XP-Soar 7: SeeYou CUP files, from a file's bytes to its waypoints and tasks. A CSV text in two parts: the waypoints
-- under a line that names the columns, and after the line -----Related Tasks----- the tasks, one line each (description,
-- takeoff, start, turn points, finish, landing) with their Options, ObsZone, Point and STARTS lines after it.
--
-- Nothing in a file raises: a line that does not parse is skipped and said in notes; a task left out is also in lost, for
-- the pilot. Metres, and degrees with north and east positive. rest() is called every so many lines: a big file is read
-- in several goes (nav.lua). The same rules as XP-Gliding's xp_gliding/nav/cup.py, against which the tests compare it.

return function(rest)

local C = {}
local LINES_A_GO = 100

local function strip(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
C.strip = strip

local function finite(v) if v and v == v and math.abs(v) < math.huge then return v end end

local function number(s) -- a decimal number and nothing else: tonumber would take 0x10 too
    s = strip(s)
    if s:find("^[-+]?[%d.]+[eE]?[-+]?%d*$") then return finite(tonumber(s)) end
end
C.number = number
local function whole(s)
    local v = number(s)
    if v and v == math.floor(v) then return v end
end

-----------------------------------------------------------------------------
-- Bytes to text: UTF-8, with its mark or without it, or else Windows-1252, as older programs write
-----------------------------------------------------------------------------

local function utf8_char(n)
    if n < 0x80 then return string.char(n) end
    if n < 0x800 then return string.char(0xC0 + math.floor(n / 64), 0x80 + n % 64) end
    if n < 0x10000 then return string.char(0xE0 + math.floor(n / 4096), 0x80 + math.floor(n / 64) % 64, 0x80 + n % 64) end
    return string.char(0xF0 + math.floor(n / 262144), 0x80 + math.floor(n / 4096) % 64, 0x80 + math.floor(n / 64) % 64, 0x80 + n % 64)
end
C.utf8_char = utf8_char

local FORMS = { "^[\194-\223][\128-\191]", "^\224[\160-\191][\128-\191]", "^[\225-\236\238\239][\128-\191][\128-\191]",
    "^\237[\128-\159][\128-\191]", "^\240[\144-\191][\128-\191][\128-\191]", "^[\241-\243][\128-\191][\128-\191][\128-\191]",
    "^\244[\128-\143][\128-\191][\128-\191]" }
function C.is_utf8(s)
    local at, checked = s:find("[\128-\255]"), 0
    while at do
        local last
        for i = 1, #FORMS do
            last = select(2, s:find(FORMS[i], at))
            if last then break end
        end
        if not last then return false end
        checked = checked + 1
        if checked % 5000 == 0 then rest() end
        at = s:find("[\128-\255]", last + 1)
    end
    return true
end

local HIGH = { [0] = 0x20AC, 0xFFFD, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, 0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0xFFFD, 0x017D,
    0xFFFD, 0xFFFD, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, 0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0xFFFD, 0x017E, 0x0178 }
local FROM_1252 = {}
for b = 128, 255 do FROM_1252[string.char(b)] = utf8_char(HIGH[b - 128] or b) end
function C.from_1252(s) return (s:gsub("[\128-\255]", FROM_1252)) end

function C.decode(bytes)
    if C.is_utf8(bytes) then return (bytes:gsub("^\239\187\191", "")) end
    return C.from_1252(bytes)
end

-----------------------------------------------------------------------------
-- Fields
-----------------------------------------------------------------------------

-- One CSV line. A field may be in quotes, with its commas, and a quote in it written twice; what follows the closing
-- quote is part of the field, and a quote never closed goes to the end of the line.
local function fields(line)
    local out, at, n = {}, 1, #line
    repeat
        at = line:find("[^ ]", at) or n + 1
        local field
        if line:sub(at, at) == '"' then
            local parts, from = {}, at + 1
            while true do
                local q = line:find('"', from, true)
                if not q then parts[#parts + 1] = line:sub(from) at = n + 1 break end
                parts[#parts + 1] = line:sub(from, q - 1)
                if line:sub(q + 1, q + 1) == '"' then parts[#parts + 1] = '"' from = q + 2
                else
                    at = line:find(",", q + 1, true) or n + 1
                    parts[#parts + 1] = line:sub(q + 1, at - 1)
                    break
                end
            end
            field = table.concat(parts)
        else
            local comma = line:find(",", at, true) or n + 1
            field, at = line:sub(at, comma - 1), comma
        end
        out[#out + 1] = strip(field)
        local more = line:sub(at, at) == ","
        at = at + 1
    until not more
    return out
end
C.fields = fields

local function angle(text, digits, letters, limit)
    local degrees, minutes, side = strip(text):match("^(" .. digits .. ")(%d%d%.?%d*)([" .. letters .. "])$")
    if not degrees or not (minutes:find("^%d%d$") or minutes:find("^%d%d%.%d+$")) then return nil end
    degrees, minutes = tonumber(degrees), tonumber(minutes)
    local value = degrees + minutes / 60
    if minutes >= 60 or value > limit then return nil end
    side = side:upper()
    return (side == "S" or side == "W") and -value or value
end
local function latitude(text) return angle(text, "%d%d?", "NSns", 90) end
local function longitude(text) return angle(text, "%d%d?%d?", "EWew", 180) end

local UNITS = { [""] = 1, m = 1, ft = 0.3048, km = 1000, nm = 1852, ml = 1609.344 }
local function length(text) -- metres; none if it is not one
    local n, unit = strip(text):match("^([-+]?%d*%.?%d*)%s*(%a*)$")
    if not (n and n:find("%d")) or not UNITS[unit:lower()] then return nil end
    return finite(tonumber(n) * UNITS[unit:lower()])
end

-----------------------------------------------------------------------------
-- The file
-----------------------------------------------------------------------------

local ALIASES = { title = "name", latitude = "lat", longitude = "lon", elevation = "elev" }
local USUAL = { "name", "code", "country", "lat", "lon", "elev", "style", "rwdir", "rwlen", "freq", "desc" }

local function header(line) -- the columns, and the first line of waypoints
    local names, has = {}, {}
    for i, f in ipairs(fields(line or "")) do
        names[i] = ALIASES[f:lower()] or f:lower()
        has[names[i]] = true
    end
    if has.name and has.lat and has.lon then return names, 2 end
    return USUAL, 1
end

local function waypoint(columns, f, from)
    local row = {}
    for i, name in ipairs(columns) do row[name] = f[from + i - 1] or row[name] or "" end
    if row.name == "" then return nil, "no name" end
    local lat, lon = latitude(row.lat), longitude(row.lon)
    if not (lat and lon) then return nil, row.name .. ": latitude or longitude not understood" end
    return { name = row.name, lat = lat, lon = lon, elev = length(row.elev or ""), code = row.code or "" }
end

local function key_values(line)
    local out = {}
    for _, item in ipairs(fields(line)) do
        local k, v = item:match("^(.-)=(.*)$")
        if k then out[strip(k):lower()] = strip(v) end
    end
    return out
end

local function zone(line) -- the task point's number, the start being 0, and what the file gives of its zone
    local kv = key_values(line)
    local index = whole(kv.obszone or "")
    if not index then return nil end
    local style = whole(kv.style or "")
    local is_line = (kv.line or ""):lower()
    return index, { style = style and style >= 0 and style <= 4 and style or nil,
        r1 = kv.r1 and length(kv.r1), a1 = kv.a1 and number(kv.a1), r2 = kv.r2 and length(kv.r2), a2 = kv.a2 and number(kv.a2),
        a12 = kv.a12 and number(kv.a12), line = is_line == "1" or is_line == "true" }
end

local EXTRA = { options = true, obszone = true, point = true, starts = true }

local function finish_task(cup, block)
    if not block then return end
    local f = block.fields
    while #f > 0 and f[#f] == "" do f[#f] = nil end -- task lines may end with an empty field
    local function note(line_no, text) cup.notes[#cup.notes + 1] = "line " .. line_no .. ": " .. text end
    local function lose(text)
        note(block.line_no, "task skipped: " .. text)
        cup.lost[#cup.lost + 1] = "line " .. block.line_no .. ": " .. text
    end
    if #f < 5 then lose("no takeoff, start, finish or landing") return end
    local n = #f - 1                       -- f[2] is the takeoff, number 0 of the task line, and f[#f] the landing
    local inline, zones = {}, {}
    for _, e in ipairs(block.extra) do
        if e.key == "obszone" then
            local index, z = zone(e.line)
            if not index or index < 0 or index >= n - 2 then note(e.line_no, "observation zone skipped: its number is not in the task")
            else zones[index] = z end
        elseif e.key == "point" then
            local g = fields(e.line)
            local index = whole((g[1] or ""):match("=(.*)$") or "")
            if not index then note(e.line_no, "point skipped: its number is not understood")
            else
                local w, why = waypoint(USUAL, g, 2)
                if not w then note(e.line_no, "point skipped: " .. why)
                elseif index < 0 or index >= n then note(e.line_no, "point skipped: its number is not in the task")
                else inline[index] = w end
            end
        elseif e.key == "starts" then note(e.line_no, "other starts (STARTS=) not used: the task's own start only") end
    end
    local function point(k) return inline[k] or cup.waypoints[f[k + 2]] end
    local points, missing = {}, {}
    for k = 1, n - 2 do
        local p = point(k)
        if p then points[#points + 1] = p else missing[#missing + 1] = f[k + 2] == "" and "(empty)" or f[k + 2] end
    end
    if #missing > 0 then lose("no waypoint " .. table.concat(missing, ", ")) return end
    for _, k in ipairs({ 0, n - 1 }) do
        if not point(k) and f[k + 2] ~= "" then note(block.line_no, "no waypoint " .. f[k + 2] .. " for the takeoff or landing") end
    end
    cup.tasks[#cup.tasks + 1] = { name = f[1], takeoff = point(0), landing = point(n - 1), points = points, zones = zones, remarks = {} }
end

function C.read(bytes)
    local cup = { waypoints = {}, tasks = {}, notes = {}, lost = {} }
    local text = C.decode(bytes):gsub("\r\n?", "\n")
    local columns, first, line_no, block, in_tasks = nil, nil, 0, nil, false
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do
        line_no = line_no + 1
        if line_no % LINES_A_GO == 0 then rest() end
        if line_no == 1 then columns, first = header(line) end
        local bare = strip(line)
        if bare == "" or line_no < first then -- nothing in it
        elseif not in_tasks then
            if bare:lower():find("-----related tasks-----", 1, true) == 1 then in_tasks = true
            else
                local w, why = waypoint(columns, fields(line), 1)
                if w and cup.waypoints[w.name] then w, why = nil, w.name .. ": the name is already used" end
                if w then cup.waypoints[w.name] = w
                else cup.notes[#cup.notes + 1] = "line " .. line_no .. ": waypoint skipped: " .. why end
            end
        else
            local key = strip(bare:match("^[^,=]*")):lower()
            if not EXTRA[key] then
                finish_task(cup, block)
                block = { fields = fields(bare), line_no = line_no, extra = {} }
            elseif block then block.extra[#block.extra + 1] = { key = key, line = bare, line_no = line_no }
            else cup.notes[#cup.notes + 1] = "line " .. line_no .. ": " .. key .. " line before any task: skipped" end
        end
    end
    finish_task(cup, block)
    return cup
end

return C
end
