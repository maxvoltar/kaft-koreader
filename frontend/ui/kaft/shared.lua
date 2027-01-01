--[[--
One set of reader settings for all books.

KOReader keeps font, spacing and layout with each book. Kaft keeps what was last used and gives it
to every book that reflows (EPUB, FB2, text). PDFs and comics keep their own, as they depend on the page.
]]

local DocSettings = require("docsettings")
local util = require("util")

local Shared = {}

local KEY = "kaft_reader_settings"
local PREFIX = "copt_" -- the options of KOReader's layout panel

-- What else belongs to the look of the text. The book's language and its own CSS stay with the book.
local KEYS = {
    "font_face", "font_family_fonts", "style_tweaks", "style_tweaks_enabled",
    "hyphenation", "hyph_trust_soft_hyphens", "hyph_soft_hyphens_only", "hyph_force_algorithmic",
    "floating_punctuation", "text_lang_embedded_langs", "show_overlap_enable", "page_overlap_style", "highlight_drawer",
}

-- What someone who never read a book starts with, as in Kaft for CrossPoint.
local FIRST = {
    copt_line_spacing = 120, copt_word_spacing = { 100, 75 }, hyphenation = false,
    style_tweaks = { text_align_most_left = true, paragraph_whitespace_half = true, paragraph_indent_5 = true },
    style_tweaks_enabled = true,
}

local function collect(data)
    if data.copt_font_size == nil then return end -- never opened, or a PDF
    local set = {}
    for key, value in pairs(data) do
        if type(key) == "string" and key:sub(1, #PREFIX) == PREFIX then set[key] = value end
    end
    for _, key in ipairs(KEYS) do set[key] = data[key] end
    return util.tableDeepCopy(set)
end

-- Before there was a shared set: take it from the book read last.
local function fromLastBook()
    local last = require("readhistory").hist[1]
    if last and DocSettings:hasSidecarFile(last.file) then
        return collect(DocSettings:open(last.file).data)
    end
end

--- Gives a book the shared settings, before it reads its own.
function Shared.apply(doc_settings)
    local set = G_reader_settings:readSetting(KEY)
    if not set then
        set = fromLastBook()
        if not set then
            for key, value in pairs(util.tableDeepCopy(FIRST)) do
                if doc_settings.data[key] == nil then doc_settings.data[key] = value end
            end
            return
        end
        G_reader_settings:saveSetting(KEY, set)
    end
    set = util.tableDeepCopy(set)
    for key, value in pairs(set) do doc_settings.data[key] = value end
    for _, key in ipairs(KEYS) do doc_settings.data[key] = set[key] end
end

--- Keeps a book's settings for all books.
function Shared.store(doc_settings)
    local set = collect(doc_settings.data)
    if set then G_reader_settings:saveSetting(KEY, set) end
end

return Shared
