--[[--
What turns the page: taps, swipes, both or neither, for the next and the previous page on their own.
]]

local _ = require("gettext")

local PageTurning = {
    GESTURES = {
        { _("Tap & swipe"), "both" }, { _("Tap only"), "tap" }, { _("Swipe only"), "swipe" },
        { _("Inverted tap"), "inverted" }, { _("Disabled"), "off" },
    },
}

local KEYS = { [1] = "kaft_next_page_gesture", [-1] = "kaft_previous_page_gesture" }

--- rel: 1 for the next page, -1 for the previous one.
function PageTurning.gesture(rel)
    local saved = G_reader_settings:readSetting(KEYS[rel])
    if saved then return saved end
    -- KOReader's own switches, one for both directions.
    local tap = G_reader_settings:nilOrFalse("page_turns_disable_tap")
    local swipe = G_reader_settings:nilOrFalse("page_turns_disable_swipe")
    return tap and (swipe and "both" or "tap") or swipe and "swipe" or "off"
end

function PageTurning.setGesture(rel, gesture)
    G_reader_settings:saveSetting(KEYS[rel], gesture)
end

function PageTurning.allowsSwipe(rel)
    local gesture = PageTurning.gesture(rel)
    return gesture == "both" or gesture == "swipe"
end

--- Where a tap in the zone of rel goes: 1, -1 or nil. When one direction takes taps, both zones are its.
function PageTurning.tap(rel)
    local forward, back = PageTurning.gesture(1), PageTurning.gesture(-1)
    local function taps(gesture) return gesture == "both" or gesture == "tap" or gesture == "inverted" end
    if not taps(forward) and not taps(back) then return end
    if not taps(back) then return 1 end
    if not taps(forward) then return -1 end
    if forward == "inverted" or back == "inverted" then return -rel end
    return rel
end

return PageTurning
