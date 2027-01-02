describe("Kaft when a font can't be opened", function()
    local Font, regular
    setup(function()
        require("commonrequire")
        Font = require("ui/font")
    end)
    before_each(function() regular = Font.fontmap.cfont end)
    after_each(function() Font.fontmap.cfont = regular end)

    it("shows the interface in Allo", function()
        Font.fontmap.cfont = "/nowhere/Gone.ttf#500"
        local face = Font:getFace("cfont", 21)
        assert.are.equal("cfont", face.orig_font)
        assert.is_true(face.ftsize:getHeightAndAscender() > 0)
    end)
    it("still says that other fonts are missing, and text shows without them", function()
        assert.is_nil(Font:getFace("/nowhere/Gone.ttf", 21))
        local text = require("ui/widget/textwidget"):new{ text = "Kaft", face = nil }
        assert.is_true(text:getWidth() > 0)
        text:free()
    end)
end)
