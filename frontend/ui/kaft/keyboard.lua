--[[--
Kaft's keyboard: paper keys on a gray panel, as in Kaft for CrossPoint.

The English layout is Kaft's own. Other languages keep KOReader's layouts, drawn with the same keys.
]]

local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local ImageWidget = require("ui/widget/imagewidget")
local InputContainer = require("ui/widget/container/inputcontainer")
local Kit = require("ui/kaft/kit")
local OverlapGroup = require("ui/widget/overlapgroup")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local util = require("util")
local Screen = Device.screen
local _ = require("gettext")
local px = Kit.px

local KEY_HEIGHT, GAP, PADDING, RADIUS, BORDER, ICON = 40, 4, 8, 8, 2, 18 -- design px

-- KOReader's names for its special keys.
local SHIFT, CAPSLOCK, DELETE = "\u{ED35}", "\u{ED31}", "\u{E76D}"

local Keyboard = { GAP = GAP }

-- English layout -------------------------------------------------------------

local ACCENTS = {
    a = { "àáâäæãåā", "ÀÁÂÄÆÃÅĀ" }, c = { "çćč", "ÇĆČ" }, e = { "éèêëēęėě", "ÉÈÊËĒĘĖĚ" },
    i = { "îïíīįì", "ÎÏÍĪĮÌ" }, l = { "ł", "Ł" }, n = { "ñń", "ÑŃ" }, o = { "ôöòóœøōõ", "ÔÖÒÓŒØŌÕ" },
    s = { "ßśš", "ŚŠ" }, u = { "ûüùúū", "ÛÜÙÚŪ" }, y = { "ÿý", "ŸÝ" }, z = { "žźż", "ŽŹŻ" },
}

-- A letter: holding it offers its accents, or else types the other case.
local function letter(lower)
    local upper = lower:upper()
    local accents = ACCENTS[lower]
    return {
        { upper, other_case = lower, accents = accents and util.splitToChars(accents[2]) },
        { lower, other_case = upper, accents = accents and util.splitToChars(accents[1]) },
    }
end

-- One row of the four layers: capitals, small letters, "#+=" and "123".
local function row(letters, more, symbols, first, last)
    local keys = {}
    more, symbols = util.splitToChars(more), util.splitToChars(symbols)
    for i, char in ipairs(util.splitToChars(letters)) do
        local l = letter(char)
        keys[i] = { l[1], l[2], more[i], symbols[i] }
    end
    if first then table.insert(keys, 1, first) end
    if last then table.insert(keys, last) end
    return keys
end

Keyboard.english = {
    min_layer = 1,
    max_layer = 4,
    shiftmode_keys = { [SHIFT] = true, ["#+="] = true },
    symbolmode_keys = { ["123"] = true },
    keys = {
        row("qwertyuiop", "1234567890", "1234567890"),
        row("asdfghjkl", "()[]{}<>/", "@#$%&*-+="),
        row("zxcvbnm", ",‘“`^;|", "._/:!?~",
            { { label = SHIFT }, { label = SHIFT }, { label = "#+=" }, { label = "#+=" }, width = 1.5 },
            { label = DELETE, width = 1.5 }),
        {
            { label = "123", width = 2 },
            { label = "", " ", " ", " ", " ", width = 6 },
            { label = "\n", "\n", "\n", "\n", "\n", width = 2 },
        },
    },
}

--- Kaft's layout stands in for KOReader's English one, unless the language key is needed.
function Keyboard.layoutFor(name)
    if name ~= "en_keyboard" then return end
    local enabled = G_reader_settings:readSetting("keyboard_layouts") or {}
    for _i, lang in ipairs(enabled) do
        if lang ~= "en" then return end
    end
    return Keyboard.english
end

-- Keys -----------------------------------------------------------------------

-- The drawn part of a key. look: "paper" or "gray". pressed, active and ink change how it shows.
local Cap = WidgetContainer:extend{ look = "paper", style = "key" }

function Cap:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = self.width, h = self.height }
    if self.file then
        self[1] = ImageWidget:new{ file = self.file, scale_factor = 0, alpha = true,
            width = self.width - 2 * px(BORDER), height = px(ICON) }
    end
end

function Cap:getSize()
    return self.dimen
end

function Cap:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local w, h = self.width, self.height
    local ink = self.ink
    if self.pressed then ink = not ink end
    Kit.plate(bb, x, y, w, h, RADIUS, ink and Kit.INK or self.look == "gray" and Kit.PLATE or Kit.PAPER)
    if not ink and (self.active or self.focused) then
        local b = px(BORDER)
        Kit.plate(bb, x, y, w, h, RADIUS, Kit.INK)
        Kit.plate(bb, x + b, y + b, w - 2 * b, h - 2 * b, RADIUS - BORDER, Kit.PAPER)
    end
    local color = ink and Kit.PAPER or Kit.INK
    local cx, cy = x + math.floor(w / 2), y + math.floor(h / 2)
    if self[1] then
        local size = self[1]:getSize()
        self[1]:paintTo(bb, cx - math.floor(size.w / 2), cy - math.floor(size.h / 2))
    elseif self.icon then
        local half = math.floor(px(ICON) / 2)
        Kit.icon(bb, self.icon, cx - half, cy - half, ICON, color)
    elseif self.label and self.label ~= "" then
        local room, style = w - 2 * px(BORDER), self.style
        for _i, smaller in ipairs({ "label", "caption", "small" }) do
            if Kit.textWidth(self.label, style) <= room then break end
            style = smaller
        end
        Kit.text(bb, self.label, cx, cy, { style = style, color = color, align = "center", w = room })
    end
    if self.alt_label then
        Kit.text(bb, self.alt_label, x + w - px(4), y + px(9),
            { style = "small", color = ink and Kit.PAPER or Kit.SECONDARY, align = "right" })
    end
end

--- The cap for one of KOReader's keys.
function Keyboard.cap(key)
    local keyboard, label = key.keyboard, key.label
    local cap = { width = key.width, height = key.height, label = label, file = key.icon, alt_label = key.alt_label }
    if label == SHIFT or label == CAPSLOCK then
        cap.icon, cap.ink = "shift-active", label == CAPSLOCK
    elseif label == DELETE then
        cap.icon = "backspace"
    elseif label == "⌥" then
        cap.label, cap.alt_label, cap.style = "123", nil, "label"
    elseif keyboard.symbolmode_keys[label] or keyboard.shiftmode_keys[label] then
        cap.style = "label"
    elseif key.key == " " then
        cap.label = nil
    elseif key.key == "\n" then
        -- Where a text can have more lines, this key starts a new one.
        local done = keyboard.inputbox and keyboard.inputbox.enter_callback
        cap.label, cap.style, cap.ink = done and _("Done") or _("Return"), "label", true
    end
    return Cap:new(cap)
end

-- Panel ----------------------------------------------------------------------

local Panel = OverlapGroup:extend{ allow_mirroring = false }

function Panel:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y -- kept by the keyboard as its own place on the screen
    Kit.band(bb, x, y, self.dimen.w, self.dimen.h, Kit.PLATE)
    OverlapGroup.paintTo(self, bb, x, y)
end

function Keyboard.height(rows)
    return 2 * px(PADDING) + rows * px(KEY_HEIGHT) + (rows - 1) * px(GAP)
end

-- Place of keys on a row: `at` and `span` count in keys of normal width, `columns` of which fill the panel.
local function place(columns, at, span)
    local gap, pad = px(GAP), px(PADDING)
    local pitch = (Screen:getWidth() - 2 * pad + gap) / columns
    local x0 = math.floor(pad + at * pitch + 0.5)
    return x0, math.floor(pad + (at + span) * pitch - gap + 0.5) - x0
end

--- Puts rows of keys on the panel. widths[i][j]: the width of each key; make(i, j, w, h) creates it.
function Keyboard.panel(widths, make)
    local columns, sums = 1, {}
    for i, r in ipairs(widths) do
        sums[i] = 0
        for _j, w in ipairs(r) do sums[i] = sums[i] + w end
        columns = math.max(columns, sums[i])
    end
    local h = px(KEY_HEIGHT)
    local panel = { dimen = Geom:new{ w = Screen:getWidth(), h = Keyboard.height(#widths) } }
    local layout = {}
    for i, r in ipairs(widths) do
        layout[i] = {}
        local at = (columns - sums[i]) / 2
        for j, span in ipairs(r) do
            local x, w = place(columns, at, span)
            local key = make(i, j, w, h)
            key.overlap_offset = { x, px(PADDING) + (i - 1) * (h + px(GAP)) }
            -- The edge below the last row belongs to its keys.
            if i == #widths then key.hit_below = px(PADDING) end
            at = at + span
            table.insert(panel, key)
            table.insert(layout[i], key)
        end
    end
    return Panel:new(panel), layout
end

-- Accents --------------------------------------------------------------------

-- A row above the keys, opened by holding a letter: lift your finger, then tap one, or slide to it.
local Accents = InputContainer:extend{ modal = true, disable_double_tap = true }

function Accents:init()
    local h = 2 * px(PADDING) + px(KEY_HEIGHT)
    self.dimen = Geom:new{ x = 0, y = self.keyboard.dimen.y - h, w = Screen:getWidth(), h = h }
    self.caps = {}
    for i, char in ipairs(self.chars) do
        local x, w = place(10, (10 - #self.chars) / 2 + i - 1, 1)
        self.caps[i] = Cap:new{ label = char, look = "gray", width = w, height = px(KEY_HEIGHT) }
        self.caps[i].left = x
    end
    local screen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    self.ges_events = {
        Pick = { GestureRange:new{ ges = "tap", range = screen } },
        PickOther = { GestureRange:new{ ges = "swipe", range = screen } },
        Lift = { GestureRange:new{ ges = "hold_release", range = screen } },
    }
    if Device:hasKeys() then
        self.key_events.Close = { { Device.input.group.Back } }
    end
end

function Accents:paintTo(bb, x, y)
    Kit.band(bb, x + self.dimen.x, y + self.dimen.y, self.dimen.w, self.dimen.h, Kit.PAPER)
    Kit.divider(bb, x + self.dimen.x, y + self.dimen.y, self.dimen.w)
    for _i, cap in ipairs(self.caps) do
        cap:paintTo(bb, x + cap.left, y + self.dimen.y + px(PADDING))
    end
end

function Accents:pick(pos)
    local half = math.ceil(px(GAP) / 2)
    if pos.y < self.dimen.y or pos.y >= self.dimen.y + self.dimen.h then return end
    for _i, cap in ipairs(self.caps) do
        if pos.x >= cap.left - half and pos.x < cap.left + cap.width + half then return cap.label end
    end
end

function Accents:onPick(_arg, ges)
    local char = self:pick(ges.pos)
    UIManager:close(self)
    if char then self.keyboard:typeKey(char) end
    return true
end
Accents.onPickOther = Accents.onPick

-- The finger that opened the row: away from the accents it changes nothing.
function Accents:onLift(_arg, ges)
    if self:pick(ges.pos) then return self:onPick(nil, ges) end
    return true
end

function Accents:onClose()
    UIManager:close(self)
    return true
end

function Accents:onShow()
    UIManager:setDirty(self, function() return "ui", self.dimen end)
end

function Accents:onCloseWidget()
    if self.keyboard.virtualkey_popup == self then self.keyboard.virtualkey_popup = nil end
    UIManager:setDirty(nil, function() return "ui", self.dimen end)
end

function Keyboard.showAccents(keyboard, chars)
    keyboard.virtualkey_popup = Accents:new{ keyboard = keyboard, chars = chars }
    UIManager:show(keyboard.virtualkey_popup)
end

-- Text field -----------------------------------------------------------------

-- How a one-line text field looks: 48 high, a round border, and room for the clear button.
local FIELD_HEIGHT, CLEAR_BOX, CLEAR_PAD = 48, 40, 4

function Keyboard.fieldOptions()
    local face = Kit.face("key")
    local line = require("ui/widget/textboxwidget"):new{ text = "A", face = face, width = px(100), for_measurement_only = true }
    local line_h = line:getTextHeight()
    line:free(true)
    local border = px(BORDER)
    local padding = math.max(math.floor((px(FIELD_HEIGHT) - 2 * border - line_h) / 2), 0)
    return {
        face = face, bordersize = border, radius = px(RADIUS), margin = px(4), padding = padding,
        width = Screen:getWidth() - 2 * (px(PADDING) + border + padding), -- in line with the keys
    }
end

-- Room the clear button takes from the text.
function Keyboard.clearWidth()
    return px(CLEAR_BOX + CLEAR_PAD)
end

--- Draws the clear button in the field whose frame is at `box`. Returns its left side.
function Keyboard.drawClear(bb, box)
    local size, icon = px(CLEAR_BOX), px(24)
    local x = box.x + box.w - px(CLEAR_PAD) - size
    local y = box.y + math.floor((box.h - size) / 2)
    Kit.plate(bb, x, y, size, size, RADIUS, Kit.PLATE)
    Kit.icon(bb, "clear", x + math.floor((size - icon) / 2), y + math.floor((size - icon) / 2), 24, Kit.INK)
    return x
end

return Keyboard
