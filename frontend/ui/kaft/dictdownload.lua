--[[--
Available dictionaries for one language, full screen (Figma 556:23490): a search row that
stays at the top, then one row per dictionary. Tapping the search row brings up the keyboard and
the list narrows as you type; tapping a dictionary asks before downloading it.
Replaces KOReader's download list.
]]

local Page = require("ui/kaft/page")
local Picker = require("ui/kaft/picker")
local UIManager = require("ui/uimanager")
local VirtualKeyboard = require("ui/widget/virtualkeyboard")
local Kit = require("ui/kaft/kit")
local util = require("util")
local T = require("ffi/util").template
local _ = require("gettext")

local DictDownload = {}

local function matches(dict, query)
    if query == "" then return true end
    return util.stringLower(dict.name):find(util.stringLower(query), 1, true) ~= nil
end

--- `download(dict)` starts the download (KOReader's, with its own progress messages).
function DictDownload.show(lang, dicts, download)
    local query, typing, keyboard, page = "", false, nil, nil
    local level

    local function update()
        if page then page:refresh() end
    end
    local function search(text)
        query = text
        level.first = 1
        update()
    end
    local function stopTyping()
        typing = false
        page.is_always_active = nil
        if keyboard then keyboard:onClose() end
        keyboard = nil
        update()
    end
    -- What the keyboard types into: the search row's text.
    local box = {
        enter_callback = stopTyping,
        addChars = function(_self, chars)
            if chars == "\n" then return stopTyping() end
            search(query .. chars)
        end,
        delChar = function()
            local chars = util.splitToChars(query)
            table.remove(chars)
            search(table.concat(chars))
        end,
        delWord = function() search((query:gsub("%S*%s*$", ""))) end,
        delToStartOfLine = function() search("") end,
        leftChar = function() end, rightChar = function() end,
        goToStartOfLine = function() end, goToEndOfLine = function() end,
        upLine = function() end, downLine = function() end,
        scrollUp = function() end, scrollDown = function() end,
        -- A Back key closes the keyboard by itself.
        parent = { onKeyboardClosed = function()
            typing, keyboard, page.is_always_active = false, nil, nil
            update()
        end },
    }
    local function startTyping()
        if typing then return end
        typing = true
        page.is_always_active = true -- the list above the keyboard still takes taps
        keyboard = VirtualKeyboard:new{ inputbox = box, keyboard_layer = 2 }
        UIManager:show(keyboard)
        update()
    end

    local function confirm(dict)
        local text = T(_("%1 to %2, %3 entries. License: %4"), dict.lang_in, dict.lang_out, dict.entries, dict.license)
        Picker.confirm(dict.name, text, _("Download"), function() download(dict) end, "install")
    end

    level = {
        title = _("Available dictionaries"),
        reserve = function() return typing and keyboard and keyboard.height or 0 end,
        pinned = function()
            return {
                icon = "search", text = query ~= "" and query or _("Search"),
                ink = query == "" and Kit.TERTIARY or nil, caret = typing,
                tap = startTyping, clear = query ~= "" and function() search("") end or nil,
            }
        end,
        rows = function()
            local rows = {}
            for _i, dict in ipairs(dicts) do
                if matches(dict, query) then
                    table.insert(rows, { text = dict.name, tap = function()
                        if typing then stopTyping() end
                        confirm(dict)
                    end })
                end
            end
            level.value = T("%1 (%2)", lang, #rows) -- the header is drawn after the rows are built
            if #rows == 0 then
                table.insert(rows, { kind = "note", text = _("No dictionary has this name.") })
            end
            return rows
        end,
        on_back = function()
            if typing then
                stopTyping()
                return true
            end
        end,
    }
    page = Page:new{ level = level }
    UIManager:show(page, "ui")
end

return DictDownload
