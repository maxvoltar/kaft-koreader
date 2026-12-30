describe("Kaft name", function()
    local _
    setup(function() require("commonrequire"); _ = require("gettext") end)
    it("replaces KOReader in every language", function()
        for __, lang in ipairs{ "C", "nl_NL", "fr", "de", "ja", "ar" } do
            _.changeLang(lang)
            assert.is_nil(_("Exit KOReader"):find("KOReader", 1, true)); assert.truthy(_("Exit KOReader"):find("Kaft", 1, true))
            assert.is_nil(_("Restart KOReader"):find("KOReader", 1, true))
            if lang == "C" then assert.is.same("Registered to KOReader server.", _("Registered to KOReader server.")) end
        end
        local langs = {}
        for d in require("libs/libkoreader-lfs").dir("l10n") do
            if require("libs/libkoreader-lfs").attributes("l10n/" .. d .. "/koreader.mo", "mode") == "file" then table.insert(langs, d) end
        end
        assert.truthy(#langs > 20)
        for __, lang in ipairs(langs) do
            _.changeLang(lang)
            for msgid in pairs(_.translation) do
                if not (msgid:find("KOReader server", 1, true) or msgid:find("KOReader Wiki", 1, true) or msgid:find("KOReader users", 1, true)
                    or msgid:find("KOReader Notes", 1, true) or msgid:find("KOReader is up to date", 1, true) or msgid == "KOReader") then
                    local text = _(msgid)
                    if type(text) == "string" then assert.is_nil(text:match("K[Oo][Rr]eader"), lang .. ": " .. msgid) end
                end
            end
        end
        _.changeLang("C")
        assert.is.same("Wi-Fi", _("Wi-Fi"))
    end)
    it("shortens English messages and keeps their translations", function()
        _.changeLang("C")
        assert.is.same("Connecting to %1", _("Connecting to network %1…"))
        _.changeLang("nl_NL")
        assert.is.same("Verbinding maken met netwerk %1…", _("Connecting to network %1…"))
        _.changeLang("C")
    end)
end)
