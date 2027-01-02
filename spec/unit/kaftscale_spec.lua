describe("Kaft scale", function()
    local Scale
    setup(function() require("commonrequire") end)
    before_each(function()
        package.loaded["ui/kaft/scale"] = nil
        Scale = require("ui/kaft/scale")
        for _i, key in ipairs({ "kaft_size", "kaft_scale", "screen_dpi" }) do G_reader_settings:delSetting(key) end
    end)
    after_each(function()
        for _i, key in ipairs({ "kaft_size", "kaft_scale", "screen_dpi" }) do G_reader_settings:delSetting(key) end
        package.loaded["ui/kaft/scale"] = nil
    end)
    -- A reader with this screen, and how large 1000 comes out on it.
    local function size(w, h, dpi)
        local screen = { getWidth = function() return w end, getHeight = function() return h end }
        screen.scaleBySize = function() end
        Scale.apply({ screen = screen, display_dpi = dpi, isSDL = function() return false end })
        return screen:scaleBySize(1000)
    end
    local function near(a, b) assert(math.abs(a - b) <= 10, a .. " / " .. b) end
    local function old(w, factor) return 1000 * w / 600 * factor end

    it("leaves 7 inch as it was", function() near(size(1264, 1680, 300), old(1264, 0.9)) end)
    it("makes M on 6 inch what L was", function() near(size(1072, 1448, 300), old(1072, 1)) end)
    it("looks the same on a 6 inch screen with fewer pixels", function()
        near(size(758, 1024, 212) / 212 * 300, size(1072, 1448, 300))
    end)
    it("is the same in landscape", function() assert.is.equal(size(1264, 1680, 300), size(1680, 1264, 300)) end)
    it("keeps a size picked earlier as close as it can", function()
        G_reader_settings:saveSetting("kaft_scale", "L")
        near(size(1072, 1448, 300), old(1072, 1))
        assert.is.equal("M", Scale.current())
        assert.is_nil(G_reader_settings:readSetting("kaft_scale"))
    end)
    it("keeps the pick on 7 inch", function()
        G_reader_settings:saveSetting("kaft_scale", "S")
        size(1264, 1680, 300)
        assert.is.equal("S", Scale.current())
    end)
end)
