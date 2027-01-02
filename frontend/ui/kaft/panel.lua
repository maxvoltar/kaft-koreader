--[[--
Base of every Kaft screen, sheet and panel.

A panel draws itself in `draw(bb)` and calls `hit` for whatever can be touched,
so what you see and what reacts always match.
]]

local Device = require("device")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local Kit = require("ui/kaft/kit")
local NetworkMgr = require("ui/network/manager")
local StatusLine = require("ui/kaft/statusline")
local UIManager = require("ui/uimanager")
local datetime = require("datetime")
local T = require("ffi/util").template
local _ = require("gettext")
local Screen = Device.screen
local px = Kit.px

local Panel = InputContainer:extend{
    name = "kaft_panel",
    disable_double_tap = true,
    STATUS_H = 42,
    HEADER_H = 91,
}

function Panel:init()
    self.hits = {}
    if Device:isTouchDevice() then
        local function full() return Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() } end
        for event, ges in pairs({ Tap = "tap", Hold = "hold", Swipe = "swipe", Pan = "pan",
                                  PanRelease = "pan_release", HoldRelease = "hold_release" }) do
            self.ges_events["Kaft" .. event] = { GestureRange:new{ ges = ges, range = full } }
        end
    end
    if Device:hasKeys() then
        self.key_events.KaftBack = { { Device.input.group.Back } }
        self.key_events.KaftNext = { { Device.input.group.PgFwd } }
        self.key_events.KaftPrev = { { Device.input.group.PgBack } }
        self.key_events.KaftMenu = { { "Menu" } }
    end
    self:measure()
    self:setup()
end

function Panel:measure()
    self.w, self.h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = self.w, h = self.h }
end

function Panel:setup() end
function Panel:draw(bb) end -- luacheck: ignore 212

function Panel:paintTo(bb)
    self.hits = {}
    self.status_slot = nil
    self:draw(bb)
end

--- Registers a touch area. opts: hold (function), drag (function called with each x)
function Panel:hit(x, y, w, h, tap, opts)
    table.insert(self.hits, { x = x, y = y, w = w, h = h, tap = tap, opts = opts or {} })
end

function Panel:hitAt(pos, what)
    for i = #self.hits, 1, -1 do
        local r = self.hits[i]
        if pos.x >= r.x and pos.x < r.x + r.w and pos.y >= r.y and pos.y < r.y + r.h
                and (not what or r[what] or r.opts[what]) then
            return r
        end
    end
end

--- Redraws the panel; region is the part of the screen that changed.
function Panel:redraw(mode, region)
    UIManager:setDirty(self, mode or "ui", region)
end

function Panel:close(mode)
    self.closed = true
    UIManager:close(self, mode or "ui")
end

function Panel:onKaftTap(_, ges)
    local r = self:hitAt(ges.pos, "tap")
    if r then
        r.tap(ges.pos)
    else
        self:onOutside(ges.pos)
    end
    return true
end

function Panel:onKaftHold(_, ges)
    local r = self:hitAt(ges.pos, "hold")
    if r then r.opts.hold(ges.pos) end
    return true
end

function Panel:onKaftHoldRelease() return true end

function Panel:onKaftPan(_, ges)
    if not self.dragging then
        local start = ges.start_pos or ges.pos
        local r = self:hitAt(start, "drag")
        self.dragging = r or { opts = {} }
    end
    if self.dragging.opts.drag then self.dragging.opts.drag(ges.pos.x, false) end
    return true
end

function Panel:onKaftPanRelease(_, ges)
    local r = self.dragging
    self.dragging = nil
    if r and r.opts.drag then r.opts.drag(ges.pos.x, true) end
    return true
end

function Panel:onKaftSwipe(_, ges)
    local r = self.dragging
    self.dragging = nil
    if not (r and r.opts.drag) then
        r = self:hitAt(ges.pos, "drag")
    end
    if r and r.opts.drag and (ges.direction == "east" or ges.direction == "west") then
        local end_x = ges.end_pos and ges.end_pos.x
            or ges.pos.x + (ges.direction == "east" and ges.distance or -ges.distance)
        r.opts.drag(end_x, true)
        return true
    end
    self:onSwiped(ges.direction, ges.distance, ges.pos)
    return true
end

function Panel:onSwiped() end
function Panel:onOutside() end
function Panel:onKaftBack() self:back() return true end
function Panel:onKaftNext() self:onSwiped("north", 0, { x = 0, y = 0 }) return true end
function Panel:onKaftPrev() self:onSwiped("south", 0, { x = 0, y = 0 }) return true end
function Panel:back() self:close() end

-- The Menu button opens the control panel, as the swipe from the top edge does. In a book it opens the reader menu.
function Panel:onKaftMenu()
    require("ui/kaft/controlpanel").show()
    return true
end

-- The Home button goes home from every screen, as the swipe from the bottom edge does.
function Panel:onHome()
    require("ui/kaft/edgeswipe").goHome()
    return true
end

-- The screen was rotated or resized.
function Panel:onSetDimensions()
    self:measure()
    self:redraw("full")
end

-- The reader was turned. The library or the book below turns the picture after this, and tells nobody else.
function Panel:onSetRotationMode()
    local before = Screen:getRotationMode()
    UIManager:nextTick(function()
        if Screen:getRotationMode() ~= before then UIManager:broadcastEvent(Event:new("KaftTurned")) end
    end)
end
function Panel:onKaftTurned() self:onSetDimensions() end

-- The cable went in or out, or Wi-Fi came or went: only the status row changes, so only that part is refreshed.
function Panel:onCharging()
    if not self.status_slot or Device.screen_saver_mode then return end -- no status row, or asleep
    self:redraw("ui", Geom:new{ x = 0, y = 0, w = self.w, h = px(Panel.STATUS_H) })
end
Panel.onNotCharging = Panel.onCharging
Panel.onNetworkConnecting = Panel.onCharging
Panel.onNetworkNotFound = Panel.onCharging
Panel.onNetworkConnected = Panel.onCharging
Panel.onNetworkDisconnected = Panel.onCharging

-- Shared bands --------------------------------------------------------------

local function batteryIcon(powerd)
    if powerd:isCharging() then return "battery-charging" end
    local c = powerd:getCapacity()
    return c > 87 and "battery-100" or c > 62 and "battery-75" or c > 37 and "battery-50"
        or c > 12 and "battery-25" or "battery-00"
end
Panel.batteryIcon = batteryIcon

--- The Wi-Fi icon for a signal quality (0 to 100): the weaker the signal, the more of it is gray.
-- The steps are about -60, -70 and -80 dBm, as in Kaft for CrossPoint.
function Panel.wifiSignalIcon(quality)
    return quality >= 66 and "wifi-100" or quality >= 50 and "wifi-66" or quality >= 30 and "wifi-33" or "wifi-00"
end

local signal_quality, signal_time

-- Only looks at the signal when a status row is drawn anyway, and at most twice a minute.
-- All gray, the weakest signal, is also for looking for a network or joining one.
local function wifiIcon()
    if not NetworkMgr:isWifiOn() or not NetworkMgr:isConnected() then
        signal_time = nil
        return (NetworkMgr.pending_connection or NetworkMgr.looking) and "wifi-00" or "wifi-off"
    end
    local now = os.time()
    if not signal_time or math.abs(now - signal_time) >= 30 then
        signal_quality, signal_time = NetworkMgr:getSignalQuality(), now
    end
    return signal_quality and Panel.wifiSignalIcon(signal_quality) or "wifi-100"
end

--- Battery, clock and Wi-Fi along the top.
--- Whether the battery's percentage goes next to its icon: "always", "library" (not while reading) or "never".
function Panel.showBatteryPercent(reading)
    local show = G_reader_settings:readSetting("kaft_battery_percent") or "always"
    return show == "always" or show == "library" and not reading
end

--- Redraws the status row when the minute changes, or the clock would show when the screen was last drawn.
-- Every drawing of the row starts the wait again. Under another screen nothing is redrawn.
function Panel:followClock()
    self.next_minute = self.next_minute or function()
        if not UIManager:isWidgetShown(self) then return end
        if UIManager:getTopmostVisibleWidget() == self then self:onCharging() end
        self:followClock()
    end
    UIManager:unschedule(self.next_minute)
    UIManager:scheduleIn(61 - os.time() % 60, self.next_minute)
end

function Panel:drawStatusRow(bb)
    self.status_slot = StatusLine.header()
    self:followClock()
    local pad, top, icon = px(18), px(16), px(18)
    local cy = top + math.floor(icon / 2)
    if Device:hasBattery() then
        local powerd = Device:getPowerDevice()
        local w = Kit.icon(bb, batteryIcon(powerd), pad, top, 18)
        if Panel.showBatteryPercent() then
            Kit.text(bb, powerd:getCapacity() .. "%", pad + w + px(4), cy, { style = "caption" })
        end
    end
    Kit.text(bb, datetime.secondsToHour(os.time(), G_reader_settings:isTrue("twelve_hour_clock")),
        self.w / 2, cy, { style = "caption", align = "center" })
    local right = self.w - pad - icon
    if Screen.night_mode then
        Kit.icon(bb, "moon", right, top, 18)
        right = right - icon - px(8)
    end
    if Device:hasWifiToggle() then
        Kit.icon(bb, wifiIcon(), right, top, 18)
    end
end

--- Title row under the status row.
-- opts: title, left = {icon, fn}, right = { {icon, fn} or {text = , tap = } or "|", ... } left to right, center, value, divider
function Panel:drawHeader(bb, opts)
    local y, box = px(Panel.STATUS_H), px(40)
    local cy = y + math.floor(box / 2)
    local inset = math.floor((box - px(24)) / 2)
    local x = px(16)
    if opts.left then
        Kit.icon(bb, opts.left[1], px(8) + inset, y + inset, 24)
        if opts.left[2] then
            self:hit(0, y - px(4), px(52), box + px(8), opts.left[2])
        end
        x = px(52)
    end
    local right = self.w - px(8)
    for i = #(opts.right or {}), 1, -1 do
        local item = opts.right[i]
        if item == "|" then
            -- One screen px thicker than the other lines: this short one reads lighter.
            local line = px(1) + 1
            right = right - px(8) - line
            bb:paintRect(right, cy - px(12), line, px(24), Kit.DIVIDER)
            right = right - px(8)
        elseif item.text then
            right = right - px(8)
            local w = Kit.text(bb, item.text, right, cy,
                { style = "heading", color = Kit.STRONG, align = "right", w = math.floor(self.w / 2) })
            self:hit(right - w - px(16), y - px(4), w + px(32), box + px(8), item.tap)
            right = right - w - px(8)
        else
            right = right - box
            Kit.icon(bb, item[1], right + inset, y + inset, 24)
            self:hit(right, y - px(4), box, box + px(8), item[2])
        end
    end
    if opts.value then
        right = self.w - px(16)
        right = right - Kit.text(bb, opts.value, right, cy,
            { style = "heading", color = Kit.SECONDARY, align = "right", w = math.floor(self.w / 2) }) - px(12)
    end
    if opts.center then
        local room = 2 * math.min(self.w / 2 - x, right - self.w / 2)
        Kit.text(bb, opts.title, self.w / 2, cy, { style = "title", align = "center", w = math.floor(room) })
    else
        Kit.text(bb, opts.title, x, cy, { style = "title", w = right - x })
    end
    if opts.divider ~= false then
        Kit.divider(bb, 0, px(Panel.HEADER_H) - px(1), self.w)
    end
end

--- Three way switch and the like: outer corners round, 2 px gaps. A label can be { icon = name }.
function Panel:drawSegments(bb, x, y, w, labels, current, fn)
    local gap, h, n = px(2), px(40), #labels
    for i, label in ipairs(labels) do
        local x0 = x + math.floor((w + gap) * (i - 1) / n)
        local x1 = x + math.floor((w + gap) * i / n) - gap
        local on = i == current
        local side = n == 1 and nil or i == 1 and "left" or i == n and "right" or "none"
        Kit.plate(bb, x0, y, x1 - x0, h, 8, on and Kit.INK or Kit.PLATE, side)
        local color, mid = on and Kit.PAPER or Kit.INK, math.floor((x0 + x1) / 2)
        if type(label) == "table" then
            Kit.icon(bb, label.icon, mid - px(12), y + px(8), 24, color)
        else
            Kit.text(bb, label, mid, y + h / 2, { style = "tile", color = color, align = "center", w = x1 - x0 - px(8) })
        end
        self:hit(x0, y, x1 - x0 + gap, h, function() fn(i) end)
    end
end

--- "Page N of M" with a chevron at both ends of the width, or a short "N of M" ending at `right`. Returns its left side.
function Panel:drawPager(bb, y, page, pages, go, right)
    local box, cy = px(40), y + px(20)
    local label = right and string.format("%d of %d", page, pages) or T(_("Page %1 of %2"), page, pages)
    local half = right and math.floor(Kit.textWidth(label, "tile") / 2) + px(4) or math.floor(self.w / 2) - px(8) - box
    local mid = right and right - half - box or math.floor(self.w / 2)
    Kit.text(bb, label, mid, cy, { style = "tile", align = "center" })
    for side, icon in pairs({ [-1] = "chevron-left", [1] = "chevron-right" }) do
        local x = side < 0 and mid - half - box or mid + half
        local target = page + side
        local ok = target >= 1 and target <= pages
        Kit.icon(bb, icon, x + px(8), y + px(8), 24, not ok and Kit.DIVIDER or nil)
        if ok then self:hit(x - px(12), y, box + px(12), box, function() go(target) end) end
    end
    return mid - half - box
end

--- Where you are: folder names with a triangle between them, each one to tap. Long paths lose
-- their middle folders first, then every name but the last is cut short.
-- crumbs: { text, tap }
function Panel:drawCrumbs(bb, y, h, crumbs)
    local shown = crumbs
    if #crumbs > 5 then
        shown = { crumbs[1], crumbs[2], { icon = "more", tap = crumbs[#crumbs - 2].tap }, crumbs[#crumbs - 1], crumbs[#crumbs] }
    end
    Kit.divider(bb, 0, y, self.w)
    local pad, icon = px(16), px(18)
    local joint, cy = icon + 2 * px(8), y + math.floor(h / 2)
    local room = self.w - 2 * pad
    local total, fixed, flex, widths = joint * (#shown - 1), joint * (#shown - 1), 0, {}
    for i, c in ipairs(shown) do
        widths[i] = c.icon and icon or Kit.textWidth(c.text, "label")
        total = total + widths[i]
        if c.icon or i == #shown then fixed = fixed + widths[i] else flex = flex + 1 end
    end
    local share = total > room and math.max(0, math.floor((room - fixed) / math.max(flex, 1)))
    local x = pad
    for i, c in ipairs(shown) do
        local last = i == #shown
        local w = widths[i]
        if share and not c.icon and not last then w = math.min(w, share) end
        w = math.min(w, self.w - pad - x)
        if c.icon then
            Kit.icon(bb, c.icon, x, cy - px(9), 18, Kit.SECONDARY)
        else
            Kit.text(bb, c.text, x, cy, { style = "label", w = w + 1 })
        end
        local from = i == 1 and 0 or x - math.floor(joint / 2)
        local to = last and self.w or x + w + math.floor(joint / 2)
        self:hit(from, y, to - from, h, c.tap)
        x = x + w
        if not last then
            Kit.icon(bb, "chevron-right", x + px(8), cy - px(9), 18, Kit.SECONDARY)
            x = x + joint
        end
    end
end

-- Readers of 6 inches and up.
function Panel.isLarge()
    local w, h = Screen:getWidth(), Screen:getHeight()
    local dpi = Device.display_dpi or Screen:getDPI()
    return math.sqrt(w * w + h * h) / dpi >= 5.9 -- some 6" screens measure a little less
end

-- The words of a tile, one entry per line: { text, sub }. On a large reader all on one line where that fits,
-- the gray word behind the label. Otherwise two at most: the gray word goes below, or the label breaks after its first word.
local function tileLines(tile, w)
    local inner = w - px(16)
    local text, sub = tile.text, tile.sub
    local large, width = Panel.isLarge(), Kit.textWidth(text, "tile")
    if sub then
        if large and width + px(4) + Kit.textWidth(sub, "body") <= inner then return { { text, sub } } end
        return { { text }, { nil, sub } }
    end
    if (large or w >= px(200)) and width <= inner then return { { text } } end
    local first, rest = text:match("^(%S+)%s+(.+)$")
    if first and Kit.textWidth(first, "tile") <= inner and Kit.textWidth(rest, "tile") <= inner then
        return { { first }, { rest } }
    end
    return { { text } }
end

local function onOneLine(tiles, w)
    for _i, tile in ipairs(tiles) do
        if #tileLines(tile, w) > 1 then return false end
    end
    return true
end

--- Height of tiles next to each other: square on small readers, lower on a large one with all labels on one line.
function Panel:tileHeight(tiles, w)
    return Panel.isLarge() and onOneLine(tiles, w) and px(82) or math.min(w, px(98))
end

--- Plate with an icon and a label. tile: icon, text, sub (gray), on (inverted), tap
function Panel:drawTile(bb, x, y, w, h, tile)
    local center, inner = x + w / 2, w - px(16)
    local ink = tile.on and Kit.PAPER or Kit.INK
    local gray = tile.on and Kit.PAPER or Kit.SECONDARY
    local lines, line = tileLines(tile, w), px(18)
    local ty = y + math.floor((h - px(24 + 8) - #lines * line) / 2)
    Kit.plate(bb, x, y, w, h, 8, tile.on and Kit.INK or Kit.PLATE)
    Kit.icon(bb, tile.icon, center - px(12), ty, 24, ink)
    ty = ty + px(24 + 8)
    for _i, words in ipairs(lines) do
        local text, sub = words[1], words[2]
        if text and sub then
            local tw = Kit.textWidth(text, "tile")
            local left = math.floor(center - (tw + px(4) + Kit.textWidth(sub, "body")) / 2)
            Kit.text(bb, text, left, ty + line / 2, { style = "tile", color = ink })
            Kit.text(bb, sub, left + tw + px(4), ty + line / 2, { style = "body", color = gray })
        else
            Kit.text(bb, text or sub, center, ty + line / 2, { style = "tile", color = text and ink or gray, align = "center", w = inner })
        end
        ty = ty + line
    end
    self:hit(x, y, w, h, tile.tap)
end

--- Tiles on a white band: three next to each other. A wide screen has all of them in one row, unless it is
-- a large reader where the labels would no longer fit on one line.
function Panel:tileGrid(tiles)
    local pad, gap = px(16), px(8)
    local function width(cols) return math.floor((self.w - 2 * pad - (cols - 1) * gap) / cols) end
    local cols = self.w > self.h and #tiles or 3
    if Panel.isLarge() and not onOneLine(tiles, width(cols)) then cols = 3 end
    return pad, gap, cols, width(cols), self:tileHeight(tiles, width(cols))
end

function Panel:tileGridHeight(tiles)
    local pad, gap, cols, _, h = self:tileGrid(tiles) -- luacheck: ignore 211
    return 2 * pad + math.ceil(#tiles / cols) * (h + gap) - gap
end

function Panel:drawTileGrid(bb, tiles, top)
    local pad, gap, cols, w, h = self:tileGrid(tiles)
    local height = self:tileGridHeight(tiles)
    bb:paintRect(0, top, self.w, height, Kit.PAPER)
    self:hit(0, top, self.w, height, function() end)
    for i, tile in ipairs(tiles) do
        self:drawTile(bb, pad + ((i - 1) % cols) * (w + gap), top + pad + math.floor((i - 1) / cols) * (h + gap), w, h, tile)
    end
end

--- Large icon, title and explanation in the middle of an empty screen.
-- width: the most room for the words, in design px. reserve: room kept free under the words, in px.
-- Returns where that room starts.
function Panel:drawEmpty(bb, top, bottom, icon, title, text, width, reserve)
    local size, w = px(96), math.min(self.w - px(width and 32 or 64), px(width or 300))
    local text_h = Kit.paragraphHeight(text, w, { style = "body", align = "center" })
    local title_style = { style = "title", align = "center", line = 24, lines = 2 }
    local title_h = Kit.paragraphHeight(title, w, title_style)
    local h = (icon and size + px(16) or 0) + title_h + px(4) + text_h + (reserve or 0)
    local y = top + math.floor((bottom - top - h) / 2)
    if icon then
        Kit.icon(bb, icon, (self.w - size) / 2, y, 96)
        y = y + size + px(16)
    end
    Kit.paragraph(bb, title, math.floor((self.w - w) / 2), y, w, title_style)
    Kit.paragraph(bb, text, math.floor((self.w - w) / 2), y + title_h + px(4), w,
        { style = "body", color = Kit.SECONDARY, align = "center" })
    return y + title_h + px(4) + text_h
end

return Panel
