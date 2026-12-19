--[[--
Kaft's reader menu: six tiles over the page, and a sheet behind each of them.

Sheets that change how the page looks leave the page visible; the others dim it.
The status bar's sheets fill the screen down to the status bar itself, which shows each change.
]]

local BookSheet = require("ui/kaft/booksheet")
local ControlPanel = require("ui/kaft/controlpanel")
local Device = require("device")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local Kit = require("ui/kaft/kit")
local Menus = require("ui/kaft/menus")
local Notification = require("ui/widget/notification")
local Page = require("ui/kaft/page")
local Panel = require("ui/kaft/panel")
local Picker = require("ui/kaft/picker")
local Rows = require("ui/kaft/rows")
local StatusBar = require("ui/kaft/statusbar")
local UIManager = require("ui/uimanager")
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

function ReaderMenu:onSwiped(direction)
    local view = self.stack[#self.stack]
    local page = view and view.page
    if view and view.full and direction == "east" then
        self:back()
        return
    end
    if view and view.pages > 1 and direction == "north" then page = math.min(page + 1, view.pages)
    elseif view and view.pages > 1 and direction == "south" and page > 1 then page = page - 1
    elseif direction == "south" and not (view and view.full) then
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
    if view and view.full then
        self:drawFull(bb, view)
        return
    end
    if not (view and view.live) then
        local ui = self.ui
        bb:darkenRect(0, 0, self.w, self.h, 0.3)
        bb:paintRect(0, 0, self.w, px(Panel.HEADER_H), Kit.PAPER)
        self:hit(0, 0, self.w, px(Panel.HEADER_H), function() end)
        self:drawStatusRow(bb)
        self:drawHeader(bb, {
            title = ui.doc_props.display_title,
            center = true,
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
    local pad, gap = px(16), px(8)
    local cols = self.w > self.h and #tiles or 3
    local lines = math.ceil(#tiles / cols)
    local tw = math.floor((self.w - 2 * pad - (cols - 1) * gap) / cols)
    local th = math.min(tw, px(98))
    local h = 2 * pad + lines * (th + gap) - gap
    local top = self.h - h
    bb:paintRect(0, top, self.w, h, Kit.PAPER)
    self:hit(0, top, self.w, h, function() end)
    for i, tile in ipairs(tiles) do
        self:drawTile(bb, pad + ((i - 1) % cols) * (tw + gap), top + pad + math.floor((i - 1) / cols) * (th + gap),
            tw, th, tile)
    end
end

--- Splits the rows over pages no taller than limit; returns them with the pager's height.
function ReaderMenu:paginate(view, rows, limit)
    local pages = Rows.paginate(rows, self.w, limit)
    local pager = #pages > 1 and px(56) or 0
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
        y = y + Rows.draw(self, bb, rows[i], y, { divider = view.full or i < span[2] or pager > 0 })
    end
    if pager > 0 then
        self:drawPager(bb, bottom - px(48), view.page, #pages, function(p)
            view.page = p
            self:redraw("ui")
        end)
    end
end

function ReaderMenu:drawFull(bb, view)
    local footer = self.ui.view.footer
    local bottom = self.h - (self.ui.view.footer_visible and footer:getHeight() or 0)
    local rows, top = view.rows(), px(Panel.HEADER_H)
    local pages, pager = self:paginate(view, rows, bottom - top)
    bb:paintRect(0, 0, self.w, bottom, Kit.PAPER)
    self:hit(0, 0, self.w, self.h, function() end)
    self:drawStatusRow(bb)
    self:drawHeader(bb, { title = view.title, left = { "chevron-left", function() self:back() end } })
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
function ReaderMenu:pushSlider(title, opts)
    self:push{
        title = title, live = true,
        value = function() return opts.format(opts.get()) end,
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

--- A sheet with one choice out of a few. options: { text, value }
function ReaderMenu:pushChoice(title, options, get, set, full)
    local start
    for i, o in ipairs(options) do if o[2] == get() then start = i end end
    self:push{
        title = title, live = true, full = full, start_at = start,
        rows = function()
            local rows = {}
            for i, o in ipairs(options) do
                rows[i] = { text = o[1], radio = o[2] == get(), tap = function()
                    if o[2] ~= get() then set(o[2]) end
                end }
            end
            return rows
        end,
    }
end

--- The same for a few short choices: one bar, split up.
function ReaderMenu:pushSegments(title, options, get, set)
    self:push{
        title = title, live = true,
        rows = function()
            local labels, current = {}, nil
            for i, o in ipairs(options) do
                labels[i] = o[1]
                if o[2] == get() then current = i end
            end
            return { { kind = "segments", labels = labels, current = current, set = function(i)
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
    return math.floor((self.ui.view.footer:getBookProgress() or 0) * 100 + 0.5)
end

function ReaderMenu:fontName()
    return self:publisherFonts() and _("Publisher fonts") or self.ui.font.font_face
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
        table.insert(tiles, { icon = "search", text = _("Search in book"), tap = function() self:search() end })
        table.insert(tiles, { icon = "device", text = _("Page layout"), tap = function() self:moreLayout() end })
    end
    table.insert(tiles, { icon = "settings", text = _("Advanced settings"), tap = function() self:advanced() end })
    table.insert(tiles, { icon = "bookmarks", text = marked and _("Remove bookmark") or _("Add bookmark"), tap = function()
        ui.bookmark:onToggleBookmark()
        self:close()
    end })
    table.insert(tiles, { icon = "more", text = _("More actions"), tap = function() self:more() end })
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
                    value = i == current and _("You are here") or tostring(entry.page),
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

--- Full-screen list of bookmarks, or of highlights and notes.
function ReaderMenu:annotations(clippings)
    local ui = self.ui
    local page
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
                        local text = clippings and item.text or item.chapter
                        if not text or text == "" then text = item.text or ui.doc_props.display_title end
                        table.insert(rows, {
                            text = text:gsub("%s+", " "),
                            value = ui.bookmark:getBookmarkPageString(item.page),
                            desc = clippings and (item.note or item.chapter) or item.datetime,
                            tap = function()
                                page:close()
                                self:close()
                                ui.link:addCurrentLocationToStack()
                                ui.bookmark:gotoBookmark(item.page, item.pos0)
                            end,
                            hold = function()
                                Picker.show{ title = clippings and _("Clipping") or _("Bookmark"), options = {
                                    { text = _("Delete"), icon = "trash", tap = function()
                                        Picker.confirm(clippings and _("Delete this clipping?") or _("Delete this bookmark?"),
                                            nil, _("Delete"), function()
                                                ui.bookmark:removeItemByIndex(i)
                                                page:refresh()
                                            end, "trash")
                                    end },
                                } }
                            end,
                        })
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
    return tostring(n)
end

function ReaderMenu:jumpToPercent(percent)
    self.ui.link:addCurrentLocationToStack()
    self:send(Event:new("GotoPercent", percent))
end

--- Go to %: type the number. The keypad is too tall for landscape, which has a slider instead.
function ReaderMenu:goToPercent()
    if self.w > self.h then
        self:pushSlider(_("Go to %"), {
            min = 0, max = 100, step = 1, get = function() return self:progress() end,
            format = function(v) return v .. "%" end,
            set = function(v) self:jumpToPercent(v) end,
        })
        return
    end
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
        if key == "clear" then
            digits = ""
        elseif key == "delete" then
            digits = digits:sub(1, -2)
        else
            local typed = digits == "0" and key or digits .. key
            if tonumber(typed) <= 100 then digits = typed end
        end
        if digits == before then return end
        UIManager:unschedule(release)
        pressed = key ~= "clear" and digits ~= "" and key or nil
        if pressed then UIManager:scheduleIn(0.6, release) end
        self:redraw("ui", self.sheet_region)
    end
    view = {
        title = _("Go to %"), value = function() return self:progress() .. "%" end,
        rows = function() return { { kind = "keypad", digits = digits, pressed = pressed, press = press } } end,
    }
    self:push(view)
end

function ReaderMenu:navigation()
    local ui = self.ui
    self:push{ title = _("Navigation"), rows = function()
        local rows = {
            { text = _("Chapters"), value = ui.toc:getTocTitleOfCurrentPage(), tap = function() self:chapters() end },
            { text = _("Go to %"), value = self:progress() .. "%", tap = function()
                self:goToPercent()
            end },
            { text = _("Bookmarks"), value = self:countAnnotations(false), tap = function() self:annotations(false) end },
            { text = _("Clippings"), value = self:countAnnotations(true), tap = function() self:annotations(true) end },
        }
        if ui.kosync then
            table.insert(rows, { kind = "button", text = _("Sync progress"), tap = function()
                Picker.show{ title = _("Sync progress"), options = {
                    { text = _("Get progress from another device"), tap = function()
                        self:close()
                        ui.kosync:onKOSyncPullProgress()
                    end },
                    { text = _("Send progress from this device"), tap = function()
                        self:close()
                        ui.kosync:onKOSyncPushProgress()
                    end },
                } }
            end })
        end
        return rows
    end }
end

local WEIGHTS = { { _("Light"), -1 }, { _("Normal"), 0 }, { _("Medium"), 0.5 }, { _("Semi-bold"), 1 }, { _("Bold"), 1.5 } }
local CONTRAST = { { _("Normal"), 15 }, { _("Higher"), 25 }, { _("High"), 36 }, { _("Highest"), 56 } }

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

local function points(v) return v .. "pt" end

function ReaderMenu:font()
    local ui = self.ui
    self:push{ title = _("Font"), live = true, rows = function()
        local weight = self:config("font_base_weight") or 0
        return {
            { text = _("Font family"), value = self:fontName(), tap = function()
                local options = {}
                for _i, face in ipairs(require("document/credocument"):engineInit().getFontFaces()) do
                    table.insert(options, { face, face })
                end
                self:pushChoice(_("Font family"), options,
                    function() return not self:publisherFonts() and ui.font.font_face or nil end,
                    function(face)
                        if self:publisherFonts() then self:setPublisherFonts(false) end
                        self:send(Event:new("SetFont", face))
                    end)
            end },
            { text = _("Font size"), value = points(self:config("font_size")), tap = function()
                self:pushSlider(_("Font size"), {
                    min = 12, max = 60, step = 1, format = points,
                    get = function() return self:config("font_size") end,
                    set = function(v) self:set("font_size", v, "SetFontSize") end,
                })
            end },
            { text = _("Font weight"), value = choiceText(WEIGHTS, weight) or tostring(weight), tap = function()
                self:pushSegments(_("Font weight"), WEIGHTS, function() return self:config("font_base_weight") or 0 end,
                    function(v) self:set("font_base_weight", v, "SetFontBaseWeight") end)
            end },
            { text = _("Contrast"), value = choiceText(CONTRAST, self:config("font_gamma")) or tostring(self:config("font_gamma")),
              tap = function()
                self:pushChoice(_("Contrast"), CONTRAST, function() return self:config("font_gamma") end,
                    function(v) self:set("font_gamma", v, "SetFontGamma") end)
            end },
        }
    end }
end

-- Layout choices KOReader keeps as style tweaks: one of each set at a time.
local ALIGN = { { _("Book's style"), "" }, { _("Left"), "text_align_most_left" }, { _("Justified"), "text_align_most_justify" },
                { _("Right"), "text_align_most_right" } }
local PARAGRAPH = { { _("Book's style"), "" }, { _("None"), "paragraph_no_whitespace" },
                    { _("Half a line"), "paragraph_whitespace_half" }, { _("Full line"), "paragraph_whitespace" } }
local INDENT = { { _("Book's style"), "" }, { _("None"), "paragraph_no_indent" }, { _("Indent"), "paragraph_indent" } }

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
    local function percent(v) return v .. "%" end
    local function tweakRow(text, options)
        return { text = text, value = choiceText(options, self:tweak(options)), tap = function()
            self:pushChoice(text, options, function() return self:tweak(options) end,
                function(id) self:setTweak(options, id) end)
        end }
    end
    local rotations = {
        { _("Portrait"), Screen.DEVICE_ROTATED_UPRIGHT }, { _("Landscape"), Screen.DEVICE_ROTATED_CLOCKWISE },
        { _("Portrait, upside down"), Screen.DEVICE_ROTATED_UPSIDE_DOWN },
        { _("Landscape, other way"), Screen.DEVICE_ROTATED_COUNTER_CLOCKWISE },
    }
    self:push{ title = _("Spacing & layout"), live = true, rows = function()
        local margins = self:config("h_page_margins")
        local words = self:config("word_spacing")
        return {
            { text = _("Orientation"), value = choiceText(rotations, Screen:getRotationMode()), tap = function()
                self:pushChoice(_("Orientation"), rotations, function() return Screen:getRotationMode() end,
                    function(mode) self:send(Event:new("SetRotationMode", mode)) end)
            end },
            { text = _("Line height"), value = percent(self:config("line_spacing")), tap = function()
                self:pushSlider(_("Line height"), {
                    min = 70, max = 200, step = 5, format = percent,
                    get = function() return self:config("line_spacing") end,
                    set = function(v) self:set("line_spacing", v, "SetLineSpace") end,
                })
            end },
            { text = _("Word spacing"), value = percent(words[1]), tap = function()
                self:pushSlider(_("Word spacing"), {
                    min = 50, max = 200, step = 5, format = percent,
                    get = function() return self:config("word_spacing")[1] end,
                    set = function(v)
                        local now = self:config("word_spacing")
                        self:set("word_spacing", { v, math.min(now[2], v) }, "SetWordSpacing")
                    end,
                })
            end },
            tweakRow(_("Extra paragraph spacing"), PARAGRAPH),
            tweakRow(_("Paragraph indentation"), INDENT),
            tweakRow(_("Text alignment"), ALIGN),
            { text = _("Screen margin"), value = tostring(margins[1]), tap = function()
                self:pushSlider(_("Screen margin"), {
                    min = 0, max = 100, step = 5, format = tostring,
                    get = function() return self:config("h_page_margins")[1] end,
                    set = function(v)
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

function ReaderMenu:showItems(title, ids)
    UIManager:show(Page:new{ level = Menus.level(title, Menus.pick(self:tabs(), ids), function() self:close() end) }, "ui")
end

--- KOReader's own layout panel, for what the sheets above leave out.
function ReaderMenu:moreLayout()
    self:close()
    self.ui.config:onShowConfigMenu()
end

function ReaderMenu:advanced()
    local rolling = self.ui.rolling
    self:push{ title = _("Advanced settings"), live = true, rows = function()
        local rows = {
            { text = _("Status bar"), value = _("Customize"), tap = function() self:statusBar() end },
            { text = _("Page turning"), tap = function()
                self:showItems(_("Page turning"), { "page_turns/*", "scrolling", "page_overlap" })
            end },
        }
        if rolling then
            local css = self:config("embedded_css") == 1
            table.insert(rows, { text = _("Embedded style"), toggle = css, tap = function()
                self:set("embedded_css", css and 0 or 1, "ToggleEmbeddedStyleSheet", not css)
            end })
            local fonts = self:publisherFonts()
            table.insert(rows, { text = _("Publisher fonts"), child = true, toggle = fonts, disabled = not css, tap = function()
                self:setPublisherFonts(not fonts)
            end })
        end
        table.insert(rows, { text = _("Dictionary"), tap = function()
            self:showItems(_("Dictionary"), { "dictionary_settings/*" })
        end })
        table.insert(rows, { text = _("Highlights"), tap = function()
            self:showItems(_("Highlights"), { "highlight_options/*", "long_press" })
        end })
        if rolling then
            table.insert(rows, { text = _("More layout options"), tap = function() self:moreLayout() end })
        end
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
    local titles = { { _("Off"), "off" }, { _("Book"), "book" }, { _("Chapter"), "chapter" } }
    local sizes = { { _("Thin"), 4 }, { _("Medium"), 6 }, { _("Thick"), 8 } }
    local function barSummary(s)
        if s.bar == "off" then return choiceText(titles, s.bar) end
        local parts = { choiceText(titles, s.bar) }
        if s.bar == "book" and s.marks then table.insert(parts, _("chapter markers")) end
        table.insert(parts, choiceText(sizes, s.thickness):lower())
        return table.concat(parts, ", ")
    end
    local bar = { title = _("Progress bar"), live = true, full = true, rows = function()
        local s = StatusBar.settings()
        local rows = {}
        for _i, o in ipairs(titles) do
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
                end, true)
            end }
        end
        return {
            toggle(_("Battery"), "battery"), toggle(_("Clock"), "clock"), choice(_("Title"), "title", titles),
            toggle(_("Page numbers"), "pages"), toggle(_("Book progress in %"), "percent"),
            { text = _("Progress bar"), value = barSummary(s), tap = function() self:push(bar) end },
        }
    end }
end

function ReaderMenu:search()
    self:close()
    self.ui.search:onShowFulltextSearchInput()
end

function ReaderMenu:more()
    local ui = self.ui
    self:push{ title = _("More actions"), rows = function()
        local tiles = { { icon = "screenshot", text = _("Take screenshot"), tap = function()
            self:close()
            UIManager:tickAfterNext(function() ui.screenshot:onScreenshot() end)
        end } }
        local rows = { { kind = "tiles", tiles = tiles } }
        if ui.rolling then
            table.insert(tiles, { icon = "image", text = _("Show page as QR code"), tap = function()
                local page = ui.document:getTextFromPositions({ x = 0, y = 0 }, { x = self.w, y = self.h }, true)
                self:close()
                UIManager:show(require("ui/widget/qrmessage"):new{
                    text = page and page.text or "", width = self.w, height = self.h,
                })
            end })
            -- Lays the book out again from scratch; your place, bookmarks and settings stay.
            table.insert(tiles, { icon = "trash", text = _("Clear cache"), tap = function()
                self:close()
                ui.document:invalidateCacheFile()
                ui:reloadDocument(nil, true)
            end })
            table.insert(rows, { text = _("Search in book"), tap = function() self:search() end })
        end
        table.insert(rows, { text = _("Book details"), tap = function() BookSheet.details(ui.document.file) end })
        table.insert(rows, { text = _("All settings"), tap = function() self:allSettings() end })
        return rows
    end }
end

function ReaderMenu:allSettings()
    local tabs = self:tabs()
    local names = { navi = _("Navigation"), typeset = _("Book"), setting = _("Device"), tools = _("Tools"),
                    search = _("Search"), main = _("General") }
    local done = function() self:close() end
    UIManager:show(Page:new{ level = { title = _("All settings"), rows = function(page)
        local rows = {}
        for _i, tab in ipairs(tabs) do
            if names[tab.id] and #tab > 0 then
                table.insert(rows, { text = names[tab.id], tap = function()
                    page:push(Menus.level(names[tab.id], tab, done))
                end })
            end
        end
        return rows
    end } }, "ui")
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
