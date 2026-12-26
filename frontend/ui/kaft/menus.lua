--[[--
Shows KOReader's own menu items as Kaft lists. Kaft picks the few it offers; the others keep their values.
]]

local InfoMessage = require("ui/widget/infomessage")
local MenuSorter = require("ui/menusorter")
local UIManager = require("ui/uimanager")
local _ = require("gettext")

local Menus = {}

-- Stands in for the TouchMenu that menu items talk to.
local function instance(page, item_table, on_close)
    return setmetatable({
        item_table = item_table,
        item_table_stack = {},
        page = 1,
        show_parent = page,
        dimen = page.dimen,
        updateItems = function() if not page.closed then page:refresh() end end,
        backToUpperMenu = function() page:back() end,
        closeMenu = function()
            if not page.closed then page:close() end
            if on_close then on_close() end
        end,
        onClose = function(this) this.closeMenu() end,
    }, { __index = function() return nil end })
end

local function itemText(item)
    local text = item.text_func and item.text_func() or item.text or ""
    return (text:gsub("^%s+", ""))
end

-- "Name: value" becomes a label with its value at the right.
local function split(text)
    local label, value = text:match("^(.-[^%s]):%s+([^\n]+)$")
    if label and #label < 60 then return label, value end
    return text
end

local function isEnabled(item)
    if item.enabled_func then return item.enabled_func() and true or false end
    return item.enabled ~= false
end

-- A submenu with items marked kaft_keep shows only those.
local function kept(items)
    if not items then return end
    local short = {}
    for _i, item in ipairs(items) do
        if item.kaft_keep then table.insert(short, item) end
    end
    return #short > 0 and short or items
end

local function row(page, item, item_table, on_close)
    local label, value = split(itemText(item))
    local r = { text = label, value = value, disabled = not isEnabled(item) }
    local checked
    if item.checked_func then checked = item.checked_func() and true or false
    elseif item.checked ~= nil then checked = item.checked and true or false end
    local has_sub = item.sub_item_table or item.sub_item_table_func
    if checked ~= nil then
        if has_sub then
            r.value = r.value or (checked and _("On") or _("Off"))
        elseif item.radio then
            r.radio = checked
        else
            r.toggle = checked
        end
    end
    local menu = instance(page, item_table, on_close)
    r.tap = function()
        local sub = kept(item.sub_item_table_func and item.sub_item_table_func(menu) or item.sub_item_table)
        if sub then
            if #sub > 0 then page:push(Menus.level(label, item, on_close)) end
            return
        end
        local callback = item.callback_func and item.callback_func() or item.callback
        if not callback then return end
        callback(menu)
        if item.radio then -- chosen: back to the setting it belongs to
            if not page.closed then page:back() end
        elseif item.checked or item.checked_func then
            if not (item.check_callback_updates_menu or item.check_callback_closes_menu) then menu.updateItems() end
        elseif not item.keep_menu_open then
            menu.closeMenu()
        end
    end
    r.hold = function()
        local callback = item.hold_callback_func and item.hold_callback_func() or item.hold_callback
        if callback then
            if item.hold_keep_menu_open == false then menu.closeMenu() end
            callback(menu, item)
            return
        end
        local help = item.help_text_func and item.help_text_func(menu) or item.help_text
        if help then UIManager:show(InfoMessage:new{ text = help, show_icon = false }) end
    end
    return r
end

--- Rows for a list of menu items.
function Menus.rows(page, items, on_close)
    local rows = {}
    for _i, item in ipairs(items) do
        if itemText(item) ~= "" then
            table.insert(rows, row(page, item, items, on_close))
        end
    end
    return rows
end

--- Page level for a menu item with a submenu (or for a plain list of items).
function Menus.level(title, source, on_close)
    return {
        title = title,
        rows = function(page)
            local items = source.sub_item_table_func and source.sub_item_table_func() or source.sub_item_table
            items = kept(items) or source
            return Menus.rows(page, items, on_close)
        end,
    }
end

--- Items with these ids; a submenu given as "id/*" is opened up into its items,
-- and as "id/+" into only those marked kaft_keep.
function Menus.pick(tabs, ids)
    local items = {}
    for _i, id in ipairs(ids) do
        local open = id:match("^(.*)/[*+]$")
        local item = MenuSorter:findById(tabs, open or id)
        if item and open then
            local all = id:sub(-1) == "*"
            for _j, sub in ipairs(item.sub_item_table or {}) do
                if all or sub.kaft_keep then table.insert(items, sub) end
            end
        elseif item then
            table.insert(items, item)
        end
    end
    return items
end

return Menus
