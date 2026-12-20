--[[--
A definition, full screen: the looked-up word in the header, then each dictionary's
entry under its name. Rows scroll on swipe; Back or a swipe right closes it.
Replaces KOReader's dictionary window (and its settings icon) for dictionary lookups.
]]

local Page = require("ui/kaft/page")
local Rows = require("ui/kaft/rows")
local UIManager = require("ui/uimanager")
local util = require("util")
local _ = require("gettext")

local Definition = {}

-- Tags that start a new line. The rest is in the middle of a sentence.
local BLOCKS = {}
for tag in ("address blockquote br dd div dl dt h1 h2 h3 h4 h5 h6 hr li ol p pre table tr ul"):gmatch("%S+") do
    BLOCKS[tag] = "\n"
end
BLOCKS.td, BLOCKS.th = " ", " "

local function plain(html)
    html = html:gsub("%s+", " "):gsub("<%s*/?%s*(%w+)[^>]*>", function(tag) return BLOCKS[tag:lower()] end)
    return util.htmlToPlainText(html)
end

local function paragraphs(text, out, w)
    for line in (text .. "\n"):gmatch("(.-)\n") do
        line = util.trim(line)
        if line ~= "" then Rows.addText(out, line, w) end
    end
end

local function build(results, w)
    local rows = {}
    for _i, result in ipairs(results) do
        if not result.no_result and result.definition and result.definition ~= "" then
            local text = result.is_html and plain(result.definition) or result.definition
            if #results > 1 and result.dict then table.insert(rows, { kind = "heading", text = result.dict }) end
            paragraphs(text, rows, w)
        end
    end
    return rows
end

function Definition.show(word, results, on_close, empty)
    UIManager:show(Page:new{
        level = {
            title = word,
            rows = function(page) return build(results or {}, page.w) end,
            empty = empty or { "empty-list", _("No definition"), _("None of your dictionaries has this word.") },
        },
        on_close = on_close,
    }, "ui")
end

return Definition
