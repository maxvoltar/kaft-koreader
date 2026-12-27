--[[--
Languages in the lists of Kaft: their English names, and English first.
]]

local Language = require("ui/language")

local Languages = {}

local ENGLISH = {
    ar = "Arabic", bg = "Bulgarian", bn = "Bengali", ca = "Catalan", cs = "Czech", da = "Danish", de = "German",
    el = "Greek", en = "English", eo = "Esperanto", es = "Spanish", eu = "Basque", fa = "Persian", fi = "Finnish",
    fr = "French", ga = "Irish", gl = "Galician", he = "Hebrew", hi = "Hindi", hr = "Croatian", hu = "Hungarian",
    id = "Indonesian", it = "Italian", ja = "Japanese", ka = "Georgian", kk = "Kazakh", ko = "Korean", la = "Latin",
    lt = "Lithuanian", lv = "Latvian", ml = "Malayalam", nb = "Norwegian", nl = "Dutch", no = "Norwegian",
    pl = "Polish", pt = "Portuguese", pt_BR = "Brazilian Portuguese", ro = "Romanian", ro_MD = "Moldovan",
    ru = "Russian", sk = "Slovak", sl = "Slovenian", sr = "Serbian", sv = "Swedish", th = "Thai", tr = "Turkish",
    uk = "Ukrainian", vi = "Vietnamese", zh = "Chinese", zh_CN = "Simplified Chinese", zh_TW = "Traditional Chinese",
}

--- The English name for a language code, such as "nl", "nl_NL" or "en-US". nil if it is not known.
function Languages.english(code)
    code = code:gsub("-", "_")
    return ENGLISH[code] or ENGLISH[(code:match("^%a+") or ""):lower()]
end

--- For next to a language's own name: nothing where that is English already.
function Languages.beside(code)
    if code == "C" or code:match("^en") then return end
    local name = Languages.english(code)
    return name ~= Language:getLanguageName(code) and name or nil
end

--- Sorts language codes: English first, then by code.
function Languages.sort(codes)
    local function key(code) return (code == "C" and "0" or code:match("^en") and "1" or "2") .. code end
    table.sort(codes, function(a, b) return key(a) < key(b) end)
    return codes
end

return Languages
