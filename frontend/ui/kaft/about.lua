--[[--
Settings > System > About: what this device is and what it runs, as on CrossPoint.

The labels are always in English, so a photo of this screen helps with a problem in any language.
]]

local Device = require("device")
local Version = require("version")
local util = require("util")
local Screen = Device.screen

local About = {}

local function size(bytes)
    if bytes >= 1024 ^ 3 then return string.format("%.1f GB", bytes / 1024 ^ 3) end
    return string.format("%d MB", bytes / 1024 ^ 2 + 0.5)
end

local function yesNo(value) return value and "Yes" or "No" end

function About.level()
    return { title = "About", rows = function()
        local rows = {
            { icon = "logo", text = "Kaft", value = "maxvoltar.com/kaft", desc = "A KOReader fork redesigned from scratch." },
        }
        local function add(text, value) table.insert(rows, { text = text, value = value }) end
        add("Device", Device.model)
        add("Version", require("ui/kaft/version"))
        add("KOReader", (Version:getCurrentRevision()))
        local disk = util.diskUsage(Device.home_dir or ".")
        if disk.total then
            add("Storage size", size(disk.total))
            add("Storage used", size(disk.used))
            add("Storage free", size(disk.available))
        end
        add("Resolution", Screen:getWidth() .. "x" .. Screen:getHeight())
        add("Touch", yesNo(Device:isTouchDevice()))
        add("Frontlight", yesNo(Device:hasFrontlight()))
        add("Warm light", yesNo(Device:hasNaturalLight()))
        add("License", "AGPL v3")
        return rows
    end }
end

return About
