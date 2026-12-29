--[[--
A test, to remove once the sleep clock keeps time: the Kindle sleeps for 90 seconds, whatever alarm it gets
(test 24, 29 Dec). Every sleep tries the next way to set the alarm, and the log says how long it slept.
]]

local ffiUtil = require("ffi/util")
local logger = require("logger")
local time = require("ui/time")

local ClockTest = { turn = 1 }

local RTC = "/sys/class/rtc/rtc0/"
local WAYS = { "first", "last", "far", "direct", "own" }

local function read(file)
    local f = io.open(file)
    if not f then return "none" end
    local text = f:read("*l")
    f:close()
    return text or "empty"
end

local function logOutput(title, command)
    local f = io.popen(command .. " 2>&1")
    if not f then return end
    for line in f:lines() do logger.info("Kaft clock:", title, line) end
    f:close()
end

local function setDirectly(seconds)
    ffiUtil.writeToSysfs("0", RTC .. "wakealarm")
    return ffiUtil.writeToSysfs("+" .. seconds, RTC .. "wakealarm")
end

-- delay: what powerd says is left before it sleeps, from 10 down to 1. seconds: until the next minute.
function ClockTest.sleep(powerd, delay, seconds)
    delay = tonumber(delay) or 10
    if not ClockTest.started then
        ClockTest.started = true
        logOutput("rtc", "cat /sys/class/rtc/rtc*/name; cat /sys/power/state")
        logOutput("powerd", "lipc-probe -v com.lab126.powerd")
        logOutput("hibernate", "sqlite3 /var/local/appreg.db \"SELECT handlerId, name, value FROM properties WHERE name LIKE 'hibernate%'\"")
    end
    local way = WAYS[(ClockTest.turn - 1) % #WAYS + 1]
    local last = delay <= 1
    local set
    if way == "first" then
        if delay >= 10 then
            powerd:setRtcWakeup(seconds)
            set = seconds
        end
    elseif way == "last" then
        if last then
            powerd:setRtcWakeup(seconds)
            set = seconds
        end
    elseif way == "far" then -- is there a shortest time?
        set = seconds + 120
        powerd:setRtcWakeup(set)
    elseif last then
        -- Powerd sleeps about 10 seconds after this.
        set = seconds < 20 and way == "direct" and seconds + 60 or seconds
        local ok = setDirectly(set)
        if way == "own" and ok then
            logger.info("Kaft clock: own sleep, alarm in", set, "reads", read(RTC .. "wakealarm"), "now", read(RTC .. "since_epoch"))
            local start = time.boottime_or_realtime_coarse()
            local slept = ffiUtil.writeToSysfs("mem", "/sys/power/state")
            logger.info("Kaft clock: own sleep", slept and "worked" or "refused", "for",
                time.to_s(time.boottime_or_realtime_coarse() - start))
            require("ui/kaft/sleepclock").woke()
            return
        end
    end
    logger.info("Kaft clock: about to sleep, way", way, "delay", delay, "alarm in", set or "not set",
        "reads", read(RTC .. "wakealarm"), "now", read(RTC .. "since_epoch"), "state", powerd:getPowerdState())
end

function ClockTest.woke(slept)
    logger.info("Kaft clock: woke, way", WAYS[(ClockTest.turn - 1) % #WAYS + 1], "slept", slept)
    -- The clock jumped 9 hours ahead on 29 Dec: did the time change, or the time zone?
    logOutput("time", "echo \"utc $(date -u +%H:%M), local $(date +%H:%M%z), Kaft " .. os.date("%H:%M%z") .. ", $(readlink -f /etc/localtime), TZ=$TZ\"")
    ClockTest.turn = ClockTest.turn + 1
    if ClockTest.turn <= #WAYS + 1 then -- what powerd says about each way, once
        logOutput("system", "grep -i 'powerd' /var/log/messages | grep -i 'rtc\\|suspend\\|alarm\\|hibernat' | tail -n 12")
    end
end

return ClockTest
