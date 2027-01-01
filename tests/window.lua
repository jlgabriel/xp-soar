-- The see-through window (window.lua): where it opens, what is kept of it and when.
local X = assert(loadstring(bytes_of("tests/xplane.lua"), "@xplane.lua"))()
local FILE = "xp/Output/xp-soar/xpsoar7-window.txt"
local W, H = 480, 800
local shown, out, at, screen, now

XPLMGetScreenBoundsGlobal = function() return screen end
XPLMIsAvionicsPopupVisible = function() return shown end
XPLMSetAvionicsPopupVisible = function(_, on) shown = on end
XPLMIsAvionicsPoppedOut = function() return out end
XPLMSetAvionicsGeometry = function(_, l, t, r, b) at = { l, t, r, b } end
XPLMGetAvionicsGeometry = function() return { outLeft = at[1], outTop = at[2], outRight = at[3], outBottom = at[4] } end

local function start(setting) -- an aircraft that loads
    shown, out, at, now = false, false, { 0, 0, 0, 0 }, now or 0
    local w = part("window", W, H, { device = function() return "it" end, config = { window = setting or 0 }, log = print, root = "xp\\", clock = function() return now end })
    w.start()
    return w
end
local function wait(w, seconds) now = now + seconds w.follow() end
local function afresh() X.files[FILE] = nil screen = { outLeft = 0, outTop = 1440, outRight = 2560, outBottom = 0 } end
local function is_at(l, t, r, b) for i, v in ipairs({ l, t, r, b }) do same(at[i], v, "side " .. i) end end

test("closed at first, or open with the setting, beside XP-Gliding's HUD", function()
    afresh()
    start()
    same(shown, false, "open")
    start(1)
    same(shown, true, "open")
    is_at(200, 640, 560, 40)
end)

test("where the pilot left it and its size are there when another aircraft loads, open", function()
    afresh()
    local w = start()
    w.show()
    wait(w, 0.2)
    at = { 1900, 1300, 2140, 900 } -- dragged and made half as large
    wait(w, 0.2)
    same(X.files[FILE], nil, "written while it is dragged")
    wait(w, 3)
    start()
    same(shown, true, "open")
    is_at(1900, 1300, 2140, 900)
end)

test("closed by the pilot it stays closed, whatever the setting, and opens again in its place", function()
    afresh()
    local w = start(1)
    at = { 1000, 900, 1480, 100 }
    wait(w, 0.2)
    shown = false -- X-Plane's own button
    wait(w, 0.2)
    wait(w, 3)
    w = start(1)
    same(shown, false, "open")
    w.show()
    is_at(1000, 900, 1480, 100)
end)

test("an aircraft that unloads right after a change keeps it", function()
    afresh()
    local w = start()
    w.show()
    wait(w, 0.2)
    w.stop()
    start()
    same(shown, true, "open")
end)

test("nothing is written when nothing changed", function()
    afresh()
    local w = start()
    for _ = 1, 20 do wait(w, 1) end
    w.stop()
    same(X.files[FILE], nil, "written")
end)

test("a place outside X-Plane's window, or a size too small to see, is not used", function()
    for _, kept in ipairs({ "open = 1\nleft = 3000\ntop = 900\nright = 3480\nbottom = 100\n", "open = 1\nleft = 500\ntop = 510\nright = 510\nbottom = 500\n", "open = 1\nleft = 500\n" }) do
        afresh()
        X.files[FILE] = kept
        start()
        is_at(200, 640, 560, 40)
    end
end)

test("popped out of X-Plane it is let be, and its place inside stays as it was", function()
    afresh()
    local w = start()
    w.show()
    at = { 1000, 900, 1480, 100 }
    wait(w, 0.2)
    out, at = true, { 5, 5, 5, 5 }
    wait(w, 3)
    start()
    is_at(1000, 900, 1480, 100)
end)
