local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local Kit = require("ui/kaft/kit")
local Size = require("ui/size")
local Screen = require("device").screen

local VerticalScrollBar = InputContainer:extend{
    enable = true,
    low = 0,
    high = 1,
    width = Size.padding.default,
    height = Size.item.height_large,
    scroll_callback = nil,
    -- extra touchable width (for scrolling with pan) can be larger than
    -- the provided width (this is added on each side)
    extra_touch_on_side_width_ratio = 1, -- make it 3 x width
}

function VerticalScrollBar:init()
    self.extra_touch_on_side = math.ceil( self.extra_touch_on_side_width_ratio * self.width )
    if Device:isTouchDevice() then
        local pan_rate = Screen.low_pan_rate and 2.0 or 5.0
        self.ges_events = {
            TapScroll = {
                GestureRange:new{
                    ges = "tap",
                    range = function() return self.touch_dimen end,
                },
            },
            HoldScroll = {
                GestureRange:new{
                    ges = "hold",
                    range = function() return self.touch_dimen end,
                },
            },
            HoldPanScroll = {
                GestureRange:new{
                    ges = "hold_pan",
                    rate = pan_rate,
                    range = function() return self.touch_dimen end,
                },
            },
            HoldReleaseScroll = {
                GestureRange:new{
                    ges = "hold_release",
                    range = function() return self.touch_dimen end,
                },
            },
            PanScroll = {
                GestureRange:new{
                    ges = "pan",
                    rate = pan_rate,
                    range = function() return self.touch_dimen end,
                },
            },
            PanScrollRelease = {
                GestureRange:new{
                    ges = "pan_release",
                    range = function() return self.touch_dimen end,
                },
            }
        }
    end
end

function VerticalScrollBar:onTapScroll(arg, ges)
    if self.scroll_callback then
        local ratio = (ges.pos.y - self.touch_dimen.y) / self.height
        self.scroll_callback(ratio)
        return true
    end
end
VerticalScrollBar.onHoldScroll = VerticalScrollBar.onTapScroll
VerticalScrollBar.onHoldPanScroll = VerticalScrollBar.onTapScroll
VerticalScrollBar.onHoldReleaseScroll = VerticalScrollBar.onTapScroll
VerticalScrollBar.onPanScroll = VerticalScrollBar.onTapScroll
VerticalScrollBar.onPanScrollRelease = VerticalScrollBar.onTapScroll

function VerticalScrollBar:getSize()
    return Geom:new{
        w = self.width,
        h = self.height
    }
end

function VerticalScrollBar:set(low, high)
    self.low = low > 0 and low or 0
    self.high = high < 1 and high or 1
end

function VerticalScrollBar:paintTo(bb, x, y)
    if not self.enable then return end
    self.touch_dimen = Geom:new{
        x = x - self.extra_touch_on_side,
        y = y,
        w = self.width + 2 * self.extra_touch_on_side,
        h = self.height,
    }
    -- Kaft's scroll indicator, at the right of the strip kept free for it.
    local size = self.high - self.low
    Kit.scrollThumb(bb, x + self.width - Kit.px(4), y, self.height, size, size < 1 and self.low / (1 - size) or 0)
end

return VerticalScrollBar
