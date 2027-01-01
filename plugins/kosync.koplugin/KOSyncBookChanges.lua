--[[--
Kaft: finished marks and star ratings the sync server has not heard about yet.

One entry per book holds the latest of each; it stays until the server has taken it.
]]

local DataStorage = require("datastorage")
local Persist = require("persist")
local logger = require("logger")

local MAX_BOOKS = 50 -- the oldest is dropped first
local MAX_TRIES = 5

local BookChanges = {
    storage = Persist:new{ path = DataStorage:getSettingsDir() .. "/kosync_book_changes.lua", codec = "dump" },
}

--- The waiting changes, oldest first; none when they were made under another account.
function BookChanges:load(account)
    local data = self.storage:exists() and self.storage:load()
    return data and data.account == account and data.books or {}
end

function BookChanges:save(account, books)
    if #books == 0 then
        if self.storage:exists() then self.storage:delete() end
        return
    end
    local ok, err = self.storage:save({ account = account, books = books })
    if not ok then logger.warn("KOSync: could not keep the book changes:", err) end
end

--- change: { finished = true or false } or { rating = 0.5 to 5, or false without one }.
-- metadata: title, authors and isbn if known, or nil.
function BookChanges:note(account, document, metadata, change)
    local books = self:load(account)
    local book
    for _, entry in ipairs(books) do
        if entry.document == document then book = entry end
    end
    if not book then
        book = { document = document }
        table.insert(books, book)
        if #books > MAX_BOOKS then table.remove(books, 1) end
    end
    if metadata then book.title, book.authors, book.isbn = metadata.title, metadata.authors, metadata.isbn end
    for key, value in pairs(change) do book[key] = value end
    self:save(account, books)
end

--- Turning Wi-Fi on only for these changes: at most five sleeps in a row, until there is a new change.
function BookChanges:takeTry(account)
    if #self:load(account) == 0 then return false end
    local data = self.storage:load()
    data.tries = (data.tries or 0) + 1
    if data.tries > MAX_TRIES then return false end
    self.storage:save(data)
    return true
end

--- Sends what is waiting; what fails stays for the next time, unless the server refuses it.
-- client: a KOSyncClient. credentials: { username, userkey }. with_details: title and authors may go along.
function BookChanges:send(client, credentials, account, with_details)
    if self.sending then return end
    local books = self:load(account)
    if #books == 0 then return end
    local null = require("dkjson").null
    self.sending = true
    local sent = 0

    local function sendBook(book, done)
        local requests = {}
        if book.title and with_details then
            -- First, so that a book the server has never seen can be matched.
            table.insert(requests, { "update_documents",
                { items = {{ document = book.document, title = book.title, authors = book.authors, isbn = book.isbn }} } })
        end
        if book.finished ~= nil then
            -- null: the server goes back to telling the status from the place in the book.
            table.insert(requests, { "update_status",
                { document = book.document, status = book.finished and "finished" or null } })
        end
        if book.rating ~= nil then
            table.insert(requests, { "update_rating", { document = book.document, rating = book.rating or null } })
        end
        local function step(i)
            if not requests[i] then return done(true) end
            client:request(credentials, requests[i][1], requests[i][2], function(ok, refused)
                -- A refused change is dropped: it would hold up the books behind it each time.
                if ok or refused then step(i + 1) else done(false) end
            end)
        end
        step(1)
    end

    local function nextBook()
        local book = books[1]
        if not book then
            self.sending = nil
            return logger.info("KOSync: finished marks and ratings sent:", sent)
        end
        sendBook(book, function(ok)
            if not ok then
                self.sending = nil
                return logger.info("KOSync: finished marks and ratings sent:", sent, "waiting:", #books)
            end
            sent = sent + 1
            -- Read again: the book may have changed while the request was under way.
            local util = require("util")
            books = self:load(account)
            if books[1] and util.tableEquals(books[1], book) then
                table.remove(books, 1)
                self:save(account, books)
            end
            nextBook()
        end)
    end
    nextBook()
end

return BookChanges
