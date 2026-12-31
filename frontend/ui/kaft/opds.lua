--[[--
OPDS servers: the ones to download books from, and how downloads are kept (Figma "OPDS servers").

plugin: KOReader's OPDS catalog (plugins/opds.koplugin), which reads the catalogs and downloads the books.
]]

local Chooser = require("ui/kaft/chooser")
local Entry = require("ui/kaft/entry")
local Kit = require("ui/kaft/kit")
local Notification = require("ui/widget/notification")
local Page = require("ui/kaft/page")
local Picker = require("ui/kaft/picker")
local UIManager = require("ui/uimanager")
local util = require("util")
local _ = require("gettext")

local Opds = {}

local FORMATS = { { _("Author - title"), "author_title" }, { _("Title - author"), "title_author" }, { _("Title"), "title" } }

local function formatNow() return G_reader_settings:readSetting("kaft_opds_filename") or FORMATS[1][2] end

--- The name a downloaded book gets, without its extension.
function Opds.fileName(title, author)
    local format = formatNow()
    if not author or author == "" or format == "title" then return title end
    return format == "title_author" and title .. " - " .. author or author .. " - " .. title
end

-- Name, address and account of a server. index: its place in the list, nil for a new one.
-- There is no Save button: every field is written away when its keyboard closes, and a message says so.
local function serverLevel(plugin, index)
    local server = index and plugin.servers[index] or { title = "", url = "" }
    local function save()
        if not index then
            if server.title == "" and server.url == "" then return end
            table.insert(plugin.servers, server)
            index = #plugin.servers
        end
        plugin.updated = true
        plugin:onFlushSettings()
        return true
    end
    local level
    level = { title = index and server.title or _("Add server"), rows = function(page)
        local function field(label, key, secret)
            local value = server[key] or ""
            return { text = label, value = value == "" and _("Not set") or secret and "••••••" or value, tap = function()
                Entry.show{ title = label, input = value ~= "" and value or key == "url" and "https://" or "", password = secret,
                    on_done = function(text)
                        text = util.trim(text)
                        if key == "url" and text ~= "" then
                            text = text:match("^%a+://") and text or "http://" .. text
                            if text:match("^%a+://$") then text = "" end
                        end
                        server[key] = (text ~= "" or key == "title" or key == "url") and text or nil
                        if server.title == "" and server.url ~= "" then
                            server.title = server.url:match("^%a+://([^/]+)") or server.url
                        end
                        local saved = save()
                        if saved then level.title = server.title end
                        page:refresh()
                        if saved then Notification:notify(_("Server saved"), Notification.SOURCE_ALWAYS_SHOW) end
                    end }
            end }
        end
        local rows = { field(_("Server name"), "title"), field(_("OPDS server URL"), "url"),
            field(_("Username"), "username"), field(_("Password"), "password", true) }
        if index then
            table.insert(rows, { text = _("Delete server"), tap = function()
                Picker.confirm(_("Delete server"), server.title, _("Delete"), function()
                    table.remove(plugin.servers, index)
                    plugin.updated = true
                    page:back()
                end, "trash")
            end })
        end
        return rows
    end }
    return level
end

local function download(browser, item, file)
    browser.download_filename = browser:getFileName(item)
    browser:checkDownloadFile(browser:getLocalDownloadPath(browser.download_filename, file.type, file.href), file.href,
        browser.root_catalog_username, browser.root_catalog_password, browser.file_downloaded_callback,
        browser.file_read_now_callback, item.title)
end

-- A tap on a book downloads it; with a few kinds of file to choose from, it asks which one.
local function choose(browser, item)
    local options = {}
    for _i, acquisition in ipairs(item.acquisitions) do
        local kind = acquisition.href and not acquisition.count and browser.getFiletype(acquisition)
        if kind then
            local file = { type = kind, href = acquisition.href }
            local size = tonumber(acquisition.size)
            table.insert(options, { text = kind:upper() .. (size and ", " .. util.getFriendlySize(size) or ""),
                tap = function() download(browser, item, file) end })
        end
    end
    if #options == 0 then
        Picker.show{ title = item.title or item.text, text = _("There is no file here that Kaft can open."), options = {} }
    elseif #options == 1 then
        options[1].tap()
    else
        Picker.show{ title = item.title or item.text, options = options }
    end
end

-- Wi-Fi stays on while a catalog is open.
local function pushCatalog(page, catalog)
    page:push(catalog)
    require("ui/network/manager"):holdWifi(function()
        return UIManager:isWidgetShown(page) and util.arrayContains(page.stack, catalog)
    end)
end

-- One list of a catalog, or nil when the server did not answer (the browser says so).
local function catalogLevel(browser, title, address)
    browser:showLoadingNotification()
    local items = browser:genItemTableFromURL(address)
    local search = browser.search_url
    if #items == 0 and not search then return end
    local function open(page, name, link)
        require("ui/network/manager"):runWhenConnected(function()
            local catalog = catalogLevel(browser, name, link)
            if catalog then pushCatalog(page, catalog) end
        end)
    end
    return { title = title, empty = { "empty-file", _("No books found"), "" }, rows = function(page)
        local rows = {}
        if search then
            table.insert(rows, { icon = "search", color = Kit.SECONDARY, text = _("Search"), tap = function()
                Entry.show{ title = _("Search"), input = "", on_done = function(text)
                    text = util.trim(text)
                    if text == "" then return end
                    local found = search:gsub("%%s", function() return util.urlEncode(text) end)
                    open(page, text, found)
                end }
            end })
        end
        for _i, item in ipairs(items) do
            if item.acquisitions and item.acquisitions[1] then
                table.insert(rows, { icon = "file-book", color = Kit.SECONDARY, text = item.title or item.text,
                    desc = item.author, tap = function() choose(browser, item) end })
            else
                table.insert(rows, { icon = "file-folder", color = Kit.SECONDARY, text = item.title or item.text,
                    arrow = true, tap = function() open(page, item.title or item.text, item.url) end })
            end
        end
        local more = items.hrefs and items.hrefs.next
        if more then
            table.insert(rows, { text = _("Show more"), tap = function()
                require("ui/network/manager"):runWhenConnected(function()
                    browser:showLoadingNotification()
                    local added = browser:genItemTableFromURL(more)
                    if #added == 0 then return end
                    for _i, item in ipairs(added) do table.insert(items, item) end
                    items.hrefs = added.hrefs
                    page:refresh()
                end)
            end })
        end
        return rows
    end }
end

function Opds.level(plugin)
    plugin:loadSettings()
    local level
    level = { title = _("OPDS servers"), rows = function(page)
        level.right = { { "plus", function() page:push(serverLevel(plugin)) end } }
        local rows = {}
        for i, server in ipairs(plugin.servers) do
            table.insert(rows, { icon = "cloud", color = Kit.SECONDARY, text = server.title ~= "" and server.title or server.url,
                tap = function()
                    if server.url == "" then return page:push(serverLevel(plugin, i)) end
                    require("ui/network/manager"):runWhenConnected(function()
                        local catalog = catalogLevel(plugin:kaftBrowser(server, page), server.title, server.url)
                        if catalog then pushCatalog(page, catalog) end
                    end)
                end,
                hold = function() page:push(serverLevel(plugin, i)) end })
        end
        local folder = G_reader_settings:readSetting("download_dir") or require("ui/kaft/books").home()
        table.insert(rows, { kind = "heading", text = _("Settings"), line = true })
        table.insert(rows, { icon = "file-folder", color = Kit.SECONDARY, text = _("Download folder"),
            value = folder:match("[^/]+$") or "/", tap = function()
                Chooser.show{ path = folder:match("^(.+)/[^/]+$") or "/", done = function(path)
                    G_reader_settings:saveSetting("download_dir", path)
                    local shortcuts = plugin.ui.folder_shortcuts
                    if shortcuts and shortcuts.updateShortcut then shortcuts:updateShortcut("download_dir", path) end
                    page:refresh()
                end }
            end })
        local format = formatNow()
        for _i, f in ipairs(FORMATS) do
            if f[2] == format then
                table.insert(rows, { icon = "file-other", color = Kit.SECONDARY, text = _("File name format"), value = f[1],
                    tap = function()
                        page:push(Page.choices(_("File name format"), FORMATS, format, function(value)
                            G_reader_settings:saveSetting("kaft_opds_filename", value)
                        end))
                    end })
            end
        end
        return rows
    end }
    return level
end

--- The page on its own.
function Opds.show(plugin)
    UIManager:show(Page:new{ level = Opds.level(plugin) }, "ui")
end

return Opds
