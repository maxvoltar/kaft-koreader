describe("Kaft's drawing next to the screen", function()
    local Blitbuffer, Device, Geom, OffScreen, Screen, UIManager, Widget, ffi, time
    local now, old_now, old_enabled, live

    setup(function()
        require("commonrequire")
        ffi = require("ffi")
        Blitbuffer = require("ffi/blitbuffer")
        Device = require("device")
        Geom = require("ui/geometry")
        UIManager = require("ui/uimanager")
        Widget = require("ui/widget/widget")
        time = require("ui/time")
        OffScreen = require("ui/kaft/offscreen")
        Screen = Device.screen
        old_now, old_enabled = OffScreen.now, OffScreen.enabled
    end)

    before_each(function()
        now = time.s(100)
        OffScreen.now = function() return now end
        OffScreen.enabled = true
        OffScreen.sent_at = nil
        UIManager:quit()
        live = ffi.cast("uint8_t *", Screen.bb.data) -- what the Kobo reads from
        Screen.bb:fill(Blitbuffer.COLOR_BLACK)
    end)

    after_each(function() UIManager:quit() end)

    teardown(function()
        OffScreen.now, OffScreen.enabled, OffScreen.sent_at = old_now, old_enabled, nil
    end)

    -- Like a page of Kaft: everything white first, then what is on it. seen: the screen's first pixel in between.
    local function page()
        local widget
        widget = Widget:new{
            covers_fullscreen = true,
            dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() },
            paintTo = function(_, bb)
                bb:fill(Blitbuffer.COLOR_WHITE)
                widget.seen = live[0]
                bb:paintRect(0, 0, 10, 10, Blitbuffer.COLOR_BLACK)
            end,
        }
        return widget
    end
    local function again(widget)
        UIManager:setDirty(widget, "ui")
        UIManager:forceRePaint()
    end

    it("never shows a half drawn page to a Kobo that still copies the one before", function()
        local widget = page()
        UIManager:show(widget, "ui")
        UIManager:forceRePaint()
        now = now + time.ms(2)
        again(widget)
        assert.are.equal(0, widget.seen)
        assert.are.equal(0, live[0])
        assert.are.equal(0xFF, live[tonumber(Screen.bb.stride) * 20])
        assert.is_true(ffi.cast("uint8_t *", Screen.bb.data) == live)
    end)

    it("draws straight on the screen when the last update is long done", function()
        local widget = page()
        UIManager:show(widget, "ui")
        UIManager:forceRePaint()
        assert.are.equal(0xFF, widget.seen)
        now = now + time.ms(OffScreen.COPIED)
        again(widget)
        assert.are.equal(0xFF, widget.seen)
    end)

    it("does nothing on other devices", function()
        OffScreen.enabled = false
        local widget = page()
        UIManager:show(widget, "ui")
        UIManager:forceRePaint()
        again(widget)
        assert.are.equal(0xFF, widget.seen)
    end)

    it("keeps what the widget doesn't draw", function()
        local widget = page()
        UIManager:show(widget, "ui")
        UIManager:forceRePaint()
        widget.paintTo = function(_, bb) bb:paintRect(30, 30, 5, 5, Blitbuffer.COLOR_BLACK) end
        again(widget)
        assert.are.equal(0, live[0])
        assert.are.equal(0xFF, live[tonumber(Screen.bb.stride) * 20])
        assert.are.equal(0, Screen.bb:getPixel(32, 32):getColor8().a)
    end)

    -- A Libra 2 has 1264 pixels in rows of 1280 bytes. Drawing over the full width also fills those last 16 bytes.
    it("has room for all that is drawn on a screen with longer rows", function()
        local old_bb, old_alloc = Screen.bb, OffScreen.alloc
        local past
        local size
        finally(function() Screen.bb, OffScreen.alloc = old_bb, old_alloc end)
        OffScreen.alloc = function(bytes)
            size = bytes
            local memory = ffi.C.malloc(bytes + 64)
            past = ffi.cast("uint8_t *", memory) + bytes
            ffi.fill(past, 64, 0x55)
            return memory
        end
        local w, h = Screen:getWidth(), Screen:getHeight()
        Screen.bb = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8, nil, w + 16, w + 16)
        OffScreen.sent_at = now
        OffScreen.start()
        Screen.bb:paintRect(0, 0, w, h, Blitbuffer.COLOR_WHITE)
        Screen.bb:fill(Blitbuffer.COLOR_WHITE)
        for i = 0, 63 do assert.are.equal(0x55, past[i]) end
        OffScreen.finish()
        assert.is_truthy(size)
        assert.are.equal(0xFF, Screen.bb:getPixel(w - 1, h - 1):getColor8().a)
    end)

    it("is only for Kobos with this way of copying", function()
        local function device(kobo, mtk)
            return { isKobo = function() return kobo end, isMTK = function() return mtk end }
        end
        assert.is_true(OffScreen.isNeeded(device(true, false)))
        assert.is_false(OffScreen.isNeeded(device(true, true)))
        assert.is_false(OffScreen.isNeeded(device(false, false)))
    end)
end)
