--[[--
Full-screen text entry: header with a back arrow, one field, a hint and the keyboard (Figma "Rename").

"Done" on the keyboard confirms ("Save" in the header when there can be several lines), the back arrow or Back leaves without a change.
]]

local Geom = require("ui/geometry")
local InputText = require("ui/widget/inputtext")
local Keyboard = require("ui/kaft/keyboard")
local Kit = require("ui/kaft/kit")
local Panel = require("ui/kaft/panel")
local UIManager = require("ui/uimanager")
local _ = require("gettext")
local px = Kit.px
local PAD = px(16) -- around the field

local Entry = Panel:extend{
    name = "kaft_entry",
    covers_fullscreen = true,
    is_always_active = true, -- the field still takes taps above the keyboard
    title = nil,
    input = nil,
    hint = nil,
    password = nil, -- hides what is typed, with a switch to show it
    lines = nil, -- room for several lines: Return starts a new one, "Save" in the header confirms
    on_cancel = nil, -- called when left without a change
    on_done = nil, -- called with the text; return false to stay on this screen
}

function Entry:setup() self:makeFields(self.input or "") end

-- A field for several lines fills the room above the keyboard, whose height is only known once there is one.
function Entry:makeFields(text)
    self:makeField(text)
    if not self.lines then return end
    local look = Keyboard.fieldOptions()
    local room = self.h - px(Panel.HEADER_H) - self.field:getKeyboardDimen().h - 2 * (PAD + look.padding + look.bordersize)
    self:makeField(text, math.max(room, self.field.height))
end

function Entry:makeField(text, height)
    if self.field then self.field:onCloseWidget() end
    local look = Keyboard.fieldOptions()
    local has_clear = not self.password and not self.lines
    self.field = InputText:new{
        text = text, hint = self.hint, parent = self, scroll = true, cursor_at_end = true,
        text_type = self.password and not self.reveal and "password" or "text", show_password_toggle = false,
        clear_button = has_clear, height = height, scroll_by_pan = self.lines,
        face = look.face, bordersize = look.bordersize, radius = look.radius, padding = look.padding, margin = look.margin,
        width = self.w - 2 * (PAD + look.padding + look.bordersize) - (has_clear and Keyboard.clearWidth() or 0),
        enter_callback = not self.lines and function() self:done() end or nil,
    }
    self[1] = self.field
end

function Entry:draw(bb)
    bb:paintRect(0, 0, self.w, self.h, Kit.PAPER)
    self:drawStatusRow(bb)
    self:drawHeader(bb, { title = self.title, left = { "chevron-left", function() self:back() end },
        right = self.lines and { { text = _("Save"), tap = function() self:done() end } } or nil })
    local size, margin = self.field:getSize(), self.field.margin
    local y = px(Panel.HEADER_H) + PAD
    self.field:paintTo(bb, PAD - margin, y - margin)
    if self.lines then return end
    y = y + size.h - 2 * margin + px(8)
    if self.password then
        local x, icon = PAD, self.reveal and "radio-checked" or "radio-unchecked"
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

function Entry:back()
    if self.on_cancel then self.on_cancel() end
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
    self:makeFields(self.field:getText())
    self.field:onShowKeyboard()
    self:redraw("full")
end

--- opts: title, input, hint, password, lines, on_done, on_cancel
function Entry.show(opts)
    local entry = Entry:new(opts)
    UIManager:show(entry, "ui", Geom:new{ x = 0, y = 0, w = entry.w, h = entry.h })
    return entry
end

return Entry
