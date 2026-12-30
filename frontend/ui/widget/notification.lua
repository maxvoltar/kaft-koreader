--[[--
A short message in the status row or the status bar, see ui/kaft/statusline.
--]]

local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local Kit = require("ui/kaft/kit")
local StatusLine = require("ui/kaft/statusline")
local UIManager = require("ui/uimanager")
local _ = require("gettext")
local Screen = Device.screen
local Input = Device.input

local band = bit.band

-- The following constants are positions in a bitfield
local SOURCE_BOTTOM_MENU_ICON     = 0x0001 -- icons in bottom menu
local SOURCE_BOTTOM_MENU_TOGGLE   = 0x0002 -- toggles in bottom menu
local SOURCE_BOTTOM_MENU_FINE     = 0x0004 -- toggles with fine-tuning ("increase", "+" etc)
local SOURCE_BOTTOM_MENU_MORE     = 0x0008 -- three dots in bottom menu
local SOURCE_BOTTOM_MENU_PROGRESS = 0x0010 -- progress indicator on bottom menu
local SOURCE_DISPATCHER           = 0x0020 -- dispatcher
local SOURCE_OTHER                = 0x0040 -- all other sources (e.g. keyboard)
local SOURCE_ALWAYS_SHOW          = 0x8000 -- display this, no matter the display preferences

-- All bottom menu bits
local SOURCE_BOTTOM_MENU = SOURCE_BOTTOM_MENU_ICON +
                           SOURCE_BOTTOM_MENU_TOGGLE +
                           SOURCE_BOTTOM_MENU_FINE +
                           SOURCE_BOTTOM_MENU_MORE +
                           SOURCE_BOTTOM_MENU_PROGRESS

-- these values can be changed here
local SOURCE_SOME = SOURCE_BOTTOM_MENU_FINE
local SOURCE_MORE = SOURCE_SOME +
                    SOURCE_BOTTOM_MENU_MORE +
                    SOURCE_BOTTOM_MENU_PROGRESS
local SOURCE_DEFAULT = SOURCE_MORE +
                       SOURCE_DISPATCHER
local SOURCE_ALL = SOURCE_BOTTOM_MENU +
                   SOURCE_DISPATCHER +
                   SOURCE_OTHER

-- Maximum number of saved message text
local MAX_NB_PAST_MESSAGES = 20

local Notification = InputContainer:extend{
    text = _("N/A"),
    working = false, -- something is going on, rather than a result
    ellipsis = false, -- keep a "…" at the end, which waiting messages don't have otherwise
    timeout = 3, -- seconds
    _timeout_func = nil,
    toast = true, -- closed on any event, and let the event propagate to next top widget

    _current = nil, -- static: the one showing

    SOURCE_BOTTOM_MENU_ICON = SOURCE_BOTTOM_MENU_ICON,
    SOURCE_BOTTOM_MENU_TOGGLE = SOURCE_BOTTOM_MENU_TOGGLE,
    SOURCE_BOTTOM_MENU_FINE = SOURCE_BOTTOM_MENU_FINE,
    SOURCE_BOTTOM_MENU_MORE = SOURCE_BOTTOM_MENU_MORE,
    SOURCE_BOTTOM_MENU_PROGRESS = SOURCE_BOTTOM_MENU_PROGRESS,
    SOURCE_DISPATCHER = SOURCE_DISPATCHER,
    SOURCE_OTHER = SOURCE_OTHER,
    SOURCE_ALWAYS_SHOW = SOURCE_ALWAYS_SHOW,

    SOURCE_BOTTOM_MENU = SOURCE_BOTTOM_MENU,

    SOURCE_NONE = 0,
    SOURCE_SOME = SOURCE_SOME,
    SOURCE_MORE = SOURCE_MORE,
    SOURCE_DEFAULT = SOURCE_DEFAULT,
    SOURCE_ALL = SOURCE_ALL,

    _past_messages = {}, -- a static class member to store the N last messages text
}

function Notification:init()
    if not self.toast and not self.working then
        -- If not toast, closing is handled in here
        self:registerKeyEvents()
        if Device:isTouchDevice() then
            self.ges_events.TapClose = {
                GestureRange:new{
                    ges = "tap",
                    range = Geom:new{
                        x = 0, y = 0,
                        w = Screen:getWidth(),
                        h = Screen:getHeight(),
                    }
                }
            }
        end
    end

    self.slot = StatusLine.slot()
    self:_place()
end

function Notification:_place()
    if not self.ellipsis then self.text = StatusLine.clean(self.text) end
    self.text = self.text:gsub("%s*\n%s*", " ")
    local slot = self.slot
    local fits = Kit.textWidth(self.text, "caption") <= slot.w
    self.dimen = Geom:new{
        x = math.floor(fits and slot.x or slot.row_x), y = math.floor(slot.y),
        w = math.floor(fits and slot.w or slot.row_w), h = Kit.px(18),
    }
end

function Notification:getSize()
    return self.dimen
end

function Notification:paintTo(bb)
    local d = self.dimen
    bb:paintRect(d.x, d.y, d.w, d.h, Kit.PAPER)
    local w = math.min(Kit.textWidth(self.text, "caption"), d.w)
    Kit.text(bb, self.text, d.x + math.floor((d.w - w) / 2), d.y + math.floor(d.h / 2),
        { style = "caption", color = self.working and Kit.SECONDARY or nil, w = d.w })
end

--- Changes the text on the screen right now, for while something keeps UIManager from painting.
function Notification:showNow(text)
    self.text = text
    self:_place()
    self:paintTo(Screen.bb)
    local d = self.dimen
    Screen:refreshUI(d.x, d.y, d.w, d.h)
end

function Notification:registerKeyEvents()
    if not self.toast and not self.working and Device:hasKeys() then
        self.key_events.AnyKeyPressed = { { Input.group.Any } }
    end
end
Notification.onPhysicalKeyboardConnected = Notification.registerKeyEvents

function Notification:setNotifySource(source)
    self.notify_source = source
end

function Notification:resetNotifySource()
    self.notify_source = SOURCE_OTHER
end

function Notification:getNotifySource()
    return self.notify_source
end

-- Display a notification popup if `source` or `self.notify_source` is not masked by the `notification_sources_to_show_mask` setting
function Notification:notify(arg, source, refresh_after)
    source = source or self.notify_source
    local mask = G_reader_settings:readSetting("notification_sources_to_show_mask") or SOURCE_DEFAULT
    if source and (source == SOURCE_ALWAYS_SHOW or band(mask, source) ~= 0) then
        UIManager:show(Notification:new{
            text = arg,
         })
        if refresh_after then
            UIManager:forceRePaint()
        end
        return true
    end
    return false
end

function Notification:getPastMessages()
    return self._past_messages
end

function Notification:onCloseWidget()
    if Notification._current == self then Notification._current = nil end
    if not self.invisible then
        UIManager:setDirty(nil, function()
            return "ui", self.dimen
        end)
    end
    -- If we were closed early, drop the scheduled timeout
    if self._timeout_func then
        UIManager:unschedule(self._timeout_func)
        self._timeout_func = nil
    end
end

function Notification:onShow()
    local before = Notification._current
    Notification._current = self
    if before and before ~= self then UIManager:close(before) end
    if not self.invisible then
        UIManager:setDirty(self, function()
            return "ui", self.dimen
        end)
    end
    if self.timeout then
        self._timeout_func = function()
            self._timeout_func = nil
            UIManager:close(self)
        end
        UIManager:scheduleIn(self.timeout, self._timeout_func)
    end

    if self.working then return true end
    if #self._past_messages >= MAX_NB_PAST_MESSAGES then
        table.remove(self._past_messages)
    end
    table.insert(self._past_messages, 1, os.date("%X: ") .. self.text)

    return true
end

function Notification:onTapClose()
    if self.toast then return end -- should not happen
    UIManager:close(self)
    return true
end
Notification.onAnyKeyPressed = Notification.onTapClose

-- Toasts should go bye-bye on user input, without stopping the event's propagation.
function Notification:onKeyPress(key)
    if self.toast then
        UIManager:close(self)
        return false
    end
    return InputContainer.onKeyPress(self, key)
end
function Notification:onKeyRepeat(key)
    if self.toast then
        UIManager:close(self)
        return false
    end
    return InputContainer.onKeyRepeat(self, key)
end
function Notification:onGesture(ev)
    if self.toast then
        UIManager:close(self)
        return false
    end
    return InputContainer.onGesture(self, ev)
end

-- Since toasts do *not* prevent event propagation, if we let this go through to InputContainer, shit happens...
function Notification:onIgnoreTouchInput(toggle)
    return true
end
-- Do the same for other Events caught by our base class
Notification.onResume = Notification.onIgnoreTouchInput
Notification.onPhysicalKeyboardDisconnected = Notification.onIgnoreTouchInput
Notification.onInput = Notification.onIgnoreTouchInput

return Notification
