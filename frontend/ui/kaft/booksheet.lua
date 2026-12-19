--[[--
What a long press on a book offers, and the book's details.
]]

local Books = require("ui/kaft/books")
local Hidden = require("ui/kaft/hidden")
local Page = require("ui/kaft/page")
local Picker = require("ui/kaft/picker")
local UIManager = require("ui/uimanager")
local BookList = require("ui/widget/booklist")
local lfs = require("libs/libkoreader-lfs")
local util = require("util")
local _ = require("gettext")

local BookSheet = {}

--- Details of a book as a full-screen list.
function BookSheet.details(file)
    local info = Books.info(file)
    local raw = info.raw or {}
    local folder, name = util.splitFilePathName(file)
    local state = BookList.getBookInfo(file)
    local rows = {}
    local function add(label, value)
        if value and value ~= "" then table.insert(rows, { text = label, desc = tostring(value) }) end
    end
    add(_("Title"), info.title)
    add(_("Author"), info.author)
    if raw.series then
        add(_("Series"), raw.series .. (raw.series_index and " #" .. tonumber(raw.series_index) or ""))
    end
    add(_("Language"), raw.language)
    add(_("Pages"), state.pages or raw.pages)
    if state.been_opened and state.percent_finished then
        add(_("Progress"), math.floor(state.percent_finished * 100 + 0.5) .. "%")
    end
    add(_("Description"), raw.description and util.htmlToPlainTextIfHtml(raw.description))
    add(_("File"), name)
    add(_("Folder"), folder)
    add(_("Size"), util.getFriendlySize(lfs.attributes(file, "size") or 0))
    UIManager:show(Page:new{ level = { title = _("Book details"), rows = function() return rows end } }, "ui")
end

--- Bottom sheet for one book. changed() runs after anything about it changed.
function BookSheet.show(fm, file, changed)
    local info = Books.info(file)
    local finished = BookList.getBookStatus(file) == "complete"
    local options = {}
    if Books.isBook(file) then
        table.insert(options, { text = finished and _("Mark as reading") or _("Mark as finished"), tap = function()
            Books.setFinished(file, not finished)
            changed()
        end })
        local hidden = Hidden.is(file)
        table.insert(options, { text = hidden and _("Show in library") or _("Hide from library"), tap = function()
            Hidden.set(file, not hidden)
            changed()
        end })
        table.insert(options, { text = _("Book details"), tap = function() BookSheet.details(file) end })
    end
    table.insert(options, { text = _("Remove from device"), icon = "trash", tap = function()
        Picker.confirm(_("Remove from device?"), info.title, _("Remove"), function()
            if fm:deleteFile(file, true) then
                Books.forget(file)
                changed()
            end
        end, "trash")
    end })
    Picker.show{ title = info.title, subtitle = info.author, options = options }
end

return BookSheet
