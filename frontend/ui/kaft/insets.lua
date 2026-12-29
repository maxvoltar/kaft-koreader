--[[--
Keeps Kaft away from the edges of the screen that a case covers.

The insets are in pixels of the panel and belong to the upright screen, so they stay
where they are when the screen is rotated.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Geom = require("ui/geometry")
local Screen = Device.screen

local Insets = { MAX = 40 }

local KEY = "kaft_screen_insets"
local shift -- what is taken off every touch

-- Upright edge behind each edge you see, by rotation.
local EDGES = {
    [Screen.DEVICE_ROTATED_UPRIGHT] = { top = "top", right = "right", bottom = "bottom", left = "left" },
    [Screen.DEVICE_ROTATED_CLOCKWISE] = { top = "left", right = "top", bottom = "right", left = "bottom" },
    [Screen.DEVICE_ROTATED_UPSIDE_DOWN] = { top = "bottom", right = "left", bottom = "top", left = "right" },
    [Screen.DEVICE_ROTATED_COUNTER_CLOCKWISE] = { top = "right", right = "bottom", bottom = "left", left = "top" },
}

--- Some devices come with a visible area of their own: leave those alone.
function Insets.supported()
    return not Device.viewport
end

local function stored()
    local s = G_reader_settings:readSetting(KEY) or {}
    return { top = s.top or 0, right = s.right or 0, bottom = s.bottom or 0, left = s.left or 0 }
end

--- The insets as you see them in this rotation.
function Insets.get()
    local s, seen = stored(), {}
    for edge, upright in pairs(EDGES[Screen:getRotationMode()]) do seen[edge] = s[upright] end
    return seen
end

--- Sets one edge, as seen in this rotation. Returns whether it changed.
function Insets.set(edge, value)
    local s = stored()
    local upright = EDGES[Screen:getRotationMode()][edge]
    value = math.min(math.max(value, 0), Insets.MAX)
    if s[upright] == value then return false end
    s[upright] = value
    G_reader_settings:saveSetting(KEY, s)
    return true
end

--- Gives the whole panel back, for the screen that sets the insets.
function Insets.lift()
    if Screen.full_bb then
        Screen.full_bb:setRotation(Screen.bb:getRotation())
        Screen.full_bb:setInverse(Screen.bb:getInverse())
        Screen.bb, Screen.full_bb, Screen.viewport = Screen.full_bb, nil, nil
    end
    if shift then shift.x, shift.y = 0, 0 end
end

--- Draws inside the insets from now on.
-- `quiet` doesn't show the cleared edges yet: when Kaft starts everything is still blank, and showing
-- that would wipe the start screen before the first screen is ready.
function Insets.apply(quiet)
    if not Insets.supported() then return end
    Insets.lift()
    local s = stored()
    if s.top + s.right + s.bottom + s.left == 0 then return end
    local full = Screen.bb
    local w, h = Screen:getScreenWidth(), Screen:getScreenHeight()
    local rotation = full:getRotation()
    -- Only the edges: the rest is repainted anyway.
    full:setRotation(0)
    full:paintRect(0, 0, w, s.top, Blitbuffer.COLOR_WHITE)
    full:paintRect(0, h - s.bottom, w, s.bottom, Blitbuffer.COLOR_WHITE)
    full:paintRect(0, 0, s.left, h, Blitbuffer.COLOR_WHITE)
    full:paintRect(w - s.right, 0, s.right, h, Blitbuffer.COLOR_WHITE)
    local area = Geom:new{ x = s.left, y = s.top, w = w - s.left - s.right, h = h - s.top - s.bottom }
    local bb = full:viewport(area.x, area.y, area.w, area.h)
    full:setRotation(rotation)
    bb:setRotation(rotation)
    if not quiet then Screen:refreshUI(0, 0, Screen:getWidth(), Screen:getHeight()) end
    Screen.full_bb, Screen.bb, Screen.viewport = full, bb, area
    if not shift then
        shift = { x = 0, y = 0 }
        Device.input:registerEventAdjustHook(Device.input.adjustTouchTranslate, shift)
    end
    shift.x, shift.y = -area.x, -area.y
end

--- Paints what the insets keep free: the part of the panel around everything else.
function Insets.fillEdges(color)
    local full, area = Screen.full_bb, Screen.viewport
    if not full or not area then return end
    local w, h, rotation = Screen:getScreenWidth(), Screen:getScreenHeight(), full:getRotation()
    full:setRotation(0)
    full:paintRect(0, 0, w, area.y, color)
    full:paintRect(0, area.y + area.h, w, h - area.y - area.h, color)
    full:paintRect(0, 0, area.x, h, color)
    full:paintRect(area.x + area.w, 0, w - area.x - area.w, h, color)
    full:setRotation(rotation)
    -- Without the viewport, so that the refresh reaches the edges too.
    local bb = Screen.bb
    Screen.bb, Screen.viewport = full, nil
    Screen:refreshUI(0, 0, Screen:getWidth(), Screen:getHeight())
    Screen.bb, Screen.viewport = bb, area
end

return Insets
