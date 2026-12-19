--[[--
Bottom sheet around KOReader's own pop-ups, so they match Kaft's sheets.

The content keeps its widgets and behavior; only its place and frame change.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Geom = require("ui/geometry")
local MovableContainer = require("ui/widget/container/movablecontainer")
local Screen = require("device").screen
local WidgetContainer = require("ui/widget/container/widgetcontainer")

local DIVIDER = Blitbuffer.COLOR_GRAY_D

-- The paper: as wide as the screen, with the content in the middle.
local Paper = WidgetContainer:extend{ pad = 0 }

function Paper:getSize()
    return Geom:new{ w = Screen:getWidth(), h = self[1]:getSize().h + 2 * self.pad }
end

function Paper:paintTo(bb, x, y)
    local size, content = self:getSize(), self[1]:getSize()
    self.dimen = Geom:new{ x = x, y = y, w = size.w, h = size.h }
    bb:paintRect(x, y, size.w, size.h, Blitbuffer.COLOR_WHITE)
    self[1]:paintTo(bb, x + math.floor((size.w - content.w) / 2), y + self.pad)
end

local Sheet = WidgetContainer:extend{ veil = false }

function Sheet:paintTo(bb, x, y)
    local top = math.max(self.dimen.h - self[1]:getSize().h, 0)
    if self.veil then
        bb:darkenRect(x, y, self.dimen.w, top, 0.3)
    elseif top > 0 then
        bb:paintRect(x, y + top - 1, self.dimen.w, 1, DIVIDER)
    end
    self[1]:paintTo(bb, x, y + top)
end

--- Space for content with Kaft's margins.
function Sheet.width()
    return Screen:getWidth() - 2 * Screen:scaleBySize(19)
end

--- Puts frame in a sheet; sets owner.movable and owner[1].
-- opts: veil (dims what is behind), pad (above and below), height (of the space the sheet stands in)
function Sheet.wrap(owner, frame, opts)
    frame.radius, frame.bordersize = 0, 0
    owner.movable = MovableContainer:new{
        unmovable = true,
        is_movable_with_keys = false,
        Paper:new{ pad = opts.pad or 0, frame },
    }
    owner.kaft_veil = opts.veil -- UIManager repaints what is behind first, so the veil never adds up
    owner[1] = Sheet:new{
        veil = opts.veil,
        dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = opts.height or Screen:getHeight() },
        owner.movable,
    }
end

return Sheet
