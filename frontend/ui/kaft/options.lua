--[[--
Short screens for settings that KOReader spreads over many: sleep screen, auto warmth, refresh
frequency, reading statistics, export and highlights.

Each is a level for `Page`. What is not offered here keeps the value it has.
]]

local Device = require("device")
local Event = require("ui/event")
local Picker = require("ui/kaft/picker")
local UIManager = require("ui/uimanager")
local T = require("ffi/util").template
local _ = require("gettext")

local Options = {}

local function baseName(path) return path:match("[^/]+$") or path end

local function find(options, value)
    for _i, o in ipairs(options) do
        if o[2] == value then return o[1] end
    end
end

--- A row with its value; tapping it asks which of the options: { { text, value }, ... }
local function choice(page, text, options, now, set)
    return { text = text, value = find(options, now), tap = function()
        local pills = {}
        for i, o in ipairs(options) do
            pills[i] = { text = o[1], current = o[2] == now, tap = function()
                set(o[2])
                page:refresh()
            end }
        end
        Picker.show{ title = text, options = pills }
    end }
end

-- Sleep screen ----------------------------------------------------------------

local function sleepTypes()
    local types = { { _("Book cover"), "cover" } }
    if require("ui/kaft/sleepclock").isSupported() then table.insert(types, { _("Clock"), "clock" }) end
    table.insert(types, { _("Your own picture"), "document_cover" })
    table.insert(types, { _("Leave the page as it is"), "disable" })
    return types
end

local function choosePicture(page)
    local DocumentRegistry = require("document/documentregistry")
    local now = G_reader_settings:readSetting("screensaver_document_cover")
    local folder = now and require("util").splitFilePathName(now) or ""
    if require("libs/libkoreader-lfs").attributes(folder, "mode") ~= "directory" then
        folder = require("ui/kaft/books").home()
    end
    UIManager:show(require("ui/widget/pathchooser"):new{
        select_directory = false,
        path = folder,
        file_filter = function(file) return DocumentRegistry:hasProvider(file) end,
        onConfirm = function(file)
            G_reader_settings:saveSetting("screensaver_document_cover", file)
            G_reader_settings:saveSetting("screensaver_type", "document_cover")
            G_reader_settings:makeFalse("screensaver_show_message")
            page:refresh()
        end,
    })
end

function Options.sleepScreenRow(page)
    return { text = _("Sleep screen"), value = find(sleepTypes(), G_reader_settings:readSetting("screensaver_type")),
        tap = function() page:push(Options.sleepScreen()) end }
end

function Options.sleepScreen()
    return { title = _("Sleep screen"), rows = function(page)
        local rows = {}
        local now = G_reader_settings:readSetting("screensaver_type")
        local picture = G_reader_settings:readSetting("screensaver_document_cover")
        for _i, o in ipairs(sleepTypes()) do
            local value = o[2]
            table.insert(rows, { text = o[1], radio = value == now, tap = function()
                if value == "document_cover" and not picture then return choosePicture(page) end
                G_reader_settings:saveSetting("screensaver_type", value)
                if value ~= "disable" then G_reader_settings:makeFalse("screensaver_show_message") end
                page:refresh()
            end })
            if value == now and value == "clock" then
                local cover = G_reader_settings:nilOrTrue("kaft_clock_cover")
                table.insert(rows, { text = _("Book cover in the digits"), child = true, toggle = cover, tap = function()
                    G_reader_settings:saveSetting("kaft_clock_cover", not cover)
                    page:refresh()
                end })
                local style = choice(page, _("Clock style"), { { _("Light"), false }, { _("Dark"), true } },
                    G_reader_settings:isTrue("kaft_clock_dark"),
                    function(dark) G_reader_settings:saveSetting("kaft_clock_dark", dark) end)
                style.child = true
                table.insert(rows, style)
            elseif value == now and value == "document_cover" then
                table.insert(rows, { text = _("Choose picture"), child = true, value = picture and baseName(picture),
                    tap = function() choosePicture(page) end })
            end
        end
        if now == "cover" or now == "document_cover" then
            table.insert(rows, choice(page, _("Picture size"),
                { { _("Fill the screen"), true }, { _("Show all of it"), false } },
                G_reader_settings:isTrue("screensaver_images_crop_to_fit"),
                function(fill)
                    G_reader_settings:saveSetting("screensaver_images_crop_to_fit", fill)
                    if fill then G_reader_settings:makeFalse("screensaver_stretch_images") end
                end))
        end
        return rows
    end }
end

-- Refresh frequency -----------------------------------------------------------

local function refreshText(rate)
    if rate == 0 then return _("Never") end
    if rate == 1 then return _("Every page") end
    if rate == -1 then return _("Every chapter") end
    return T(_("Every %1 pages"), rate)
end

function Options.refreshRow(page)
    return { text = _("Refresh frequency"), value = refreshText((UIManager:getRefreshRate())),
        tap = function() page:push(Options.refresh()) end }
end

function Options.refresh()
    return { title = _("Refresh frequency"), rows = function(page)
        local now = UIManager:getRefreshRate()
        local rates, known = { 1, 5, 10, 15, 30 }, now == 0
        for _i, rate in ipairs(rates) do known = known or rate == now end
        if not known then -- set before, or KOReader's own default
            table.insert(rates, now)
            table.sort(rates)
        end
        table.insert(rates, 0)
        local rows = {}
        for i, rate in ipairs(rates) do
            rows[i] = { text = refreshText(rate), radio = rate == now, tap = function()
                UIManager:broadcastEvent(Event:new("SetBothRefreshRates", rate))
                page:refresh()
            end }
        end
        table.insert(rows, { text = _("Always refresh pages with images"),
            toggle = G_reader_settings:nilOrTrue("refresh_on_pages_with_images"), tap = function()
                UIManager:broadcastEvent(Event:new("ToggleFlashOnPagesWithImages"))
                page:refresh()
            end })
        return rows
    end }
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
    return { text = Options.warmthTitle(), value = ui.autowarmth.activate ~= 0 and _("On") or _("Off"),
        tap = function() page:push(Options.warmth(ui)) end }
end

function Options.warmth(ui)
    local plugin = ui.autowarmth
    -- A list of whole hours; a time set before that is in between stays in it.
    local function hours(text, now, first, last, set)
        return { title = text, rows = function(page)
            local times, known = {}, false
            for h = first, last do
                if now > h - 1 and now < h then table.insert(times, now) known = true end
                table.insert(times, h)
                known = known or now == h
            end
            if not known then table.insert(times, now) end
            local rows = {}
            for i, h in ipairs(times) do
                rows[i] = { text = hourText(h), radio = h == now, tap = function()
                    set(h)
                    page:back()
                end }
            end
            return rows
        end }
    end
    return { title = Options.warmthTitle(), rows = function(page)
        local s = readSchedule(plugin)
        local on = plugin.activate ~= 0
        local warm = Device:hasNaturalLight()
        local function save()
            writeSchedule(plugin, s)
            page:refresh()
        end
        local function time(text, now, first, last, set)
            return { text = text, value = hourText(now), disabled = not on, tap = function()
                local sub = hours(text, now, math.ceil(first), math.floor(last), function(h)
                    set(h)
                    writeSchedule(plugin, s)
                end)
                for i, row in ipairs(sub.rows(page)) do
                    if row.radio then sub.start_at = i end
                end
                page:push(sub)
            end }
        end
        local function slider(text, key)
            return { kind = "slider", min = 0, max = 100, step = 5, value = s[key], label = text,
                text = s[key] .. "%", disabled = not on, set = function(v, done)
                    if v == s[key] and not done then return end
                    s[key] = v
                    if done then save() end
                end }
        end
        local rows = { { text = Options.warmthTitle(), toggle = on, tap = function()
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
            table.insert(rows, slider(_("Warmth by day"), "day"))
            table.insert(rows, slider(_("Warmth at night"), "night"))
            table.insert(rows, time(_("Starts to get warmer"), s.start, s.reset + 1, 23, function(h)
                s.start = h
                s.peak = math.max(s.peak, h)
            end))
        end
        table.insert(rows, time(warm and _("Warmest from") or _("Turns on"), s.peak, warm and s.start or s.reset + 1, 24,
            function(h)
                s.peak = h
                s.start = math.min(s.start, h)
            end))
        table.insert(rows, time(warm and _("Back to day warmth") or _("Turns off"), s.reset, 0, s.start - 1, function(h)
            s.dawn = math.max(0, h - (s.reset - s.dawn)) -- as gradual as it was
            s.reset = h
        end))
        if warm then
            table.insert(rows, { text = _("Night mode at night"), toggle = s.night_mode, disabled = not on, tap = function()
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
            { kind = "heading", text = _("Save as") },
            format(_("Text file"), text),
            format(_("Markdown"), markdown),
        }
    end }
end

-- Highlights, in a book -------------------------------------------------------

function Options.highlights(ui)
    local highlight = ui.view.highlight
    local styles = { { _("Gray"), "lighten" }, { _("Underline"), "underscore" }, { _("Inverted"), "invert" } }
    return { title = _("Highlights"), rows = function(page)
        local rows = { { kind = "heading", text = _("Highlight style") } }
        for _i, o in ipairs(styles) do
            table.insert(rows, { text = o[1], radio = o[2] == highlight.saved_drawer, tap = function()
                highlight.saved_drawer = o[2]
                G_reader_settings:saveSetting("highlight_drawing_style", o[2]) -- for other books too
                ui.highlight:setSelectionColor()
                page:refresh()
            end })
        end
        table.insert(rows, { kind = "heading", text = _("Long-press on text") })
        table.insert(rows, { text = _("Dictionary on single word"), disabled = highlight.disabled,
            toggle = not highlight.disabled and G_reader_settings:nilOrFalse("highlight_action_on_single_word"),
            tap = function()
                G_reader_settings:flipNilOrFalse("highlight_action_on_single_word")
                page:refresh()
            end })
        return rows
    end }
end

return Options
