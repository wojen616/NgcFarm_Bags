local _, ns = ...
-- NgcFarm_Bags: an NgcFarm module that shows the backpack, the bags and the Reagent Bag in one window.
--   Core.lua      settings, bag ids, the order of the slots, Blizzard's sort
--   Slots.lua     the item buttons (Blizzard's own template, NgcFarm look)
--   Window.lua    the window, its layout and the bag events
--   Footer.lua    the bottom bar: bags put on, keyring, free slots, gold
--   Takeover.lua  opens this window in place of Blizzard's bags
--   UI.lua        the settings page in the NgcFarm window, module registration, chat commands
-- Checked against Blizzard's UI source of the client (wow-ui-source, branch forever, 1.60.1.71619).
--
-- "Organize by item type" is only where the slots are DRAWN (groups with a gap between them); each
-- button stays the button of its own real slot. This addon never moves an
-- item: no pick up, no swap, no sort of its own, so it cannot loop and cannot touch the Reagent Bag.
-- Items move only by the player's hand or by Blizzard's sort (the Sort button).
local B = {VERSION = '0.3.0'}
ns.B = B
_G.NgcFarmBags = B

local API = _G.NgcFarmAPI

local function readable(v) return not (type(issecretvalue) == 'function' and issecretvalue(v)) end
local function num(v) return readable(v) and type(v) == 'number' and v or nil end
B.Num = num
function B.Now() return GetTime and GetTime() or 0 end
function B.InCombat() return type(InCombatLockdown) == 'function' and InCombatLockdown() and true or false end
function B.Later(delay, fn)
    if C_Timer and C_Timer.After then C_Timer.After(delay, fn) else fn() end
end
function B.Say(msg)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage('|cffd9a06bBags|r: ' .. msg) end
end
function B.Sound(key)
    local id = type(SOUNDKIT) == 'table' and SOUNDKIT[key]
    if id and PlaySound then PlaySound(id) end
end

---------------------------------------------------------------------------------------------
-- Settings: NgcFarmDB.modules.bags (the NgcFarm module pattern), shared by the account.
-- A new switch needs only a line in DEFAULTS and one in UI.SETTINGS.
---------------------------------------------------------------------------------------------
B.DEFAULTS = {
    qualityBorders = true,      -- slot border in the item's quality colour
    organize = true,            -- show the regular bags by item type, in groups
    categoryGap = 'medium',     -- space between the groups: a key of B.GAPS
    replace = 'auto',           -- in place of Blizzard's bags: 'auto' (unless another bag addon runs), true, false
}
B.GAPS = {small = 6, medium = 12, large = 20}      -- on top of the space between slots
B.GAP_ORDER = {'small', 'medium', 'large'}
local fallback = {}
function B.DB()
    if API and API.DB then return API.DB('bags') end
    return fallback
end
function B.Get(key)
    local v = B.DB()[key]
    local d = B.DEFAULTS[key]
    if key == 'categoryGap' then return B.GAPS[v] and v or d end
    if type(v) == 'boolean' then return v end
    return d
end
local listeners = {}
function B.OnChange(fn) listeners[#listeners + 1] = fn end
function B.Notify(what)
    for _, fn in ipairs(listeners) do
        local ok, err = pcall(fn, what)
        if not ok then B.Say('|cffff5555' .. tostring(err) .. '|r') end
    end
end
function B.Set(key, value)
    if B.DEFAULTS[key] == nil then return end
    if key == 'categoryGap' then
        if not B.GAPS[value] then return end
        B.DB()[key] = value
    else B.DB()[key] = value and true or false end
    B.Notify(key)
end

---------------------------------------------------------------------------------------------
-- Bags: ids from the client (Enum.BagIndex, Constants.InventoryConstants), as in the other modules.
---------------------------------------------------------------------------------------------
local function constant(key, global)
    local c = type(Constants) == 'table' and type(Constants.InventoryConstants) == 'table' and Constants.InventoryConstants[key]
    return num(c) or num(_G[global])
end
local function bagIndex(key)
    return type(Enum) == 'table' and type(Enum.BagIndex) == 'table' and num(Enum.BagIndex[key]) or nil
end
B.BagIndex = bagIndex
local ids
-- {regular = {ids}, reagent = {ids}, keyring = {id or none}, kind = {[id] = 'regular' | 'reagent' | 'keyring'}}
function B.BagIds()
    if ids then return ids end
    local out = {regular = {}, reagent = {}, keyring = {}, kind = {}}
    local first = bagIndex('ReagentBag')
    if first then
        for i = 0, (constant('NumReagentBagSlots', 'NUM_REAGENTBAG_SLOTS') or 1) - 1 do
            out.reagent[#out.reagent + 1] = first + i; out.kind[first + i] = 'reagent'
        end
    end
    local backpack = bagIndex('Backpack') or num(BACKPACK_CONTAINER) or 0
    for id = backpack, backpack + (constant('NumBagSlots', 'NUM_BAG_SLOTS') or 4) do
        if not out.kind[id] then out.regular[#out.regular + 1] = id; out.kind[id] = 'regular' end
    end
    local keyring = bagIndex('Keyring')
    if keyring and C_ActionBar and C_ActionBar.ShouldShowKeyring and C_ActionBar.ShouldShowKeyring() then
        out.keyring[1] = keyring; out.kind[keyring] = 'keyring'
    end
    ids = out
    return out
end
-- The keyring shows as many slots as in Blizzard's window: the filled ones, rounded up to a row of 4.
function B.NumSlots(bag)
    if B.BagIds().kind[bag] == 'keyring' and GetKeyRingSize then return num(GetKeyRingSize()) or 0 end
    return num(C_Container.GetContainerNumSlots(bag)) or 0
end
function B.Info(bag, slot) return C_Container.GetContainerItemInfo(bag, slot) end

-- Free and all slots of a list of bags.
function B.Space(list)
    local free, slots = 0, 0
    for _, bag in ipairs(list) do
        local n = B.NumSlots(bag)
        if n > 0 then
            slots = slots + n
            free = free + (num((C_Container.GetContainerNumFreeSlots(bag))) or 0)
        end
    end
    return free, slots
end

---------------------------------------------------------------------------------------------
-- The order of the regular slots.
---------------------------------------------------------------------------------------------
-- The groups in the order shown, each with its item classes; a class not listed goes to the last one.
-- After them the grey items, then the free slots.
local GROUPS = {{'Weapon'}, {'Armor'}, {'Consumable', 'ItemEnhancement'}, {'Tradegoods', 'Reagent', 'Gem'},
    {'Recipe', 'Glyph', 'Profession'}, {'Container', 'Quiver', 'Projectile'}, {'Questitem', 'Key'}, {'Miscellaneous'}}
local JUNK, FREE = #GROUPS + 1, #GROUPS + 2
local rank
-- group and place of a class inside it
local function classRank(classID)
    if not rank then
        rank = {}
        local e = type(Enum) == 'table' and Enum.ItemClass or {}
        for g, names in ipairs(GROUPS) do
            for i, name in ipairs(names) do if e[name] then rank[e[name]] = {g, i} end end
        end
    end
    local r = rank[classID]
    if r then return r[1], r[2] end
    return #GROUPS, 100 + (classID or 100)
end
-- class and subclass of an item id: GetItemInfoInstant needs no item data from the server.
local types = {}
local function itemType(id)
    local t = types[id]
    if t then return t end
    local _, _, _, _, _, classID, subID = C_Item.GetItemInfoInstant(id)
    classID, subID = num(classID), num(subID)
    if not classID then return {group = #GROUPS, class = 1000, sub = 0} end
    local group, class = classRank(classID)
    t = {group = group, class = class, sub = subID or 0}
    types[id] = t
    return t
end

local function before(a, b)
    if a.group ~= b.group then return a.group < b.group end
    if a.id then
        if a.class ~= b.class then return a.class < b.class end
        if a.sub ~= b.sub then return a.sub < b.sub end
        if a.quality ~= b.quality then return a.quality > b.quality end
        if a.id ~= b.id then return a.id < b.id end
        if a.count ~= b.count then return a.count > b.count end
    end
    if a.bag ~= b.bag then return a.bag < b.bag end
    return a.slot < b.slot
end
-- Every slot of the regular bags {bag, slot}, by item type (with its group) or (organize off) bag by bag.
function B.Order()
    local list, organize = {}, B.Get('organize')
    for _, bag in ipairs(B.BagIds().regular) do
        for slot = 1, B.NumSlots(bag) do
            local e = {bag = bag, slot = slot, group = organize and FREE or nil}
            local info = organize and B.Info(bag, slot) or nil
            local id = info and num(info.itemID)
            if id then
                local t = itemType(id)
                e.id, e.class, e.sub = id, t.class, t.sub
                e.quality, e.count = num(info.quality) or 1, num(info.stackCount) or 1
                e.group = e.quality == 0 and JUNK or t.group
            end
            list[#list + 1] = e
        end
    end
    if organize then table.sort(list, before) end
    return list
end

---------------------------------------------------------------------------------------------
-- The Sort button: Blizzard's own sort, nothing else.
---------------------------------------------------------------------------------------------
B.SORT_SETTLE = 3               -- seconds in which the moves of Blizzard's sort arrive
function B.CanSort()
    if not (C_Container and type(C_Container.SortBags) == 'function') then return false, 'This game version has no bag sorting.' end
    if B.InCombat() then return false, 'Not in combat.' end
    return true
end
function B.Sort()
    local ok, why = B.CanSort()
    if not ok then return false, why end
    B.Sound('UI_BAG_SORTING_01')
    B.sortUntil = B.Now() + B.SORT_SETTLE
    C_Container.SortBags()
    return true
end
function B.Sorting() return B.sortUntil ~= nil and B.Now() <= B.sortUntil end
