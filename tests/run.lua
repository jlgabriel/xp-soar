-- XP-Soar's own tests: the tasks, their files, the final glide, the climbs, the known places, the track, whole flights, the window's place, and whose task
-- is followed with XP-Gliding there. They need neither
-- X-Plane nor any other plugin, only an interpreter: LuaJIT, which is what flies, or Lua 5.1.
--
--     luajit tests/run.lua             all of them
--     luajit tests/run.lua glide       those of tests/glide.lua
--
-- X-Plane is made up where one is needed (xplane.lua). What a test expects comes from geometry or arithmetic written beside it, or from
-- another way of working out the same, never from the code under test.

HERE = (arg and arg[0] or "tests/run.lua"):gsub("\\", "/"):match("^(.*)/[^/]*$") or "."
ROOT = HERE .. "/.."

function bytes_of(path)
    local f = assert(io.open(ROOT .. "/" .. path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

function part(name, ...) -- a file of the 7 inch, as XPSoar7.lua loads it
    return assert(loadstring(bytes_of("XPSoar7/" .. name .. ".lua"), "@" .. name .. ".lua"))()(...)
end

local count, failed, group = 0, 0, ""
function test(name, f)
    count = count + 1
    local ok, why = xpcall(f, function(e) return debug.traceback(tostring(e), 2) end)
    if not ok then
        failed = failed + 1
        print("WRONG " .. group .. ": " .. name .. "\n      " .. tostring(why))
    end
end

function same(got, wanted, what)
    if got ~= wanted then error(string.format("%s: %s, and it should be %s", what or "value", tostring(got), tostring(wanted)), 2) end
end
function near(got, wanted, by, what)
    if not (type(got) == "number" and math.abs(got - wanted) <= by) then
        error(string.format("%s: %s, and it should be %s within %s", what or "value", tostring(got), tostring(wanted), tostring(by)), 2)
    end
end

local wanted = arg and arg[1]
for _, name in ipairs({ "geometry", "files", "progress", "glide", "places", "track", "flight", "both", "window", "copies" }) do
    if not wanted or wanted == name then
        group = name
        local before = count
        assert(loadstring(bytes_of("tests/" .. name .. ".lua"), "@" .. name .. ".lua"))()
        print(string.format("%-10s %d tests", name, count - before))
    end
end
print(failed == 0 and count > 0 and "all right: " .. count .. " tests" or failed .. " of " .. count .. " WRONG")
if os and not KEEP_RUNNING then os.exit(failed == 0 and count > 0 and 0 or 1) end
return failed
