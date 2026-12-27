--[[--
UI font: the font of the interface and how heavy it is. `ui/font` puts it to use.

The design uses the weights 500, 600 and 700. A variable font has them all; of a font with one
file per weight the nearest file is taken, and `ui/kaft/varfont` draws what it lacks heavier.
]]

local FontList = require("fontlist")
local VarFont = require("ui/kaft/varfont")

local UIFont = {
    ALLO = "./resources/kaft/fonts/book/AlloVariable.ttf",
    STEP = 50, -- one step of Text weight
}

--- Text weight: 0 (as designed) to 3.
function UIFont.extra()
    return G_reader_settings:readSetting("kaft_ui_weight") or 0
end

--- Text size, as a part of the designed one.
function UIFont.scale()
    return (G_reader_settings:readSetting("kaft_ui_font_size") or 100) / 100
end

local found = {}

-- The upright files of a font: { { path, index, min, max }, ... }
local function filesOf(family)
    if found[family] then return found[family] end
    FontList:getFontList()
    local files = {}
    for _i, info in ipairs(FontList.fontnames[family] or {}) do
        if not info.italic then
            local min, max = VarFont.weights(info.path, info.index)
            if min then table.insert(files, { path = info.path, index = info.index, min = min, max = max }) end
        end
    end
    found[family] = files
    return files
end

--- Whether the interface can use a font.
function UIFont.has(family)
    return #filesOf(family) > 0
end

--- The chosen font, or nil for Allo: also when the chosen one is no longer there.
function UIFont.family()
    local family = G_reader_settings:readSetting("kaft_ui_font")
    return family and UIFont.has(family) and family or nil
end

--- Allo at a weight of the design.
function UIFont.allo(weight)
    return VarFont.name(UIFont.ALLO, weight + UIFont.extra() * UIFont.STEP)
end

--- The font of the interface at a weight of the design.
function UIFont.name(weight)
    local family = UIFont.family()
    if not family then return UIFont.allo(weight) end
    weight = weight + UIFont.extra() * UIFont.STEP
    local best, distance
    for _i, file in ipairs(filesOf(family)) do
        local d = math.max(file.min - weight, weight - file.max, 0)
        -- Between two, the lighter one: it can be drawn heavier.
        if not distance or d < distance or d == distance and file.max < best.max then
            best, distance = file, d
        end
    end
    return VarFont.name(best.path, weight, best.index)
end

return UIFont
