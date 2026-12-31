describe("Kaft contents", function()
    local Contents

    setup(function()
        require("commonrequire")
        Contents = require("ui/kaft/contents")
    end)

    local function flat(list)
        local out = {}
        for i, entry in ipairs(list) do out[i] = entry.depth .. " " .. entry.title end
        return out
    end

    it("reads an NCX, without its page list and book title", function()
        assert.is.same({ "1 Part & one", "2 Sub", "1 Two" }, flat(Contents.fromNcx([[<ncx><docTitle><text>Book</text></docTitle>
            <navMap><navPoint id="a"><navLabel><text>Part &amp; one</text></navLabel><content src="a.xhtml"/>
            <navPoint id="b"><navLabel><text> Sub </text></navLabel><content src="b.xhtml"/></navPoint></navPoint>
            <navPoint id="c"><navLabel><text>Two</text></navLabel><content src="c.xhtml"/></navPoint></navMap>
            <pageList><pageTarget><navLabel><text>1</text></navLabel></pageTarget></pageList></ncx>]])))
    end)

    it("reads only the toc of a navigation document, with headings that have no link", function()
        assert.is.same({ "1 One more", "1 Part two", "2 Three" }, flat(Contents.fromNav([[<html><body>
            <nav epub:type="landmarks"><ol><li><a href="x">Cover</a></li></ol></nav>
            <nav epub:type="toc"><h1>Contents</h1><ol><li><a href="a">One <span>more</span></a></li>
            <li><span>Part two</span><ol><li><a href="b">Three</a></li></ol></li></ol></nav></body></html>]])))
    end)

    it("finds as many chapters in a book as the engine", function()
        local file = "spec/front/unit/data/juliet.epub"
        local doc = require("document/documentregistry"):openDocument(file)
        doc:render()
        local toc = doc:getToc()
        doc:close()
        assert.is_true(#toc > 0)
        assert.is.same(#toc, #Contents.read(file))
    end)

    it("leaves other files to the engine", function()
        assert.is_nil(Contents.read("spec/front/unit/data/tall.pdf"))
    end)
end)
