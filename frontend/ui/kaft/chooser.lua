--[[--
Choosing a folder or a file (Figma 679:29857). A tap on a folder chooses it and a tap on the
triangle goes into it; when a file is asked for, both go into it.
]]

local Files = require("ui/kaft/files")
local Kit = require("ui/kaft/kit")
local Page = require("ui/kaft/page")
local UIManager = require("ui/uimanager")
local ffiUtil = require("ffi/util")
local lfs = require("libs/libkoreader-lfs")
local _ = require("gettext")

local Chooser = {}

--- opts: path (where to start), files (function: whether a file can be chosen; without it a folder is asked for),
-- done (called with the chosen path)
function Chooser.show(opts)
    local FileChooser = require("ui/widget/filechooser")
    local page
    local function choose(path)
        page:close()
        opts.done(path)
    end
    local level
    local function open(path) page:push(level(path)) end
    level = function(path)
        path = ffiUtil.realpath(path) or path
        local trail = Files.ancestors(path)
        return {
            path = path, title = trail[#trail].text,
            empty = { "empty-file", _("No files found"), opts.files and _("There is nothing to choose in this folder.")
                or _("There are no folders in this one.") },
            -- Back goes up a folder, also above the one it started in.
            on_back = function()
                if #page.stack > 1 or #trail == 1 then return end
                page.stack = { level(trail[#trail - 1].path) }
                page:refresh()
                return true
            end,
            rows = function()
                local folders, files = {}, {}
                local ok, iter, state = pcall(lfs.dir, path)
                if not ok then return {} end
                for name in iter, state do
                    local full = (path == "/" and "" or path) .. "/" .. name
                    local mode = (FileChooser.show_hidden or name:sub(1, 1) ~= ".") and name ~= "." and name ~= ".."
                        and FileChooser:show_dir(name) and lfs.attributes(full, "mode")
                    if mode == "directory" and not name:match("%.sdr$") then
                        table.insert(folders, { icon = "file-folder", color = Kit.SECONDARY, text = name,
                            tap = function() if opts.files then open(full) else choose(full) end end,
                            into = function() open(full) end })
                    elseif mode == "file" and opts.files and opts.files(full) then
                        local ext = Files.extension(name)
                        table.insert(files, { icon = Files.icon(name), color = Kit.SECONDARY,
                            text = ext and name:sub(1, -#ext - 1) or name, value = Files.showsExtensions() and ext or nil,
                            tap = function() choose(full) end })
                    end
                end
                local natural = require("sort").natsort_cmp()
                local function byName(a, b) return natural(a.text, b.text) end
                table.sort(folders, byName)
                table.sort(files, byName)
                for _i, row in ipairs(files) do table.insert(folders, row) end
                return folders
            end,
        }
    end
    page = Page:new{ level = level(opts.path) }
    UIManager:show(page, "ui")
end

return Chooser
