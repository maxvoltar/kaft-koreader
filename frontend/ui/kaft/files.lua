--[[--
Browse files: folders and files as a Kaft list, with the path along the bottom.
]]

local Books = require("ui/kaft/books")
local Device = require("device")
local Kit = require("ui/kaft/kit")
local Page = require("ui/kaft/page")
local Picker = require("ui/kaft/picker")
local UIManager = require("ui/uimanager")
local ffiUtil = require("ffi/util")
local _ = require("gettext")

local Files = {}

local IMAGES = { png = true, jpg = true, jpeg = true, gif = true, svg = true, webp = true, bmp = true }

local function extension(name) return name:match("^.+(%.[^.]+)$") end

local function icon(name)
    local ext = (extension(name) or ""):sub(2):lower()
    if Books.isBook(name) then return "file-book" end
    if IMAGES[ext] then return "file-image" end
    if ext == "ttf" or ext == "otf" then return "file-font" end
    return "file-other"
end

-- The folders from the device's storage down to this one.
local function ancestors(path)
    local root = Device.home_dir and ffiUtil.realpath(Device.home_dir)
    if not root or root == "/" or path ~= root and path:sub(1, #root + 1) ~= root .. "/" then root = "" end
    local list = { { text = Device:isKindle() and "Kindle" or _("Device"), path = root == "" and "/" or root } }
    local at = root
    for name in path:sub(#root + 1):gmatch("[^/]+") do
        at = at .. "/" .. name
        table.insert(list, { text = name, path = at })
    end
    return list
end

local level

local function go(page, fm, path, parent)
    -- Back to a folder you came through, or straight to one you did not.
    for i = #page.stack, 1, -1 do
        if page.stack[i].path == path then
            while #page.stack > i do table.remove(page.stack) end
            page:refresh()
            return
        end
    end
    page.stack = { level(fm, path, parent) }
    page:refresh()
end

-- Long press on a file or folder. A file goes at once, a folder asks first: the owner's choice.
local function actions(page, fm, item, open)
    local name = item.path:match("[^/]+$")
    local function delete()
        if fm:deleteFile(item.path, item.is_file) then
            if item.is_file then Books.forget(item.path) end
            page:refresh()
        end
    end
    Picker.show{ title = name, options = {
        { text = _("Open"), tap = open },
        { text = _("Delete"), tap = item.is_file and delete or function()
            Picker.show{ title = _("Delete folder"), subtitle = name, text = _("Everything inside will be deleted"),
                options = { { text = _("Delete"), tap = delete } } }
        end },
        { text = _("Rename"), tap = function()
            fm:showRenameFileDialog(item.path, item.is_file, function() page:refresh() end)
        end },
    } }
end

level = function(fm, path, parent)
    path = ffiUtil.realpath(path) or path
    return {
        path = path,
        title = _("Browse files"),
        empty = { "empty-file", _("No files found"), _("Books you copy to this folder show up here.") },
        crumbs = function(page)
            local crumbs = {}
            for _i, folder in ipairs(ancestors(path)) do
                table.insert(crumbs, { text = folder.text, tap = function()
                    if folder.path ~= path then go(page, fm, folder.path, parent) end
                end })
            end
            return crumbs
        end,
        rows = function(page)
            local rows = {}
            for _i, item in ipairs((fm.file_chooser:genItemTableFromPath(path))) do
                local name = item.path and item.path:match("[^/]+$")
                if item.is_file then
                    local ext = extension(name)
                    local function open()
                        page:close()
                        if parent then parent:close() end
                        require("ui/kaft/library").open(fm, item.path)
                    end
                    table.insert(rows, {
                        icon = icon(name), color = Kit.SECONDARY,
                        text = ext and name:sub(1, -#ext - 1) or name, value = ext,
                        tap = open, hold = function() actions(page, fm, item, open) end,
                    })
                elseif not item.is_go_up and name then
                    local function open() page:push(level(fm, item.path, parent)) end
                    table.insert(rows, {
                        icon = "file-folder", color = Kit.SECONDARY, text = name, arrow = true,
                        tap = open, hold = function() actions(page, fm, item, open) end,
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
