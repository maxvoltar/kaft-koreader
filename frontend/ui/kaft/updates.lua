--[[--
Looks for a newer Kaft on GitHub. KOReader's own updater would put KOReader in Kaft's place, so Kaft
only tells what there is, with a code that opens the download page on a phone.
]]

local Device = require("device")
local Notification = require("ui/widget/notification")
local PageQR = require("ui/kaft/pageqr")
local Picker = require("ui/kaft/picker")
local UIManager = require("ui/uimanager")
local Version = require("version")
local logger = require("logger")
local T = require("ffi/util").template
local _ = require("gettext")

local Updates = {
    API = "https://api.github.com/repos/maxvoltar/kaft-koreader",
}

local function get(url)
    local socketutil = require("socketutil")
    local parts = {}
    socketutil:set_timeout()
    local code = require("socket").skip(1, require("socket.http").request{
        url = url,
        headers = { ["User-Agent"] = "Kaft", ["Accept"] = "application/vnd.github+json" },
        sink = require("ltn12").sink.table(parts),
    })
    socketutil:reset_timeout()
    if code ~= 200 then
        logger.warn("Kaft: no answer from GitHub:", code)
        return
    end
    local ok, answer = pcall(require("json").decode, table.concat(parts))
    return ok and answer or nil
end

--- The newest release this reader does not have yet: { name, url }, false when there is none, or nil
-- when GitHub cannot be reached. fetch(url) gives an answer of GitHub as a table.
function Updates.newer(fetch)
    local commit = select(2, Version:getNormalizedCurrentVersion())
    local releases = fetch(Updates.API .. "/releases?per_page=5")
    if not releases then return end
    for _i, release in ipairs(releases) do
        if not release.draft then
            if not commit then return end
            -- The second page leaves out the list of changed files, which can be very long.
            local compared = fetch(Updates.API .. "/compare/" .. commit .. "..." .. release.tag_name .. "?per_page=1&page=2")
            if not compared then return end
            -- A test build has everything of the last release and more: nothing newer then.
            if compared.ahead_by == 0 then return false end
            return { name = release.tag_name, url = release.html_url }
        end
    end
    return false
end

function Updates.show()
    require("ui/network/manager"):runWhenOnline(function()
        local note = Notification:new{ text = _("Checking for updates"), working = true, timeout = false }
        UIManager:show(note)
        UIManager:forceRePaint()
        UIManager:nextTick(function()
            local release = Updates.newer(get)
            UIManager:close(note)
            if release then
                Picker.show{ title = T(_("Kaft %1 is available"), release.name),
                    text = _("Download it on your phone or computer, then copy it to this device."),
                    options = { { text = _("Show QR code"), icon = "qr-code", tap = function()
                        PageQR.show(release.url, _("Download Kaft"))
                    end } } }
            elseif release == false then
                Notification:notify(_("Kaft is up to date"), Notification.SOURCE_ALWAYS_SHOW)
            else
                Notification:notify(_("Could not check for updates"), Notification.SOURCE_ALWAYS_SHOW)
            end
        end)
    end)
end

--- Whether Kaft has a download for this device.
function Updates.isSupported()
    return (Device:isKindle() or Device:isKobo()) and true or false
end

return Updates
