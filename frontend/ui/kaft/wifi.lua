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
    NetworkMgr.looking = true -- for the icon in the status row
    if open and not open.page.closed then open.page:onNetworkConnecting() end
    local note = Notification:new{ text = text, working = true, timeout = false }
    UIManager:show(note)
    UIManager:forceRePaint()
    local a, b = fn()
    NetworkMgr.looking = false
    UIManager:close(note)
    return a, b
end

local function secured(network) return (network.flags or ""):find("WPA") ~= nil end

--- opts: networks (found just now; without them the page looks for them), connected (called after a connection was made),
-- more (function: rows for under the switch)
function Wifi.level(opts)
    opts = opts or {}
    local networks = opts.networks
    local shown_on -- the switch as the rows show it
    local wanted -- what the switch was set to, while the radio still follows
    local looking, was_joining = false, false
    local page

    local function refresh() if page and not page.closed then page:refresh() end end
    local function isOn()
        if wanted ~= nil then return wanted end
        return NetworkMgr:isWifiOn()
    end
    local function scan()
        local err
        networks, err = during(_("Finding Wi-Fi"), function() return NetworkMgr:getNetworkList(true) end)
        if not networks then
            networks = {}
            Notification:notify(err or _("Could not look for networks"), Notification.SOURCE_ALWAYS_SHOW)
        end
        refresh()
    end
    -- Finds the networks, but not while the reader is still joining one: a scan would get in the way.
    local look
    look = function()
        if not page or page.closed then
            looking = false
        elseif NetworkMgr.pending_connection then
            was_joining = true
            UIManager:scheduleIn(0.5, look)
        elseif was_joining and not NetworkMgr:isConnected() then -- it gave up, and turns Wi-Fi off
            looking, was_joining = false, false
            for _i, network in ipairs(networks or {}) do network.connected = nil end
            Notification:notify(_("Connection failed"), Notification.SOURCE_ALWAYS_SHOW)
            refresh()
            UIManager:scheduleIn(2, refresh) -- the radio takes a moment
        else
            looking, was_joining = false, false
            if networks then refresh() elseif isOn() then scan() end
        end
    end
    local askPassword
    local function connect(network)
        for _i, other in ipairs(networks) do
            if other.connected and other ~= network then
                NetworkMgr:disconnectNetwork(other)
                NetworkMgr:releaseIP()
                other.connected = nil
            end
        end
        local ok, err = during(_("Connecting to Wi-Fi"), function()
            local joined, why = NetworkMgr:authenticateNetwork(network)
            if not joined then return false, why end
            NetworkMgr:obtainIP()
            if NetworkMgr.waitForNetwork then joined = NetworkMgr:waitForNetwork(network) end
            return joined
        end)
        if ok then
            network.connected = true
            if network.password or Device:isKindle() then network.saved = true end
            if opts.connected then
                opts.connected()
            else
                NetworkMgr:forgetBorrowedWifi() -- picked by hand, so it stays on
                NetworkMgr:unscheduleConnectivityCheck()
                NetworkMgr:scheduleConnectivityCheck() -- tells the rest of Kaft
            end
        else
            -- The Kindle doesn't say why. The password is the likely reason, so ask for it again.
            if Device:isKindle() and secured(network) then askPassword(network) end
            Notification:notify(err or _("Connection failed"), Notification.SOURCE_ALWAYS_SHOW)
        end
        refresh()
    end
    -- Someone picks a network while the reader still tries another: stop that, or it turns Wi-Fi off when it fails.
    local function stopJoining()
        if not NetworkMgr.pending_connection then return end
        NetworkMgr:unscheduleConnectivityCheck()
        NetworkMgr.pending_connection = false
        was_joining = false
        for _i, network in ipairs(networks) do network.connected = nil end
    end
    askPassword = function(network)
        Entry.show{ title = _("Wi-Fi password"), password = true, input = network.password or "", on_done = function(password)
            if password == "" then
                if not network.maybe_open then return false end
                network.flags = ""
            end
            network.password, network.psk = password, nil
            NetworkMgr:saveNetwork(network)
            UIManager:nextTick(function() connect(network) end)
        end }
    end
    local function join(network)
        stopJoining()
        if (network.flags or ""):find("WEP") then
            Picker.show{ title = _("This network can't be used"), text = _("It uses WEP, an old kind of security."), options = {} }
        elseif network.password or network.saved or not secured(network) then
            if not network.password and not network.saved then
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
        if (network.password or network.saved) and secured(network) then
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
        value = function()
            -- The radio went on or off since the rows were made.
            if shown_on ~= nil and isOn() ~= shown_on then UIManager:nextTick(refresh) end
            return shown_on and networks and T(_("%1 found"), #networks) or nil
        end,
        footer = macAddress() and T(_("MAC address: %1"), macAddress()),
        rows = function(p)
            page = p
            open = { page = p, found = function(found) if not found.partial then networks = found end end, set = function(found, connected)
                networks, opts.connected, wanted = found, connected, nil
                NetworkMgr.pending_connection = false -- this page connects from here
                refresh()
            end }
            local on = isOn() and true or false
            shown_on = on
            local rows = { { text = _("Wi-Fi"), toggle = on, tap = switch } }
            for _i, row in ipairs(opts.more and opts.more(p) or {}) do table.insert(rows, row) end
            if not on then return rows end
            local joining = NetworkMgr.pending_connection
            if (not networks or joining) and wanted == nil and not looking then
                looking = true
                UIManager:nextTick(look)
            end
            if not networks then return rows end
            table.sort(networks, function(a, b)
                if (a.connected and 1 or 0) ~= (b.connected and 1 or 0) then return a.connected and true or false end
                return a.signal_quality > b.signal_quality
            end)
            for _i, network in ipairs(networks) do
                table.insert(rows, {
                    icon = Panel.wifiSignalIcon(network.signal_quality), color = false,
                    text = util.fixUtf8(network.ssid or _("Hidden network"), "�"),
                    value = network.connected and (joining and _("Connecting") or _("Connected")) or (network.password or network.saved) and _("Saved") or nil,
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

--- The networks that were just found, for the page if it is on the screen: it doesn't have to look again.
function Wifi.found(networks)
    if open and not open.page.closed then open.found(networks) end
end

--- The page on its own: from KOReader's network manager, with the networks it found.
function Wifi.show(networks, connected)
    if open and not open.page.closed then
        open.set(networks, connected)
        return
    end
    local page = Page:new{
        level = Wifi.level{ networks = networks, connected = connected },
        onCloseWidget = function()
            if not NetworkMgr.pending_connectivity_check then NetworkMgr.pending_connection = false end
        end,
    }
    NetworkMgr:holdWifi(function() return UIManager:isWidgetShown(page) end)
    UIManager:show(page, "ui")
end

return Wifi
