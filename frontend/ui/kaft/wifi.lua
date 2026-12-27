--[[--
The Wi-Fi page: a switch, the networks around you, and the reader's MAC address (Figma 220:18022).

KOReader's network manager opens it with the networks it found, in place of its own list.
]]

local Device = require("device")
local Entry = require("ui/kaft/entry")
local NetworkMgr = require("ui/network/manager")
local Notification = require("ui/widget/notification")
local Page = require("ui/kaft/page")
local Panel = require("ui/kaft/panel")
local Picker = require("ui/kaft/picker")
local UIManager = require("ui/uimanager")
local util = require("util")
local T = require("ffi/util").template
local _ = require("gettext")

local Wifi = {}

local open -- { page, set }: the page on the screen, if any

local function macAddress()
    local interface = NetworkMgr:getNetworkInterfaceName()
    local file = interface and io.open("/sys/class/net/" .. interface .. "/address")
    if not file then return end
    local mac = file:read("*l")
    file:close()
    return mac and mac:gsub(":", "-")
end

-- Shows a message in the status row while something takes its time.
local function during(text, fn)
    local note = Notification:new{ text = text, working = true, timeout = false }
    UIManager:show(note)
    UIManager:forceRePaint()
    local a, b = fn()
    UIManager:close(note)
    return a, b
end

local function secured(network) return (network.flags or ""):find("WPA") ~= nil end

--- opts: networks (found just now; without them the page looks for them), connected (called after a connection was made),
-- more (function: rows for under the switch)
function Wifi.level(opts)
    opts = opts or {}
    local networks = opts.networks
    local wanted -- what the switch was set to, while the radio still follows
    local page

    local function refresh() if page and not page.closed then page:refresh() end end
    local function isOn()
        if wanted ~= nil then return wanted end
        return NetworkMgr:isWifiOn()
    end
    local function scan()
        local err
        networks, err = during(_("Finding Wi-Fi"), function() return NetworkMgr:getNetworkList() end)
        if not networks then
            networks = {}
            Notification:notify(err or _("Could not look for networks"), Notification.SOURCE_ALWAYS_SHOW)
        end
        refresh()
    end
    local function connect(network)
        for _i, other in ipairs(networks) do
            if other.connected and other ~= network then
                NetworkMgr:disconnectNetwork(other)
                NetworkMgr:releaseIP()
                other.connected = nil
            end
        end
        local ok, err = NetworkMgr:authenticateNetwork(network)
        if ok then
            during(_("Connecting to Wi-Fi"), function() NetworkMgr:obtainIP() end)
            network.connected = true
            if opts.connected then opts.connected() end
        else
            Notification:notify(err or _("Connection failed"), Notification.SOURCE_ALWAYS_SHOW)
        end
        refresh()
    end
    local function askPassword(network)
        Entry.show{ title = _("Wi-Fi password"), password = true, input = network.password or "", on_done = function(password)
            if password == "" then return false end
            network.password, network.psk = password, nil
            NetworkMgr:saveNetwork(network)
            UIManager:nextTick(function() connect(network) end)
        end }
    end
    local function join(network)
        if (network.flags or ""):find("WEP") then
            Picker.show{ title = _("This network can't be used"), text = _("It uses WEP, an old kind of security."), options = {} }
        elseif network.password or not secured(network) then
            if not network.password then
                network.password = ""
                NetworkMgr:saveNetwork(network)
            end
            connect(network)
        else
            askPassword(network)
        end
    end
    local function options(network)
        local choices = {}
        -- The Kindle has no way to leave a network but keep Wi-Fi on.
        if network.connected and not Device:isKindle() then
            table.insert(choices, { text = _("Disconnect"), tap = function()
                NetworkMgr:disconnectNetwork(network)
                NetworkMgr:releaseIP()
                network.connected = nil
                refresh()
            end })
        end
        if network.password and secured(network) then
            table.insert(choices, { text = _("Change password"), tap = function() askPassword(network) end })
        end
        if network.password and not Device:isKindle() then
            table.insert(choices, { text = _("Forget network"), icon = "trash", tap = function()
                NetworkMgr:deleteNetwork(network)
                network.password = nil
                refresh()
            end })
        end
        if #choices > 0 then Picker.show{ title = network.ssid, options = choices } end
    end
    local function addHidden()
        Entry.show{ title = _("Network name"), on_done = function(name)
            if name == "" then return false end
            local network = { ssid = name, flags = "[WPA2-PSK]", hidden = true, signal_quality = 0 }
            UIManager:nextTick(function()
                Entry.show{ title = _("Wi-Fi password"), password = true, on_done = function(password)
                    network.password = password
                    if password == "" then network.flags = "" end
                    NetworkMgr:saveNetwork(network)
                    UIManager:nextTick(function()
                        connect(network)
                        if network.connected then table.insert(networks, network) end
                        refresh()
                    end)
                end }
            end)
        end }
    end
    local function switch()
        local on = not isOn()
        wanted, networks = on, nil
        page:refresh()
        UIManager:nextTick(function()
            local function settled()
                wanted = nil
                refresh()
            end
            if on then
                -- Joins a known network. When there is none, the manager hands its list to this page.
                NetworkMgr:toggleWifiOn(settled, false, true)
                settled()
            else
                NetworkMgr:toggleWifiOff(settled, true)
            end
        end)
    end

    return {
        title = _("Wi-Fi"),
        value = function() return isOn() and networks and T(_("%1 found"), #networks) or nil end,
        footer = macAddress() and T(_("MAC address: %1"), macAddress()),
        rows = function(p)
            page = p
            open = { page = p, set = function(found, connected)
                networks, opts.connected, wanted = found, connected, nil
                refresh()
            end }
            local on = isOn()
            local rows = { { text = _("Wi-Fi"), toggle = on and true or false, tap = switch } }
            for _i, row in ipairs(opts.more and opts.more(p) or {}) do table.insert(rows, row) end
            if not on then return rows end
            if not networks then
                if wanted == nil then UIManager:nextTick(function() if not networks and not p.closed then scan() end end) end
                return rows
            end
            table.sort(networks, function(a, b)
                if (a.connected and 1 or 0) ~= (b.connected and 1 or 0) then return a.connected and true or false end
                return a.signal_quality > b.signal_quality
            end)
            for _i, network in ipairs(networks) do
                table.insert(rows, {
                    icon = Panel.wifiSignalIcon(network.signal_quality), color = false,
                    text = util.fixUtf8(network.ssid or _("Hidden network"), "�"),
                    value = network.connected and _("Connected") or network.password and _("Saved") or nil,
                    mark = secured(network) and "lock" or nil,
                    tap = function() if network.connected then options(network) else join(network) end end,
                    hold = function() options(network) end,
                })
            end
            if not Device:isKindle() then -- a Kindle only joins networks it can see
                table.insert(rows, { text = _("Add hidden network"), arrow = true, tap = addHidden })
            end
            return rows
        end,
    }
end

--- The page on its own: from KOReader's network manager, with the networks it found.
function Wifi.show(networks, connected)
    if open and not open.page.closed then
        open.set(networks, connected)
        return
    end
    UIManager:show(Page:new{
        level = Wifi.level{ networks = networks, connected = connected },
        onCloseWidget = function()
            if not NetworkMgr.pending_connectivity_check then NetworkMgr.pending_connection = false end
        end,
    }, "ui")
end

return Wifi
