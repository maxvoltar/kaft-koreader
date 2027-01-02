--[[--
Scale: the size of the interface, XS to XL. Book pages keep theirs.

KOReader sizes everything by the width of the screen in pixels, so a 6 inch reader gets smaller text than a
7 inch one. Here every size follows how wide the screen really is, so that M looks much the same everywhere.
]]

local Scale = {
    DEFAULT = "M",
    -- On a 7 inch reader, where 1 is KOReader's automatic size
    SIZES = { { "XS", 0.7 }, { "S", 0.8 }, { "M", 0.9 }, { "L", 1 }, { "XL", 1.15 } },
    fit = 1, -- what the width of this screen does to the sizes
}

local KEY = "kaft_size"
local WIDTH = 1264 / 300 -- of a 7 inch screen, in inches
-- 0 is KOReader's way, 1 the same real size on every reader. In between, sizes go up slightly with the screen:
-- 15% from 7 to 10 inch. With this, M on 6 inch is the L that proved right there.
local STRENGTH = 0.64

local function factorOf(name)
    for _i, size in ipairs(Scale.SIZES) do
        if size[1] == name then return size[2] * Scale.fit end
    end
end

local function closest(factor)
    local best, distance
    for _i, size in ipairs(Scale.SIZES) do
        local d = math.abs(size[2] * Scale.fit - factor)
        if not distance or d < distance then best, distance = size[1], d end
    end
    return best
end

local function shortSide(screen)
    return math.min(screen:getWidth(), screen:getHeight())
end

function Scale.fitFor(device)
    if device:isSDL() then return 1 end -- a window on a computer
    local inches = shortSide(device.screen) / (device.display_dpi or 300)
    return math.min(math.max((WIDTH / inches) ^ STRENGTH, 0.65), 1.25)
end

function Scale.current()
    local name = G_reader_settings:readSetting(KEY)
    return factorOf(name) and name or Scale.DEFAULT
end

function Scale.set(name) G_reader_settings:saveSetting(KEY, name) end

--- A size picked in an earlier version becomes the one that looks most like it. So does a screen DPI.
function Scale.fromEarlier(screen)
    local dpi, old = G_reader_settings:readSetting("screen_dpi"), G_reader_settings:readSetting("kaft_scale")
    local factor
    for _i, size in ipairs(Scale.SIZES) do
        if size[1] == old then factor = size[2] end
    end
    if not factor and dpi then factor = (1 + dpi / 160 / (shortSide(screen) / 600)) / 2 end
    if factor and not G_reader_settings:has(KEY) then Scale.set(closest(factor)) end
    G_reader_settings:delSetting("screen_dpi")
    G_reader_settings:delSetting("kaft_scale")
end

--- Called once at startup: a new size needs a restart, as sizes are kept in many places.
function Scale.apply(device)
    local screen = device.screen
    Scale.fit = Scale.fitFor(device)
    Scale.fromEarlier(screen)
    local factor = factorOf(Scale.current())
    screen.scaleForBook = screen.scaleBySize
    screen.scaleBySize = function(s, size)
        return math.ceil(size * shortSide(s) / 600 * factor)
    end
end

return Scale
