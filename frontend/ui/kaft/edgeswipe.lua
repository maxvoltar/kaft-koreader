--[[--
The two swipes that work on every screen: down from the top edge opens the control panel, up from
the bottom edge goes home. UIManager asks here before any widget gets the gesture.
]]

local Device = require("device")
local Event = require("ui/event")
local Screen = Device.screen

local EdgeSwipe = {
    BAND = 0.14, -- how much of the screen's height counts as its edge, the same as in CrossPoint Kaft
}

--- "top" or "bottom" for a swipe that starts at that edge and moves away from it.
function EdgeSwipe.edge(ges)
    if ges.ges ~= "swipe" or not ges.end_pos then return end
    local dx, dy = ges.end_pos.x - ges.pos.x, ges.end_pos.y - ges.pos.y
    if math.abs(dy) <= math.abs(dx) then return end
    local h = Screen:getHeight()
    if dy > 0 and ges.pos.y <= h * EdgeSwipe.BAND then return "top" end
    if dy < 0 and ges.pos.y >= h * (1 - EdgeSwipe.BAND) then return "bottom" end
end

local function topWidget(UIManager)
    for widget in UIManager:topdown_widgets_iter() do
        if not widget.toast then return widget end
    end
end

-- Closes a widget the way its own Back does.
local function dismiss(UIManager, widget)
    if widget.onKaftBack and widget.close then
        widget:close()
    elseif widget._dismissAndResend then -- a TrapWidget: its task is waiting for the answer
        widget:_dismissAndResend()
    elseif widget.onCloseDialog then
        widget:onCloseDialog()
        -- Unsaved text: the dialog asks what to do with it first.
        if UIManager:getWidgetAbove(widget) then return false end
    elseif widget.onClose then
        widget:onClose()
    end
    if UIManager:isWidgetShown(widget) then UIManager:close(widget) end
    return true
end

--- Closes whatever is open and shows the library. A book's sheet or a series leads back to its shelf,
-- anything else to Reading. False when there was nothing to do.
function EdgeSwipe.goHome()
    local UIManager = require("ui/uimanager")
    local reader = require("apps/reader/readerui").instance
    local library = require("ui/kaft/library").instance
    local base = reader and reader.dialog or library
    if not base or not UIManager:isWidgetShown(base) or reader and not reader.document then return false end
    local closed, reload, sheet, away = false, false, false, false
    while true do
        local widget = topWidget(UIManager)
        if widget == base then break end
        if widget.on_close then reload = true end -- it may have added or changed books
        if widget.covers_fullscreen then
            away = true
        elseif widget.name ~= "kaft_control_panel" then
            sheet = true
        end
        if not dismiss(UIManager, widget) then return true end
        closed = true
    end
    if reader then
        reader:handleEvent(Event:new("HandledAsSwipe")) -- take back any scrolling the finger did
        reader:onHome()
        return true
    end
    if reload then library:reload() end
    if not away and library.series_name then
        library:back()
        return true
    end
    if away or not sheet then return library:showReading() or closed end
    return closed
end

--- Returns true when the gesture was one of the two swipes and is dealt with.
function EdgeSwipe.handle(ges)
    local edge = EdgeSwipe.edge(ges)
    if not edge or Device.screen_saver_mode or Device.screen_saver_lock then return false end
    local UIManager = require("ui/uimanager")
    if UIManager._input_gestures_disabled then return false end
    local top = topWidget(UIManager)
    -- A TrapWidget waits for any touch, to stop its task or to undim the screen.
    if not top or top._dismissAndResend then return false end
    -- A handle of a text selection being dragged.
    if top.grab and (top.drag or top:grab(ges.pos)) then return false end
    if edge == "bottom" then return EdgeSwipe.goHome() end
    local reader = require("apps/reader/readerui").instance
    if not reader and not require("ui/kaft/library").instance then return false end
    if reader then reader:handleEvent(Event:new("HandledAsSwipe")) end
    top.dragging, top.panning = nil, nil -- the panel on top won't see how this drag ended
    for widget in UIManager:topdown_widgets_iter() do
        if widget.name == "kaft_control_panel" then return true end -- already open
    end
    require("ui/kaft/controlpanel").show()
    return true
end

return EdgeSwipe
