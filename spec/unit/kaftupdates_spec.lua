describe("Kaft updates", function()
    local Updates, archiver, sha256, dir
    setup(function()
        require("commonrequire")
        Updates = require("ui/kaft/updates")
        archiver = require("ffi/archiver")
        sha256 = require("ffi/sha2").sha256
        dir = require("datastorage"):getDataDir() .. "/kaft-updates-spec/"
        require("util").makePath(dir)
    end)
    teardown(function() require("ffi/util").purgeDir(dir) end)

    local digest = ("ab"):rep(32)
    local function github(tag)
        return function(url)
            assert.is.same(Updates.LATEST, url)
            return { tag_name = tag, assets = {
                { name = "kaft-kindle-" .. tag .. ".zip", size = 1, digest = "sha256:" .. digest, browser_download_url = "wrong" },
                { name = "kaft-kindlehf-" .. tag .. ".zip", size = 2, digest = "sha256:" .. digest, browser_download_url = "right" },
            } }
        end
    end

    it("finds the package of this reader in a newer release", function()
        assert.is.same({ version = "1.10.0", url = "right", size = 2, sha256 = digest },
            Updates.newer(github("1.10.0"), "1.9.3", "kindlehf"))
    end)
    it("finds nothing in the same or an older release", function()
        assert.is_false(Updates.newer(github("1.2.0"), "1.2.0", "kindlehf"))
        assert.is_false(Updates.newer(github("1.2.0"), "1.3.0", "kindlehf"))
        assert.is_false(Updates.newer(github("alpha-9"), "1.2.0", "kindlehf"))
    end)
    it("offers a release to its own release candidates", function()
        assert.is.same("1.2.0", Updates.newer(github("1.2.0"), "1.2.0-rc.1", "kindlehf").version)
    end)
    it("finds nothing for a reader without a package", function()
        assert.is_false(Updates.newer(github("1.3.0"), "1.2.0", "bookeen"))
    end)
    it("does not say up to date when GitHub gives no answer", function()
        assert.is_nil(Updates.newer(function() return nil, "timeout" end, "1.2.0", "kindlehf"))
        assert.is_false(Updates.newer(function() return nil, 404 end, "1.2.0", "kindlehf"))
    end)

    it("reads the short list from the top of the release text", function()
        assert.is.same({ "Scale: a larger interface", "Fixed: old text" }, Updates.whatsNew(
            "Intro\r\n- not this\r\n\r\n## What’s new\r\n\r\nFor all:\r\n- **Scale:** a larger interface\r\n* Fixed: old text\r\n\r\n### Details\r\n- nor this"))
        assert.is.same({ "One" }, Updates.whatsNew("# What's new\n- One"))
        assert.is_nil(Updates.whatsNew("## New\n- One"))
        assert.is_nil(Updates.whatsNew(nil))
    end)

    describe("check", function()
        local path, release
        before_each(function()
            path = dir .. "package.zip"
            local zip = archiver.Writer:new()
            assert.truthy(zip:open(path, "zip"))
            zip:addFileFromMemory("koreader/git-rev", "v2026.07.2-456-g8397824_2026-12-19_kindlehf\n")
            zip:close()
            local file = io.open(path, "rb")
            local data = file:read("*a")
            file:close()
            release = { size = #data, sha256 = sha256(data) }
        end)

        it("accepts the package of the release", function()
            assert.is_true(Updates.check(path, release, "kindlehf"))
        end)
        it("refuses a package for another reader", function()
            assert.is_false((Updates.check(path, release, "kobo")))
        end)
        it("refuses a damaged, cut off or unchecked file", function()
            assert.is_false((Updates.check(path, { size = release.size, sha256 = digest }, "kindlehf")))
            assert.is_false((Updates.check(path, { size = release.size + 1, sha256 = release.sha256 }, "kindlehf")))
            assert.is_false((Updates.check(path, { size = release.size }, "kindlehf")))
        end)
    end)
end)
