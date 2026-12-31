--[[--
What shows after the last page: the book is finished, its rating, and the next unread books in its folder.
]]

local Books = require("ui/kaft/books")
local Kit = require("ui/kaft/kit")
local Panel = require("ui/kaft/panel")
local Rows = require("ui/kaft/rows")
local UIManager = require("ui/uimanager")
local _ = require("gettext")
local px = Kit.px

local COVERS = 3
local BAND = 72
local MESSAGE_H = 256 -- room the message and the stars keep above the covers
local STAR, STAR_W, STAR_H = 32, 40, 48 -- a star and its touch area

local EndOfBook = Panel:extend{
    name = "end_document",
    covers_fullscreen = true,
    dithered = true, -- smooth grays in the covers
    ui = nil, -- the reader
}

function EndOfBook:setup()
    self.next = Books.nextInFolder(self.ui.document.file, COVERS)
end

function EndOfBook:draw(bb)
    local pad, gap = px(16), px(8)
    bb:paintRect(0, 0, self.w, self.h, Kit.PAPER)
    self:drawStatusRow(bb)

    local band = self.h - px(BAND)
    Kit.divider(bb, 0, band, self.w)
    Kit.plate(bb, pad, band + pad, self.w - 2 * pad, px(40), 8, Kit.INK)
    Kit.text(bb, _("Home"), self.w / 2, band + pad + px(20), { style = "tile", color = Kit.PAPER, align = "center" })
    self:hit(0, band, self.w, px(BAND), function()
        self:close()
        self.ui:onHome()
    end)

    -- Landscape has no room for covers and the large icon.
    local upright = self.h > self.w
    local top, bottom = px(Panel.STATUS_H), band
    if upright and #self.next > 0 then
        local w = math.floor((self.w - (COVERS + 1) * pad) / COVERS)
        local text_h = gap + px(40) + pad -- title and author
        local h = math.min(math.floor(w * 1.5), band - top - text_h - px(MESSAGE_H))
        local cw = math.min(w, math.floor(h / 1.5))
        bottom = band - h - text_h
        for i, book in ipairs(self.next) do
            local x = pad + (i - 1) * (w + pad)
            Books.drawCover(bb, book.file, x + math.floor((w - cw) / 2), bottom, cw, h, 4)
            Kit.text(bb, book.title, x + w / 2, bottom + h + px(18), { style = "label", align = "center", w = w })
            Kit.text(bb, book.author, x + w / 2, bottom + h + px(38), { style = "value", align = "center", w = w })
            self:hit(x, bottom, w, h + gap + px(40), function() self:open(book.file) end)
        end
    end
    local star_w, file = px(STAR_W), self.ui.document.file
    local stars_y = gap + self:drawEmpty(bb, top, bottom, upright and "empty-finished" or nil,
        _("Finished reading"), _("On to the next one!"), nil, gap + px(STAR_H))
    Rows.stars(self, bb, math.floor((self.w - 5 * star_w) / 2), stars_y, star_w, px(STAR_H), STAR, {
        get = function() return Books.rating(file) end,
        set = function(rating) Books.setRating(file, rating, self.ui.doc_settings) end,
    })

    -- One callback per screen, so covers that arrive redraw it once.
    self.on_covers = self.on_covers or function()
        if not self.closed then self:redraw("ui") end
    end
    UIManager:nextTick(function() Books.fetchWanted(self.on_covers) end)
end

function EndOfBook:open(file)
    self:close()
    -- The reader goes away for the next book: let this tap finish first.
    UIManager:nextTick(function() require("apps/filemanager/filemanagerutil").openFile(self.ui, file) end)
end

--- Back to the last page.
function EndOfBook:onSwiped(direction)
    if direction == "east" or direction == "south" then self:close() end
end

function EndOfBook.show(ui)
    UIManager:show(EndOfBook:new{ ui = ui }, "ui")
end

return EndOfBook
