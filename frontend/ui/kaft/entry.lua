--[[--
Full-screen text entry: header with a back arrow, one field, a hint and the keyboard (Figma "Rename").

"Done" on the keyboard confirms, the back arrow or Back leaves without a change.
]]

local Geom = require("ui/geometry")
local InputText = require("ui/widget/inputtext")
local Keyboard = require("ui/kaft/keyboard")
local Kit = require("ui/kaft/kit")
local Panel = require("ui/kaft/panel")
local UIManager = require("ui/uimanager")
local _ = require("gettext")
local px = Kit.px

local Entry = Panel:extend{
    name = "kaft_entry",
    covers_fullscreen = true,
    is_always_active = true, -- the field still takes taps above the keyboard
    title = nil,
    input = nil,
    hint = nil,
    password = nil, -- hides what is typed, with a switch to show it
    on_done = nil, -- called with the text; return false to stay on this screen
}

function Entry:setup() self:makeField(self.input or "") end

function Entry:makeField(text)
    if self.field then self.field:onCloseWidget() end
    local look = Keyboard.fieldOptions()
    local pad = px(16)
    self.field = InputText:new{
        text = text, hint = self.hint, parent = self, scroll = true, cursor_at_end = true,
        text_type = self.password and not self.reveal and "password" or "text", show_password_toggle = false,
        clear_button = not self.password,
        face = look.face, bordersize = look.bordersize, radius = look.radius, padding = look.padding, margin = look.margin,
        width = self.w - 2 * (pad + look.margin + look.padding + look.bordersize) - Keyboard.clearWidth(),
        enter_callback = function() self:done() end,
    }
    self[1] = self.field
end

function Entry:draw(bb)
    bb:paintRect(0, 0, self.w, self.h, Kit.PAPER)
    self:drawStatusRow(bb)
    self:drawHeader(bb, { title = self.title, left = { "chevron-left", function() self:back() end } })
    local size = self.field:getSize()
    local y = px(Panel.HEADER_H + 24)
    self.field:paintTo(bb, math.floor((self.w - size.w) / 2), y)
    y = y + size.h + px(8)
    if self.password then
        local x, icon = px(32), self.reveal and "radio-checked" or "radio-unchecked"
        Kit.icon(bb, icon, x, y + px(8), 24)
        Kit.text(bb, _("Show password"), x + px(36), y + px(20), { style = "label" })
        self:hit(0, y, self.w, px(40), function()
            self.reveal = not self.reveal
            self.field.text_type = self.reveal and "text" or "password"
            self.field:setText(self.field:getText(), true)
            self:redraw("ui")
        end)
        y = y + px(40)
    end
    local keys = self.field:getKeyboardDimen()
    local hint_y = self.h - keys.h - px(24)
    if hint_y - px(10) > y then
        Kit.text(bb, _("Tap and hold on a key for special characters"), self.w / 2, hint_y,
            { style = "body", color = Kit.SECONDARY, align = "center", w = self.w - px(32) })
    end
end

function Entry:done()
    if self.on_done(self.field:getText()) == false then return end
    self:close()
end

function Entry:onShow() self.field:onShowKeyboard() end

function Entry:close(mode)
    self.field:onCloseKeyboard()
    Panel.close(self, mode)
end

-- Back on the keyboard puts it away: this screen is nothing without it.
function Entry:onKeyboardClosed()
    if not self.closed then UIManager:nextTick(function() if not self.closed then self:back() end end) end
end

function Entry:onSwiped(direction)
    if direction == "east" then self:back() end
end

function Entry:onSetDimensions()
    self.field:onCloseKeyboard()
    self:measure()
    self:makeField(self.field:getText())
    self.field:onShowKeyboard()
    self:redraw("full")
end

--- opts: title, input, hint, password, on_done
function Entry.show(opts)
    local entry = Entry:new(opts)
    UIManager:show(entry, "ui", Geom:new{ x = 0, y = 0, w = entry.w, h = entry.h })
    return entry
end

return Entry
