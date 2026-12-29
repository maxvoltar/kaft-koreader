--[[--
A definition, full screen: the looked-up word in the header, then each dictionary's
entries under its name, set like the open book. Scrolls on swipe; Back or a swipe right closes it.
Replaces KOReader's dictionary window (and its settings icon) for dictionary lookups.
]]

local BookView = require("ui/kaft/bookview")
local Page = require("ui/kaft/page")
local UIManager = require("ui/uimanager")
local util = require("util")
local _ = require("gettext")

local Definition = {}

-- The name of a dictionary, once above its entries.
local CSS = [[
.kaft-dictionary { color: #666; text-indent: 0 !important; text-align: left !important; margin: 1em 0 0.5em 0 !important; }
.kaft-dictionary:first-child { margin-top: 0 !important; }
.kaft-next { margin-top: 1em !important; }
]]

-- Pictures and scripts are left out; the engine leaves out the dictionary's own styles.
local function clean(html)
    return (html:gsub("<%s*[sS][cC][rR][iI][pP][tT].-<%s*/%s*[sS][cC][rR][iI][pP][tT]%s*>", "")
        :gsub("<%s*[sS][tT][yY][lL][eE].-<%s*/%s*[sS][tT][yY][lL][eE]%s*>", "")
        :gsub("<%s*[iI][mM][gG][^>]*>", ""))
end

local function paragraphs(text)
    local out = {}
    for line in (text .. "\n"):gmatch("(.-)\n") do
        line = util.trim(line)
        if line ~= "" then table.insert(out, "<p>" .. util.htmlEscape(line) .. "</p>") end
    end
    return table.concat(out)
end

local function build(results)
    local parts, dict = {}, nil
    for _i, result in ipairs(results) do
        if not result.no_result and result.definition and result.definition ~= "" then
            local next_entry = #parts > 0 and result.dict == dict
            if #results > 1 and result.dict and not next_entry then
                table.insert(parts, '<div class="kaft-dictionary">' .. util.htmlEscape(result.dict) .. "</div>")
            end
            dict = result.dict
            table.insert(parts, (next_entry and '<div class="kaft-next">' or "<div>") .. (result.is_html and clean(result.definition) or paragraphs(result.definition)) .. "</div>")
        end
    end
    return #parts > 0 and table.concat(parts, "\n") or nil
end

--- ui: the reader or the file manager.
function Definition.show(ui, word, results, on_close, empty)
    local html = build(results or {})
    UIManager:show(Page:new{
        level = {
            title = word,
            rows = function() return {} end,
            body = html and function() return BookView:new(ui, html, CSS) end,
            empty = empty or { "empty-list", _("No definition"), _("None of your dictionaries has this word.") },
        },
        on_close = on_close,
    }, "ui")
end

return Definition
