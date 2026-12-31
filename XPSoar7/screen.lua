-- XP-Soar 7: the screen. prepare() works out, a few times a second, where everything goes; draw() only draws it.
-- x to the right and y up, from the lower left corner.

return function(S)

local config, view, track, boxes, rows = S.config, S.view, S.track, S.boxes, S.rows
local W, H = 480, 800
local STRIP, FIGURES = 700, 270 -- the map is between them; on the lists' pages all is list under the strip
local BUTTONS = 90              -- the height of the three touches below
local CX, CY = W / 2, (STRIP + FIGURES) / 2
local R = { device = nil }
local color, shades = {}, {}
local font_num, font_txt
local LEFT, CENTER, RIGHT
local map -- X-Plane's map display
local map_info = { layers = 0, left = 0, top = STRIP, right = W, bottom = FIGURES }
local map_view = { datLat = 0, datLon = 0, centerX = CX, centerY = CY, roseRadius = W / 2,
    mapRange = 1, orientation = 3, trueRotation = 0, terrainWarn = 0, terrainCaution = 0, acfAlt = 0,
    gearDown = 0, nearestRwyElev = 0, egpwsBrightness = 1, egpwsStyle = 0 }
local BOX = { 0, FIGURES, W, STRIP } -- the map's edges

-----------------------------------------------------------------------------
-- Small shapes, their tables used again
-----------------------------------------------------------------------------

local quad, pair, tri = { {}, {}, {}, {} }, { {}, {} }, { {}, {}, {} }

local function fill(x0, y0, x1, y1, c)
    quad[1].x, quad[1].y, quad[2].x, quad[2].y = x0, y0, x0, y1
    quad[3].x, quad[3].y, quad[4].x, quad[4].y = x1, y1, x1, y0
    XPLMPolygon(c, quad, 4)
end

local function line(x0, y0, x1, y1, width, c)
    pair[1].x, pair[1].y, pair[2].x, pair[2].y = x0, y0, x1, y1
    XPLMLinesWithWidth(c, width, pair, 2)
end

local function text(x, y, size, s, just, c, font) XPLMFontDrawString(font or font_txt, c or color.text, size, x, y, s, just or LEFT) end

local function label(x, y, size, s, just, c, font) -- readable on any ground
    for dx = -2, 2, 2 do
        for dy = -2, 2, 2 do
            if dx ~= 0 or dy ~= 0 then text(x + dx, y + dy, size, s, just, color.back, font) end
        end
    end
    text(x, y, size, s, just, c, font)
end

local measured, measured_n = {}, 0
local function wide(font, size, s)
    local key = size .. (font == font_num and "b" or "r") .. s
    if not measured[key] then
        if measured_n > 500 then measured, measured_n = {}, 0 end
        measured[key], measured_n = XPLMFontMeasureString(font, size, s), measured_n + 1
    end
    return measured[key]
end

local fitted, fitted_n = {}, 0
local function fit(s, size, room) -- shortened to the room there is, by whole characters
    local key = size .. "/" .. math.floor(room) .. "/" .. s
    if not fitted[key] then
        if fitted_n > 300 then fitted, fitted_n = {}, 0 end
        local out = s
        while #out > 1 and wide(font_txt, size, out == s and s or out .. "...") > room do
            out = out:gsub("[%z\1-\127\194-\244][\128-\191]*$", "")
        end
        fitted[key], fitted_n = out == s and s or out .. "...", fitted_n + 1
    end
    return fitted[key]
end

-----------------------------------------------------------------------------
-- The map
-----------------------------------------------------------------------------

-- Places by their metres from the glider, on a sphere: right to a pixel over what the screen covers.
local scale, lat0, lon0, cos0, up_sin, up_cos = 1, 0, 0, 1, 0, 1
local function project(lat, lon)
    local dlon = (lon - lon0 + 540) % 360 - 180
    local north = (lat - lat0) * 111195
    -- the east at the middle latitude of the two places
    local east = dlon * 111195 * (cos0 - math.rad(lat - lat0) / 2 * R.sin0)
    local x, y = east * scale, north * scale
    return CX + x * up_cos - y * up_sin, CY + x * up_sin + y * up_cos
end

local rings, ring_n = {}, 0 -- zones to draw: a list of points, how many, colour, width
local function add_ring(points, c, width)
    local r = rings[ring_n + 1] or { at = {} }
    rings[ring_n + 1] = r
    local x0, y0, x1, y1 = 1e9, 1e9, -1e9, -1e9
    for i, p in ipairs(points) do
        local q = r.at[i] or {}
        r.at[i] = q
        q.x, q.y = project(p.lat, p.lon)
        x0, y0, x1, y1 = math.min(x0, q.x), math.min(y0, q.y), math.max(x1, q.x), math.max(y1, q.y)
    end
    if x1 < 0 or x0 > W or y1 < FIGURES or y0 > STRIP then return end
    r.n, r.color, r.width = #points, c, width
    ring_n = ring_n + 1
end

local legs, leg_n = {}, 0
local BIG = 1500
local function add_leg(ax, ay, bx, by, c, width) -- cut to near the screen: X-Plane gets no far-off corners
    local t0, t1, dx, dy = 0, 1, bx - ax, by - ay
    for _, e in ipairs({ { -dx, ax + BIG }, { dx, BIG - ax }, { -dy, ay + BIG }, { dy, BIG - ay } }) do
        if e[1] == 0 then if e[2] < 0 then return end
        else
            local t = e[2] / e[1]
            if e[1] < 0 then t0 = math.max(t0, t) else t1 = math.min(t1, t) end
        end
    end
    if t0 >= t1 then return end
    leg_n = leg_n + 1
    local l = legs[leg_n] or {}
    legs[leg_n] = l
    l[1], l[2], l[3], l[4], l.color, l.width = ax + t0 * dx, ay + t0 * dy, ax + t1 * dx, ay + t1 * dy, c, width
end

-- Names must not run into each other, nor over what is written on the map: one that finds no room is not shown.
local taken, taken_n = {}, 0
local function take(x0, y0, x1, y1)
    taken_n = taken_n + 1
    local r = taken[taken_n] or {}
    taken[taken_n], r[1], r[2], r[3], r[4] = r, x0, y0, x1, y1
end
local function take_free(x0, y0, x1, y1)
    if x0 < 0 or x1 > W or y0 < FIGURES or y1 > STRIP then return false end
    for i = 1, taken_n do
        local r = taken[i]
        if x0 < r[3] and x1 > r[1] and y0 < r[4] and y1 > r[2] then return false end
    end
    take(x0, y0, x1, y1)
    return true
end

local marks, mark_n = {}, 0
local function add_mark(lat, lon, name, c, size, short) -- the short name, where the whole one finds no room
    local x, y = project(lat, lon)
    if x < 0 or x > W or y < FIGURES or y > STRIP then return end
    mark_n = mark_n + 1
    local m = marks[mark_n] or {}
    marks[mark_n] = m
    m.x, m.y, m.name, m.short, m.color, m.size, m.at = x, y, name, short, c, size, nil
end
local NAME = 26
local function place_name(m)
    local w = wide(font_txt, NAME, m.name)
    if take_free(m.x + 12, m.y, m.x + 12 + w, m.y + 26) then m.at = m.x + 12
    elseif take_free(m.x - 12 - w, m.y, m.x - 12, m.y + 26) then m.at = m.x - 12 - w end
    return m.at
end
local function place_names()
    for i = 1, mark_n do take(marks[i].x - 8, marks[i].y - 8, marks[i].x + 8, marks[i].y + 8) end
    for i = 1, mark_n do
        local m = marks[i]
        if m.name ~= "" and not place_name(m) and m.short then
            m.name = m.short
            place_name(m)
        end
    end
end

local GLIDER = { 0, 24, 0, -20, -28, 4, 28, 4, -10, -17, 10, -17 } -- fuselage, wing, tail: px, nose up
local glider = {}
for i = 1, #GLIDER / 2 do glider[i] = { x = 0, y = 0 } end
local function prepare_glider()
    local a = math.rad(view.heading - view.up)
    local c, s = math.cos(a), math.sin(a)
    for i, v in ipairs(glider) do
        local x, y = GLIDER[2 * i - 1], GLIDER[2 * i]
        v.x, v.y = CX + x * c + y * s, CY + y * c - x * s
    end
end

local HEIGHTS = 6 -- colours of the track by height, from the lowest flown to the highest
local low, high
local function height_colour(_, h)
    return color.heights[math.max(1, math.min(HEIGHTS, math.floor((h - low) / math.max(high - low, 1) * HEIGHTS) + 1))]
end
local function climb_colour(te) return shades[track.kind(te)][1] end

local function heights_flown()
    local far = track.far
    if R.heights_n and far.n >= R.heights_n and far.n > 0 then -- only the points since the last look
        for k = 0, math.min(far.n - R.heights_n, far.n - 1) do
            local h = far.h[(far.last - k - 1) % #far.h + 1]
            low, high = math.min(low, h), math.max(high, h)
        end
    else
        low, high = 1e9, -1e9
        for i = 1, far.n do low, high = math.min(low, far.h[i]), math.max(high, far.h[i]) end
    end
    R.heights_n = far.n
    if high < low then low, high = 0, 1 end
end

local function prepare_task()
    local task = view.task
    if not (task and task.last) then return end
    local at, target = view.nav_index, view.target_index
    for i = 0, task.last do
        local p = task.points[i]
        local done = i < at or view.finished
        local c = done and color.done or i == at and color.active or color.pending
        if view.old then c = i == at and not view.finished and color.warn or color.done -- as it last was
        elseif i == 0 and at == 0 then c = view.armed_start and color.good or color.warn end
        for _, ring in ipairs(p.rings) do add_ring(ring, c, i == at and not view.finished and 4 or 2) end
        local x, y = project(p.lat, p.lon)
        if i > 0 then
            local q = task.points[i - 1]
            local ax, ay = project(q.lat, q.lon)
            -- the way looked at, bright from the point flown to on; the rest of the task under it
            local on_way = target >= 0 and i > at and i <= target
            add_leg(ax, ay, x, y, view.old and color.done or on_way and color.active or done and color.done or color.leg, on_way and 4 or 2)
        end
    end
    local bright = view.old and color.warn or color.active
    -- the names: the one looked at first, and each place once, as start and finish are often the same
    local function name(i)
        local p = task.points[i]
        for k = 1, mark_n do if marks[k].task and marks[k].lat == p.lat and marks[k].lon == p.lon then return end end
        local n = mark_n
        add_mark(p.lat, p.lon, p.label .. " " .. p.name, i == at and bright or view.old and color.past or color.text, 9, p.label)
        if mark_n > n then marks[mark_n].task, marks[mark_n].lat, marks[mark_n].lon = true, p.lat, p.lon end
    end
    if target >= 0 then name(target) end
    for i = at, task.last do name(i) end
    for i = 0, at - 1 do name(i) end
    local to = target < 0 and task.takeoff or task.points[at]
    if to and not (view.finished and target >= 0) then
        local x, y = project(to.lat, to.lon)
        add_leg(CX, CY, x, y, bright, 4)
        if target < 0 then add_mark(to.lat, to.lon, "T " .. to.name, bright, 9) end
    end
end

local far_verts, far_n = nil, 0
local WIND_LOW = FIGURES + 146 -- the top of the wind on the thermal's page

local function prepare_map()
    scale = W / (view.width * 1000)
    lat0, lon0 = view.lat, view.lon
    cos0, R.sin0 = math.cos(math.rad(lat0)), math.sin(math.rad(lat0))
    up_sin, up_cos = math.sin(math.rad(view.up)), math.cos(math.rad(view.up))
    map_info.layers = config.map_layers
    map_view.datLat, map_view.datLon, map_view.trueRotation = view.lat, view.lon, view.up
    map_view.mapRange, map_view.acfAlt = view.width / 2 / 1.852, view.msl / 0.3048
    ring_n, leg_n, mark_n, taken_n = 0, 0, 0, 0
    for i = 1, #marks do marks[i].task = nil end
    take(CX - 30, CY - 30, CX + 30, CY + 30)     -- the glider
    take(0, FIGURES, 130, FIGURES + 62)          -- the scale
    take(W - 150, FIGURES, W, FIGURES + 40)      -- the height over the ground
    take(0, STRIP - 84, 150, STRIP)              -- the wind, or the average
    if view.near then take(0, FIGURES + 62, 150, WIND_LOW) end -- the wind under the average
    take(W - 90, STRIP - 84, W, STRIP)           -- north and the clock
    if view.message then take(0, STRIP - 124, W, STRIP - 84) end
    prepare_task()
    for _, p in ipairs(view.places) do
        local chosen = p == view.goal and not view.task
        add_mark(p.lat, p.lon, p.name, chosen and color.active or color.text, chosen and 12 or 7)
        if chosen then
            local x, y = project(p.lat, p.lon)
            add_leg(CX, CY, x, y, color.active, 4)
        end
    end
    place_names()
    if view.near then far_verts, far_n = track.prepare_near(CX, CY, scale, shades)
    else
        if config.track_by_height ~= 0 then heights_flown() end
        far_verts, far_n = track.prepare_far(project, BOX, scale, config.track_by_height ~= 0 and height_colour or climb_colour)
    end
    prepare_glider()
end

local function draw_cross(x, y, r, c)
    line(x - r - 1, y, x + r + 1, y, 5, color.back) line(x, y - r - 1, x, y + r + 1, 5, color.back)
    line(x - r, y, x + r, y, 2, c) line(x, y - r, x, y + r, 2, c)
end

local function draw_wind(top) -- a small arrow the way the wind goes, and where it comes from
    local calm = view.wind < 1
    label(52, top - 38, 28, calm and "calm" or string.format("%03d\194\176", math.floor(view.wind_from / 5 + 0.5) * 5 % 360), LEFT)
    if calm then return end
    label(52, top - 70, 28, string.format("%.0f kt", view.wind), LEFT)
    local a = math.rad(view.wind_from + 180 - view.up)
    local s, c = math.sin(a), math.cos(a)
    local x, y = 28, top - 42
    line(x - s * 18, y - c * 18, x + s * 10, y + c * 10, 9, color.back)
    line(x - s * 17, y - c * 17, x + s * 8, y + c * 8, 4, color.label)
    tri[1].x, tri[1].y = x + s * 20, y + c * 20 -- clockwise, as X-Plane fills only those
    tri[2].x, tri[2].y = x + s * 4 + c * 9, y + c * 4 - s * 9
    tri[3].x, tri[3].y = x + s * 4 - c * 9, y + c * 4 + s * 9
    XPLMPolygon(color.label, tri, 3)
end

local function draw_map()
    local ground = map and view.ground
    if ground then XPLMMapDisplayDrawIn(map, map_info, map_view) end
    for i = 1, leg_n do
        local l = legs[i]
        if ground then line(l[1], l[2], l[3], l[4], l.width + 3, color.back) end
        line(l[1], l[2], l[3], l[4], l.width, l.color)
    end
    for i = 1, ring_n do
        local r = rings[i]
        if ground then XPLMLineStripWithWidth(color.back, r.width + 3, r.at, r.n) end
        XPLMLineStripWithWidth(r.color, r.width, r.at, r.n)
    end
    if far_n > 0 then
        XPLMSetLineCap(XPLMLineCap_t.xplm_LineCapRound)
        XPLMLinescWithWidth(view.near and 9 or 4, far_verts, far_n)
        XPLMSetLineCap(XPLMLineCap_t.xplm_LineCapButt)
    end
    for i = 1, mark_n do
        local m = marks[i]
        draw_cross(m.x, m.y, m.size, m.color)
        if m.at then label(m.at, m.y + 6, NAME, m.name, LEFT, m.color) end
    end
    if view.gs > 15 and not view.near then -- where the glider goes over the ground, to set against the way to fly
        local a = math.rad(view.track - view.up)
        line(CX + math.sin(a) * 34, CY + math.cos(a) * 34, CX + math.sin(a) * 120, CY + math.cos(a) * 120, 5, color.back)
        line(CX + math.sin(a) * 34, CY + math.cos(a) * 34, CX + math.sin(a) * 120, CY + math.cos(a) * 120, 2, color.text)
    end
    XPLMLinesWithWidth(color.back, 11, glider, #glider) -- a dark edge, to stand out
    XPLMLinesWithWidth(color.text, 6, glider, #glider)
    if ground and XPLMMapDisplayScaleMeter(map, map_info, map_view, CX, CY) <= 0 then label(CX, CY - 70, 28, "map loading", CENTER) end

    line(15, FIGURES + 14, 17 + W / 5, FIGURES + 14, 8, color.back) -- the scale: a fifth of the width
    line(16, FIGURES + 14, 16 + W / 5, FIGURES + 14, 4, color.text)
    local km = view.width / 5
    label(16, FIGURES + 24, 28, km < 1 and string.format("%.0f m", km * 1000) or string.format("%g km", km), LEFT)
    label(W - 10, FIGURES + 10, 28, "AGL " .. view.agl_text .. " " .. view.unit_height, RIGHT)
    label(W - 10, STRIP - 38, 28, view.up ~= 0 and "TRK" or "N", RIGHT, color.label)
    label(W - 10, STRIP - 70, 28, view.clock, RIGHT)
    if view.avg then -- the thermal's page: the average of 30 s in the wind's place, and the wind over the scale; blue until it is whole
        label(12, STRIP - 38, 28, "AVG 30 s", LEFT, color.label)
        label(12, STRIP - 82, 48, view.avg, LEFT, view.avg_whole and color.text or color.label, font_num)
        draw_wind(WIND_LOW)
    else draw_wind(STRIP) end
    if view.near then -- the colours, with the first and the last edge in m/s
        local x, y = W - 28, FIGURES + 52
        for i = 1, #track.EDGES + 1 do fill(x, y + (i - 1) * 20, x + 14, y + i * 20, shades[i][1]) end
        label(x - 6, y + 10, 24, "-1", RIGHT, color.label)
        label(x - 6, y + 90, 24, "+3", RIGHT, color.label)
    elseif config.track_by_height ~= 0 then
        local x, y = W - 28, FIGURES + 52
        for i = 1, HEIGHTS do fill(x, y + (i - 1) * 20, x + 14, y + i * 20, color.heights[i]) end
        label(x - 6, y, 24, R.low_text, RIGHT, color.label)
        label(x - 6, y + 100, 24, R.high_text, RIGHT, color.label)
    end
end

local function draw_message()
    if not view.message then return end
    local c = view.message_colour
    fill(0, STRIP - 124, W, STRIP - 86, color[c .. "_back"])
    local tail = view.message_tail or ""
    text(CX, STRIP - 116, 28, fit(view.message, 28, W - 16 - (tail ~= "" and wide(font_txt, 28, tail) or 0)) .. tail, CENTER, color.text)
end

-----------------------------------------------------------------------------
-- The strip, the figures, the lists
-----------------------------------------------------------------------------

local function draw_strip(fresh)
    local look = fresh and view.look
    fill(0, STRIP, W, H, look and color.look or color.back)
    line(0, STRIP, W, STRIP, 2, color.dim)
    local about = fresh and view.about and wide(font_txt, 24, view.about) or 0
    if fresh and view.about then text(W - 10, H - 32, 24, view.about, RIGHT, look and color.look_text or view.about_bad and color.bad or color.label) end
    local x = 12
    if fresh and view.tag then
        local w = math.max(34, wide(font_num, 28, view.tag) + 14)
        fill(x, H - 40, x + w, H - 6, look and color.look_text or color.active)
        text(x + w / 2, H - 33, 28, view.tag, CENTER, color.back, font_num)
        x = x + w + 8
    end
    text(x, H - 33, 30, fit(fresh and view.name or "---", 30, W - 20 - about - x), LEFT, color.text)
    text(196, STRIP + 10, 58, fresh and view.far_text or "---", RIGHT, color.text, font_num)
    text(206, STRIP + 12, 30, view.unit_far, LEFT, color.label)
    text(376, STRIP + 10, 58, fresh and view.turn_text or "---", RIGHT, color.text, font_num)
    if fresh and view.turn_way ~= "" then
        text(385, STRIP + 10, 46, view.turn_way, LEFT, color.active, font_num)
    end
    text(W - 10, STRIP + 12, 24, "turn", RIGHT, color.label)
end

local BOX_H = FIGURES / 3
local function draw_figures(fresh)
    fill(0, 0, W, FIGURES, color.back)
    line(0, FIGURES, W, FIGURES, 2, color.dim)
    for i = 1, 2 do line(0, i * BOX_H, W, i * BOX_H, 1, color.dim) end
    line(CX, 0, CX, FIGURES, 1, color.dim)
    for i, b in ipairs(boxes) do
        local x, y = i % 2 == 0 and CX or 0, FIGURES - math.ceil(i / 2) * BOX_H
        text(x + 10, y + BOX_H - 25, 22, b.label, LEFT, color.label)
        if fresh and b.note then text(x + CX - 10, y + BOX_H - 25, 22, b.note, RIGHT, color[(b.colour == "warn" or b.colour == "bad") and b.colour or "note"]) end
        local c = color[b.colour]
        text(x + 10, y + 12, 24, b.unit, LEFT, color.label)
        local size = #b.text > 6 and 44 or 56
        text(x + CX - 10, y + 13, size, fresh and b.text or "---", RIGHT, fresh and c or color.text, font_num)
    end
end

local ROW_H = 74
local function draw_list(fresh)
    fill(0, 0, W, STRIP, color.back)
    text(12, STRIP - 38, 32, fit(fresh and view.title or "---", 32, W - 24), LEFT, color.text)
    text(12, STRIP - 68, 24, fit(fresh and view.note or "", 24, W - 24), LEFT, view.note_colour and color[view.note_colour] or color.label)
    for i = 1, fresh and view.shown_rows or 0 do
        local r = rows[i]
        local y = STRIP - 80 - i * ROW_H
        if r.chosen then fill(0, y, W, y + ROW_H - 4, color.chosen) end
        text(30, y + 38, 30, r.tag, CENTER, color[r.colour], font_num)
        text(58, y + 38, 30, fit(r.title, 30, W - 68), LEFT, color[r.colour])
        text(58, y + 10, 24, fit(r.about, 24, W - 68), LEFT, r.colour == "past" and color.past or color.label)
    end
    for i, name in ipairs(view.buttons or {}) do
        local x0, x1 = (i - 1) * W / 3 + 4, i * W / 3 - 4
        local armed = fresh and view.armed and view.armed.what == (i == 1 and "left" or i == 3 and "right")
        fill(x0, 6, x1, BUTTONS - 6, armed and color.bad_back or color.button)
        text((x0 + x1) / 2, armed and 50 or 38, 28, name, CENTER, color.text)
        if armed then text((x0 + x1) / 2, 18, 24, "touch again", CENTER, color.text) end
    end
end

function R.prepare()
    view.unit_far = view.unit_height == "ft" and "nm" or "km"
    if view.page <= 4 then
        view.buttons = nil
        if view.lost then return end
        prepare_map()
        if config.track_by_height ~= 0 and low and high then R.low_text, R.high_text = S.height(low), S.height(high) end
    end
end

local function draw()
    fill(0, 0, W, H, color.back)
    if not view.t then return end
    local fresh = XPLMGetElapsedTime() - view.t < S.STALE_S
    if view.page <= 4 then
        if fresh and not view.lost then draw_map() end
        if fresh then draw_message() end
        draw_figures(fresh)
    else draw_list(fresh) end
    draw_strip(fresh)
end
R.draw = draw

-----------------------------------------------------------------------------
-- The device
-----------------------------------------------------------------------------

local volts_now = {}
local function brightness(_, ambient)
    XPLMGetDatavf(S.sim.volts, volts_now, config.power_bus, 1)
    if (volts_now[1] or 0) < config.power_min_volts then return 0 end
    return math.max(0.02, math.min(1, ambient))
end

local function touched(x, y, status) -- in the window over the view; in the cockpit the .obj has the same areas
    if status == XPLMMouseStatus.xplm_MouseDown then
        S.touch(y >= STRIP and "strip" or y < BUTTONS and (x < W / 3 and "left" or x < 2 * W / 3 and "middle" or "right")
            or y < FIGURES and "figures" or "map")
    end
    return true
end

local function add_font(file, chars)
    local font = XPLMCreateFont(XPLMCharSet_t[chars])
    if not XPLMFontAddFace(font, "Resources/fonts/" .. file) then S.log("font not loaded: " .. file) end
    return font
end

function R.start()
    LEFT, CENTER = XPLMJustification_t.xplm_JustLeft, XPLMJustification_t.xplm_JustCenter
    RIGHT = XPLMJustification_t.xplm_JustRight
    for name, c in pairs({
        back = { 0, 0, 0 }, text = { 1, 1, 1 }, label = { 0.45, 0.80, 1 }, note = { 0.65, 0.70, 0.76 }, dim = { 0.35, 0.38, 0.42 },
        past = { 0.55, 0.58, 0.62 }, active = { 1, 0.35, 0.75 }, pending = { 0.45, 0.80, 1 }, done = { 0.45, 0.48, 0.52 },
        leg = { 0.55, 0.65, 0.80 }, good = { 0.35, 0.95, 0.45 }, warn = { 1, 0.80, 0.20 }, bad = { 1, 0.40, 0.35 },
        good_back = { 0.05, 0.38, 0.12 }, warn_back = { 0.42, 0.29, 0 }, bad_back = { 0.55, 0.06, 0.05 }, note_back = { 0.10, 0.22, 0.34 },
        look = { 0.24, 0.16, 0 }, look_text = { 1, 0.80, 0.20 }, chosen = { 0.10, 0.22, 0.34 }, button = { 0.16, 0.19, 0.23 },
    }) do color[name] = XPLMMakeColor(c[1], c[2], c[3], 1) end
    color.heights = {}
    for i, c in ipairs({ { 0.30, 0.40, 1 }, { 0.20, 0.75, 1 }, { 0.30, 0.90, 0.45 }, { 1, 0.90, 0.20 }, { 1, 0.55, 0.10 }, { 1, 0.20, 0.20 } }) do
        color.heights[i] = XPLMMakeColor(c[1], c[2], c[3], 1)
    end
    for i, c in ipairs({ { 0.20, 0.35, 1.00 }, { 0.35, 0.75, 1.00 }, { 0.90, 0.90, 0.90 }, { 1.00, 0.88, 0.15 },
        { 1.00, 0.52, 0.05 }, { 1.00, 0.15, 0.12 }, { 0.5, 0.5, 0.5 } }) do -- the last: no total energy to read
        shades[i] = {}
        for k = 1, track.SHADES do -- darker, not see-through, which would show where the pieces overlap
            local f = (track.SHADES + 1 - k) / track.SHADES
            shades[i][k] = XPLMMakeColor(c[1] * f, c[2] * f, c[3] * f, 1)
        end
    end
    font_num, font_txt = add_font("Roboto-Bold.ttf", "xplm_CharSetASCII"), add_font("Roboto-Regular.ttf", "xplm_CharSetUnicode")
end

function R.stop()
    if font_num then XPLMDestroyFont(font_num) end
    if font_txt then XPLMDestroyFont(font_txt) end
    font_num, font_txt = nil, nil
end

function R.show_window(on) -- the same screen over the view, see-through where it is black
    if on == nil then on = not XPLMIsAvionicsPopupVisible(R.device) end
    if on then -- whole and clear of the left edge; the pilot can move it from there
        local b = XPLMGetScreenBoundsGlobal()
        XPLMSetAvionicsGeometry(R.device, b.outLeft + 240, b.outBottom + 40 + H, b.outLeft + 240 + W, b.outBottom + 40)
    end
    XPLMSetAvionicsPopupVisible(R.device, on)
end

function R.enable()
    map = XPLMCreateMapDisplay({ pilotIndex = 0 })
    R.device = XPLMCreateAvionicsEx({
        screenWidth = W, screenHeight = H, bezelWidth = W, bezelHeight = H,
        screenOffsetX = 0, screenOffsetY = 0, drawOnDemand = true,
        drawCallback = draw, brightnessCallback = brightness, screenTouchCallback = touched,
        deviceID = S.DEVICE, deviceName = "XP-Soar 7",
        contentType = XPLMWindowContentType.xplm_WindowContentTypePanelGraphics,
    })
    R.show_window(config.window ~= 0)
end

function R.disable()
    if R.device then XPLMDestroyAvionics(R.device) R.device = nil end -- first the screen that draws the map
    if map then XPLMDestroyMapDisplay(map) map = nil end
end

return R
end
