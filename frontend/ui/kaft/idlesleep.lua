--[[--
Time to sleep on a PocketBook.

Between two touches a PocketBook naps, and KOReader's own timers stand still. One of the PocketBook's
timers wakes it up when it may be time to sleep, and the wait for input then returns to look at the clock.

The PocketBook's timers for locking and turning off run inside each app. Kaft stops its own, so that
only the time chosen in Kaft counts.
]]

local Device = require("device")
local PluginShare = require("pluginshare")
local ffi = require("ffi")
local logger = require("logger")
local time = require("ui/time")

local IdleSleep = {
    DEFAULT = 5 * 60,
    NEVER = -1,
}

local KEY = "auto_suspend_timeout_seconds" -- as on the other readers
local inkview, last, alarm

function IdleSleep.supported() return Device:isPocketBook() and not Device:canSuspend() end

function IdleSleep.get() return G_reader_settings:readSetting(KEY) or IdleSleep.DEFAULT end

-- Counts on while the reader naps.
local function now() return time.to_number(time.boottime_or_realtime_coarse()) end

local function arm(seconds)
    alarm = now() + seconds
    -- All it has to do is wake the reader, so it calls something harmless. Half a second late, to be
    -- sure that the time is up by then.
    inkview.SetHardTimer("kaft_idle", ffi.cast("void (*)(void)", ffi.C.getpid), math.ceil(seconds * 1000) + 500)
end

--- Sleeps if it is time. Looks again when it may be.
function IdleSleep.check()
    alarm = nil
    local timeout = IdleSleep.get()
    if Device.in_background or timeout <= 0 then return end
    local left = last + timeout - now()
    if PluginShare.pause_auto_suspend or Device:getPowerDevice():isCharging() then
        last, left = now(), timeout
    elseif left <= 0 then
        last, left = now(), timeout -- tries again later if the PocketBook didn't listen
        Device:suspend()
    end
    arm(left)
end

--- Counts from now: at the start, after waking up, and for a new time.
function IdleSleep.restart()
    if not inkview then return end
    last = now()
    IdleSleep.check()
end

function IdleSleep.set(seconds)
    G_reader_settings:saveSetting(KEY, seconds)
    IdleSleep.restart()
end

--- UIManager calls this while it loads itself, so it can't be required here.
function IdleSleep.start(lib, UIManager)
    if not IdleSleep.supported() then return end
    pcall(ffi.cdef, [[
        void SetHardTimer(const char *name, void (*callback)(void), int ms);
        void SetAutoPowerOff(bool on);
        void SetAutoKeylock(bool on);
    ]])
    inkview = lib
    UIManager.event_hook:register("InputEvent", function() last = now() end)
    local input = Device.input.input
    local wait = input.waitForEvent
    input.waitForEvent = function(sec, usec)
        -- While a touch is being followed, the end of the wait has a meaning of its own.
        if not alarm or Device.input.timer_callbacks[1] then return wait(sec, usec) end
        local left = math.max(0, alarm - now())
        if not sec or left < sec + usec / 1000000 then sec, usec = left, 0 end
        local ok, ev, timer = wait(sec, usec)
        if not ok and alarm and now() >= alarm then IdleSleep.check() end
        return ok, ev, timer
    end
    IdleSleep.restart()
    for _i, name in ipairs({ "SetAutoPowerOff", "SetAutoKeylock" }) do
        local ok, err = pcall(function() lib[name](false) end) -- older ones don't have both
        if not ok then logger.info("Kaft sleep:", err) end
    end
end

return IdleSleep
