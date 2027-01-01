--[[--
List rows shared by Kaft's sheets and full screens.

A row is a table:
  text, value, desc            label, text at the right, smaller lines below
  author, cover                a book: second line and cover drawing (kind = "book")
  icon, color                  24 px icon before the label and its gray
  number                       a number in a gray circle instead of the icon
  child, radio (bool)          indented option, choice in a set
  toggle (bool)                on/off switch at the right
  mark                         gray icon at the far right
  arrow (bool)                 triangle at the right: opens a folder
  into                         function: a cell with a triangle at the right, apart from the rest of the row
  ink, caret (bool)            label gray (a placeholder), typing caret before a placeholder or after the label
  clear                        function: a button at the right that empties a field
  stars                        { get, set }: a rating of five stars at the right, 0.5 to 5 or nil
  disabled, tap, hold
  line (bool)                  a divider below a heading or segments
  labels, caption              kind = "segments": labels or icons, and a line below
  tiles, cols, h               kind = "tiles": how many next to each other (all of them if not given), height of one
  kind = "title" | "bullet"     a heading in the text, and an item of the list below it
  kind = "heading" | "slider" | "segments" | "button" | "book" | "note" | "keypad" | "tiles"
]]

local Device = require("device")
local Geom = require("ui/geometry")
local Kit = require("ui/kaft/kit")
local _ = require("gettext")
local Screen = Device.screen
local px = Kit.px

local Rows = {}

local PAD, LEAD, LINE = 16, 36, 20
local FIELD_H, KEYS_H = 112, 188
local INTO = 57 -- width of the cell that goes into a folder
local STARS, STAR, STAR_GAP = 5, 24, 8
local DETAIL = { style = "body", color = Kit.SECONDARY, line = LINE }
local BULLET_W = 14
local DESC = { style = "value", color = Kit.INK, line = LINE }

local function hasLead(row)
    return row.icon or row.number or row.child or row.radio ~= nil
end

-- The lines below the label also run under the switch (Tim, 29 Dec 2026).
local function descWidth(row, w)
    return w - px(2 * PAD) - (hasLead(row) and px(LEAD) or 0)
end

--- Height of a row with its divider.
function Rows.height(row, w)
    if row.kind == "heading" then return px(32) + (row.line and px(1) or 0) end
    if row.kind == "slider" then return px(65) end
    if row.kind == "segments" then return px(row.caption and 108 or 72) + ((row.child or row.line) and px(1) or 0) end
    if row.kind == "button" then return px(72) end
    if row.kind == "book" then return px(77) end
    if row.kind == "keypad" then return row.fill or px(FIELD_H) + px(KEYS_H) end
    if row.kind == "tiles" then
        local lines = row.cols and math.ceil(#row.tiles / row.cols) or 1
        return lines * (row.h or px(98)) + px(8 * (lines - 1) + 2 * PAD) + px(1)
    end
    if row.kind == "title" then return px(PAD + 24 + 8) end
    if row.kind == "bullet" then return Kit.paragraphHeight(row.text, w - px(2 * PAD + BULLET_W), DESC) end
    if row.kind == "note" then
        return Kit.paragraphHeight(row.text, w - px(2 * PAD), DETAIL)
            + px(16) + px(17)
    end
    if row.desc and row.desc ~= "" then
        row.desc_h = Kit.paragraphHeight(row.desc, descWidth(row, w), DESC)
        return math.max(px(80), px(24 + (row.number and 2 * PAD or 24)) + row.desc_h) + px(1)
    end
    return px(57)
end

--- Minus button, value track and plus button. The text inverts over the fill.
-- s: min, max, value, label, text, set(value, done), step
function Rows.slider(panel, bb, x, y, w, s)
    local box, gap = px(40), px(2)
    local tx, tw = x + box + gap, w - 2 * (box + gap)
    local cy = y + math.floor(box / 2)
    local span = math.max(s.max - s.min, 1e-6)
    local ink = s.disabled and Kit.TERTIARY or Kit.INK
    Kit.plate(bb, x, y, box, box, 8, Kit.PLATE, "left")
    Kit.icon(bb, "minus", x + px(8), y + px(8), 24, ink)
    Kit.plate(bb, x + w - box, y, box, box, 8, Kit.PLATE, "right")
    Kit.icon(bb, "plus", x + w - box + px(8), y + px(8), 24, ink)

    local fill = math.floor(tw * math.min(math.max((s.value - s.min) / span, 0), 1) + 0.5)
    local function face(target, ox, oy, bg, fg)
        target:paintRect(ox, oy, tw, box, bg)
        local tcy = oy + math.floor(box / 2)
        Kit.text(target, s.label, ox + px(12), tcy, { style = "tile", color = fg })
        Kit.text(target, s.text, ox + tw - px(12), tcy, { style = "tile", color = fg, align = "right" })
    end
    face(bb, tx, y, Kit.PLATE, s.disabled and Kit.SECONDARY or Kit.INK)
    if fill > 0 then
        local Blitbuffer = require("ffi/blitbuffer")
        local over = Blitbuffer.new(tw, box, bb:getType())
        face(over, 0, 0, s.disabled and Kit.TRACK or Kit.INK, s.disabled and Kit.SECONDARY or Kit.PAPER)
        bb:blitFrom(over, tx, y, 0, 0, fill, box)
        over:free()
    end
    if s.disabled then return cy end

    local step = s.step or 1
    local function snap(v)
        v = s.min + math.floor((v - s.min) / step + 0.5) * step
        return math.min(math.max(v, s.min), s.max)
    end
    panel:hit(x, y, box + gap, box, function() s.set(snap(s.value - step), true) end)
    panel:hit(x + w - box - gap, y, box + gap, box, function() s.set(snap(s.value + step), true) end)
    local function at(pos_x) return snap(s.min + (pos_x - tx) / tw * span) end
    panel:hit(tx, y, tw, box, function(pos) s.set(at(pos.x), true) end,
        { drag = function(pos_x, done) s.set(at(pos_x), done) end })
    return cy
end

--- The rating after a tap on a star: the whole star, and half of it on the next tap.
-- A tap on a half first star removes the rating.
function Rows.rate(rating, star)
    if rating == star then return star - 0.5 end
    if star == 1 and rating == 0.5 then return nil end
    return star
end

--- Five stars of `size` from x, each in the middle of a touch area of pitch x h.
-- s: get() returns the rating, set(rating) keeps the new one; both 0.5 to 5, or nil
function Rows.stars(panel, bb, x, y, pitch, h, size, s)
    local rating, half = s.get() or 0, math.floor(px(size) / 2)
    local cy = y + math.floor(h / 2)
    for i = 1, STARS do
        local left = x + (i - 1) * pitch
        local icon = rating >= i and "star-filled" or rating > i - 1 and "star-half" or "star"
        Kit.icon(bb, icon, left + math.floor(pitch / 2) - half, cy - half, size)
        panel:hit(left, y, pitch, h, function(pos)
            s.set(Rows.rate(s.get(), i))
            -- Only the stars change. A row cut off at the bottom was drawn elsewhere, so go by the tap.
            panel:redraw("ui", Geom:new{ x = x, y = pos.y - h, w = STARS * pitch, h = 2 * h })
        end)
    end
end

--- What a number field holds after a key of the keypad other than "confirm": at most `max`.
function Rows.typeDigit(digits, key, max)
    if key == "clear" then return "" end
    if key == "delete" then return digits:sub(1, -2) end
    local typed = digits == "0" and key or digits .. key
    return tonumber(typed) <= max and typed or digits
end

--- A number field with a caret over a 3 x 4 keypad.
-- s: digits (string), pressed (key drawn inverted), fill (height, instead of its own), press(key); keys: "0".."9", "delete", "clear", "confirm"
function Rows.keypad(panel, bb, y, w, s)
    local typed = s.digits ~= ""
    local field_h = s.fill and s.fill - px(KEYS_H) or px(FIELD_H)
    local fx, fw, fh = px(32), w - 2 * px(32), px(48)
    local fy = y + math.floor((field_h - fh) / 2)
    local border, cy = px(2), fy + math.floor(px(48) / 2)
    Kit.plate(bb, fx, fy, fw, fh, 8, Kit.INK)
    Kit.plate(bb, fx + border, fy + border, fw - 2 * border, fh - 2 * border, 6, Kit.PAPER)
    if s.note then -- a line above the field
        Kit.text(bb, s.note, w / 2, fy - px(32 + 10), { style = "value", align = "center", w = w - px(2 * PAD) })
    end
    local caret_h = px(28)
    local tx = fx + border + px(12)
    tx = tx + Kit.text(bb, s.digits, tx, cy, { style = "key" })
    bb:paintRect(tx + (typed and px(1) or 0), cy - math.floor(caret_h / 2), px(2), caret_h, Kit.INK)
    if typed then
        local box = px(40)
        local cx = fx + fw - px(4) - box
        Kit.icon(bb, "clear", cx + px(8), fy + px(12), 24)
        panel:hit(cx, fy, box + px(4), fh, function() s.press("clear") end)
    end

    local top, pad, gap, kh = y + field_h, px(8), px(4), px(40)
    Kit.band(bb, 0, top, w, px(KEYS_H), Kit.PLATE)
    local room = w - 2 * pad + gap
    for i, key in ipairs({ "1", "2", "3", "4", "5", "6", "7", "8", "9", "delete", "0", "confirm" }) do
        if key ~= "delete" or typed then
            local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
            local x0 = pad + math.floor(room * col / 3)
            local x1 = pad + math.floor(room * (col + 1) / 3) - gap
            local ky = top + pad + row * (kh + gap)
            -- Confirm is dark; a pressed key swaps its colors, as on the keyboard.
            local dark = (key == "confirm") ~= (key == s.pressed)
            local fg, mid = dark and Kit.PAPER or Kit.INK, math.floor((x0 + x1) / 2)
            Kit.plate(bb, x0, ky, x1 - x0, kh, 8, dark and Kit.INK or Kit.PAPER)
            if key == "delete" then
                Kit.icon(bb, "backspace", mid - px(12), ky + px(8), 24, fg)
            else
                local confirm = key == "confirm"
                Kit.text(bb, confirm and _("Confirm") or key, mid, ky + math.floor(kh / 2),
                    { style = confirm and "label" or "key", color = fg, align = "center", w = x1 - x0 - px(8) })
            end
            panel:hit(x0, ky, x1 - x0 + gap, kh + gap, function() s.press(key) end)
        end
    end
end

--- Draws a row at y, registers its touch area and returns its height.
function Rows.draw(panel, bb, row, y, opts)
    opts = opts or {}
    local w = opts.w or panel.w
    local h = Rows.height(row, w)
    local pad = px(PAD)
    local body = h - px(1)
    local divider = opts.divider ~= false

    if row.kind == "heading" then
        Kit.text(bb, row.text, pad, y + px(18), { style = "caption", color = Kit.SECONDARY, w = w - 2 * pad })
        if row.line then Kit.divider(bb, 0, y + body, w) end
        return h
    elseif row.kind == "note" then
        Kit.paragraph(bb, row.text, pad, y + px(16), w - 2 * pad, DETAIL)
        return h
    elseif row.kind == "title" then
        Kit.text(bb, row.text, pad, y + pad + px(12), { w = w - 2 * pad })
        return h
    elseif row.kind == "bullet" then
        Kit.paragraph(bb, "•", pad, y, px(BULLET_W), DESC)
        Kit.paragraph(bb, row.text, pad + px(BULLET_W), y, w - 2 * pad - px(BULLET_W), DESC)
        return h
    elseif row.kind == "slider" then
        Rows.slider(panel, bb, pad, y + px(12), w - 2 * pad, row)
        return h
    elseif row.kind == "tiles" then
        local gap, n, th = px(8), row.cols or #row.tiles, row.h or px(98)
        local tw = math.floor((w - 2 * pad - (n - 1) * gap) / n)
        for i, tile in ipairs(row.tiles) do
            panel:drawTile(bb, pad + (i - 1) % n * (tw + gap), y + pad + math.floor((i - 1) / n) * (th + gap), tw, th, tile)
        end
        if divider then Kit.divider(bb, 0, y + body, w) end
        return h
    elseif row.kind == "keypad" then
        Rows.keypad(panel, bb, y, w, row)
        return h
    elseif row.kind == "segments" then
        local lead = row.child and px(LEAD) or 0
        if row.child then
            Kit.icon(bb, "child", pad, y + px(24), 24, Kit.TERTIARY)
        end
        if divider and (row.child or row.line) then Kit.divider(bb, 0, y + body, w) end
        panel:drawSegments(bb, pad + lead, y + px(16), w - 2 * pad - lead, row.labels, row.current, row.set)
        if row.caption then
            Kit.text(bb, row.caption, w / 2, y + px(82), { style = "label", color = Kit.SECONDARY, align = "center", w = w - 2 * pad })
        end
        return h
    elseif row.kind == "button" then
        Kit.plate(bb, pad, y + px(16), w - 2 * pad, px(40), 8, row.strong and Kit.INK or Kit.PLATE)
        local color = row.strong and Kit.PAPER or row.disabled and Kit.TERTIARY or Kit.INK
        local icon_w = row.icon and px(18 + 4) or 0
        local x = math.floor((w - Kit.textWidth(row.text, "tile") - icon_w) / 2)
        if row.icon then Kit.icon(bb, row.icon, x, y + px(27), 18, color) end
        Kit.text(bb, row.text, x + icon_w, y + px(36), { style = "tile", color = color })
        if not row.disabled then panel:hit(pad, y + px(16), w - 2 * pad, px(40), row.tap) end
        return h
    end

    local ink = row.ink or row.disabled and Kit.TERTIARY or Kit.INK
    local x, right = pad, w - pad
    local cy = y + math.floor(body / 2)

    if row.kind == "book" then
        row.cover(bb, pad, y + px(14), px(32), px(48))
        x = px(60)
        if row.count then
            -- In a 24 box at the end of the title line, like a trailing icon.
            local title_cy = row.author and row.author ~= "" and cy - px(10) or cy
            local badge = math.max(px(20), Kit.textWidth(tostring(row.count), "caption") + px(10))
            Kit.count(bb, row.count, right - px(2) - badge, title_cy)
            right = right - math.max(px(24), badge + px(4)) - px(12)
        elseif row.value and row.value ~= "" then
            -- Next to the title: the title keeps most of the width.
            local label_w = math.min(Kit.textWidth(row.text), math.floor((right - x) * 0.65))
            right = right - Kit.text(bb, row.value, right, row.author and row.author ~= "" and cy - px(10) or cy,
                { style = "value", align = "right", color = Kit.SECONDARY, w = right - x - label_w - px(8) }) - px(8)
        end
        local tw = right - x
        if row.author and row.author ~= "" then
            Kit.text(bb, row.text, x, cy - px(10), { w = tw })
            Kit.text(bb, row.author, x, cy + px(10), { style = "body", w = tw })
        else
            Kit.text(bb, row.text, x, cy, { w = tw })
        end
    else
        local line_cy = cy
        if row.desc and row.desc ~= "" then
            local block = px(24) + row.desc_h
            local top = y + math.floor((body - block) / 2)
            local desc_y = top + px(24)
            if row.number then -- Figma 752:41197: from the top, a single line in a 24 px box
                top = y + px(PAD)
                desc_y = top + px(24) + math.max(0, math.floor((px(24) - row.desc_h) / 2))
            end
            line_cy = top + px(12)
            Kit.paragraph(bb, row.desc, x + (hasLead(row) and px(LEAD) or 0), desc_y, descWidth(row, w), DESC)
        end
        if hasLead(row) then
            local icon, color = row.icon, row.color
            if row.radio ~= nil then
                icon, color = row.radio and "radio-checked" or "radio-unchecked", row.disabled and Kit.TERTIARY or nil
            elseif row.child then
                icon, color = "child", Kit.TERTIARY
            end
            if row.number then
                Kit.count(bb, row.number, x + px(2), line_cy, Kit.SECONDARY)
            else
                Kit.icon(bb, icon, x, line_cy - px(12), 24, color)
            end
            x = x + px(LEAD)
        end
        if row.toggle ~= nil then
            Kit.toggle(bb, right, line_cy, row.toggle)
            right = right - px(52)
        end
        if row.into then
            right = w - px(INTO)
            Kit.icon(bb, "chevron-right", right + math.floor(px(INTO) / 2) - px(12), line_cy - px(12), 24, Kit.SECONDARY)
            bb:paintRect(right, y, px(1), body, Kit.DIVIDER)
            right = right - px(12)
        end
        if row.arrow then
            Kit.icon(bb, "chevron-right", right - px(18), line_cy - px(9), 18, Kit.TERTIARY)
            right = right - px(30)
        end
        if row.mark then
            Kit.icon(bb, row.mark, right - px(24), line_cy - px(12), 24, Kit.SECONDARY)
            right = right - px(36)
        end
        if row.value and row.value ~= "" then
            -- The label keeps its width; a long value is cut first.
            local label_w = math.min(Kit.textWidth(row.text), math.floor((right - x) * 0.65))
            right = right - Kit.text(bb, row.value, right, line_cy, { style = "value", align = "right",
                color = row.disabled and Kit.TERTIARY or Kit.SECONDARY, w = right - x - label_w - px(12) }) - px(12)
        end
        if row.stars then
            local pitch = px(STAR + STAR_GAP)
            local left = right + math.floor(px(STAR_GAP) / 2) - STARS * pitch -- the last star ends where values do
            Rows.stars(panel, bb, left, y, pitch, h, STAR, row.stars)
            right = left - px(12)
        end
        if row.clear then right = w - px(8 + 40 + 4) end
        local tw = Kit.text(bb, row.text, x, line_cy, { color = ink, w = right - x })
        if row.caret then
            -- Before a placeholder, after what was typed.
            bb:paintRect(row.ink and x - px(3) or x + tw + px(1), line_cy - px(13), px(2), px(26), Kit.INK)
        end
    end
    if divider then Kit.divider(bb, 0, y + body, w) end
    if (row.tap and not row.disabled) or row.hold then
        panel:hit(0, y, w, h, not row.disabled and row.tap or function() end, { hold = row.hold })
    end
    if row.clear then
        Kit.icon(bb, "clear", w - px(8 + 32), cy - px(12), 24)
        panel:hit(w - px(8 + 40), y, px(8 + 40), h, row.clear)
    end
    if row.into then panel:hit(w - px(INTO), y, px(INTO), h, row.into) end
    return h
end

local function split(rows, w, room)
    local pages, first, used = {}, 1, 0
    for i, row in ipairs(rows) do
        local h = Rows.height(row, w)
        if used + h > room and i > first then
            table.insert(pages, { first, i - 1 })
            first, used = i, 0
        end
        used = used + h
    end
    table.insert(pages, { first, #rows })
    return pages
end

--- Splits rows over the fewest pages of at most `room` px, as evenly filled as they go.
-- Returns a list of {first, last}.
function Rows.paginate(rows, w, room)
    local pages = split(rows, w, room)
    if #pages == 1 then return pages end
    local low, high = 1, room
    for _i, row in ipairs(rows) do low = math.max(low, Rows.height(row, w)) end
    while low < high do
        local mid = math.floor((low + high) / 2)
        if #split(rows, w, mid) <= #pages then high = mid else low = mid + 1 end
    end
    high = math.max(low, high)
    return split(rows, w, high)
end

--- Draws as many rows as fit from `first`; the last one is cut off at the bottom.
-- Returns the number of rows fully shown.
function Rows.scrolled(panel, bb, rows, first, top, bottom)
    local y, shown = top, 0
    for i = first, #rows do
        local h = Rows.height(rows[i], panel.w)
        if y + h > bottom + px(1) then
            if bottom - y > px(16) then
                local Blitbuffer = require("ffi/blitbuffer")
                local strip = Blitbuffer.new(panel.w, h, bb:getType())
                strip:fill(Kit.PAPER)
                local hits = panel.hits
                panel.hits = {}
                Rows.draw(panel, strip, rows[i], 0, { divider = i < #rows })
                for _, r in ipairs(panel.hits) do
                    if r.y < bottom - y then
                        r.h = math.min(r.h, bottom - y - r.y)
                        r.y = r.y + y
                        table.insert(hits, r)
                    end
                end
                panel.hits = hits
                bb:blitFrom(strip, 0, y, 0, 0, panel.w, bottom - y)
                strip:free()
            end
            break
        end
        Rows.draw(panel, bb, rows[i], y, { divider = i < #rows }) -- no line under the last row
        y = y + h
        shown = shown + 1
    end
    if shown < #rows then
        Kit.scrollThumb(bb, panel.w - px(4 + 4), top + px(4), bottom - top - 2 * px(4),
            shown / #rows, (first - 1) / math.max(#rows - shown, 1))
    end
    return shown
end

--- Highest first row that still fills the screen.
function Rows.lastFirst(rows, w, room)
    local used = 0
    for i = #rows, 1, -1 do
        used = used + Rows.height(rows[i], w)
        if used > room then return i + 1 end
    end
    return 1
end

function Rows.sheetLimit()
    local w, h = Screen:getWidth(), Screen:getHeight()
    return math.floor(h * (w > h and 0.8 or 0.6))
end

return Rows
