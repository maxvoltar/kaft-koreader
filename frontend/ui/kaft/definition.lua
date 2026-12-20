--[[--
A definition, full screen: the looked-up word in the header, then each dictionary's
entry under its name. Rows scroll on swipe; Back or a swipe right closes it.
Replaces KOReader's dictionary window (and its settings icon) for dictionary lookups.
]]

local Page = require("ui/kaft/page")
local UIManager = require("ui/uimanager")
local util = require("util")
local _ = require("gettext")

local Definition = {}

local function paragraphs(text, out)
    for line in (text .. "\n"):gmatch("(.-)\n") do
        line = util.trim(line)
        if line ~= "" then table.insert(out, { kind = "note", text = line, primary = true }) end
    end
end

function Definition.show(word, results, on_close, empty)
    local rows = {}
    for _i, result in ipairs(results or {}) do
        if not result.no_result and result.definition and result.definition ~= "" then
            local text = result.is_html and util.htmlToPlainText(result.definition) or result.definition
            if #results > 1 and result.dict then table.insert(rows, { kind = "heading", text = result.dict }) end
            paragraphs(text, rows)
        end
    end
    UIManager:show(Page:new{
        level = {
            title = word,
            rows = function() return rows end,
            empty = empty or { "empty-list", _("No definition"), _("None of your dictionaries has this word.") },
        },
        on_close = on_close,
    }, "ui")
end

return Definition
