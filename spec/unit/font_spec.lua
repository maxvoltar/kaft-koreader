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
        local VarFont = require("ui/kaft/varfont")
        local widths = {}
        for i, weight in ipairs({ 500, 600, 700 }) do
            local f = Font:getFace(VarFont.name(Font.KAFT_FONT, weight), 40)
            widths[i] = f.ftsize:renderGlyph(("M"):byte()).ax
        end
        assert.is_true(widths[1] < widths[3])
        -- Another size at another weight leaves the first one alone.
        local again = Font:getFace(VarFont.name(Font.KAFT_FONT, 500), 40)
        assert.are.equal(widths[1], again.ftsize:renderGlyph(("M"):byte()).ax)
    end)
    it("should use the bold of a variable font", function()
        local face, bold = Font:getAdjustedFace(Font:getFace("cfont", 18), true)
        assert.is_true(bold)
        assert.are.equal(700, select(2, require("ui/kaft/varfont").split(face.realname)))
    end)
end)
