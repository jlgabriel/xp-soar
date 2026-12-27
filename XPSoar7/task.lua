-- XP-Soar 7: a task ready to fly, its zones, and the progress along it. No X-Plane here: places, times and heights come
-- in as numbers. Ported from XP-Gliding's xp_gliding/nav/task.py and geodesy.py, against which the tests compare it.
--
-- A zone lies round a centre line through its point, whose bearing into the zone (axis) comes from its style: 0 fixed
-- (a12 + 180), 1 the outside of the turn, 2 away from the next point, 3 away from the one before, 4 away from the start.
-- A line is the half-plane on the axis side, r1 to each side: behind a start line, beyond a finish line. So the start is
-- taken on leaving its zone, and every other point on entering its own. Only the point flown to is looked at, and the
-- start until the first turn point is taken: crossed again, it begins the task again. A zone with height limits counts
-- only within them. After a jump, or a step by hand, a point is taken only by an entry seen afterwards.
--
-- On the sphere: degrees in and out, metres, true bearings.

return function()

local T = {}
local EARTH_R = 6371000
local JUMP_MS = 150      -- faster than a glider flies
local MAX_RADIUS = 1000e3
local CIRCLE, ARC_STEP = 48, 5 -- sides of a circle drawn; degrees between an arc's points
local SPEED_AFTER_S = 10 -- the task's speed is shown from this long after the start
T.TAKEOFF = -1           -- the target's index when it is the takeoff, which is not a task point

local function finite(v) return v and v == v and math.abs(v) < math.huge end

-----------------------------------------------------------------------------
-- The sphere
-----------------------------------------------------------------------------

function T.distance(lat1, lon1, lat2, lon2)
    local p1, p2 = math.rad(lat1), math.rad(lat2)
    local a = math.sin((p2 - p1) / 2) ^ 2 + math.cos(p1) * math.cos(p2) * math.sin(math.rad(lon2 - lon1) / 2) ^ 2
    return 2 * EARTH_R * math.asin(math.sqrt(math.min(1, a)))
end

function T.bearing(lat1, lon1, lat2, lon2)
    local p1, p2, dl = math.rad(lat1), math.rad(lat2), math.rad(lon2 - lon1)
    local y = math.sin(dl) * math.cos(p2)
    local x = math.cos(p1) * math.sin(p2) - math.sin(p1) * math.cos(p2) * math.cos(dl)
    if x == 0 and y == 0 then return 0 end
    return math.deg(math.atan2(y, x)) % 360
end

function T.destination(lat, lon, bearing, distance)
    local p1, b, d = math.rad(lat), math.rad(bearing), distance / EARTH_R
    local s = math.sin(p1) * math.cos(d) + math.cos(p1) * math.sin(d) * math.cos(b)
    local l = math.rad(lon) + math.atan2(math.sin(b) * math.sin(d) * math.cos(p1), math.cos(d) - math.sin(p1) * s)
    return math.deg(math.asin(s)), (math.deg(l) + 540) % 360 - 180
end
local distance, bearing, destination = T.distance, T.bearing, T.destination

-----------------------------------------------------------------------------
-- Zones
-----------------------------------------------------------------------------

local Zone = {}
Zone.__index = Zone

local function clamp(v, low, high) return math.max(low, math.min(high, v)) end

local function away(p, q) -- the bearing at p away from q; none if they are the same place
    if distance(p.lat, p.lon, q.lat, q.lon) < 1 then return nil end
    return (bearing(p.lat, p.lon, q.lat, q.lon) + 180) % 360
end

local function axis_of(style, a12, i, points, last) -- points from 1, the start
    local p = points[i]
    if style == 0 then return ((a12 or 0) + 180) % 360 end
    if style == 1 then
        if i == 1 then style = 2
        elseif i == last then style = 3
        else
            local before, after = points[i - 1], points[i + 1]
            local b_in = math.rad(bearing(p.lat, p.lon, before.lat, before.lon))
            local b_out = math.rad(bearing(p.lat, p.lon, after.lat, after.lon))
            local x, y = math.sin(b_in) + math.sin(b_out), math.cos(b_in) + math.cos(b_out)
            if math.sqrt(x * x + y * y) < 1e-9 then return (math.deg(b_in) + 90) % 360 end -- straight through
            return (math.deg(math.atan2(x, y)) + 180) % 360
        end
    end
    local axis
    if style == 2 and i < last then axis = away(p, points[i + 1])
    elseif style == 3 and i > 1 then axis = away(p, points[i - 1])
    elseif style == 4 and i > 1 then axis = away(p, points[1]) end
    return axis or away(p, points[i > 1 and i - 1 or i + 1]) or 0
end

-- What a point has when its file gives no zone: a start line of 2 km, cylinders of 500 m at the rest.
local START, POINT, FINISH = { style = 2, r1 = 1000, line = true }, { style = 1, r1 = 500 }, { style = 3, r1 = 500 }

local function make_zone(spec, i, points)
    local last = #points
    local usual = i == 1 and START or i == last and FINISH or POINT
    local s = spec or usual
    local z = setmetatable({ lat = points[i].lat, lon = points[i].lon, line = s.line and true or false, max = s.max, min = s.min }, Zone)
    z.axis = axis_of(s.style or usual.style, s.a12, i, points, last) % 360
    z.r1 = clamp(s.r1 or usual.r1, 1, MAX_RADIUS)
    z.a1 = clamp(s.a1 or 180, 0, 180)
    z.r2 = clamp(s.r2 or 0, 0, z.r1)
    z.a2 = clamp(s.a2 or 0, 0, 180)
    return z
end

function Zone:height(msl) -- "high" or "low" against the limits; none within them, without them, or not known
    if not finite(msl) then return nil end
    return self.max and msl > self.max and "high" or self.min and msl < self.min and "low" or nil
end

function Zone:cylinder() return not self.line and self.a1 >= 180 and (self.r2 <= 0 or self.a2 >= 180) end

function Zone:along_across(lat, lon) -- of a line: metres into the zone, and across
    local d = distance(self.lat, self.lon, lat, lon)
    if d == 0 then return 0, 0 end
    local off = math.rad(bearing(self.lat, self.lon, lat, lon) - self.axis)
    return d * math.cos(off), d * math.sin(off)
end

function Zone:contains(lat, lon)
    if self.line then
        local along, across = self:along_across(lat, lon)
        return along > 0 and math.abs(across) <= self.r1
    end
    local d = distance(self.lat, self.lon, lat, lon)
    local off = d > 0 and math.abs((bearing(self.lat, self.lon, lat, lon) - self.axis + 180) % 360 - 180) or 0
    if d <= self.r2 and self.r2 > 0 then return self.a2 > 0 and off <= self.a2 end
    return d <= self.r1 and off <= self.a1
end

local function crossing(zone, a0, c0, a1, c1) -- +1 into the zone, -1 out, 0 not; and how far along the way
    if (a0 > 0) == (a1 > 0) then return 0, 0 end
    local f = a0 ~= a1 and a0 / (a0 - a1) or 0
    if math.abs(c0 + f * (c1 - c0)) > zone.r1 then return 0, f end
    return a1 > 0 and 1 or -1, f
end

local function arc(z, ring, radius, half, back)
    local steps = math.max(2, math.ceil(2 * half / ARC_STEP))
    for i = 0, steps do
        local k = back and steps - i or i
        local lat, lon = destination(z.lat, z.lon, z.axis - half + 2 * half * k / steps, radius)
        ring[#ring + 1] = { lat = lat, lon = lon }
    end
end

local function sector(z, outer, half, inner)
    local ring = {}
    arc(z, ring, outer, half)
    if inner > 0 then arc(z, ring, inner, half, true)
    elseif half < 180 then ring[#ring + 1] = { lat = z.lat, lon = z.lon } end
    ring[#ring + 1] = ring[1]
    return ring
end

function Zone:rings() -- to be drawn
    if self.line then
        local ring = {}
        for side = -90, 90, 180 do
            local lat, lon = destination(self.lat, self.lon, self.axis + side, self.r1)
            ring[#ring + 1] = { lat = lat, lon = lon }
        end
        return { ring }
    elseif self:cylinder() then
        local ring = {}
        for i = 0, CIRCLE do
            local lat, lon = destination(self.lat, self.lon, 360 * i / CIRCLE, self.r1)
            ring[#ring + 1] = { lat = lat, lon = lon }
        end
        return { ring }
    end
    local out = { sector(self, self.r1, self.a1, self.r2) }
    if self.r2 > 0 and self.a2 > 0 then out[2] = sector(self, self.r2, self.a2, 0) end
    return out
end

function Zone:words()
    local function size(m) return m >= 1000 and string.format("%.3g km", m / 1000) or string.format("%.0f m", m) end
    if self.line then return "line " .. size(2 * self.r1) end
    return (self:cylinder() and "cylinder " or "sector ") .. size(self.r1)
end

-----------------------------------------------------------------------------
-- The task: `points` from 0, the start, to `last`, as the screen takes them
-----------------------------------------------------------------------------

function T.title(def) -- the file's name for it, or its points' names
    if def.name ~= "" then return def.name end
    local names = {}
    for i, p in ipairs(def.points) do names[i] = p.name end
    return table.concat(names, " - ")
end

-- What a task is, as a text: name, points and zones. Its file may be edited between the pilot's choice and the loading,
-- so a task is known by its file and this, and its number in the file only says which of two the same. Elevations and the takeoff
-- are not in it: one corrected in the file is no other task, and the arrival is worked out with the file's.
function T.key(def)
    local out = { T.title(def) }
    for i, p in ipairs(def.points) do
        out[#out + 1] = string.format("%s %.6f %.6f", p.name, p.lat, p.lon)
        local z = def.zones[i - 1]
        if z then
            for _, k in ipairs({ "style", "r1", "a1", "r2", "a2", "a12", "line", "max", "min" }) do out[#out + 1] = tostring(z[k] or "-") end
        end
    end
    return table.concat(out, "\t")
end

function T.total(def)
    local sum = 0
    for i = 2, #def.points do
        local a, b = def.points[i - 1], def.points[i]
        sum = sum + distance(a.lat, a.lon, b.lat, b.lon)
    end
    return sum
end

function T.make(def, file)
    local task = { file = file, name = T.title(def), key = T.key(def), takeoff = def.takeoff, remarks = def.remarks, points = {},
        last = #def.points - 1, total = 0 }
    for i, p in ipairs(def.points) do
        local z, k, q = make_zone(def.zones[i - 1], i, def.points), i - 1, def.points[i - 1]
        local leg = q and distance(q.lat, q.lon, p.lat, p.lon) or 0
        task.total = task.total + leg
        task.points[k] = { role = k == 0 and "start" or k == task.last and "finish" or "point",
            label = k == 0 and "S" or k == task.last and "F" or tostring(k), name = p.name, lat = p.lat, lon = p.lon, elev = p.elev,
            min = z.min, max = z.max, leg = leg, zone = z:words(), rings = z:rings(), area = z }
    end
    return task
end

-----------------------------------------------------------------------------
-- The progress
-----------------------------------------------------------------------------

local Progress = {}
Progress.__index = Progress

function T.progress(task)
    return setmetatable({ task = task, active = 0, started = false, finished = false, point_in = false, geo_in = false, lines = {} }, Progress)
end

function Progress:forget_place() self.lines, self.start_in, self.point_in, self.geo_in = {}, nil, nil, false end

function Progress:clock_moved(by) -- the simulator's clock was set by so many seconds: the task's own goes on
    self.start_t, self.finish_t = self.start_t and self.start_t + by, self.finish_t and self.finish_t + by
    self.t, self.last = nil, nil
end

local function between(a, b, f) if a and b then return a + f * (b - a) end return b end

function Progress:cross(index, lat, lon) -- how the line of a zone was crossed since the last place, and the height and time there
    local zone, before = self.task.points[index].area, self.lines[index]
    local along, across = zone:along_across(lat, lon)
    self.lines[index] = { along = along, across = across, msl = self.msl, t = self.t }
    if not before then return 0, self.msl, self.t end
    local way, f = crossing(zone, before.along, before.across, along, across)
    return way, between(before.msl, self.msl, f), between(before.t, self.t, f)
end

function Progress:drop_target()
    if self.browsed and self.browsed ~= T.TAKEOFF and self.browsed <= self.active then self.browsed = nil end
end

function Progress:line_from(index, lat, lon) -- flown to from here on: its line is crossed from this place, not from the next
    local zone = self.task.points[index].area
    self.lines[index] = nil
    if zone.line then self:cross(index, lat, lon) end
end

function Progress:watch_start(lat, lon)
    local zone, left, msl, t = self.task.points[0].area, nil, self.msl, self.t
    if zone.line then
        local way
        way, msl, t = self:cross(0, lat, lon)
        left = way == -1
    else
        local inside, was = zone:contains(lat, lon), self.start_in
        self.start_in, left = inside, was == true and not inside
    end
    if not left then return nil end
    if zone:height(msl) then return "refused", 0, zone:height(msl) end
    self.started, self.start_t, self.active = true, t, 1
    self:drop_target()
    self.start_in, self.point_in, self.geo_in = nil, false, false
    self:line_from(1, lat, lon)
    return "taken", 0
end

function Progress:watch_point(lat, lon)
    local index = self.active
    local zone, entered, t, refused = self.task.points[index].area, false, self.t, nil
    if zone.line then
        local way, msl
        way, msl, t = self:cross(index, lat, lon)
        entered, refused = way == 1, way == 1 and zone:height(msl) or nil
        if refused then entered = false end
    else
        local geo_in, height = zone:contains(lat, lon), zone:height(self.msl)
        if geo_in and height and not self.geo_in then refused = height end -- said once each time the zone is reached
        self.geo_in = geo_in
        local inside, was = geo_in and not height, self.point_in
        self.point_in, entered = inside, inside and was == false
    end
    if not entered then
        if refused then return "refused", index, refused end
        return nil
    end
    self.point_in, self.geo_in = false, false
    if index == self.task.last then self.finished, self.finish_t = true, t
    else
        self.active = index + 1
        self:line_from(self.active, lat, lon)
    end
    self:drop_target()
    return "taken", index
end

-- A new place, at simulator time t (s) and msl metres above the sea. Gives back "taken" and the point's index, or "refused",
-- the index and "high" or "low"; or nothing. A reading that is not a number is skipped, and the last place forgotten.
function Progress:update(lat, lon, t, msl)
    if not (finite(lat) and finite(lon) and finite(t) and finite(msl)) then
        self.last = nil
        self:forget_place()
        return nil
    end
    local last = self.last
    self.msl, self.t, self.last = msl, t, { t = t, lat = lat, lon = lon }
    if last then
        local dt = t - last.t
        if dt < 0 or distance(last.lat, last.lon, lat, lon) > JUMP_MS * math.max(dt, 0) + 1 then self:forget_place() end
    end
    if self.finished then return nil end
    local what, index, why
    if self.active <= 1 then what, index, why = self:watch_start(lat, lon) end
    if self.active >= 1 and what ~= "taken" then
        local other, i, w = self:watch_point(lat, lon)
        if other then what, index, why = other, i, w end
    end
    return what, index, why
end

function Progress:step(delta, t) -- by hand; a start or a finish by hand is timed with t
    if finite(t) then self.t = t end
    if delta > 0 then
        if self.finished then return end
        if self.active == self.task.last then self.finished = true else self.active = self.active + 1 end
        self.started = true
    else
        if self.finished then self.finished = false elseif self.active > 0 then self.active = self.active - 1 end
        self.started = self.active > 0
    end
    self.start_t = self.started and (self.start_t or self.t) or nil
    self.finish_t = self.finished and (self.finish_t or self.t) or nil
    self:drop_target()
    self:forget_place()
end

function Progress:at() return self.finished and self.task.last + 1 or self.active end -- where it stands, for a request

function Progress:target()
    if self.browsed == T.TAKEOFF and self.task.takeoff then return T.TAKEOFF end
    return self.browsed and self.browsed > self.active and self.browsed or self.active
end

function Progress:browse(delta) -- along the takeoff, if there is one, and the points from the one flown to on
    local first = self.task.takeoff and -1 or 0        -- as places in a row: -1 the takeoff, 0 the point flown to
    local now = self:target()
    local place = clamp((now == T.TAKEOFF and -1 or now - self.active) + delta, first, self.task.last - self.active)
    self.browsed = place == -1 and T.TAKEOFF or place > 0 and self.active + place or nil
end

function Progress:follow() self.browsed = nil end

function Progress:route(lat, lon) -- the legs to the target, { metres, course }: through the point flown to and those between
    local task, target = self.task, self:target()
    local first = target == T.TAKEOFF and task.takeoff or task.points[self.active]
    local legs = { { distance(lat, lon, first.lat, first.lon), bearing(lat, lon, first.lat, first.lon) } }
    for i = self.active + 1, target do
        local a, b = task.points[i - 1], task.points[i]
        legs[#legs + 1] = { b.leg, bearing(a.lat, a.lon, b.lat, b.lon) }
    end
    return legs
end

function Progress:floor() -- the height the target is to be reached at: its elevation, or its zone's minimum when higher
    local target = self:target()
    if target == T.TAKEOFF then return self.task.takeoff.elev end
    local p = self.task.points[target]
    return p.elev and p.min and math.max(p.elev, p.min) or p.elev or p.min
end

function Progress:left(lat, lon)
    if self.finished then return 0 end
    local p = self.task.points[self.active]
    local sum = distance(lat, lon, p.lat, p.lon)
    for i = self.active + 1, self.task.last do sum = sum + self.task.points[i].leg end
    return sum
end

function Progress:times(t, left) -- seconds since the start, and the task's speed in m/s
    local stop = self.finished and self.finish_t or t
    if not (self.started and self.start_t and stop) then return nil end
    local s = math.max(stop - self.start_t, 0)
    return s, s >= SPEED_AFTER_S and math.max(self.task.total - left, 0) / s or nil
end

return T
end
