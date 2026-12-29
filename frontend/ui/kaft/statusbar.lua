--[[--
Kaft's reader status bar: battery, clock, title and book progress over a
progress bar split into chapters. Stands in for the footer's own content.
]]

local Device = require("device")
local Geom = require("ui/geometry")
local Kit = require("ui/kaft/kit")
local Panel = require("ui/kaft/panel")
local Screen = Device.screen
local StatusLine = require("ui/kaft/statusline")
local Widget = require("ui/widget/widget")
local datetime = require("datetime")
local px = Kit.px

local StatusBar = Widget:extend{
    footer = nil,
    MARGIN = px(8), -- above and below
    -- pages (book progress): "off", "chapter" or "book"; unit: shown as "pages" or "percent"; clock: "left", "right" or "off"
    defaults = { battery = true, clock = "left", title = "book", pages = "book", unit = "pages", bar = "book", marks = true, thickness = 4 },
}

function StatusBar.settings()
    local s = G_reader_settings:readSetting("kaft_status_bar", {})
    for key, value in pairs(StatusBar.defaults) do
        if s[key] == nil then s[key] = value end
    end
    -- These two were switches before.
    if type(s.clock) == "boolean" then s.clock = s.clock and "left" or "off" end
    if type(s.pages) == "boolean" then s.pages = s.pages and "book" or "off" end
    -- The book percentage was a switch next to the page numbers. Only one of the two shows now: the
    -- percentage carries over when it stood alone, else the page numbers stay.
    if s.percent ~= nil then
        if s.percent and s.pages == "off" then s.pages, s.unit = "book", "percent" end
        s.percent = nil
    end
    return s
end

function StatusBar:hasText(s)
    return s.battery or s.clock ~= "off" or s.title ~= "off" or s.pages ~= "off"
end

function StatusBar:getSize()
    local s = StatusBar.settings()
    local text, bar = self:hasText(s), s.bar ~= "off"
    local h = 0
    if text then h = h + px(18) end
    if bar then h = h + px(s.thickness) end
    if text and bar then h = h + px(6) end
    if h > 0 then h = h + 2 * StatusBar.MARGIN end
    return Geom:new{ w = Screen:getWidth(), h = h }
end

--- The page's number in its chapter, and how many pages the chapter has.
function StatusBar.chapterPage(ui, pageno)
    local pages = ui.toc:getChapterPageCount(pageno) or ui.document:getPageCount()
    return (ui.toc:getChapterPagesDone(pageno) or pageno - 1) + 1, pages
end

-- Where the chapters start, as fractions of the book.
function StatusBar:marks()
    local footer = self.footer
    local toc = footer.ui.toc
    if not toc or not footer.pages or footer.pages < 2 then return end
    local marks = {}
    for _, page in ipairs(toc:getTocTicksFlattened() or {}) do
        if page > 1 then table.insert(marks, (page - 1) / footer.pages) end
    end
    return marks
end

function StatusBar:paintTo(bb, x, y)
    local size = self:getSize()
    self.dimen = Geom:new{ x = x, y = y, w = size.w, h = size.h }
    self.status_slot = nil
    if size.h == 0 then return end
    local footer, s = self.footer, StatusBar.settings()
    bb:paintRect(x, y, size.w, size.h, Kit.PAPER)
    local pad, gap = px(8), px(8)
    local inset = pad + px(2) -- of the words: the bar's round ends make it look shorter
    local left, right = x + inset, x + size.w - inset
    local top = y + StatusBar.MARGIN

    if self:hasText(s) then
        local cy = top + px(9)
        local style = { style = "caption" }
        local start, stop = left, right
        if s.battery and Device:hasBattery() then
            local powerd = Device:getPowerDevice()
            left = left + Kit.icon(bb, Panel.batteryIcon(powerd), left, top, 18)
            if Panel.showBatteryPercent(true) then
                left = left + px(4) + Kit.text(bb, powerd:getCapacity() .. "%", left + px(4), cy, style)
            end
            left = left + gap
        end
        local clock = datetime.secondsToHour(os.time(), G_reader_settings:isTrue("twelve_hour_clock"))
        if s.clock == "left" then
            left = left + Kit.text(bb, clock, left, cy, style) + gap
        end
        if s.pages ~= "off" and s.unit == "percent" and footer.pageno and footer.pages then
            local fraction = s.pages == "chapter" and footer:getChapterProgress(true) or footer:getBookProgress()
            right = right - Kit.text(bb, math.floor(fraction * 100 + 0.5) .. "%", right, cy,
                { style = "caption", align = "right" }) - gap
        elseif s.pages ~= "off" and footer.pageno and footer.pages then
            local page, pages = footer.pageno, footer.pages
            if s.pages == "chapter" then page, pages = StatusBar.chapterPage(footer.ui, page) end
            for _i, part in ipairs({ { pages }, { " / ", Kit.SECONDARY }, { page } }) do
                right = right - Kit.text(bb, tostring(part[1]), right, cy,
                    { style = "caption", color = part[2], align = "right" })
            end
            right = right - gap
        end
        if s.clock == "right" then
            right = right - Kit.text(bb, clock, right, cy, { style = "caption", align = "right" }) - gap
        end
        local title
        if s.title == "book" then
            title = footer.ui.doc_props and footer.ui.doc_props.display_title
        elseif s.title == "chapter" and footer.ui.toc and footer.pageno then
            title = footer.ui.toc:getTocTitleByPage(footer.pageno)
        end
        local room = right - left
        self.status_slot = StatusLine.place(left, top, math.max(room, 0), start, stop - start)
        if title and title ~= "" and room > px(24) then
            local w = math.min(Kit.textWidth(title, "caption"), room)
            local tx = left
            if (left > start) == (right < stop) then -- centred when both sides match
                tx = math.max(left, math.min(math.floor((start + stop - w) / 2), right - w))
            elseif left > start then
                tx = right - w
            end
            Kit.text(bb, title, tx, cy, { style = "caption", w = room })
        end
        top = top + px(18 + 6)
    end
    if s.bar ~= "off" and footer.pageno and footer.pages then
        local fraction = s.bar == "chapter" and footer:getChapterProgress(true) or footer:getBookProgress()
        Kit.progress(bb, x + pad, top, size.w - 2 * pad, px(s.thickness), fraction, s.bar == "book" and s.marks and self:marks() or nil)
    end
end

return StatusBar
