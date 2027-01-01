--[[--
What a long press on a book offers, and the book's details.
]]

local Books = require("ui/kaft/books")
local Contents = require("ui/kaft/contents")
local Entry = require("ui/kaft/entry")
local Hidden = require("ui/kaft/hidden")
local Languages = require("ui/kaft/languages")
local Page = require("ui/kaft/page")
local Panel = require("ui/kaft/panel")
local Picker = require("ui/kaft/picker")
local Rows = require("ui/kaft/rows")
local UIManager = require("ui/uimanager")
local BookList = require("ui/widget/booklist")
local logger = require("logger")
local util = require("util")
local px = require("ui/kaft/kit").px
local T = require("ffi/util").template
local _ = require("gettext")

local BookSheet = {}

-- The ISBN out of what a book says about itself: one identifier per line, "ISBN:978..." or only the number.
local function isbnIn(identifiers)
    for line in (identifiers or ""):gmatch("[^\n]+") do
        local digits = line:gsub("^.*:", ""):gsub("[%s-]", "")
        if digits:match("^97[89]%d%d%d%d%d%d%d%d%d%d$") or line:lower():find("isbn") and digits:match("^%d%d%d%d%d%d%d%d%d[%dXx]$") then
            return digits
        end
    end
end

-- What only the book itself knows: its ISBN and its chapters. A book the engine has to lay out before it knows
-- the chapters gives them only when asked for (`chapters`), because that can take a while.
local function readBook(file, chapters)
    local DocumentRegistry = require("document/documentregistry")
    local provider = DocumentRegistry:getProvider(file)
    local doc = provider and DocumentRegistry:openDocument(file, provider)
    if not doc then return {} end
    local found = {}
    local ok, err = pcall(function()
        local loaded = not doc.loadDocument or doc:loadDocument(chapters and true or false)
        if not loaded then return end
        found.isbn = isbnIn(doc:getProps().identifiers)
        if chapters and doc.render then doc:render() end
        if chapters or not doc.render then found.chapters = doc:getToc() or {} end
    end)
    if not ok then logger.warn("Kaft: could not read the book:", err) end
    doc:close()
    return found
end

-- A screen that asks for a book's number in its series. done(number)
local function numberLevel(now, done)
    local digits = ""
    return {
        title = _("Book in series"), value = now,
        rows = function(page)
            return { { kind = "keypad", digits = digits, fill = page.h - px(Panel.HEADER_H), press = function(key)
                if key == "confirm" then
                    if digits == "" then return end
                    page:back()
                    done(tonumber(digits))
                    return
                end
                local typed = Rows.typeDigit(digits, key, 999)
                if typed == digits then return end
                digits = typed
                page:refresh()
            end } }
        end,
    }
end

-- The book's chapters, as rows that do nothing.
local function chaptersLevel(chapters)
    local rows = {}
    for i, entry in ipairs(chapters) do
        rows[i] = { text = entry.title, child = entry.depth and entry.depth > 1 or nil }
    end
    return {
        title = _("Chapters"),
        empty = { "empty-list", _("No chapters"), _("This book has no table of contents.") },
        rows = function() return rows end,
    }
end

-- known: what readBook found. changed() runs after the title or the number was changed.
local function detailRows(page, file, known, changed)
    local info = Books.info(file, true)
    local raw = info.raw or {}
    local state = BookList.getBookInfo(file)
    local rows = {}
    local function add(label, value)
        if value and value ~= "" then table.insert(rows, { text = label, value = tostring(value) }) end
    end
    table.insert(rows, { text = _("Title"), value = info.title, arrow = true, tap = function()
        Entry.show{ title = _("Title"), input = info.title, on_done = function(title)
            Books.setTitle(file, util.trim(title))
            changed()
        end }
    end })
    add(_("Author"), info.author)
    local status = BookList.getBookStatus(file)
    add(_("Status"), status == "complete" and _("Finished") or status == "new" and _("Unread")
        or T(_("Reading (%1%)"), math.floor((state.percent_finished or 0) * 100 + 0.5)))
    table.insert(rows, { text = _("Rating"), stars = {
        get = function() return Books.rating(file) end,
        set = function(rating) Books.setRating(file, rating) end,
    } })
    -- Without a number as long as only the engine can tell. A book without chapters has no row.
    if not known.chapters or #known.chapters > 0 then
        table.insert(rows, { text = _("Chapters"), value = known.chapters and tostring(#known.chapters), arrow = true, tap = function()
            if not known.chapters then
                local Notification = require("ui/widget/notification")
                local note = Notification:new{ text = _("Reading the chapters"), working = true, timeout = false }
                UIManager:show(note)
                UIManager:forceRePaint()
                known.chapters = readBook(file, true).chapters or {}
                UIManager:close(note)
            end
            page:push(chaptersLevel(known.chapters))
        end })
    end
    add(_("File name"), (file:match("[^/]+$")))
    add(_("Language"), raw.language and (Languages.english(raw.language) or raw.language))
    local series, number = Books.series(file)
    add(_("Series"), series)
    if series then
        local shown = Books.seriesNumber(number)
        table.insert(rows, { text = _("Book in series"), child = true, value = shown or _("Not set"), arrow = true, tap = function()
            page:push(numberLevel(shown, function(new)
                Books.setSeries(file, series, new)
                changed()
            end))
        end })
    end
    add(_("ISBN"), known.isbn)
    if raw.description and raw.description ~= "" then
        table.insert(rows, { text = _("Description"), desc = util.htmlToPlainTextIfHtml(raw.description) })
    end
    return rows
end

--- Details of a book: what is known about it, with its chapters one level deeper. Its title and its number in a series
-- can be changed here; changed() runs when the screen closes after that.
function BookSheet.details(file, changed)
    local known = readBook(file)
    known.chapters = Contents.read(file) or known.chapters
    local edited, page = false, nil
    local level = {
        title = _("Book details"),
        rows = function()
            return detailRows(page, file, known, function()
                edited = true
                page:refresh()
            end)
        end,
    }
    page = Page:new{ level = level, onCloseWidget = function() if edited then changed() end end }
    UIManager:show(page, "ui")
end

--- Asks for the name of a new series and puts the book in it.
function BookSheet.newSeries(file, changed)
    Entry.show{ title = _("New series"), on_done = function(name)
        name = util.trim(name)
        if name == "" then return false end
        Books.setSeries(file, name, 1)
        changed()
    end }
end

--- Lets the book join a series on the device, as its last book, or a new one.
function BookSheet.addToSeries(file, changed)
    local options = { { text = _("New series"), icon = "plus", tap = function() BookSheet.newSeries(file, changed) end } }
    for _i, series in ipairs(Books.seriesList()) do
        table.insert(options, { text = series.name, icon = "series", tap = function() BookSheet.pickNumber(file, series, changed) end })
    end
    Picker.show{ title = _("Add to series"), options = options }
end

--- Asks which book of the series it is, out of the numbers no other book has.
function BookSheet.pickNumber(file, series, changed)
    local function add(number)
        Books.setSeries(file, series.name, number)
        changed()
    end
    local options = {}
    for number = 1, series.last + 1 do
        if not series.taken[number] then
            table.insert(options, { text = T(_("Book %1"), number), tap = function() add(number) end })
        end
    end
    if #options == 1 then return add(series.last + 1) end
    Picker.show{ title = series.name, subtitle = _("Which book is this?"), options = options }
end

--- Bottom sheet for one book. changed() runs after anything about it changed.
function BookSheet.show(fm, file, changed)
    local info = Books.info(file)
    local status = BookList.getBookStatus(file)
    local options = {}
    if Books.isBook(file) then
        -- A book that is being read can go either way.
        local function mark(text, to)
            if status ~= to then
                table.insert(options, { text = text, tap = function()
                    Books.setStatus(file, to)
                    changed()
                end })
            end
        end
        mark(_("Mark as finished"), "complete")
        mark(_("Mark as unread"), "new")
        if Books.series(file) then
            table.insert(options, { text = _("Remove from series"), tap = function()
                Books.setSeries(file, nil)
                changed()
            end })
        else
            table.insert(options, { text = _("Add to series"), tap = function() BookSheet.addToSeries(file, changed) end })
        end
        local hidden = Hidden.is(file)
        table.insert(options, { text = hidden and _("Show in library") or _("Hide from library"), tap = function()
            Hidden.set(file, not hidden)
            changed()
        end })
        table.insert(options, { text = _("Book details"), tap = function() BookSheet.details(file, changed) end })
    end
    table.insert(options, { text = _("Remove from device"), icon = "trash", tap = function()
        -- At once, without asking: the owner's choice.
        if fm:deleteFile(file, true) then
            Books.forget(file)
            changed()
        end
    end })
    Picker.show{ title = info.title, subtitle = info.author, options = options }
end

return BookSheet
