--[[--
A column of Kaft pills for KOReader's confirmations, in place of its text buttons.

Each button is one full-width pill, as in Kaft's own sheets (see ui/kaft/picker).
buttons: rows of { text, text_func, enabled, callback }; every button gets its own pill.
]]

local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local Kit = require("ui/kaft/kit")
local px = Kit.px

local Pills = InputContainer:extend{
    width = nil,
    buttons = nil,
}

function Pills:init()
    self.pills = {}
    for _i, row in ipairs(self.buttons or {}) do
        for _j, button in ipairs(row) do
            table.insert(self.pills, button)
        end
    end
    local n = #self.pills
    self.pill_h, self.gap = px(40), px(8)
    self.dimen = Geom:new{ x = 0, y = 0, w = self.width,
        h = n > 0 and n * self.pill_h + (n - 1) * self.gap or 0 }
    self.ges_events.TapPill = {
        GestureRange:new{ ges = "tap", range = function() return self.dimen end },
    }
end

function Pills:getSize()
    return self.dimen
end

function Pills:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    for i, button in ipairs(self.pills) do
        local top = y + (i - 1) * (self.pill_h + self.gap)
        local text = button.text_func and button.text_func() or button.text or ""
        Kit.plate(bb, x, top, self.width, self.pill_h, 8, Kit.PLATE)
        Kit.text(bb, text, x + math.floor(self.width / 2), top + math.floor(self.pill_h / 2), {
            style = "label", align = "center", w = self.width - px(24),
            color = button.enabled == false and Kit.TERTIARY or Kit.INK,
        })
    end
end

function Pills:onTapPill(_arg, ges)
    local i = math.floor((ges.pos.y - self.dimen.y) / (self.pill_h + self.gap)) + 1
    local top = self.dimen.y + (i - 1) * (self.pill_h + self.gap)
    local button = self.pills[i]
    -- A tap in the gap between two pills does nothing.
    if not button or ges.pos.y >= top + self.pill_h then return true end
    if button.enabled ~= false and button.callback then button.callback() end
    return true
end

return Pills
