--[[--
Text set like the open book, for a `body` of ui/kaft/page.

The book engine draws it, in a second small document with the book's own settings: font, size, weight,
word and letter spacing, line height, paragraphs, alignment, hyphenation, focus reading and margins.
From a PDF or outside a book it takes the settings a new book gets.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Configurable = require("configurable")
local CreDocument = require("document/credocument")
local DataStorage = require("datastorage")
local DocumentRegistry = require("document/documentregistry")
local Geom = require("ui/geometry")
local Kit = require("ui/kaft/kit")
local Screen = require("device").screen
local util = require("util")
local px = Kit.px

local BookView = {}
BookView.__index = BookView

local count = 0

-- Settings the engine keeps for all documents at once: the second one must have the book's,
-- or the book would be laid out again.
local SHARED_STRINGS = { "crengine.textlang.main.lang", "crengine.textlang.embedded.langs.enabled",
    "crengine.textlang.hyphenation.enabled", "crengine.textlang.hyphenation.soft.hyphens.only",
    "crengine.textlang.hyphenation.force.algorithmic" }
local SHARED_NUMBERS = { "crengine.hyphenation.left.hyphen.min", "crengine.hyphenation.right.hyphen.min",
    "crengine.hyphenation.trust.soft.hyphens", "crengine.style.floating.punctuation.enabled",
    "crengine.render.block.rendering.flags", "crengine.render.dpi" }

local function setType(doc, conf, face)
    doc:setFontFace(face)
    doc:setFontSize(Screen:scaleForBook(conf.font_size))
    doc:setFontBaseWeight(conf.font_base_weight)
    doc:setFontHinting(conf.font_hinting)
    doc:setFontKerning(conf.font_kerning)
    doc:setFontFractionalPositioning(G_reader_settings:readSetting("cre_font_fractional_positioning") or 2)
    doc:setWordSpacing(conf.word_spacing)
    doc:setWordExpansion(conf.word_expansion)
    doc:setCJKWidthScaling(conf.cjk_width_scaling)
    doc:setFocusReading(conf.focus_reading == 1)
    doc:setInterlineSpacePercent(conf.line_spacing)
    doc:setGammaIndex(conf.font_gamma)
end

--- ui: the reader (or the file manager); html: what goes in the body; css: added to the book's.
function BookView:new(ui, html, css)
    util.makePath(DataStorage:getDataDir() .. "/cache")
    count = count + 1
    local file = ("%s/cache/kaft-text-%d.html"):format(DataStorage:getDataDir(), count) -- open documents go by name
    if not util.writeToFile('<html><head><meta charset="utf-8"/></head><body>' .. html .. "</body></html>", file) then return end
    local doc = DocumentRegistry:openDocument(file, CreDocument)
    if not doc then return end

    local book = ui and ui.rolling and ui.document
    local conf = book and book.configurable
    if not conf then
        conf = Configurable:new()
        conf:loadDefaults(require("ui/data/creoptions"))
    end
    doc:setupDefaultView()
    doc:setViewMode("scroll")
    if book then
        for _i, name in ipairs(SHARED_STRINGS) do
            doc._document:setStringProperty(name, book._document:getStringProperty(name))
        end
        for _i, name in ipairs(SHARED_NUMBERS) do
            doc._document:setIntProperty(name, book._document:getIntProperty(name))
        end
    end
    setType(doc, conf, book and ui.font.font_face or G_reader_settings:readSetting("cre_font") or doc.default_font)
    doc:setEmbeddedStyleSheet(0)
    doc:setEmbeddedFonts(0)
    local look = book and ui.styletweak:getCssText() or "body { text-align: start !important; }"
    doc:setStyleSheet(doc.default_css, look .. "\n" .. (css or ""))
    doc:setPageMargins(0, 0, 0, 0) -- kept free in draw
    return setmetatable({ doc = doc, conf = conf, pos = 0 }, BookView)
end

function BookView:layout(w, h)
    if self.w == w and self.h == h then return end
    local at = self.w and self.pos / self.doc.info.doc_height or 0
    self.w, self.h = w, h
    self.doc:setViewDimen(Geom:new{ w = w, h = h })
    self.doc:render()
    self.height = self.doc.info.doc_height
    self.last = 0
    if self.height > h then self.last = self:lineFrom(self.height - h) or self.height - h end
    self.pos = math.min(at > 0 and self:lineFrom(math.floor(at * self.height)) or 0, self.last)
end

-- The lines around a position, from top to bottom: { top, bottom } in the text.
function BookView:lines(pos)
    pos = math.max(math.min(pos, self.height - self.h), 0) -- the engine goes no further
    self.doc:gotoPos(pos)
    local found = self.doc:getTextFromPositions({ x = 0, y = 0 }, { x = self.w - 1, y = self.h - 1 }, true)
    local lines = {}
    for _i, box in ipairs(found and found.sboxes or {}) do
        local line = lines[#lines]
        if line and box.y + pos < line[2] then -- more of the same line
            line[1], line[2] = math.min(line[1], box.y + pos), math.max(line[2], box.y + box.h + pos)
        else
            table.insert(lines, { box.y + pos, box.y + box.h + pos })
        end
    end
    return lines
end

-- The top of the first line that starts at a position or below it.
function BookView:lineFrom(pos)
    for _i, line in ipairs(self:lines(pos)) do
        if line[1] >= pos then return line[1] end
    end
end

--- Draws the text from a line on, whole lines only, inside the book's margins.
function BookView:draw(bb, top, bottom, w)
    local conf = self.conf
    -- Never narrower than other pages: the scroll indicator is at the right.
    local left = math.max(Screen:scaleForBook(conf.h_page_margins[1]), px(16))
    local right = math.max(Screen:scaleForBook(conf.h_page_margins[2]), px(16))
    local above, below = Screen:scaleForBook(conf.t_page_margin), Screen:scaleForBook(conf.b_page_margin)
    self:layout(w - left - right, bottom - top - above - below)

    local stop = self.pos + self.h
    for _i, line in ipairs(self:lines(self.pos)) do
        if line[1] > self.pos and line[2] > stop then
            stop = line[1]
            break
        end
    end
    local from = math.max(math.min(self.pos, self.height - self.h), 0)
    local view = Blitbuffer.new(self.w, self.h, bb:getType())
    self.doc:drawCurrentViewByPos(view, 0, 0, Geom:new{ w = self.w, h = self.h }, from)
    bb:blitFrom(view, left, top + above, 0, self.pos - from, self.w, math.min(stop, from + self.h) - self.pos)
    view:free()
    if self.last > 0 then
        Kit.scrollThumb(bb, w - px(4 + 4), top + px(4), bottom - top - 2 * px(4),
            self.h / self.height, self.pos / self.last)
    end
end

--- Moves the text by a distance, or by a screen without one. Returns true if it moved.
function BookView:scroll(down, distance)
    local by = distance > 0 and math.min(distance, self.h) or self.h
    local to
    if down then
        for _i, line in ipairs(self:lines(self.pos)) do
            if line[1] > self.pos and (not to or line[1] <= self.pos + by) then
                to = line[1]
                if line[2] > self.pos + self.h then break end -- not seen in full yet
            end
        end
        to = math.min(to or self.last, self.last)
    else
        to = self.pos - by > 0 and self:lineFrom(self.pos - by) or 0
        if to >= self.pos then to = math.max(self.pos - by, 0) end
    end
    local moved = to ~= self.pos
    self.pos = to
    return moved
end

function BookView:free()
    self.doc:close()
    os.remove(self.doc.file)
end

return BookView
