--[[--
Browse files: folders and books as a Kaft list.
]]

local BookSheet = require("ui/kaft/booksheet")
local Books = require("ui/kaft/books")
local Kit = require("ui/kaft/kit")
local Page = require("ui/kaft/page")
local UIManager = require("ui/uimanager")
local ffiUtil = require("ffi/util")
local _ = require("gettext")

local Files = {}

local IMAGES = { png = true, jpg = true, jpeg = true, gif = true, svg = true, webp = true, bmp = true }

local function icon(name)
    local ext = (name:match("%.([^.]+)$") or ""):lower()
    if Books.isBook(name) then return "file-book" end
    if IMAGES[ext] then return "file-image" end
    if ext == "ttf" or ext == "otf" then return "file-font" end
    return "file-other"
end

local function level(fm, path, parent)
    local home = Books.home()
    return {
        title = path == home and _("Browse files") or path:match("[^/]+$") or "/",
        empty = { "empty-file", _("This folder is empty"), _("Books you copy to this folder show up here.") },
        rows = function(page)
            local rows = {}
            if #page.stack == 1 and path ~= "/" then
                table.insert(rows, { icon = "folder", color = Kit.SECONDARY, text = _("Up one folder"), tap = function()
                    page.stack = { level(fm, ffiUtil.realpath(path .. "/..") or "/", parent) }
                    page:refresh()
                end })
            end
            for _i, item in ipairs((fm.file_chooser:genItemTableFromPath(path))) do
                if item.is_file then
                    table.insert(rows, {
                        icon = icon(item.path), color = Kit.SECONDARY,
                        text = item.path:match("[^/]+$"),
                        tap = function()
                            page:close()
                            if parent then parent:close() end
                            require("ui/kaft/library").open(fm, item.path)
                        end,
                        hold = function() BookSheet.show(fm, item.path, function() page:refresh() end) end,
                    })
                elseif not item.is_go_up and item.path then
                    table.insert(rows, {
                        icon = "folder-closed", color = Kit.SECONDARY,
                        text = item.path:match("[^/]+$"),
                        tap = function() page:push(level(fm, item.path, parent)) end,
                    })
                end
            end
            return rows
        end,
    }
end

function Files.show(fm, parent)
    UIManager:show(Page:new{ level = level(fm, Books.home(), parent) }, "ui")
end

return Files
