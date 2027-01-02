--[[--
Kaft's reader menu: six tiles over the page, and a sheet behind each of them.

Sheets that change how the page looks leave the page visible; the others dim it.
The status bar's sheets fill the screen down to the status bar itself, which shows each change.
]]

local ControlPanel = require("ui/kaft/controlpanel")
local Device = require("device")
local Event = require("ui/event")
local Fonts = require("ui/kaft/fonts")
local FontSize = require("ui/kaft/fontsize")
local Geom = require("ui/geometry")
local Kit = require("ui/kaft/kit")
local Menus = require("ui/kaft/menus")
local Entry = require("ui/kaft/entry")
local Notification = require("ui/widget/notification")
local Page = require("ui/kaft/page")
local PageQR = require("ui/kaft/pageqr")
local PageTurning = require("ui/kaft/pageturning")
local Panel = require("ui/kaft/panel")
local Picker = require("ui/kaft/picker")
local Rows = require("ui/kaft/rows")
local SideSwipe = require("ui/kaft/sideswipe")
local StatusBar = require("ui/kaft/statusbar")
local Sync = require("ui/kaft/sync")
local TapTargets = require("ui/kaft/taptargets")
local UIManager = require("ui/uimanager")
local util = require("util")
local Math = require("optmath")
local T = require("ffi/util").template
local _ = require("gettext")
local Screen = Device.screen
local px = Kit.px

local ReaderMenu = Panel:extend{
    name = "kaft_reader_menu",
    alpha = 0.99,
    ui = nil,
}

function ReaderMenu:setup()
    self.stack = {}
end

-- Sheets --------------------------------------------------------------------

function ReaderMenu:push(view)
    view.page = 1
    table.insert(self.stack, view)
    self:redraw("ui")
end

function ReaderMenu:back()
    if #self.stack > 0 then
        table.remove(self.stack)
        self:redraw("ui")
    else
        self:close()
    end
end

function ReaderMenu:onOutside() self:close() end
function ReaderMenu:onKaftMenu()
    self:close()
    return true
end

function ReaderMenu:onSwiped(direction)
    local view = self.stack[#self.stack]
    local page = view and view.page
    if self:fills(view) and direction == "east" then
        self:back()
        return
    end
    if view and view.pages > 1 and direction == "north" then page = math.min(page + 1, view.pages)
    elseif view and view.pages > 1 and direction == "south" and page > 1 then page = page - 1
    elseif direction == "south" and not self:fills(view) then
        self:close()
        return
    end
    if view and page ~= view.page then
        view.page = page
        self:redraw("ui")
    end
end

function ReaderMenu:draw(bb)
    local view = self.stack[#self.stack]
    if self:fills(view) then
        self:drawFull(bb, view)
        return
    end
    if not (view and view.live) then
        local ui = self.ui
        Kit.dim(bb, 0, 0, self.w, self.h)
        bb:paintRect(0, 0, self.w, px(Panel.HEADER_H), Kit.PAPER)
        self:hit(0, 0, self.w, px(Panel.HEADER_H), function() end)
        self:drawStatusRow(bb)
        self:drawHeader(bb, {
            title = ui.doc_props.display_title,
            center = true,
            divider = false,
            left = { "home", function()
                self:close()
                ui:onHome()
            end },
            right = { { "frontlight", ControlPanel.show } },
        })
    end
    if view then self:drawSheet(bb, view) else self:drawTiles(bb) end
end

function ReaderMenu:drawTiles(bb)
    local tiles = self:tiles()
    self:drawTileGrid(bb, tiles, self.h - self:tileGridHeight(tiles))
end

--- Splits the rows over pages no taller than limit; returns them with the pager's height.
function ReaderMenu:paginate(view, rows, limit)
    local pages = Rows.paginate(rows, self.w, limit)
    -- A wide screen is low: there the pager goes in the title row.
    local pager = #pages > 1 and self.w < self.h and px(56) or 0
    if pager > 0 then pages = Rows.paginate(rows, self.w, limit - pager) end
    if view.start_at then -- open on the page with the current choice
        for p, span in ipairs(pages) do
            if view.start_at >= span[1] and view.start_at <= span[2] then view.page = p end
        end
        view.start_at = nil
    end
    view.pages = #pages
    view.page = math.min(view.page, #pages)
    return pages, pager
end

function ReaderMenu:drawRows(bb, view, rows, pages, pager, y, bottom)
    local span = pages[view.page]
    for i = span[1], span[2] do
        y = y + Rows.draw(self, bb, rows[i], y, { divider = i < span[2] or pager > 0 })
    end
    if pager > 0 then self:drawViewPager(bb, bottom - px(48), view, #pages) end
end

function ReaderMenu:drawViewPager(bb, y, view, pages, right)
    return self:drawPager(bb, y, view.page, pages, function(p)
        view.page = p
        self:redraw("ui")
    end, right)
end

-- Whether a sheet takes the whole width and height: always, or only in landscape.
function ReaderMenu:fills(view)
    return view and (view.full or view.whole and self.w > self.h)
end

function ReaderMenu:drawFull(bb, view)
    local footer = self.ui.view.footer
    local bottom = self.h - (self.ui.view.footer_visible and not view.whole and footer:getHeight() or 0)
    self.sheet_region = Geom:new{ x = 0, y = 0, w = self.w, h = self.h }
    local rows, top = view.rows(), px(Panel.HEADER_H)
    local pages, pager = self:paginate(view, rows, bottom - top)
    bb:paintRect(0, 0, self.w, bottom, Kit.PAPER)
    self:hit(0, 0, self.w, self.h, function() end)
    self:drawStatusRow(bb)
    self:drawHeader(bb, { title = view.title, value = view.whole and view.value(), left = { "chevron-left", function() self:back() end } })
    if #pages > 1 and pager == 0 then
        self:drawViewPager(bb, px(Panel.STATUS_H), view, #pages, self.w - px(8))
    end
    self:drawRows(bb, view, rows, pages, pager, top, bottom)
end

function ReaderMenu:drawSheet(bb, view)
    local rows = view.rows()
    local head = px(8 + 40 + 8 + 1)
    local pages, pager = self:paginate(view, rows, Rows.sheetLimit() - head)
    -- Every page is as tall as the tallest, so the pager stays put.
    local body = 0
    for _i, span in ipairs(pages) do
        local h = 0
        for i = span[1], span[2] do h = h + Rows.height(rows[i], self.w) end
        body = math.max(body, h)
    end
    local top = self.h - head - body - pager
    self.sheet_region = Geom:new{ x = 0, y = top, w = self.w, h = self.h - top }
    bb:paintRect(0, top, self.w, self.h - top, Kit.PAPER)
    if view.live then Kit.divider(bb, 0, top - px(1), self.w) end
    self:hit(0, top, self.w, self.h - top, function() end)

    local y = top + px(8)
    Kit.icon(bb, "chevron-left", px(16), y + px(8), 24)
    self:hit(0, top, px(52), px(52), function() self:back() end)
    local right = self.w - px(16)
    if #pages > 1 and pager == 0 then
        right = self:drawViewPager(bb, y, view, #pages, self.w - px(8)) - px(12)
    end
    local value = view.value and view.value()
    if value then
        right = right - Kit.text(bb, value, right, y + px(20),
            { style = "heading", color = Kit.SECONDARY, align = "right", w = math.floor(self.w / 2) }) - px(12)
    end
    Kit.text(bb, view.title, px(52), y + px(20), { style = "title", w = right - px(52) })
    Kit.divider(bb, 0, top + head - px(1), self.w)

    self:drawRows(bb, view, rows, pages, pager, top + head, self.h)
end

-- Changing settings ---------------------------------------------------------

--- Sends events to the book without KOReader's pop-up messages: the sheet shows the value.
function ReaderMenu:send(...)
    local source = Notification.notify_source
    Notification:setNotifySource(Notification.SOURCE_NONE)
    for _i, event in ipairs({ ... }) do self.ui:handleEvent(event) end
    Notification:setNotifySource(source)
    if not self.closed then self:redraw("ui") end
end

function ReaderMenu:set(name, value, event, arg)
    self:send(Event:new("ConfigChange", name, value), Event:new(event, arg == nil and value or arg))
end

function ReaderMenu:config(name) return self.ui.document.configurable[name] end

--- A sheet with one slider; the value applies when the finger lifts.
-- opts.value: what the title shows, when that is not the formatted slider value
function ReaderMenu:pushSlider(title, opts)
    self:push{
        title = title, live = true,
        value = opts.value or function() return opts.format(opts.get()) end,
        rows = function()
            local value = opts.get()
            return { {
                kind = "slider", min = opts.min, max = opts.max, step = opts.step, value = value,
                label = opts.format(opts.min), text = opts.format(opts.max),
                set = function(v, done) if done and v ~= opts.get() then opts.set(v) end end,
            } }
        end,
    }
end

--- A sheet with one choice out of a few. options: { text, value, mark = icon, value = tag at the right, desc }
-- opts: full, still (does not change the page, so the page is dimmed)
function ReaderMenu:pushChoice(title, options, get, set, opts)
    opts = opts or {}
    local start
    for i, o in ipairs(options) do if o[2] == get() then start = i end end
    self:push{
        title = title, live = not opts.still, full = opts.full, start_at = start,
        rows = function()
            local rows = {}
            for i, o in ipairs(options) do
                rows[i] = { text = o[1], value = o.value, mark = o.mark, desc = o.desc, radio = o[2] == get(), tap = function()
                    if o[2] ~= get() then set(o[2]) end
                end }
            end
            return rows
        end,
    }
end

--- The same for a few short choices: one bar, split up. options: { label or { icon = name }, value }
-- opts: value (function: the text at the right of the title), caption (function: the line below), still
function ReaderMenu:pushSegments(title, options, get, set, opts)
    opts = opts or {}
    self:push{
        title = title, live = not opts.still, value = opts.value,
        rows = function()
            local labels, current, away = {}, nil, nil
            local now = get()
            for i, o in ipairs(options) do
                labels[i] = o[1]
                -- A number set before, in between these, marks the nearest one.
                local off = o[2] == now and 0 or tonumber(now) and math.abs(o[2] - now)
                if off and (not away or off < away) then current, away = i, off end
            end
            return { { kind = "segments", labels = labels, current = current,
                caption = opts.caption and opts.caption(), set = function(i)
                if options[i][2] ~= get() then set(options[i][2]) end
            end } }
        end,
    }
end

local function choiceText(options, value)
    for _i, o in ipairs(options) do if o[2] == value then return o[1] end end
end

-- Content -------------------------------------------------------------------

function ReaderMenu:progress()
    -- Right after a rotation the footer still counts the old number of pages.
    return math.min(100, math.floor((self.ui.view.footer:getBookProgress() or 0) * 100 + 0.5))
end

function ReaderMenu:fontName()
    return self:publisherFonts() and _("Publisher fonts") or Fonts.name(self.ui.font.font_face)
end

function ReaderMenu:tiles()
    local ui = self.ui
    local marked = ui.bookmark:isPageBookmarked()
    local tiles = {
        { icon = "list", text = _("Navigation"), sub = self:progress() .. "%", tap = function() self:navigation() end },
    }
    if ui.rolling then
        table.insert(tiles, { icon = "type", text = _("Font"), sub = self:fontName(), tap = function() self:font() end })
        table.insert(tiles, { icon = "device", text = _("Spacing & layout"), tap = function() self:spacing() end })
    else
        table.insert(tiles, { icon = "device", text = _("Page layout"), tap = function() self:moreLayout() end })
    end
    table.insert(tiles, { icon = "settings", text = _("Advanced settings"), tap = function() self:advanced() end })
    table.insert(tiles, { icon = "bookmarks", text = marked and _("Remove bookmark") or _("Add bookmark"), tap = function()
        ui.bookmark:onToggleBookmark()
        self:close()
    end })
    if ui.rolling then
        table.insert(tiles, { icon = "more", text = _("More actions"), tap = function() self:more() end })
    else -- without More actions: its two tiles fill the last places
        for _i, tile in ipairs(self:pageActions()) do table.insert(tiles, tile) end
    end
    return tiles
end

--- Full-screen list of chapters, with the one you are in marked.
function ReaderMenu:chapters()
    local ui = self.ui
    ui.toc:fillToc()
    local toc, current = ui.toc.toc, ui.toc:getTocIndexByPage(ui:getCurrentPage())
    local page
    page = Page:new{ level = {
        title = _("Chapters"), start_at = current,
        right = { { "x", function()
            page:close()
            self:close()
        end } },
        empty = { "empty-list", _("No chapters"), _("This book has no table of contents.") },
        rows = function()
            local rows = {}
            for i, entry in ipairs(toc) do
                rows[i] = {
                    text = entry.title, child = entry.depth and entry.depth > 1 or nil,
                    value = i == current and _("You are here") or nil,
                    tap = function()
                        page:close()
                        self:close()
                        ui.link:addCurrentLocationToStack()
                        if entry.xpointer then
                            ui:handleEvent(Event:new("GotoXPointer", entry.xpointer, entry.xpointer))
                        else
                            ui:handleEvent(Event:new("GotoPage", entry.page))
                        end
                    end,
                }
            end
            return rows
        end,
    } }
    UIManager:show(page, "ui")
end

--- The first words of a bookmarked page.
function ReaderMenu:excerpt(item)
    local ui = self.ui
    if not ui.rolling then return end
    local ok, text = pcall(ui.document.getTextFromXPointer, ui.document, item.page)
    text = ok and text and util.trim(text:gsub("%s+", " ")) or ""
    if #text > 120 then text = util.fixUtf8(text:sub(1, 120), "") end
    return text ~= "" and text or nil
end

--- "8%, 11/11, Chapter title"
function ReaderMenu:place(item)
    local ui = self.ui
    local pageno = ui.rolling and ui.document:getPageFromXPointer(item.page) or item.page
    local percent = math.floor(pageno / ui.document:getPageCount() * 100 + 0.5)
    local page, pages = StatusBar.chapterPage(ui, pageno)
    local text = string.format("%d%%, %d/%d", percent, page, pages)
    local chapter = ui.toc:getTocTitleByPage(pageno)
    return chapter and chapter ~= "" and text .. ", " .. chapter or text
end

function ReaderMenu:renameBookmark(item, page)
    Entry.show{ title = _("Rename bookmark"), input = item.note or self:excerpt(item), on_done = function(name)
        name = util.trim(name)
        item.note = name ~= "" and name or nil
        self.ui:handleEvent(Event:new("AnnotationsModified", { item }))
        page:refresh()
    end }
end

--- Full-screen list of bookmarks, or of clippings.
function ReaderMenu:annotations(clippings)
    local ui = self.ui
    local page
    local function open(item)
        page:close()
        self:close()
        ui.link:addCurrentLocationToStack()
        ui.bookmark:gotoBookmark(item.page, item.pos0)
    end
    local function bookmarkSheet(item, index)
        Picker.show{ title = _("Bookmark"), options = {
            { text = _("Rename"), tap = function() self:renameBookmark(item, page) end },
            { text = _("Delete"), icon = "trash", tap = function()
                Picker.confirm(_("Delete this bookmark?"), nil, _("Delete"), function()
                    ui.bookmark:removeItem(item, index)
                    page:refresh()
                end, "trash")
            end },
        } }
    end
    page = Page:new{
        on_close = function() self:redraw("ui") end,
        level = {
            title = clippings and _("Clippings") or _("Bookmarks"),
            empty = clippings
                and { "empty-list", _("No clippings"), _("Hold a word and drag to keep a passage from this book.") }
                or { "empty-list", _("No bookmarks"), _("Add a bookmark from the menu to find a page again.") },
            rows = function()
                local rows = {}
                for i, item in ipairs(ui.annotation.annotations) do
                    if (item.drawer ~= nil) == clippings then
                        local row = { tap = function() open(item) end }
                        if clippings then
                            local text = util.trim((item.text or ""):gsub("%s+", " "))
                            row.icon = item.note and "note" or "clippings"
                            row.text = item.chapter or _("Clippings")
                            if #text > 240 then text = util.fixUtf8(text:sub(1, 240), "") .. "…" end
                            row.desc = text
                            row.hold = function()
                                Picker.confirm(_("Delete this clipping?"), nil, _("Delete"), function()
                                    ui.highlight:deleteHighlight(i)
                                    page:refresh()
                                end, "trash")
                            end
                        else
                            row.icon = "bookmarks"
                            row.text = item.note or self:excerpt(item) or item.chapter or ui.doc_props.display_title
                            row.desc = self:place(item)
                            row.hold = function() bookmarkSheet(item, i) end
                        end
                        table.insert(rows, row)
                    end
                end
                return rows
            end,
        },
    }
    UIManager:show(page, "ui")
end

function ReaderMenu:countAnnotations(clippings)
    local n = 0
    for _i, item in ipairs(self.ui.annotation.annotations) do
        if (item.drawer ~= nil) == clippings then n = n + 1 end
    end
    return n
end

function ReaderMenu:jumpToPercent(percent)
    self.ui.link:addCurrentLocationToStack()
    self:send(Event:new("GotoPercent", percent))
end

--- Go to %: type the number. In landscape it takes the whole screen: the keypad at the bottom, the number above it.
function ReaderMenu:goToPercent()
    local digits, pressed = "", nil
    local view
    local function release()
        pressed = nil
        if not self.closed and self.stack[#self.stack] == view then self:redraw("ui", self.sheet_region) end
    end
    local function press(key)
        if key == "confirm" then
            if digits == "" then return end
            self:close()
            self:jumpToPercent(tonumber(digits))
            return
        end
        local before = digits
        digits = Rows.typeDigit(digits, key, 100)
        if digits == before then return end
        UIManager:unschedule(release)
        pressed = key ~= "clear" and digits ~= "" and key or nil
        if pressed then UIManager:scheduleIn(0.6, release) end
        self:redraw("ui", self.sheet_region)
    end
    view = {
        title = _("Go to %"), value = function() return self:progress() .. "%" end, whole = true,
        rows = function() return { { kind = "keypad", digits = digits, pressed = pressed, press = press,
            fill = self.w > self.h and self.h - px(Panel.HEADER_H) or nil } } end,
    }
    self:push(view)
end

-- One tap asks the server, then the reader picks which place to keep.
function ReaderMenu:syncProgress()
    local sync = self.ui.kosync
    local function account() Sync.show(sync) end
    self:close()
    sync:compareProgress(function(remote, percentage)
        local here = T(_("This device: %1%"), Math.round(percentage * 100))
        local options = {
            { text = _("Keep this device’s place"), tap = function() sync:onKOSyncPushProgress() end },
            { text = _("Account and sync settings"), tap = account },
        }
        if remote then
            table.insert(options, 1, { text = _("Use the other device’s place"), tap = function()
                self.ui.link:addCurrentLocationToStack()
                sync:syncToProgress(remote.progress)
            end })
            here = T("%1: %2%", remote.device or _("Other device"), Math.round(remote.percentage * 100)) .. "\n" .. here
        end
        Picker.show{ title = remote and _("Sync progress") or _("This book hasn’t been synced yet"), text = here, options = options }
    end)
end

function ReaderMenu:navigation()
    local ui = self.ui
    self:push{ title = _("Navigation"), rows = function()
        local rows = {
            { text = _("Chapters"), value = ui.toc:getTocTitleOfCurrentPage(), tap = function() self:chapters() end },
            { text = _("Go to %"), value = self:progress() .. "%", tap = function()
                self:goToPercent()
            end },
        }
        for _i, list in ipairs({ { _("Bookmarks"), false }, { _("Clippings"), true } }) do
            local n = self:countAnnotations(list[2])
            if n > 0 then
                table.insert(rows, { text = list[1], value = tostring(n), tap = function() self:annotations(list[2]) end })
            end
        end
        if ui.kosync and ui.kosync:isSignedIn() then
            table.insert(rows, { kind = "button", icon = "refresh", text = _("Sync progress"), tap = function()
                self:syncProgress()
            end })
        end
        return rows
    end }
end

local WEIGHTS = { { "0", 0 }, { "+1", 0.5 }, { "+2", 1 }, { "+3", 1.5 } }

-- The chosen font shows in every book, unless the book's own fonts are asked for.
local OWN_FONT = { { "", "font_family_all_inherit" } }

function ReaderMenu:publisherFonts()
    return self:config("embedded_css") == 1 and self:tweak(OWN_FONT) == ""
end

function ReaderMenu:setPublisherFonts(on)
    if on and self:config("embedded_fonts") ~= 1 then
        self:set("embedded_fonts", 1, "ToggleEmbeddedFonts", true)
    end
    self:setTweak(OWN_FONT, on and "" or OWN_FONT[1][2])
end

-- A style tweak, like the layout choices below.
local LETTERS = { { "-2", "letter_spacing_-2" }, { "-1", "letter_spacing_-1" }, { "0", "" },
                  { "+1", "letter_spacing_1" }, { "+2", "letter_spacing_2" } }
-- Word spacing is shown as -2 to +4, each step worth a quarter of a normal space.
local WORD_STEP = 25
local function wordLevel(percent)
    local step = Math.round((percent - 100) / WORD_STEP)
    return step > 0 and "+" .. step or tostring(step)
end
local WORD_SPACINGS = {}
for i = 1, 7 do WORD_SPACINGS[i] = { wordLevel(25 + 25 * i), 25 + 25 * i } end

function ReaderMenu:font()
    local ui = self.ui
    local function fontSize() return FontSize.label(FontSize.points(self:config("font_size"))) end
    local function wordSpacing() return wordLevel(self:config("word_spacing")[1]) end
    local function letterSpacing() return choiceText(LETTERS, self:tweak(LETTERS)) end
    self:push{ title = _("Font"), live = true, rows = function()
        local weight = self:config("font_base_weight") or 0
        return {
            { text = _("Font family"), value = self:fontName(), tap = function()
                local options = {}
                for _i, face in ipairs(Fonts.list()) do
                    table.insert(options, Fonts.option(face))
                end
                self:pushChoice(_("Font family"), options,
                    function() return not self:publisherFonts() and ui.font.font_face or nil end,
                    function(face)
                        if self:publisherFonts() then self:setPublisherFonts(false) end
                        self:send(Event:new("SetFont", face))
                    end)
            end },
            { text = _("Font size"), value = fontSize(), tap = function()
                local steps = FontSize.steps()
                self:pushSlider(_("Font size"), {
                    min = 1, max = #steps, step = 1, value = fontSize,
                    format = function(i) return FontSize.label(steps[i]) end,
                    get = function() return FontSize.nearest(steps, FontSize.points(self:config("font_size"))) end,
                    set = function(i) self:set("font_size", FontSize.fromPoints(steps[i]), "SetFontSize") end,
                })
            end },
            { text = _("Font weight"), value = choiceText(WEIGHTS, weight) or tostring(weight), tap = function()
                self:pushSegments(_("Font weight"), WEIGHTS, function() return self:config("font_base_weight") or 0 end,
                    function(v) self:set("font_base_weight", v, "SetFontBaseWeight") end)
            end },
            { text = _("Word spacing"), value = wordSpacing(), tap = function()
                self:pushSegments(_("Word spacing"), WORD_SPACINGS, function() return self:config("word_spacing")[1] end,
                    function(v)
                        local now = self:config("word_spacing")
                        self:set("word_spacing", { v, math.min(now[2], v) }, "SetWordSpacing")
                    end, { value = wordSpacing })
            end },
            { text = _("Letter spacing"), value = letterSpacing(), tap = function()
                self:pushSegments(_("Letter spacing"), LETTERS, function() return self:tweak(LETTERS) end,
                    function(id) self:setTweak(LETTERS, id) end, { value = letterSpacing })
            end },
            { text = _("Focus reading"), toggle = self:config("focus_reading") == 1,
                desc = _("Shows the first part of each word in bold to guide your eyes."), tap = function()
                    self:set("focus_reading", self:config("focus_reading") == 1 and 0 or 1, "SetFocusReading")
                end },
        }
    end }
end

-- Layout choices KOReader keeps as style tweaks: one of each set at a time.
local ALIGN = { { _("Justify"), "text_align_most_justify" }, { _("Left"), "text_align_most_left" },
                { _("Center"), "text_align_most_center" }, { _("Right"), "text_align_most_right" }, { _("Book’s style"), "" } }
-- Every tweak a choice here takes the place of, with those from before these choices.
local INDENT_ALL = { { "", "paragraph_no_indent" }, { "", "paragraph_indent" }, { "", "paragraph_indent_1" },
                     { "", "paragraph_indent_2" }, { "", "paragraph_indent_3" }, { "", "paragraph_indent_4" },
                     { "", "paragraph_indent_5" } }
-- Screen margin is shown as 1 to 8, each worth this much of KOReader's.
local MARGIN_STEP = 5
local function marginLevel(margin) return math.min(math.max(Math.round(margin / MARGIN_STEP), 1), 8) end
local PARAGRAPH_ALL = { { "", "paragraph_no_whitespace" }, { "", "paragraph_whitespace" }, { "", "paragraph_whitespace_half" } }
local LINE_HEIGHTS = {}
for i, more in ipairs({ 0, 10, 20, 30, 45, 60, 75 }) do LINE_HEIGHTS[i] = { tostring(i), 100 + more } end -- shown as 1 to 7

function ReaderMenu:tweak(options)
    local tweaks = self.ui.styletweak
    for _i, o in ipairs(options) do
        if o[2] ~= "" and tweaks.enabled and tweaks:isTweakEnabled(o[2]) then return o[2] end
    end
    return ""
end

function ReaderMenu:setTweak(options, id)
    local tweaks = self.ui.styletweak
    for _i, o in ipairs(options) do
        if o[2] ~= "" then
            if o[2] == id then
                tweaks.doc_tweaks[o[2]] = true
            elseif tweaks.global_tweaks[o[2]] then
                tweaks.doc_tweaks[o[2]] = false -- off for this book, where it is on for all books
            else
                tweaks.doc_tweaks[o[2]] = nil
            end
        end
    end
    tweaks.enabled = true
    tweaks:updateCssText(true)
    self:redraw("ui")
end

function ReaderMenu:spacing()
    local ui = self.ui
    local rotations = {
        { { icon = "orientation-portrait" }, Screen.DEVICE_ROTATED_UPRIGHT, _("Portrait") },
        { { icon = "orientation-landscape" }, Screen.DEVICE_ROTATED_CLOCKWISE, _("Landscape CW") },
        { { icon = "orientation-portrait-inverted" }, Screen.DEVICE_ROTATED_UPSIDE_DOWN, _("Portrait 180°") },
        { { icon = "orientation-landscape-inverted" }, Screen.DEVICE_ROTATED_COUNTER_CLOCKWISE, _("Landscape CCW") },
    }
    local function rotation()
        for _i, o in ipairs(rotations) do if o[2] == Screen:getRotationMode() then return o[3] end end
    end
    local function lineHeight()
        local now, level, away = self:config("line_spacing"), nil, nil
        for i, o in ipairs(LINE_HEIGHTS) do -- a height set before, in between these, counts as the nearest
            local off = math.abs(o[2] - now)
            if not away or off < away then level, away = i, off end
        end
        return tostring(level)
    end
    self:push{ title = _("Spacing & layout"), live = true, rows = function()
        local margins = self:config("h_page_margins")
        local indent, paragraphs = self:tweak(INDENT_ALL), self:tweak(PARAGRAPH_ALL)
        local indented = indent ~= "paragraph_no_indent" -- untouched, a book indents its paragraphs by itself
        local spaced = paragraphs == "paragraph_whitespace" or paragraphs == "paragraph_whitespace_half"
        return {
            { text = _("Reading orientation"), value = rotation(), tap = function()
                self:pushSegments(_("Reading orientation"), rotations, function() return Screen:getRotationMode() end,
                    function(mode)
                        self:send(Event:new("SetRotationMode", mode))
                        self:onSetDimensions() -- the event only goes to the book
                    end, { caption = rotation })
            end },
            { text = _("Line height"), value = lineHeight(), tap = function()
                self:pushSegments(_("Line height"), LINE_HEIGHTS, function() return self:config("line_spacing") end,
                    function(v) self:set("line_spacing", v, "SetLineSpace") end, { value = lineHeight })
            end },
            { text = _("Extra paragraph spacing"), toggle = spaced, tap = function()
                self:setTweak(PARAGRAPH_ALL, spaced and "" or "paragraph_whitespace_half")
            end },
            { text = _("Paragraph indentation"), toggle = indented, tap = function()
                self:setTweak(INDENT_ALL, indented and "paragraph_no_indent" or "paragraph_indent_5")
            end },
            { text = _("Alignment"), value = choiceText(ALIGN, self:tweak(ALIGN)), tap = function()
                self:pushChoice(_("Text alignment"), ALIGN, function() return self:tweak(ALIGN) end,
                    function(id) self:setTweak(ALIGN, id) end)
            end },
            { text = _("Screen margin"), value = tostring(marginLevel(margins[1])), tap = function()
                self:pushSlider(_("Screen margin"), {
                    min = 1, max = 8, step = 1, format = tostring,
                    get = function() return marginLevel(self:config("h_page_margins")[1]) end,
                    set = function(v)
                        v = v * MARGIN_STEP
                        self:send(
                            Event:new("ConfigChange", "h_page_margins", { v, v }),
                            Event:new("ConfigChange", "t_page_margin", v),
                            Event:new("ConfigChange", "b_page_margin", v),
                            Event:new("SetPageHorizMargins", { v, v }),
                            Event:new("SetPageTopAndBottomMargin", { v, v }))
                    end,
                })
            end },
            { text = _("Hyphenation"), toggle = ui.typography.hyphenation and true or false, tap = function()
                ui.typography.hyphenation = not ui.typography.hyphenation
                ui.document:setTextHyphenation(ui.typography.hyphenation)
                self:send(Event:new("UpdatePos"))
            end },
        }
    end }
end

function ReaderMenu:tabs()
    local menu = self.ui.menu
    if not menu.tab_item_table then menu:setUpdateItemTable() end
    return menu.tab_item_table
end

local RATES = { { _("Off"), 0 }, { "1", 1 }, { "3", 3 }, { "6", 6 }, { "12", 12 } }

function ReaderMenu:pageTurningRows()
    local auto = self.ui.autoturn
    local function gesture(text, rel)
        return { text = text, value = choiceText(PageTurning.GESTURES, PageTurning.gesture(rel)), tap = function()
            self:pushChoice(text, PageTurning.GESTURES, function() return PageTurning.gesture(rel) end, function(v)
                PageTurning.setGesture(rel, v)
                self:redraw("ui")
            end, { still = true })
        end }
    end
    local rows = {
        { text = _("Tap targets"), value = TapTargets.current().text, tap = function()
            TapTargets.show(function()
                self.ui.view:setupTouchZones()
                self.ui.menu:initGesListener()
            end)
        end },
        gesture(_("Next page"), 1),
        gesture(_("Previous page"), -1),
    }
    if auto and auto.setRate then
        table.insert(rows, { text = _("Auto page turn"), value = choiceText(RATES, auto:getRate()) or tostring(auto:getRate()),
            tap = function()
                self:pushSegments(_("Auto page turn"), RATES, function() return auto:getRate() end, function(rate)
                    auto:setRate(rate)
                    self:redraw("ui")
                end, { still = true, caption = function() return _("Pages per minute") end })
            end })
    end
    return rows
end

function ReaderMenu:pageTurning()
    self:push{ title = _("Page turning"), rows = function() return self:pageTurningRows() end }
end

--- KOReader's own layout panel, for PDFs and other books with fixed pages.
function ReaderMenu:moreLayout()
    self:close()
    self.ui.config:onShowConfigMenu()
end

function ReaderMenu:advanced()
    local rolling = self.ui.rolling
    self:push{ title = _("Advanced settings"), live = true, rows = function()
        local rows = {
            { text = _("Status bar"), value = _("Customize"), tap = function() self:statusBar() end },
            { text = _("Page turning"), value = T(_("%1 options"), #self:pageTurningRows()), tap = function() self:pageTurning() end },
        }
        if SideSwipe.available() then
            local on = SideSwipe.enabled()
            table.insert(rows, { text = _("Side swipes"), toggle = on,
                desc = Device:hasNaturalLight()
                    and _("Swipe up/down on the left side for brightness, right side for warmth.")
                    or _("Swipe up/down on the left side for brightness."), tap = function()
                SideSwipe.setEnabled(not on)
                self:redraw("ui")
            end })
        end
        if rolling then
            local css = self:config("embedded_css") == 1
            table.insert(rows, { text = _("Embedded style"), toggle = css,
                desc = _("Use the book’s own styles, like alignment, spacing and indents."), tap = function()
                self:set("embedded_css", css and 0 or 1, "ToggleEmbeddedStyleSheet", not css)
            end })
            if css then -- without the book's styles there is nothing to ask its fonts for
                local fonts = self:publisherFonts()
                table.insert(rows, { text = _("Publisher fonts"), child = true, toggle = fonts, tap = function()
                    self:setPublisherFonts(not fonts)
                end })
            end
        end
        table.insert(rows, { text = _("Dictionary"), tap = function()
            self:dictionary()
        end })
        return rows
    end }
end

--- Which dictionary words are looked up in.
function ReaderMenu:dictionary()
    local dictionary = self.ui.dictionary
    self:push{ title = _("Dictionary"), rows = function()
        local list, any = dictionary:kaftDictionaries(), false
        local rows = {}
        for _i, dict in ipairs(list) do
            any = any or dict.on
            table.insert(rows, { text = dict.name, radio = dict.on, tap = function()
                dictionary:kaftUse(dict.file)
                self:redraw("ui")
            end })
        end
        table.insert(rows, 1, { text = _("None"), radio = not any, tap = function()
            dictionary:kaftUse(nil)
            self:redraw("ui")
        end })
        local save = not dictionary.disable_lookup_history
        table.insert(rows, { text = _("Save vocabulary lookups"), toggle = save, tap = function()
            dictionary.disable_lookup_history = save
            G_reader_settings:saveSetting("disable_lookup_history", save)
            self:redraw("ui")
        end })
        table.insert(rows, { text = _("Download dictionaries"), tap = function()
            UIManager:show(Page:new{
                level = Menus.level(_("Download dictionaries"), dictionary:_genDownloadDictionariesMenu(), function() self:close() end),
                on_close = function() self:redraw("ui") end,
            }, "ui")
        end })
        return rows
    end }
end

function ReaderMenu:statusBar()
    local function changed()
        local ui = self.ui
        G_reader_settings:flush()
        -- The text area follows the bar's height.
        if ui.rolling then
            ui:handleEvent(Event:new("SetPageBottomMargin", self:config("b_page_margin")))
        else
            ui:handleEvent(Event:new("ReZoom"))
        end
        self:redraw("ui")
    end
    local titles = { { _("Book"), "book" }, { _("Chapter"), "chapter" },
        { _("Book + chapter"), "both" }, { _("Hide"), "off" } }
    local bars = { { _("Hide"), "off" }, { _("Chapter"), "chapter" }, { _("Book"), "book" } }
    local units = { { _("Pages"), "pages" }, { _("Percentage"), "percent" } }
    local clocks = { { _("Left"), "left" }, { _("Right"), "right" }, { _("Hide"), "off" } }
    local sizes = { { _("Thin"), 4 }, { _("Medium"), 6 }, { _("Thick"), 8 } }
    local function barSummary(s)
        if s.bar == "off" then return choiceText(bars, s.bar) end
        local parts = { choiceText(bars, s.bar) }
        if s.bar == "book" and s.marks then table.insert(parts, _("chapter markers")) end
        table.insert(parts, choiceText(sizes, s.thickness):lower())
        return table.concat(parts, ", ")
    end
    local function progressSummary(s)
        local text = choiceText(bars, s.pages)
        return s.pages == "off" and text or text .. ", " .. choiceText(units, s.unit):lower()
    end
    local progress = { title = _("Book progress"), live = true, full = true, rows = function()
        local s = StatusBar.settings()
        local labels, current = {}, nil
        for i, o in ipairs(units) do
            labels[i] = o[1]
            if o[2] == s.unit then current = i end
        end
        local rows = { { kind = "segments", line = true, labels = labels, current = current, set = function(i)
            if units[i][2] == s.unit then return end
            s.unit = units[i][2]
            changed()
        end } }
        for _i, o in ipairs(bars) do
            local estimated = o[2] == "book" and s.unit == "pages" and self.ui.rolling
            table.insert(rows, { text = o[1], radio = o[2] == s.pages, tap = function()
                if o[2] == s.pages then return end
                s.pages = o[2]
                changed()
            end, desc = estimated and _("These numbers might be estimated.") or nil })
        end
        return rows
    end }
    local bar = { title = _("Progress bar"), live = true, full = true, rows = function()
        local s = StatusBar.settings()
        local rows = {}
        for _i, o in ipairs(bars) do
            table.insert(rows, { text = o[1], radio = o[2] == s.bar, tap = function()
                s.bar = o[2]
                changed()
            end })
            if o[2] == "book" and s.bar == "book" then
                table.insert(rows, { text = _("Chapter markers"), child = true, toggle = s.marks, tap = function()
                    s.marks = not s.marks
                    changed()
                end })
            end
        end
        if s.bar ~= "off" then
            local labels, current = {}, nil
            for i, o in ipairs(sizes) do
                labels[i] = o[1]
                if o[2] == s.thickness then current = i end
            end
            table.insert(rows, { kind = "segments", labels = labels, current = current, set = function(i)
                s.thickness = sizes[i][2]
                changed()
            end })
        end
        return rows
    end }
    self:push{ title = _("Status bar"), live = true, full = true, rows = function()
        local s = StatusBar.settings()
        local function toggle(text, key)
            return { text = text, toggle = s[key], tap = function()
                s[key] = not s[key]
                changed()
            end }
        end
        local function choice(text, key, options)
            return { text = text, value = choiceText(options, s[key]), tap = function()
                self:pushChoice(text, options, function() return s[key] end, function(v)
                    s[key] = v
                    changed()
                end, { full = true })
            end }
        end
        return {
            { text = _("Book progress"), value = progressSummary(s), tap = function() self:push(progress) end },
            { text = _("Progress bar"), value = barSummary(s), tap = function() self:push(bar) end },
            choice(_("Title"), "title", titles), toggle(_("Battery"), "battery"), choice(_("Clock"), "clock", clocks),
        }
    end }
end

--- Saves the page as a picture, without the menu over it.
function ReaderMenu:screenshot()
    local ui = self.ui
    self:close()
    UIManager:forceRePaint()
    local name = os.date("Screenshot_%Y-%m-%d_%H%M%S.png")
    local saved = Screen:shot(ui.screenshot:getScreenshotDir() .. "/" .. name)
    Notification:notify(saved and _("Screenshot saved") or _("Couldn’t save the screenshot"), Notification.SOURCE_ALWAYS_SHOW)
end

function ReaderMenu:pageText()
    local ui = self.ui
    if ui.rolling then
        local found = ui.document:getTextFromPositions({ x = 0, y = 0 }, { x = self.w, y = self.h }, true)
        return found and found.text
    end
    if not ui.document.getPageTextBoxes then return end -- a picture
    local words = {}
    for _i, line in ipairs(ui.document:getPageTextBoxes(ui:getCurrentPage()) or {}) do
        for _j, box in ipairs(line) do table.insert(words, box.word) end
    end
    return table.concat(words, " ")
end

--- The actions for the page of any kind of book.
function ReaderMenu:pageActions()
    return {
        { icon = "screenshot", text = _("Take screenshot"), tap = function() self:screenshot() end },
        { icon = "qr-code", text = _("Page as QR"), tap = function() PageQR.show(self:pageText()) end },
    }
end

function ReaderMenu:more()
    local ui = self.ui
    self:push{ title = _("More actions"), rows = function()
        local tiles = self:pageActions()
        -- Lays the book out again from scratch; your place, bookmarks and settings stay.
        table.insert(tiles, { icon = "clear-cache", text = _("Clear cache"), tap = function()
            self:close()
            ui.document:invalidateCacheFile()
            ui:reloadDocument(nil, true)
        end })
        local cols = self.w > self.h and #tiles or 3
        return { { kind = "tiles", tiles = tiles, cols = cols,
            h = self:tileHeight(tiles, math.floor((self.w - px(32) - (cols - 1) * px(8)) / cols)) } }
    end }
end

function ReaderMenu:onCloseWidget()
    if self.ui.menu.kaft_menu == self then self.ui.menu.kaft_menu = nil end
end

function ReaderMenu.show(ui)
    if ui.menu.kaft_menu then return end
    ui.menu.kaft_menu = ReaderMenu:new{ ui = ui }
    UIManager:show(ui.menu.kaft_menu, "ui")
end

return ReaderMenu
