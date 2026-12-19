--[[--
Control panel: brightness, warmth, sleep and inverted colors. Drops from the top.
]]

local Device = require("device")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local Kit = require("ui/kaft/kit")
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

    local tile_w = math.floor((self.w - 2 * pad - (#tiles - 1) * gap) / #tiles)
    local tile_h = math.min(math.floor((self.w - 2 * pad - 2 * gap) / 3), px(104))
    local top = px(50)
    self.panel_h = top + rows * px(48) + tile_h + pad
    bb:paintRect(0, 0, self.w, self.panel_h, Kit.PAPER)
    bb:darkenRect(0, self.panel_h, self.w, self.h - self.panel_h, 0.2)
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
        self:drawLight(bb, y, {
            min = 0, max = 100, value = warmth, label = _("Warmth"), text = warmth .. "%", step = 5, set = set,
        }, "warmth", warmth > 0, function()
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
        local ink = tile.on and Kit.PAPER or Kit.INK
        Kit.plate(bb, x, y, tile_w, tile_h, 8, tile.on and Kit.INK or Kit.PLATE)
        local cy = y + tile_h / 2
        Kit.icon(bb, tile.icon, x + (tile_w - px(24)) / 2, cy - px(26), 24, ink)
        Kit.text(bb, tile.text, x + tile_w / 2, cy + px(16),
            { style = "tile", color = ink, align = "center", w = tile_w - px(16) })
        self:hit(x, y, tile_w, tile_h, tile.tap)
    end
end

function ControlPanel:onOutside() self:close() end

function ControlPanel:onSwiped(direction)
    if direction == "north" then self:close() end
end

function ControlPanel.show()
    UIManager:show(ControlPanel:new{}, "ui")
end

return ControlPanel
