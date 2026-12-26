--[[--
What a long press on a book offers, and the book's details.
]]

local Books = require("ui/kaft/books")
local Hidden = require("ui/kaft/hidden")
local InputDialog = require("ui/widget/inputdialog")
local Page = require("ui/kaft/page")
local Picker = require("ui/kaft/picker")
local UIManager = require("ui/uimanager")
local BookList = require("ui/widget/booklist")
local lfs = require("libs/libkoreader-lfs")
local util = require("util")
local T = require("ffi/util").template
local _ = require("gettext")

local BookSheet = {}

--- Details of a book as a full-screen list.
function BookSheet.details(file)
    local info = Books.info(file, true)
    local raw = info.raw or {}
    local folder, name = util.splitFilePathName(file)
    local state = BookList.getBookInfo(file)
    local rows = {}
    local function add(label, value)
        if value and value ~= "" then table.insert(rows, { text = label, value = tostring(value) }) end
    end
    add(_("Title"), info.title)
    add(_("Author"), info.author)
    local status = BookList.getBookStatus(file)
    add(_("Status"), status == "complete" and _("Finished") or status == "new" and _("Unread")
        or T(_("Reading (%1%)"), math.floor((state.percent_finished or 0) * 100 + 0.5)))
    if raw.series then
        add(_("Series"), raw.series .. (raw.series_index and " #" .. tonumber(raw.series_index) or ""))
    end
    add(_("Language"), raw.language)
    add(_("Pages"), state.pages or raw.pages)
    add(_("File name"), name)
    add(_("Folder"), folder)
    add(_("Size"), util.getFriendlySize(lfs.attributes(file, "size") or 0))
    if raw.description and raw.description ~= "" then
        table.insert(rows, { text = _("Description"), desc = util.htmlToPlainTextIfHtml(raw.description) })
    end
    UIManager:show(Page:new{ level = { title = _("Book details"), rows = function() return rows end } }, "ui")
end

--- Asks for the name of a new series and puts the book in it.
function BookSheet.newSeries(file, changed)
    local dialog
    dialog = InputDialog:new{
        title = _("New series"),
        buttons = { {
            { text = _("Cancel"), id = "close", callback = function() UIManager:close(dialog) end },
            { text = _("Add"), is_enter_default = true, callback = function()
                local name = util.trim(dialog:getInputText())
                if name == "" then return end
                UIManager:close(dialog)
                Books.setSeries(file, name, 1)
                changed()
            end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

--- Lets the book join a series on the device, as its last book, or a new one.
function BookSheet.addToSeries(file, changed)
    local options = { { text = _("New series"), icon = "plus", tap = function() BookSheet.newSeries(file, changed) end } }
    for _i, series in ipairs(Books.seriesList()) do
        table.insert(options, { text = series.name, tap = function() BookSheet.pickNumber(file, series, changed) end })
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
        local hidden = Hidden.is(file)
        table.insert(options, { text = hidden and _("Show in library") or _("Hide from library"), tap = function()
            Hidden.set(file, not hidden)
            changed()
        end })
        if Books.series(file) then
            table.insert(options, { text = _("Remove from series"), tap = function()
                Books.setSeries(file, nil)
                changed()
            end })
        else
            table.insert(options, { text = _("Add to series"), tap = function() BookSheet.addToSeries(file, changed) end })
        end
        table.insert(options, { text = _("Book details"), tap = function() BookSheet.details(file) end })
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
