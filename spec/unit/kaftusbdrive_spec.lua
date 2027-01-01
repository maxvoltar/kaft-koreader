describe("Kaft USB drive", function()
    local Books, Drive, Updates, archiver, util, dir
    setup(function()
        require("commonrequire")
        Books = require("ui/kaft/books")
        Drive = require("ui/kaft/dropdrive")
        Updates = require("ui/kaft/updates")
        archiver = require("ffi/archiver")
        util = require("util")
        dir = require("datastorage"):getDataDir() .. "/kaft-usb-spec"
    end)
    local mount
    before_each(function()
        util.makePath(dir .. "/drive")
        util.makePath(dir .. "/library")
        mount, Drive.MOUNT = Drive.MOUNT, dir .. "/drive"
    end)
    after_each(function()
        Drive.MOUNT = mount
        require("ffi/util").purgeDir(dir)
    end)

    local function put(path, text)
        util.makePath((dir .. "/" .. path):match("^(.*)/"))
        local file = io.open(dir .. "/" .. path, "wb")
        file:write(text)
        file:close()
    end
    local function get(path)
        local file = io.open(dir .. "/" .. path, "rb")
        if not file then return end
        local text = file:read("*a")
        file:close()
        return text
    end

    it("makes an empty drive that counts as ejected", function()
        local image = dir .. "/image"
        assert.is_true(Drive.format(image, 64 * 1024 ^ 2))
        assert.is_false(Drive.isDirty(image))
        local file = io.open(image, "r+b")
        file:seek("set", 32 * 512 + 7)
        file:write("\7") -- what a computer does while it is writing
        file:close()
        assert.is_true(Drive.isDirty(image))
        put("other", "no drive")
        assert.is_nil(Drive.isDirty(dir .. "/other"))
    end)
    it("finds books in folders, not what the computer adds", function()
        put("drive/One.epub", "1")
        put("drive/Series/Two.epub", "22")
        put("drive/.Trashes/Old.epub", "3")
        put("drive/System Volume Information/x.txt", "4")
        local files, unpacked = Drive.files()
        assert.is_false(unpacked)
        assert.is.same({
            { path = dir .. "/drive/One.epub", name = "One.epub", folder = "", size = 1 },
            { path = dir .. "/drive/Series/Two.epub", name = "Two.epub", folder = "Series", size = 2 },
        }, files)
    end)
    it("sees an unpacked Kaft package, and takes no books from it", function()
        put("drive/kaft-kindlehf-1.3.0/koreader/reader.lua", "")
        put("drive/kaft-kindlehf-1.3.0/koreader/README.md", "")
        local files, unpacked = Drive.files()
        assert.is_true(unpacked)
        assert.is.same({}, files)
    end)
    it("keeps folders, except those the library skips", function()
        assert.is.same("Series/Part 1", Books.folderFor("Series/Part 1"))
        assert.is.same("", Books.folderFor("koreader/history"))
        assert.is.same("", Books.folderFor("kaft/screenshots"))
        assert.is.same("", Books.folderFor("System"))
        assert.is.same("", Books.folderFor("Book.sdr"))
    end)
    it("never replaces a book", function()
        put("library/One.epub", "old")
        put("drive/One.epub", "new")
        local file = Drive.files()[1]
        assert.is_true(Drive.addBook(file, dir .. "/library"))
        assert.is_true(Drive.addBook(file, dir .. "/library")) -- once more: already there
        assert.is.same("old", get("library/One.epub"))
        assert.is.same("new", get("library/One (2).epub"))
        assert.is_nil(get("library/One (3).epub"))
    end)
    it("leaves nothing behind when a book can't be read completely", function()
        put("drive/One.epub", "new")
        local file = Drive.files()[1]
        file.size = 10
        assert.is_false((Drive.addBook(file, dir .. "/library")))
        assert.is_nil(get("library/One.epub"))
        assert.is_nil(get("library/One.epub.part"))
    end)
    it("only accepts a whole update for this reader", function()
        local path = dir .. "/package.zip"
        local zip = archiver.Writer:new()
        zip:open(path, "zip")
        zip:addFileFromMemory("koreader/git-rev", "v2026.07.2-456-g8397824_2026-12-19_kindlehf\n")
        zip:addFileFromMemory("koreader/reader.lua", "-- " .. ("Kaft "):rep(100))
        zip:addFileFromMemory("koreader/frontend/ui/kaft/version.lua", 'return "1.3.0"\n')
        zip:close()
        assert.is.same("1.3.0", Updates.examine(path, "kindlehf"))
        assert.is_nil((Updates.examine(path, "kobo")))
        put("cut.zip", get("package.zip"):sub(1, 200))
        assert.is_nil((Updates.examine(dir .. "/cut.zip", "kindlehf")))
    end)
end)
