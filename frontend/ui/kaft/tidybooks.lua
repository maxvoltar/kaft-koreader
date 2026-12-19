--[[--
Moves books that lie loose on the Kindle's top level into a books folder, once.

Progress, highlights, the reading order, collections and hidden books follow them.
]]

local Books = require("ui/kaft/books")
local DocSettings = require("docsettings")
local ReadCollection = require("readcollection")
local ReadHistory = require("readhistory")
local ffiUtil = require("ffi/util")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local util = require("util")

local TidyBooks = {}

local DONE = "kaft_books_tidied"

function TidyBooks.run(root)
    if G_reader_settings:isTrue(DONE) then return end
    root = ffiUtil.realpath(root)
    if not root then return end
    local folder = root .. "/books"

    local loose = {}
    for name in lfs.dir(root) do
        -- Text files at the top level may belong to the Kindle or its tools.
        if name:sub(1, 1) ~= "." and Books.isBook(name) and not name:lower():match("%.txt$")
            and lfs.attributes(root .. "/" .. name, "mode") == "file" then
            table.insert(loose, name)
        end
    end
    if #loose > 0 and not util.makePath(folder) then return end
    for _, name in ipairs(loose) do
        local from, to = root .. "/" .. name, folder .. "/" .. name
        if lfs.attributes(to, "mode") then
            logger.warn("Kaft: already in the books folder, left alone:", from)
        else
            local ok, err = os.rename(from, to)
            if ok then
                DocSettings.updateLocation(from, to)
                ReadHistory:updateItem(from, to) -- hidden books too
                ReadCollection:updateItem(from, to)
                if G_reader_settings:readSetting("lastfile") == from then
                    G_reader_settings:saveSetting("lastfile", to)
                end
            else
                logger.warn("Kaft: could not move", from, err)
            end
        end
    end

    -- Look for books in that folder only, unless some are elsewhere.
    if #loose > 0 and Books.home() == root and Books.allIn(root, folder) then
        G_reader_settings:saveSetting("home_dir", folder)
    end
    G_reader_settings:makeTrue(DONE)
    G_reader_settings:flush()
end

return TidyBooks
