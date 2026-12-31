--[[--
Kaft drawing kit: the design's sizes, grays, type, icons and covers.

Sizes are design px, as in Kaft for CrossPoint; `Kit.px` turns them into
screen px for the device's size and DPI.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Font = require("ui/font")
local RenderImage = require("ui/renderimage")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local ffi = require("ffi")
local Screen = Device.screen

-- KOReader's unit is a little smaller than the design px reads on the X4.
local SCALE = 1.2
local ICON_DIR = "resources/kaft/icons/"

local function gray(level)
    return Blitbuffer.Color8(0xFF - level * 0x11)
end

local Kit = {
    PAPER = gray(0),
    -- Lighter than this, plates fade into the paper of a Kindle.
    PLATE = gray(3),
    DIVIDER = gray(4),
    TRACK = gray(6),
    TERTIARY = gray(7),
    SECONDARY = gray(10),
    STRONG = gray(13),
    INK = gray(15),
}

-- Weight and size
local STYLES = {
    title = { 700, 18 },
    heading = { 600, 16 },
    label = { 600, 15 },
    value = { 500, 15 },
    tile = { 600, 14 },
    body = { 500, 14 },
    caption = { 600, 13 },
    small = { 500, 12 },
    key = { 500, 20 },
}

function Kit.px(n)
    if n == 0 then return 0 end
    local v = math.floor(n * Screen:scaleBySize(1000 * SCALE) / 1000 + 0.5)
    return math.max(v, 1)
end
local px = Kit.px

function Kit.face(style)
    local s = STYLES[style or "label"]
    return Font:getFace("kaft" .. s[1], s[2] * SCALE)
end

function Kit.textWidth(str, style)
    local tw = TextWidget:new{ text = str, face = Kit.face(style), padding = 0 }
    local w = tw:getWidth()
    tw:free()
    return w
end

--- A number in a filled circle (a pill once it has more digits), centred on cy. Returns its width.
function Kit.count(bb, n, x, cy, color)
    local str = tostring(n)
    local d = px(20)
    local w = math.max(d, Kit.textWidth(str, "caption") + px(10))
    Kit.plate(bb, x, cy - d / 2, w, d, 10, color or Kit.INK)
    Kit.text(bb, str, x + w / 2, cy, { style = "caption", align = "center", color = Kit.PAPER })
    return w
end

--- Draws one line of text, vertically centred on cy. Returns its width.
-- opts: style, color, w (max width), align ("left", "center", "right" of x)
function Kit.text(bb, str, x, cy, opts)
    opts = opts or {}
    if not str or str == "" then return 0 end
    if opts.w and opts.w <= 0 then return 0 end
    local tw = TextWidget:new{
        text = str,
        face = Kit.face(opts.style),
        fgcolor = opts.color or Kit.INK,
        max_width = opts.w,
        padding = 0,
    }
    local size = tw:getSize()
    if opts.align == "center" then
        x = x - math.floor(size.w / 2)
    elseif opts.align == "right" then
        x = x - size.w
    end
    tw:paintTo(bb, math.floor(x), math.floor(cy - size.h / 2 + 0.5))
    local w = size.w
    tw:free()
    return w
end

local function paragraph(str, w, opts)
    local face = Kit.face(opts.style)
    local line_px = px(opts.line or 20)
    return TextBoxWidget:new{
        text = str,
        face = face,
        width = w,
        fgcolor = opts.color or Kit.INK,
        bgcolor = opts.bg or Kit.PAPER,
        alignment = opts.align or "left",
        line_height = math.max(0, line_px / face.size - 1),
        height = opts.lines and opts.lines * line_px or nil,
        height_adjust = opts.lines and true or nil,
        height_overflow_show_ellipsis = opts.lines and true or nil,
    }
end

--- Height a wrapped text takes; same opts as Kit.paragraph.
function Kit.paragraphHeight(str, w, opts)
    local box = paragraph(str, w, opts or {})
    local h = box:getSize().h
    box:free()
    return h
end

--- The lines a text wraps into; same opts as Kit.paragraph.
function Kit.wrap(str, w, opts)
    local box = paragraph(str, w, opts or {})
    local lines = {}
    for i, line in ipairs(box.vertical_string_list) do
        if not line.end_offset then
            lines[i] = ""
        elseif box.use_xtext then
            lines[i] = box._xtext:getText(line.offset, line.end_offset)
        else
            lines[i] = box:_getLineText(line)
        end
    end
    box:free()
    return lines
end

--- Draws wrapped text. opts: style, color, bg, align, line (line height), lines (max).
function Kit.paragraph(bb, str, x, y, w, opts)
    if not str or str == "" then return 0 end
    local box = paragraph(str, w, opts or {})
    local h = box:getSize().h
    box:paintTo(bb, x, y)
    box:free()
    return h
end

-- Icons ---------------------------------------------------------------------

local icon_cache = {}

local function iconArt(name, size)
    local key = name .. size
    local art = icon_cache[key]
    if art then return art end
    local rgba = RenderImage:renderSVGImageFileWithNanoSVG(ICON_DIR .. name .. ".svg", size, size)
    if not rgba then return end
    local mask = Blitbuffer.new(size, size, Blitbuffer.TYPE_BB8)
    for j = 0, size - 1 do
        for i = 0, size - 1 do
            mask:setPixel(i, j, Blitbuffer.Color8(rgba:getPixel(i, j):getColorRGB32().alpha))
        end
    end
    art = { rgba = rgba, mask = mask }
    icon_cache[key] = art
    return art
end

--- Draws an icon in a box of `size` design px. Without a color it keeps its own grays.
function Kit.icon(bb, name, x, y, size, color)
    size = px(size or 24)
    local art = iconArt(name, size)
    if not art then return size end
    x, y = math.floor(x), math.floor(y)
    if color then
        bb:colorblitFrom(art.mask, x, y, 0, 0, size, size, color)
    else
        bb:alphablitFrom(art.rgba, x, y, 0, 0, size, size)
    end
    return size
end

-- Rounded shapes ------------------------------------------------------------

local corner_cache = {}

-- Coverage (0..255) of a filled quarter circle: the top left corner.
local function cornerCoverage(r)
    local cov = corner_cache[r]
    if cov then return cov end
    cov = {}
    for j = 0, r - 1 do
        for i = 0, r - 1 do
            local dx, dy = r - i - 0.5, r - j - 0.5
            local d = r - math.sqrt(dx * dx + dy * dy) + 0.5
            cov[j * r + i] = math.floor(math.min(math.max(d, 0), 1) * 255 + 0.5)
        end
    end
    local masks = {}
    for n = 1, 4 do
        local m = Blitbuffer.new(r, r, Blitbuffer.TYPE_BB8)
        for j = 0, r - 1 do
            for i = 0, r - 1 do
                local tx = (n == 2 or n == 4) and r - 1 - i or i
                local ty = n >= 3 and r - 1 - j or j
                m:setPixel(tx, ty, Blitbuffer.Color8(cov[j * r + i]))
            end
        end
        masks[n] = m
    end
    cov.masks = masks
    corner_cache[r] = cov
    return cov
end

--- Filled box with smooth round corners.
-- sides: nil for all corners, "left" / "right" for a segment's outer corners, "none"
function Kit.plate(bb, x, y, w, h, radius, color, sides)
    x, y, w, h = math.floor(x), math.floor(y), math.floor(w), math.floor(h)
    if w <= 0 or h <= 0 then return end
    local r = math.min(px(radius or 8), math.floor(w / 2), math.floor(h / 2))
    if r <= 0 or sides == "none" then
        bb:paintRect(x, y, w, h, color)
        return
    end
    local left, right = sides ~= "right", sides ~= "left"
    bb:paintRect(x + r, y, w - 2 * r, h, color)
    bb:paintRect(x, y + (left and r or 0), r, h - (left and 2 * r or 0), color)
    bb:paintRect(x + w - r, y + (right and r or 0), r, h - (right and 2 * r or 0), color)
    local masks = cornerCoverage(r).masks
    if left then
        bb:colorblitFrom(masks[1], x, y, 0, 0, r, r, color)
        bb:colorblitFrom(masks[3], x, y + h - r, 0, 0, r, r, color)
    end
    if right then
        bb:colorblitFrom(masks[2], x + w - r, y, 0, 0, r, r, color)
        bb:colorblitFrom(masks[4], x + w - r, y + h - r, 0, 0, r, r, color)
    end
end

-- o over u, where a (0-255) is how much of o shows.
local function mix(o, u, a) return math.floor((o * a + u * (255 - a)) / 255) end

--- Draws an image with round corners; what is behind it shows through them.
function Kit.roundedImage(bb, img, x, y, radius)
    x, y = math.floor(x), math.floor(y)
    local w, h = img:getWidth(), img:getHeight()
    local r = math.min(px(radius), math.floor(w / 2), math.floor(h / 2))
    local spots = { { x, y }, { x + w - r, y }, { x, y + h - r }, { x + w - r, y + h - r } }
    local saved = {}
    for n, s in ipairs(spots) do
        saved[n] = Blitbuffer.new(r, r, bb:getType())
        saved[n]:blitFrom(bb, 0, 0, s[1], s[2], r, r)
    end
    if Screen.sw_dithering then
        bb:ditherblitFrom(img, x, y, 0, 0, w, h)
    else
        bb:blitFrom(img, x, y, 0, 0, w, h)
    end
    local cov = cornerCoverage(r)
    local sw, sh = bb:getWidth(), bb:getHeight()
    -- Gray screens: mix the bytes straight away (the usual case, and much quicker).
    local bytes = bb:getType() == Blitbuffer.TYPE_BB8 and bb:getRotation() == 0
    local data = bytes and ffi.cast("uint8_t *", bb.data)
    local stride = bytes and tonumber(bb.stride)
    for n, s in ipairs(spots) do
        local under_data = bytes and ffi.cast("uint8_t *", saved[n].data)
        local under_stride = bytes and tonumber(saved[n].stride)
        for j = 0, r - 1 do
            for i = 0, r - 1 do
                local ci = (n == 2 or n == 4) and r - 1 - i or i
                local cj = n >= 3 and r - 1 - j or j
                local a = cov[cj * r + ci]
                local tx, ty = s[1] + i, s[2] + j
                if a < 255 and tx >= 0 and ty >= 0 and tx < sw and ty < sh then
                    if bytes then
                        local at = ty * stride + tx
                        data[at] = mix(data[at], under_data[j * under_stride + i], a)
                    else
                        local under = saved[n]:getPixel(i, j):getColorRGB32()
                        local over = bb:getPixel(tx, ty):getColorRGB32()
                        bb:setPixel(tx, ty, Blitbuffer.ColorRGB32(mix(over.r, under.r, a),
                            mix(over.g, under.g, a), mix(over.b, under.b, a), 0xFF))
                    end
                end
            end
        end
        saved[n]:free()
    end
end

-- Dimming -------------------------------------------------------------------

--- Dims what is behind a sheet with black dots of one pixel, one pixel in 4.
-- Pure black and white, and the same however often it is drawn. The dots follow the panel's own grid:
-- every 4th pixel of a row, each dotted row shifted by 2.
-- In night mode black dots would turn white, so there it dims toward the black paper: only the dots'
-- pixels stay as they are, the others turn to paper (Figma: 30% black by day, 75% at night).
function Kit.dim(bb, x, y, w, h)
    x, y, w, h = bb:getBoundedRect(x, y, w, h)
    if w <= 0 or h <= 0 then return end
    local kind = bb:getType()
    local step = (kind == Blitbuffer.TYPE_BB8 and 1) or (kind == Blitbuffer.TYPE_BBRGB32 and 4) or nil
    if not step then
        if Screen.night_mode then
            bb:lightenRect(x, y, w, h, 3 / 4)
        else
            bb:darkenRect(x, y, w, h, 1 / 4)
        end
        return
    end
    local night = Screen.night_mode
    local value = ((bb:getInverse() == 1) ~= (night or false)) and 0xFF or 0 -- ink by day, paper at night
    local px0, py0, pw, ph = bb:getPhysicalRect(x, y, w, h)
    local data = ffi.cast("uint8_t *", bb.data)
    local stride = tonumber(bb.stride)
    for row = py0, py0 + ph - 1 do
        local p = data + row * stride
        local shift = row % 2 * 2
        if night then
            for col = px0, px0 + pw - 1 do
                if col % 4 ~= shift then
                    for i = col * step, col * step + math.min(step, 3) - 1 do p[i] = value end -- leaves alpha
                end
            end
        else
            for col = px0 + (shift - px0) % 4, px0 + pw - 1, 4 do
                for i = col * step, col * step + math.min(step, 3) - 1 do p[i] = value end
            end
        end
    end
end

-- Controls ------------------------------------------------------------------

--- On/off switch, 40x24, right aligned to x1 and centred on cy.
function Kit.toggle(bb, x1, cy, on)
    local w, h, inset = px(40), px(24), px(3)
    local x, y = x1 - w, math.floor(cy - h / 2)
    Kit.plate(bb, x, y, w, h, 12, on and Kit.INK or Kit.PLATE)
    local d = h - 2 * inset
    Kit.plate(bb, on and x + w - inset - d or x + inset, y + inset, d, d, 12, on and Kit.PAPER or Kit.INK)
end

-- Masks for the left and right end of a bar: exact half circles, also when the bar is an odd number of pixels thick.
local end_cache = {}
local function roundEnds(h)
    local masks = end_cache[h]
    local cap, r, n = math.ceil(h / 2), h / 2, 8
    if masks then return cap, masks end
    masks = { Blitbuffer.new(cap, h, Blitbuffer.TYPE_BB8), Blitbuffer.new(cap, h, Blitbuffer.TYPE_BB8) }
    for j = 0, h - 1 do
        for i = 0, cap - 1 do
            local inside = 0
            for sample = 0, n * n - 1 do
                local dx = math.max(r - i - (sample % n + 0.5) / n, 0)
                local dy = r - j - (math.floor(sample / n) + 0.5) / n
                if dx * dx + dy * dy <= r * r then inside = inside + 1 end
            end
            local color = Blitbuffer.Color8(math.floor(inside / (n * n) * 255 + 0.5))
            masks[1]:setPixel(i, j, color)
            masks[2]:setPixel(cap - 1 - i, j, color)
        end
    end
    end_cache[h] = masks
    return cap, masks
end

--- Progress bar: black, track gray after it. The black part ends straight between chapter marks, round without them.
-- marks: chapter starts as fractions of the bar.
function Kit.progress(bb, x, y, w, h, fraction, marks)
    x, y, w, h = math.floor(x), math.floor(y), math.floor(w), math.floor(h)
    -- No segment narrower than the bar is thick.
    local mark_w, shown, last = px(1), {}, x
    for _, m in ipairs(marks or {}) do
        local mx = math.floor(x + w * m - mark_w / 2)
        if mx - last >= h and x + w - (mx + mark_w) >= h then
            table.insert(shown, mx)
            last = mx + mark_w
        end
    end
    local cap, masks = roundEnds(h)
    local fill = math.floor(w * math.min(math.max(fraction or 0, 0), 1))
    if fill > 0 then fill = math.min(math.max(fill, 2 * cap), w) end
    -- The track starts under the black part's end: two smooth edges on top of each other look too heavy.
    local from = fill > 0 and fill - cap or 0
    if fill < w then
        if fill == 0 then bb:colorblitFrom(masks[1], x, y, 0, 0, cap, h, Kit.TRACK) end
        local left = math.max(from, fill == 0 and cap or 0)
        if left < w - cap then bb:paintRect(x + left, y, w - cap - left, h, Kit.TRACK) end
        bb:colorblitFrom(masks[2], x + w - cap, y, 0, 0, cap, h, Kit.TRACK)
    end
    if fill > 0 then
        bb:colorblitFrom(masks[1], x, y, 0, 0, cap, h, Kit.INK)
        bb:paintRect(x + cap, y, fill - 2 * cap, h, Kit.INK)
        if #shown == 0 then
            bb:colorblitFrom(masks[2], x + fill - cap, y, 0, 0, cap, h, Kit.INK)
        else
            -- A straight end. Near 100% it runs into the track's round end and takes its shape.
            local tip = math.max(fill - (w - cap), 0)
            bb:paintRect(x + fill - cap, y, cap - tip, h, Kit.INK)
            if tip > 0 then bb:colorblitFrom(masks[2], x + w - cap, y, 0, 0, tip, h, Kit.INK) end
        end
    end
    for _, mx in ipairs(shown) do bb:paintRect(mx, y, mark_w, h, Kit.PAPER) end
end

--- Where you are in a list: a rounded thumb, 4 wide, without a track.
-- x, y, h: the strip it moves in; size: the part of the list on screen; at: 0 at the top, 1 at the end.
function Kit.scrollThumb(bb, x, y, h, size, at)
    local thumb = math.min(math.max(px(24), math.floor(h * size)), h)
    y = y + math.floor((h - thumb) * math.min(math.max(at, 0), 1))
    Kit.plate(bb, x, y, px(4), thumb, 2, Kit.INK)
end

function Kit.divider(bb, x, y, w)
    Kit.band(bb, x, y, w, px(1), Kit.DIVIDER)
end

--- A plain area that may be as wide as the screen. In two parts, because a fill of the full
-- width also covers the edges that Screen offset keeps free.
function Kit.band(bb, x, y, w, h, color)
    local half = math.floor(w / 2)
    bb:paintRect(x, y, half, h, color)
    bb:paintRect(x + half, y, w - half, h, color)
end

return Kit
