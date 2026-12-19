--[[--
Kaft's settings: the same groups as on CrossPoint, filled with KOReader's settings.
]]

local ControlPanel = require("ui/kaft/controlpanel")
local Device = require("device")
local Event = require("ui/event")
local Kit = require("ui/kaft/kit")
local Menus = require("ui/kaft/menus")
local Page = require("ui/kaft/page")
local Picker = require("ui/kaft/picker")
local UIManager = require("ui/uimanager")
local Version = require("version")
local _ = require("gettext")

local Settings = {}

local GROUPS = {
    system = { "language", "device/*", "document", "ota_update", "advanced_settings", "developer_options", "help", "exit_menu" },
    display = { "screen/*" },
    controls = { "taps_and_gestures/*", "navigation/*" },
    connectivity = { "network/*" },
}

local function append(rows, more)
    for _i, r in ipairs(more) do table.insert(rows, r) end
    return rows
end

local function level(title, tabs, ids, first)
    return {
        title = title,
        rows = function(page)
            return append(first and first(page) or {}, Menus.rows(page, Menus.pick(tabs, ids)))
        end,
    }
end

local function displayRows()
    local rows = {}
    if Device:hasFrontlight() then
        table.insert(rows, { text = _("Brightness and warmth"), tap = ControlPanel.show })
    end
    return rows
end

local function libraryRows(fm)
    return function(page)
        local grid = G_reader_settings:readSetting("kaft_library_view") == "grid"
        local function set(view)
            G_reader_settings:saveSetting("kaft_library_view", view)
            page:refresh()
        end
        local rows = {
            { text = _("Show books as"), value = grid and _("Grid") or _("List"), tap = function()
                Picker.show{ title = _("Show books as"), options = {
                    { text = _("List"), current = not grid, tap = function() set("list") end },
                    { text = _("Grid"), current = grid, tap = function() set("grid") end },
                } }
            end },
            { text = _("Books folder"), value = require("ui/kaft/books").home():match("[^/]+$") or "/", tap = function()
                require("ui/downloadmgr"):new{
                    title = _("Choose your books folder"),
                    onConfirm = function(path)
                        G_reader_settings:saveSetting("home_dir", path)
                        page:refresh()
                    end,
                }:chooseDir(require("ui/kaft/books").home())
            end },
        }
        local main = Menus.pick(fm.menu.tab_item_table, { "history", "favorites", "collections", "bookmark_browser" })
        append(rows, Menus.rows(page, main))
        table.insert(rows, { text = _("File browser"), tap = function()
            page:push(Menus.level(_("File browser"), Menus.tab(fm.menu.tab_item_table, "filemanager_settings")))
        end })
        return rows
    end
end

function Settings.show(fm, on_close)
    if not fm.menu.tab_item_table then fm.menu:setUpdateItemTable() end
    local tabs = fm.menu.tab_item_table
    local function open(page, icon, text, make)
        return { icon = icon, color = Kit.SECONDARY, text = text, tap = function() page:push(make()) end }
    end
    local settings
    settings = Page:new{
        onCloseWidget = on_close,
        level = {
            title = _("Settings"),
            right = { { text = _("Exit KOReader"), tap = function() -- shown as "Exit Kaft"
                settings:close()
                UIManager:broadcastEvent(Event:new("Exit"))
            end } },
            footer = "Kaft " .. (Version:getShortVersion()),
            rows = function(page)
                return {
                    { icon = "settings-files", color = Kit.SECONDARY, text = _("Browse files"), tap = function()
                        require("ui/kaft/files").show(fm, page)
                    end },
                    open(page, "plugins", _("Plugins"), function()
                        return { title = _("Plugins"), rows = function(p)
                            return append(Menus.rows(p, Menus.pick(tabs, { "plugin_management" })),
                                append(Menus.rows(p, Menus.tab(tabs, "tools")), {}))
                        end }
                    end),
                    open(page, "search", _("Search"), function()
                        return Menus.level(_("Search"), Menus.tab(tabs, "search"))
                    end),
                    open(page, "device", _("System"), function() return level(_("System"), tabs, GROUPS.system) end),
                    open(page, "settings-display", _("Display"), function()
                        return level(_("Display"), tabs, GROUPS.display, displayRows)
                    end),
                    open(page, "settings-controls", _("Controls"), function()
                        return level(_("Controls"), tabs, GROUPS.controls)
                    end),
                    open(page, "settings-library", _("Library"), function()
                        return { title = _("Library"), rows = libraryRows(fm) }
                    end),
                    open(page, "settings-wifi", _("Connectivity"), function()
                        return level(_("Connectivity"), tabs, GROUPS.connectivity)
                    end),
                }
            end,
        },
    }
    UIManager:show(settings, "ui")
end

return Settings
