local _, ns = ...
-- NgcFarm_Bags: an NgcFarm module that shows the backpack, the bags and the Reagent Bag in one window.
--   Core.lua      settings, bag ids, the order of the slots, Blizzard's sort
--   Slots.lua     the item buttons (Blizzard's own template, NgcFarm look)
--   Split.lua     the Split button: items in order by category, in the bags themselves
--   Grid.lua      lays slots out: a plain grid, or in named groups after Split
--   Window.lua    the window, its layout and the bag events
--   Footer.lua    the bottom bar: bags put on, keyring, free slots, gold
--   Takeover.lua  opens this window in place of Blizzard's bags
--   Bank.lua      the bank window, in place of Blizzard's
--   UI.lua        the settings page in the NgcFarm window, module registration, chat commands
-- Checked against Blizzard's UI source of the client (wow-ui-source, branch forever, 1.60.1.71619).
--
-- The window always draws the real slots in their real order; it never shows an item where it is not.
-- Items move only by the player's hand, by Blizzard's sort (Sort) or by a click on Split.
local B = {VERSION = '0.9.1'}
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
    split = true,               -- the Split button works
    headers = true,             -- the name above each category after Split
    categoryGap = 'medium',     -- space between the categories after Split: a key of B.GAPS
    bank = true,                -- the bank in our own window, while our bags replace Blizzard's
    skipGossip = true,          -- a banker opens the bank at once
    replace = 'auto',           -- in place of Blizzard's bags: 'auto' (unless another bag addon runs), true, false
}
B.GAPS = {off = 0, small = 6, medium = 12, large = 20}      -- on top of the space between slots
B.GAP_ORDER = {'off', 'small', 'medium', 'large'}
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

-- A bag for one kind of item (quiver, soul bag, herb bag...).
function B.SpecialBag(bag)
    local _, family = C_Container.GetContainerNumFreeSlots(bag)
    return (num(family) or 0) ~= 0
end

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
-- Item categories: from the item class of the game, in this order.
---------------------------------------------------------------------------------------------
-- A class not listed goes to the last one.
local CATEGORIES = {{'Weapon'}, {'Armor'}, {'Consumable', 'ItemEnhancement'}, {'Tradegoods', 'Reagent', 'Gem'}, {'Questitem', 'Key'},
    {'Recipe', 'Glyph', 'Profession'}, {'Container', 'Quiver', 'Projectile'}, {'Miscellaneous'}}
local NAMES = {'Weapons', 'Armor', 'Consumables', 'Trade goods', 'Quest items', 'Recipes', 'Bags & ammo', 'Miscellaneous', free = 'Free slots'}
-- The name of a group of B.Order.
function B.GroupName(group) return NAMES[group] or 'Special bag' end
local rank
-- category and place of a class inside it
local function classRank(classID)
    if not rank then
        rank = {}
        local e = type(Enum) == 'table' and Enum.ItemClass or {}
        for c, names in ipairs(CATEGORIES) do
            for i, name in ipairs(names) do if e[name] then rank[e[name]] = {c, i} end end
        end
    end
    local r = rank[classID]
    if r then return r[1], r[2] end
    return #CATEGORIES, 100 + (classID or 100)
end
-- GetItemInfoInstant needs no item data from the server.
local types = {}
local function itemType(id)
    local t = types[id]
    if t then return t end
    local _, _, _, _, _, classID, subID = C_Item.GetItemInfoInstant(id)
    classID, subID = num(classID), num(subID)
    if not classID then return {category = #CATEGORIES, class = 1000, sub = 0} end
    local category, class = classRank(classID)
    t = {category = category, class = class, sub = subID or 0}
    types[id] = t
    return t
end
-- What Split orders by; the same items always come out in the same order.
function B.SortKey(id, bag, slot)
    local t = itemType(id)
    local info = B.Info(bag, slot)
    return {id = id, category = t.category, class = t.class, sub = t.sub, quality = info and num(info.quality) or 1}
end
function B.Before(a, b)
    if a.category ~= b.category then return a.category < b.category end
    if a.class ~= b.class then return a.class < b.class end
    if a.sub ~= b.sub then return a.sub < b.sub end
    if a.quality ~= b.quality then return a.quality > b.quality end
    return a.id < b.id
end

---------------------------------------------------------------------------------------------
-- The slots as the window shows them: {bag, slot}, bag by bag. After Split (until the next Sort) each
-- has a group, and the window leaves a gap where it changes. A free slot between items belongs to the
-- items before it, the free slots at the end are a group, and so is each bag for one kind of item.
---------------------------------------------------------------------------------------------
-- key: where it is kept, 'splitView' for the bags; the bank has its own (Bank.lua).
function B.SplitView(key) return B.DB()[key or 'splitView'] == true and B.Get('split') and (B.Get('headers') or B.Get('categoryGap') ~= 'off') end
function B.SetView(split, key)
    B.DB()[key or 'splitView'] = split and true or false
    B.Notify('view')
end
function B.Order(bags, key)
    local list, split = {}, B.SplitView(key)
    local special = {}
    for _, bag in ipairs(bags or B.BagIds().regular) do
        local own = split and B.NumSlots(bag) > 0 and B.SpecialBag(bag)
        for slot = 1, B.NumSlots(bag) do
            local e = {bag = bag, slot = slot}
            if own then e.group = 'bag' .. bag; special[#special + 1] = e
            else
                if split then
                    local info = B.Info(bag, slot)
                    local id = info and num(info.itemID)
                    e.group = id and itemType(id).category or nil
                end
                list[#list + 1] = e
            end
        end
    end
    if split then
        local last = #list
        while last > 0 and not list[last].group do list[last].group = 'free'; last = last - 1 end
        for i = 1, last do list[i].group = list[i].group or (i > 1 and list[i - 1].group or 'free') end
        for _, e in ipairs(special) do list[#list + 1] = e end
    end
    return list
end

---------------------------------------------------------------------------------------------
-- The Sort button: Blizzard's own sort, nothing else.
---------------------------------------------------------------------------------------------
B.SORT_SETTLE = 3               -- seconds in which the moves of Blizzard's sort arrive
function B.CanSort()
    if not (C_Container and type(C_Container.SortBags) == 'function') then return false, 'This game version has no bag sorting.' end
    if B.InCombat() then return false, 'Unavailable during combat. Try again after the fight.' end
    if B.Split and B.Split.run then return false, 'Split is running.' end
    return true
end
-- target: {key, Sort} of another window than the bags (Bank.lua).
function B.Sort(target)
    local ok, why = B.CanSort()
    if not ok then return false, why end
    B.Sound('UI_BAG_SORTING_01')
    B.SetView(false, target and target.key)
    B.sortUntil = B.Now() + B.SORT_SETTLE
    if target then target.Sort() else C_Container.SortBags() end
    return true
end
function B.Sorting() return B.sortUntil ~= nil and B.Now() <= B.sortUntil end
