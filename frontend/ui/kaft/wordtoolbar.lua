--[[--
Shown after holding a word: three tiles to do something with it, and two handles to select more or less.

The bar sits at the bottom, or at the top when the selection reaches down to it. Bar and handles are
hidden while a handle is dragged, so the text under them can be read.
]]

local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local Kit = require("ui/kaft/kit")
local Panel = require("ui/kaft/panel")
local UIManager = require("ui/uimanager")
local _ = require("gettext")
local Screen = Device.screen
local px = Kit.px

local WordToolbar = Panel:extend{
    name = "kaft_word_toolbar",
    alpha = 0.99, -- the page shows around it
    highlight = nil, -- ReaderHighlight, with its selected_text
    HANDLE = 40,
}

function WordToolbar:setup()
    if Device:isTouchDevice() then
        local rate = G_reader_settings:readSetting("hold_pan_rate") or (Screen.low_pan_rate and 5.0 or 30.0)
        local function full() return Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() } end
        self.ges_events.KaftPan = { GestureRange:new{ ges = "pan", rate = rate, range = full } }
        self.ges_events.KaftHoldPan = { GestureRange:new{ ges = "hold_pan", rate = rate, range = full } }
    end
    self:readSelection()
end

-- The selection -------------------------------------------------------------

--- Remembers where the selection is on the screen. Scanned pages and the like may not tell.
function WordToolbar:readSelection()
    local h = self.highlight
    local selected, boxes = h.selected_text, {}
    local found = selected.sboxes
    if h.ui.rolling and selected.pos0 and selected.pos1 then
        -- For a word split over two lines KOReader gives one box around both; here each line has its own.
        local lines = h.ui.document:getScreenBoxesFromPositions(selected.pos0, selected.pos1, true)
        if lines and #lines > 0 then found = lines end
    end
    for _i, box in ipairs(found or {}) do
        local on_screen = box
        if h.ui.paging then
            on_screen = h.hold_pos and h.view:pageToScreenTransform(h.hold_pos.page, box)
        end
        if on_screen then table.insert(boxes, on_screen) end
    end
    self.boxes = boxes
    self.area = #boxes > 0 and Geom.boundingBox(boxes) or nil
    -- Hebrew and Arabic start at the right.
    self.rtl = selected.text and selected.text:find("[\214-\219][\128-\191]") ~= nil
end

local function within(pos, x, y, w, h)
    return pos.x >= x and pos.x < x + w and pos.y >= y and pos.y < y + h
end

--- The handle at one end: its square, and the point in the text that it holds.
function WordToolbar:handle(which)
    local first, last = self.boxes[1], self.boxes[#self.boxes]
    if not first or self.highlight.selected_text.is_extended then return end
    -- Selections over several pages: an end that is elsewhere can't be dragged, nor be kept in place.
    if first.y < 0 or last.y + last.h > self.h then return end
    local box = which == "start" and first or last
    local left = (which == "start") ~= self.rtl
    local size = px(self.HANDLE)
    local margins = self.highlight.ui.rolling and self.highlight.ui.document:getPageMargins() or { left = 0, right = 0 }
    local from, to = margins.left, self.w - margins.right - size
    -- Where it doesn't fit between the word and the page's margin it is mirrored, so its square corner still touches the word.
    local x, beside_left = left and box.x - size or box.x + box.w, left
    if left and x < from then
        x, beside_left = box.x, false
    elseif not left and x > to then
        x, beside_left = box.x + box.w - size, true
    end
    local inset = math.min(box.w, box.h) / 4
    return {
        which = which, left = beside_left, size = size,
        x = math.max(from, math.min(math.floor(x), to)),
        y = math.floor(which == "start" and box.y - size or box.y + box.h),
        point = { x = left and box.x + inset or box.x + box.w - inset, y = box.y + box.h / 2 },
    }
end

function WordToolbar:select(from, to)
    local h = self.highlight
    return h.ui.document:getTextFromPositions(h.view:screenToPageTransform(Geom:new{ x = from.x, y = from.y, w = 0, h = 0 }),
        h.view:screenToPageTransform(Geom:new{ x = to.x, y = to.y, w = 0, h = 0 }))
end

function WordToolbar:grab(pos)
    if self.bar and within(pos, 0, self.bar.y, self.w, self.bar.h) then return end
    local slack = px(8)
    for _i, which in ipairs({ "end", "start" }) do
        local handle = self:handle(which)
        if handle and within(pos, handle.x - slack, handle.y - slack, handle.size + 2 * slack, handle.size + 2 * slack) then
            self.drag = {
                fixed = self:handle(which == "end" and "start" or "end").point,
                to = handle.point,
                dx = handle.point.x - pos.x, dy = handle.point.y - pos.y,
            }
            self:redraw("ui")
            return true
        end
    end
end

function WordToolbar:dragTo(pos)
    local h, drag = self.highlight, self.drag
    local to = {
        x = math.max(0, math.min(pos.x + drag.dx, self.w - 1)),
        y = math.max(0, math.min(pos.y + drag.dy, self.h - 1)),
    }
    local paging_point = h.ui.paging and h.view:screenToPageTransform(Geom:new{ x = to.x, y = to.y, w = 0, h = 0 })
    if h.ui.paging and not (paging_point and paging_point.page == h.hold_pos.page) then return end
    local selected = self:select(drag.fixed, to)
    if not (selected and selected.pos0 and selected.sboxes and #selected.sboxes > 0) then
        -- No text there. Looking for it cleared the marks on the page, so put them back.
        self:select(drag.fixed, drag.to)
        return
    end
    drag.to = to
    if selected.text == h.selected_text.text then return end
    local before = self.area
    h.selected_text = selected
    h.is_word_selection = false
    if h.ui.paging then h.view.highlight.temp[h.hold_pos.page] = selected.sboxes end
    self:readSelection()
    local region = before and self.area and Geom.boundingBox({ before, self.area }) or self.area
    UIManager:setDirty(h.dialog, "ui", region)
end

function WordToolbar:drop(pos)
    if pos then self:dragTo(pos) end
    self.drag = nil
    UIManager:setDirty(self.highlight.dialog, "ui")
end

-- Touches -------------------------------------------------------------------

function WordToolbar:onKaftHold(_, ges)
    if self:grab(ges.pos) or self.bar and within(ges.pos, 0, self.bar.y, self.w, self.bar.h) then return true end
    -- Another word: start over there. The rest of this touch goes to the page.
    local highlight = self.highlight
    self:dismiss()
    highlight:onHold(nil, ges)
    return true
end

function WordToolbar:onKaftPan(_, ges)
    if not self.drag and not self.panning then self:grab(ges.start_pos or ges.pos) end
    self.panning = true
    if self.drag then self:dragTo(ges.pos) end
    return true
end
function WordToolbar:onKaftHoldPan(_, ges)
    if self.drag then self:dragTo(ges.pos) end
    return true
end

function WordToolbar:onKaftPanRelease(_, ges)
    self.panning = nil
    if self.drag then self:drop(ges.pos) end
    return true
end
WordToolbar.onKaftHoldRelease = WordToolbar.onKaftPanRelease

function WordToolbar:onKaftSwipe(_, ges)
    local panned = self.panning
    self.panning = nil
    -- A quick flick may not have been a pan first.
    if self.drag or not panned and self:grab(ges.pos) then
        self:drop(ges.end_pos or nil)
    else
        self:dismiss()
    end
    return true
end

function WordToolbar:onOutside() self:dismiss() end
function WordToolbar:back() self:dismiss() end
function WordToolbar:onKaftNext() self:dismiss() return true end
WordToolbar.onKaftPrev = WordToolbar.onKaftNext
-- The text moves when the screen turns.
function WordToolbar:onSetDimensions() self:dismiss() end

function WordToolbar:dismiss()
    if self.closed then return end
    self.closed = true
    UIManager:close(self, "ui")
    self.highlight:onClose()
end

function WordToolbar:onCloseWidget() self.closed = true end

-- Drawing -------------------------------------------------------------------

function WordToolbar:draw(bb)
    self.bar = nil
    if self.drag then return end
    local start, finish = self:handle("start"), self:handle("end")
    for _i, handle in ipairs({ start or false, finish or false }) do
        if handle then
            local half = math.floor(handle.size / 2)
            Kit.plate(bb, handle.x, handle.y, handle.size, handle.size, self.HANDLE / 2, Kit.INK)
            -- The corner that touches the word is square.
            bb:paintRect(handle.x + (handle.left and handle.size - half or 0),
                handle.y + (handle.which == "start" and handle.size - half or 0), half, half, Kit.INK)
            self:hit(handle.x, handle.y, handle.size, handle.size, function() end)
        end
    end
    for _i, box in ipairs(self.boxes) do
        self:hit(box.x, box.y, box.w, box.h, function() end)
    end

    local tiles = self:tiles()
    local height = self:tileGridHeight(tiles)
    local at_top = false
    if self.area then
        local slack = start and px(self.HANDLE) or 0
        local under_bottom = self.area.y + self.area.h + slack - (self.h - height)
        local under_top = height - (self.area.y - slack)
        at_top = under_bottom > 0 and under_top < under_bottom
    end
    self.bar = { y = at_top and 0 or self.h - height, h = height }
    self:drawTileGrid(bb, tiles, self.bar.y)
    Kit.divider(bb, 0, at_top and height or self.bar.y - px(1), self.w)
end

function WordToolbar:tiles()
    local h = self.highlight
    local bookmark = h.ui.bookmark
    return {
        { icon = "book", text = _("Look up"), tap = function()
            h:lookupDict()
            h:onClose(true) -- the dictionary clears the selection when it closes
        end },
        { icon = "clippings", text = _("Add clipping"), tap = function() h:showHighlightPrompt() end },
        { icon = "bookmarks", text = _("Add bookmark"), tap = function()
            self:dismiss()
            if not bookmark:isPageBookmarked() then bookmark:onToggleBookmark() end
        end },
    }
end

return WordToolbar
