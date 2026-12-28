--[[--
Where short messages show: in the clock's place on screens with a status row,
and in the title's place in the reader's status bar.
]]

local Kit = require("ui/kaft/kit")
local Screen = require("device").screen
local UIManager = require("ui/uimanager")
local px = Kit.px

local StatusLine = {
    last = nil, -- the last place drawn, for when the screen it was on just closed
}

--- A place for messages: x, y and w of the usual spot, and the whole row for long ones.
function StatusLine.place(x, y, w, row_x, row_w)
    StatusLine.last = { x = x, y = y, w = w, row_x = row_x, row_w = row_w }
    return StatusLine.last
end

--- The centre of a status row at the top of the screen.
function StatusLine.header()
    local pad, w = px(18), Screen:getWidth()
    -- as wide as fits evenly between the battery and the icons, whichever of them show
    local side = pad + px(18 + 4 + 8) + Kit.textWidth("100%", "caption")
    return StatusLine.place(side, px(16), w - 2 * side, pad, w - 2 * pad)
end

--- Waiting messages have no ellipsis, in any language: "Searching… (tap to cancel)" is "Searching (tap to cancel)".
function StatusLine.clean(text)
    return (tostring(text):gsub("%s*…%s*$", ""):gsub("%s*%.%.%.%s*$", ""):gsub("%s*…(%s*%()", "%1"))
end

--- Where a message goes now.
function StatusLine.slot()
    local top
    for widget in UIManager:topdown_widgets_iter() do
        if not widget.toast and not widget.working then top = widget break end
    end
    if not top then return StatusLine.last or StatusLine.header() end
    if top.status_slot then return top.status_slot end
    if top.name == "ReaderUI" and top.view and top.view.footer_visible then
        local slot = top.view.footer.footer_content.status_slot
        if slot then return slot end
    end
    return StatusLine.header()
end

return StatusLine
