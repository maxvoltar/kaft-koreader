--[[--
Tap targets: where a tap turns the page or opens the menu. Four layouts, picked from pictures.
]]

local Kit = require("ui/kaft/kit")
local Panel = require("ui/kaft/panel")
local UIManager = require("ui/uimanager")
local _ = require("gettext")
local px = Kit.px

local TapTargets = Panel:extend{
    name = "kaft_tap_targets",
    covers_fullscreen = true,
    on_change = nil,
}

local function zone(x, y, w, h)
    return { ratio_x = x, ratio_y = y, ratio_w = w, ratio_h = h }
end

-- Zones of the page. The menu's zone goes before the others where they overlap.
local LAYOUTS = {
    { id = "columns", text = _("Columns"),
        back = zone(0, 0, 1/3, 1), menu = zone(1/3, 0, 1/3, 1), forward = zone(2/3, 0, 1/3, 1) },
    { id = "rows", text = _("Rows"),
        back = zone(0, 0, 1, 1/3), menu = zone(0, 1/3, 1, 1/3), forward = zone(0, 2/3, 1, 1/3) },
    { id = "menu_top", text = _("Menu on top"),
        back = zone(0, 0, 1/2, 1), menu = zone(0, 0, 1, 1/3), forward = zone(1/2, 0, 1/2, 1) },
    { id = "menu_middle", text = _("Menu in the middle"),
        back = zone(0, 0, 1/2, 1), menu = zone(0, 1/3, 1, 1/3), forward = zone(1/2, 0, 1/2, 1) },
}

function TapTargets.current()
    local id = G_reader_settings:readSetting("kaft_tap_targets")
    if not id then -- what KOReader's own setting came closest to
        local old = G_reader_settings:readSetting("page_turns_tap_zones")
        id = (old == "top_bottom" or old == "bottom_top") and "rows" or "columns"
    end
    for _i, layout in ipairs(LAYOUTS) do
        if layout.id == id then return layout end
    end
    return LAYOUTS[1]
end

--- The picture on a card: zones as { icon, x, y, w, h } and lines as { x, y, w, h }.
local function picture(id, x, y, w, h)
    local gap, line = px(8), px(2)
    local sep = 2 * gap + line
    local zones, lines = {}, {}
    local function add(icon, ...) table.insert(zones, { icon, ... }) end
    local function columns(top, height)
        local half = math.floor((w - sep) / 2)
        add("arrow-left", x, top, half, height)
        add("arrow-right", x + w - half, top, half, height)
        table.insert(lines, { x + half + gap, top, line, height })
    end
    local function across(top) table.insert(lines, { x, top, w, line }) end
    if id == "columns" then
        local third = math.floor((w - 2 * sep) / 3)
        for i, icon in ipairs{ "arrow-left", "menu", "arrow-right" } do
            local left = x + (i - 1) * (third + sep)
            add(icon, left, y, third, h)
            if i > 1 then table.insert(lines, { left - gap - line, y, line, h }) end
        end
    elseif id == "menu_top" then
        local menu = px(24 + 2 * 16)
        add("menu", x, y, w, menu)
        across(y + menu + gap)
        columns(y + menu + sep, h - menu - sep)
    else
        local third = math.floor((h - 2 * sep) / 3)
        local y2, y3 = y + third + sep, y + 2 * (third + sep)
        add("menu", x, y2, w, third)
        across(y2 - gap - line)
        across(y3 - gap - line)
        if id == "rows" then
            add("arrow-left", x, y, w, third)
            add("arrow-right", x, y3, w, third)
        else
            columns(y, third)
            columns(y3, third)
        end
    end
    return zones, lines
end

function TapTargets:drawCard(bb, x, y, w, h, layout, selected)
    local border, inset = px(2), px(2 + 8)
    local ink = selected and Kit.PAPER or Kit.INK
    Kit.plate(bb, x, y, w, h, 8, Kit.INK)
    if not selected then
        Kit.plate(bb, x + border, y + border, w - 2 * border, h - 2 * border, 6, Kit.PAPER)
    end
    local zones, lines = picture(layout.id, x + inset, y + inset, w - 2 * inset, h - 2 * inset)
    for _i, l in ipairs(lines) do bb:paintRect(l[1], l[2], l[3], l[4], ink) end
    local size = px(24)
    for _i, z in ipairs(zones) do
        Kit.icon(bb, z[1], z[2] + (z[4] - size) / 2, z[3] + (z[5] - size) / 2, 24, ink)
    end
end

function TapTargets:draw(bb)
    bb:paintRect(0, 0, self.w, self.h, Kit.PAPER)
    self:drawStatusRow(bb)
    self:drawHeader(bb, {
        title = _("Tap targets"),
        left = { "chevron-left", function() self:back() end },
    })
    local pad, gap, caption = px(32), px(16), px(8 + 20)
    local top = px(Panel.HEADER_H) + pad
    -- Cards are 2:3 like a book, as large as fits: two by two, or side by side on a wide screen.
    local across = self.w > self.h and 4 or 2
    local down = 4 / across
    local w = math.min(math.floor((self.w - 2 * pad - (across - 1) * gap) / across),
        math.floor((math.floor((self.h - top - pad - (down - 1) * gap) / down) - caption) * 2 / 3))
    local h = math.floor(w * 1.5)
    -- Columns move apart when a name is wider than its card.
    local column = w + gap
    for _i, layout in ipairs(LAYOUTS) do
        column = math.max(column, Kit.textWidth(layout.text, "label") + px(8))
    end
    column = math.min(column, math.floor(self.w / across))
    local left = math.floor((self.w - across * column + column - w) / 2)
    local now = TapTargets.current()
    for i, layout in ipairs(LAYOUTS) do
        local x = left + (i - 1) % across * column
        local y = top + math.floor((i - 1) / across) * (h + caption + gap)
        self:drawCard(bb, x, y, w, h, layout, layout == now)
        Kit.text(bb, layout.text, x + w / 2, y + h + px(8 + 10), { style = "label", align = "center", w = column - px(4) })
        self:hit(x, y, w, h + caption, function()
            G_reader_settings:saveSetting("kaft_tap_targets", layout.id)
            if self.on_change then self.on_change() end
            self:redraw("ui")
        end)
    end
end

function TapTargets:onSwiped(direction)
    if direction == "east" then self:back() end
end

function TapTargets.show(on_change)
    UIManager:show(TapTargets:new{ on_change = on_change }, "ui")
end

return TapTargets
