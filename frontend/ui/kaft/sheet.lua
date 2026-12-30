--[[--
Bottom sheet around KOReader's own pop-ups, so they match Kaft's sheets.

The content keeps its widgets and behavior; only its place and frame change.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Geom = require("ui/geometry")
local Kit = require("ui/kaft/kit")
local MovableContainer = require("ui/widget/container/movablecontainer")
local Screen = require("device").screen
local WidgetContainer = require("ui/widget/container/widgetcontainer")

-- The band with a button or tabs at the bottom of a screen, in design px. It has a line along its top.
local BAND = 72

-- The paper: as wide as the screen, with the content in the middle.
local Paper = WidgetContainer:extend{ pad = 0, min_h = 0 }

function Paper:getSize()
    return Geom:new{ w = Screen:getWidth(), h = math.max(self[1]:getSize().h + 2 * self.pad, self.min_h) }
end

function Paper:paintTo(bb, x, y)
    local size, content = self:getSize(), self[1]:getSize()
    self.dimen = Geom:new{ x = x, y = y, w = size.w, h = size.h }
    bb:paintRect(x, y, size.w, size.h, Blitbuffer.COLOR_WHITE)
    self[1]:paintTo(bb, x + math.floor((size.w - content.w) / 2), y + math.floor((size.h - content.h) / 2))
end

local Sheet = WidgetContainer:extend{ veil = false }

function Sheet:paintTo(bb, x, y)
    local top = math.max(self.dimen.h - self[1]:getSize().h, 0)
    if self.veil then
        Kit.dim(bb, x, y, self.dimen.w, top)
    elseif top > 0 then
        Kit.divider(bb, x, y + top - Kit.px(1), self.dimen.w)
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
        -- Without a veil, a lower sheet would show the line of a band just above its own.
        Paper:new{ pad = opts.pad or 0, min_h = opts.veil and 0 or Kit.px(BAND), frame },
    }
    owner.kaft_veil = opts.veil -- UIManager repaints what is behind first, so the veil never adds up
    owner[1] = Sheet:new{
        veil = opts.veil,
        dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = opts.height or Screen:getHeight() },
        owner.movable,
    }
end

return Sheet
