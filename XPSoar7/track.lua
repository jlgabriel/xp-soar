-- XP-Soar 7: where the glider has been. Two tracks, a point a second of simulator time in each:
--   near   in the thermal, in the air mass: the wind's drift is taken out, so circles in a thermal that goes with
--          the wind lie on each other; the last thermal_seconds, fading
--   far    over the ground, six hours, for the map; each piece coloured by climb or by height
-- A piece's climb is the mean total energy while it was flown; not known, it is grey. None is added in a pause or a
-- replay; a jump, a new flight or the ground starts both again.

return function(config, sim, metres, reach, climb_now)

local NEAR, FAR, POINT_S = 180, 6 * 3600, 1
local SHADES = 12                -- steps from the whole colour to none
local EDGES = { -1, 0, 1, 2, 3 } -- m/s, between one colour and the next
local GREY = #EDGES + 2
local BLOCK = 16                 -- far points looked at together, to leave out those off the screen
local MOST = 1500                -- pieces drawn at most

local T = { n = 0, count = 0, EDGES = EDGES, GREY = GREY, SHADES = SHADES }
local near = { n = 0, last = 0, x = {}, y = {}, t = {}, kind = {} }
local far = { n = 0, last = 0, lat = {}, lon = {}, h = {}, te = {} } -- te: false while not known
local at = { x = 0, y = 0 }
T.near, T.far, T.at = near, far, at
local verts = {}
for i = 1, NEAR do near.x[i], near.y[i], near.t[i], near.kind[i] = 0, 0, 0, 1 end
for i = 1, 2 * MOST do verts[i] = { x = 0, y = 0, color = 0 } end

function T.kind(te)
    if not te then return GREY end
    local i = 1
    while EDGES[i] and te >= EDGES[i] do i = i + 1 end
    return i
end

local function finite(v) return v == v and math.abs(v) < math.huge end
local function mean() return at.te_n > 0 and at.te_sum / at.te_n or nil end

local function add()
    local te = mean()
    local i = near.last % NEAR + 1
    near.last, near.n = i, math.min(near.n + 1, NEAR)
    near.x[i], near.y[i], near.t[i], near.kind[i] = at.x, at.y, at.t, T.kind(te)
    i = far.last % FAR + 1
    far.last, far.n = i, math.min(far.n + 1, FAR)
    far.lat[i], far.lon[i], far.h[i], far.te[i] = at.lat, at.lon, at.height, te or false
    at.point_t, at.te_sum, at.te_n = at.t, 0, 0
end

function T.clear() near.n, far.n, at.t = 0, 0, nil end

function T.follow()
    if XPLMGetDatai(sim.replay) ~= 0 then return end
    if XPLMGetDatai(sim.on_ground) ~= 0 then T.clear() return end
    local t, lat, lon = XPLMGetDataf(sim.time), XPLMGetDatad(sim.lat), XPLMGetDatad(sim.lon)
    local height, wind_x, wind_z = XPLMGetDatad(sim.height), XPLMGetDataf(sim.wind_x), XPLMGetDataf(sim.wind_z)
    if not (finite(t) and finite(lat) and finite(lon) and finite(height) and finite(wind_x) and finite(wind_z)) then return end -- on from the last good place
    local east, north, dt = 0, 0, 0
    if at.t then
        dt = t - at.t
        east, north = metres(at.lat, at.lon, lat, lon)
        if dt < 0 or math.max(math.abs(north), math.abs(east), math.abs(height - at.height)) > reach(dt) then T.clear() end
    end
    if XPLMGetDatai(sim.paused) ~= 0 or at.t == t then return end
    local first = not at.t
    at.t, at.lat, at.lon, at.height = t, lat, lon, height
    if first then
        at.x, at.y, at.te_sum, at.te_n = 0, 0, 0, 0
        add()
        return
    end
    -- X-Plane's z goes south
    at.x = at.x + east - wind_x * dt
    at.y = at.y + north + wind_z * dt
    local te = climb_now()
    if te then at.te_sum, at.te_n = at.te_sum + te, at.te_n + 1 end
    if t - at.point_t >= POINT_S then add() end
end

local count
local function put(x0, y0, x1, y1, c)
    if count >= 2 * MOST then return end
    local a, b = verts[count + 1], verts[count + 2]
    a.x, a.y, a.color, b.x, b.y, b.color = x0, y0, c, x1, y1, c
    count = count + 2
end

-- Round the glider at cx, cy, north up; px a metre. shades[kind][1 to SHADES], whole to dark.
function T.prepare_near(cx, cy, scale, shades)
    count = 0
    if near.n > 0 and at.t then
        local from = (near.last - near.n) % NEAR + 1
        for _ = 2, near.n do
            local to = from % NEAR + 1
            local left = (config.thermal_seconds - (at.t - near.t[to])) / config.thermal_seconds * 1.5
            local c = shades[near.kind[to]][math.max(1, SHADES + 1 - math.ceil(left * SHADES))]
            if c then
                put(cx + (near.x[from] - at.x) * scale, cy + (near.y[from] - at.y) * scale,
                    cx + (near.x[to] - at.x) * scale, cy + (near.y[to] - at.y) * scale, c)
            end
            from = to
        end
        if at.t > at.point_t then
            put(cx + (near.x[from] - at.x) * scale, cy + (near.y[from] - at.y) * scale, cx, cy, shades[T.kind(mean())][1])
        end
    end
    T.count = count
    return verts, count
end

-- On the map: `project(lat, lon)` gives the place on the screen, `box` its edges. Pieces some 4 px long, so that six
-- hours cost no more than the screen shows. colour(te or false, height)
function T.prepare_far(project, box, scale, colour)
    count = 0
    if far.n < 2 then T.count = 0 return verts, 0 end
    local step = math.max(1, math.min(BLOCK, math.floor(4 / (30 * scale))))
    local slack = BLOCK * 90 * scale -- px a block can reach past its first point
    local i, last = 0, far.n - 1     -- from the newest back: past MOST the oldest are left out
    local function place(k) return (far.last - k - 1) % FAR + 1 end
    if at.t then -- from the newest point to the glider
        local p = place(0)
        local x, y = project(far.lat[p], far.lon[p])
        local x1, y1 = project(at.lat, at.lon)
        put(x, y, x1, y1, colour(mean() or false, at.height))
    end
    while i < last do
        local p = place(i)
        local x, y = project(far.lat[p], far.lon[p])
        if x < box[1] - slack or x > box[3] + slack or y < box[2] - slack or y > box[4] + slack then
            i = i + BLOCK
        else
            local stop = math.min(i + BLOCK, last)
            while i < stop do
                local j = math.min(i + step, last)
                local sum, n = 0, 0
                for k = i, j - 1 do
                    local te = far.te[place(k)]
                    if te then sum, n = sum + te, n + 1 end
                end
                local q = place(j)
                local x1, y1 = project(far.lat[q], far.lon[q])
                put(x1, y1, x, y, colour(n > 0 and sum / n, far.h[p]))
                i, p, x, y = j, q, x1, y1
            end
        end
    end
    T.count = count
    return verts, count
end

return T
end
