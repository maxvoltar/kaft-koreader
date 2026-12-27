--[[--
Fonts for books: Kaft's own, and which ones are variable.
]]

local _ = require("gettext")

local Fonts = {
    BUILTIN = "Allo Variable", -- in resources/kaft/fonts/book
}

--- What a font is called in Kaft.
function Fonts.name(face)
    return face == Fonts.BUILTIN and "Allo" or face
end

-- A variable font has an `fvar` table in its file (the first font's, in a collection).
local function hasAxes(path)
    local f = io.open(path, "rb")
    if not f then return false end
    local head = f:read(12)
    if head and #head == 12 and head:sub(1, 4) == "ttcf" then
        local at = f:read(4)
        if at and #at == 4 then
            local a, b, c, d = at:byte(1, 4)
            f:seek("set", ((a * 256 + b) * 256 + c) * 256 + d)
            head = f:read(12)
        end
    end
    local found = false
    if head and #head == 12 then
        for _i = 1, math.min(head:byte(5) * 256 + head:byte(6), 64) do
            local record = f:read(16)
            if not record or #record < 16 then break end
            if record:sub(1, 4) == "fvar" then
                found = true
                break
            end
        end
    end
    f:close()
    return found
end

local variable = {}

--- Whether the font's weights all come out of one file.
function Fonts.isVariable(face)
    if variable[face] == nil then
        local cre = require("document/credocument"):engineInit()
        -- Some fonts only come in italic.
        local path = cre.getFontFaceFilenameAndFaceIndex(face) or cre.getFontFaceFilenameAndFaceIndex(face, nil, true)
        variable[face] = path and hasAxes(path) or false
    end
    return variable[face]
end

--- A font in a list to choose from: { text, value, mark = icon, value = tag at the right }
function Fonts.option(face)
    return { Fonts.name(face), face, mark = face == Fonts.BUILTIN and "logo" or nil,
        value = Fonts.isVariable(face) and _("Variable") or nil }
end

--- All fonts a book can use, Kaft's own first.
function Fonts.list()
    local faces = {}
    for _i, face in ipairs(require("document/credocument"):engineInit().getFontFaces()) do
        if face == Fonts.BUILTIN then table.insert(faces, 1, face) else table.insert(faces, face) end
    end
    return faces
end

return Fonts
