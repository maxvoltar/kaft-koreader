--[[--
The library's books: which there are, how far along they are, and their covers.

Titles and covers come from the Cover Browser plugin's cache, so books it
already knows show at once and others are read in the background.
]]

local Blitbuffer = require("ffi/blitbuffer")
local BookList = require("ui/widget/booklist")
local DataStorage = require("datastorage")
local Device = require("device")
local Event = require("ui/event")
local Hidden = require("ui/kaft/hidden")
local Kit = require("ui/kaft/kit")
local RenderImage = require("ui/renderimage")
local UIManager = require("ui/uimanager")
local ffi = require("ffi")
local ffiUtil = require("ffi/util")
local filemanagerutil = require("apps/filemanager/filemanagerutil")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local sort = require("sort")
local util = require("util")
local Screen = Device.screen
local px = Kit.px

local Books = {
    FRONT_COVER = 0.56, -- widest front cover, as a part of the screen's short side
}

local EXTENSIONS = {}
for ext in ("epub epub3 pdf mobi azw azw3 prc pdb fb2 fb3 cbz cbr cbt cb7 djvu djv txt md doc docx rtf odt chm xps"):gmatch("%S+") do
    EXTENSIONS[ext] = true
end
local MAX_DEPTH = 8
-- Where Kaft itself lives: "koreader" when it was installed over KOReader, "kaft" otherwise.
local OWN_FOLDERS = { koreader = true, kaft = true }
local KINDLE_FOLDERS = {
    audible = true, extensions = true, fonts = true, jobman = true, kmc = true, libkh = true, screenshots = true, system = true,
}

local function bookInfoManager()
    if Books.bim == nil then
        local dir = "plugins/coverbrowser.koplugin/?.lua;"
        if not package.path:find(dir, 1, true) then
            package.path = dir .. package.path
        end
        local ok, bim = pcall(require, "bookinfomanager")
        if not ok then logger.warn("Kaft: no cover cache:", bim) end
        Books.bim = ok and bim or false
    end
    return Books.bim
end

function Books.isBook(file)
    if file:match("[^/]+$") == "My Clippings.txt" then return false end -- the Kindle's own notes
    local name = file:lower():gsub("%.zip$", "")
    return EXTENSIONS[name:match("%.([^.]+)$") or ""] == true
end

--- The folder in the library for a book from a folder on another drive: the same one, unless the library skips it.
function Books.folderFor(folder)
    local depth = 0
    for name in folder:gmatch("[^/]+") do
        depth = depth + 1
        if OWN_FOLDERS[name:lower()] or name:match("%.sdr$") or KINDLE_FOLDERS[name:lower()] then return "" end
    end
    return depth <= MAX_DEPTH and folder or ""
end

function Books.home()
    return ffiUtil.realpath(G_reader_settings:readSetting("home_dir") or filemanagerutil.getDefaultDir())
end

local function scan(dir, depth, out)
    local ok, iter, state = pcall(lfs.dir, dir)
    if not ok then return end
    for name in iter, state do
        if name:sub(1, 1) ~= "." then
            local path = dir .. "/" .. name
            local mode = lfs.attributes(path, "mode")
            if mode == "directory" then
                -- Kaft's own folder, its per-book settings and the Kindle's folders hold no books.
                if depth < MAX_DEPTH and not OWN_FOLDERS[name] and not name:match("%.sdr$")
                    and not (KINDLE_FOLDERS[name] and Device:isKindle() and dir == Device.home_dir) then
                    scan(path, depth + 1, out)
                end
            elseif mode == "file" and Books.isBook(name) then
                table.insert(out, path)
            end
        end
    end
end

-- What each folder held when it was last read: its time, its books and its folders.
-- A folder's time changes when something is added, removed or renamed in it.
local folders = {}

local function readFolder(dir, depth, mtime)
    local entry = { mtime = mtime, files = {}, dirs = {} }
    local ok, iter, state = pcall(lfs.dir, dir)
    if ok then
        for name in iter, state do
            if name:sub(1, 1) ~= "." then
                local path = dir .. "/" .. name
                local mode = lfs.attributes(path, "mode")
                if mode == "directory" then
                    if depth < MAX_DEPTH and not OWN_FOLDERS[name] and not name:match("%.sdr$")
                        and not (KINDLE_FOLDERS[name] and Device:isKindle() and dir == Device.home_dir) then
                        table.insert(entry.dirs, path)
                    end
                elseif mode == "file" and Books.isBook(name) then
                    table.insert(entry.files, path)
                end
            end
        end
    end
    -- Some cards keep time in steps of 2 seconds: a folder that changed just now is read again next time.
    if mtime and mtime < os.time() - 2 then folders[dir] = entry else folders[dir] = nil end
    return entry
end

-- Same books as scan, but only folders that changed since the last time are read again.
local function scanKnown(dir, depth, out)
    local mtime = lfs.attributes(dir, "modification")
    if not mtime then return end
    local entry = folders[dir]
    if not entry or entry.mtime ~= mtime then entry = readFolder(dir, depth, mtime) end
    for _, f in ipairs(entry.files) do table.insert(out, f) end
    for _, d in ipairs(entry.dirs) do scanKnown(d, depth + 1, out) end
end

--- Whether every book under a folder is in this folder inside it.
function Books.allIn(dir, folder)
    local files = {}
    scan(dir, 0, files)
    for _, file in ipairs(files) do
        if file:sub(1, #folder + 1) ~= folder .. "/" then return false end
    end
    return true
end

local infos = {}

--- Whether the library shows the title and author a book gives itself, or only its file name.
function Books.usesMetadata()
    return G_reader_settings:nilOrTrue("kaft_book_metadata")
end

function Books.setUsesMetadata(on)
    G_reader_settings:saveSetting("kaft_book_metadata", on)
    infos = {}
end

-- The title someone gave a book in Kaft, if any.
local function givenTitle(file)
    local DocSettings = require("docsettings")
    local path = DocSettings:findCustomMetadataFile(file)
    local custom = path and DocSettings.openSettingsFile(path):readSetting("custom_props")
    return custom and custom.title
end

-- Title and author as Books.info has them: the file name, unless book metadata is used and has them.
-- A title given in Kaft counts either way.
local function titleOf(file, info)
    local _, name = util.splitFilePathName(file)
    local title = util.splitFileNameSuffix(name)
    local author
    if info and not info.ignore_meta and Books.usesMetadata() then
        if info.title then title = info.title end
        if info.authors then author = info.authors:gsub("\n", ", ") end
    else
        title = givenTitle(file) or title
    end
    return title, author
end

-- Whether the cover cache has read the book, so what it says can be kept.
local function settled(info)
    return info and info.cover_fetched and (info.in_progress or 0) == 0
end

--- Title, author and cover state of a book. full: everything the cover cache knows, read afresh.
function Books.info(file, full)
    if infos[file] and not full then return infos[file] end
    local bim = bookInfoManager()
    local info = bim and bim:getBookInfo(file, false)
    local title, author = titleOf(file, info)
    local book = { title = title, author = author, raw = info }
    -- Keep it only once the cover cache has read the book: until then the file name stands in.
    if settled(info) then infos[file] = book end
    return book
end

--- The ISBN out of what a book says about itself: one identifier per line, "ISBN:978..." or only the number.
function Books.isbn(identifiers)
    for line in (identifiers or ""):gmatch("[^\n]+") do
        local digits = line:gsub("^.*:", ""):gsub("[%s-]", "")
        if digits:match("^97[89]%d%d%d%d%d%d%d%d%d%d$") or line:lower():find("isbn") and digits:match("^%d%d%d%d%d%d%d%d%d[%dXx]$") then
            return digits
        end
    end
end

-- Reads the titles of every book the cover cache knows in one query, instead of one query per book.
local function readAllInfos(files)
    local missing = false
    for _, f in ipairs(files) do
        if not infos[f] then missing = true break end
    end
    local bim = missing and bookInfoManager()
    if not bim then return end
    local ok, err = pcall(function()
        bim:openDbConnection()
        local res = bim.db_conn:exec(
            "SELECT directory || filename, title, authors, ignore_meta, in_progress, cover_fetched, series, series_index"
            .. " FROM bookinfo;")
        if not res then return end
        for i = 1, #res[1] do -- paths are never empty
            local file = res[1][i]
            if file and not infos[file] then
                local info = { title = res[2][i], authors = res[3][i], ignore_meta = res[4][i],
                    in_progress = tonumber(res[5][i]), cover_fetched = res[6][i],
                    series = res[7][i], series_index = tonumber(res[8][i]) }
                if settled(info) then
                    local title, author = titleOf(file, info)
                    infos[file] = { title = title, author = author, raw = info }
                end
            end
        end
    end)
    if not ok then logger.warn("Kaft: could not read the cover cache:", err) end
end

--- Forgets what was read about books and folders, after they changed outside the library.
function Books.changed()
    folders, infos = {}, {}
end

-- Every book: in the books folder, or opened from elsewhere.
local function findAll()
    local files, seen = {}, {}
    local home = Books.home()
    if home then scanKnown(home, 0, files) end
    for _, f in ipairs(files) do seen[f] = true end
    -- Books opened from elsewhere belong to the library too.
    local opened, help = {}, (ffiUtil.realpath(DataStorage:getDataDir()) or "") .. "/help/"
    for _, item in ipairs(require("readhistory").hist) do
        local f = item.file and ffiUtil.realpath(item.file)
        if f and f:sub(1, #help) ~= help then
            opened[f] = item.time
            if not seen[f] and Books.isBook(f) then
                seen[f] = true
                table.insert(files, f)
            end
        end
    end
    return files, opened
end

local natural = sort.natsort_cmp()
local function byTitle(a, b)
    if a.title == b.title then return a.file < b.file end
    return natural(a.title, b.title)
end

-- Series named only in the title, as stores often do: "Title (Series Book 3)", "Title (Series, #3)".
local TITLE_SERIES = {
    "%(([^()]-),? [Bb]ook (%d+%.?%d*)%)%s*$",
    "%(([^()]-),? #(%d+%.?%d*)%)%s*$",
    "%[([^%[%]]-),? [Bb]ook (%d+%.?%d*)%]%s*$",
    "%[([^%[%]]-),? #(%d+%.?%d*)%]%s*$",
}

local function seriesInTitle(title)
    if type(title) ~= "string" then return end
    for _i, pattern in ipairs(TITLE_SERIES) do
        local name, number = title:match(pattern)
        if name then
            name = util.trim(name)
            if name ~= "" then return name, tonumber(number) end
        end
    end
end

-- The series a book belongs to and its number in it, as its metadata says, else as its title says.
local function seriesOf(info)
    local raw = info.raw
    if not raw or raw.ignore_meta then return end
    if type(raw.series) == "string" then
        local name = util.trim(raw.series)
        if name ~= "" then return name, raw.series_index end
        return -- taken out of its series by hand: the title no longer counts
    end
    return seriesInTitle(raw.title)
end

-- Books of one series by their number in it; books without a number go last.
local function bySeriesIndex(a, b)
    if a.series_index and b.series_index then
        if a.series_index ~= b.series_index then return a.series_index < b.series_index end
    elseif a.series_index or b.series_index then
        return a.series_index ~= nil
    end
    return byTitle(a, b)
end

-- A shelf where the books of every series with more than one book on the device stand together as one entry.
local function groupSeries(shelf, series)
    local out, entries = {}, {}
    for _i, book in ipairs(shelf) do
        local all = book.series and series[book.series]
        if all and #all > 1 then
            local entry = entries[book.series]
            if not entry then
                entry = { series = book.series, title = book.series, author = all[1].author, books = {},
                    all = all, total = #all, time = 0 }
                entries[book.series] = entry
                table.insert(out, entry)
            end
            table.insert(entry.books, book)
            entry.time = math.max(entry.time, book.time)
        else
            table.insert(out, book)
        end
    end
    for _name, entry in pairs(entries) do
        table.sort(entry.books, bySeriesIndex)
        entry.file = entry.books[1].file
        entry.count = #entry.books
    end
    return out
end

--- How a book's number in its series reads: 2, or 1.5.
function Books.seriesNumber(index)
    if not index then return end
    if index == math.floor(index) then return tostring(math.floor(index)) end
    return string.format("%.1f", index)
end

--- Sorts every book into reading, unread and finished. Hidden ones only count.
-- Unread and Finished hold one entry per series (series, books, total, count) next to single books.
-- series: every book of each series on the device, in order.
function Books.load()
    local files, opened = findAll()
    readAllInfos(files)
    local shelves = { reading = {}, unread = {}, finished = {}, count = #files, series = {} }
    local hidden = Hidden.all() -- by real path, as found here
    for _, f in ipairs(files) do
        if hidden[f] then goto continue end
        local status = BookList.getBookStatus(f)
        local info = Books.info(f)
        local book = { title = info.title, author = info.author, raw = info.raw, file = f, time = opened[f] or 0,
            status = status }
        book.series, book.series_index = seriesOf(info)
        if book.series then
            local all = shelves.series[book.series] or {}
            shelves.series[book.series] = all
            table.insert(all, book)
        end
        if status == "complete" then
            table.insert(shelves.finished, book)
        elseif status == "new" then
            table.insert(shelves.unread, book)
        else
            local progress = BookList.getBookInfo(f)
            book.percent, book.pages = progress.percent_finished or 0, progress.pages
            table.insert(shelves.reading, book)
        end
        ::continue::
    end
    local function byTime(a, b)
        if a.time == b.time then return byTitle(a, b) end
        return a.time > b.time
    end
    for _name, all in pairs(shelves.series) do
        table.sort(all, bySeriesIndex)
    end
    shelves.unread = groupSeries(shelves.unread, shelves.series)
    shelves.finished = groupSeries(shelves.finished, shelves.series)
    table.sort(shelves.reading, byTime)
    table.sort(shelves.finished, byTime)
    table.sort(shelves.unread, byTitle)
    return shelves
end

--- The unread books after this one in its folder, by file name: at most `count`, without hidden ones.
function Books.nextInFolder(file, count)
    file = ffiUtil.realpath(file) or file
    local dir, current = file:match("^(.*)/([^/]+)$")
    local names, hidden = {}, Hidden.all()
    local ok, iter, state = pcall(lfs.dir, dir)
    if not ok then return {} end
    for name in iter, state do
        local path = dir .. "/" .. name
        if name:sub(1, 1) ~= "." and Books.isBook(name) and not hidden[path] and natural(current, name)
            and lfs.attributes(path, "mode") == "file" then
            table.insert(names, name)
        end
    end
    table.sort(names, natural)
    local books = {}
    for _i, name in ipairs(names) do
        if #books == count then break end
        local path = dir .. "/" .. name
        if BookList.getBookStatus(path) == "new" then
            local info = Books.info(path)
            table.insert(books, { file = path, title = info.title, author = info.author })
        end
    end
    return books
end

--- Hidden books that are on the device, by title.
function Books.hidden()
    local books = {}
    for file in pairs(Hidden.all()) do
        if lfs.attributes(file, "mode") == "file" then
            local info = Books.info(file)
            table.insert(books, { title = info.title, author = info.author, raw = info.raw, file = file })
        end
    end
    table.sort(books, byTitle)
    return books
end

-- Covers --------------------------------------------------------------------

local MAX_COVERS = 48
local MAX_TRIES = 3
local covers, order = {}, {}
local wanted, tried = {}, {}

--- Size covers are stored at: enough to fill the front cover of the Reading tab without
-- enlarging, also for covers that are a little wider or taller than 2:3.
function Books.coverSpecs()
    local h = math.floor(math.min(Screen:getWidth(), Screen:getHeight()) * Books.FRONT_COVER * 1.5)
    return { max_cover_w = h, max_cover_h = math.ceil(h * 1.1) }
end

-- Whether the cover cache still has to read this book, or has too small a cover.
local function incomplete(bim, info)
    return not info or (info.in_progress or 0) > 0 or not info.cover_fetched
        or (info.has_cover and bim.isCachedCoverInvalid(info, Books.coverSpecs())) or false
end

-- Drops the drawn covers of a book, and what was read about it.
local function drop(file)
    infos[file] = nil
    for key, bb in pairs(covers) do
        if key:sub(1, #file + 1) == file .. "\n" then
            bb:free()
            covers[key] = nil
            util.arrayRemove(order, function(t, i) return t[i] ~= key end)
        end
    end
end

--- Reads a book's title, author and cover again next time, after it was open.
function Books.reread(file)
    drop(ffiUtil.realpath(file) or file)
end

function Books.forget(file)
    drop(file)
    tried[file] = nil
    wanted[file] = nil
    -- A scan that was about to read this book stops there: look at the rest of it again.
    if Books.fetching then Books.interrupted = true end
end

--- Sharpens a gray image that was enlarged, without going past the tones around each pixel by much.
function Books.sharpen(bb)
    if bb:getType() ~= Blitbuffer.TYPE_BB8 or bb:getRotation() ~= 0 then return end
    local w, h, stride = bb:getWidth(), bb:getHeight(), tonumber(bb.stride)
    local data = ffi.cast("uint8_t *", bb.data)
    local src = ffi.new("uint8_t[?]", stride * h)
    ffi.copy(src, data, stride * h)
    local R = 2
    for y = R, h - 1 - R do
        local row = y * stride
        for x = R, w - 1 - R do
            local i = row + x
            local a, b, c, d = src[i - R], src[i + R], src[i - R * stride], src[i + R * stride]
            local v = src[i] + (4 * src[i] - a - b - c - d) * 0.3
            local lo = math.min(a, b, c, d, src[i]) - 12
            local hi = math.max(a, b, c, d, src[i]) + 12
            data[i] = math.max(0, math.min(255, math.max(lo, math.min(hi, v))))
        end
    end
end

--- Cover filling w x h, cropped to fit. nil, "pending" or nil, "none" without one.
function Books.cover(file, w, h, fade)
    local key = table.concat({ file, w, h, fade or 0 }, "\n")
    local bb = covers[key]
    if bb then return bb end
    local bim = bookInfoManager()
    if not bim then return nil, "none" end
    local info = bim:getBookInfo(file, true)
    if incomplete(bim, info) then
        if (tried[file] or 0) < MAX_TRIES then wanted[file] = true end
        if not (info and info.cover_bb) then
            return nil, wanted[file] and "pending" or "none"
        end
    end
    local src = info.cover_bb
    if not src then return nil, "none" end
    local sw, sh = src:getWidth(), src:getHeight()
    local zoom = math.max(w / sw, h / sh)
    local tw, th = math.max(w, math.ceil(sw * zoom)), math.max(h, math.ceil(sh * zoom))
    local scaled = RenderImage:scaleBlitBuffer(src, tw, th, true)
    bb = Blitbuffer.new(w, h, scaled:getType())
    bb:blitFrom(scaled, 0, 0, math.floor((tw - w) / 2), math.floor((th - h) / 2), w, h)
    scaled:free()
    if zoom > 1.05 then Books.sharpen(bb) end
    if fade then bb:lightenRect(0, 0, w, h, fade) end
    covers[key] = bb
    table.insert(order, key)
    if #order > MAX_COVERS then
        local old = table.remove(order, 1)
        if covers[old] then
            covers[old]:free()
            covers[old] = nil
        end
    end
    return bb
end

--- The covers of a series' first three books stacked in a w by h box: book 1 in front at the bottom right,
-- book 2 behind it, book 3 at the back. A series of two leaves the back place empty.
-- step: how far each cover sits from the one behind it, across; down it is half as much again.
function Books.drawStack(bb, books, x, y, w, h, step, radius)
    local cw, ch = w - 2 * step, h - 3 * step
    for k = 0, 2 do
        local book = books[3 - k]
        if book then
            Books.drawCover(bb, book.file, x + k * step, y + math.floor(k * step * 1.5), cw, ch, radius)
        end
    end
end

--- Draws a book's cover; without one a plate with a clock (still being read) or the Kaft logo (no cover).
function Books.drawCover(bb, file, x, y, w, h, radius, fade)
    local img, why = Books.cover(file, w, h, fade)
    if img then
        Kit.roundedImage(bb, img, x, y, radius)
        bb:paintBorder(x, y, w, h, 1, Kit.TRACK, px(radius), true)
        return
    end
    Kit.plate(bb, x, y, w, h, radius, Kit.PLATE)
    local size = h > px(120) and 48 or 18
    Kit.icon(bb, why == "pending" and "time" or "logo", x + (w - px(size)) / 2, y + (h - px(size)) / 2, size,
        fade and Kit.TERTIARY or Kit.SECONDARY)
end

local waiting = {} -- screens to redraw when the books being read are done

--- Reads the books that were drawn without a cover, then calls `done`.
-- Asked while it is busy, it calls `done` too when it gets to those books.
function Books.fetchWanted(done)
    local bim = bookInfoManager()
    if not bim or not next(wanted) then return end
    if done then waiting[done] = true end
    if Books.fetching then return end
    Books.fetching = true
    local batch = {}
    local function finish(changed)
        Books.fetching = false
        local callbacks = waiting
        waiting = {}
        if changed then
            -- Each screen redraws, and asks again for covers it still lacks.
            for callback in pairs(callbacks) do callback() end
        else
            waiting = callbacks
        end
        -- Books that were asked for meanwhile, or that did not fit this batch.
        if next(wanted) then Books.fetchWanted() end
    end
    local function start()
        -- Starting now would stop what the file browser is reading.
        if bim:isExtractingInBackground() then
            UIManager:scheduleIn(0.5, start)
            return
        end
        local ready = {}
        for file in pairs(wanted) do
            if incomplete(bim, bim:getBookInfo(file, false)) then
                table.insert(batch, { filepath = file, cover_specs = Books.coverSpecs() })
                if #batch == 6 then break end
            else -- the file browser read it meanwhile
                table.insert(ready, file)
            end
        end
        for _, file in ipairs(ready) do
            wanted[file] = nil
            drop(file)
        end
        for _, b in ipairs(batch) do
            wanted[b.filepath] = nil
            tried[b.filepath] = (tried[b.filepath] or 0) + 1
        end
        if #batch > 0 and bim:extractInBackground(batch) then
            UIManager:scheduleIn(0.5, Books.pollFetch)
        else
            finish(#ready > 0)
        end
    end
    function Books.pollFetch()
        if bim:isExtractingInBackground() then
            UIManager:scheduleIn(0.5, Books.pollFetch)
        else
            for _, b in ipairs(batch) do drop(b.filepath) end
            if Books.interrupted then
                Books.interrupted = nil
                for _, b in ipairs(batch) do tried[b.filepath] = nil end
            end
            finish(true)
        end
    end
    start()
end

-- Changes -------------------------------------------------------------------

--- The series a book is in and its number there, if any.
function Books.series(file)
    return seriesOf(Books.info(file))
end

--- Every series on the device, by name, with the numbers its books have (taken) and the highest one (last).
function Books.seriesList()
    local list = {}
    for name, all in pairs(Books.load().series) do
        local last, taken = 0, {}
        for _i, book in ipairs(all) do
            if book.series_index then
                last = math.max(last, book.series_index)
                taken[book.series_index] = true
            end
        end
        table.insert(list, { name = name, last = math.max(math.floor(last), #all), taken = taken })
    end
    table.sort(list, function(a, b) return natural(a.name, b.name) end)
    return list
end

-- Changes what Kaft shows of a book, not the file: change(custom, original) edits the custom values.
-- Kept as KOReader's own custom metadata, so Book information shows it too.
local function customize(file, change)
    local DocSettings = require("docsettings")
    local BookInfo = require("apps/filemanager/filemanagerbookinfo")
    local bim = bookInfoManager()
    local path = DocSettings:findCustomMetadataFile(file)
    local settings = DocSettings.openSettingsFile(path)
    if not path then
        -- A copy of what the book itself says, as KOReader keeps it.
        local raw = bim and bim:getBookInfo(file, false) or {}
        local original = { pages = raw.pages }
        for _i, key in ipairs(BookInfo.props) do original[key] = raw[key] end
        settings:saveSetting("doc_props", original)
    end
    local original = settings:readSetting("doc_props") or {}
    local custom = settings:readSetting("custom_props", {})
    change(custom, original)
    if next(custom) == nil then
        if settings.sidecar_file then
            os.remove(settings.sidecar_file)
            DocSettings.removeSidecarDir(util.splitFilePathName(settings.sidecar_file))
        end
    else
        settings:flushCustomMetadata(file)
    end
    if bim then
        local props = BookInfo.extendProps(original, file)
        bim:setBookInfoProperties(file, { title = props.title or false, series = props.series or false,
            series_index = props.series_index or false })
    end
    infos[file] = nil
end

--- Puts a book in a series at a number, or takes it out (name nil).
function Books.setSeries(file, name, index)
    customize(file, function(custom, original)
        if name then
            custom.series, custom.series_index = name, index
        elseif original.series or seriesInTitle(custom.title or original.title) then
            custom.series, custom.series_index = "", nil -- blank hides what the book says
        else
            custom.series, custom.series_index = nil, nil
        end
    end)
end

--- Shows a book under another title; an empty one brings back its own.
function Books.setTitle(file, title)
    local series, index = Books.series(file)
    customize(file, function(custom, original)
        custom.title = title ~= "" and title ~= original.title and title or nil
        -- A series that was read from the old title stays.
        if series and not custom.series and not original.series then
            custom.series, custom.series_index = series, index
        end
    end)
end

--- status: "complete", or "new" for the Unread shelf; the place in the book is kept.
function Books.setStatus(file, status)
    local DocSettings = require("docsettings")
    local settings = DocSettings:open(file)
    local summary = settings:readSetting("summary") or {}
    local finished = summary.status == "complete"
    summary.status = status
    filemanagerutil.saveSummary(settings, summary)
    BookList.setBookInfoCache(file, settings)
    if finished ~= (status == "complete") then
        UIManager:broadcastEvent(Event:new("BookChanged", file, { finished = not finished })) -- for progress sync
    end
end

--- The reader's own rating of a book: 0.5 to 5 stars in half steps, nil without one.
function Books.rating(file)
    local rating = BookList.getBookInfo(file).rating
    return rating and rating > 0 and rating or nil
end

--- Kept where KOReader keeps its whole stars. rating: 0.5 to 5, or nil to remove it.
-- doc_settings: those of the open book, which would write over a second copy when it closes.
function Books.setRating(file, rating, doc_settings)
    local DocSettings = require("docsettings")
    local unread = not doc_settings and BookList.getBookStatus(file) == "new"
    local settings = doc_settings or DocSettings:open(file)
    local summary = settings:readSetting("summary") or {}
    summary.rating = rating
    if unread then summary.status = "new" end -- a rating alone does not start the book
    filemanagerutil.saveSummary(settings, summary)
    BookList.setBookInfoCacheProperty(file, "rating", rating)
    UIManager:broadcastEvent(Event:new("BookChanged", file, { rating = rating or false })) -- for progress sync
end

return Books
