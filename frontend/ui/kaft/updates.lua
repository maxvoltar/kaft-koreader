--[[--
Settings > System > Check for updates: looks for a newer Kaft on GitHub, downloads it and installs it,
with the screens of Kaft for CrossPoint.

The start script of the reader does the installing: it unpacks ota/update.tar.xz before it starts Kaft
(the packages are zips, its unpack tool takes both). A damaged file would leave Kaft half updated, so the
download only gets that name once it is the very file of the release, and made for this reader.
]]

local DataStorage = require("datastorage")
local Device = require("device")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local Kit = require("ui/kaft/kit")
local NetworkMgr = require("ui/network/manager")
local Panel = require("ui/kaft/panel")
local PluginShare = require("pluginshare")
local Rows = require("ui/kaft/rows")
local UIManager = require("ui/uimanager")
local ffiUtil = require("ffi/util")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local util = require("util")
local T = ffiUtil.template
local _ = require("gettext")
local px = Kit.px

local Updates = {
    LATEST = "https://api.github.com/repos/maxvoltar/kaft-koreader/releases/latest",
    DIR = DataStorage:getDataDir() .. "/ota/",
    NEEDS = 150 * 1024 * 1024, -- free space for the download and for unpacking it
}

local function request(url, sink)
    local socketutil = require("socketutil")
    -- No limit on the whole download, only on silence.
    socketutil:set_timeout(15, -1)
    -- https checks the certificate of the server (LuaSec with data/ca-bundle.crt).
    local code = require("socket").skip(1, require("socket.http").request{
        url = url, headers = { ["User-Agent"] = "Kaft" }, sink = sink,
    })
    socketutil:reset_timeout()
    return code
end

-- An answer of GitHub as a table, or nil and what went wrong: an HTTP code or an error.
local function get(url)
    local parts = {}
    local code = request(url, require("ltn12").sink.table(parts))
    if code ~= 200 then return nil, code end
    local ok, answer = pcall(require("json").decode, table.concat(parts))
    if not ok or type(answer) ~= "table" then return nil, "no JSON" end
    return answer
end

-- Same rules as on CrossPoint: three numbers, and a release is newer than its own release candidates.
local function isNewer(latest, running)
    local a, b = { latest:match("^(%d+)%.(%d+)%.(%d+)") }, { running:match("^(%d+)%.(%d+)%.(%d+)") }
    if #a == 0 or #b == 0 then return false end
    for i = 1, 3 do
        local x, y = tonumber(a[i]), tonumber(b[i])
        if x ~= y then return x > y end
    end
    return running:find("-rc", 1, true) ~= nil and latest ~= running
end

--- The list under the heading "What's new" of a release text, or nil without one. Same rules as on CrossPoint,
-- which reads only the first 2 KB of the text.
function Updates.whatsNew(body)
    if type(body) ~= "string" then return end
    local list, inside = {}, false
    for line in body:gmatch("[^\r\n]+") do
        line = util.trim(line)
        if line:sub(1, 1) == "#" then
            if inside then break end
            local heading = line:gsub("^#+%s*", ""):gsub("’", "'")
            inside = heading == "What's new" or heading == "What's New"
        elseif inside then
            local item = (line:match("^[-*]%s+(.+)$") or ""):gsub("%*%*", "")
            if item ~= "" then table.insert(list, item) end
        end
    end
    return #list > 0 and list or nil
end

--- The newest release if it is newer than `running` and has a package for `model`:
-- { version, url, size, sha256, published (as GitHub writes it), whats_new (a list, or nil) }.
-- False when there is none, nil when GitHub cannot be reached. fetch(url) gives an answer of GitHub as a table.
function Updates.newer(fetch, running, model)
    local release, err = fetch(Updates.LATEST)
    if not release then
        if err == 404 then return false end -- only pre-releases so far
        logger.warn("Kaft update: no answer from GitHub:", err)
        return
    end
    local tag = release.tag_name
    if type(tag) ~= "string" or not isNewer(tag, running) then return false end
    local name = "kaft-" .. model .. "-" .. tag .. ".zip"
    for _i, asset in ipairs(release.assets or {}) do
        if asset.name == name then
            local sha256 = type(asset.digest) == "string" and asset.digest:match("^sha256:(%x+)$")
            return { version = tag, url = asset.browser_download_url, size = asset.size, sha256 = sha256 and sha256:lower(),
                published = release.published_at, whats_new = Updates.whatsNew(release.body) }
        end
    end
    logger.warn("Kaft update: release", tag, "has no", name)
    return false
end

--- Whether the file is the package of the release, and for this reader. Returns true, or false and why not.
function Updates.check(path, release, model)
    if lfs.attributes(path, "size") ~= release.size then return false, "wrong size" end
    if not release.sha256 then return false, "release without checksum" end
    local file = io.open(path, "rb")
    if not file then return false, "cannot read the download" end
    local add = require("ffi/sha2").sha256()
    while true do
        local chunk = file:read(65536)
        if not chunk then break end
        add(chunk)
    end
    file:close()
    if add() ~= release.sha256 then return false, "wrong checksum" end
    local reader = require("ffi/archiver").Reader:new()
    if not reader:open(path) then return false, "not an archive" end
    local rev
    for entry in reader:iterate() do
        if entry.path:match("koreader/git%-rev$") then
            rev = reader:extractToMemory(entry.index)
            break
        end
    end
    reader:close()
    local made_for = rev and rev:match("_([a-z][^_%s]*)%s*$")
    if made_for ~= model then return false, "made for " .. tostring(made_for) end
    return true
end

--- The version in a package that did not come straight from GitHub, or nil and why it can't be installed here.
-- Reads all of it: the start script would unpack a damaged one up to the damage.
function Updates.examine(path, model)
    local damaged = _("The file is damaged. Copy it again.")
    local reader = require("ffi/archiver").Reader:new()
    if not reader:open(path) then return nil, damaged end
    local rev, version, whole
    for entry in reader:iterate() do
        if entry.mode == "file" and entry.size > 0 then
            local data = reader:extractToMemory(entry.index)
            if not data then
                reader:close()
                return nil, damaged
            end
            if entry.path == "koreader/git-rev" then rev = data end
            if entry.path == "koreader/frontend/ui/kaft/version.lua" then version = data:match('return%s+"([^"]+)"') end
            if entry.path == "koreader/reader.lua" then whole = true end
        end
    end
    local err = reader.err
    reader:close()
    if err or not (rev and version and whole) then return nil, damaged end
    if rev:match("_([a-z][^_%s]*)%s*$") ~= model then return nil, _("This file is for another reader.") end
    return version
end

--- Downloads and checks the release, then puts it where the start script looks. Runs in its own process.
-- Returns true, or false and why not. Whatever goes wrong, nothing is left to install.
function Updates.fetch(release, model)
    local part = Updates.DIR .. "update.part"
    local function run()
        local file, err = io.open(part, "wb")
        if not file then return false, err end
        local code = request(release.url, function(chunk)
            if chunk then return file:write(chunk) end
            return 1
        end)
        local synced = ffiUtil.fsyncOpenedFile(file)
        local closed = file:close()
        if code ~= 200 then return false, "download: " .. tostring(code) end
        if not synced or not closed then return false, "cannot write the download" end
        local ok, why = Updates.check(part, release, model)
        if not ok then return false, why end
        -- Only for the screen while installing, so it doesn't matter when this fails.
        local version = io.open(Updates.DIR .. "update.version", "w")
        if version then
            version:write(release.version, "\n")
            version:close()
        end
        ok, err = os.rename(part, Updates.DIR .. "update.tar.xz")
        if ok then ffiUtil.fsyncDirectory(Updates.DIR) end
        return ok, err
    end
    local ran, ok, why = pcall(run)
    if ran and ok then return true end
    os.remove(part)
    os.remove(Updates.DIR .. "update.version")
    return false, tostring(ran and why or ok)
end

-- The screen -----------------------------------------------------------------

local Screen = Panel:extend{
    name = "kaft_update",
    covers_fullscreen = true,
    state = "checking", -- "none", "found", "loading", "failed" or "ready"
    release = nil,
    detail = nil, -- why it failed, if the reader can do something about it
    here = false, -- the package is already on the reader, as update.part
    done = 0, -- bytes
    first = 1, -- row at the top, when what's new doesn't fit
}

-- "31 December 2026", or nil
local function date(published)
    local y, m, d = tostring(published):match("^(%d+)-(%d+)-(%d+)")
    if not y then return end
    local month = os.date("%B", os.time{ year = y, month = m, day = d, hour = 12 }) -- always English
    return string.format("%d %s %d", d, require("datetime").longMonthTranslation[month] or month, y)
end

-- The version, its date and the short list from its release page, above the button (Figma 747:38145).
function Screen:drawNewVersion(bb, top, bottom)
    bottom = bottom - px(72)
    Rows.draw(self, bb, { kind = "button", strong = true, text = _("Download and install"), tap = function() self:download() end }, bottom)
    local rows = { { text = _("New version"), value = self.release.version } }
    local released = date(self.release.published)
    if released then table.insert(rows, { text = _("Released"), value = released }) end
    if self.release.whats_new then
        table.insert(rows, { kind = "title", text = _("What’s new") })
        for _i, item in ipairs(self.release.whats_new) do table.insert(rows, { kind = "bullet", text = item }) end
    end
    self.last_first = math.min(Rows.lastFirst(rows, self.w, bottom - top), #rows)
    self.first = math.min(self.first, self.last_first)
    self.shown = Rows.scrolled(self, bb, rows, self.first, top, bottom)
end

local function megabytes(bytes) return string.format("%.2f", bytes / 1024 ^ 2) end

function Screen:draw(bb)
    bb:paintRect(0, 0, self.w, self.h, Kit.PAPER)
    self:drawStatusRow(bb)
    self:drawHeader(bb, { title = _("Software update"), left = { "chevron-left", function() self:back() end } })
    local top, bottom, state = px(Panel.HEADER_H), self.h, self.state
    if state == "checking" then
        self:drawEmpty(bb, top, bottom, "empty-logo", _("Checking for updates"), "")
    elseif state == "found" and not self.here then
        self:drawNewVersion(bb, top, bottom)
    elseif state == "found" then
        bottom = bottom - px(72)
        Rows.draw(self, bb, { kind = "button", text = _("Update"), tap = function() self:download() end }, bottom)
        self:drawEmpty(bb, top, bottom, "empty-logo", T(_("New version: %1"), self.release.version),
            T(_("Current version: %1"), Updates.running()))
    elseif state == "loading" then
        local bar = px(8)
        local y = self:drawEmpty(bb, top, bottom, "empty-install", _("Updating"),
            T("%1 / %2 MB", megabytes(self.done), megabytes(self.release.size)), nil, px(16) + bar)
        local w = math.min(px(278), self.w - px(32))
        Kit.progress(bb, (self.w - w) / 2, y + px(16), w, bar, self.done / self.release.size)
    elseif state == "none" then
        self:drawEmpty(bb, top, bottom, "empty-settings", _("You have the latest version"), "")
    elseif state == "failed" then
        self:drawEmpty(bb, top, bottom, "empty-settings", _("Update failed"), self.detail or "")
    elseif state == "ready" then
        self:drawEmpty(bb, top, bottom, "empty-install", _("Installing the update"), _("Kaft restarts when it’s done."))
    end
end

function Screen:become(state, detail)
    self.state, self.detail = state, detail
    self:redraw("ui")
end

function Screen:check()
    local ok, release = pcall(Updates.newer, get, Updates.running(), (Device:otaModel()))
    if not ok then logger.warn("Kaft update:", release) end
    if not ok or release == nil then
        self:become("failed", _("Couldn’t check for updates"))
    elseif release then
        self.release = release
        self:become("found")
    else
        self:become("none")
    end
end

-- Keeps the reader awake: the download stops when it sleeps.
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

-- Installs a package that is already on the reader.
function Screen:install()
    local version = io.open(Updates.DIR .. "update.version", "w")
    if version then
        version:write(self.release.version, "\n")
        version:close()
    end
    local ok, err = os.rename(Updates.DIR .. "update.part", Updates.DIR .. "update.tar.xz")
    if not ok then
        logger.warn("Kaft update:", err)
        self:become("failed")
        return
    end
    self.here = false
    ffiUtil.fsyncDirectory(Updates.DIR)
    self:become("ready")
    UIManager:scheduleIn(3, Updates.restart) -- long enough to read it
end

function Screen:download()
    if self.here then return self:install() end
    util.makePath(Updates.DIR)
    local free = util.diskUsage(Updates.DIR).available
    if free and free < Updates.NEEDS then
        self:become("failed", _("Not enough space. Remove some books and try again."))
        return
    end
    self.done = 0
    self:become("loading")
    local release, model = self.release, (Device:otaModel())
    self.pid, self.pipe = ffiUtil.runInSubProcess(function(_pid, fd)
        local ok, why = Updates.fetch(release, model)
        ffiUtil.writeToFD(fd, ok and "ok" or why, true)
    end, true)
    if not self.pid then
        logger.warn("Kaft update:", self.pipe)
        self:become("failed")
        return
    end
    self:stayAwake(true)
    self.watch = function() self:follow() end
    UIManager:scheduleIn(1, self.watch)
end

-- Once a second: how far the download is, and whether it is over.
function Screen:follow()
    if ffiUtil.isSubProcessDone(self.pid) then
        local result = ffiUtil.readAllFromFD(self.pipe)
        self.pid, self.pipe = nil, nil
        self:stayAwake(false)
        if result == "ok" then
            self:become("ready")
            UIManager:scheduleIn(3, Updates.restart) -- long enough to read it
        else
            logger.warn("Kaft update failed:", result)
            self:become("failed")
        end
        return
    end
    local done = math.min(lfs.attributes(Updates.DIR .. "update.part", "size") or self.done, self.release.size)
    -- Every 2% at the most, as on CrossPoint. Only the part under the header changes.
    if math.floor(done / self.release.size * 50) ~= math.floor(self.done / self.release.size * 50) then
        self.done = done
        local top = px(Panel.HEADER_H)
        self:redraw("ui", Geom:new{ x = 0, y = top, w = self.w, h = self.h - top })
    end
    if Device:isKindle() and not Device:getPowerDevice():isCharging() then
        -- The Kindle has its own sleep timer, 10 minutes after the last tap.
        self.seconds = (self.seconds or 0) + 1
        if self.seconds % 300 == 0 then Device:getPowerDevice():resetT1Timeout() end
    end
    UIManager:scheduleIn(1, self.watch)
end

-- Stops a download that is still running.
function Screen:onCloseWidget()
    self:stayAwake(false)
    if self.here then os.remove(Updates.DIR .. "update.part") end
    if not self.pid then return end
    UIManager:unschedule(self.watch)
    ffiUtil.terminateSubProcess(self.pid)
    ffiUtil.isSubProcessDone(self.pid, true)
    ffiUtil.readAllFromFD(self.pipe)
    self.pid, self.pipe = nil, nil
    -- Stopped at the very last moment: then there is nothing to install either.
    os.remove(Updates.DIR .. "update.part")
    os.remove(Updates.DIR .. "update.version")
    os.remove(Updates.DIR .. "update.tar.xz")
end

function Screen:back()
    if self.state ~= "ready" then self:close() end
end

function Screen:onSwiped(direction, distance)
    if direction == "east" then
        self:back()
    elseif self.state == "found" and self.last_first and (direction == "north" or direction == "south") then
        local n = math.max(self.shown, 1)
        if distance > 0 then n = math.min(math.max(math.floor(distance / px(20)), 1), n) end
        local first = math.min(math.max(self.first + (direction == "north" and n or -n), 1), self.last_first)
        if first ~= self.first then
            self.first = first
            self:redraw("ui")
        end
    end
end

-------------------------------------------------------------------------------

function Updates.running() return require("ui/kaft/version") end

--- Restarts Kaft; the start script installs the update first.
function Updates.restart()
    UIManager:broadcastEvent(Event:new("Exit", function()
        Device:saveSettings()
        UIManager:quit(85)
    end))
end

local function open()
    local screen = Screen:new{}
    NetworkMgr:holdWifi(function()
        return UIManager:isWidgetShown(screen) and (screen.state == "checking" or screen.state == "found" or screen.state == "loading")
    end)
    UIManager:show(screen, "ui")
    UIManager:forceRePaint()
    UIManager:nextTick(function() if not screen.closed then screen:check() end end)
end

--- Turns Wi-Fi on without asking (Tim); if it was off, it goes off again afterwards.
function Updates.show()
    if NetworkMgr:isConnected() then
        open()
    elseif Device:hasSeamlessWifiToggle() then
        NetworkMgr:turnOnWifiAndWaitForConnection(open)
    else -- the device asks by itself, or shows its own Wi-Fi settings
        NetworkMgr:beforeWifiAction(open)
    end
end

--- Offers the package that is waiting as update.part, or says why there is nothing to install.
function Updates.offer(version, why)
    UIManager:show(Screen:new{
        state = version and "found" or "failed", detail = why, release = { version = version }, here = version ~= nil,
    }, "ui")
end

--- Whether the start script of this device can install an update.
function Updates.isSupported()
    local model, kind = Device:otaModel()
    return model ~= nil and kind == "kotasync" and Device:canRestart()
end

return Updates
