--[[--
USB drive mode of Kaft on a Kindle that talks MTP: the computer gets a small, empty drive, which is a file on
the Kindle. After ejecting, the books on it are copied to the library. The Kindle's own storage is never
shared, so Kaft keeps running. This file does the work and knows nothing about screens.

The kernel does the USB part (configfs, function mass_storage), next to Amazon's own MTP setup. Amazon's volumd
is paused while Kaft runs, so nothing else uses the cable. A restart of the Kindle undoes all of it.
]]

local DataStorage = require("datastorage")
local ffi = require("ffi")
local ffiUtil = require("ffi/util")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local util = require("util")

pcall(ffi.cdef, "int truncate(const char *path, long length);")
pcall(ffi.cdef, "void sync(void);")

local MB = 1024 * 1024

local Drive = {
    -- base-us is the storage itself. The kernel can't use a file through /mnt/us, Amazon's layer on top of it.
    IMAGE = "/mnt/base-us/" .. ffiUtil.basename(DataStorage:getFullDataDir()) .. "/kaft-drive.img",
    GADGETS = "/sys/kernel/config/usb_gadget",
    UDC = "/sys/class/udc",
    MOUNT = "/var/tmp/kaft-drive",
    NAME = "Kaft", -- of the drive on the computer
    MAX = 2000 * MB, -- under 2 GB, the longest file a 32-bit program can make
    MIN = 64 * MB,
    KEEP_FREE = 100 * MB,
    SPARE = 20 * MB, -- stays free after adding a book
}

local function read(path)
    local file = io.open(path, "r")
    if not file then return end
    local text = file:read("*a")
    file:close()
    return text and (text:gsub("%s+$", ""))
end

-- The kernel answers when the text really goes out, so that is the result that counts.
local function write(path, text)
    local file, err = io.open(path, "w")
    if not file then return false, err end
    file:setvbuf("no")
    local ok, why = file:write(text)
    local closed, late = file:close()
    if not ok then return false, path .. ": " .. tostring(why) end
    if not closed then return false, path .. ": " .. tostring(late) end
    return true
end

local function run(...)
    local parts = {}
    for i, part in ipairs{ ... } do parts[i] = "'" .. part:gsub("'", "'\\''") .. "'" end
    return os.execute(table.concat(parts, " ") .. " >/dev/null 2>&1") == 0
end

-- The image ------------------------------------------------------------------

local function le(n, bytes)
    local out = {}
    for i = 1, bytes do
        out[i] = string.char(n % 256)
        n = math.floor(n / 256)
    end
    return table.concat(out)
end

--- Makes an empty FAT32 drive of `size` bytes. The file has holes, so it only takes space as it fills up.
function Drive.format(path, size)
    local sector, reserved, per_cluster = 512, 32, size > 256 * MB and 8 or 1
    local sectors = math.floor(size / sector)
    local fat = math.ceil((sectors - reserved) / (per_cluster * sector / 4 + 2)) + 1 -- sectors of one of the two tables
    local clusters = math.floor((sectors - reserved - 2 * fat) / per_cluster)
    if clusters < 65525 then return false, "too small for FAT32" end
    os.remove(path) -- never hand out what was on it before
    local file, err = io.open(path, "wb")
    if not file then return false, err end
    file:close()
    if ffi.C.truncate(path, sectors * sector) ~= 0 then return false, "cannot make the file" end
    file, err = io.open(path, "r+b")
    if not file then return false, err end
    local name = Drive.NAME .. (" "):rep(11 - #Drive.NAME)
    local boot = "\235\88\144" .. "KAFT    " .. le(sector, 2) .. le(per_cluster, 1) .. le(reserved, 2) .. le(2, 1)
        .. le(0, 2) .. le(0, 2) .. "\248" .. le(0, 2) .. le(32, 2) .. le(64, 2) .. le(0, 4) .. le(sectors, 4)
        .. le(fat, 4) .. le(0, 2) .. le(0, 2) .. le(2, 4) .. le(1, 2) .. le(6, 2) .. ("\0"):rep(12)
        .. "\128\0\41" .. le(os.time() % 2 ^ 32, 4) .. name .. "FAT32   "
    boot = boot .. ("\0"):rep(510 - #boot) .. "\85\170"
    local info = "RRaA" .. ("\0"):rep(480) .. "rrAa" .. le(clusters - 1, 4) .. le(3, 4) .. ("\0"):rep(12) .. "\0\0\85\170"
    local table_start = "\248\255\255\15" .. "\255\255\255\15" .. "\255\255\255\15"
    local ok = true
    local function put(at, text) ok = ok and file:seek("set", at * sector) and file:write(text) end
    put(0, boot .. info)
    put(6, boot .. info)
    put(reserved, table_start)
    put(reserved + fat, table_start)
    put(reserved + 2 * fat, name .. "\8" .. ("\0"):rep(20))
    ok = file:close() and ok
    if not ok then
        os.remove(path)
        return false, "cannot write the file"
    end
    return true
end

--- How big a new drive can be with this much free space, or nil. Its books need the same space once more.
function Drive.sizeFor(free)
    local size = math.min(Drive.MAX, math.floor((free - Drive.KEEP_FREE) / 2 / MB) * MB)
    return size >= Drive.MIN and size or nil
end

--- Whether the computer was still using the drive when it went away. Nil when it is no FAT32 drive any more.
function Drive.isDirty(path)
    local file = io.open(path, "rb")
    if not file then return end
    local boot = file:read(512)
    local dirty
    if boot and #boot == 512 and boot:sub(83, 87) == "FAT32" then
        local sector, reserved = boot:byte(12) + boot:byte(13) * 256, boot:byte(15) + boot:byte(16) * 256
        file:seek("set", reserved * sector + 4)
        local entry = file:read(4)
        -- Computers mark this in one of two places: a bit in the first sector, or one in the table.
        if entry and #entry == 4 then dirty = boot:byte(66) % 2 == 1 or entry:byte(4) % 16 < 8 end
    end
    file:close()
    return dirty
end

-- USB ------------------------------------------------------------------------

local function gadget() return Drive.GADGETS .. "/kaft" end

local function controller()
    if lfs.attributes(Drive.UDC, "mode") ~= "directory" then return end
    for name in lfs.dir(Drive.UDC) do
        if name:sub(1, 1) ~= "." then return name end
    end
end

--- Whether this Kindle has what is needed. Only looks.
function Drive.isSupported()
    return controller() ~= nil and lfs.attributes(Drive.GADGETS, "mode") == "directory"
end

--- Takes the drive away from the computer. Fine to call at any time.
function Drive.stop()
    local g = gadget()
    if lfs.attributes(g, "mode") ~= "directory" then return true end
    write(g .. "/UDC", "\n")
    os.remove(g .. "/configs/c.1/mass_storage.0")
    lfs.rmdir(g .. "/configs/c.1/strings/0x409")
    lfs.rmdir(g .. "/configs/c.1")
    lfs.rmdir(g .. "/functions/mass_storage.0")
    lfs.rmdir(g .. "/strings/0x409")
    lfs.rmdir(g)
    return lfs.attributes(g, "mode") == nil
end

--- Shows the image as a drive to the computer at the other end of the cable, now or once there is one.
function Drive.start()
    Drive.stop()
    local udc = controller()
    if not udc then return false, "no USB controller" end
    -- Amazon's MTP can still hold the controller when the cable was in before Kaft started.
    for name in lfs.dir(Drive.GADGETS) do
        local used = name:sub(1, 1) ~= "." and read(Drive.GADGETS .. "/" .. name .. "/UDC")
        if used and used ~= "" then
            logger.info("Kaft USB drive: taking the cable from", name)
            write(Drive.GADGETS .. "/" .. name .. "/UDC", "\n")
        end
    end
    local g = gadget()
    local lun = g .. "/functions/mass_storage.0/lun.0/"
    local function step(ok, err)
        if not ok then error(err or "failed", 0) end
    end
    local function make(dir)
        local ok, err = lfs.mkdir(dir)
        step(ok, dir .. ": " .. tostring(err))
    end
    local ok, err = pcall(function()
        make(g)
        step(write(g .. "/idVendor", "0x1d6b"))
        step(write(g .. "/idProduct", "0x0104"))
        make(g .. "/strings/0x409")
        step(write(g .. "/strings/0x409/manufacturer", "Kaft"))
        step(write(g .. "/strings/0x409/product", "Kaft"))
        step(write(g .. "/strings/0x409/serialnumber", "KAFT0001"))
        make(g .. "/configs/c.1")
        step(write(g .. "/configs/c.1/MaxPower", "500"))
        make(g .. "/functions/mass_storage.0") -- fails on a kernel without it
        step(write(lun .. "removable", "1")) -- without this, ejecting can't be noticed
        write(lun .. "nofua", "1") -- faster; everything is written out before reading it back
        step(write(lun .. "file", Drive.IMAGE))
        step(run("ln", "-s", g .. "/functions/mass_storage.0", g .. "/configs/c.1/mass_storage.0"), "ln")
        step(write(g .. "/UDC", udc))
    end)
    if ok then return true end
    logger.warn("Kaft USB drive:", err)
    Drive.stop()
    return false, err
end

--- "waiting" for a computer, "connected", "ejected" on the computer, or "off".
function Drive.state()
    local g = gadget()
    local udc = read(g .. "/UDC")
    if not udc or udc == "" then return "off" end
    if read(g .. "/functions/mass_storage.0/lun.0/file") == "" then return "ejected" end
    local usb = read(Drive.UDC .. "/" .. udc .. "/state")
    -- A sleeping computer still has the drive.
    return (usb == "configured" or usb == "suspended") and "connected" or "waiting"
end

-- Reading it back ------------------------------------------------------------

--- Opens the drive on the Kindle, only for reading. Call stop() first: never both sides at once.
function Drive.mount()
    ffi.C.sync()
    lfs.mkdir(Drive.MOUNT)
    return run("mount", "-t", "vfat", "-o", "ro,loop,noexec,nosuid,nodev,iocharset=utf8", Drive.IMAGE, Drive.MOUNT)
end

function Drive.unmount()
    local ok = run("umount", Drive.MOUNT)
    lfs.rmdir(Drive.MOUNT)
    return ok
end

--- Every file someone put on the drive: { path, name, folder, size }, folder being "" or like "Series/Part 1".
-- Leaves out what computers add by themselves. An unpacked Kaft package is not books either: the second result says so.
function Drive.files(folder, list)
    folder, list = folder or "", list or {}
    local dir = Drive.MOUNT .. (folder == "" and "" or "/" .. folder)
    if lfs.attributes(dir .. "/koreader/reader.lua", "mode") or lfs.attributes(dir .. "/reader.lua", "mode") then
        return list, true
    end
    local names, unpacked = {}, false
    for name in lfs.dir(dir) do
        if name:sub(1, 1) ~= "." and name ~= "System Volume Information" and name ~= "$RECYCLE.BIN" then
            table.insert(names, name)
        end
    end
    table.sort(names)
    for _, name in ipairs(names) do
        local path = dir .. "/" .. name
        local info = lfs.attributes(path)
        if info and info.mode == "directory" then
            local found = select(2, Drive.files(folder == "" and name or folder .. "/" .. name, list))
            unpacked = unpacked or found
        elseif info and info.mode == "file" then
            table.insert(list, { path = path, name = name, folder = folder, size = info.size })
        end
    end
    return list, unpacked
end

-- Adding the books -----------------------------------------------------------

local CHUNK = 256 * 1024

local function sameContent(a, b)
    if lfs.attributes(a, "size") ~= lfs.attributes(b, "size") then return false end
    local one, two = io.open(a, "rb"), io.open(b, "rb")
    local same = one ~= nil and two ~= nil
    while same do
        local x, y = one:read(CHUNK), two:read(CHUNK)
        same = x == y
        if not x then break end
    end
    if one then one:close() end
    if two then two:close() end
    return same
end

--- Copies a file and makes sure it is stored. It has another name until it is complete.
function Drive.copy(from, to, size)
    local free = util.diskUsage((ffiUtil.dirname(to))).available
    if free and free < size + Drive.SPARE then return false, "not enough space" end
    local part = to .. ".part"
    local source, err = io.open(from, "rb")
    if not source then return false, err end
    local target
    target, err = io.open(part, "wb")
    if not target then
        source:close()
        return false, err
    end
    local copied, ok = 0, true
    while ok do
        local chunk = source:read(CHUNK)
        if not chunk then break end
        ok, err = target:write(chunk)
        copied = copied + #chunk
    end
    source:close()
    ok = ok and ffiUtil.fsyncOpenedFile(target)
    ok = target:close() and ok
    if ok and copied ~= size then ok, err = false, "cannot read all of it" end
    if ok then ok, err = os.rename(part, to) end
    if ok then return true end
    os.remove(part)
    return false, err or "cannot write"
end

--- Copies one book into `dir`. Never replaces a book: another one with the same name gets a number.
function Drive.addBook(file, dir)
    if not util.makePath(dir) then return false, "cannot make the folder" end
    local ext = file.name:match("%.[^.]+%.[zZ][iI][pP]$") or file.name:match("%.[^.]+$") or ""
    local base = file.name:sub(1, #file.name - #ext)
    local to, n = dir .. "/" .. file.name, 1
    while lfs.attributes(to, "mode") do
        if sameContent(file.path, to) then return true end -- it's already there
        n = n + 1
        to = ("%s/%s (%d)%s"):format(dir, base, n, ext)
    end
    local ok, err = Drive.copy(file.path, to, file.size)
    if ok then ffiUtil.fsyncDirectory(dir) end
    return ok, err
end

return Drive
