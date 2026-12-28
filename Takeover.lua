local _, ns = ...
-- Opens the NgcFarm window in place of Blizzard's bags.
--  * Blizzard's bag frames are put under a hidden parent. Their code runs on as usual (the keys, the
--    bag buttons, Escape, a vendor, the bank or a trade opening and closing the bags), they are just
--    never seen; our window follows whether they count as open. No Blizzard function is replaced.
--  * The game's keyring button opens our window with the keyring row.
--  * Stands down (Blizzard's bags stay as they are, ours opens from NgcFarm or /ngcbags):
--      - another bag addon is loaded, unless "Replace Blizzard bags" is turned on by hand;
--      - the client's Gamepad interface style, whose D-pad works only in Blizzard's bags;
--      - "Replace Blizzard bags" is off.
local B = ns.B
local W = B.Window
local T = {active = false}
B.Takeover = T

T.OTHERS = {EllesmereUIBags = 'EllesmereUI Bags', EnhanceQoLBags = 'Enhance QoL Bags', Baganator = 'Baganator', Bagnon = 'Bagnon',
    BetterBags = 'BetterBags', AdiBags = 'AdiBags', ArkInventory = 'ArkInventory', Sorted = 'Sorted', LiteBag = 'LiteBag'}

function T.Loaded(addon)
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    return loaded and loaded(addon) and true or false
end
-- Another loaded bag addon: its name, or nil.
function T.Conflict()
    local found = {}
    for addon, name in pairs(T.OTHERS) do if T.Loaded(addon) then found[#found + 1] = name end end
    table.sort(found)
    return found[1] and table.concat(found, ', ') or nil
end
function T.GamepadUI()
    return InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() and true or false
end
-- wanted, reason when not: 'off', 'gamepad', 'other'
function T.Wanted()
    local replace = B.Get('replace')
    if replace == false then return false, 'off' end
    if T.GamepadUI() then return false, 'gamepad' end
    if replace ~= true and T.Conflict() then return false, 'other' end
    return true
end

---------------------------------------------------------------------------------------------
-- Blizzard's frames
---------------------------------------------------------------------------------------------
local KEYRING = B.BagIndex('Keyring')
local hidden
local function home() return _G.ContainerFrameContainer or UIParent end
local function hiddenParent()
    if hidden then return hidden end
    hidden = CreateFrame('Frame')
    hidden:Hide()
    -- the place, strata and level of Blizzard's own container, so the frames keep theirs
    hidden:SetAllPoints(UIParent)
    hidden:SetFrameStrata(home():GetFrameStrata())
    hidden:SetFrameLevel(home():GetFrameLevel())
    return hidden
end
local function setParent(f, parent) if f and f:GetParent() ~= parent then f:SetParent(parent) end end
function T.Park()
    for i = 1, NUM_CONTAINER_FRAMES or 7 do setParent(_G['ContainerFrame' .. i], hiddenParent()) end
    setParent(_G.ContainerFrameCombinedBags, hiddenParent())
end
function T.Release()
    for i = 1, NUM_CONTAINER_FRAMES or 7 do setParent(_G['ContainerFrame' .. i], home()) end
    setParent(_G.ContainerFrameCombinedBags, UIParent)
end

-- Do Blizzard's bags count as open (any bag we show, the keyring too)?
function T.BlizzardOpen()
    for bag in pairs(B.BagIds().kind) do if IsBagOpen(bag) then return true end end
    return false
end

---------------------------------------------------------------------------------------------
-- Following them
---------------------------------------------------------------------------------------------
-- Was our window open before this frame's first bag call? Blizzard's functions call each other, so
-- one key press runs several of our hooks.
local frameTime, openBefore
local function wasOpen()
    local t = B.Now()
    if frameTime ~= t then frameTime, openBefore = t, W.IsShown() end
    return openBefore
end
local busy
local function closeBlizzard()
    busy = true
    CloseAllBags()
    busy = false
end
function T.Follow(toggle)
    if busy or not T.active then return end
    local before = wasOpen()
    T.Park()
    local open = T.BlizzardOpen()
    -- One window for all bags: a toggle while it is open closes it, whichever bag it was for.
    if open and toggle and before then closeBlizzard(); open = T.BlizzardOpen() end
    if open then W.Show() else W.Hide() end
    if W.IsShown() and W.sizes ~= W.Sizes() then W.Rebuild() end      -- the keyring row came or went
end
W.keyringAsked = function() return T.active and KEYRING ~= nil and IsBagOpen(KEYRING) and true or false end
-- The key in our footer: only the row, the window stays.
function T.ToggleKeyring()
    local shown = W.KeyringShown()
    W.keyring = not shown
    if shown and W.keyringAsked() then
        busy = true
        CloseBag(KEYRING)
        busy = false
    end
    W.Rebuild()
end
local function install()
    if T.installed then return end
    T.installed = true
    for name, toggle in pairs({ToggleAllBags = true, ToggleBackpack = true, ToggleBag = true, OpenAllBags = false,
            OpenAllBagsMatchingContext = false, OpenBackpack = false, OpenBag = false, CloseAllBags = false,
            CloseBackpack = false, CloseBag = false}) do
        if type(_G[name]) == 'function' then
            hooksecurefunc(name, function(bag)
                T.Follow(toggle and not (name == 'ToggleBag' and bag == KEYRING))
            end)
        end
    end
    -- a full screen window moves the bag frames to another parent and back
    for _, name in ipairs({'ContainerFrame_SetFullScreenFrame', 'ContainerFrame_ClearFullScreenFrame'}) do
        if type(_G[name]) == 'function' then hooksecurefunc(name, function() if T.active then T.Park() end end) end
    end
end
-- Our window was closed by itself (its Close button): Blizzard's bags count as closed too.
W.onClosed = function()
    if T.active and not busy and T.BlizzardOpen() then closeBlizzard() end
end

---------------------------------------------------------------------------------------------
-- On and off, without a reload
---------------------------------------------------------------------------------------------
function T.Apply()
    if not T.ready then return end
    local wanted, reason = T.Wanted()
    T.reason = reason
    if wanted == T.active then return end
    if T.active or T.BlizzardOpen() then closeBlizzard() end
    W.Hide()
    T.active = wanted
    if wanted then install(); T.Park() else
        T.Release()
        T.EscapeCloses()
    end
    B.Notify('takeover')
end
-- Following Blizzard's bags, Escape closes our window with them. On its own it needs the game's list.
function T.EscapeCloses()
    if T.escape or type(UISpecialFrames) ~= 'table' then return end
    T.escape = true
    table.insert(UISpecialFrames, 'NgcFarmBagsWindow')
end

-- Open or close the bags from NgcFarm. Returns ok, or false and a short reason.
function B.Toggle()
    if not T.active then
        T.EscapeCloses()
        if W.IsShown() then W.Hide() else W.Show() end
        return true
    end
    if W.IsShown() then W.Close(); return true end
    OpenAllBags()
    if not W.IsShown() then return false, 'The bags cannot be opened now.' end
    return true
end

function T.StatusText()
    if T.active then return "Opens in place of Blizzard's bags." end
    if T.reason == 'other' then return (T.Conflict() or 'Another bag addon') .. ' is on and keeps the bag keys. Disable it, or turn on Replace Blizzard bags.' end
    if T.reason == 'gamepad' then return "The Gamepad interface needs Blizzard's bags, so they stay. Open this window with /ngcbags." end
    return "Blizzard's bags are in use. Open this window with /ngcbags."
end

local events = CreateFrame('Frame')
events:RegisterEvent('PLAYER_LOGIN')
events:RegisterEvent('ADDON_LOADED')
events:SetScript('OnEvent', function(_, event, name)
    if event == 'PLAYER_LOGIN' then
        -- a moment later: other bag addons may be loaded on demand during login
        B.Later(1, function()
            T.ready = true
            T.Apply()
            local other = T.reason == 'other' and T.Conflict() or nil
            if other and B.DB().toldAbout ~= other then
                B.DB().toldAbout = other            -- once, not at every login
                B.Say(T.StatusText() .. ' /ngcbags opens the window.')
            end
        end)
    elseif T.OTHERS[name] then T.Apply() end
end)
T.events = events
B.OnChange(function(what) if what == 'replace' then T.Apply() end end)
