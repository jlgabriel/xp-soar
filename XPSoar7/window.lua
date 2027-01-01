-- XP-Soar 7 - the see-through window over the view: the instrument's own screen, which X-Plane also shows in a window of
-- its own, on the monitor, from any view. Where the pilot left it, its size and whether it was open are kept in
-- Output/xp-soar/xpsoar7-window.txt, the same for every glider, and are so again when an aircraft loads.
return function(W, H, S) -- S: device(), config, log, root, clock
local L = {}

-- Where it opens the first time: beside XP-Gliding's HUD (20 from the left, 170 wide, its top at 640), their tops level; and
-- three quarters of the screen's own size, the smallest at which its small words are read over the ground
local LEFT, TOP, SCALE = 200, 640, 0.75
local SAVE_AFTER_S = 2       -- after the last change: while it is dragged nothing is written
local SIDES = { "left", "top", "right", "bottom" }
local name = S.root:gsub("\\", "/"):gsub("/+$", "") .. "/Output/xp-soar/xpsoar7-window.txt"
local open, box, save_at = S.config.window ~= 0, nil, nil -- as last seen, and as kept

local function read_kept()
    local f = io.open(name, "r")
    if not f then return end
    local kept = {}
    for line in f:lines() do
        local k, v = line:match("^(%w+) = (%-?%d+)\r?$")
        if k then kept[k] = tonumber(v) end
    end
    f:close()
    if kept.open then open = kept.open ~= 0 end
    if kept.left and kept.top and kept.right and kept.bottom then box = { kept.left, kept.top, kept.right, kept.bottom } end
end

local function save()
    save_at = nil
    local f, why = io.open(name, "w")
    if not f then S.log("the window's place is not kept for the next flight: " .. tostring(why)) return end
    f:write("open = ", open and 1 or 0, "\n")
    for i, side in ipairs(SIDES) do if box then f:write(side, " = ", box[i], "\n") end end
    f:close()
end

-- X-Plane's window may be smaller now, or on another monitor: a box whose middle is outside it could not be reached
local function reachable(b)
    local screen = XPLMGetScreenBoundsGlobal()
    local x, y = (b[1] + b[3]) / 2, (b[2] + b[4]) / 2
    return b[3] - b[1] >= W / 5 and b[2] - b[4] >= H / 5
        and x > screen.outLeft and x < screen.outRight and y > screen.outBottom and y < screen.outTop
end

function L.is_open() return S.device() ~= nil and XPLMIsAvionicsPopupVisible(S.device()) and true or false end

function L.show(on) -- without on, the other way round
    local device = S.device()
    if on == nil then on = not L.is_open() end
    if on and not XPLMIsAvionicsPoppedOut(device) then
        if not (box and reachable(box)) then
            local screen = XPLMGetScreenBoundsGlobal()
            local left, top = screen.outLeft + LEFT, screen.outBottom + TOP
            box = { left, top, left + W * SCALE, top - H * SCALE }
        end
        XPLMSetAvionicsGeometry(device, box[1], box[2], box[3], box[4])
    end
    XPLMSetAvionicsPopupVisible(device, on)
end

function L.start() -- the device is made
    read_kept()
    L.show(open)
end

function L.follow() -- the pilot may drag it, stretch it or close it with X-Plane's own buttons
    local device, now = S.device(), S.clock()
    if not device then return end
    local shown = L.is_open()
    if shown ~= open then open, save_at = shown, now + SAVE_AFTER_S end
    if shown and not XPLMIsAvionicsPoppedOut(device) then
        local g = XPLMGetAvionicsGeometry(device)
        local at = { tonumber(g.outLeft), tonumber(g.outTop), tonumber(g.outRight), tonumber(g.outBottom) }
        if #at == 4 and not (box and at[1] == box[1] and at[2] == box[2] and at[3] == box[3] and at[4] == box[4]) then
            box, save_at = at, now + SAVE_AFTER_S
        end
    end
    if save_at and now >= save_at then save() end
end

function L.stop() if save_at then save() end end

return L
end
