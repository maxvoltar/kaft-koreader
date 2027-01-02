--[[--
The sleep screen of a PocketBook.

The PocketBook draws what it shows while it sleeps by itself, so Kaft can't draw there. But it takes
its picture from two files, one for each way the screen can be held, and uses its own without them.
Kaft keeps the chosen cover or picture in those files.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local RenderImage = require("ui/renderimage")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local util = require("util")

local LockScreen = {
    DIR = "/mnt/ext1/system/resources/Line",
    NAMES = { "taskmgr_lock_background.bmp", "taskmgr_lock_background_landscape.bmp" },
    MARK = "taskmgr_lock_background.kaft", -- says that the files are Kaft's, and what is in them
}

-- The PocketBook keeps the picture in memory: tell it that its settings changed (154), so it reads the
-- files again. Never while it goes to sleep: another PocketBook then stayed half asleep.
local RELOAD = [[(sync; for d in /proc/[0-9]*; do ]] ..
    [[if read -r name <"$d/comm" && [ "$name" = taskmgr.app ]; then /ebrmain/bin/iv2sh SendEventTo "${d#/proc/}" 154 0; fi; ]] ..
    [[done) >/dev/null 2>&1 &]]

local function path(name) return LockScreen.DIR .. "/" .. name end

local function read(file)
    local f = io.open(file, "rb")
    if not f then return end
    local text = f:read("*a")
    f:close()
    return text
end

local function changedAt(file) return file and lfs.attributes(file, "modification") end

--- What the sleep screen should show: { file, size, mark }, or nil for the PocketBook's own picture.
function LockScreen.wanted()
    require("ui/screensaver") -- sets the defaults of the settings below
    local DocSettings = require("docsettings")
    local kind = G_reader_settings:readSetting("screensaver_type")
    local file, size
    if kind == "cover" then
        file = G_reader_settings:readSetting("lastfile")
        size = G_reader_settings:readSetting("kaft_cover_size")
    elseif kind == "document_cover" then
        file = G_reader_settings:readSetting("screensaver_document_cover")
        size = G_reader_settings:isTrue("screensaver_images_crop_to_fit") and "fill" or "fit"
    end
    if not changedAt(file) then return end
    local ui = LockScreen.ui()
    if kind == "cover" and ui and require("ui/screensaver").isExcluded(ui) then return end
    local cover = DocSettings:findCustomCoverFile(file)
    local parts = { file, changedAt(file), cover or "", changedAt(cover) or "", size,
        Device.screen:getScreenWidth(), Device.screen:getScreenHeight() }
    for i, part in ipairs(parts) do parts[i] = tostring(part) end
    return { file = file, size = size, mark = table.concat(parts, "\n") }
end

function LockScreen.ui()
    return require("apps/reader/readerui").instance or require("apps/filemanager/filemanager").instance
end

local function load(file)
    if require("document/documentregistry"):isImageFile(file) then
        return RenderImage:renderImageFile(file, false)
    end
    local ui = LockScreen.ui()
    return ui and ui.bookinfo:getCoverImage(ui.document, file)
end

--- A new image of w by h with the cover; `cover` is kept.
function LockScreen.compose(cover, w, h, size)
    if size == "tiled" then return require("ui/kaft/tiledcover").compose(cover:copy(), w, h) end
    local cw, ch = cover:getWidth(), cover:getHeight()
    -- On a screen held sideways, filling it would cut off most of a book's cover.
    local fill = size == "fill" and (cw <= ch) == (w <= h)
    local scale = (fill and math.max or math.min)(w / cw, h / ch)
    local sw, sh = math.floor(cw * scale + 0.5), math.floor(ch * scale + 0.5)
    local scaled = RenderImage:scaleBlitBuffer(cover, sw, sh, false)
    local out = Blitbuffer.new(w, h, scaled:getType())
    out:fill(Blitbuffer.COLOR_BLACK)
    local x, y = math.floor((w - sw) / 2), math.floor((h - sh) / 2)
    out:blitFrom(scaled, math.max(x, 0), math.max(y, 0), math.max(-x, 0), math.max(-y, 0), math.min(w, sw), math.min(h, sh))
    if scaled ~= cover then scaled:free() end
    return out
end

-- Another picture that was there is kept, to put it back later.
local function remove()
    for _i, name in ipairs(LockScreen.NAMES) do
        os.remove(path(name))
        os.rename(path(name) .. ".orig", path(name))
    end
    os.remove(path(LockScreen.MARK))
end

local function write(cover, want)
    local short, long = Device.screen:getScreenWidth(), Device.screen:getScreenHeight()
    if short > long then short, long = long, short end
    util.makePath(LockScreen.DIR)
    local ours = changedAt(path(LockScreen.MARK))
    for i, name in ipairs(LockScreen.NAMES) do
        local w, h = short, long
        if i == 2 then w, h = long, short end
        local image = LockScreen.compose(cover, w, h, want.size)
        -- Under another name first, so that the PocketBook never reads half a picture.
        local new = path("kaft-new.bmp")
        os.remove(new)
        image:writeToFile(new, "bmp", nil, not Device:hasColorScreen())
        image:free()
        if (lfs.attributes(new, "size") or 0) < w * h then
            os.remove(new)
            return false
        end
        if not ours and changedAt(path(name)) then os.rename(path(name), path(name) .. ".orig") end
        os.rename(new, path(name))
    end
    local mark = io.open(path(LockScreen.MARK), "wb")
    if not mark then return false end
    mark:write(want.mark)
    mark:close()
    return true
end

--- Brings the files up to date. Does nothing when they are.
function LockScreen.update()
    local want = LockScreen.wanted()
    local mark = read(path(LockScreen.MARK))
    if want and mark == want.mark and changedAt(path(LockScreen.NAMES[1])) then return end
    local cover = want and load(want.file)
    if cover then
        local ok = write(cover, want)
        cover:free()
        logger.info("Kaft sleep screen: picture", ok and "written" or "could not be written")
        if not ok then remove() end
    elseif mark then
        remove()
        logger.info("Kaft sleep screen: back to the PocketBook's own")
    else
        return
    end
    os.execute(RELOAD)
end

local function run()
    -- Asleep: it is done after waking up (see device/pocketbook/device.lua).
    if Device.in_background then return end
    local ok, err = pcall(LockScreen.update)
    if not ok then logger.warn("Kaft sleep screen:", err) end
end

--- Call when the book or a setting changed. Waits for the screen to be drawn first.
function LockScreen.changed()
    if not Device:isPocketBook() then return end
    UIManager:unschedule(run)
    UIManager:scheduleIn(1, run)
end

return LockScreen
