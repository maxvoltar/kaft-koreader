describe("Kaft control panel", function()
    local ControlPanel, Device, Rows
    setup(function()
        require("commonrequire")
        Device = require("device")
        Rows = require("ui/kaft/rows")
        ControlPanel = require("ui/kaft/controlpanel")
    end)
    it("follows a drag back to where it started", function()
        local powerd, set, levels = Device:getPowerDevice(), nil, {}
        local has_light, has_warmth, set_intensity, slider =
            Device.hasFrontlight, Device.hasNaturalLight, powerd.setIntensity, Rows.slider
        Device.hasFrontlight = function() return true end
        Device.hasNaturalLight = function() return false end
        powerd.setIntensity = function(_, level) table.insert(levels, level) end
        local value
        Rows.slider = function(panel, bb, x, y, w, s)
            set, value = set or s.set, value or s.value -- the one a drag holds on to
            return slider(panel, bb, x, y, w, s)
        end
        local panel = ControlPanel:new{}
        panel:draw(require("ffi/blitbuffer").new(Device.screen:getWidth(), Device.screen:getHeight()))
        local other = value > 2 and value - 2 or value + 2
        set(other)
        set(other)
        set(value)
        Device.hasFrontlight, Device.hasNaturalLight, powerd.setIntensity, Rows.slider =
            has_light, has_warmth, set_intensity, slider
        assert.is.equal(2, #levels)
        assert(levels[1] ~= levels[2], "the way back was not set")
    end)
end)
