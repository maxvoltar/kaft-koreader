--[[--
Variable fonts in the interface: one file, every weight.

A font name that ends in "#500" is that font at weight 500. `ui/font` opens these through here.
]]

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

--- The name of a font at a weight: a multiple of 50.
function VarFont.name(path, weight)
    return path .. "#" .. weight
end

--- The file and the weight in a font name. No weight: a font as it comes.
function VarFont.split(name)
    local path, weight = name:match("^(.+)#(%d+)$")
    if path then return path, tonumber(weight) end
    return name
end

local function setAxes(face, weight)
    local var = ffi.new("FT_MM_Var*[1]")
    if ft2.FT_Get_MM_Var(face, var) ~= 0 then return end -- not a variable font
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
    end
    ft2.FT_Set_Var_Design_Coordinates(face, n, coords)
    ft2.FT_Done_MM_Var(face.generic.data, var[0])
end

--- Like Freetype.newFaceSize, for a font at a weight.
function VarFont.newFaceSize(path, weight, size, faceindex)
    -- An open font has one weight for all its sizes, and Freetype.newFaceSize shares it by path.
    -- Another spelling of the same path gives each weight its own.
    local dir, file = path:match("^(.*/)([^/]+)$")
    local own = (dir or "./") .. ("./"):rep(math.floor(weight / 50)) .. (file or path)
    local ftsize = Freetype.newFaceSize(own, size, faceindex)
    setAxes(ftsize.face, weight)
    return ftsize
end

return VarFont
