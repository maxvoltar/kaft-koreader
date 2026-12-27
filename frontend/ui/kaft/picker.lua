--[[--
Bottom sheet with a question and one pill per choice.

Tapping outside, swiping down or Back closes it: there is no Cancel.
options: { text, icon, current, disabled, tap }
The first choice is black, unless one is marked as current or it is the only one.
]]

local Kit = require("ui/kaft/kit")
local Panel = require("ui/kaft/panel")
local Rows = require("ui/kaft/rows")
local UIManager = require("ui/uimanager")
local px = Kit.px

local Picker = Panel:extend{
    name = "kaft_picker",
    alpha = 0.99, -- what is below is repainted first, so the veil never adds up
    title = nil,
    subtitle = nil,
    text = nil,
    options = nil,
    on_cancel = nil,
}

function Picker:setup()
    self.page = 1
    for i, option in ipairs(self.options) do
        if option.current then self.want = i end
    end
    self.lead = not self.want and #self.options > 1 and 1 or self.want
end

function Picker:draw(bb)
    local pad, pill, gap = px(16), px(40), px(8)
    local w = self.w - 2 * pad
    local head = 0
    if self.title then
        self.title_h = Kit.paragraphHeight(self.title, w, { style = "title", align = "center", line = 24, lines = 2 })
        head = head + self.title_h
    end
    if self.subtitle then head = head + px(18) end
    local body = { style = "value", align = "center", line = 20, lines = 12 }
    if self.text then
        local text_h = Kit.paragraphHeight(self.text, w, body)
        head = head + text_h + (self.title and px(8) or 0)
    end
    if head > 0 then head = head + pad end

    local limit = math.max(Rows.sheetLimit(), head + 2 * pad + 2 * (pill + gap))
    local per = math.max(1, math.floor((limit - head - 2 * pad + gap) / (pill + gap)))
    local pages = 1
    if #self.options > per then
        per = math.max(1, per - 1)
        pages = math.ceil(#self.options / per)
    end
    if self.want then
        self.page = math.ceil(self.want / per)
        self.want = nil
    end
    self.page = math.min(self.page, pages)
    self.pages = pages
    local count = math.min(per, #self.options)
    local h = 2 * pad + head + count * (pill + gap) - (count > 0 and gap or pad) + (pages > 1 and pill + gap or 0)
    local y = self.h - h
    self.sheet_y = y
    Kit.dim(bb, 0, 0, self.w, y)
    bb:paintRect(0, y, self.w, h, Kit.PAPER)
    self:hit(0, y, self.w, h, function() end)

    y = y + pad
    if self.title then
        y = y + Kit.paragraph(bb, self.title, pad, y, w, { style = "title", align = "center", line = 24, lines = 2 })
    end
    if self.subtitle then
        Kit.text(bb, self.subtitle, self.w / 2, y + px(9),
            { style = "small", color = Kit.SECONDARY, align = "center", w = w })
        y = y + px(18)
    end
    if self.text then
        if self.title then y = y + px(8) end
        y = y + Kit.paragraph(bb, self.text, pad, y, w, body)
    end
    if head > 0 then y = y + pad end

    for i = (self.page - 1) * per + 1, math.min(self.page * per, #self.options) do
        local o = self.options[i]
        local dark = i == self.lead and not o.disabled
        local ink = o.disabled and Kit.TERTIARY or dark and Kit.PAPER or Kit.INK
        Kit.plate(bb, pad, y, w, pill, 8, dark and Kit.INK or Kit.PLATE)
        local icon_w = o.icon and px(26) or 0
        local tw = math.min(Kit.textWidth(o.text, "label"), w - px(24) - icon_w)
        local x = math.floor((self.w - tw - icon_w) / 2)
        if o.icon then Kit.icon(bb, o.icon, x, y + px(11), 18, ink) end
        Kit.text(bb, o.text, x + icon_w, y + pill / 2, { style = "label", color = ink, w = tw + 1 })
        if not o.disabled then
            self:hit(pad, y, w, pill, function()
                if not o.keep_open then self:close() end
                if o.tap then o.tap(self) end
            end, { hold = o.hold })
        end
        y = y + pill + gap
    end
    if pages > 1 then
        self:drawPager(bb, self.h - pad - pill, self.page, pages, function(p)
            self.page = p
            self:redraw("ui")
        end)
    end
end

function Picker:back()
    self:close()
    if self.on_cancel then self.on_cancel() end
end

function Picker:onOutside() self:back() end

function Picker:onSwiped(direction)
    if direction == "south" and self.page > 1 then
        self.page = self.page - 1
        self:redraw("ui")
    elseif direction == "north" and self.page < (self.pages or 1) then
        self.page = self.page + 1
        self:redraw("ui")
    elseif direction == "south" then
        self:back()
    end
end

function Picker.show(opts)
    local picker = Picker:new(opts)
    UIManager:show(picker, "ui")
    return picker
end

--- Asks before something that cannot be undone.
function Picker.confirm(title, text, action, fn, icon)
    return Picker.show{ title = title, text = text, options = { { text = action, icon = icon, tap = fn } } }
end

return Picker
