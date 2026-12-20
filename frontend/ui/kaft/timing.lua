--[[--
Timing lines in the log, for test builds only.
]]

local logger = require("logger")
local time = require("ui/time")

local Timing = {}

function Timing.now() return time.now() end

function Timing.log(label, start)
    logger.info("Kaft timing:", label, time.to_ms(time.since(start)), "ms")
end

return Timing
