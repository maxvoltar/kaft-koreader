--[[--
Widget that shows a message and cancel/choice1/choice2 buttons

Example:

    UIManager:show(MultiConfirmBox:new{
        text = T( _("Set %1 as fallback font?"), face),
        choice1_text = _("Default"),
        choice1_callback = function()
            -- set as default font
        end,
        choice2_text = _("Fallback"),
        choice2_callback = function()
            -- set as fallback font
        end,
    })
]]

local Blitbuffer = require("ffi/blitbuffer")
local ButtonTable = require("ui/widget/buttontable")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local Sheet = require("ui/kaft/sheet")
local Size = require("ui/size")
local TextBoxWidget = require("ui/widget/textboxwidget")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local _ = require("gettext")
local Screen = require("device").screen

local MultiConfirmBox = InputContainer:extend{
    modal = true,
    text = _("no text"),
    face = Font:getFace("infofont"),
    icon = "notice-question",
    choice1_text = _("Choice 1"),
    choice1_text_func = nil,
    choice2_text = _("Choice 2"),
    choice2_text_func = nil,
    cancel_text = _("Cancel"),
    choice1_callback = function() end,
    choice2_callback = function() end,
    cancel_callback = function() end,
    choice1_enabled = true,
    choice2_enabled = true,
    margin = Size.margin.default,
    padding = Size.padding.default,
    dismissable = true, -- set to false if any button callback is required
}

function MultiConfirmBox:init()
    if self.dismissable then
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
        self:registerKeyEvents()
    end
    local width = Sheet.width()
    local buttons = {}
    for i = 1, 2 do
        local choice = "choice" .. i
        buttons[i] = {{
            text = self[choice .. "_text"],
            text_func = self[choice .. "_text_func"],
            enabled = self[choice .. "_enabled"],
            callback = function()
                self[choice .. "_callback"]()
                UIManager:close(self)
            end,
        }}
    end
    -- A tap outside the sheet cancels, so a plain Cancel is left out.
    if not self.dismissable or self.cancel_text ~= MultiConfirmBox.cancel_text
            or self.cancel_callback ~= MultiConfirmBox.cancel_callback then
        buttons[3] = {{
            text = self.cancel_text,
            callback = function()
                self.cancel_callback()
                UIManager:close(self)
            end,
        }}
    end

    Sheet.wrap(self, FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE,
        padding = self.padding,
        VerticalGroup:new{
            align = "center",
            TextBoxWidget:new{
                text = self.text,
                face = self.face,
                width = width,
                alignment = "center",
            },
            VerticalSpan:new{ width = self.margin + self.padding },
            ButtonTable:new{
                width = width,
                buttons = buttons,
                zero_sep = true,
                show_parent = self,
            },
        }
    }, { veil = true, pad = Size.padding.large })
end

function MultiConfirmBox:registerKeyEvents()
    if self.dismissable and Device:hasKeys() then
        self.key_events.Close = { { Device.input.group.Back } }
    end
end
MultiConfirmBox.onPhysicalKeyboardConnected = MultiConfirmBox.registerKeyEvents

function MultiConfirmBox:onShow()
    UIManager:setDirty(self, function()
        return "ui", self[1].dimen
    end)
end

function MultiConfirmBox:onCloseWidget()
    UIManager:setDirty(nil, function()
        return "ui", self[1].dimen
    end)
end

function MultiConfirmBox:onClose()
    UIManager:close(self)
    return true
end

function MultiConfirmBox:onTapClose(arg, ges)
    if ges.pos:notIntersectWith(self[1][1].dimen) then
        self:onClose()
        return true
    end
    return false
end

return MultiConfirmBox
