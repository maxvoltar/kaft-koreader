--[[--
"Welcome to Kaft": the swipes, holds and taps that nothing on a screen shows. Everyone sees it once, over
the library: after installing Kaft, or after the update that brought it (Figma 752:41197).
]]

local Device = require("device")
local Kit = require("ui/kaft/kit")
local Panel = require("ui/kaft/panel")
local Rows = require("ui/kaft/rows")
local SideSwipe = require("ui/kaft/sideswipe")
local TapTargets = require("ui/kaft/taptargets")
local UIManager = require("ui/uimanager")
local _ = require("gettext")
local px = Kit.px

local SEEN = "kaft_welcome_seen"
local BAND = 72 -- the button with the space around it

local Welcome = Panel:extend{
    name = "kaft_welcome",
    covers_fullscreen = true,
    page = 1,
}

-- Only what works on this reader and is switched on.
local function gestures()
    local light = Device:hasFrontlight()
    local warmth = light and Device:hasNaturalLight()
    local list = {
        { text = _("Swipe down from the top"),
            desc = warmth and _("Shows light and warmth controls and more.")
                or light and _("Shows light controls and more.") or _("Shows sleep, inverted colors and more.") },
        { text = _("Swipe up from the bottom"), desc = _("Go back to the home screen.") },
        { text = _("Hold a book, file or word"), desc = _("Shows more options.") },
    }
    if SideSwipe.enabled() then
        table.insert(list, warmth and { text = _("Swipe up or down on the sides"),
                desc = _("Left for brightness, right for warmth. Works while reading and on the home screen.") }
            or { text = _("Swipe up or down on the left"),
                desc = _("Changes the brightness. Works while reading and on the home screen.") })
    end
    table.insert(list, { desc = _("Opens the reading menu, can be customized."),
        text = TapTargets.current().id == "menu_top" and _("Tap the top of a page") or _("Tap the middle of a page") })
    for i, row in ipairs(list) do row.number = i end
    return list
end

function Welcome:setup()
    self.rows = gestures()
end

function Welcome:draw(bb)
    local top, bottom = px(Panel.HEADER_H), self.h - px(BAND)
    bb:paintRect(0, 0, self.w, self.h, Kit.PAPER)
    self:drawStatusRow(bb)
    self:drawHeader(bb, { title = _("Welcome to Kaft"), left = { "logo" } })

    -- At a large Scale the rows take more than one page.
    self.pages = Rows.paginate(self.rows, self.w, bottom - top)
    self.page = math.min(self.page, #self.pages)
    local first, last = unpack(self.pages[self.page])
    local y = top
    for i = first, last do
        y = y + Rows.draw(self, bb, self.rows[i], y, { divider = i < last })
    end
    local more = self.page < #self.pages
    Rows.draw(self, bb, { kind = "button", strong = true, text = more and _("Next") or _("Get started with Kaft"),
        tap = function() self:go(1) end }, bottom)
end

--- Another page. After the last one the screen closes.
function Welcome:go(by)
    local page = self.page + by
    if page > #self.pages then return self:close() end
    if page < 1 then return end
    self.page = page
    self:redraw("ui")
end

function Welcome:back()
    if self.page > 1 then self:go(-1) else self:close() end
end

-- Trying a swipe here must not close the screen, so it only turns the pages.
function Welcome:onSwiped(direction)
    if direction == "west" and self.page < #self.pages then self:go(1) end
    if direction == "east" then self:go(-1) end
end

function Welcome:onKaftNext() self:onSwiped("west") return true end
function Welcome:onKaftPrev() self:onSwiped("east") return true end

-- However it goes away, it doesn't come back: with the button, Back, Home or the swipe from the bottom edge.
function Welcome:close(mode)
    G_reader_settings:makeTrue(SEEN)
    Panel.close(self, mode)
end

--- Shows the screen, unless it was seen before.
function Welcome.showOnce()
    if G_reader_settings:isTrue(SEEN) or not Device:isTouchDevice() then return end
    UIManager:show(Welcome:new{}, "full")
end

return Welcome
