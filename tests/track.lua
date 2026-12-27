-- The track: in the air mass, over the ground, and with readings that are not numbers.
assert(loadstring(bytes_of("tests/xplane.lua"), "@xplane.lua"))()
local METRES = 111195 -- in a degree, at the equator

local function begin()
    local at = { time = 0, lat = 0, lon = 0, height = 1000, wind_x = 0, wind_z = 0, paused = 0, replay = 0, on_ground = 0 }
    XPLMGetDataf = function(name) return at[name] end
    XPLMGetDatad, XPLMGetDatai = XPLMGetDataf, XPLMGetDataf
    local names = setmetatable({}, { __index = function(_, k) return k end })
    local track = part("track", { thermal_seconds = 90 }, names, function(lat0, lon0, lat, lon) return (lon - lon0) * METRES, (lat - lat0) * METRES end,
        function(dt) return 150 * dt + 30 end, function() return 1 end)
    track.follow()
    return track, at
end
local function fly(track, at, east, north, seconds) -- metres over the ground
    at.time, at.lon, at.lat = at.time + seconds, at.lon + east / METRES, at.lat + north / METRES
    track.follow()
end

test("the wind is taken out of the near track, and not of the far one", function()
    local track, at = begin()
    at.wind_x, at.wind_z = 5, -3 -- to the east and to the north
    for _ = 1, 20 do fly(track, at, 5, 3, 1) end
    near(track.at.x, 0, 1e-6) near(track.at.y, 0, 1e-6)
    near(track.far.lat[track.far.last] * METRES, 60, 1e-6)
end)

test("one reading that is not a number is left out, and the track goes on", function()
    for _, name in ipairs({ "lat", "lon", "height", "wind_x", "wind_z", "time" }) do
        for _, bad in ipairs({ 0 / 0, 1 / 0 }) do
            local track, at = begin()
            for _ = 1, 5 do fly(track, at, 10, 0, 1) end
            local good = at[name]
            at[name] = bad track.follow()
            at[name] = good
            for _ = 1, 5 do fly(track, at, 10, 0, 1) end
            near(track.at.x, 100, 1e-6, name) near(track.at.y, 0, 1e-6, name)
            same(track.near.n, 11, name)
        end
    end
end)

test("a jump begins it again", function()
    local track, at = begin()
    for _ = 1, 5 do fly(track, at, 10, 0, 1) end
    fly(track, at, 5000, 0, 1)
    same(track.near.n .. " " .. track.far.n, "1 1")
end)
