--[[--
Variable fonts in the interface: one file, every weight.

A font name that ends in "#500" is that font at weight 500 ("#500/2": the third font in the file).
`ui/font` opens these through here. Fonts that don't go up to a weight are drawn heavier.
]]

local bit = require("bit")
local ffi = require("ffi")
local Freetype = require("ffi/freetype")
local ft2 = ffi.loadlib("freetype", "6")

local VarFont = {}

local function tag(name)
    local a, b, c, d = name:byte(1, 4)
    return ((a * 256 + b) * 256 + c) * 256 + d
end

local WEIGHT = tag("wght")
-- Upright text; ROND is Allo's own axis, fully round in the interface.
local AXES = {
    [tag("opsz")] = 14,
    [tag("wdth")] = 100,
    [tag("ital")] = 0,
    [tag("slnt")] = 0,
    [tag("ROND")] = 100,
}

-- How much wider the strokes of Allo get per 100 of weight, in parts of the font size.
local STROKE = 0.0193

--- The name of a font at a weight: a multiple of 50.
function VarFont.name(path, weight, index)
    return path .. "#" .. weight .. (index and index > 0 and "/" .. index or "")
end

--- The file, the weight and the index in a font name. No weight: a font as it comes.
function VarFont.split(name)
    local path, weight, index = name:match("^(.+)#(%d+)/?(%d*)$")
    if path then return path, tonumber(weight), tonumber(index) end
    return name
end

local function staticWeight(face)
    local os2 = ft2.FT_Get_Sfnt_Table(face, ft2.FT_SFNT_OS2)
    local weight = os2 ~= nil and tonumber(ffi.cast("TT_OS2*", os2).usWeightClass) or 0
    if weight >= 100 then return weight end
    return bit.band(tonumber(face.style_flags), ft2.FT_STYLE_FLAG_BOLD) ~= 0 and 700 or 400
end

--- The lightest and the heaviest weight in a font file, or nil if it can't be read.
function VarFont.weights(path, index)
    local ok, ftsize = pcall(Freetype.newFaceSize, path, nil, index)
    if not ok then return end
    local min = staticWeight(ftsize.face)
    local max = min
    local var = ffi.new("FT_MM_Var*[1]")
    if ft2.FT_Get_MM_Var(ftsize.face, var) == 0 then
        for i = 0, var[0].num_axis - 1 do
            local axis = var[0].axis[i]
            if tonumber(axis.tag) == WEIGHT then
                min, max = tonumber(axis.minimum) / 65536, tonumber(axis.maximum) / 65536
            end
        end
        ft2.FT_Done_MM_Var(ftsize.face.generic.data, var[0])
    end
    ftsize:done()
    return min, max
end

-- Returns the weight the font then has.
local function setAxes(face, weight)
    local has = staticWeight(face)
    local var = ffi.new("FT_MM_Var*[1]")
    if ft2.FT_Get_MM_Var(face, var) ~= 0 then return has end -- not a variable font
    local n = var[0].num_axis
    local coords = ffi.new("FT_Fixed[?]", n)
    for i = 0, n - 1 do
        local axis = var[0].axis[i]
        local id = tonumber(axis.tag)
        local value = id == WEIGHT and weight or AXES[id]
        if value then -- FT_Fixed is 16.16
            coords[i] = math.max(tonumber(axis.minimum), math.min(tonumber(axis.maximum), value * 65536))
        else
            coords[i] = axis.def
        end
        if id == WEIGHT then has = tonumber(coords[i]) / 65536 end
    end
    ft2.FT_Set_Var_Design_Coordinates(face, n, coords)
    ft2.FT_Done_MM_Var(face.generic.data, var[0])
    return has
end

--- Like Freetype.newFaceSize, for a font at a weight. Also returns how much to grow its outlines
-- on each side (or nil), when the font itself is lighter.
function VarFont.newFaceSize(path, weight, size, faceindex)
    -- An open font has one weight for all its sizes, and Freetype.newFaceSize shares it by path.
    -- Another spelling of the same path gives each weight its own.
    local dir, file = path:match("^(.*/)([^/]+)$")
    local own = (dir or "./") .. ("./"):rep(math.floor(weight / 50)) .. (file or path)
    local ftsize = Freetype.newFaceSize(own, size, faceindex)
    local lacks = weight - setAxes(ftsize.face, weight)
    -- In 1/64 px, half of it on each side of a stroke.
    return ftsize, lacks > 0 and size * 64 * STROKE * lacks / 100 / 2 or nil
end

return VarFont
