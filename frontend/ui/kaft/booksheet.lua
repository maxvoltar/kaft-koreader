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
