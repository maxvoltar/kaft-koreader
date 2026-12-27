describe("Kaft updates", function()
    local Updates, Version
    setup(function()
        require("commonrequire")
        Version = require("version")
        Updates = require("ui/kaft/updates")
    end)
    before_each(function() Version.version, Version.commit = 202607020532, "68a863c" end)
    teardown(function() Version.version, Version.commit = nil, nil end)

    local function github(compared)
        return function(url)
            if url:find("/releases", 1, true) then
                return { { draft = true, tag_name = "draft" }, { tag_name = "alpha-9", html_url = "https://example.com/alpha-9" } }
            end
            assert.truthy(url:find("/compare/68a863c...alpha-9", 1, true))
            return compared
        end
    end

    it("finds a release with changes this build does not have", function()
        assert.is.same({ name = "alpha-9", url = "https://example.com/alpha-9" }, Updates.newer(github({ ahead_by = 3 })))
    end)
    it("finds nothing when this build has it all", function()
        assert.is_false(Updates.newer(github({ ahead_by = 0 })))
    end)
    it("does not say up to date when GitHub gives no answer", function()
        assert.is_nil(Updates.newer(function() end))
        assert.is_nil(Updates.newer(github(nil)))
    end)
end)
