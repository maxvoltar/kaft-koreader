describe("Kaft button mapping", function()
    local Buttons, Device, UIManager
    local old, slept, later
    setup(function()
        require("commonrequire")
        Device = require("device")
        UIManager = require("ui/uimanager")
    end)
    local function load(device)
        for name, value in pairs(device or {}) do
            old[name] = Device[name] or false
            Device[name] = value
        end
        package.loaded["ui/kaft/buttons"] = nil
        Buttons = require("ui/kaft/buttons")
    end
    before_each(function()
        old, slept, later = {}, 0, {}
        old.ui = { suspend = UIManager.suspend, nextTick = UIManager.nextTick, stack = UIManager._window_stack }
        UIManager.suspend = function() slept = slept + 1 end
        UIManager.nextTick = function(_self, f) table.insert(later, f) end
        UIManager._window_stack = { { widget = {} } } -- a screen that isn't a book
        G_reader_settings:delSetting("kaft_buttons")
    end)
    after_each(function()
        UIManager.suspend, UIManager.nextTick, UIManager._window_stack = old.ui.suspend, old.ui.nextTick, old.ui.stack
        old.ui = nil
        for name, value in pairs(old) do Device[name] = value or nil end
        G_reader_settings:delSetting("kaft_buttons")
        package.loaded["ui/kaft/buttons"] = nil
    end)
    local function yes() return true end
    local function no() return false end
    local function offers(key, id)
        for _i, option in ipairs(Buttons.options(key)) do
            if option[2] == id then return true end
        end
        return false
    end

    it("offers Sleep on every reader that Kaft can put to sleep", function()
        load{ canSuspend = yes, isPocketBook = no }
        assert.is.equal(true, offers("LPgFwd", "sleep"))
        load{ canSuspend = no }
        assert.is.equal(false, offers("LPgFwd", "sleep"))
        load{ isPocketBook = yes }
        assert.is.equal(true, offers("Menu", "sleep"))
    end)
    it("doesn't offer Sleep for the power button, whose press is Sleep", function()
        load{ canSuspend = yes }
        assert.is.equal(false, offers("Power", "sleep"))
    end)
    it("sleeps outside a book when the button is let go", function()
        load{ canSuspend = yes, isPocketBook = no }
        Buttons.set("RPgFwd", "press", "sleep")
        assert.is_nil(Buttons.filter("RPgFwd", 1))
        assert.is.equal(0, #later)
        assert.is_nil(Buttons.filter("RPgFwd", 0))
        later[1]()
        assert.is.equal(1, slept)
    end)
    it("keeps the light on holding Home where a Bookeen has no other button for it", function()
        load{ isBookeen = yes, getDeviceGeneration = function() return 6 end }
        assert.is.equal("frontlight", Buttons.get("Home", "hold"))
        Buttons.set("Home", "press", "bookmark")
        assert.is.same({ press = "bookmark" }, Buttons.saved("Home"))
        assert.is.equal("frontlight", Buttons.get("Home", "hold"))
        Buttons.set("Home", "hold", "none")
        assert.is.equal("none", Buttons.get("Home", "hold"))
    end)
end)
