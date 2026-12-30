--[[--
The levels of the light, for the control panel and for the swipes along the sides of a book's page.
]]

local Device = require("device")

local Light = {
    WARMTH_STEP = 10,
}

-- Small steps where the light is low, larger ones where the eye no longer sees the difference.
local BRIGHTNESS = { 0, 1, 2, 3, 5, 7, 10, 15, 20, 30, 40, 50, 60, 70, 80, 90, 100 }

--- The steps this light can show: a Kindle has 24 levels, others 100.
function Light.brightnessSteps(min, max)
    local steps = {}
    for _i, percent in ipairs(BRIGHTNESS) do
        local level = min + math.floor((max - min) * percent / 100 + 0.5)
        if percent > 0 then level = math.max(level, min + 1) end
        if #steps == 0 or level > steps[#steps].level then table.insert(steps, { percent = percent, level = level }) end
    end
    return steps
end

function Light.nearestStep(steps, level)
    local best = 1
    for i, step in ipairs(steps) do
        if math.abs(step.level - level) < math.abs(steps[best].level - level) then best = i end
    end
    return best
end

--- The brightness now, as an index in steps. A light that is off is at the lowest one.
function Light.brightnessNow(steps)
    local powerd = Device:getPowerDevice()
    return Light.nearestStep(steps, powerd:isFrontlightOn() and powerd:frontlightIntensity() or powerd.fl_min)
end

--- True while the auto warmth schedule sets the warmth.
function Light.autoWarmth()
    return (G_reader_settings:readSetting("autowarmth_activate") or 0) ~= 0
        and G_reader_settings:nilOrTrue("autowarmth_control_warmth")
end

return Light
