--[[--
Scale: the size of the interface, XS to XL. Book pages keep theirs.
]]

local Scale = {
    DEFAULT = "M",
    -- 1 is KOReader's automatic size
    SIZES = { { "XS", 0.7 }, { "S", 0.8 }, { "M", 0.9 }, { "L", 1 }, { "XL", 1.15 } },
}

local function factorOf(name)
    for _i, size in ipairs(Scale.SIZES) do
        if size[1] == name then return size[2] end
    end
end

function Scale.current()
    local name = G_reader_settings:readSetting("kaft_scale")
    return factorOf(name) and name or Scale.DEFAULT
end

--- A screen DPI picked in an earlier version becomes the size closest to it.
function Scale.fromDPI(screen)
    local dpi = G_reader_settings:readSetting("screen_dpi")
    if not dpi then return end
    if not G_reader_settings:has("kaft_scale") then
        local auto = math.min(screen:getWidth(), screen:getHeight()) / 600
        local factor = (1 + dpi / 160 / auto) / 2
        local best, distance
        for _i, size in ipairs(Scale.SIZES) do
            local d = math.abs(size[2] - factor)
            if not distance or d < distance then best, distance = size[1], d end
        end
        G_reader_settings:saveSetting("kaft_scale", best)
    end
    G_reader_settings:delSetting("screen_dpi")
end

-- Sizes follow the width of the screen in pixels, so they come out smaller on a small screen.
-- M is made for 7 inch. A 6 inch PocketBook starts with L, which is about as big there.
local function defaultFor(device)
    local screen = device.screen
    local inches = math.min(screen:getWidth(), screen:getHeight()) / (device.display_dpi or 300)
    return device:isPocketBook() and inches < 4 and "L" or "M"
end

--- Called once at startup: a new size needs a restart, as sizes are kept in many places.
function Scale.apply(device)
    local screen = device.screen
    Scale.DEFAULT = defaultFor(device)
    Scale.fromDPI(screen)
    local factor = factorOf(Scale.current())
    screen.scaleForBook = screen.scaleBySize
    screen.scaleBySize = function(s, size)
        return math.ceil(size * math.min(s:getWidth(), s:getHeight()) / 600 * factor)
    end
end

return Scale
