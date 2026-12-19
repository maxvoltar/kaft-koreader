--[[--
The sleep clock's digits: strokes one unit thick on a grid three units wide.

In the design a digit is seven units tall. Any other height stretches the line a stroke follows,
while its thickness and its round corners stay the same.
]]

local Blitbuffer = require("ffi/blitbuffer")

local ClockDigits = {}

local S, L = 0.25, 1 -- corner radii: small and large

-- The waist of 3 and 8 as three curves: how deep, how far along
local WAIST = {
    { 0, 0, 0, 0.1309, 0.0259, 0.2556, 0.0721, 0.3699 },
    { 0.0721, 0.3699, 0.1057, 0.4530, 0.1057, 0.5470, 0.0721, 0.6301 },
    { 0.0721, 0.6301, 0.0259, 0.7444, 0, 0.8691, 0, 1 },
}

--- Outlines as lists of { x, y, corner radius }; h is the height in units.
local function outlines(digit, h)
    -- Where a point on the stroke's line ends up, and the edges that follow from it
    local function line(y) return 0.5 + (y - 0.5) * (h - 1) / 6 end
    local top, bottom = 1, h - 1
    local up, down = line(3.5) - 0.5, line(3.5) + 0.5 -- the bar in the middle
    local high, low = line(2), line(5) -- where hooks end

    -- A slanted stroke from (x1, y1) to (x2, y2): height of its right and left edge at x
    local function slant(x1, y1, x2, y2)
        local slope = (y2 - y1) / (x2 - x1)
        local offset = 0.5 * math.sqrt(1 + slope * slope)
        return function(x) return y1 + (x - x1) * slope + offset end,
            function(x) return y1 + (x - x1) * slope - offset end
    end
    -- The slight waist of 3 and 8, along the middle bar
    local function waist(points, x, side, from, to)
        local steps = 8
        for c, curve in ipairs(WAIST) do
            for i = c == 1 and 0 or 1, steps do
                local t = i / steps
                local a, b, d, e = (1 - t) ^ 3, 3 * t * (1 - t) ^ 2, 3 * t * t * (1 - t), t ^ 3
                local depth = a * curve[1] + b * curve[3] + d * curve[5] + e * curve[7]
                local along = a * curve[2] + b * curve[4] + d * curve[6] + e * curve[8]
                table.insert(points, { x - side * depth, from + (to - from) * along, 0 })
            end
        end
    end

    if digit == 0 then
        return { { { 0, 0, L }, { 3, 0, L }, { 3, h, L }, { 0, h, L } },
            { { 1, top, S }, { 2, top, S }, { 2, bottom, S }, { 1, bottom, S } } }
    elseif digit == 1 then
        return { { { 0, 0, S }, { 2, 0, 0.5 }, { 2, bottom, S }, { 3, bottom, S }, { 3, h, S }, { 0, h, S },
            { 0, bottom, S }, { 1, bottom, S }, { 1, top, S }, { 0, top, S } } }
    elseif digit == 2 then
        local outer, inner = slant(2.5, line(3), 0.5, line(4.5))
        return { { { 0, 0, L }, { 3, 0, L }, { 3, outer(3), L }, { 1, outer(1), S }, { 1, bottom, S }, { 3, bottom, S },
            { 3, h, S }, { 0, h, 0.5 }, { 0, inner(0), L }, { 2, inner(2), S }, { 2, top, S }, { 1, top, S },
            { 1, high, S }, { 0, high, S } } }
    elseif digit == 3 then
        local points = { { 0, 0, L }, { 3, 0, L } }
        waist(points, 3, 1, up, down)
        for _i, p in ipairs({ { 3, h, L }, { 0, h, L }, { 0, low, S }, { 1, low, S }, { 1, bottom, S }, { 2, bottom, S },
                { 2, down, S }, { 1, down, S }, { 1, up, S }, { 2, up, S }, { 2, top, S }, { 1, top, S },
                { 1, high, S }, { 0, high, S } }) do
            table.insert(points, p)
        end
        return { points }
    elseif digit == 4 then
        return { { { 0, 0, S }, { 1, 0, S }, { 1, up, S }, { 2, up, S }, { 2, 0, S }, { 3, 0, S }, { 3, h, S }, { 2, h, S },
            { 2, down, S }, { 0, down, 0.5 } } }
    elseif digit == 5 then
        return { { { 0, 0, 0.5 }, { 3, 0, S }, { 3, top, S }, { 1, top, S }, { 1, up, S }, { 3, up, L }, { 3, h, L }, { 0, h, L },
            { 0, low, S }, { 1, low, S }, { 1, bottom, S }, { 2, bottom, S }, { 2, down, S }, { 0, down, 0.5 } } }
    elseif digit == 6 then
        return { { { 0, 0, L }, { 3, 0, L }, { 3, high, S }, { 2, high, S }, { 2, top, S }, { 1, top, S }, { 1, up, S },
                { 3, up, L }, { 3, h, L }, { 0, h, L } },
            { { 1, down, S }, { 2, down, S }, { 2, bottom, S }, { 1, bottom, S } } }
    elseif digit == 7 then
        local outer, inner = slant(2.5, line(2), 1, line(5.5))
        return { { { 0, 0, S }, { 3, 0, 0.5 }, { 3, outer(3), L }, { 1.5, outer(1.5), S }, { 1.5, h, S }, { 0.5, h, S },
            { 0.5, inner(0.5), L }, { 2, inner(2), S }, { 2, top, S }, { 0, top, S } } }
    elseif digit == 8 then
        local points = { { 0, 0, L }, { 3, 0, L } }
        waist(points, 3, 1, up, down)
        table.insert(points, { 3, h, L })
        table.insert(points, { 0, h, L })
        waist(points, 0, -1, down, up)
        return { points, { { 1, top, S }, { 2, top, S }, { 2, up, S }, { 1, up, S } },
            { { 1, down, S }, { 2, down, S }, { 2, bottom, S }, { 1, bottom, S } } }
    else
        return { { { 0, 0, L }, { 3, 0, L }, { 3, h, L }, { 0, h, L }, { 0, low, S }, { 1, low, S }, { 1, bottom, S },
                { 2, bottom, S }, { 2, down, S }, { 0, down, L } },
            { { 1, top, S }, { 2, top, S }, { 2, up, S }, { 1, up, S } } }
    end
end

--- Turns corners into arcs. Two corners that don't both fit on an edge shrink to share it.
local function round(points)
    local n, corners = #points, {}
    for i, p in ipairs(points) do
        local a, b = points[(i - 2) % n + 1], points[i % n + 1]
        local ax, ay, bx, by = a[1] - p[1], a[2] - p[2], b[1] - p[1], b[2] - p[2]
        local la, lb = math.sqrt(ax * ax + ay * ay), math.sqrt(bx * bx + by * by)
        ax, ay, bx, by = ax / la, ay / la, bx / lb, by / lb
        local turn = math.pi - math.acos(math.max(-1, math.min(1, ax * bx + ay * by)))
        corners[i] = { p = p, ax = ax, ay = ay, bx = bx, by = by, next = lb, turn = turn, cut = p[3] * math.tan(turn / 2) }
    end
    for i, c in ipairs(corners) do
        local d = corners[i % n + 1]
        local share = c.cut + d.cut > c.next and c.next / (c.cut + d.cut) or 1
        c.after, d.before = share, share
    end
    local out = {}
    for _i, c in ipairs(corners) do
        local x, y = c.p[1], c.p[2]
        local cut = c.cut * math.min(c.after, c.before)
        if cut < 1e-6 then
            table.insert(out, { x, y })
        else
            local radius = cut / math.tan(c.turn / 2)
            local mx, my = c.ax + c.bx, c.ay + c.by
            local m = math.sqrt(mx * mx + my * my)
            local far = radius / math.cos(c.turn / 2)
            local cx, cy = x + mx / m * far, y + my / m * far
            local from = math.atan2(y + c.ay * cut - cy, x + c.ax * cut - cx)
            local sweep = math.atan2(y + c.by * cut - cy, x + c.bx * cut - cx) - from
            if sweep > math.pi then sweep = sweep - 2 * math.pi elseif sweep < -math.pi then sweep = sweep + 2 * math.pi end
            local steps = 24
            for s = 0, steps do
                local angle = from + sweep * s / steps
                table.insert(out, { cx + radius * math.cos(angle), cy + radius * math.sin(angle) })
            end
        end
    end
    return out
end

--- Draws a digit that fills w by h pixels; returns its coverage (0 to 255) as a grayscale image.
function ClockDigits.mask(digit, w, h)
    local unit = w / 3
    local edges = {}
    for _i, points in ipairs(outlines(digit, h / unit)) do
        points = round(points)
        for i, p in ipairs(points) do
            local q = points[i % #points + 1]
            if p[2] ~= q[2] then
                local a, b = p, q
                if a[2] > b[2] then a, b = b, a end
                table.insert(edges, { a[2] * unit, b[2] * unit, a[1] * unit, (b[1] - a[1]) / (b[2] - a[2]) })
            end
        end
    end
    local LINES = 4 -- per row of pixels; sideways the coverage is exact
    local bb = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
    local cover = {}
    for y = 0, h - 1 do
        for x = 0, w do cover[x] = 0 end
        for l = 0, LINES - 1 do
            local at, cuts = y + (l + 0.5) / LINES, {}
            for _i, e in ipairs(edges) do
                if at >= e[1] and at < e[2] then table.insert(cuts, e[3] + (at - e[1]) * e[4]) end
            end
            table.sort(cuts)
            for i = 1, #cuts - 1, 2 do
                local from, to = math.max(0, cuts[i]), math.min(w, cuts[i + 1])
                local first, last = math.floor(from), math.floor(to)
                if first == last then
                    cover[first] = cover[first] + to - from
                else
                    cover[first] = cover[first] + first + 1 - from
                    for x = first + 1, last - 1 do cover[x] = cover[x] + 1 end
                    cover[last] = cover[last] + to - last
                end
            end
        end
        local row = bb:getPixelP(0, y)
        for x = 0, w - 1 do row[x].a = math.min(255, math.floor(cover[x] * 255 / LINES + 0.5)) end
    end
    return bb
end

return ClockDigits
