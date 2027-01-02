describe("Kaft time to sleep on PocketBook", function()
    local Device, IdleSleep, PluginShare, UIManager, time
    local clock, asked, alarm, off, old, charging
    setup(function()
        require("commonrequire")
        Device = require("device")
        PluginShare = require("pluginshare")
        UIManager = require("ui/uimanager")
        time = require("ui/time")
    end)
    before_each(function()
        clock, asked, alarm, off, charging = 1000, 0, nil, {}, false
        local powerd = Device:getPowerDevice()
        old = { isPocketBook = Device.isPocketBook, canSuspend = Device.canSuspend, suspend = Device.suspend,
            powerd = powerd, isCharging = powerd.isCharging, now = time.boottime_or_realtime_coarse,
            input = Device.input.input, hooks = UIManager.event_hook.InputEvent,
            saved = G_reader_settings:readSetting("auto_suspend_timeout_seconds") }
        Device.isPocketBook = function() return true end
        Device.canSuspend = function() return false end
        Device.suspend = function() asked = asked + 1 end
        powerd.isCharging = function() return charging end
        time.boottime_or_realtime_coarse = function() return time.s(clock) end
        UIManager.event_hook.InputEvent = nil
        -- Naps until the wait is over, or for as long as it takes when nothing wakes it.
        Device.input.input = { waitForEvent = function(sec, usec)
            clock = clock + (sec and sec + usec / 1000000 or 2)
            return false
        end }
        G_reader_settings:delSetting("auto_suspend_timeout_seconds")
        package.loaded["ui/kaft/idlesleep"] = nil
        IdleSleep = require("ui/kaft/idlesleep")
        IdleSleep.start({
            SetHardTimer = function(_name, _callback, ms) alarm = clock + ms / 1000 end,
            SetAutoPowerOff = function(on) off.power = on end,
            SetAutoKeylock = function(on) off.lock = on end,
        }, UIManager)
    end)
    after_each(function()
        Device.isPocketBook, Device.canSuspend, Device.suspend = old.isPocketBook, old.canSuspend, old.suspend
        Device.in_background = nil
        old.powerd.isCharging = old.isCharging
        time.boottime_or_realtime_coarse = old.now
        Device.input.input = old.input
        UIManager.event_hook.InputEvent = old.hooks
        G_reader_settings:saveSetting("auto_suspend_timeout_seconds", old.saved)
        PluginShare.pause_auto_suspend = nil
        package.loaded["ui/kaft/idlesleep"] = nil
    end)
    local function wait(seconds) Device.input.input.waitForEvent(seconds, 0) end
    local function touch() UIManager.event_hook:execute("InputEvent") end

    it("sleeps after five minutes, and stops the PocketBook's own timers", function()
        assert.are.same({ power = false, lock = false }, off)
        assert.are.equal(1300.5, alarm)
        wait(200)
        assert.are.equal(0, asked)
        wait(3600)
        assert.are.equal(1300, clock)
        assert.are.equal(1, asked)
    end)
    it("counts from the last touch", function()
        wait(200)
        touch()
        wait(3600)
        assert.are.equal(0, asked)
        assert.are.equal(1500.5, alarm)
        wait(3600)
        assert.are.equal(1500, clock)
        assert.are.equal(1, asked)
    end)
    it("doesn't sleep while charging, busy, or set to Never", function()
        charging = true
        wait(3600)
        charging, PluginShare.pause_auto_suspend = false, true
        wait(3600)
        PluginShare.pause_auto_suspend = nil
        IdleSleep.set(IdleSleep.NEVER)
        wait(3600)
        assert.are.equal(0, asked)
    end)
    it("stops while asleep and counts again after waking up", function()
        wait(3600)
        Device.in_background = true
        wait(3600)
        wait(3600)
        assert.are.equal(1, asked)
        Device.in_background = false
        IdleSleep.restart()
        assert.are.equal(clock + 300.5, alarm)
        wait(3600)
        assert.are.equal(2, asked)
    end)
end)
