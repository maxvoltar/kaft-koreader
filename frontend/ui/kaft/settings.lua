--[[--
Kaft's settings: the same groups as on CrossPoint, filled with KOReader's settings.
]]

local BookSheet = require("ui/kaft/booksheet")
local Books = require("ui/kaft/books")
local Device = require("device")
local Event = require("ui/event")
local Insets = require("ui/kaft/insets")
local Kit = require("ui/kaft/kit")
local Menus = require("ui/kaft/menus")
local Options = require("ui/kaft/options")
local Page = require("ui/kaft/page")
local Picker = require("ui/kaft/picker")
local Scale = require("ui/kaft/scale")
local ScreenOffset = require("ui/kaft/screenoffset")
local UIManager = require("ui/uimanager")
local Version = require("version")
local T = require("ffi/util").template
local _ = require("gettext")

local Settings = {}

-- The settings Kaft offers. KOReader has many more: those keep working with the value they have.
local GROUPS = {
    system = { "language", "time", "autosuspend" },
    library = { "collections", "bookmark_browser" },
    connectivity = { "network_wifi", "network_restore" },
}

local function append(rows, more)
    for _i, r in ipairs(more) do table.insert(rows, r) end
    return rows
end

local function level(title, tabs, ids, first, last)
    return {
        title = title,
        rows = function(page)
            local rows = append(first and first(page) or {}, Menus.rows(page, Menus.pick(tabs, ids)))
            return append(rows, last and last(page) or {})
        end,
    }
end

local function batteryRow(page)
    local names = { always = _("Always"), library = _("Hidden in reader"), never = _("Never") }
    local now = G_reader_settings:readSetting("kaft_battery_percent") or "always"
    return { text = _("Show battery %"), value = names[now], tap = function()
        local options = {}
        for _i, key in ipairs({ "always", "library", "never" }) do
            table.insert(options, { text = names[key], current = key == now, tap = function()
                G_reader_settings:saveSetting("kaft_battery_percent", key)
                page:refresh()
            end })
        end
        Picker.show{ title = _("Show battery %"), options = options }
    end }
end

local function pluginRows(fm)
    return function(page)
        local rows = {}
        table.insert(rows, Options.statisticsRow(page, fm))
        table.insert(rows, Options.calibreRow(page, Menus.pick(fm.menu.tab_item_table, { "calibre" })[1]))
        table.insert(rows, Options.exportRow(page, fm))
        return rows
    end
end

local function displayRows(page, fm)
    local rows = {}
    if Device:hasBattery() then table.insert(rows, batteryRow(page)) end
    if Device:isKindle() and not Device:supportsScreensaver() then
        -- KOReader leaves out its sleep screen here: say so instead of showing nothing.
        local unknown = Device.specialOffersUnknown
        table.insert(rows, { text = _("Sleep screen"), value = _("Set by the Kindle"), tap = function()
            Picker.show{ title = _("Sleep screen"), options = {}, text = unknown
                and _("Kaft could not find out whether this Kindle shows ads on its lock screen, so it leaves the sleep screen to the Kindle.")
                or _("This Kindle shows ads on its lock screen, so it decides what you see while it sleeps. Once the ads are removed from your Kindle, you can choose a book cover here.") }
        end })
    elseif Device:supportsScreensaver() then
        table.insert(rows, Options.sleepScreenRow(page))
    end
    table.insert(rows, Options.warmthRow(page, fm))
    if Device:hasEinkScreen() then table.insert(rows, Options.refreshRow(page)) end
    return rows
end

local function scaleRow(page)
    local now = Scale.current()
    return { text = _("Scale"), value = now, tap = function()
        local options = {}
        for _i, size in ipairs(Scale.SIZES) do
            table.insert(options, { text = size[1], current = size[1] == now, tap = function()
                if size[1] == now then return end
                G_reader_settings:saveSetting("kaft_scale", size[1])
                page:refresh()
                UIManager:askForRestart(T(_("Scale set to %1. This will take effect after restarting."), size[1]))
            end })
        end
        Picker.show{ title = _("Scale"), options = options }
    end }
end

local function sizeRows(page)
    local rows = { scaleRow(page) }
    if Insets.supported() then
        table.insert(rows, { text = _("Screen offset"), value = ScreenOffset.summary(), tap = function()
            ScreenOffset.show(function() page:refresh() end)
        end })
    end
    return rows
end

-- Hidden books: tap reads one, a long press can put it back in the library.
local function hiddenLevel(fm)
    return {
        title = _("Hidden books"),
        empty = { "empty-book", _("No hidden books"), _("Press and hold a book to hide it") },
        rows = function(page)
            local rows = {}
            for _i, book in ipairs(Books.hidden()) do
                table.insert(rows, { kind = "book", text = book.title, author = book.author,
                    cover = function(bb, x, y, w, h) Books.drawCover(bb, book.file, x, y, w, h, 4) end,
                    tap = function()
                        page:close()
                        require("ui/kaft/library").open(fm, book.file)
                    end,
                    hold = function() BookSheet.show(fm, book.file, function() page:refresh() end) end })
            end
            page.on_covers = page.on_covers or function() if not page.closed then page:refresh() end end
            UIManager:nextTick(function()
                Books.fetchWanted(page.on_covers)
            end)
            return rows
        end,
    }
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
            { text = _("Books folder"), value = Books.home():match("[^/]+$") or "/", tap = function()
                require("ui/downloadmgr"):new{
                    title = _("Choose your books folder"),
                    onConfirm = function(path)
                        G_reader_settings:saveSetting("home_dir", path)
                        page:refresh()
                    end,
                }:chooseDir(Books.home())
            end },
            { text = _("Hidden books"), value = tostring(#Books.hidden()), tap = function()
                page:push(hiddenLevel(fm))
            end },
        }
        local main = Menus.pick(fm.menu.tab_item_table, GROUPS.library)
        return append(rows, Menus.rows(page, main))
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
                -- Leaving takes a few seconds: say so at once, in the status row.
                local Notification = require("ui/widget/notification")
                local note = Notification:new{ text = _("Exiting KOReader"), working = true, timeout = false }
                UIManager:show(note)
                UIManager:forceRePaint()
                require("ui/kaft/exitlog")("tapped") -- test build
                UIManager:nextTick(function()
                    -- Kaft only quits once nothing is left on screen, so take the message off
                    -- without redrawing: it stays visible until the Kindle takes over.
                    note.invisible = true
                    UIManager:close(note)
                    UIManager:broadcastEvent(Event:new("Exit"))
                end)
            end } },
            footer = T(_("Version %1"), (Version:getShortVersion())),
            rows = function(page)
                return {
                    { icon = "settings-files", color = Kit.SECONDARY, text = _("Browse files"), tap = function()
                        require("ui/kaft/files").show(fm, page)
                    end },
                    open(page, "plugins", _("Plugins"), function() return { title = _("Plugins"), rows = pluginRows(fm) } end),
                    open(page, "advanced", _("System"), function() return level(_("System"), tabs, GROUPS.system) end),
                    open(page, "settings-display", _("Display"), function()
                        return { title = _("Display"), rows = function(p) return append(displayRows(p, fm), sizeRows(p)) end }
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
