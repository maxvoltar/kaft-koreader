--[[--
Kaft's home screen: what you are reading, and shelves for unread and finished books.
]]

local BookSheet = require("ui/kaft/booksheet")
local Books = require("ui/kaft/books")
local ControlPanel = require("ui/kaft/controlpanel")
local Device = require("device")
local Kit = require("ui/kaft/kit")
local Menus = require("ui/kaft/menus")
local Opds = require("ui/kaft/opds")
local Options = require("ui/kaft/options")
local Page = require("ui/kaft/page")
local Panel = require("ui/kaft/panel")
local Picker = require("ui/kaft/picker")
local Rows = require("ui/kaft/rows")
local SideSwipe = require("ui/kaft/sideswipe")
local UIManager = require("ui/uimanager")
local UsbDrive = require("ui/kaft/usbdrive")
local T = require("ffi/util").template
local _ = require("gettext")
local px = Kit.px

local TABS = { "reading", "unread", "finished" }
local BAND = 72
local MARGIN = 24 -- least room between the front book on Reading and the header or the tabs

local Library = Panel:extend{
    name = "kaft_library",
    covers_fullscreen = true,
    dithered = true, -- smooth grays in the covers
    tab = 1,
    front = 1,
    first = 1,
    fm = nil,
}

function Library:setup()
    -- The book that was just closed may have a new title or cover.
    local last = require("readhistory").hist[1]
    if last and last.file then Books.reread(last.file) end
    self.books = Books.load()
end

--- Reads the shelves again, after books changed.
function Library:reload()
    if self.closed then return end
    self.books = Books.load()
    self.front = math.max(1, math.min(self.front, #self.books.reading))
    if self.series_name and not self.books.series[self.series_name] then self.series_name = nil end
    self:redraw("ui")
end

function Library:draw(bb)
    if self.series_name then return self:drawSeries(bb) end
    local key = TABS[self.tab]
    local shelf = self.books[key]
    bb:paintRect(0, 0, self.w, self.h, Kit.PAPER)
    self:drawStatusRow(bb)
    self:drawHeader(bb, {
        title = "Kaft",
        left = { "logo" },
        right = {
            { "add", function() self:showAdd() end }, "|",
            { "settings", function()
                require("ui/kaft/settings").show(self.fm, function() self:reload() end)
            end },
            { "frontlight", ControlPanel.show },
        },
        divider = key ~= "reading",
    })
    local top, bottom = px(Panel.HEADER_H), self.h - px(BAND)
    if self.books.count == 0 then
        self:drawEmpty(bb, top, bottom - px(48), nil, _("Welcome to Kaft"), _("Your books show up here."))
        -- "Tap (+) to add some.", the icon being the one in the header.
        local before, after = _("Tap %1 to add some."):match("^(.-)%s*%%1%s*(.-)$")
        local style, y = { style = "label" }, math.floor((top + bottom) / 2) + px(24)
        local x = math.floor((self.w - Kit.textWidth(before, "label") - Kit.textWidth(after, "label") - px(18 + 12)) / 2)
        x = x + Kit.text(bb, before, x, y, style) + px(6)
        x = x + Kit.icon(bb, "add", x, y - px(9), 18) + px(6)
        Kit.text(bb, after, x, y, style)
    elseif #shelf == 0 then
        local empty = ({
            reading = { "empty-book", _("Nothing being read"), _("Open a book from the Unread tab to start reading") },
            unread = { "empty-unread", _("No unread books"), _("Add new books to your device and they’ll show up here") },
            finished = { "empty-finished", _("No finished books"), _("Finished books will be listed here") },
        })[key]
        self:drawEmpty(bb, top, bottom, unpack(empty))
    elseif key == "reading" then
        self:drawShelf(bb, shelf, top, bottom)
    elseif G_reader_settings:readSetting("kaft_library_view") == "grid" then
        self:drawGrid(bb, shelf, top, bottom)
    else
        self:drawList(bb, shelf, top, bottom)
    end
    if key ~= "reading" then
        bb:paintRect(0, bottom, self.w, px(BAND), Kit.PAPER)
        Kit.divider(bb, 0, bottom, self.w)
    end
    self:drawSegments(bb, px(16), bottom + px(16), self.w - px(32),
        { _("Reading"), _("Unread"), _("Finished") }, self.tab, function(i)
            if i == self.tab then return end
            self.tab, self.first = i, 1
            self:redraw("ui")
        end)
    -- One callback per library, so covers that arrive redraw it once.
    self.on_covers = self.on_covers or function() self:reload() end
    UIManager:nextTick(function()
        Books.fetchWanted(self.on_covers)
    end)
end

function Library:drawShelf(bb, shelf, top, bottom)
    local book = shelf[self.front]
    local text_w = math.min(self.w - px(64), px(340))
    local title_style = { style = "title", align = "center", line = 24, lines = 2 }
    local title_h = Kit.paragraphHeight(book.title, text_w, title_style)
    local byline = self:byline(book)
    local below = px(16 + 8 + 16 + 4 + 18) + title_h + (byline and px(24) or 0)
    local ch = math.min(bottom - top - below - px(2 * MARGIN), math.floor(math.min(self.w, self.h) * Books.FRONT_COVER * 1.5))
    local cw = math.floor(ch * 183 / 275)
    local x = math.floor((self.w - cw) / 2)
    local y = top + math.floor((bottom - top - ch - below) / 2)

    -- Neighbours behind the front cover, furthest first.
    for d = 2, 1, -1 do
        local w, h = math.floor(cw * (d == 1 and 162 or 141) / 183), math.floor(ch * (d == 1 and 243 or 211) / 275)
        local out, fade = math.floor(cw * 53 * d / 183), d * 0.25
        local ny = y + math.floor((ch - h) / 2)
        if shelf[self.front - d] then
            Books.drawCover(bb, shelf[self.front - d].file, x - out, ny, w, h, 8, fade)
        end
        if shelf[self.front + d] then
            Books.drawCover(bb, shelf[self.front + d].file, x + cw + out - w, ny, w, h, 8, fade)
        end
    end
    Books.drawCover(bb, book.file, x, y, cw, ch, 8)
    if self.front > 1 then self:hit(0, top, x, bottom - top, function() self:step(-1) end) end
    if self.front < #shelf then self:hit(x + cw, top, self.w - x - cw, bottom - top, function() self:step(1) end) end
    local tap, hold = self:bookActions(book)
    self:hit(x, y, cw, ch, tap, { hold = hold })

    y = y + ch + px(16)
    Kit.progress(bb, x, y, cw, px(8), book.percent)
    y = y + px(8 + 16)
    self:hit(math.floor((self.w - text_w) / 2), y, text_w, title_h + (byline and px(24) or 0), tap, { hold = hold })
    y = y + Kit.paragraph(bb, book.title, math.floor((self.w - text_w) / 2), y, text_w, title_style)
    if byline then
        Kit.text(bb, byline, self.w / 2, y + px(14),
            { style = "body", color = Kit.SECONDARY, align = "center", w = text_w })
        y = y + px(24)
    end
    local percent = math.floor(book.percent * 100 + 0.5)
    local where = T(_("%1% read"), percent)
    if book.pages then
        where = T(_("Page %1 of %2 (%3%)"), math.max(1, math.floor(book.percent * book.pages + 0.5)), book.pages, percent)
    end
    Kit.text(bb, where, self.w / 2, y + px(4 + 9), { style = "caption", color = Kit.SECONDARY, align = "center", w = text_w })
end

-- Only the books between the header and the tabs changed: refresh just that part of the screen.
function Library:redrawShelf()
    local Geom = require("ui/geometry")
    local top = px(Panel.HEADER_H)
    local bottom = self.series_name and self.h or self.h - px(BAND) -- a series has no tabs
    self:redraw("ui", Geom:new{ x = 0, y = top, w = self.w, h = bottom - top })
end

function Library:step(by)
    local front = math.min(math.max(self.front + by, 1), #self.books.reading)
    if front ~= self.front then
        self.front = front
        self:redrawShelf()
    end
end

function Library:bookActions(book)
    if book.books then -- a series: opens its own screen
        return function() self:openSeries(book.series) end, nil
    end
    return function() Library.open(self.fm, book.file) end,
        function() BookSheet.show(self.fm, book.file, function() self:reload() end) end
end

--- The line under the title on the Reading tab: the author, and the book's place in its series.
function Library:byline(book)
    local all = book.series and self.books.series[book.series]
    if not all or #all < 2 then return book.author end
    local number = Books.seriesNumber(book.series_index)
    local place = number and T(_("%1 %2 of %3"), book.series, number, #all) or book.series
    if not book.author or book.author == "" then return place end
    return T(_("%1 by %2"), place, book.author)
end

function Library:drawList(bb, shelf, top, bottom)
    local rows = {}
    for i, book in ipairs(shelf) do
        local tap, hold = self:bookActions(book)
        rows[i] = { kind = "book", text = book.title, author = book.author, value = book.value, count = book.count,
            tap = tap, hold = hold,
            cover = function(target, x, y, w, h)
                if book.books then
                    Books.drawStack(target, book.all, x, y, w, h, px(4), 4)
                else
                    Books.drawCover(target, book.file, x, y, w, h, 4)
                end
            end }
    end
    self.last_first = Rows.lastFirst(rows, self.w, bottom - top)
    self.first = math.min(self.first, self.last_first)
    self.shown = Rows.scrolled(self, bb, rows, self.first, top, bottom)
    self.row_h, self.columns = px(77), 1
end

-- Screens of 6 inches and up fit an extra book on every row.
local function gridColumns(w, h)
    return (w > h and 5 or 3) + (Panel.isLarge() and 1 or 0)
end

function Library:drawGrid(bb, shelf, top, bottom)
    local pad, cols = px(16), gridColumns(self.w, self.h)
    local cw = math.floor((self.w - (cols + 1) * pad) / cols)
    local ch = math.floor(cw * 1.5)
    -- A third line under the cover (a book's state in a series) makes every row that much taller.
    local third = false
    for _i, book in ipairs(shelf) do
        if book.value then third = true break end
    end
    local cell = ch + px(8 + 20 + 20 + (third and 20 or 0)) + pad
    local total = math.ceil(#shelf / cols)
    local fit = math.max(1, math.floor((bottom - top - pad) / cell)) -- each cell includes the gap under it
    self.last_first = math.max(1, total - fit + 1)
    self.first = math.min(self.first, self.last_first)
    self.shown, self.row_h, self.columns = fit, cell, cols
    local y = top + pad
    for line = self.first, total do
        if y >= bottom then break end
        for c = 1, cols do
            local book = shelf[(line - 1) * cols + c]
            if book then
                local x = pad + (c - 1) * (cw + pad)
                local tap, hold = self:bookActions(book)
                if book.books then
                    -- A series: its covers stacked, and how many books it holds next to its name.
                    Books.drawStack(bb, book.all, x, y, cw, ch, px(8), 4)
                    local badge = math.max(px(20), Kit.textWidth(tostring(book.count), "caption") + px(10))
                    local tw = math.min(Kit.textWidth(book.title, "label"), cw - badge - px(8))
                    local tx = x + math.floor((cw - tw - px(8) - badge) / 2)
                    Kit.text(bb, book.title, tx, y + ch + px(18), { style = "label", w = tw })
                    Kit.count(bb, book.count, tx + tw + px(8), y + ch + px(18))
                else
                    Books.drawCover(bb, book.file, x, y, cw, ch, 4)
                    Kit.text(bb, book.title, x + cw / 2, y + ch + px(18), { style = "label", align = "center", w = cw })
                end
                Kit.text(bb, book.author, x + cw / 2, y + ch + px(38),
                    { style = "value", align = "center", w = cw })
                if book.value then
                    Kit.text(bb, book.value, x + cw / 2, y + ch + px(58),
                        { style = "value", align = "center", color = Kit.SECONDARY, w = cw })
                end
                self:hit(x, y, cw, math.min(cell, bottom - y), tap, { hold = hold })
            end
        end
        y = y + cell
    end
end

--- True on the Reading shelf.
function Library:onReading()
    return not self.series_name and TABS[self.tab] == "reading"
end

function Library:onSwiped(direction, distance, pos)
    if self.series_name and direction == "east" then
        self:back()
        return
    end
    if self:onReading() then
        -- Up and down on the sides is for the light, also when it can't change now. Buttons have no distance.
        if (direction == "north" or direction == "south") and distance > 0
            and SideSwipe.enabled() and SideSwipe.onSide(pos) then return end
        if direction == "west" or direction == "north" then self:step(1)
        elseif direction == "east" or direction == "south" then self:step(-1) end
        return
    end
    if #self:entries() == 0 then return end
    local n = self.shown
    if distance > 0 then n = math.min(math.max(math.floor(distance / self.row_h), 1), math.max(self.shown, 1)) end
    local first = self.first
    if direction == "north" then first = math.min(first + n, self.last_first)
    elseif direction == "south" then first = math.max(first - n, 1) end
    if first ~= self.first then
        self.first = first
        self:redrawShelf()
    end
end

-- What the screen lists: the series that is open, or the shelf of the tab.
function Library:entries()
    if self.series_name then return self:seriesBooks() end
    return self.books[TABS[self.tab]]
end

--- Shows every book of a series on the device, in order, with how far along each is.
function Library:openSeries(name)
    self.series_name, self.series_first, self.first = name, self.first, 1
    self:redraw("ui")
end

-- The open series' books, each with its number in front of the title and its status as the line under it.
function Library:seriesBooks()
    local books = {}
    for i, book in ipairs(self.books.series[self.series_name] or {}) do
        local value = _("Unread")
        if book.status == "complete" then
            value = _("Finished")
        elseif book.status ~= "new" then
            value = T(_("%1%"), math.floor((book.percent or 0) * 100 + 0.5))
        end
        local number = Books.seriesNumber(book.series_index)
        local title = number and T("%1. %2", number, book.title) or book.title
        books[i] = { title = title, author = book.author, file = book.file, value = value }
    end
    return books
end

function Library:drawSeries(bb)
    local books = self:seriesBooks()
    bb:paintRect(0, 0, self.w, self.h, Kit.PAPER)
    self:drawStatusRow(bb)
    self:drawHeader(bb, {
        title = self.series_name,
        value = T(_("%1 books"), #books),
        left = { "chevron-left", function() self:back() end },
    })
    local top = px(Panel.HEADER_H)
    if G_reader_settings:readSetting("kaft_library_view") == "grid" then
        self:drawGrid(bb, books, top, self.h)
    else
        self:drawList(bb, books, top, self.h)
    end
end

--- Ways to get books onto the device that KOReader has here.
function Library:showAdd()
    local fm = self.fm
    if not fm.menu.tab_item_table then fm.menu:setUpdateItemTable() end
    local function item(id) return Menus.pick(fm.menu.tab_item_table, { id })[1] end
    UIManager:show(Page:new{
        on_close = function() self:reload() end,
        level = {
            title = _("Add books"),
            empty = { "empty-usb", _("Copy books from a computer"), _("Connect this device with a cable.") },
            rows = function(page)
                local rows = {}
                local function add(icon, text, desc, tap)
                    if tap then table.insert(rows, { icon = icon, color = Kit.SECONDARY, text = text, desc = desc, tap = tap }) end
                end
                local calibre, usb = Options.calibreRow(page, item("calibre")), item("mass_storage_actions")
                add("library", calibre and calibre.text, _("Send books from Calibre on your computer"), calibre and calibre.tap)
                add("cloud", _("OPDS browser"), _("Download books from your OPDS servers"), fm.opds and function()
                    page:push(Opds.level(fm.opds))
                end)
                add("usb", _("USB drive"), _("Copy books from a computer with a cable"), usb and function()
                    if usb.sub_item_table or usb.sub_item_table_func then
                        page:push(Menus.level(_("USB drive"), usb))
                    elseif usb.callback then
                        usb.callback()
                    end
                end or UsbDrive.isSupported() and function()
                    UsbDrive.show(function() page:back() end)
                end)
                return rows
            end,
        },
    }, "ui")
end

-- Home has nowhere to go back to.
function Library:back()
    if self.series_name then
        self.series_name, self.first = nil, self.series_first or 1
        self:redraw("ui")
    else
        self:showReading()
    end
end

--- Shows the Reading tab, and closes an open series. False when it was already there.
function Library:showReading()
    if self.tab == 1 and not self.series_name then return false end
    self.tab, self.first, self.series_name = 1, 1, nil
    self:redraw("ui")
    return true
end

-- Coming back from sleep: battery and clock moved on.
function Library:onResume()
    self:redraw("ui")
end

function Library.open(fm, file)
    if not require("document/documentregistry"):hasProvider(file, nil, true) then
        Picker.show{ title = _("This file can’t be opened"), text = file:match("[^/]+$"), options = {} }
        return
    end
    fm:openFile(file)
end

--- Puts the library on top of the file manager.
function Library.show(fm)
    if Library.instance then return end
    fm.is_always_active = true -- device keys and gestures keep working
    Library.instance = Library:new{ fm = fm }
    -- REAGL readers clean the screen without a flash, as the Kindle's own home screen does.
    UIManager:show(Library.instance, Device.isREAGL and Device:isREAGL() and "partial" or "full")
    require("ui/kaft/welcome").showOnce()
    require("ui/kaft/lockscreen").changed()
end

function Library:onCloseWidget()
    Library.instance = nil
end

--- The file manager goes away, and the library with it.
function Library.hide()
    local library = Library.instance
    if library then library:close() end
end

return Library
