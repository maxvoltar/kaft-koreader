--[[--
A book cover that fills the sleep screen without losing any of it: the whole cover in the middle,
and mirrored copies of it in the space that is left at the edges.
]]

local Blitbuffer = require("ffi/blitbuffer")
local RenderImage = require("ui/renderimage")

local TiledCover = {}

--- The picture column (or row) that shows at `offset` from the picture's start. 0 to size - 1 is
--- the picture itself, and every next copy runs the other way.
local function mirrored(offset, size)
    local in_period = offset % (2 * size)
    return in_period < size and in_period or 2 * size - 1 - in_period
end

--- Returns a new image of w by h; `cover` is freed.
function TiledCover.compose(cover, w, h)
    local scale = math.min(w / cover:getWidth(), h / cover:getHeight())
    local cw = math.max(1, math.min(w, math.floor(cover:getWidth() * scale + 0.5)))
    local ch = math.max(1, math.min(h, math.floor(cover:getHeight() * scale + 0.5)))
    local scaled = RenderImage:scaleBlitBuffer(cover, cw, ch, true)
    local left, top = math.floor((w - cw) / 2), math.floor((h - ch) / 2)
    local out = Blitbuffer.new(w, h, scaled:getType())
    out:blitFrom(scaled, left, top, 0, 0, cw, ch)
    scaled:free()
    -- The sides first, so the rows above and below copy the full width.
    for x = 0, w - 1 do
        if x < left or x >= left + cw then
            out:blitFrom(out, x, top, left + mirrored(x - left, cw), top, 1, ch)
        end
    end
    for y = 0, h - 1 do
        if y < top or y >= top + ch then
            out:blitFrom(out, 0, y, 0, top + mirrored(y - top, ch), w, 1)
        end
    end
    return out
end

return TiledCover
