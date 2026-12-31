describe("Turning the reader in Kaft", function()
    local C, Device, Event, Input, Page, Panel, Screen, UIManager, WidgetContainer
    local gyro, library, page

    setup(function()
        require("commonrequire")
        C = require("ffi").C
        Device = require("device")
        Event = require("ui/event")
        Input = Device.input
        Page = require("ui/kaft/page")
        Panel = require("ui/kaft/panel")
        Screen = Device.screen
        UIManager = require("ui/uimanager")
        WidgetContainer = require("ui/widget/container/widgetcontainer")
    end)

    before_each(function()
        UIManager:quit()
        UIManager._task_queue = {}
        Screen:setRotationMode(Screen.DEVICE_ROTATED_UPRIGHT)
        -- What is below Kaft's screens turns the picture, as the file manager does.
        library = WidgetContainer:new{ is_always_active = true, dimen = Screen:getSize() }
        library.onSetRotationMode = function(_, mode)
            if mode ~= Screen:getRotationMode() then Screen:setRotationMode(mode) end
        end
        UIManager:show(library)
        page = Page:new{ level = { title = "Test", rows = function() return {} end } }
        UIManager:show(page)
        gyro = Input.handleMiscGyroEv
    end)

    after_each(function()
        UIManager:quit()
        UIManager._task_queue = {}
        Screen:setRotationMode(Screen.DEVICE_ROTATED_UPRIGHT)
    end)

    -- Everything the reader reports in one go, handled one by one afterwards, as the main loop does.
    local function turn(...)
        local events = {}
        Input.turned_to = nil
        for _, value in ipairs{ ... } do
            local event = gyro(Input, { type = C.EV_MSC, code = C.MSC_GYRO, value = value })
            if event then table.insert(events, event) end
        end
        for _, event in ipairs(events) do UIManager:sendEvent(event) end
        UIManager:_checkTasks()
    end

    it("lays out every open screen again", function()
        local below = page
        local above = Panel:new{}
        UIManager:show(above)
        local w, h = Screen:getWidth(), Screen:getHeight()
        turn(C.DEVICE_ROTATED_CLOCKWISE)
        assert.are.equal(h, Screen:getWidth())
        for _, panel in ipairs{ above, below } do
            assert.are.same({ h, w }, { panel.w, panel.h })
        end
        turn(C.DEVICE_ROTATED_UPRIGHT)
        for _, panel in ipairs{ above, below } do
            assert.are.same({ w, h }, { panel.w, panel.h })
        end
    end)

    it("ends upright when it was turned and turned back while Kaft was busy", function()
        local w, h = Screen:getWidth(), Screen:getHeight()
        turn(C.DEVICE_ROTATED_CLOCKWISE, C.DEVICE_ROTATED_UPRIGHT)
        assert.are.equal(Screen.DEVICE_ROTATED_UPRIGHT, Screen:getRotationMode())
        assert.are.same({ w, h }, { page.w, page.h })
    end)

    it("does nothing when the picture isn't turned", function()
        library.onSetRotationMode = nil
        local s = spy.on(page, "onSetDimensions")
        UIManager:sendEvent(Event:new("SetRotationMode", Screen.DEVICE_ROTATED_CLOCKWISE))
        UIManager:_checkTasks()
        assert.spy(s).was_not_called()
    end)
end)
