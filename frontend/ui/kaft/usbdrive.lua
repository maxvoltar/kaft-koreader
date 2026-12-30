--[[--
Add books > USB drive on a Kindle: the screens around the small drive of dropdrive.lua. Shows it to the
computer, and after ejecting copies its books into the library. A Kaft package on it is offered as an update.
]]

local Books = require("ui/kaft/books")
local Device = require("device")
local Drive = require("ui/kaft/dropdrive")
local Geom = require("ui/geometry")
local Kit = require("ui/kaft/kit")
local Panel = require("ui/kaft/panel")
local PluginShare = require("pluginshare")
local UIManager = require("ui/uimanager")
local Updates = require("ui/kaft/updates")
local ffi = require("ffi")
local ffiUtil = require("ffi/util")
local logger = require("logger")
local util = require("util")
local C = ffi.C
local T = ffiUtil.template
local _ = require("gettext")
local N_ = _.ngettext
local px = Kit.px

local Screen = Panel:extend{
    name = "kaft_usb_drive",
    covers_fullscreen = true,
    state = "starting", -- "waiting", "connected", "adding", "checking", "done", "not_ejected" or "failed"
    detail = nil, -- why it failed, if the reader can do something about it
    book = 0,
    books = 0,
    away = 0, -- seconds since the computer let go
}

-- The work -------------------------------------------------------------------

-- The drive of last time when there is still something on it, else a new one. Returns true, or false and why not.
local function prepare()
    if Drive.isDirty(Drive.IMAGE) == nil then
        os.remove(Drive.IMAGE)
        local free = util.diskUsage((ffiUtil.dirname(Drive.IMAGE))).available
        local size = free and Drive.sizeFor(free)
        if not size then return false, _("There is not enough free space. Remove some books and try again.") end
        local ok, err = Drive.format(Drive.IMAGE, size)
        if not ok then
            logger.warn("Kaft USB drive:", err)
            return false
        end
    end
    return (Drive.start())
end

local function isPackage(name)
    name = name:lower()
    return name:match("^kaft.*%.zip$") ~= nil or name:match("^kaft.*%.tar%.xz$") ~= nil
end

-- Takes a Kaft package off the drive, to be offered once the books are in. Returns its version, or nil and why not.
local function takePackage(file, model)
    util.makePath(Updates.DIR)
    local free = util.diskUsage(Updates.DIR).available
    if free and free < Updates.NEEDS then
        return nil, _("There is not enough free space. Remove some books and try again.")
    end
    local version, why = Updates.examine(file.path, model)
    if not version then return nil, why end
    local ok, err = Drive.copy(file.path, Updates.DIR .. "update.part", file.size)
    if ok then return version end
    logger.warn("Kaft USB drive: update:", err)
    return nil, ""
end

-- Runs in its own process. Each line it says is a word and what goes with it.
local function import(say)
    if not Drive.mount() then return say("unreadable") end
    local ran, err = pcall(function()
        local files, unpacked = Drive.files()
        local books, package = {}, nil
        for _i, file in ipairs(files) do
            if isPackage(file.name) then
                package = file
            elseif Books.isBook(file.name) then
                table.insert(books, file)
            end
        end
        local home, failed = Books.home(), 0
        for i, file in ipairs(books) do
            say("book", i .. " " .. #books)
            local folder = Books.folderFor(file.folder)
            local ok, why = Drive.addBook(file, folder == "" and home or home .. "/" .. folder)
            if not ok then
                failed = failed + 1
                logger.warn("Kaft USB drive: book", i, "not added:", why)
            end
        end
        if package and Updates.isSupported() then
            say("checking")
            local version, why = takePackage(package, (Device:otaModel()))
            say(version and "version" or "refused", version or why)
        elseif unpacked then
            say("refused", _("Copy the .zip file itself to the drive, not the unpacked folder."))
        end
        say("added", (#books - failed) .. " " .. failed)
    end)
    Drive.unmount()
    if not ran then
        logger.warn("Kaft USB drive:", err)
        say("unreadable")
    end
end

-- The screen -----------------------------------------------------------------

function Screen:draw(bb)
    bb:paintRect(0, 0, self.w, self.h, Kit.PAPER)
    self:drawStatusRow(bb)
    self:drawHeader(bb, { title = _("USB drive"), left = { "chevron-left", function() self:back() end } })
    local top, bottom, state = px(Panel.HEADER_H), self.h, self.state
    local function say(icon, title, text) self:drawEmpty(bb, top, bottom, icon, title, text) end
    if state == "starting" then
        say("empty-usb", _("USB drive"), _("Preparing"))
    elseif state == "waiting" then
        say("empty-usb", _("USB drive"), _("Connect this reader to your computer."))
    elseif state == "connected" then
        say("empty-usb", _("USB drive"), _("Connected"))
    elseif state == "adding" then
        say("empty-usb", _("Adding books"), self.books > 0 and T(_("%1 of %2"), self.book, self.books) or "")
        Kit.progress(bb, px(32), self.h - px(40), self.w - 2 * px(32), px(8), self.books > 0 and self.book / self.books or 0)
    elseif state == "checking" then
        say("empty-logo", _("Checking the update"), "")
    elseif state == "done" then
        local title = _("No books added")
        if self.failed > 0 then
            title = T(N_("1 book added, %2 could not be added", "%1 books added, %2 could not be added", self.added), self.added, self.failed)
        elseif self.added > 0 then
            title = T(N_("1 book added", "%1 books added", self.added), self.added)
        end
        say("empty-usb", title, _("You can unplug the cable."))
    elseif state == "not_ejected" then
        say("empty-error", _("Drive not ejected"), _("Reconnect and eject from your computer."))
    elseif state == "failed" then
        say("empty-error", self.title or _("Unable to start USB drive"), self.detail or _("Press back to return home."))
    end
end

function Screen:become(state, detail)
    self.state, self.detail = state, detail
    logger.info("Kaft USB drive:", state)
    self:stayAwake(state == "connected" or state == "adding" or state == "checking")
    self:redraw("ui")
end

-- Keeps the reader awake: asleep it can't serve the computer or copy books.
function Screen:stayAwake(on)
    if on == (self.awake or false) then return end
    self.awake = on
    if on then
        self.paused_before = PluginShare.pause_auto_suspend
        PluginShare.pause_auto_suspend = true
        UIManager:preventStandby()
    else
        PluginShare.pause_auto_suspend = self.paused_before
        UIManager:allowStandby()
    end
end

function Screen:start()
    local ok, why = prepare()
    if not ok then return self:become("failed", why) end
    self:become("waiting")
    self.watch = function() self:follow() end
    UIManager:scheduleIn(1, self.watch)
end

-- Once a second: what the computer does with the drive, or how far copying is.
function Screen:follow()
    if self.awake and Device:isKindle() and not Device:getPowerDevice():isCharging() then
        -- The Kindle has its own sleep timer, 10 minutes after the last tap.
        self.seconds = (self.seconds or 0) + 1
        if self.seconds % 300 == 0 then Device:getPowerDevice():resetT1Timeout() end
    end
    if self.pid then
        self:listen()
    else
        self:look()
    end
    if self.pid or self.state == "waiting" or self.state == "connected" or self.state == "not_ejected" then
        UIManager:scheduleIn(1, self.watch)
    end
end

function Screen:look()
    local now = Drive.state()
    if now == "connected" then
        self.away = 0
        if self.state ~= "connected" then self:become("connected") end
    elseif now == "ejected" then
        self:add()
    elseif now == "off" then
        self:become("failed")
    elseif self.state == "connected" then
        self.away = self.away + 1 -- a computer can let go for a moment while it connects
        if self.away < 3 then return end
        Drive.stop()
        if Drive.isDirty(Drive.IMAGE) then
            self:become(Drive.start() and "not_ejected" or "failed")
        else
            self:add()
        end
    end
end

-- Copies what is on the drive.
function Screen:add()
    Drive.stop()
    self.book, self.books, self.added, self.failed = 0, 0, 0, 0
    self.rest, self.unreadable, self.version, self.refused = "", nil, nil, nil
    self:become("adding")
    self.pid, self.pipe = ffiUtil.runInSubProcess(function(_pid, fd)
        import(function(word, more) ffiUtil.writeToFD(fd, word .. " " .. (more or "") .. "\n") end)
        C.close(fd)
    end, true)
    if not self.pid then
        logger.warn("Kaft USB drive:", self.pipe)
        self:unread()
    end
end

function Screen:unread()
    self.title = _("Unable to read USB drive")
    self:become("failed")
end

function Screen:hear(text)
    self.rest = self.rest .. text
    for word, more in self.rest:gmatch("(%a+) ([^\n]*)\n") do
        local a, b = more:match("^(%d+) (%d+)$")
        if word == "book" then
            self.book, self.books = tonumber(a), tonumber(b)
        elseif word == "added" then
            self.added, self.failed, self.finished = tonumber(a), tonumber(b), true
        elseif word == "checking" then
            self.checks = true
        else -- "version", "refused" or "unreadable"
            self[word] = more
        end
    end
    self.rest = self.rest:match("[^\n]*$")
end

function Screen:listen()
    if ffiUtil.isSubProcessDone(self.pid) then
        self:hear(ffiUtil.readAllFromFD(self.pipe) or "")
        self.pid, self.pipe = nil, nil
        self:finish()
        return
    end
    local shown, size = self.book, ffiUtil.getNonBlockingReadSize(self.pipe)
    if size and size > 0 then
        local buffer = ffi.new("char[?]", size)
        local got = tonumber(C.read(self.pipe, buffer, size))
        if got > 0 then self:hear(ffi.string(buffer, got)) end
    end
    if self.checks and self.state ~= "checking" then
        self:become("checking")
    elseif self.book ~= shown then -- only the part under the header changes
        local top = px(Panel.HEADER_H)
        self:redraw("ui", Geom:new{ x = 0, y = top, w = self.w, h = self.h - top })
    end
end

function Screen:finish()
    self.checks = nil
    if self.unreadable or not self.finished then return self:unread() end
    self.finished = nil
    -- Books that could not be added stay on the drive for the next time.
    if self.failed == 0 then os.remove(Drive.IMAGE) end
    if self.leaving and self.added + self.failed == 0 and not self.version and not self.refused then
        self:close()
        return
    end
    self:become("done")
    if self.version or self.refused then Updates.offer(self.version, self.refused) end
end

function Screen:back()
    if self.pid then return end -- copying has to end first
    if self.state == "connected" then
        Drive.stop()
        if not Drive.isDirty(Drive.IMAGE) then
            self.leaving = true
            self:add()
            return
        end
    end
    self:close()
end

function Screen:onSwiped(direction)
    if direction == "east" then self:back() end
end

-- Asleep, the drive would only wait for a cable. With a computer connected the Kindle stays on behind its sleep screen.
function Screen:onSuspend()
    if self.state == "waiting" or self.state == "not_ejected" then self:close() end
end

-- Kaft stops or restarts.
function Screen:onExit()
    self.on_added = nil
    self:close()
end

function Screen:onCloseWidget()
    self.closed = true
    self:stayAwake(false)
    if self.watch then UIManager:unschedule(self.watch) end
    if self.pid then
        ffiUtil.terminateSubProcess(self.pid)
        ffiUtil.isSubProcessDone(self.pid, true)
        ffiUtil.readAllFromFD(self.pipe)
        self.pid, self.pipe = nil, nil
        Drive.unmount()
    end
    Drive.stop()
    if self.on_added and self.state == "done" and self.added > 0 then self.on_added() end
end

-------------------------------------------------------------------------------

local UsbDrive = {}

--- Whether this device has no USB drive mode of its own, and can show the small drive.
function UsbDrive.isSupported()
    return Device:isKindle() and not Device:canToggleMassStorage() and Drive.isSupported()
end

--- on_added is called on the way back after books were added.
function UsbDrive.show(on_added)
    local screen = Screen:new{ on_added = on_added }
    UIManager:show(screen, "ui")
    UIManager:forceRePaint()
    UIManager:nextTick(function() if not screen.closed then screen:start() end end)
end

return UsbDrive
