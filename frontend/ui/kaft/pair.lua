--[[--
Pair with NextBook: signs the reader in without typing a username and password, with the screens of Kaft for
CrossPoint. A QR code to scan with the phone, then the number the phone shows.

It is the OAuth device authorization grant (RFC 8628) with that number on top. The device code is a secret: it stays
in this screen and is never logged.
]]

local Device = require("device")
local Geom = require("ui/geometry")
local Kit = require("ui/kaft/kit")
local NetworkMgr = require("ui/network/manager")
local Notification = require("ui/widget/notification")
local Panel = require("ui/kaft/panel")
local PluginShare = require("pluginshare")
local QRWidget = require("ui/widget/qrwidget")
local Rows = require("ui/kaft/rows")
local UIManager = require("ui/uimanager")
local json = require("json")
local logger = require("logger")
local time = require("ui/time")
local T = require("ffi/util").template
local _ = require("gettext")
local px = Kit.px

local NUMBER_LENGTH = 6

local Pair = {}

-- The HTTP status (an error without an answer) and the answer as a table.
local function post(url, request)
    local socketutil = require("socketutil")
    local body, parts = json.encode(request), {}
    socketutil:set_timeout(4, 8) -- the screen waits for it
    -- https checks the certificate of the server (LuaSec with data/ca-bundle.crt).
    local code = require("socket").skip(1, require("socket.http").request{
        url = url,
        method = "POST",
        headers = { ["Content-Type"] = "application/json", ["Content-Length"] = tostring(#body), ["User-Agent"] = "Kaft" },
        source = require("ltn12").source.string(body),
        sink = require("ltn12").sink.table(parts),
    })
    socketutil:reset_timeout()
    -- A refusal says why in its body, so every status is read.
    local ok, answer = pcall(json.decode, table.concat(parts))
    return code, ok and type(answer) == "table" and answer or {}
end

-- "KindlePaperWhite5SE" is "Kindle Paperwhite"; a Kobo only knows its code name.
local function deviceName()
    local model = Device.model
    if model:match("^Kobo") then return "Kobo" end
    if not model:match("^Kindle") then return model end
    return (model:gsub("%d.*$", ""):gsub("PaperWhite", "Paperwhite"):gsub("ColorSoft", "Colorsoft"):gsub("(%l)(%u)", "%1 %2"))
end

local Screen = Panel:extend{
    name = "kaft_pair",
    covers_fullscreen = true,
    state = "starting", -- "code", "number", "connected", "expired", "refused" or "unreachable"
    server = nil, -- its address
    on_connected = nil, -- function(username, password, account)
    digits = "",
    message = nil, -- above the number, when it did not go through
    detail = nil,
}

function Screen:draw(bb)
    bb:paintRect(0, 0, self.w, self.h, Kit.PAPER)
    self:drawStatusRow(bb)
    self:drawHeader(bb, { title = _("Pair with NextBook"), left = { "chevron-left", function() self:back() end } })
    local top, state = px(Panel.HEADER_H), self.state
    if state == "starting" then
        self:drawEmpty(bb, top, self.h, "empty-sync", _("Connecting"), "")
    elseif state == "code" then
        self:drawCode(bb, top)
    elseif state == "number" then
        Rows.draw(self, bb, { kind = "keypad", digits = self.digits:gsub("^(...)(.)", "%1 %2"), fill = self.h - top,
            note = self.message or _("Type the number on your phone"),
            press = function(key) self:press(key) end }, top)
    elseif state == "connected" then
        self:drawMessage(bb, top, "empty-sync", _("Connected to NextBook"),
            self.detail ~= "" and T(_("Signed in as %1"), self.detail) or _("Progress sync is ready to use"),
            _("Done"), function() self:close() end)
    elseif state == "expired" then
        self:drawMessage(bb, top, "empty-lock", _("The code has expired"), _("A code works for 10 minutes."),
            _("Start over"), function() self:start() end)
    elseif state == "refused" then
        self:drawMessage(bb, top, "empty-lock", _("Couldn’t pair"), self.detail or _("It was declined in the NextBook app."),
            _("Start over"), function() self:start() end)
    elseif state == "unreachable" then
        self:drawMessage(bb, top, "empty-wifi-failed", _("Couldn’t reach NextBook"), _("Check your Wi-Fi and try again."),
            _("Retry"), function() self:start() end)
    end
end

function Screen:drawMessage(bb, top, icon, title, text, button, tap)
    local bottom = self.h - px(72)
    Rows.draw(self, bb, { kind = "button", strong = true, text = button, tap = tap }, bottom)
    self:drawEmpty(bb, top, bottom, icon, title, text)
end

-- As on Kaft for CrossPoint (Figma 509:40350): a 278 px code, 24 px, then three lines, centred as one block.
function Screen:drawCode(bb, top)
    local lines = px(24 + 20 + 4 + 24 + 4 + 18)
    local side = math.min(px(278), self.w - px(32), self.h - top - lines)
    local code = QRWidget:new{ text = self.link, width = side, height = side }
    local y = top + math.max(0, math.floor((self.h - top - side - lines) / 2))
    if code.image then
        local size = code.image:getWidth()
        bb:blitFrom(code.image, math.floor((self.w - size) / 2), y + math.floor((side - size) / 2), 0, 0, size, size)
        code:free()
    end
    local w, x = self.w - px(32), self.w / 2
    y = y + side + px(24)
    Kit.text(bb, _("Scan with your phone"), x, y + px(10), { style = "value", align = "center", w = w })
    Kit.text(bb, self.code, x, y + px(24 + 12), { style = "title", align = "center", w = w })
    Kit.text(bb, _("Or type this code in the NextBook app"), x, y + px(24 + 28 + 9),
        { style = "body", color = Kit.SECONDARY, align = "center", w = w })
end

function Screen:become(state, detail)
    self:stop()
    self.state, self.detail, self.digits, self.message = state, detail, "", nil
    self:stayAwake(state == "starting" or state == "code" or state == "number")
    self:redraw("ui")
end

-- The phone is in the other hand: nobody touches the reader for a while.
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
    self:become("starting")
    UIManager:forceRePaint()
    local status, answer = post(self.server .. "/api/v1/pair", {
        client = "Kaft", client_version = require("ui/kaft/version") .. " KOReader", device = deviceName(),
    })
    if status ~= 200 or not (answer.device_code and answer.user_code and answer.verification_uri_complete) then
        logger.warn("Kaft pairing: no code:", status)
        self:become("unreachable")
        return
    end
    self.secret, self.code, self.link = answer.device_code, answer.user_code, answer.verification_uri_complete
    self.interval = math.min(math.max(tonumber(answer.interval) or 5, 1), 60)
    self.ends = UIManager:getTime() + time.s(math.min(math.max(tonumber(answer.expires_in) or 600, 60), 3600))
    -- The Kindle has its own sleep timer, 10 minutes after the last tap.
    if Device:isKindle() then Device:getPowerDevice():resetT1Timeout() end
    self:become("code")
    self:pollLater()
end

function Screen:pollLater()
    self.poll_task = self.poll_task or function() self:poll() end
    UIManager:scheduleIn(self.interval, self.poll_task)
end

function Screen:stop()
    if self.poll_task then UIManager:unschedule(self.poll_task) end
end

-- Asks the server; what it answers decides the next screen. Nil when there was no useful answer.
function Screen:ask(number)
    local status, answer = post(self.server .. "/api/v1/pair/token",
        { device_code = self.secret, confirmation_code = number })
    if status == 200 and answer.username and answer.password then
        self.secret = nil
        local account = type(answer.account) == "string" and answer.account or ""
        self.on_connected(answer.username, answer.password, account)
        self:become("connected", account)
        return "connected"
    end
    local err = status == 400 and answer.error
    logger.dbg("Kaft pairing:", status, err)
    if not err then return end -- no answer, too many requests, or a fault on their side
    if err == "access_denied" then
        self:become("refused", type(answer.error_description) == "string" and answer.error_description or nil)
    elseif err == "slow_down" then
        self.interval = self.interval + 5
    elseif err == "expired_token" or err == "invalid_grant" then
        -- invalid_grant: a code that is unknown or used up. Only a new one helps.
        self:become("expired")
    elseif err ~= "authorization_pending" and err ~= "confirmation_required" and err ~= "invalid_confirmation_code" then
        logger.warn("Kaft pairing: refused:", err)
    end
    return err
end

function Screen:poll()
    -- Checked here as well, so that it also ends without Wi-Fi.
    if UIManager:getTime() >= self.ends then return self:become("expired") end
    if self:ask() == "confirmation_required" then
        self:become("number")
    elseif self.state == "code" then
        self:pollLater()
    end
end

function Screen:press(key)
    if key == "confirm" then
        if #self.digits < NUMBER_LENGTH then return end
        Notification:notify(_("Signing in"), Notification.SOURCE_ALWAYS_SHOW)
        UIManager:forceRePaint()
        local answer = self:ask(self.digits)
        if self.state ~= "number" then return end
        if answer == "invalid_confirmation_code" then
            self.digits, self.message = "", _("That number doesn’t match. Try again.")
        else
            self.message = _("Couldn’t reach NextBook")
        end
    elseif key == "clear" then
        self.digits = ""
    elseif key == "delete" then
        self.digits = self.digits:sub(1, -2)
    elseif #self.digits < NUMBER_LENGTH then
        self.digits = self.digits .. key
    else
        return
    end
    local top = px(Panel.HEADER_H)
    self:redraw("ui", Geom:new{ x = 0, y = top, w = self.w, h = self.h - top })
end

function Screen:back() self:close() end

function Screen:onSwiped(direction)
    if direction == "east" then self:back() end
end

function Screen:onCloseWidget()
    self:stop()
    self:stayAwake(false)
    self.secret = nil
    if self.on_close then self.on_close() end
end

--- Turns Wi-Fi on without asking, as for updates; if it was off, it goes off again afterwards.
-- options: server (its address), on_connected(username, password, account), on_close().
function Pair.show(options)
    local function open()
        local screen = Screen:new(options)
        NetworkMgr:holdWifi(function() return UIManager:isWidgetShown(screen) end)
        UIManager:show(screen, "ui")
        UIManager:forceRePaint()
        UIManager:nextTick(function() if not screen.closed then screen:start() end end)
    end
    if NetworkMgr:isConnected() then
        open()
    elseif Device:hasSeamlessWifiToggle() then
        NetworkMgr:turnOnWifiAndWaitForConnection(open)
    else -- the device asks by itself, or shows its own Wi-Fi settings
        NetworkMgr:beforeWifiAction(open)
    end
end

return Pair
