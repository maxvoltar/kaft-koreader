--[[--
Screen offset: nudges each edge of what Kaft draws, so a case doesn't cover it.
]]

local Device = require("device")
local Event = require("ui/event")
local Insets = require("ui/kaft/insets")
local Kit = require("ui/kaft/kit")
local Panel = require("ui/kaft/panel")
local UIManager = require("ui/uimanager")
local T = require("ffi/util").template
local _ = require("gettext")
local Screen = Device.screen
local px = Kit.px

local ScreenOffset = Panel:extend{
    name = "kaft_screen_offset",
    covers_fullscreen = true,
    on_close = nil,
}

function ScreenOffset.summary()
    local i = Insets.get()
    return T(_("T: %1, B: %2, L: %3, R: %4"), i.top, i.bottom, i.left, i.right)
end

function ScreenOffset:nudge(edge, by)
    if Insets.set(edge, Insets.get()[edge] + by) then self:redraw("ui") end
end

function ScreenOffset:draw(bb)
    local i = Insets.get()
    local ax, ay = i.left, i.top
    local aw, ah = self.w - i.left - i.right, self.h - i.top - i.bottom
    -- Dark is what the case should cover.
    bb:paintRect(0, 0, self.w, self.h, Kit.INK)
    bb:paintRect(ax, ay, aw, ah, Kit.PAPER)

    local pad, box, half = px(16), px(40), px(10)
    local cx = ax + math.floor(aw / 2)
    local top_y, bottom_y = ay + pad, ay + ah - pad - box
    local left_x, right_x = ax + pad, ax + aw - pad - box
    local mid_y = math.floor((top_y + box + bottom_y) / 2)
    local function arrow(x, y, icon, edge, by)
        Kit.icon(bb, icon, x + px(8), y + px(8), 24)
        self:hit(x, y, box, box, function() self:nudge(edge, by) end)
    end
    -- The first of each pair pushes the edge in, the second lets it out.
    arrow(cx - half - box, top_y, "arrow-down", "top", 1)
    arrow(cx + half, top_y, "arrow-up", "top", -1)
    arrow(cx - half - box, bottom_y, "arrow-up", "bottom", 1)
    arrow(cx + half, bottom_y, "arrow-down", "bottom", -1)
    arrow(left_x, mid_y - half - box, "arrow-right", "left", 1)
    arrow(left_x, mid_y + half, "arrow-left", "left", -1)
    arrow(right_x, mid_y - half - box, "arrow-left", "right", 1)
    arrow(right_x, mid_y + half, "arrow-right", "right", -1)

    local x = left_x + box + pad
    local w = right_x - pad - x
    local hint = { style = "body", color = Kit.SECONDARY, align = "center", line = 18 }
    local hint_text = _("Nudge the edges so they're just out of view")
    local hint_h = Kit.paragraphHeight(hint_text, w, hint)
    local room_top, room_bottom = top_y + box + px(16), bottom_y - px(24)
    local stack = px(24 + 4 + 16 + 40 + 16 + 34) + hint_h
    local move = room_bottom - room_top >= stack + px(96 + 16) -- no room for it in landscape
    if move then stack = stack + px(96 + 16) end
    local y = room_top + math.floor((room_bottom - room_top - stack) / 2)
    cx = x + math.floor(w / 2)
    if move then
        Kit.icon(bb, "arrow-move", cx - px(48), y, 96)
        y = y + px(96 + 16)
    end
    Kit.text(bb, _("Screen offset"), cx, y + px(12), { style = "title", align = "center", w = w })
    y = y + px(24 + 4)
    Kit.paragraph(bb, hint_text, x, y, w, hint)
    y = y + hint_h + px(16)
    Kit.plate(bb, x, y, w, box, 8, Kit.INK)
    Kit.text(bb, _("Done"), cx, y + box / 2, { style = "tile", color = Kit.PAPER, align = "center" })
    self:hit(x, y, w, box, function() self:close() end)
    y = y + box + px(16)
    local small = { style = "caption", color = Kit.SECONDARY, align = "center", w = w }
    Kit.text(bb, T(_("Top: %1, bottom: %2"), i.top, i.bottom), cx, y + px(8), small)
    Kit.text(bb, T(_("Left: %1, right: %2"), i.left, i.right), cx, y + px(25), small)
end

-- However this screen goes away, the rest of Kaft moves inside the new edges.
function ScreenOffset:onCloseWidget()
    Insets.apply()
    local size = Screen:getSize()
    UIManager:broadcastEvent(Event:new("SetDimensions", size))
    UIManager:broadcastEvent(Event:new("ScreenResize", size))
    if self.on_close then self.on_close() end
    UIManager:setDirty("all", "full")
end

function ScreenOffset.show(on_close)
    Insets.lift()
    UIManager:show(ScreenOffset:new{ on_close = on_close }, "full")
end

return ScreenOffset
