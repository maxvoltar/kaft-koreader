--[[--
Progress sync, as in Kaft for CrossPoint: signed out, the server, the account and the two ways in; signed in,
the account, what to sync and Sign out. What few people need is under Advanced.

plugin: KOReader's progress sync (plugins/kosync.koplugin), in the library or in a book.
]]

local Entry = require("ui/kaft/entry")
local NetworkMgr = require("ui/network/manager")
local Notification = require("ui/widget/notification")
local Options = require("ui/kaft/options")
local Page = require("ui/kaft/page")
local UIManager = require("ui/uimanager")
local util = require("util")
local _ = require("gettext")

local Sync = {}

local MATCHING = { { _("File contents"), 0 }, { _("File name"), 1 } } -- KOReader's CHECKSUM_METHOD

-- The servers offered by name; any other address is Custom. More can be added here.
-- book_changes: takes finished marks and star ratings, the way CrossPoint Sync does.
local SERVERS = {
    { "KOReader", nil }, -- the plugin's default
    { "CrossPoint Sync", "https://sync.crosspointreader.com", book_changes = true },
}

-- A server's name, or the address of one that has none, and its place in SERVERS.
local function serverName(url)
    local address = url and url:gsub("/+$", "")
    if address and address:match("^https://sync%.koreader%.rocks") then address = nil end
    for i, server in ipairs(SERVERS) do
        if server[2] == address then return server[1], i end
    end
    return (address:gsub("^%a+://", ""))
end

function Sync.takesBookChanges(url)
    local _, i = serverName(url)
    return i ~= nil and SERVERS[i].book_changes == true
end

local function ask(page, title, input, done, secret)
    Entry.show{ title = title, input = input, password = secret, on_done = function(text)
        done(util.trim(text))
        page:refresh()
    end }
end

local function serverChoices(page, plugin)
    local settings = plugin.settings
    local now = select(2, serverName(settings.custom_server))
    local options = {}
    for i, server in ipairs(SERVERS) do options[i] = { server[1], i } end
    table.insert(options, { _("Custom"), "custom" })
    return Page.choices(_("Server"), options, now or "custom", function(choice)
        if choice == "custom" then
            ask(page, _("Server address"), now and "https://" or settings.custom_server, function(text)
                if text:gsub("^%a+://", "") == "" then return end -- nothing typed: the server stays as it was
                plugin:setCustomServer(text)
                plugin.updated = true
            end)
        else
            plugin:setCustomServer(SERVERS[choice][2] or "")
            plugin.updated = true
        end
    end)
end

-- What few people need.
local function advanced(plugin)
    local settings = plugin.settings
    return { title = _("Advanced"), rows = function(page)
        return {
            Options.choice(page, _("Match books by"), MATCHING, settings.checksum_method, function(method)
                plugin:setChecksumMethod(method)
                plugin.updated = true
            end),
            { text = _("Send book details"), toggle = settings.send_metadata and true or false, tap = function()
                settings.send_metadata = not settings.send_metadata
                plugin.updated = true
                page:refresh()
            end },
        }
    end }
end

function Sync.level(plugin)
    local settings = plugin.settings
    -- KOReader only keeps a password once the server has accepted it.
    local username, password = settings.username or "", ""
    local function signedIn(page)
        return {
            { text = serverName(settings.custom_server), value = username, disabled = true },
            { text = _("Sync on sleep"), toggle = settings.kaft_sync_on_sleep and true or false, tap = function()
                settings.kaft_sync_on_sleep = not settings.kaft_sync_on_sleep
                if plugin.ui.document then plugin:registerEvents() end
                plugin.updated = true
                page:refresh()
            end },
            { text = _("Advanced"), tap = function() page:push(advanced(plugin)) end },
            { text = _("Sign out"), tap = function()
                local auto_sync = settings.auto_sync
                plugin:logout()
                settings.auto_sync = auto_sync -- KOReader turns it on here
                password = ""
                plugin.updated = true
                page:refresh()
            end },
        }
    end
    local function signedOut(page)
        local function account(fn, waiting)
            return function()
                NetworkMgr:runWhenOnline(function()
                    local info = Notification:new{ text = waiting, working = true, timeout = false }
                    UIManager:show(info)
                    UIManager:forceRePaint()
                    fn(plugin, username, password, { updateItems = function() page:refresh() end })
                    UIManager:close(info)
                end)
            end
        end
        local incomplete = username == "" or password == ""
        return {
            { text = _("Server"), value = (serverName(settings.custom_server)),
                tap = function() page:push(serverChoices(page, plugin)) end },
            { text = _("Username"), value = username ~= "" and username or _("Not set"),
                tap = function() ask(page, _("Username"), username, function(text) username = text end) end },
            { text = _("Password"), value = password ~= "" and "••••••" or _("Not set"),
                tap = function() ask(page, _("Password"), "", function(text) password = text end, true) end },
            { text = _("Sign in"), disabled = incomplete, tap = account(plugin.doLogin, _("Signing in")) },
            { text = _("Create account"), disabled = incomplete, tap = account(plugin.doRegister, _("Creating your account")) },
        }
    end
    return { title = _("Progress sync"), rows = function(page)
        return plugin:isSignedIn() and signedIn(page) or signedOut(page)
    end }
end

function Sync.row(page, plugin)
    if not plugin then return end
    return { text = _("Progress sync"), value = plugin:isSignedIn() and plugin.settings.username or nil,
        tap = function() page:push(Sync.level(plugin)) end }
end

--- The page on its own, from a book.
function Sync.show(plugin)
    UIManager:show(Page:new{ level = Sync.level(plugin) }, "ui")
end

return Sync
