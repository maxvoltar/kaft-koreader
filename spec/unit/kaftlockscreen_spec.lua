describe("Kaft sleep screen on PocketBook", function()
    local Blitbuffer, Device, LockScreen, dir, lfs, executed, old
    setup(function()
        require("commonrequire")
        Blitbuffer = require("ffi/blitbuffer")
        Device = require("device")
        lfs = require("libs/libkoreader-lfs")
        LockScreen = require("ui/kaft/lockscreen")
        dir = require("datastorage"):getDataDir() .. "/kaft-lock-spec"
    end)
    local function put(name, text)
        local file = io.open(dir .. "/" .. name, "wb")
        file:write(text)
        file:close()
    end
    local function get(name)
        local file = io.open(dir .. "/" .. name, "rb")
        if not file then return end
        local text = file:read("*a")
        file:close()
        return text
    end
    local function int(text, at) return text:byte(at) + text:byte(at + 1) * 256 end
    local function setting(key, value)
        if old[key] == nil then old[key] = G_reader_settings:readSetting(key) or false end
        G_reader_settings:saveSetting(key, value)
    end
    local PORTRAIT, LANDSCAPE = "Line/taskmgr_lock_background.bmp", "Line/taskmgr_lock_background_landscape.bmp"
    local execute = os.execute
    before_each(function()
        old, executed = {}, 0
        require("ui/screensaver")
        require("util").makePath(dir .. "/Line")
        LockScreen.DIR = dir .. "/Line"
        os.execute = function() executed = executed + 1 end -- luacheck: ignore 122
        local picture = Blitbuffer.new(200, 300, Blitbuffer.TYPE_BB8)
        picture:fill(Blitbuffer.COLOR_WHITE)
        picture:writeToFile(dir .. "/picture.png", "png")
        picture:free()
        setting("screensaver_type", "document_cover")
        setting("screensaver_document_cover", dir .. "/picture.png")
        setting("screensaver_images_crop_to_fit", true)
    end)
    after_each(function()
        os.execute = execute -- luacheck: ignore 122
        for key, value in pairs(old) do
            if value then G_reader_settings:saveSetting(key, value) else G_reader_settings:delSetting(key) end
        end
        require("ffi/util").purgeDir(dir)
    end)

    it("writes a picture for both ways to hold the screen, once", function()
        LockScreen.update()
        local w, h = Device.screen:getScreenWidth(), Device.screen:getScreenHeight()
        w, h = math.min(w, h), math.max(w, h)
        local portrait, landscape = get(PORTRAIT), get(LANDSCAPE)
        assert.is.same({ "BM", w, h, Device:hasColorScreen() and 24 or 8 }, { portrait:sub(1, 2), int(portrait, 19), int(portrait, 23), int(portrait, 29) })
        assert.is.same({ h, w }, { int(landscape, 19), int(landscape, 23) })
        assert.is.equal(1, executed)
        assert.is_nil(lfs.attributes(dir .. "/Line/kaft-new.bmp"))
        LockScreen.update()
        assert.is.equal(1, executed)
        setting("screensaver_images_crop_to_fit", false)
        LockScreen.update()
        assert.is.equal(2, executed)
    end)
    it("puts back what was there", function()
        put(PORTRAIT, "theirs")
        LockScreen.update()
        setting("screensaver_images_crop_to_fit", false)
        LockScreen.update() -- a second picture must not become "theirs"
        assert.is_not.equal("theirs", get(PORTRAIT))
        setting("screensaver_type", "disable")
        LockScreen.update()
        assert.is.equal("theirs", get(PORTRAIT))
        assert.is_nil(get(LANDSCAPE))
        assert.is_nil(get("Line/taskmgr_lock_background.kaft"))
        LockScreen.update()
        assert.is.equal(3, executed)
    end)
    it("fills the screen or shows the whole cover", function()
        local cover = Blitbuffer.new(200, 300, Blitbuffer.TYPE_BB8)
        cover:fill(Blitbuffer.COLOR_WHITE)
        local function corner(w, h, size)
            local image = LockScreen.compose(cover, w, h, size)
            local value = image:getPixel(0, 0):getColor8().a
            assert.is.same({ w, h }, { image:getWidth(), image:getHeight() })
            image:free()
            return value
        end
        assert.is.equal(0xFF, corner(150, 200, "fill"))
        assert.is.equal(0, corner(150, 200, "fit"))
        assert.is.equal(0xFF, corner(150, 200, "tiled"))
        assert.is.equal(0, corner(200, 150, "fill")) -- sideways: the whole cover
        cover:free()
    end)
end)
