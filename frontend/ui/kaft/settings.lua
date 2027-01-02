--[[--
Kaft's settings: the same groups as on CrossPoint, filled with KOReader's settings.
]]

local About = require("ui/kaft/about")
local BookSheet = require("ui/kaft/booksheet")
local Books = require("ui/kaft/books")
local Buttons = require("ui/kaft/buttons")
local Chooser = require("ui/kaft/chooser")
local Device = require("device")
local Event = require("ui/event")
local Files = require("ui/kaft/files")
local Font = require("ui/font")
local Fonts = require("ui/kaft/fonts")
local Insets = require("ui/kaft/insets")
local Kit = require("ui/kaft/kit")
local Menus = require("ui/kaft/menus")
local Options = require("ui/kaft/options")
local Page = require("ui/kaft/page")
local Picker = require("ui/kaft/picker")
local Scale = require("ui/kaft/scale")
local ScreenOffset = require("ui/kaft/screenoffset")
local Sync = require("ui/kaft/sync")
local UIFont = require("ui/kaft/uifont")
local UIManager = require("ui/uimanager")
local Updates = require("ui/kaft/updates")
local Version = require("ui/kaft/version")
local Wifi = require("ui/kaft/wifi")
local T = require("ffi/util").template
local _ = require("gettext")

local Settings = {}

local function append(rows, more)
    for _i, r in ipairs(more) do table.insert(rows, r) end
    return rows
end

local function batteryRow(page)
    local names = { { _("Always"), "always" }, { _("Hidden in reader"), "library" }, { _("Never"), "never" } }
    return Options.choice(page, _("Show battery %"), names, G_reader_settings:readSetting("kaft_battery_percent") or "always",
        function(value) G_reader_settings:saveSetting("kaft_battery_percent", value) end)
end

local function pluginRows(fm)
    return function(page)
        local rows = { { kind = "heading", text = _("Installed plugins"), line = true } }
        table.insert(rows, Options.statisticsRow(page, fm))
        table.insert(rows, Options.calibreRow(page, Menus.pick(fm.menu.tab_item_table, { "calibre" })[1]))
        table.insert(rows, Options.exportRow(page, fm))
        return rows
    end
end

local function scaleRow(page)
    local now = Scale.current()
    local options = {}
    for i, size in ipairs(Scale.SIZES) do
        options[i] = { size[1], size[1], value = size[1] == Scale.DEFAULT and _("Default") or nil }
    end
    return Options.choice(page, _("Scale"), options, now, function(size)
        if size == now then return end
        G_reader_settings:saveSetting("kaft_scale", size)
        UIManager:askForRestart(T(_("Scale changes to %1 after a restart."), size))
    end)
end

-- The font of the interface, in the order of CrossPoint's screen. Size is only the text, Scale is everything.
local function uiFontLevel()
    local function set(key, value)
        G_reader_settings:saveSetting(key, value)
        Font:applyUIFont()
    end
    return { title = _("UI font"), rows = function(page)
        local now = UIFont.family() or Fonts.BUILTIN
        local sizes = {}
        for size = 75, 125, 5 do table.insert(sizes, { size .. "%", size }) end
        local weights = { { _("Normal"), 0 }, { "+1", 1 }, { "+2", 2 }, { "+3", 3 } }
        return {
            { text = _("Font family"), value = Fonts.name(now), tap = function()
                local options = {}
                for _i, face in ipairs(Fonts.list()) do
                    if UIFont.has(face) then table.insert(options, Fonts.option(face)) end
                end
                page:push(Page.choices(_("Font family"), options, now, function(face)
                    set("kaft_ui_font", face ~= Fonts.BUILTIN and face or nil)
                end))
            end },
            Options.choice(page, _("Size"), sizes, G_reader_settings:readSetting("kaft_ui_font_size") or 100, function(size)
                set("kaft_ui_font_size", size)
            end),
            Options.choice(page, _("Text weight"), weights, UIFont.extra(), function(extra)
                set("kaft_ui_weight", extra)
            end),
        }
    end }
end

local function systemLevel(tabs)
    return { title = _("System"),
        button = Updates.isSupported() and { text = _("Check for updates"), tap = Updates.show } or nil,
        rows = function(page)
            local FileChooser = require("ui/widget/filechooser")
            return {
                Options.languageRow(page), Options.keyboardRow(page), Options.clockRow(page, Menus.pick(tabs, { "time/+" })),
                { text = _("Show hidden files"), toggle = FileChooser.show_hidden and true or false, tap = function()
                    FileChooser.show_hidden = not FileChooser.show_hidden
                    G_reader_settings:saveSetting("show_hidden", FileChooser.show_hidden)
                    page:refresh()
                end },
                { text = _("Show file extensions"), toggle = Files.showsExtensions(), tap = function()
                    G_reader_settings:saveSetting("kaft_file_extensions", not Files.showsExtensions())
                    page:refresh()
                end },
                { text = _("About"), tap = function() page:push(About.level()) end },
            }
        end }
end

-- In the order of CrossPoint's Display settings.
local function displayRows(page, fm)
    local rows = {}
    table.insert(rows, Options.warmthRow(page, fm))
    table.insert(rows, scaleRow(page))
    table.insert(rows, { text = _("UI font"), value = Fonts.name(UIFont.family() or Fonts.BUILTIN), tap = function()
        page:push(uiFontLevel())
    end })
    if Device:hasBattery() then table.insert(rows, batteryRow(page)) end
    if Device:isKindle() and not Device:supportsScreensaver() then
        -- KOReader leaves out its sleep screen here: say so instead of showing nothing.
        local unknown = Device.specialOffersUnknown
        table.insert(rows, { text = _("Sleep screen"), value = _("Set by the Kindle"), tap = function()
            Picker.show{ title = _("Sleep screen"), options = {}, text = unknown
                and _("Kaft couldn’t tell whether this Kindle shows ads, so the Kindle decides what you see while it sleeps.")
                or _("Your Kindle shows ads while it sleeps. Remove the ads from your Kindle to choose a book cover here.") }
        end })
    elseif Device:supportsScreensaver() and Device:canSuspend() or Device:isPocketBook() then
        -- Not on a reMarkable Paper Pro: its own software puts it to sleep, with its own screen.
        table.insert(rows, Options.sleepScreenRow(page))
    end
    append(rows, Menus.rows(page, Menus.pick(fm.menu.tab_item_table, { "autosuspend", "screen_timeout" })))
    if require("ui/kaft/idlesleep").supported() then table.insert(rows, Options.sleepTimeRow(page)) end
    if Device:hasEinkScreen() then table.insert(rows, Options.refreshRow(page)) end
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

-- Only on a reader with buttons, besides the power button.
local function controlsRows(page)
    return { { text = _("Button mapping"), value = T(_("%1 options"), #Buttons.list()), tap = function()
        page:push(Buttons.level())
    end } }
end

local function libraryRows(fm)
    return function(page)
        local grid = G_reader_settings:readSetting("kaft_library_view") == "grid"
        return {
            Options.choice(page, _("Show books as"), { { _("List"), "list" }, { _("Grid"), "grid" } },
                grid and "grid" or "list", function(view) G_reader_settings:saveSetting("kaft_library_view", view) end),
            { text = _("Use book metadata"), toggle = Books.usesMetadata(), tap = function()
                Books.setUsesMetadata(not Books.usesMetadata())
                page:refresh()
            end },
            { text = _("Books folder"), value = Books.home():match("[^/]+$") or "/", tap = function()
                -- Opens the folder it is in, so the one in use is in the list.
                Chooser.show{ path = Books.home():match("^(.+)/[^/]+$") or "/", done = function(path)
                    G_reader_settings:saveSetting("home_dir", path)
                    page:refresh()
                end }
            end },
            { text = _("Hidden books"), value = tostring(#Books.hidden()), tap = function()
                page:push(hiddenLevel(fm))
            end },
        }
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
                UIManager:nextTick(function()
                    -- Kaft only quits once nothing is left on screen, so take the message off
                    -- without redrawing: it stays visible until the Kindle takes over.
                    note.invisible = true
                    UIManager:close(note)
                    UIManager:broadcastEvent(Event:new("Exit"))
                end)
            end } },
            rows = function(page)
                -- Books first, then connections, then the reader itself, as on CrossPoint.
                local rows = {
                    { icon = "settings-files", color = Kit.SECONDARY, text = _("Browse files"), tap = function()
                        Files.show(fm, page)
                    end },
                    open(page, "plugins", _("Plugins"), function() return { title = _("Plugins"), rows = pluginRows(fm) } end),
                    open(page, "settings-library", _("Library"), function()
                        return { title = _("Library"), rows = libraryRows(fm) }
                    end),
                    open(page, "refresh", _("Progress sync"), function() return Sync.level(fm.kosync) end),
                    open(page, "settings-display", _("Display"), function()
                        return { title = _("Display"), rows = function(p) return displayRows(p, fm) end }
                    end),
                    { icon = "advanced", color = Kit.SECONDARY, text = _("System"), value = T(_("Version %1"), Version),
                        tap = function() page:push(systemLevel(tabs)) end },
                }
                -- Only on a reader made to keep its Wi-Fi on; the others turn it on when something needs it.
                if Device:hasWifiToggle() then
                    table.insert(rows, 4, open(page, "settings-wifi", _("Wi-Fi"), function()
                        return Wifi.level{ more = function(p) return Menus.rows(p, Menus.pick(tabs, { "network_restore" })) end }
                    end))
                end
                if #Buttons.list() > 0 then -- after Display, as on CrossPoint
                    table.insert(rows, #rows, open(page, "settings-controls", _("Controls"), function()
                        return { title = _("Controls"), rows = controlsRows }
                    end))
                end
                return rows
            end,
        },
    }
    UIManager:show(settings, "ui")
end

return Settings
