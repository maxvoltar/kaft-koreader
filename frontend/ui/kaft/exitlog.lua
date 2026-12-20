--[[--
Test build only: when each step of leaving Kaft happens, by the device's uptime.
]]

return function(label)
    local f = io.open("/proc/uptime")
    local up = f and f:read("*n")
    if f then f:close() end
    require("logger").info("Kaft exit:", label, "at", up)
end
