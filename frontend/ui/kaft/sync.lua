--[[--
Progress sync: the account and how books are matched, with the rows of Kaft for CrossPoint.

plugin: KOReader's progress sync (plugins/kosync.koplugin), in the library or in a book.
]]

local Entry = require("ui/kaft/entry")
local NetworkMgr = require("ui/network/manager")
local Notification = require("ui/widget/notification")
local Options = require("ui/kaft/options")
local Picker = require("ui/kaft/picker")
local UIManager = require("ui/uimanager")
local util = require("util")
local _ = require("gettext")

local Sync = {}

local MATCHING = { { _("Binary"), 0 }, { _("Filename"), 1 } } -- KOReader's CHECKSUM_METHOD
local DEFAULT_SERVER = "sync.crosspointreader.com" -- plugins/kosync.koplugin/api.json, the same as Kaft for CrossPoint

function Sync.level(plugin)
    local settings = plugin.settings
    -- KOReader only keeps a password once the server has accepted it.
    local username, password = settings.username or "", ""
    return { title = _("Progress sync"), rows = function(page)
        local signed_in = plugin:isSignedIn()
        local function changed()
            plugin.updated = true
            page:refresh()
        end
        local function account(fn, waiting)
            return function()
                if username == "" or password == "" then
                    Picker.show{ title = _("No account yet"), text = _("Fill in a username and a password first."), options = {} }
                    return
                end
                NetworkMgr:runWhenOnline(function()
                    local info = Notification:new{ text = waiting, working = true, timeout = false }
                    UIManager:show(info)
                    UIManager:forceRePaint()
                    fn(plugin, username, password, { updateItems = function() page:refresh() end })
                    UIManager:close(info)
                end)
            end
        end
        local function ask(title, input, done, secret)
            return function()
                Entry.show{ title = title, input = input, password = secret, on_done = function(text)
                    done(util.trim(text))
                    page:refresh()
                end }
            end
        end
        -- A signed-in account is one thing: to change it, sign out first.
        local rows = {
            { text = _("Username"), value = username ~= "" and username or _("Not set"), disabled = signed_in,
                tap = ask(_("Username"), username, function(text) username = text end) },
            { text = _("Password"), value = (signed_in or password ~= "") and "******" or _("Not set"), disabled = signed_in,
                tap = ask(_("Password"), "", function(text) password = text end, true) },
            { text = _("Sync server URL"), value = settings.custom_server or _("Default") .. ": " .. DEFAULT_SERVER,
                tap = ask(_("Sync server URL"), settings.custom_server or "https://", function(text)
                    plugin:setCustomServer(text ~= "https://" and text or "")
                    plugin.updated = true
                end) },
            Options.choice(page, _("Document matching"), MATCHING, settings.checksum_method, function(method)
                plugin:setChecksumMethod(method)
                plugin.updated = true
            end),
            { text = _("Send document metadata"), toggle = settings.send_metadata and true or false, tap = function()
                settings.send_metadata = not settings.send_metadata
                changed()
            end },
            { text = _("Sync on sleep"), toggle = settings.kaft_sync_on_sleep and true or false, tap = function()
                settings.kaft_sync_on_sleep = not settings.kaft_sync_on_sleep
                if plugin.ui.document then plugin:registerEvents() end
                changed()
            end },
        }
        if signed_in then
            table.insert(rows, { text = _("Sign out"), tap = function()
                local auto_sync = settings.auto_sync
                plugin:logout()
                settings.auto_sync = auto_sync -- KOReader turns it on here
                password = ""
                changed()
            end })
        else
            table.insert(rows, { text = _("Sign up"), tap = account(plugin.doRegister, _("Making your account")) })
            table.insert(rows, { text = _("Sign in"), tap = account(plugin.doLogin, _("Signing in")) })
        end
        return rows
    end }
end

function Sync.row(page, plugin)
    if not plugin then return end
    return { text = _("Progress sync"), value = plugin:isSignedIn() and plugin.settings.username or nil,
        tap = function() page:push(Sync.level(plugin)) end }
end

--- The page on its own, from a book.
function Sync.show(plugin)
    UIManager:show(require("ui/kaft/page"):new{ level = Sync.level(plugin) }, "ui")
end

return Sync
