--[[--
The book's font size in real points (1/72 inch on the screen), as in Kaft for CrossPoint, so the
same number is the same size on every reader.

KOReader stores the size in its own unit, which grows with the screen's pixels. That stays: only
what the reader menu shows and steps through is in points.
]]

local Device = require("device")
local Math = require("optmath")

local FontSize = {}

local FIRST, LAST = 6, 30 -- points; about the range KOReader's own unit gave on the Paperwhite
-- Half points matter most in small type: from 9 to 10 the letters grow 11%, from 16 to 17 only 6%.
local HALVES_UP_TO = 16

local function dpi() return Device:getDeviceScreenDPI() or Device.screen:getDPI() end

--- Real points, rounded to the steps of the slider, for a size in pixels.
local function rounded(pixels)
    local points = pixels * 72 / dpi()
    local halves = Math.round(points * 2) / 2
    return halves <= HALVES_UP_TO and halves or Math.round(points)
end

--- The points shown for KOReader's font_size.
function FontSize.points(size) return rounded(Device.screen:scaleForBook(size)) end

function FontSize.label(points) return points .. "pt" end

--- KOReader's font_size for a size in points: the middle of the range that gives those pixels.
function FontSize.fromPoints(points)
    local scale = Device.screen:scaleForBook(6000) / 6000
    return Math.round((Math.round(points * dpi() / 72) - 0.5) / scale * 100) / 100
end

--- The points the slider steps through.
function FontSize.steps()
    local steps, points = {}, FIRST
    while points <= LAST do
        -- On a coarse screen two steps can be the same pixels: one is enough.
        if rounded(Math.round(points * dpi() / 72)) == points then table.insert(steps, points) end
        points = points + (points < HALVES_UP_TO and 0.5 or 1)
    end
    return steps
end

--- The step closest to a size in points.
function FontSize.nearest(steps, points)
    local best = 1
    for i, step in ipairs(steps) do
        if math.abs(step - points) < math.abs(steps[best] - points) then best = i end
    end
    return best
end

return FontSize
