--[[--
A clock that fills the sleep screen: hours above minutes, plain or cut out of the book's cover.

The device wakes up every minute to redraw what changed. While it is awake a timer does that;
the Kindle and Kobo ask `wakeIn` for their alarm right before they fall asleep, and call `woke` after it.
]]

local Blitbuffer = require("ffi/blitbuffer")
local ClockDigits = require("ui/kaft/clockdigits")
local Device = require("device")
local Geom = require("ui/geometry")
local Insets = require("ui/kaft/insets")
local RenderImage = require("ui/renderimage")
local UIManager = require("ui/uimanager")
local Widget = require("ui/widget/widget")
local logger = require("logger")
local Screen = Device.screen

local SleepClock = Widget:extend{
    width = nil,
    height = nil,
    cover = nil, -- the book's cover; freed here
    dark = false,
    window = nil, -- the sleep screen this clock is in
    running = nil, -- the clock on screen, if any
}

-- The design: 32 around and between the digits on a screen 556 wide
local MARGIN = 32 / 556

--- Which devices wake up for the clock: those that can set a wake alarm (Kindle, Kobo).
function SleepClock.isSupported()
    if Device:isEmulator() then return true end
    return (Device:isKindle() or Device:isKobo()) and Device.wakeup_mgr ~= nil
end

function SleepClock:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = self.width, h = self.height }
    local gap = math.floor(self.width * MARGIN + 0.5)
    self.gap = gap
    self.digit_w = math.floor((self.width - 3 * gap) / 2)
    self.digit_h = math.floor((self.height - 3 * gap) / 2)
    self.canvas = Blitbuffer.new(self.width, self.height, Blitbuffer.TYPE_BB8)
    self.canvas:fill(self.dark and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_WHITE)
    self.shown = {}
    self:prepareCover()
    self:update()
    self.timer = function() self:tick() end
end

--- The cover in gray, filling the area of the digits.
function SleepClock:prepareCover()
    local cover = self.cover
    self.cover = nil
    if not cover then return end
    local w, h = 2 * self.digit_w + self.gap, 2 * self.digit_h + self.gap
    local scale = math.max(w / cover:getWidth(), h / cover:getHeight())
    local sw, sh = math.max(w, math.ceil(cover:getWidth() * scale)), math.max(h, math.ceil(cover:getHeight() * scale))
    local scaled = RenderImage:scaleBlitBuffer(cover, sw, sh, true)
    self.art = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
    self.art:blitFrom(scaled, 0, 0, math.floor((sw - w) / 2), math.floor((sh - h) / 2), w, h)
    scaled:free()
    -- Tones close to the background move away from it, so the digits keep their edges. The rest stays.
    for y = 0, h - 1 do
        local row = self.art:getPixelP(0, y)
        for x = 0, w - 1 do
            local v = row[x].a
            if self.dark then
                if v < 96 then row[x].a = 48 + v / 2 end
            elseif v > 160 then
                row[x].a = 160 + (v - 160) / 2
            end
        end
    end
end

local function now()
    local t = os.date("*t", os.time())
    local hour = t.hour
    if G_reader_settings:isTrue("twelve_hour_clock") then hour = (hour + 11) % 12 + 1 end
    return { math.floor(hour / 10), hour % 10, math.floor(t.min / 10), t.min % 10 }, t
end

--- Draws the digits that changed; returns the part of the screen they cover.
function SleepClock:update()
    local digits, t = now()
    local region
    for i, digit in ipairs(digits) do
        if self.shown[i] ~= digit then
            self.shown[i] = digit
            local x = self.gap + (i - 1) % 2 * (self.digit_w + self.gap)
            local y = self.gap + math.floor((i - 1) / 2) * (self.digit_h + self.gap)
            self:drawDigit(digit, x, y)
            local box = Geom:new{ x = x, y = y, w = self.digit_w, h = self.digit_h }
            region = region and region:combine(box) or box
        end
    end
    return region, t
end

function SleepClock:drawDigit(digit, x, y)
    local mask = ClockDigits.mask(digit, self.digit_w, self.digit_h)
    local paper, ink = self.dark and 0 or 255, self.dark and 255 or 0
    for dy = 0, self.digit_h - 1 do
        local from, to = mask:getPixelP(0, dy), self.canvas:getPixelP(x, y + dy)
        local art = self.art and self.art:getPixelP(x - self.gap, y - self.gap + dy)
        for dx = 0, self.digit_w - 1 do
            local color = art and art[dx].a or ink
            to[dx].a = math.floor(paper + (color - paper) * from[dx].a / 255 + 0.5)
        end
    end
    mask:free()
end

function SleepClock:getSize() return self.dimen end

function SleepClock:paintTo(bb, x, y)
    if Screen.sw_dithering then
        bb:ditherblitFrom(self.canvas, x, y, 0, 0, self.width, self.height)
    else
        bb:blitFrom(self.canvas, x, y, 0, 0, self.width, self.height)
    end
    -- Night mode turns the whole screen around; light and dark stay what was chosen.
    if Screen.night_mode then bb:invertRect(x, y, self.width, self.height) end
end

--- Starts following the time, in the given window.
function SleepClock:start(window)
    self.window = window
    SleepClock.running = self
    -- The digits stay inside the screen offset; the background goes on to the edges of the panel,
    -- which are white already (black in night mode).
    if self.dark ~= (Screen.night_mode == true) then
        self.edges = true
        Insets.fillEdges(Blitbuffer.COLOR_BLACK)
    end
    UIManager:scheduleIn(61 - os.time() % 60, self.timer)
end

function SleepClock:stop()
    UIManager:unschedule(self.timer)
    if SleepClock.running == self then SleepClock.running = nil end
end

function SleepClock:tick()
    if SleepClock.running ~= self then return end
    local hour = self.shown[2]
    local region, t = self:update()
    if region then
        -- Once an hour the whole screen is refreshed, against ghosting.
        local full = self.shown[2] ~= hour
        UIManager:setDirty(self.window, full and "full" or "ui", not full and region or nil, true)
        UIManager:forceRePaint()
        logger.info(string.format("Kaft clock: %02d:%02d:%02d, battery %d%%", t.hour, t.min, t.sec,
            Device:hasBattery() and Device:getPowerDevice():getCapacity() or 0))
    end
    UIManager:unschedule(self.timer)
    UIManager:scheduleIn(61 - os.time() % 60, self.timer)
end

--- Seconds until the device has to be awake again, or nil without a clock.
-- delay: seconds it still takes to fall asleep. An alarm that rings before that is lost, so that minute is skipped.
function SleepClock.wakeIn(delay)
    if not SleepClock.running then return end
    local seconds = 60 - os.time() % 60
    if seconds < (tonumber(delay) or 10) + 5 then seconds = seconds + 60 end
    return seconds
end

--- The device woke up, by itself or not.
function SleepClock.woke()
    if SleepClock.running then SleepClock.running:tick() end
end

function SleepClock:free()
    self:stop()
    if self.edges then
        self.edges = nil
        Insets.fillEdges(Blitbuffer.COLOR_WHITE)
    end
    if self.canvas then self.canvas:free() end
    if self.art then self.art:free() end
    self.canvas, self.art = nil, nil
end
SleepClock.onCloseWidget = SleepClock.free

return SleepClock
