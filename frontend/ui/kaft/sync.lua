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
-- old: an earlier address that keeps working. pair: signs in with a code for the phone (ui/kaft/pair); its usernames
-- are random, so the account has a name of its own.
local SERVERS = {
    { "KOReader", nil }, -- the plugin's default
    { "CrossPoint Sync", "https://sync.crosspointreader.com", book_changes = true },
    { "NextBook", "https://sync.getnextbook.com", old = "https://sync.nextbook.ai", book_changes = true, pair = true },
}

-- A server's name, or the address of one that has none, and its place in SERVERS.
local function serverName(url)
    local address = url and url:gsub("/+$", "")
    if address and address:match("^https://sync%.koreader%.rocks") then address = nil end
    for i, server in ipairs(SERVERS) do
        if server[2] == address or address and server.old == address then return server[1], i end
    end
    return (address:gsub("^%a+://", ""))
end

function Sync.takesBookChanges(url)
    local _, i = serverName(url)
    return i ~= nil and SERVERS[i].book_changes == true
end

local function pairsWithPhone(settings)
    local _, i = serverName(settings.custom_server)
    return i ~= nil and SERVERS[i].pair == true
end

-- Who is signed in, as the server's own app shows it if it gave a name.
local function accountName(settings)
    return settings.kaft_account or settings.username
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
            { text = serverName(settings.custom_server), value = accountName(settings), disabled = true },
            { text = _("Sync on sleep"), toggle = settings.kaft_sync_on_sleep and true or false, tap = function()
                settings.kaft_sync_on_sleep = not settings.kaft_sync_on_sleep
                if plugin.ui.document then plugin:registerEvents() end
                plugin.updated = true
                page:refresh()
            end },
            { text = _("Advanced"), tap = function() page:push(advanced(plugin)) end },
        }
    end
    local function askUsername(page)
        ask(page, _("Username"), username, function(text) username = text end)
    end
    local function askPassword(page)
        ask(page, _("Password"), "", function(text) password = text end, true)
    end
    local function signedOut(page)
        local server = { text = _("Server"), value = (serverName(settings.custom_server)),
            tap = function() page:push(serverChoices(page, plugin)) end }
        -- NextBook's usernames and passwords come from its phone app, so scanning a code is always less work.
        if pairsWithPhone(settings) then return { server } end
        return {
            server,
            { text = _("Username"), value = username ~= "" and username or _("Not set"),
                tap = function() askUsername(page) end },
            { text = _("Password"), value = password ~= "" and "••••••" or _("Not set"),
                tap = function() askPassword(page) end },
        }
    end
    local function buttons(page)
        if plugin:isSignedIn() then
            return { { text = _("Sign out"), tap = function()
                local auto_sync = settings.auto_sync
                if pairsWithPhone(settings) then
                    settings.username, username = nil, "" -- a random one, of no use to type again
                end
                plugin:logout()
                settings.auto_sync = auto_sync -- KOReader turns it on here
                password = ""
                plugin.updated = true
                page:refresh()
            end } }
        end
        if pairsWithPhone(settings) then
            return { { text = _("Pair with NextBook"), tap = function()
                require("ui/kaft/pair").show{
                    server = settings.custom_server:gsub("/+$", ""),
                    on_connected = function(...) plugin:signInPaired(...) end,
                    on_close = function() page:refresh() end,
                }
            end } }
        end
        local function account(fn, waiting)
            return function()
                -- Something is missing to sign in with: ask for it.
                if username == "" then return askUsername(page) end
                if password == "" then return askPassword(page) end
                NetworkMgr:runWhenOnline(function()
                    local info = Notification:new{ text = waiting, working = true, timeout = false }
                    UIManager:show(info)
                    UIManager:forceRePaint()
                    fn(plugin, username, password, { updateItems = function() page:refresh() end })
                    UIManager:close(info)
                end)
            end
        end
        return {
            { text = _("Sign in"), tap = account(plugin.doLogin, _("Signing in")) },
            { text = _("Create account"), tap = account(plugin.doRegister, _("Creating your account")) },
        }
    end
    return { title = _("Progress sync"), rows = function(page)
        return plugin:isSignedIn() and signedIn(page) or signedOut(page)
    end, buttons = buttons }
end

function Sync.row(page, plugin)
    if not plugin then return end
    return { text = _("Progress sync"), value = plugin:isSignedIn() and accountName(plugin.settings) or nil,
        tap = function() page:push(Sync.level(plugin)) end }
end

--- The page on its own, from a book.
function Sync.show(plugin)
    UIManager:show(Page:new{ level = Sync.level(plugin) }, "ui")
end

return Sync
