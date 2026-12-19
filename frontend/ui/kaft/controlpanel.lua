--[[--
Control panel: brightness, warmth, sleep, inverted colors and Wi-Fi. Drops from the top.
]]

local Device = require("device")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local Kit = require("ui/kaft/kit")
local Menus = require("ui/kaft/menus")
local NetworkMgr = require("ui/network/manager")
local Page = require("ui/kaft/page")
local Panel = require("ui/kaft/panel")
local Rows = require("ui/kaft/rows")
local UIManager = require("ui/uimanager")
local _ = require("gettext")
local Screen = Device.screen
local px = Kit.px

local ControlPanel = Panel:extend{
    name = "kaft_control_panel",
    alpha = 0.99,
}

function ControlPanel:drawLight(bb, y, slider, icon, on, toggle)
    local pad, box, gap = px(16), px(40), px(8)
    Rows.slider(self, bb, pad, y, self.w - 2 * pad - box - gap, slider)
    local x = self.w - pad - box
    Kit.plate(bb, x, y, box, box, 8, on and Kit.INK or Kit.PLATE)
    Kit.icon(bb, icon, x + px(8), y + px(8), 24, on and Kit.PAPER or Kit.INK)
    self:hit(x, y, box, box, toggle)
end

function ControlPanel:changed()
    self:redraw("ui", Geom:new{ x = 0, y = 0, w = self.w, h = self.panel_h })
end

-- Wi-Fi takes a moment to switch; until then the tile shows what was asked for.
function ControlPanel:wifiOn()
    if self.wifi_wanted ~= nil then return self.wifi_wanted end
    return NetworkMgr:isWifiOn()
end

function ControlPanel:wifiSettled()
    self.wifi_wanted = nil
    if not self.closed then self:redraw("ui", Geom:new{ x = 0, y = 0, w = self.w, h = self.panel_h }) end
end
ControlPanel.onNetworkConnected = ControlPanel.wifiSettled
ControlPanel.onNetworkDisconnected = ControlPanel.wifiSettled

function ControlPanel:toggleWifi()
    local on = not self:wifiOn()
    self.wifi_wanted = on
    self:changed()
    local function done() self:wifiSettled() end
    if on then
        NetworkMgr:toggleWifiOn(done, false, true)
    else
        NetworkMgr:toggleWifiOff(done, true)
    end
end

--- Icon, the label broken after its first word and a status line, centred. Off: icon and status in gray.
function ControlPanel:drawTile(bb, x, y, w, h, tile)
    local ink = tile.on and Kit.PAPER or Kit.INK
    local soft = tile.on and Kit.PAPER or Kit.SECONDARY
    local lines = { { tile.text, "tile", ink } }
    local first, rest = tile.text:match("^(%S+)%s+(.+)$")
    if first and w < px(200) then lines = { { first, "tile", ink }, { rest, "tile", ink } } end
    if tile.status then table.insert(lines, { tile.status, "status", soft }) end
    local line = px(18)
    local top = y + math.floor((h - px(24 + 8) - #lines * line) / 2)
    Kit.plate(bb, x, y, w, h, 8, tile.on and Kit.INK or Kit.PLATE)
    Kit.icon(bb, tile.icon, x + (w - px(24)) / 2, top, 24, soft)
    for i, l in ipairs(lines) do
        Kit.text(bb, l[1], x + w / 2, top + px(24 + 8) + math.floor((i - 0.5) * line),
            { style = l[2], color = l[3], align = "center", w = w - px(16) })
    end
    self:hit(x, y, w, h, tile.tap)
end

function ControlPanel:draw(bb)
    local pad, gap = px(16), px(8)
    local powerd = Device:getPowerDevice()
    local rows = (Device:hasFrontlight() and 1 or 0) + (Device:hasNaturalLight() and 1 or 0)
    local tiles = {}
    if Device:canSuspend() then
        table.insert(tiles, { icon = "sleep", text = _("Sleep device"), tap = function()
            self:close()
            UIManager:nextTick(function() UIManager:suspend() end)
        end })
    end
    table.insert(tiles, { icon = "inverted", text = _("Invert colors"), on = Screen.night_mode, tap = function()
        UIManager:broadcastEvent(Event:new("ToggleNightMode"))
        self:redraw("full")
    end })
    if Device:hasWifiToggle() then
        local on = self:wifiOn()
        table.insert(tiles, { icon = on and "wifi-100" or "wifi-off", text = _("Wi-Fi"), on = on,
            status = on and _("Enabled") or _("Disabled"), tap = function() self:toggleWifi() end })
    end

    local tile_w = math.floor((self.w - 2 * pad - (#tiles - 1) * gap) / #tiles)
    local tile_h = math.floor((self.w - 2 * pad - 2 * gap) / 3)
    if self.w > self.h then tile_h = math.min(tile_h, px(104)) end
    local top = px(50)
    self.panel_h = top + rows * px(48) + tile_h + pad
    bb:paintRect(0, 0, self.w, self.panel_h, Kit.PAPER)
    bb:darkenRect(0, self.panel_h, self.w, self.h - self.panel_h, 0.3)
    self:hit(0, 0, self.w, self.panel_h, function() end)
    self:drawStatusRow(bb)

    local y = top
    if Device:hasFrontlight() then
        local on = powerd:isFrontlightOn()
        local min, max = powerd.fl_min, powerd.fl_max
        local value = on and powerd:frontlightIntensity() or min
        self:drawLight(bb, y, {
            min = min, max = max, value = value, label = _("Brightness"),
            text = math.floor((value - min) / (max - min) * 100 + 0.5) .. "%",
            step = math.max(1, math.floor((max - min) / 20)),
            set = function(v)
                if v == value then return end
                powerd:setIntensity(v)
                self:changed()
            end,
        }, "light", on, function()
            powerd:toggleFrontlight()
            self:changed()
        end)
        y = y + px(48)
    end
    if Device:hasNaturalLight() then
        local warmth = powerd:frontlightWarmth() or 0
        local function set(v)
            if v == warmth then return end
            powerd:setWarmth(v)
            self:changed()
        end
        -- The schedule sets the warmth: show it, but leave it alone.
        local auto = (G_reader_settings:readSetting("autowarmth_activate") or 0) ~= 0
            and G_reader_settings:nilOrTrue("autowarmth_control_warmth")
        self:drawLight(bb, y, {
            min = 0, max = 100, value = warmth, label = auto and _("Auto warmth") or _("Warmth"),
            text = warmth .. "%", step = 5, set = set, disabled = auto,
        }, auto and "auto-warmth" or "warmth", warmth > 0 and not auto, auto and function() self:warmthSettings() end or function()
            if warmth > 0 then
                G_reader_settings:saveSetting("kaft_last_warmth", warmth)
                set(0)
            else
                set(G_reader_settings:readSetting("kaft_last_warmth") or 50)
            end
        end)
        if auto then
            self:hit(pad, y, self.w - 2 * pad, px(40), function() self:warmthSettings() end)
        end
        y = y + px(48)
    end
    for i, tile in ipairs(tiles) do
        local x = pad + (i - 1) * (tile_w + gap)
        self:drawTile(bb, x, y, tile_w, tile_h, tile)
    end
end

--- The schedule that sets the warmth.
function ControlPanel:warmthSettings()
    local reader = require("apps/reader/readerui").instance
    local menu = (reader or require("apps/filemanager/filemanager").instance).menu
    if not menu.tab_item_table then menu:setUpdateItemTable() end
    local item = Menus.pick(menu.tab_item_table, { "autowarmth" })[1]
    if not item then return end
    self:close()
    UIManager:show(Page:new{ level = Menus.level(item.text, item) }, "ui")
end

function ControlPanel:onOutside() self:close() end

function ControlPanel:onSwiped(direction)
    if direction == "north" then self:close() end
end

function ControlPanel.show()
    UIManager:show(ControlPanel:new{}, "ui")
end

return ControlPanel
