--[[--
Browse files: folders and files as a Kaft list, with the path along the bottom.
]]

local Books = require("ui/kaft/books")
local Device = require("device")
local Entry = require("ui/kaft/entry")
local Kit = require("ui/kaft/kit")
local Page = require("ui/kaft/page")
local Picker = require("ui/kaft/picker")
local UIManager = require("ui/uimanager")
local ffiUtil = require("ffi/util")
local _ = require("gettext")

local Files = {}

local IMAGES = { png = true, jpg = true, jpeg = true, gif = true, svg = true, webp = true, bmp = true }

function Files.extension(name) return name:match("^.+(%.[^.]+)$") end

function Files.icon(name)
    local ext = (Files.extension(name) or ""):sub(2):lower()
    if Books.isBook(name) then return "file-book" end
    if IMAGES[ext] then return "file-image" end
    if ext == "ttf" or ext == "otf" then return "file-font" end
    return "file-other"
end

-- The folders from the device's storage down to this one.
function Files.ancestors(path)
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

--- Whether the lists show what a file's name ends in.
function Files.showsExtensions() return G_reader_settings:nilOrTrue("kaft_file_extensions") end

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
local function actions(page, fm, item)
    local name = item.path:match("[^/]+$")
    local function delete()
        if fm:deleteFile(item.path, item.is_file) then
            if item.is_file then Books.forget(item.path) end
            page:refresh()
        end
    end
    Picker.show{ title = name, options = {
        { text = _("Rename"), tap = function()
            Entry.show{ title = item.is_file and _("Rename file") or _("Rename folder"), input = name, on_done = function(new)
                if new == "" then return false end
                fm:renameFile(item.path, new, item.is_file, function() page:refresh() end)
            end }
        end },
        { text = _("Delete"), icon = "trash", tap = item.is_file and delete or function()
            Picker.show{ title = _("Delete folder"), subtitle = name, text = _("Everything inside will be deleted"),
                options = { { text = _("Delete"), icon = "trash", tap = delete } } }
        end },
    } }
end

level = function(fm, path, parent)
    path = ffiUtil.realpath(path) or path
    local trail = Files.ancestors(path)
    return {
        path = path,
        title = trail[#trail].text,
        empty = { "empty-file", _("No files found"), _("Books you copy to this folder show up here.") },
        crumbs = #trail > 1 and function(page) -- at the top there is nowhere to go back to
            local crumbs = {}
            for _i, folder in ipairs(trail) do
                table.insert(crumbs, { text = folder.text, tap = function()
                    if folder.path ~= path then go(page, fm, folder.path, parent) end
                end })
            end
            return crumbs
        end or nil,
        rows = function(page)
            local rows = {}
            for _i, item in ipairs((fm.file_chooser:genItemTableFromPath(path))) do
                local name = item.path and item.path:match("[^/]+$")
                if item.is_file then
                    local ext = Files.extension(name)
                    local function open()
                        page:close()
                        if parent then parent:close() end
                        require("ui/kaft/library").open(fm, item.path)
                    end
                    table.insert(rows, {
                        icon = Files.icon(name), color = Kit.SECONDARY,
                        text = ext and name:sub(1, -#ext - 1) or name, value = Files.showsExtensions() and ext or nil,
                        tap = open, hold = function() actions(page, fm, item) end,
                    })
                elseif not item.is_go_up and name then
                    local function open() page:push(level(fm, item.path, parent)) end
                    table.insert(rows, {
                        icon = "file-folder", color = Kit.SECONDARY, text = name, arrow = true,
                        tap = open, hold = function() actions(page, fm, item) end,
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
