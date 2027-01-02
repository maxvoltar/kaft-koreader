--[[--
What the reader's own buttons do: a press, a double press and a hold, for each button.

The actions work on the page of a book. In lists and menus every button keeps its usual job, except
one that puts the reader to sleep: that works everywhere.
`filter` sees each key before KOReader does; a key without choices passes through untouched.
]]

local Device = require("device")
local Event = require("ui/event")
local UIManager = require("ui/uimanager")
local _ = require("gettext")

local Buttons = {}

local KEY = "kaft_buttons"
local DOUBLE, HOLD = 0.35, 0.5 -- seconds
local PRESSED, RELEASED = 1, 0

local function send(name, arg)
    return function(ui) ui:handleEvent(Event:new(name, arg)) end
end

-- page: the key that turns the page, so that holding it keeps turning pages.
-- everywhere: also works outside a book. It waits until the button is let go, or that would wake the reader.
local ACTIONS = {
    { id = "none", text = _("Not set"), run = function() end },
    { id = "next_page", text = _("Next page"), run = send("GotoViewRel", 1), page = "LPgFwd" },
    { id = "previous_page", text = _("Previous page"), run = send("GotoViewRel", -1), page = "LPgBack" },
    { id = "next_chapter", text = _("Next chapter"), run = send("GotoNextChapter") },
    { id = "previous_chapter", text = _("Previous chapter"), run = send("GotoPrevChapter") },
    { id = "home", text = _("Home"), run = send("Home") },
    { id = "menu", text = _("Reader menu"), run = send("ShowKaftMenu") },
    { id = "bookmark", text = _("Bookmark"), run = send("ToggleBookmark") },
    { id = "frontlight", text = _("Toggle frontlight"), run = send("ToggleFrontlight"),
        hidden = not Device:hasFrontlight() },
    { id = "refresh", text = _("Refresh screen"), run = send("FullRefresh") },
    -- A PocketBook is asked to sleep; UIManager only handles what comes after it did.
    { id = "sleep", text = _("Sleep"), run = function() (Device:isPocketBook() and Device or UIManager):suspend() end,
        everywhere = true, hidden = not (Device:canSuspend() or Device:isPocketBook()) },
}
local BY_ID = {}
for _i, action in ipairs(ACTIONS) do BY_ID[action.id] = action end

-- The keys that can be changed, and what a press does if nothing else is chosen. Without an action
-- the press is fixed: the power button always puts the reader to sleep, or it could not be woken.
local PRESS = {
    LPgBack = "previous_page", RPgBack = "previous_page",
    LPgFwd = "next_page", RPgFwd = "next_page",
    Home = "home", Menu = "menu", Power = false,
}

-- Which buttons there are ------------------------------------------------------

-- Kaft sees the power button on these only. A Kindle or PocketBook handles its own.
local function ownsPower()
    if not (Device:isKobo() or Device:isCervantes() or Device:isBookeen() or Device:isRemarkable()) then return false end
    for _code, key in pairs(Device.input.event_map) do
        if key == "Power" then return true end
    end
    return false
end

local function deviceButtons()
    if not Device:isTouchDevice() or not Device:hasKeys() then return {} end
    local model = Device.model
    local keys
    if Device:isKindle() then
        keys = model == "KindleTouch" and { "Home" }
            or model == "KindleVoyage" and { "LPgBack", "LPgFwd" }
            or model:match("^KindleOasis") and { "RPgFwd", "RPgBack" }
            or {}
    elseif Device:isKobo() then
        keys = model:match("^Kobo_trilogy") and { "Home" } or { "RPgBack", "RPgFwd" }
    elseif Device:isRemarkable() then -- only the first one has more than a power button
        keys = model:match("^reMarkable %a*%s?1") and { "LPgBack", "Home", "RPgFwd" } or {}
    elseif Device:isCervantes() then
        keys = { "Home" }
    elseif Device:isBookeen() then
        keys = { "LPgBack", "LPgFwd", "Home" }
    elseif Device:isPocketBook() then
        keys = { "Home", "LPgBack", "LPgFwd", "Menu" }
    else
        keys = { "LPgBack", "LPgFwd" }
    end
    if #keys > 0 and ownsPower() then table.insert(keys, "Power") end
    return keys
end

-- Presses that never reach Kaft. On a PocketBook the Menu button is also the power button, and holding
-- Home opens the list of running apps.
local function taken(key, gesture)
    if not Device:isPocketBook() then return false end
    return key == "Menu" and gesture ~= "press" or key == "Home" and gesture == "hold"
end

local device_buttons

--- The buttons of this reader, from top to bottom, and any other that was changed after a press on it.
function Buttons.list()
    -- Asked once: a connected keyboard later says that the reader has keys.
    device_buttons = device_buttons or deviceButtons()
    local keys, known = {}, {}
    for i, key in ipairs(device_buttons) do
        keys[i], known[key] = key, true
    end
    if #keys > 0 then
        for _i, key in ipairs({ "LPgBack", "LPgFwd", "RPgBack", "RPgFwd", "Home", "Menu" }) do
            if not known[key] and Buttons.saved(key) then table.insert(keys, key) end
        end
    end
    return keys
end

-- KOReader can swap the page buttons, which changes the key each one sends.
local function swapped(key)
    local side = key:sub(1, 1) == "L" and "input_invert_left_page_turn_keys" or "input_invert_right_page_turn_keys"
    return G_reader_settings:isTrue("input_invert_page_turn_keys") ~= G_reader_settings:isTrue(side)
end

function Buttons.name(key)
    if key == "Home" then return _("Home button") end
    if key == "Menu" then return _("Menu button") end
    if key == "Power" then return _("Power button") end
    local forward = (key:sub(-3) == "Fwd") ~= swapped(key)
    if Device:isKobo() or Device:isKindle() then
        -- On an Oasis the upper button is the one for the next page.
        local upper = forward == (Device.model:match("^KindleOasis") ~= nil)
        return upper and _("Upper button") or _("Lower button")
    elseif Device:isRemarkable() then
        return forward and _("Right button") or _("Left button")
    end
    return forward and _("Next page button") or _("Previous page button")
end

-- What is chosen ---------------------------------------------------------------

--- The choices for a button, or nil if it does what it always did.
function Buttons.saved(key)
    local all = G_reader_settings:readSetting(KEY)
    return all and all[key]
end

-- What a gesture does if nothing else is chosen. Some Bookeens have no button for the light: holding Home does it.
local function usualAction(key, gesture)
    if gesture == "press" and PRESS[key] then return PRESS[key] end
    if gesture == "hold" and key == "Home" and Device:isBookeen() and Device:getDeviceGeneration() == 6 then
        return "frontlight"
    end
    return "none"
end

--- The action for a gesture: "press", "double" or "hold".
function Buttons.get(key, gesture)
    local saved = Buttons.saved(key)
    local id = saved and saved[gesture]
    if id and BY_ID[id] then return id end
    return usualAction(key, gesture)
end

function Buttons.set(key, gesture, id)
    local all = G_reader_settings:readSetting(KEY) or {}
    local saved = all[key] or {}
    saved[gesture] = id ~= usualAction(key, gesture) and id or nil
    all[key] = next(saved) and saved or nil
    G_reader_settings:saveSetting(KEY, all)
end

--- The action's name. A fixed press has no action.
function Buttons.valueText(key, gesture)
    if gesture == "press" and not PRESS[key] then return _("Sleep") end
    return BY_ID[Buttons.get(key, gesture)].text
end

--- Every action for a button as an option for a list: { { text, id }, ... }
function Buttons.options(key)
    local options = {}
    for _i, action in ipairs(ACTIONS) do
        -- A press of the power button already is Sleep.
        if not action.hidden and (PRESS[key] or action.id ~= "sleep") then table.insert(options, { action.text, action.id }) end
    end
    return options
end

-- While it is used ---------------------------------------------------------------

local down = {} -- keys that are held down now: how their release is handled
local waiting = {} -- keys pressed once, that may be pressed again: the scheduled single press

local function topWidget()
    for i = #UIManager._window_stack, 1, -1 do
        local widget = UIManager._window_stack[i].widget
        if not widget.invisible and not widget.toast then return widget end
    end
end

local function reader()
    local ReaderUI = package.loaded["apps/reader/readerui"]
    return ReaderUI and ReaderUI.instance
end

-- Later, but before anything else: a key arrives in the middle of reading the input.
local function run(id)
    UIManager:nextTick(function()
        local ui = reader()
        if BY_ID[id].everywhere or ui and topWidget() == ui then BY_ID[id].run(ui) end
    end)
end

local function press(key)
    if PRESS[key] then
        run(Buttons.get(key, "press"))
    elseif not Device.screen_saver_mode then
        UIManager:handleInputEvent("PowerPress")
        UIManager:handleInputEvent("PowerRelease")
    end
end

local function holding(key, state)
    state.timer = nil
    local id = Buttons.get(key, "hold")
    if not PRESS[key] then -- the device takes over: it powers off if this goes on
        state.as = key
        UIManager:handleInputEvent("PowerPress")
    elseif id ~= "none" then
        state.done = true
        run(id)
    else -- no action for a hold: the same as a press, and a page button keeps turning pages
        local usual = Buttons.get(key, "press")
        state.done, state.as = true, BY_ID[usual].page
        run(usual)
    end
end

local function onPress(key)
    local once = waiting[key]
    if once then
        UIManager:unschedule(once)
        waiting[key] = nil
    end
    down[key] = nil
    if Device.screen_saver_mode then return key end
    local widget = topWidget()
    if not widget then return key end
    if widget.onReaderButton and widget:onReaderButton(key) then
        down[key] = { done = true }
        return
    end
    local saved = Buttons.saved(key)
    if not saved then return key end
    local in_book = widget == reader()
    local everywhere = BY_ID[Buttons.get(key, "press")].everywhere
    if not in_book and not everywhere then return key end

    local state = {}
    down[key] = state
    if not in_book then return end
    if once then
        state.done = true
        run(Buttons.get(key, "double"))
        return
    end
    if not saved.double and Buttons.get(key, "hold") == "none" then
        if everywhere then return end
        local id = Buttons.get(key, "press")
        state.done, state.as = true, BY_ID[id].page
        if not state.as then run(id) end
        return state.as
    end
    state.timer = function() holding(key, state) end
    UIManager:scheduleIn(HOLD, state.timer)
end

local function onRelease(key, state)
    down[key] = nil
    if state.timer then UIManager:unschedule(state.timer) end
    if state.as or state.done then return state.as end
    if Buttons.get(key, "double") == "none" then
        press(key)
        return
    end
    waiting[key] = function()
        waiting[key] = nil
        press(key)
    end
    UIManager:scheduleIn(DOUBLE, waiting[key])
end

--- Takes a key and returns the key KOReader should see instead, or nil for none.
-- value: 1 when pressed, 2 while held, 0 when released
function Buttons.filter(key, value)
    if PRESS[key] == nil then return key end
    if value == PRESSED then return onPress(key) end
    local state = down[key]
    if not state then return key end
    if value == RELEASED then return onRelease(key, state) end
    return state.as
end

-- Settings > Controls ------------------------------------------------------------

local function buttonLevel(key)
    return { title = Buttons.name(key), rows = function(page)
        local Options = require("ui/kaft/options")
        local rows = {}
        for _i, gesture in ipairs({ { _("Press"), "press" }, { _("Double press"), "double" }, { _("Hold"), "hold" } }) do
            local text, id = gesture[1], gesture[2]
            if not PRESS[key] and id ~= "double" then
                table.insert(rows, { text = text, value = id == "press" and _("Sleep") or _("Power off"), mark = "lock" })
            elseif not taken(key, id) then
                table.insert(rows, Options.choice(page, text, Buttons.options(key), Buttons.get(key, id),
                    function(action) Buttons.set(key, id, action) end))
            end
        end
        return rows
    end }
end

--- The screen with all buttons: press one, or tap its row.
function Buttons.level()
    return {
        title = _("Button mapping"),
        intro = { "empty-button", _("Press the button you want to change"), _("Or tap one below") },
        on_button = function(page, key) page:push(buttonLevel(key)) end,
        rows = function(page)
            local rows = {}
            for i, key in ipairs(Buttons.list()) do
                rows[i] = { text = Buttons.name(key), value = Buttons.valueText(key, "press"),
                    tap = function() page:push(buttonLevel(key)) end }
            end
            return rows
        end,
    }
end

return Buttons
