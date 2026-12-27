--[[--
The text of the page as a QR code, to read on or share from a phone.
]]

local Kit = require("ui/kaft/kit")
local Panel = require("ui/kaft/panel")
local QRWidget = require("ui/widget/qrwidget")
local UIManager = require("ui/uimanager")
local util = require("util")
local _ = require("gettext")
local px = Kit.px

local PageQR = Panel:extend{
    name = "kaft_page_qr",
    covers_fullscreen = true,
    text = nil,
    title = _("Page as QR"),
}

function PageQR:draw(bb)
    bb:paintRect(0, 0, self.w, self.h, Kit.PAPER)
    self:drawStatusRow(bb)
    self:drawHeader(bb, { title = self.title, left = { "chevron-left", function() self:back() end } })
    local top, side = px(Panel.HEADER_H), px(25)
    if self.text == "" then
        self:drawEmpty(bb, top, self.h, "empty-file", _("No text on this page"), _("Try another page."))
        return
    end
    local code = QRWidget:new{ text = self.text, width = self.w - 2 * side, height = self.h - top - 2 * side }
    if not code.image then return end
    local size = code.image:getWidth()
    bb:blitFrom(code.image, math.floor((self.w - size) / 2), top + math.floor((self.h - top - size) / 2), 0, 0, size, size)
    code:free()
end

function PageQR:onSwiped(direction)
    if direction == "east" then self:back() end
end

--- The code holds about 2900 bytes; a longer page is cut off at a whole letter.
function PageQR.show(text, title)
    text = util.cleanupSelectedText(text or "")
    if #text > QRWidget.MAX_BYTES then
        text = util.fixUtf8(text:sub(1, QRWidget.MAX_BYTES - 3), "")
    end
    UIManager:show(PageQR:new{ text = text, title = title }, "ui")
end

return PageQR
