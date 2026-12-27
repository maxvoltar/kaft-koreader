local BD = require("ui/bidi")
local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Geom = require("ui/geometry")
local Kit = require("ui/kaft/kit")
local RightContainer = require("ui/widget/container/rightcontainer")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local Widget = require("ui/widget/widget")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local Screen = Device.screen

-- Kaft: a folded page corner (Figma 269:61534), drawn as on CrossPoint. The fold is filled with paper,
-- so the text under it does not show.
local Corner = Widget:extend{ size = nil }

function Corner:getSize() return Geom:new{ w = self.size, h = self.size } end

function Corner:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.size, h = self.size }
    local unit = 32 / self.size -- design px per screen px
    local mirrored = BD.mirroredUILayout()
    for row = 0, self.size - 1 do
        local v = (row + 0.5) * unit
        for col = 0, self.size - 1 do
            local u = (col + 0.5) * unit
            local dx, dy = 4 - u, v - 28
            local round = dx > 0 and dy > 0 and dx * dx + dy * dy or 0
            if round <= 16 then -- inside the rounded outer corner
                local paper = u >= 2 and v <= 30 and v >= u - 2 and round <= 4
                bb:setPixel(mirrored and x + self.size - 1 - col or x + col, y + row,
                    paper and Blitbuffer.COLOR_WHITE or Blitbuffer.COLOR_BLACK)
            end
        end
    end
end

local ReaderDogear = WidgetContainer:extend{}

function ReaderDogear:init()
    -- Kaft: one size, whatever the margins of the book.
    self.dogear_min_size = Kit.px(32)
    self.dogear_max_size = Kit.px(32)
    self.dogear_size = nil
    self.icon = nil
    self.dogear_y_offset = 0
    self.top_pad = nil
    self:setupDogear()
    self:resetLayout()
end

function ReaderDogear:setupDogear(new_dogear_size)
    if not new_dogear_size then
        new_dogear_size = self.dogear_max_size
    end
    if new_dogear_size ~= self.dogear_size then
        self.dogear_size = new_dogear_size
        if self[1] then
            self[1]:free()
        end
        self.icon = Corner:new{ size = self.dogear_size }
        self.top_pad = VerticalSpan:new{width = self.dogear_y_offset}
        self.vgroup = VerticalGroup:new{
            self.top_pad,
            self.icon,
        }
        self[1] = RightContainer:new{
            dimen = Geom:new{w = Screen:getWidth(), h = self.dogear_y_offset + self.dogear_size},
            self.vgroup
        }
    end
end

function ReaderDogear:onReadSettings(config)
    if self.ui.rolling then
        -- Adjust to CreDocument margins (as done in ReaderTypeset)
        local configurable = self.ui.document.configurable
        local margins = { configurable.h_page_margins[1], configurable.t_page_margin,
                          configurable.h_page_margins[2], configurable.b_page_margin }
        self:onSetPageMargins(margins)
    end
end

function ReaderDogear:onSetPageMargins(margins)
    if not self.ui.rolling then
        -- we may get called by readerfooter (when hiding the footer)
        -- on pdf documents and get margins=nil
        return
    end
    local margin_top, margin_right = margins[2], margins[3]
    -- As the icon is squared, we can take the max() instead of the min() of
    -- top & right margins and be sure no text is hidden by the icon
    -- (the provided margins are not scaled, so do as ReaderTypeset)
    local margin = Screen:scaleBySize(math.max(margin_top, margin_right))
    local new_dogear_size = math.min(self.dogear_max_size, math.max(self.dogear_min_size, margin))
    self:setupDogear(new_dogear_size)
end

function ReaderDogear:updateDogearOffset()
    if not self.ui.rolling then
        return
    end
    self.dogear_y_offset = 0
    if self.view.view_mode == "page" then
        self.dogear_y_offset = self.ui.document:getHeaderHeight()
    end
    -- Update components heights and positionnings
    if self[1] then
        self[1].dimen.h = self.dogear_y_offset + self.dogear_size
        self.top_pad.width = self.dogear_y_offset
        self.vgroup:resetLayout()
    end
end

function ReaderDogear:onReaderReady()
    self:updateDogearOffset()
end

function ReaderDogear:onDocumentRerendered()
    -- Catching the top status bar toggling with :onSetStatusLine()
    -- would be too early. But "DocumentRerendered" is sent after
    -- it has been applied
    self:updateDogearOffset()
end

function ReaderDogear:onChangeViewMode()
    -- No top status bar when switching between page and scroll mode
    self:updateDogearOffset()
end

function ReaderDogear:resetLayout()
    -- NOTE: RightContainer aligns to the right of its *own* width...
    self[1].dimen.w = Screen:getWidth()
end

function ReaderDogear:getRefreshRegion()
    -- We can't use self.dimen because of the width/height quirks of Left/RightContainer, so use the corner's...
    return self.icon.dimen
end

function ReaderDogear:onSetDogearVisibility(visible)
    self.view.dogear_visible = visible
    return true
end

return ReaderDogear
