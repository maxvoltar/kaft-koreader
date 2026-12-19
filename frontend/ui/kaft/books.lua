--[[--
The library's books: which there are, how far along they are, and their covers.

Titles and covers come from the Cover Browser plugin's cache, so books it
already knows show at once and others are read in the background.
]]

local BookList = require("ui/widget/booklist")
local DataStorage = require("datastorage")
local Device = require("device")
local Kit = require("ui/kaft/kit")
local RenderImage = require("ui/renderimage")
local UIManager = require("ui/uimanager")
local ffiUtil = require("ffi/util")
local filemanagerutil = require("apps/filemanager/filemanagerutil")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local sort = require("sort")
local util = require("util")
local px = Kit.px

local Books = {}

local EXTENSIONS = {}
for ext in ("epub epub3 pdf mobi azw azw3 prc pdb fb2 fb3 cbz cbr cbt cb7 djvu djv txt md doc docx rtf odt chm xps"):gmatch("%S+") do
    EXTENSIONS[ext] = true
end
local MAX_DEPTH = 8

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

function Books.home()
    local dir = G_reader_settings:readSetting("home_dir")
    if not dir then
        dir = filemanagerutil.getDefaultDir()
        -- A Kindle keeps its books in documents, next to folders of its own.
        if Device:isKindle() and lfs.attributes(dir .. "/documents", "mode") == "directory" then
            dir = dir .. "/documents"
        end
    end
    return ffiUtil.realpath(dir)
end

local function scan(dir, depth, out)
    local ok, iter, state = pcall(lfs.dir, dir)
    if not ok then return end
    for name in iter, state do
        if name:sub(1, 1) ~= "." then
            local path = dir .. "/" .. name
            local mode = lfs.attributes(path, "mode")
            if mode == "directory" then
                -- KOReader's own folder and its per-book settings hold no books.
                if depth < MAX_DEPTH and name ~= "koreader" and not name:match("%.sdr$") then
                    scan(path, depth + 1, out)
                end
            elseif mode == "file" and Books.isBook(name) then
                table.insert(out, path)
            end
        end
    end
end

--- Title, author and cover state of a book.
function Books.info(file)
    local bim = bookInfoManager()
    local info = bim and bim:getBookInfo(file, false)
    local _, name = util.splitFilePathName(file)
    local title = util.splitFileNameSuffix(name)
    local author
    if info then
        if info.title and not info.ignore_meta then title = info.title end
        if info.authors and not info.ignore_meta then
            author = info.authors:gsub("\n", ", ")
        else
            author = nil
        end
    else
        author = nil
    end
    return { title = title, author = author, raw = info }
end

--- Sorts every book into reading, unread and finished.
function Books.load()
    local files, seen = {}, {}
    local home = Books.home()
    if home then scan(home, 0, files) end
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
    local shelves = { reading = {}, unread = {}, finished = {} }
    for _, f in ipairs(files) do
        local status = BookList.getBookStatus(f)
        local book = Books.info(f)
        book.file, book.time = f, opened[f] or 0
        if status == "complete" then
            table.insert(shelves.finished, book)
        elseif status == "new" then
            table.insert(shelves.unread, book)
        else
            local info = BookList.getBookInfo(f)
            book.percent, book.pages = info.percent_finished or 0, info.pages
            table.insert(shelves.reading, book)
        end
    end
    local natural = sort.natsort_cmp()
    local function byTitle(a, b)
        if a.title == b.title then return a.file < b.file end
        return natural(a.title, b.title)
    end
    local function byTime(a, b)
        if a.time == b.time then return byTitle(a, b) end
        return a.time > b.time
    end
    table.sort(shelves.reading, byTime)
    table.sort(shelves.finished, byTime)
    table.sort(shelves.unread, byTitle)
    shelves.count = #files
    return shelves
end

-- Covers --------------------------------------------------------------------

local MAX_COVERS = 48
local covers, order = {}, {}
local wanted, tried = {}, {}

function Books.forget(file)
    for key, bb in pairs(covers) do
        if key:sub(1, #file + 1) == file .. "\n" then
            bb:free()
            covers[key] = nil
            util.arrayRemove(order, function(t, i) return t[i] ~= key end)
        end
    end
    tried[file] = nil
    wanted[file] = nil
    -- A scan that was about to read this book stops there: look at the rest of it again.
    if Books.fetching then Books.interrupted = true end
end

--- Cover filling w x h, cropped to fit. nil, "pending" or nil, "none" without one.
function Books.cover(file, w, h, fade)
    local key = table.concat({ file, w, h, fade or 0 }, "\n")
    local bb = covers[key]
    if bb then return bb end
    local bim = bookInfoManager()
    if not bim then return nil, "none" end
    local info = bim:getBookInfo(file, true)
    local specs = { max_cover_w = px(260), max_cover_h = px(390) }
    if not info or (info.in_progress or 0) > 0 or not info.cover_fetched
            or (info.has_cover and bim.isCachedCoverInvalid(info, specs)) then
        if not tried[file] then wanted[file] = specs end
        if not (info and info.cover_bb) then
            return nil, (tried[file] and not wanted[file]) and "none" or "pending"
        end
    end
    local src = info.cover_bb
    if not src then return nil, "none" end
    local sw, sh = src:getWidth(), src:getHeight()
    local zoom = math.max(w / sw, h / sh)
    local tw, th = math.max(w, math.ceil(sw * zoom)), math.max(h, math.ceil(sh * zoom))
    local scaled = RenderImage:scaleBlitBuffer(src, tw, th, true)
    bb = require("ffi/blitbuffer").new(w, h, scaled:getType())
    bb:blitFrom(scaled, 0, 0, math.floor((tw - w) / 2), math.floor((th - h) / 2), w, h)
    scaled:free()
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

--- Draws a book's cover, or a plate with an icon while there is none.
function Books.drawCover(bb, file, x, y, w, h, radius, fade)
    local img, why = Books.cover(file, w, h, fade)
    if img then
        Kit.roundedImage(bb, img, x, y, radius)
        bb:paintBorder(x, y, w, h, 1, Kit.TRACK, px(radius), true)
        return
    end
    Kit.plate(bb, x, y, w, h, radius, Kit.PLATE)
    local size = h > px(120) and 48 or 18
    Kit.icon(bb, why == "pending" and "time" or "image", x + (w - px(size)) / 2, y + (h - px(size)) / 2, size,
        fade and Kit.TERTIARY or Kit.SECONDARY)
end

--- Reads the books that were drawn without a cover, then calls `done`.
function Books.fetchWanted(done)
    local bim = bookInfoManager()
    if Books.fetching or not bim or not next(wanted) then return end
    local batch = {}
    for file, specs in pairs(wanted) do
        table.insert(batch, { filepath = file, cover_specs = specs })
        tried[file] = true
        if #batch == 6 then break end
    end
    for _, b in ipairs(batch) do wanted[b.filepath] = nil end
    if not bim:extractInBackground(batch) then return end
    Books.fetching = true
    local function poll()
        if bim:isExtractingInBackground() then
            UIManager:scheduleIn(0.5, poll)
        else
            Books.fetching = false
            if Books.interrupted then
                Books.interrupted = nil
                for _, b in ipairs(batch) do tried[b.filepath] = nil end
            end
            done()
        end
    end
    UIManager:scheduleIn(0.5, poll)
end

-- Changes -------------------------------------------------------------------

function Books.setFinished(file, finished)
    local DocSettings = require("docsettings")
    local settings = DocSettings:open(file)
    local summary = settings:readSetting("summary") or {}
    summary.status = finished and "complete" or "reading"
    filemanagerutil.saveSummary(settings, summary)
    BookList.setBookInfoCache(file, settings)
end

return Books
