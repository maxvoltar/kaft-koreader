--[[--
Short screens for settings that KOReader spreads over many: sleep screen, auto warmth, refresh
frequency, reading statistics, and export.

Each is a level for `Page`. What is not offered here keeps the value it has.
]]

local Device = require("device")
local Event = require("ui/event")
local Page = require("ui/kaft/page")
local UIManager = require("ui/uimanager")
local TimeZones = require("ui/kaft/timezones")
local T = require("ffi/util").template
local _ = require("gettext")

local Options = {}

local function baseName(path) return path:match("[^/]+$") or path end

local function find(options, value)
    for _i, o in ipairs(options) do
        if o[2] == value then return o[1] end
    end
end

--- A row with its value; tapping it opens the list of options: { { text, value, desc }, ... }
function Options.choice(page, text, options, now, set)
    return { text = text, value = find(options, now), tap = function()
        page:push(Page.choices(text, options, now, set))
    end }
end
local choice = Options.choice

-- Sleep screen ----------------------------------------------------------------

local function sleepTypes()
    local types = { { _("Book cover"), "cover" } }
    if require("ui/kaft/sleepclock").isSupported() then
        table.insert(types, { _("Clock"), "clock", _("Uses a little more battery") })
    end
    table.insert(types, { _("Your own picture"), "document_cover" })
    table.insert(types, { Device:isPocketBook() and _("Set by the PocketBook") or _("Leave the page as it is"), "disable" })
    return types
end

local function sleepScreenChanged(page)
    page:refresh()
    require("ui/kaft/lockscreen").changed()
end

local function choosePicture(page)
    local DocumentRegistry = require("document/documentregistry")
    local now = G_reader_settings:readSetting("screensaver_document_cover")
    local folder = now and require("util").splitFilePathName(now) or ""
    if require("libs/libkoreader-lfs").attributes(folder, "mode") ~= "directory" then
        folder = require("ui/kaft/books").home()
    end
    require("ui/kaft/chooser").show{ path = folder,
        files = function(file) return DocumentRegistry:isImageFile(file) end,
        done = function(file)
            G_reader_settings:saveSetting("screensaver_document_cover", file)
            G_reader_settings:saveSetting("screensaver_type", "document_cover")
            G_reader_settings:makeFalse("screensaver_show_message")
            sleepScreenChanged(page)
        end }
end

function Options.sleepScreenRow(page)
    return { text = _("Sleep screen"), value = find(sleepTypes(), G_reader_settings:readSetting("screensaver_type")),
        tap = function() page:push(Options.sleepScreen()) end }
end

--- For a PocketBook. The other readers have this row from KOReader's Auto power save.
function Options.sleepTimeRow(page)
    local IdleSleep = require("ui/kaft/idlesleep")
    local options = {}
    for i, minutes in ipairs({ 1, 2, 5, 10, 15, 20, 30 }) do options[i] = { T(_("%1 min"), minutes), minutes * 60 } end
    table.insert(options, { _("Never"), IdleSleep.NEVER })
    return choice(page, _("Time to sleep"), options, IdleSleep.get(), IdleSleep.set)
end

--- One page: what to show, with the options of the chosen one below it.
function Options.sleepScreen()
    return { title = _("Sleep screen"), rows = function(page)
        local now = G_reader_settings:readSetting("screensaver_type")
        local picture = G_reader_settings:readSetting("screensaver_document_cover")
        local rows = {}
        local function segments(options, value, set)
            local labels, current = {}, nil
            for i, o in ipairs(options) do
                labels[i] = o[1]
                if o[2] == value then current = i end
            end
            table.insert(rows, { kind = "segments", child = true, labels = labels, current = current, set = function(i)
                if i == current then return end
                set(options[i][2])
                sleepScreenChanged(page)
            end })
        end
        for _i, o in ipairs(sleepTypes()) do
            local kind = o[2]
            table.insert(rows, { text = o[1], desc = o[3], radio = kind == now, tap = function()
                if kind == "document_cover" and not picture then return choosePicture(page) end
                G_reader_settings:saveSetting("screensaver_type", kind)
                if kind ~= "disable" then G_reader_settings:makeFalse("screensaver_show_message") end
                sleepScreenChanged(page)
            end })
            if kind == now and kind == "cover" then
                segments({ { _("Tiled"), "tiled" }, { _("Fill"), "fill" }, { _("Fit"), "fit" } },
                    G_reader_settings:readSetting("kaft_cover_size"),
                    function(size) G_reader_settings:saveSetting("kaft_cover_size", size) end)
            elseif kind == now and kind == "clock" then
                local cover = G_reader_settings:nilOrTrue("kaft_clock_cover")
                table.insert(rows, { text = _("Book cover in the digits"), child = true, toggle = cover, tap = function()
                    G_reader_settings:saveSetting("kaft_clock_cover", not cover)
                    page:refresh()
                end })
                segments({ { _("Light"), false }, { _("Dark"), true } }, G_reader_settings:isTrue("kaft_clock_dark"),
                    function(dark) G_reader_settings:saveSetting("kaft_clock_dark", dark) end)
            elseif kind == now and kind == "document_cover" then
                table.insert(rows, { text = _("Choose picture"), child = true, value = picture and baseName(picture),
                    tap = function() choosePicture(page) end })
                segments({ { _("Fill"), true }, { _("Fit"), false } }, G_reader_settings:isTrue("screensaver_images_crop_to_fit"),
                    function(fill)
                        G_reader_settings:saveSetting("screensaver_images_crop_to_fit", fill)
                        if fill then G_reader_settings:makeFalse("screensaver_stretch_images") end
                    end)
            end
        end
        return rows
    end }
end

-- Keyboard layouts ------------------------------------------------------------

local MAX_LAYOUTS = 4 -- the language key has room for four

-- The layouts in use; until some are chosen, only the one the keyboard opens with.
local function keyboardLayouts()
    local VirtualKeyboard = require("ui/widget/virtualkeyboard")
    local on = {}
    for _i, lang in ipairs(G_reader_settings:readSetting("keyboard_layouts") or {}) do
        if VirtualKeyboard.lang_to_keyboard_layout[lang] then table.insert(on, lang) end
    end
    if #on == 0 then
        local lang = VirtualKeyboard:getKeyboardLayout()
        on[1] = VirtualKeyboard.lang_to_keyboard_layout[lang] and lang or "en"
    end
    return on
end

function Options.keyboardRow(page)
    local Language = require("ui/language")
    local on = keyboardLayouts()
    return { text = _("Keyboard layouts"), value = #on == 1 and Language:getLanguageName(on[1]) or T(_("%1 layouts"), #on),
        tap = function() page:push(Options.keyboard()) end }
end

function Options.keyboard()
    local Language, Languages = require("ui/language"), require("ui/kaft/languages")
    local util = require("util")
    local langs = {}
    for lang in pairs(require("ui/widget/virtualkeyboard").lang_to_keyboard_layout) do
        table.insert(langs, lang)
    end
    Languages.sort(langs)
    return { title = _("Keyboard layouts"), rows = function(page)
        local on = keyboardLayouts()
        local rows = {}
        for _i, lang in ipairs(langs) do
            local at = util.arrayContains(on, lang)
            -- The last one stays on, and a fifth does not fit on the language key.
            local fixed = at and #on == 1 or not at and #on >= MAX_LAYOUTS
            table.insert(rows, { text = Language:getLanguageName(lang), value = Languages.beside(lang), toggle = at and true or false, disabled = fixed, tap = function()
                if fixed then return end
                if at then table.remove(on, at) else table.insert(on, lang) end
                G_reader_settings:saveSetting("keyboard_layouts", on)
                if not util.arrayContains(on, G_reader_settings:readSetting("keyboard_layout")) then
                    G_reader_settings:saveSetting("keyboard_layout", on[1])
                end
                page:refresh()
            end })
        end
        return rows
    end }
end

-- Language --------------------------------------------------------------------

function Options.languageRow(page)
    local Language = require("ui/language")
    local now = G_reader_settings:readSetting("language") or "C"
    return { text = _("Language"), value = Language:getLanguageName(now), tap = function()
        local Languages = require("ui/kaft/languages")
        local codes, options = {}, {}
        for _i, item in ipairs(Language:getLangMenuTable().sub_item_table) do table.insert(codes, item.lang_locale) end
        for i, code in ipairs(Languages.sort(codes)) do
            options[i] = { Language:getLanguageName(code), code, value = Languages.beside(code) }
        end
        page:push(Page.choices(_("Language"), options, now, function(code)
            if code ~= now then Language:changeLanguage(code) end
        end))
    end }
end

-- Clock -----------------------------------------------------------------------

-- "27 December 2026"
local function today()
    local t = os.date("*t")
    local month = os.date("%B") -- always English, as the names KOReader translates from
    return string.format("%d %s %d", t.day, require("datetime").longMonthTranslation[month] or month, t.year)
end

--- time: KOReader's own rows for the time, of which Kaft shows the day, month, year, hour and minute.
function Options.clockRow(page, time)
    local fields = {}
    for _i, item in ipairs(time) do
        if item.sub_item_table_func then table.insert(fields, item) end
    end
    local function rows(p)
        local list = { choice(p, _("Clock format"), { { _("24-hour"), false }, { _("12-hour"), true } },
            G_reader_settings:isTrue("twelve_hour_clock"), function(twelve)
                G_reader_settings:saveSetting("twelve_hour_clock", twelve)
                UIManager:broadcastEvent(Event:new("TimeFormatChanged"))
            end) }
        if #fields > 0 then
            local options = {}
            for i, zone in ipairs(TimeZones.list) do
                options[i] = { zone[1], zone[1], value = TimeZones.offset(zone[3]) }
            end
            table.insert(list, { text = _("Time zone"), value = TimeZones.text(), tap = function()
                p:push(Page.choices(_("Time zone"), options, G_reader_settings:readSetting("kaft_time_zone"), function(name)
                    G_reader_settings:saveSetting("kaft_time_zone", name)
                    TimeZones.apply()
                    UIManager:broadcastEvent(Event:new("TimeFormatChanged"))
                end))
            end })
            table.insert(list, { text = _("Date and time"), value = today(), tap = function()
                p:push(require("ui/kaft/menus").level(_("Date and time"), fields))
            end })
        end
        return list
    end
    if #fields == 0 then return rows(page)[1] end
    return { text = _("Clock"), value = T(_("%1 options"), 3), tap = function()
        page:push{ title = _("Clock"), rows = rows }
    end }
end

-- Refresh frequency -----------------------------------------------------------

local function refreshText(rate)
    if rate == 0 then return _("Never") end
    if rate == 1 then return _("1 page") end
    if rate == -1 then return _("Every chapter") end
    return T(_("%1 pages"), rate)
end

function Options.refreshRow(page)
    local now = (UIManager:getRefreshRate())
    local rates, known = { 1, 5, 10, 15, 30 }, now == 0
    for _i, rate in ipairs(rates) do known = known or rate == now end
    if not known then -- set before, or KOReader's own default
        table.insert(rates, now)
        table.sort(rates)
    end
    table.insert(rates, 0)
    local options = {}
    for i, rate in ipairs(rates) do options[i] = { refreshText(rate), rate } end
    return choice(page, _("Refresh frequency"), options, now, function(rate)
        UIManager:broadcastEvent(Event:new("SetBothRefreshRates", rate))
    end)
end

-- Auto warmth -----------------------------------------------------------------

-- The plugin's schedule has eleven points in a day. Kaft uses these: the warmth starts to rise at
-- START, is highest from PEAK, and is back at the day level at RESET, after DAWN.
local DAWN, RESET, NOON, START, PEAK, MIDNIGHT = 4, 5, 6, 7, 8, 11
local SCHEDULE = 2
local NIGHT = 1000 -- added to a warmth: night mode is on as well

local function level(warmth) return warmth > 100 and warmth - NIGHT or warmth end

local function hourText(hours)
    local minutes = math.floor(hours * 60 + 0.5) % (24 * 60)
    local at = os.time{ year = 2026, month = 1, day = 1, hour = math.floor(minutes / 60), min = minutes % 60 }
    return require("datetime").secondsToHour(at, G_reader_settings:isTrue("twelve_hour_clock"))
end

--- Warmth as Kaft shows it: 0 to 10, with a decimal for a level in between.
local function warmthText(percent) return string.format("%g", percent / 10) end
Options.warmthText = warmthText

local function readSchedule(plugin)
    local t, w = plugin.scheduler_times, plugin.warmth
    local s = { reset = t[RESET] or 7, start = t[START] or 21.5 }
    s.peak = math.max(t[PEAK] or 22, s.start)
    s.dawn = math.min(t[DAWN] or s.reset, s.reset)
    s.day, s.night = level(w[RESET]), level(w[PEAK])
    s.night_mode = plugin.control_nightmode and w[PEAK] > 100
    return s
end

local function writeSchedule(plugin, s)
    local t, w = {}, {}
    for i = 1, MIDNIGHT do
        local at_night = i < RESET or i > START
        t[i] = i < RESET and s.dawn or s.peak
        w[i] = at_night and s.night + (s.night_mode and NIGHT or 0) or s.day
    end
    t[1], t[MIDNIGHT] = 0, 24
    t[RESET], t[NOON], t[START] = s.reset, (s.reset + s.start) / 2, s.start
    local was_night = G_reader_settings:isTrue("autowarmth_scheduled_nightmode")
    plugin.scheduler_times, plugin.warmth = t, w
    plugin.easy_mode, plugin.fl_off_during_day_offset_s = true, 0
    plugin.control_warmth = Device:hasNaturalLight() and true or false
    plugin.control_nightmode = true
    G_reader_settings:saveSetting("autowarmth_scheduler_times", t)
    G_reader_settings:saveSetting("autowarmth_warmth", w)
    G_reader_settings:saveSetting("autowarmth_easy_mode", true)
    G_reader_settings:saveSetting("autowarmth_control_warmth", plugin.control_warmth)
    G_reader_settings:saveSetting("autowarmth_control_nightmode", true)
    if plugin.activate ~= 0 and plugin.activate ~= SCHEDULE then
        plugin.activate = SCHEDULE
        G_reader_settings:saveSetting("autowarmth_activate", SCHEDULE)
    end
    plugin:scheduleMidnightUpdate()
    if was_night and not s.night_mode then -- it was the schedule that turned it on
        UIManager:broadcastEvent(Event:new("SetNightMode", false))
    end
end

function Options.warmthTitle()
    return Device:hasNaturalLight() and _("Auto warmth") or _("Auto night mode")
end

function Options.warmthRow(page, ui)
    if not ui.autowarmth then return end
    local value = _("Off")
    if ui.autowarmth.activate ~= 0 then
        local s = readSchedule(ui.autowarmth)
        if Device:hasNaturalLight() then -- when it gets warmer, and how warm the light is now
            value = T("%1 – %2, %3", hourText(s.start), hourText(s.peak), warmthText(Device:getPowerDevice():frontlightWarmth() or 0))
        else
            value = T("%1 – %2", hourText(s.peak), hourText(s.reset))
        end
    end
    return { text = Options.warmthTitle(), value = value,
        tap = function() page:push(Options.warmth(ui)) end }
end

function Options.warmth(ui)
    local plugin = ui.autowarmth
    -- Whole hours; a time set before that is in between stays in the list.
    local function hours(now, first, last)
        local options, known = {}, false
        local function add(h) table.insert(options, { hourText(h), h }) end
        for h = first, last do
            if now > h - 1 and now < h then add(now) known = true end
            add(h)
            known = known or now == h
        end
        if not known then add(now) end
        return options
    end
    -- 0 to 10; a level set before that is in between stays in the list.
    local function levels(now)
        local options = {}
        for v = 0, 100, 10 do
            if now > v - 10 and now < v then table.insert(options, { warmthText(now), now }) end
            table.insert(options, { warmthText(v), v })
        end
        return options
    end
    -- At the top right: how warm the light is right now.
    local function current()
        return Device:hasNaturalLight() and warmthText(Device:getPowerDevice():frontlightWarmth() or 0) or nil
    end
    return { title = Options.warmthTitle(), value = current, rows = function(page)
        local s = readSchedule(plugin)
        local on = plugin.activate ~= 0
        local warm = Device:hasNaturalLight()
        local function save()
            writeSchedule(plugin, s)
            page:refresh()
        end
        local function time(text, now, first, last, set)
            local row = choice(page, text, hours(now, math.ceil(first), math.floor(last)), now, function(h)
                set(h)
                writeSchedule(plugin, s)
            end)
            row.disabled = not on
            return row
        end
        local function warmth(text, key)
            local row = choice(page, text, levels(s[key]), s[key], function(v)
                s[key] = v
                writeSchedule(plugin, s)
            end)
            row.disabled = not on
            return row
        end
        local rows = { { text = warm and _("Enable auto warmth") or _("Enable auto night mode"), toggle = on, tap = function()
            plugin.activate = on and 0 or SCHEDULE
            G_reader_settings:saveSetting("autowarmth_activate", plugin.activate)
            if not on and not warm then s.night_mode = true end -- nothing else to do here
            if on then
                plugin:scheduleMidnightUpdate()
                if G_reader_settings:isTrue("autowarmth_scheduled_nightmode") then
                    G_reader_settings:delSetting("autowarmth_scheduled_nightmode")
                    UIManager:broadcastEvent(Event:new("SetNightMode", false))
                end
                page:refresh()
            else
                save()
            end
        end } }
        if warm then
            table.insert(rows, warmth(_("Daytime warmth"), "day"))
            table.insert(rows, time(_("Starts warming at"), s.start, s.reset + 1, 23, function(h)
                s.start = h
                s.peak = math.max(s.peak, h)
            end))
        end
        table.insert(rows, time(warm and _("Warmest at") or _("Turns on"), s.peak, warm and s.start or s.reset + 1, 24,
            function(h)
                s.peak = h
                s.start = math.min(s.start, h)
            end))
        if warm then table.insert(rows, warmth(_("Evening warmth"), "night")) end
        table.insert(rows, time(warm and _("Back to daytime at") or _("Turns off"), s.reset, 0, s.start - 1, function(h)
            s.dawn = math.max(0, h - (s.reset - s.dawn)) -- as gradual as it was
            s.reset = h
        end))
        if warm then
            table.insert(rows, { text = _("Night mode at night"), toggle = s.night_mode, disabled = not on,
                desc = T(_("%1 to %2"), hourText(s.peak), hourText(s.reset)), tap = function()
                s.night_mode = not s.night_mode
                save()
            end })
        end
        return rows
    end }
end

-- Reading statistics ----------------------------------------------------------

-- The settings are opened from the library, where no book is open: "current" is the one read last.
local function lastStatisticsBook()
    local SQ3 = require("lua-ljsqlite3/init")
    local path = require("datastorage"):getSettingsDir() .. "/statistics.sqlite3"
    if not require("util").pathExists(path) then return end
    local conn = SQ3.open(path)
    local ok, id = pcall(conn.rowexec, conn, "SELECT id FROM book ORDER BY last_open DESC LIMIT 1;")
    conn:close()
    return ok and tonumber(id) or nil
end

function Options.statisticsRow(page, ui)
    if not ui.statistics then return end
    return { text = _("Reading statistics"), tap = function() page:push(Options.statistics(ui)) end }
end

function Options.statistics(ui)
    local plugin = ui.statistics
    return { title = _("Reading statistics"), rows = function(page)
        local settings = plugin.settings
        local datetime = require("datetime")
        local days = {}
        for _i, day in ipairs({ 2, 7, 1 }) do
            table.insert(days, { datetime.shortDayOfWeekToLongTranslation[datetime.weekDays[day]], day })
        end
        if not find(days, settings.calendar_start_day_of_week) then
            local day = settings.calendar_start_day_of_week
            table.insert(days, { datetime.shortDayOfWeekToLongTranslation[datetime.weekDays[day]], day })
        end
        local book = lastStatisticsBook()
        return {
            { text = _("Keep statistics"), toggle = settings.is_enabled and true or false, tap = function()
                plugin:onToggleStatistics(true)
                page:refresh()
            end },
            { text = _("Current book"), disabled = not book, tap = function()
                UIManager:show(require("ui/widget/keyvaluepage"):new{
                    title = _("Current book"),
                    kv_pairs = plugin:getBookStat(book),
                    value_align = "right",
                })
            end },
            { text = _("Reading progress"), tap = function() plugin:onShowReaderProgress() end },
            { text = _("Calendar"), tap = function() plugin:onShowCalendarView() end },
            choice(page, _("First day of the week"), days, settings.calendar_start_day_of_week,
                function(day) settings.calendar_start_day_of_week = day end),
            { text = _("Reset statistics"), disabled = not book, tap = function() plugin:resetPerBook() end },
        }
    end }
end

-- Calibre ---------------------------------------------------------------------

--- One button. item: KOReader's own Calibre menu, which starts with Connect or Disconnect.
function Options.calibreRow(page, item)
    local connect = item and item.sub_item_table and item.sub_item_table[1]
    if not connect then return end
    local connected = connect.text_func() == _("Disconnect")
    return { text = connected and _("Disconnect from Calibre") or _("Connect to Calibre"), tap = function()
        if not connected then
            G_reader_settings:makeTrue("calibre_wireless")
            local inbox = G_reader_settings:readSetting("inbox_dir")
            if not inbox or require("libs/libkoreader-lfs").attributes(inbox, "mode") ~= "directory" then
                G_reader_settings:saveSetting("inbox_dir", require("ui/kaft/books").home())
            end
        end
        connect.callback()
        page:refresh()
    end }
end

-- Export highlights and notes -------------------------------------------------

function Options.exportRow(page, ui)
    if not ui.exporter then return end
    return { text = _("Export highlights and notes"), tap = function() page:push(Options.export(ui)) end }
end

function Options.export(ui)
    local plugin = ui.exporter
    local text, markdown = plugin.targets.text, plugin.targets.markdown
    -- Only to this format: a service that was once turned on in KOReader gets nothing unseen.
    local function use(chosen)
        for _i, target in pairs(plugin.targets) do target.settings.enabled = target == chosen end
    end
    return { title = _("Export highlights and notes"), rows = function(page)
        use(markdown.settings.enabled and not text.settings.enabled and markdown or text)
        local last = G_reader_settings:readSetting("lastfile")
        if last and not require("ui/widget/booklist").hasBookBeenOpened(last) then last = nil end
        local function format(label, target)
            return { text = label, radio = target.settings.enabled and true or false, tap = function()
                use(target)
                page:refresh()
            end }
        end
        return {
            { text = _("Export from current book"), disabled = not last, tap = function()
                plugin:exportFilesNotes({ [last] = true })
            end },
            { text = _("Export from all books"), tap = function() plugin:onExportAllNotes() end },
            { kind = "heading", text = _("Save as"), line = true },
            format(_("Text file"), text),
            format(_("Markdown"), markdown),
        }
    end }
end

return Options
