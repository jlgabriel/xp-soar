-- A made-up X-Plane, as much of it as the task (nav.lua) and the known places need: its readings are fields of `sim`, its files are in memory.
local X = { sim = {}, files = {}, airports = {}, now = 0, logged = {} }

XPLMGetDataf = function(name) return X.sim[name] end
XPLMGetDatad, XPLMGetDatai = XPLMGetDataf, XPLMGetDataf
XPLMFindCommand = function() return nil end
XPLMCommandPhase = {}
XPLMNavType, XPLM_NAV_NOT_FOUND = { xplm_Nav_Airport = 1 }, -1
XPLMFindFirstNavAidOfType = function() return X.airports[1] and 1 or XPLM_NAV_NOT_FOUND end
XPLMFindLastNavAidOfType = function() return X.airports[1] and #X.airports or XPLM_NAV_NOT_FOUND end
XPLMGetNextNavAid = function(at) return at + 1 end
XPLMGetNavAidInfo = function(at)
    local a = X.airports[at]
    return { outLatitude = a[1], outLongitude = a[2], outID = a[3], outName = a[4] }
end

local real_open = io.open
io.open = function(name, how) -- X-Plane's folder is "xp"
    if name:sub(1, 3) ~= "xp/" then return real_open(name, how) end
    if how == "w" then
        local out = {}
        return { write = function(_, ...) for _, s in ipairs({ ... }) do out[#out + 1] = s end end, close = function() X.files[name] = table.concat(out) end }
    end
    local text = X.files[name]
    return text and { lines = function() return text:gmatch("[^\n]+") end, read = function() return text end, close = function() end }
end

-- The 7 inch's own tasks, with these files in its folder.
function X.start(files, settings)
    settings = settings or {}
    X.logged = {}
    local air = { own = { mc = settings.mc or 1 }, MAX = 7.5 }
    function air.set(mc) air.own.mc = mc end
    local folder = { backend = "made up", directory = "xp/Output/xp-soar/tasks" }
    function folder.list()
        local names = {}
        for n in pairs(files) do names[#names + 1] = n end
        table.sort(names)
        return names
    end
    function folder.read(name)
        if files[name] then return files[name] end
        return nil, "not there"
    end
    local names = setmetatable({}, { __index = function(_, k) return k end })
    for k, v in pairs({ time = 100, lat = 0, lon = 0, height = 1500, tas = 30, ias = 30 / 0.514444, mass = settings.mass or 500, paused = 0, replay = 0,
        vx = 0, vy = 0, vz = -30, wind_x = 0, wind_y = 0, wind_z = 0 }) do X.sim[k] = v end
    X.circling = 0
    X.nav = part("nav", { config = { own_vario = 1, own_tasks = 1 }, sim = names, log = function(s) X.logged[#X.logged + 1] = s end, air = air, root = "xp",
        load_part = function(name, ...) if name == "taskfiles" then return folder end return part(name, ...) end,
        clock = function() return X.now end, circling = function() return X.circling end, mc = function() return air.own.mc end,
        polar = function() return settings.polar end })
    X.air = air
    return X.nav
end

function X.tick(seconds)
    X.sim.time, X.now = X.sim.time + (seconds or 0), X.now + (seconds or 0.2)
    X.nav.follow()
    while X.nav.busy do X.nav.follow() end
end

function X.ask(...)
    X.nav.ask(...)
    X.tick(0)
end

function X.load(row) X.ask("load", tostring(row), tostring(X.nav.tasks.rev)) end

return X
