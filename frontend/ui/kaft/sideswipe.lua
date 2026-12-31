--[[--
Swipes along the sides of a book's page and of the Reading shelf: up or down on the left for brightness,
on the right for warmth.
The light follows the finger and nothing is drawn. UIManager asks here before any widget gets the gesture.
]]

local Device = require("device")
local EdgeSwipe = require("ui/kaft/edgeswipe")
local Light = require("ui/kaft/light")
local Screen = Device.screen

local SideSwipe = {
    SIDE = 1/3,   -- how much of the screen's width counts as a side, the same as in CrossPoint Kaft
    TRAVEL = 0.6, -- how much of the screen's height the finger moves from the lowest level to the highest
}

function SideSwipe.available()
    return Device:isTouchDevice() and Device:hasFrontlight()
end

function SideSwipe.enabled()
    return SideSwipe.available() and G_reader_settings:nilOrTrue("kaft_side_swipes")
end

function SideSwipe.setEnabled(on)
    G_reader_settings:saveSetting("kaft_side_swipes", on)
end

--- True where a finger that goes up or down is for the light.
function SideSwipe.onSide(pos)
    local w = Screen:getWidth()
    return pos.x < w * SideSwipe.SIDE or pos.x >= w * (1 - SideSwipe.SIDE)
end

-- What a finger on this side changes: where it is now, how many levels there are and how to set one.
local function brightness()
    local powerd = Device:getPowerDevice()
    local steps = Light.brightnessSteps(powerd.fl_min, powerd.fl_max)
    return { now = Light.brightnessNow(steps), min = 1, max = #steps,
        set = function(i) powerd:setIntensity(steps[i].level) end }
end

local function warmth()
    if not Device:hasNaturalLight() or Light.autoWarmth() then return end
    local powerd = Device:getPowerDevice()
    if not powerd:isFrontlightOn() then return end -- nothing to see
    return { now = math.floor(powerd:frontlightWarmth() / Light.WARMTH_STEP + 0.5), min = 0, max = 100 / Light.WARMTH_STEP,
        set = function(i) powerd:setWarmth(i * Light.WARMTH_STEP) end }
end

-- True on a book's page and on the Reading shelf, when they don't need the finger for something else.
local function worksHere()
    local top
    for widget in require("ui/uimanager"):topdown_widgets_iter() do
        if not widget.toast then top = widget break end
    end
    if not top then return false end
    local library = require("ui/kaft/library").instance
    if top == library then return library:onReading() end
    local reader = require("apps/reader/readerui").instance
    if not reader or not reader.document or top ~= reader.dialog then return false end
    local view, paging = reader.view, reader.paging
    if view.view_mode == "scroll" or view.page_scroll then return false end -- there the finger moves the text
    if paging and (paging.page_flipping_mode or paging.bookmark_flipping_mode) then return false end
    return true
end

-- The light a finger that went from start to pos is for, false for none, nil when it isn't clear yet.
local function begin(start, pos)
    local w, h = Screen:getWidth(), Screen:getHeight()
    local dx, dy = math.abs(pos.x - start.x), math.abs(pos.y - start.y)
    if dy <= dx then return false end
    if dy < 2 * dx then return end -- slanted: a page turn often starts with such a curve
    -- The top and bottom edges have swipes of their own.
    if start.y <= h * EdgeSwipe.BAND or start.y >= h * (1 - EdgeSwipe.BAND) then return false end
    if not SideSwipe.enabled() or not SideSwipe.onSide(start) then return false end
    if not worksHere() then return false end
    local light
    if start.x < w / 2 then light = brightness() else light = warmth() end
    if not light then return false end
    light.y = start.y
    light.step = h * SideSwipe.TRAVEL / (light.max - light.min)
    return light
end

local function follow(light, y)
    local moved = (light.y - y) / light.step
    moved = moved < 0 and math.ceil(moved) or math.floor(moved)
    if moved == 0 then return end
    -- Past the end the finger moves on without effect, and coming back works right away.
    light.y = light.y - moved * light.step
    local now = math.max(light.min, math.min(light.max, light.now + moved))
    if now == light.now then return end
    light.now = now
    light.set(now)
end

local current -- this contact: false when it is not one of ours, nil when that isn't known yet

--- Returns true when the gesture was one of these swipes and is dealt with.
function SideSwipe.handle(ges)
    local kind = ges.ges
    if kind == "pan" and ges.start_pos then
        if current == nil then current = begin(ges.start_pos, ges.pos) end
        if not current then return false end
        follow(current, ges.pos.y)
        return true
    end
    local light = current
    current = nil
    if kind == "swipe" and light == nil and ges.end_pos then light = begin(ges.pos, ges.end_pos) end -- too quick for a pan
    if not light or kind ~= "swipe" and kind ~= "multiswipe" and kind ~= "pan_release" then return false end
    follow(light, (ges.end_pos or ges.pos).y)
    Device:getPowerDevice():updateResumeFrontlightState()
    return true
end

return SideSwipe
