describe("Kaft shared reader settings", function()
    local Shared
    local key = "kaft_reader_settings"

    setup(function()
        require("commonrequire")
        Shared = require("ui/kaft/shared")
    end)

    before_each(function()
        G_reader_settings:delSetting(key)
        require("readhistory").hist = {}
    end)

    after_each(function()
        G_reader_settings:delSetting(key)
    end)

    it("aligns text left for someone who never read a book", function()
        local book = { data = {} }
        Shared.apply(book)
        assert.is_true(book.data.style_tweaks.text_align_most_left)
    end)

    it("keeps the alignment of someone who already reads", function()
        for _i, tweaks in ipairs({ { text_align_most_justify = true }, { paragraph_indent_5 = true } }) do
            G_reader_settings:saveSetting(key, { copt_font_size = 22, style_tweaks = tweaks })
            local book = { data = {} }
            Shared.apply(book)
            assert.is.same(tweaks, book.data.style_tweaks)
        end
    end)
end)
