--[[--
Books kept out of the library. They stay on the device.
]]

local ffiUtil = require("ffi/util")

local Hidden = {}

local KEY = "kaft_hidden_books"

local function real(file) return ffiUtil.realpath(file) or file end

--- All hidden books, as { [file] = true }.
function Hidden.all()
    return G_reader_settings:readSetting(KEY) or {}
end

function Hidden.is(file)
    return Hidden.all()[real(file)] == true
end

function Hidden.set(file, hidden)
    local all = Hidden.all()
    all[real(file)] = hidden or nil
    G_reader_settings:saveSetting(KEY, all)
end

--- Follows a file or folder to its new place; without one it is gone.
function Hidden.moved(old, new)
    local changes = {}
    for file in pairs(Hidden.all()) do
        if file == old or file:sub(1, #old + 1) == old .. "/" then
            table.insert(changes, file)
        end
    end
    if #changes == 0 then return end
    local all = Hidden.all()
    for _, file in ipairs(changes) do
        all[file] = nil
        if new then all[new .. file:sub(#old + 1)] = true end
    end
    G_reader_settings:saveSetting(KEY, all)
end

return Hidden
