--[[--
Control panel: brightness, warmth, sleep, inverted colors and Wi-Fi. Drops from the top.
]]

local Device = require("device")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local Kit = require("ui/kaft/kit")
local NetworkMgr = require("ui/network/manager")
local Options = require("ui/kaft/options")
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
    hides_overlays = true, -- a menu or sheet it opens over is back when it closes, see UIManager:_repaint
}

-- Small steps where the light is low, larger ones where the eye no longer sees the difference.
local BRIGHTNESS = { 0, 1, 2, 3, 5, 7, 10, 15, 20, 30, 40, 50, 60, 70, 80, 90, 100 }

-- The steps this light can show: a Kindle has 24 levels, others 100.
local function brightnessSteps(min, max)
    local steps = {}
    for _i, percent in ipairs(BRIGHTNESS) do
        local level = min + math.floor((max - min) * percent / 100 + 0.5)
        if percent > 0 then level = math.max(level, min + 1) end
        if #steps == 0 or level > steps[#steps].level then table.insert(steps, { percent = percent, level = level }) end
    end
    return steps
end

local function nearestStep(steps, level)
    local best = 1
    for i, step in ipairs(steps) do
        if math.abs(step.level - level) < math.abs(steps[best].level - level) then best = i end
    end
    return best
end

function ControlPanel:drawLight(bb, y, slider, icon, on, toggle)
    local pad, box, gap = px(16), px(40), px(8)
    Rows.slider(self, bb, pad, y, self.w - 2 * pad - box - gap, slider)
    local x = self.w - pad - box
    Kit.plate(bb, x, y, box, box, 8, on and Kit.INK or Kit.PLATE)
    Kit.icon(bb, icon, x + px(8), y + px(8), 24, on and Kit.PAPER or Kit.INK)
    self:hit(x, y, box, box, toggle)
end

-- Under a Wi-Fi message or list the panel is not on the screen; it is painted when that closes.
function ControlPanel:redraw(...)
    if not self.covered then Panel.redraw(self, ...) end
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

--- Icon, the label, broken after its first word on a small reader, and a status line, centred. Off: icon and status in gray.
function ControlPanel:drawTile(bb, x, y, w, h, tile)
    local ink = tile.on and Kit.PAPER or Kit.INK
    local soft = tile.on and Kit.PAPER or Kit.SECONDARY
    local lines = { { tile.text, "tile", ink } }
    local first, rest = tile.text:match("^(%S+)%s+(.+)$")
    local whole = w >= px(200) or Panel.isLarge() and Kit.textWidth(tile.text, "tile") <= w - px(16)
    if first and not whole then lines = { { first, "tile", ink }, { rest, "tile", ink } } end
    if tile.status then table.insert(lines, { tile.status, "tile", soft }) end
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
    -- As tall as the reader menu tiles: square on small screens, capped on large ones.
    local _p, _g, _c, _w, tile_h = self:tileGrid(3) -- luacheck: ignore 211
    local top = px(50)
    self.panel_h = top + rows * px(48) + tile_h + pad
    bb:paintRect(0, 0, self.w, self.panel_h, Kit.PAPER)
    Kit.dim(bb, 0, self.panel_h, self.w, self.h - self.panel_h)
    self:hit(0, 0, self.w, self.panel_h, function() end)
    self:drawStatusRow(bb)

    local y = top
    if Device:hasFrontlight() then
        local on = powerd:isFrontlightOn()
        local min, max = powerd.fl_min, powerd.fl_max
        local steps = brightnessSteps(min, max)
        local now = nearestStep(steps, on and powerd:frontlightIntensity() or min)
        self:drawLight(bb, y, {
            min = 1, max = #steps, value = now, label = _("Brightness"), text = steps[now].percent .. "%",
            set = function(i)
                if i == now then return end
                powerd:setIntensity(steps[i].level)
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
            min = 0, max = 100, value = warmth, step = 10, label = auto and _("Auto warmth") or _("Warmth"),
            text = Options.warmthText(warmth), set = set, disabled = auto,
        }, auto and "auto-warmth" or "warmth", warmth > 0 and not auto, auto and function() self:warmthSettings() end or function()
            if warmth > 0 then
                G_reader_settings:saveSetting("kaft_last_warmth", warmth)
                set(0)
            else
                set(G_reader_settings:readSetting("kaft_last_warmth") or 50)
            end
        end)
        y = y + px(48)
    end
    for i, tile in ipairs(tiles) do
        local x = pad + (i - 1) * (tile_w + gap)
        self:drawTile(bb, x, y, tile_w, tile_h, tile)
    end
end

--- The schedule that sets the warmth.
function ControlPanel:warmthSettings()
    local ui = require("apps/reader/readerui").instance or require("apps/filemanager/filemanager").instance
    if not ui.autowarmth then return end
    self:close()
    UIManager:show(Page:new{ level = Options.warmth(ui) }, "ui")
end

function ControlPanel:onOutside() self:close() end

function ControlPanel:onSwiped(direction)
    if direction == "north" then self:close() end
end

function ControlPanel:onCloseWidget()
    if ControlPanel.instance == self then ControlPanel.instance = nil end
end

function ControlPanel.show()
    if ControlPanel.instance then return end
    -- A modal pop-up stays above everything that is not. The panel is only modal over one of those: the
    -- network list it can open is not modal, and has to come out on top of it.
    local top
    for widget in UIManager:topdown_widgets_iter() do
        if not widget.toast and not widget.invisible then
            top = widget
            break
        end
    end
    ControlPanel.instance = ControlPanel:new{ modal = top and top.modal }
    UIManager:show(ControlPanel.instance, "ui")
end

return ControlPanel
