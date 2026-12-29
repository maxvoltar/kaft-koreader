describe("Kaft status bar title", function()
    local StatusBar
    setup(function()
        require("commonrequire")
        StatusBar = require("ui/kaft/statusbar")
    end)

    it("writes the chapter's own number one way", function()
        for _i, name in ipairs{ "3. Storm", "3.Storm", "3: Storm", "3) Storm", "3 - Storm", "3 — Storm",
            "Chapter 3: Storm", "CHAPTER 3 – Storm", "Hoofdstuk 3. Storm" } do
            assert.is.same("3. Storm", StatusBar.chapterLabel(name))
        end
    end)

    it("leaves other names alone", function()
        for _i, name in ipairs{ "Storm", "Chapter 3", "Chapter", "3", "3.", "20 Years Later", "3-D Printing", "3.1 Storm",
            "10:04", "3... 2... 1...", "1984: A Novel", "III. Storm", "Part 2: Storm", "Chapter One: Storm", "3 -", "" } do
            assert.is.same(name, StatusBar.chapterLabel(name))
        end
    end)

    it("joins the book and the chapter", function()
        assert.is.same("Dune - 3. Storm", StatusBar.bookAndChapter("Dune", "Chapter 3: Storm", 10000))
        assert.is.same("Dune", StatusBar.bookAndChapter("Dune", "Dune", 10000))
        assert.is.same("Dune", StatusBar.bookAndChapter("Dune", nil, 10000))
        assert.is.same("3. Storm", StatusBar.bookAndChapter(nil, "3: Storm", 10000))
    end)
end)
