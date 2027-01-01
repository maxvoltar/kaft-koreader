--[[--
Full-screen Kaft list: header with a back arrow, rows that scroll on swipe.

Levels are stacked inside one page: `push` opens a deeper one, Back returns.
A level: { title, value (or a function), rows = function(page) return {...} end, right, empty = {icon, title, text}, footer, crumbs,
  intro = {icon, title, text} (above the rows, which then sit at the bottom), on_button = function(page, key),
  pinned = function() return row end (a row that stays above the others),
  button = { text, tap } (stays below the rows),
  buttons = function(page) return { { text, tap }, ... } end (the same for the actions of a screen: the first one is black and
    lowest, the others are gray and above it),
  reserve = function() return px end (room kept free at the bottom),
  body = function(page) return view end (instead of rows: text like in the book, see ui/kaft/bookview) }
]]

local Panel = require("ui/kaft/panel")
local Kit = require("ui/kaft/kit")
local Rows = require("ui/kaft/rows")
local UIManager = require("ui/uimanager")
local px = Kit.px
local BUTTON_H = 72

local Page = Panel:extend{
    name = "kaft_page",
    covers_fullscreen = true,
    level = nil, -- first level
    on_close = nil,
}

function Page:setup()
    self.stack = { self.level }
end

function Page:current() return self.stack[#self.stack] end

function Page:push(level)
    table.insert(self.stack, level)
    self:refresh()
end

function Page:back()
    local level = self:current()
    if level.on_back and level.on_back(self) then return end
    if #self.stack > 1 then
        table.remove(self.stack)
        self:refresh()
    else
        self:close()
        if self.on_close then self.on_close() end
    end
end

--- Rebuilds the rows from their source and redraws.
function Page:refresh(mode)
    self:current().built = nil
    self:redraw(mode or "ui")
end

function Page:onCloseWidget()
    for _i, level in ipairs(self.stack) do
        if level.view then
            level.view:free()
            level.view = nil
        end
    end
end

-- Text in rows may be wrapped to the width of the screen.
function Page:onSetDimensions()
    for _i, level in ipairs(self.stack) do level.built = nil end
    Panel.onSetDimensions(self)
end

--- The one screen for a setting with a few values: a list to choose from. A tap sets the value and goes back.
-- options: { { text, value, desc, mark = icon, value = tag at the right }, ... }; set(value)
function Page.choices(title, options, now, set)
    return { title = title, rows = function(page)
        local rows = {}
        for i, o in ipairs(options) do
            rows[i] = { text = o[1], desc = o[3], value = o.value, mark = o.mark, radio = o[2] == now, tap = function()
                set(o[2])
                if not page.closed then page:back() end
            end }
        end
        return rows
    end }
end

--- Draws the intro in the space above the rows. Returns where the rows start.
-- Without room for all of it the icon goes first, then the words.
function Page:drawIntro(bb, intro, rows, top, bottom)
    local rows_y = bottom
    for _i, row in ipairs(rows) do rows_y = rows_y - Rows.height(row, self.w) end
    local icon, title, text = unpack(intro)
    if rows_y - top < px(200) then icon = nil end
    if rows_y - top < px(80) then return top end
    self:drawEmpty(bb, top, rows_y, icon, title, text, 400)
    Kit.divider(bb, 0, rows_y - px(1), self.w)
    return rows_y
end

--- Draws the buttons from the bottom up. Returns where the space above them ends.
function Page:drawButtons(bb, buttons, bottom)
    for i, button in ipairs(buttons) do
        -- A button row has 16 px around the button; between two buttons it is 10.
        local y = bottom - px(BUTTON_H) - (i - 1) * px(40 + 10)
        Rows.draw(self, bb, { kind = "button", strong = i == 1, text = button.text, tap = button.tap }, y)
    end
    return #buttons > 0 and bottom - px(BUTTON_H) - (#buttons - 1) * px(40 + 10) or bottom
end

--- A button on the reader itself was pressed (ui/kaft/buttons.lua). Returns true if this screen used it.
function Page:onReaderButton(key)
    local level = self:current()
    if not level.on_button then return end
    UIManager:nextTick(function()
        if not self.closed and self:current() == level then level.on_button(self, key) end
    end)
    return true
end

function Page:draw(bb)
    local level = self:current()
    if level.body and not level.view then level.view = level.body(self) end
    if not level.built then
        level.built = level.rows(self)
    end
    local rows = level.built
    if not level.first and not level.start_at then -- a long list of choices opens at the chosen one
        for i, row in ipairs(rows) do
            if row.radio then
                level.start_at = i
                break
            end
        end
    end
    bb:paintRect(0, 0, self.w, self.h, Kit.PAPER)
    self:drawStatusRow(bb)
    local value = level.value
    if type(value) == "function" then value = value() end
    self:drawHeader(bb, {
        title = level.title,
        value = value,
        left = { "chevron-left", function() self:back() end },
        right = level.right,
    })
    local top, bottom = px(Panel.HEADER_H), self.h - (level.footer and px(40) or level.crumbs and px(57) or 0)
    bottom = bottom - (level.reserve and level.reserve() or 0) -- a keyboard over the bottom
    if level.pinned then top = top + Rows.draw(self, bb, level.pinned(), top) end
    if level.button then
        bottom = bottom - px(BUTTON_H)
        Rows.draw(self, bb, { kind = "button", text = level.button.text, tap = level.button.tap }, bottom)
        Kit.divider(bb, 0, bottom, self.w)
    end
    if level.buttons then bottom = self:drawButtons(bb, level.buttons(self), bottom) end
    if level.crumbs then self:drawCrumbs(bb, bottom, self.h - bottom, level.crumbs(self)) end
    if level.view then
        level.view:draw(bb, top, bottom, self.w)
        return
    end
    if #rows == 0 and level.empty then
        self:drawEmpty(bb, top, bottom, unpack(level.empty))
        return
    end
    if level.intro then top = self:drawIntro(bb, level.intro, rows, top, bottom) end
    local last = Rows.lastFirst(rows, self.w, bottom - top)
    if level.start_at then -- open with this row in view
        level.first = math.max(1, level.start_at - 2)
        level.start_at = nil
    end
    level.first = math.min(math.max(level.first or 1, 1), last)
    level.shown = Rows.scrolled(self, bb, rows, level.first, top, bottom)
    level.last_first = last
    if level.footer then
        Kit.text(bb, level.footer, self.w / 2, self.h - px(20),
            { style = "value", align = "center", w = self.w - px(32) })
    end
end

function Page:onSwiped(direction, distance)
    local level = self:current()
    if direction == "east" then
        self:back()
        return
    end
    if level.view then
        if (direction == "north" or direction == "south") and level.view:scroll(direction == "north", distance) then
            self:redraw("ui")
        end
        return
    end
    if not level.last_first then return end
    local n = level.shown
    if distance > 0 then
        n = math.min(math.max(math.floor(distance / px(57)), 1), level.shown)
    end
    local first = level.first
    if direction == "north" then
        first = math.min(first + n, level.last_first)
    elseif direction == "south" then
        first = math.max(first - n, 1)
    end
    if first ~= level.first then
        level.first = first
        self:redraw("ui")
    end
end

return Page
