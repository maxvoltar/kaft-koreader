describe("Kaft welcome screen", function()
    local Device, UIManager, Welcome
    local natural, touch

    setup(function()
        require("commonrequire")
        Device = require("device")
        UIManager = require("ui/uimanager")
        Welcome = require("ui/kaft/welcome")
        natural, touch = Device.hasNaturalLight, Device.isTouchDevice
    end)

    before_each(function()
        UIManager:quit()
        UIManager._window_stack = {}
        G_reader_settings:delSetting("kaft_welcome_seen")
    end)

    after_each(function()
        Device.hasNaturalLight, Device.isTouchDevice = natural, touch
        G_reader_settings:delSetting("kaft_welcome_seen")
        G_reader_settings:delSetting("kaft_side_swipes")
    end)

    it("shows until it is closed, and then never again", function()
        Device.isTouchDevice = function() return true end
        Welcome.showOnce()
        local screen = UIManager:getTopmostVisibleWidget()
        assert.is.same("kaft_welcome", screen.name)
        assert.is_nil(G_reader_settings:readSetting("kaft_welcome_seen"))
        screen:close()
        assert.is_true(G_reader_settings:isTrue("kaft_welcome_seen"))
        Welcome.showOnce()
        assert.is_nil(UIManager:getTopmostVisibleWidget())
    end)

    it("stays away without a touchscreen", function()
        Device.isTouchDevice = function() return false end
        Welcome.showOnce()
        assert.is_nil(UIManager:getTopmostVisibleWidget())
    end)

    it("leaves out side swipes that are off, and numbers the rest", function()
        G_reader_settings:makeFalse("kaft_side_swipes")
        local rows = Welcome:new{}.rows
        assert.is.same(4, #rows)
        assert.is.same(4, rows[4].number)
    end)
end)
