--[[--
The table of contents of an EPUB, read from the file itself.

The book engine only knows it after laying out the whole book, which takes seconds for a book that was never opened.
This gives the same entries: from the EPUB 3 navigation document, or else from the NCX.
]]

local Archiver = require("ffi/archiver")
local util = require("util")

local Contents = {}

local function plain(text)
    return util.trim(util.htmlEntitiesToUtf8((text:gsub("<[^>]*>", ""))):gsub("%s+", " "))
end

local function attribute(tag, name)
    return tag:match("%s" .. name .. "%s*=%s*\"([^\"]*)\"") or tag:match("%s" .. name .. "%s*=%s*'([^']*)'")
end

-- Every tag with the text that follows it. Names come without their namespace.
local function tags(xml)
    return xml:gsub("<!%-%-.-%-%->", ""):gmatch("<(/?)([^%s/>]+)([^>]*)>([^<]*)")
end

local function localName(name) return name:match("[^:]+$") end

--- The entries of a navigation document's "toc", or nil if it has none. A heading without a link counts too.
function Contents.fromNav(xml)
    local list, depth, title, inside
    for close, name, rest, text in tags(xml) do
        name = localName(name)
        if name == "nav" then
            if inside then break end
            inside = close == "" and (" " .. (attribute(rest, "epub:type") or "") .. " "):find(" toc ", 1, true)
            if inside then list, depth = {}, 0 end
        elseif inside then
            if name == "ol" then
                depth = depth + (close == "" and 1 or -1)
            elseif depth > 0 and (name == "a" or name == "span") and not (title and title.name ~= name) then
                if close == "" then
                    title = title or { name = name, level = 0, text = "" }
                    title.level = title.level + 1
                elseif title then
                    title.level = title.level - 1
                    if title.level == 0 then
                        table.insert(list, { title = plain(title.text), depth = depth })
                        title = nil
                    end
                end
            end
            if title then title.text = title.text .. text end
        end
    end
    return list
end

--- The entries of an NCX, or nil if it has none.
function Contents.fromNcx(xml)
    local list, depth, entry = {}, 0, nil
    for close, name, _rest, text in tags(xml) do
        name = localName(name)
        if name == "navPoint" then
            depth = depth + (close == "" and 1 or -1)
            if close == "" then
                entry = { title = "", depth = depth }
                table.insert(list, entry)
            end
        elseif name == "text" and close == "" and depth > 0 and entry then
            entry.title = plain(text)
            entry = nil
        end
    end
    return #list > 0 and list or nil
end

-- A link in the file at `from`, as a path in the archive.
local function resolve(from, href)
    local parts = {}
    for part in ((from:match("^.*/") or "") .. util.htmlEntitiesToUtf8(href)):gmatch("[^/]+") do
        if part == ".." then table.remove(parts) elseif part ~= "." then table.insert(parts, part) end
    end
    return table.concat(parts, "/")
end

local function read(archive)
    local function get(path)
        return archive:extractToMemory(util.urlDecode(path)) or archive:extractToMemory(path)
    end
    local container = get("META-INF/container.xml")
    local root = container and container:match("<[%w:]*rootfile%s[^>]*>")
    local package_path = root and attribute(root, "full%-path")
    local package = package_path and get(package_path)
    if not package then return end
    local nav, ncx
    for close, name, rest in tags(package) do
        if close == "" and localName(name) == "item" then
            local href = attribute(rest, "href")
            if (" " .. (attribute(rest, "properties") or "") .. " "):find(" nav ", 1, true) then nav = nav or href end
            if attribute(rest, "media%-type") == "application/x-dtbncx+xml" then ncx = ncx or href end
        end
    end
    local text = nav and get(resolve(package_path, nav))
    local list = text and Contents.fromNav(text)
    if list and #list > 0 then return list end
    text = ncx and get(resolve(package_path, ncx))
    return text and Contents.fromNcx(text) or {}
end

--- { { title, depth }, ... }, empty for a book without a table of contents, or nil if this can't read the file.
function Contents.read(file)
    if not file:lower():match("%.epub3?$") then return end
    local archive = Archiver.Reader:new()
    if not archive:open(file) then return end
    for _entry in archive:iterate() do end -- the archive learns its files on the way
    local ok, list = pcall(read, archive)
    archive:close()
    return ok and list or nil
end

return Contents
