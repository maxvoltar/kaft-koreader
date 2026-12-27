describe("Font module", function()
    local Font
    setup(function()
        require("commonrequire")
        Font = require("ui/font")
    end)
    it("should get face", function()
        local f
        f = Font:getFace('cfont', 18)
        assert.are_not.equals(f.ftsize, nil)
        f = Font:getFace('tfont', 16)
        assert.are_not.equals(f.ftsize, nil)
        f = Font:getFace('hfont', 12)
        assert.are_not.equals(f.ftsize, nil)
    end)
    it("should open one variable font at every weight", function()
        -- How much ink an M takes: heavier strokes take more.
        local function ink(weight)
            local bb = Font:getFace("kaft" .. weight, 40).ftsize:renderGlyph(("M"):byte()).bb
            local sum = 0
            for y = 0, bb:getHeight() - 1 do
                for x = 0, bb:getWidth() - 1 do sum = sum + bb:getPixel(x, y).a end
            end
            return sum
        end
        local medium, semibold, bold = ink(500), ink(600), ink(700)
        assert.is_true(medium < semibold)
        assert.is_true(semibold < bold)
        -- Opening the other weights left the first one alone.
        assert.are.equal(medium, ink(500))
    end)
    it("should use the bold of a variable font", function()
        local face, bold = Font:getAdjustedFace(Font:getFace("cfont", 18), true)
        assert.is_true(bold)
        assert.are.equal(700, select(2, require("ui/kaft/varfont").split(face.realname)))
    end)
    it("should follow the text weight, also past what the font has", function()
        local extra = G_reader_settings:readSetting("kaft_ui_weight")
        G_reader_settings:saveSetting("kaft_ui_weight", 3)
        Font:applyUIFont()
        local split = require("ui/kaft/varfont").split
        assert.are.equal(850, select(2, split(Font.fontmap.tfont)))
        assert.is_true(Font:getFace("NotoSans-Regular.ttf#650", 20).grow > 0)
        assert.is_nil(Font:getFace("cfont", 20).grow)
        G_reader_settings:saveSetting("kaft_ui_weight", extra)
        Font:applyUIFont()
        assert.are.equal(500, select(2, split(Font.fontmap.cfont)))
    end)
end)
