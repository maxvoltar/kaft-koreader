--[[--
Draws next to the screen while a Kobo may still be copying the previous picture from it.

These Kobos don't copy the picture when Kaft asks for an update, but a while later, and later still when they are
busy with Wi-Fi. A page is drawn from an empty one, so a second drawing right after the first could be caught
halfway: part of it stayed empty, or showed the book under a sheet, until something else was drawn there.
Drawn next to the screen and put there in one go, there is no halfway to catch.
]]

local C = require("ffi").C
local Device = require("device")
local ffi = require("ffi")
local time = require("ui/time")
require("ffi/posix_h")

local Screen = Device.screen

local OffScreen = {
    COPIED = 2000, -- ms after which the last picture has surely been copied
    enabled = nil, -- set on the first drawing
    sent_at = nil, -- when the last update was asked for
    now = time.monotonic,
    alloc = function(bytes) return C.malloc(bytes) end,
}

local buffer, buffer_size -- kept for the next time
local bb, live, size -- while drawing next to the screen

function OffScreen.isNeeded(device)
    return device:isKobo() and not device:isMTK()
end

--- Called before a widget draws.
function OffScreen.start()
    if OffScreen.enabled == nil then OffScreen.enabled = OffScreen.isNeeded(Device) end
    if bb or not OffScreen.enabled or not OffScreen.sent_at
            or OffScreen.now() - OffScreen.sent_at >= time.ms(OffScreen.COPIED) then return end
    local screen = Screen.bb
    local stride, h = tonumber(screen.stride), tonumber(screen.h)
    -- Rows can be longer than their pixels, and drawing over the full width fills them to the end. Copying stops
    -- at the last pixel: a screen with a border may have no memory after it.
    local room = stride * h
    size = stride * (h - 1) + tonumber(screen.w) * screen:getBpp() / 8
    if buffer_size ~= room then
        if buffer then C.free(buffer) end
        buffer = OffScreen.alloc(room)
        buffer_size = buffer ~= nil and room or nil
        if not buffer_size then
            buffer = nil
            return
        end
    end
    bb, live = screen, screen.data
    ffi.copy(buffer, live, size)
    bb.data = ffi.cast(ffi.typeof(live), buffer)
end

--- Called when everything is drawn.
function OffScreen.finish()
    if not bb then return end
    ffi.copy(live, buffer, size)
    bb.data = live
    bb, live = nil, nil
end

--- Called when an update was asked for.
function OffScreen.sent()
    OffScreen.sent_at = OffScreen.now()
end

return OffScreen
