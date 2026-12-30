-- Tests for NgcFarm_Bags with a mocked WoW API. Run: python3 -m unittest tools/test_bags.py
-- (Lua 5.1 through lupa) or  luajit tools/test_bags.lua  from the repository root.
-- NATIVE: optional Lua text with the client's own bag open / close functions, used instead of the
-- short stand-ins below.
local unpack = unpack or table.unpack
local clock, combat, timers, calls, sounds, chat = 100, false, {}, {}, {}, {}
local function call(name) calls[name] = (calls[name] or 0) + 1 end

local F = {}
F.__index = function(_, k) return F[k] end
for _, k in ipairs({'SetAllPoints', 'ClearAllPoints', 'SetVertexColor', 'SetTexCoord', 'SetAlpha', 'SetFont', 'SetBackdrop',
    'SetBackdropColor', 'SetBackdropBorderColor', 'SetJustifyH', 'SetTextColor', 'SetFrameStrata', 'SetClampedToScreen', 'SetMovable', 'EnableMouse',
    'RegisterForDrag', 'RemoveMaskTexture', 'StartMoving', 'StopMovingOrSizing', 'Raise', 'SetOwner', 'UpdateQuestItem', 'UpdateNewItem',
    'UpdateJunkItem', 'AddLine', 'RegisterForClicks', 'ClearFocus', 'SetPassThroughButtons', 'SetPropagateMouseMotion'}) do F[k] = function() end end
function F:SetColorTexture(...) self.color = {...} end
function F:SetScript(k, v) self.scripts[k] = v end
function F:HookScript(k, fn) self.hooks = self.hooks or {}; self.hooks[k] = fn end
function F:GetEffectiveScale() return SCALE or 1 end
function F:SetScale(s) self.scale = s end
for _, k in ipairs({'Normal', 'Highlight', 'Pushed'}) do F['Set' .. k .. 'Texture'] = function(self) self[k:lower() .. 'Texture'] = CreateFrame('Texture', nil, self) end end
function GetCursorPosition() return MOUSE, 0 end
function F:RegisterEvent(e) self.events[e] = true end
function F:SetPoint(...) self.point = {...} end
function F:SetSize(w, h) self.w, self.h = w, h end
function F:SetHeight(h) self.h = h end
function F:SetWidth(w) self.w = w end
function F:SetID(id) self.id = id end
function F:GetID() return self.id or 0 end
function F:GetParent() return self.parent end
function F:SetParent(p) self.parent = p end
function F:SetFrameLevel(l) self.level = l end
function F:GetFrameLevel() return self.level or 1 end
function F:GetFrameStrata() return 'MEDIUM' end
function F:GetName() return self.name end
function F:IsShown() return self.shown end
function F:SetShown(v) if v then self:Show() else self:Hide() end end
function F:Show() if not self.shown then self.shown = true; if self.scripts.OnShow then self.scripts.OnShow(self) end end end
function F:Hide() if self.shown then if self.grip and self.grip.scripts.OnHide then self.grip.scripts.OnHide() end; self.shown = false; if self.scripts.OnHide then self.scripts.OnHide(self) end end end
function F:SetText(t) self.text = t; if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end end
function F:SetInventoryItem() return false end
function F:GetStringWidth() return #(self.text or '') * 6 end
function F:GetText() return self.text end
function F:SetChecked(v) self.checked = v end
function F:GetChecked() return self.checked end
function F:SetTexture(t) self.texture = t end
function F:SetDesaturated(v) self.desaturated = v end
function F:SetCooldown(s, d) self.cooldown = {s, d} end
function F:Clear() self.cooldown = nil end
function F:GetRight() return self.right end
function F:GetLeft() return self.left end
function F:GetTop() return self.top end
function F:SetAttribute(k, v) self.attributes = self.attributes or {}; self.attributes[k] = v end
function F:SetBagItem(b, s) call('bagtip:' .. b .. ':' .. s) end
function F:GetBottom() return self.bottom end
function F:GetOwner() return self.owner end
function F:GetNormalTexture() return self.normalTexture end
function F:GetPushedTexture() return self.pushedTexture end
function F:GetHighlightTexture() return self.highlightTexture end
function F:CreateTexture() return CreateFrame('Texture', nil, self) end
F.CreateFontString = F.CreateTexture
local buttons = 0
function CreateFrame(kind, name, parent, template)
    local f = setmetatable({kind = kind, name = name, parent = parent, scripts = {}, events = {}, shown = true}, F)
    if name then _G[name] = f end
    if template == 'ContainerFrameItemButtonTemplate' then
        assert(kind == 'ItemButton', 'the template is for ItemButton')
        assert(not combat, 'item button made in combat')
        buttons = buttons + 1
        for _, k in ipairs({'icon', 'Count', 'Cooldown', 'Mask', 'normalTexture', 'pushedTexture', 'highlightTexture',
            'IconBorder', 'IconQuestTexture', 'NewItemTexture', 'BattlepayItemTexture', 'flash'}) do rawset(f, k, CreateFrame('Texture', nil, f)) end
        rawset(f, 'UpdateTooltip', function() call('UpdateTooltip') end)
        f.shown = false
        -- from here on a write into the button's table by the addon is an error (taint); the mock's own fields are allowed
        local own = {hooks = true, shown = true, point = true, w = true, h = true, id = true, level = true, parent = true}
        local data = f
        f = setmetatable({}, {__index = data, __newindex = function(_, k, v)
            assert(own[k], 'wrote a field into an item button: ' .. tostring(k)); rawset(data, k, v) end})
        function data.SetScript() error('replaced a script of an item button') end
    end
    return f
end
UIParent = CreateFrame('Frame', 'UIParent'); UIParent.right, UIParent.bottom, UIParent.left, UIParent.top = 1000, 0, 0, 800
GameTooltip = CreateFrame('GameTooltip', 'GameTooltip')
DEFAULT_CHAT_FRAME = {AddMessage = function(_, m) chat[#chat + 1] = m end}
UISpecialFrames, SlashCmdList = {}, {}
SOUNDKIT = {IG_BACKPACK_OPEN = 1, IG_BACKPACK_CLOSE = 2, UI_BAG_SORTING_01 = 3}
function PlaySound(id) sounds[#sounds + 1] = id end
function GetTime() return clock end
function InCombatLockdown() return combat end
C_Timer = {After = function(d, fn) timers[#timers + 1] = {at = clock + d, fn = fn} end}
local function step(dt)                             -- the next frame
    clock = clock + (dt or .02)
    local due = timers; timers = {}
    for _, t in ipairs(due) do if t.at <= clock then t.fn() else timers[#timers + 1] = t end end
end
function hooksecurefunc(name, fn)
    local old = _G[name]
    _G[name] = function(...) local r = {old(...)}; fn(...); return unpack(r) end
end
function CooldownFrame_Set(cd, start, duration, enable) if enable ~= 0 and duration > 0 then cd:SetCooldown(start, duration) else cd:Clear() end end

-- Items: class, subclass, quality
Enum = {BankType = {Character = 0, Account = 2}, BagIndex = {Characterbanktab = -2, Accountbanktab = -3, Keyring = -1, Backpack = 0, ReagentBag = 5},
    ItemClass = {Consumable = 0, Container = 1, Weapon = 2, Armor = 4, Reagent = 5, Tradegoods = 7, Questitem = 12, Miscellaneous = 15}}
Constants = {InventoryConstants = {NumBagSlots = 4, NumReagentBagSlots = 1}}
local ITEMS = {[10] = {2, 7, 3}, [11] = {4, 1, 2}, [12] = {0, 1, 1}, [13] = {7, 5, 1}, [14] = {4, 1, 0}, [15] = {7, 6, 1}}
local bags, size = {}, {}
local function setBags()
    bags = {[0] = {}, {}, {}, {}, {}, {}, [-1] = {}}
    size = {[-1] = 4, [0] = 16, 6, 0, 0, 0, 0}
end
setBags()
local function put(bag, slot, id, count, locked) bags[bag][slot] = id and {id = id, count = count or 1, locked = locked} or nil end
C_Container = {
    GetContainerNumSlots = function(b) return size[b] or 0 end,
    GetContainerNumFreeSlots = function(b) local n = size[b]; for _ in pairs(bags[b]) do n = n - 1 end return n, FAMILY and FAMILY[b] or 0 end,
    GetContainerItemInfo = function(b, s)
        call('info')
        local it = bags[b][s]
        if it then return {itemID = it.id, iconFileID = it.id, stackCount = it.count, itemName = NAMES and NAMES[it.id] or 'Item ' .. it.id, isLocked = it.locked or false, quality = ITEMS[it.id][3], hyperlink = 'x'} end
    end,
    GetContainerItemCooldown = function(b, s) local it = bags[b][s]; if it and it.cd then return 90, it.cd, 1 end return 0, 0, 1 end,
    GetContainerItemQuestInfo = function(b, s) local it = bags[b][s]; return it and it.quest or {isQuestItem = false, isActive = false} end,
    SortBags = function() call('SortBags') end,
    ContainerIDToInventoryID = function(b) return 30 + b end,
}
for _, k in ipairs({'SplitContainerItem', 'UseContainerItem'}) do C_Container[k] = function() error('the addon used an item: ' .. k) end end
-- The server: a drop locks both slots; after DELAY they trade places (the same item would merge).
local held, DELAY, REFUSE, moves
function C_Container.PickupContainerItem(b, s)
    if b == -2 then return call('bankbag:' .. s) end
    assert(BANK_MAY and BANK_MAY[b] or not BANK_MAY and b >= 0 and b <= 4, 'only the regular bags are touched: ' .. b)
    assert(not combat, 'moved in combat'); assert(MAY_MOVE, 'moved without a click on Split')
    local it = bags[b][s]
    if not held then
        if it and not it.locked then held = {b, s, it}; it.locked = true end
        return
    end
    local hb, hs, h = held[1], held[2], held[3]
    if it and it.locked or REFUSE == 'cursor' and h.id == 13 then return end
    if it then it.locked = true end
    held = nil; moves = moves + 1
    C_Timer.After(DELAY, function()
        h.locked = false; if it then it.locked = false end
        if REFUSE == 'silent' and (h.id == 13 or it and it.id == 13) then return end
        assert(not (it and it.id == h.id), 'stacks merged')
        bags[b][s], bags[hb][hs] = h, it
    end)
end
C_Item = {GetItemInfoInstant = function(id) local i = ITEMS[id]; return id, '', '', '', 1, i[1], i[2] end}
C_NewItems = {IsNewItem = function(b, s) return bags[b][s] ~= nil and bags[b][s].new or false end, RemoveNewItem = function() call('RemoveNewItem') end}
local green = {r = 0, g = 1, b = 0}
ColorManager = {GetColorDataForBagItemQuality = function(q) if q and q >= 1 then return green end end}
C_ActionBar = {ShouldShowKeyring = function() return true end}
function GetKeyRingSize() return math.min(size[-1], 4) end
local cursor, money = false, 12345
function CursorHasItem() return cursor or held ~= nil end
function GetCursorInfo() if cursor or held then return 'item' end end
function ClearCursor() if held then held[3].locked = false; held = nil end end
function UnitIsDeadOrGhost() return DEAD or false end
function PutItemInBag(inv) call('put:' .. inv) end
function PickupBagFromSlot(inv) call('pickup:' .. inv) end
function PutKeyInKeyRing() call('putkey') end
function GetInventoryItemTexture(_, inv) return (size[inv - 30] or 0) > 0 and 'bag' or nil end
function GetMoney() return money end
ConsolePort = {AddInterfaceCursorFrame = function(_, f) call('consoleport'); assert((f == NgcFarmBagsWindow or f == NgcFarmBankWindow) and f.scripts.OnShow and f.scripts.OnHide and not f.shown) end}
local loadedAddons = {}
C_AddOns = {IsAddOnLoaded = function(n) return loadedAddons[n] or false end}
local gamepad = false
InputUtil = {IsGamepadUIEnabled = function() return gamepad end}

-- Blizzard's bag frames and the functions that open and close them.
NUM_CONTAINER_FRAMES = 7
ContainerFrameContainer = CreateFrame('Frame', 'ContainerFrameContainer', UIParent)
for i = 1, 7 do CreateFrame('Frame', 'ContainerFrame' .. i, ContainerFrameContainer).shown = false end
CreateFrame('Frame', 'ContainerFrameCombinedBags', UIParent).shown = false
COMBINED = true
function IsBagOpen(id)
    if id >= 0 and id <= 4 and ContainerFrameCombinedBags.shown then return true end
    for i = 1, 7 do local f = _G['ContainerFrame' .. i]; if f.shown and f:GetID() == id then return true end end
    return false
end
local function frameFor(id)
    for i = 1, 7 do local f = _G['ContainerFrame' .. i]; if f.shown and f:GetID() == id then return f end end
end
if NATIVE then
    assert((loadstring or load)(NATIVE, '@native'))({size = size, frameFor = frameFor, getSize = function(b) return size[b] or 0 end})
else
    function OpenBag(id)
        if IsBagOpen(id) then return end
        if COMBINED and id >= 0 and id <= 4 then ContainerFrameCombinedBags.shown = true; return end
        if (size[id] or 0) == 0 then return end
        for i = 1, 7 do local f = _G['ContainerFrame' .. i]; if not f.shown then f.id = id; f.shown = true; return end end
    end
    function CloseBag(id)
        if COMBINED and id >= 0 and id <= 4 then ContainerFrameCombinedBags.shown = false; return end
        local f = frameFor(id); if f then f.shown = false end
    end
    function OpenBackpack() OpenBag(0) end
    function CloseBackpack() CloseBag(0) end
    function CloseAllBags(frame)
        if frame and frame:GetName() ~= OPENER then return end
        OPENER = nil
        CloseBackpack(); for i = 1, 5 do CloseBag(i) end; CloseBag(-1)
    end
    local function anyOpen() for i = -1, 5 do if IsBagOpen(i) then return true end end return false end
    local function openAll() OpenBackpack(); for i = COMBINED and 5 or 1, 5 do OpenBag(i) end end
    function OpenAllBags(frame) if anyOpen() then return end; if frame then OPENER = frame:GetName() end; openAll() end
    function OpenAllBagsMatchingContext() OpenBag(0) return 1 end
    function ToggleBackpack() if IsBagOpen(0) then CloseBackpack() else OpenBackpack() end end
    function ToggleBag(id) if IsBagOpen(id) then CloseBag(id) else OpenBag(id) end end
    function ToggleAllBags()
        local open, total = 0, 1
        if IsBagOpen(0) then open = 1; CloseBackpack() end
        for i = COMBINED and 5 or 1, 5 do
            if (size[i] or 0) > 0 then total = total + 1 end
            if IsBagOpen(i) then CloseBag(i); open = open + 1 end
        end
        if open < total then openAll() end
    end
end

-- The bank: tab 6 is the bank itself, 7 and 8 are bag slots, 12 is the Warband bank.
BankFrame = CreateFrame('Frame', 'BankFrame', UIParent); BankFrame.shown = false
BankFrame.scripts.OnShow = function() if BankFrame.parent.shown then call('blizzard bank seen') end end
local BANK
local function setBank() BANK = {tabs = {[0] = {6, 7}, [2] = {12}}, view = {[0] = true, [2] = false}, price = 1000}; for _, b in ipairs({6, 7, 8, 12}) do bags[b] = {} end; size[6], size[7], size[12] = 24, 0, 20; bags[-2] = {} end
C_Bank = {
    CanViewBank = function(t) return BANK.view[t] end,
    FetchPurchasedBankTabData = function(t) local o = {}; for i, id in ipairs(BANK.tabs[t]) do o[i] = {ID = id} end return o end,
    FetchBankLockedReason = function(t) if t == 2 then return BANK.locked end end,
    FetchMaxNumBankTabs = function(t) return t == 0 and 3 or 1 end,
    CanPurchaseBankTab = function(t) return t == 0 and #BANK.tabs[0] < 3 end,
    FetchNextPurchasableBankTabData = function() return {tabCost = BANK.price, canAfford = true} end,
    CloseBankFrame = function() call('CloseBankFrame') end,
    DoesBankTypeSupportAutoDeposit = function(t) return t == 2 end, DoesBankTypeSupportMoneyTransfer = function(t) return t == 2 end,
    CanDepositMoney = function() return true end, CanWithdrawMoney = function() return true end, FetchDepositedMoney = function() return 77 end,
    AutoDepositItemsIntoBank = function(t) call('auto:' .. t) end,
    IsItemAllowedInBankType = function(_, at) return bags[at[1]][at[2]].id ~= 12 end,
}
C_Container.SortBank = function(t) call('SortBank:' .. t) end
ItemLocation = {CreateFromBagAndSlot = function(_, b, s) return {b, s} end}
C_Item.DoesItemExist = function(at) return bags[at[1]][at[2]] ~= nil end
C_Item.CanBeRefunded = function(at) return bags[at[1]][at[2]].refund or false end
local modifier = false
function IsModifiedClick() return modifier end
function StaticPopup_Show(n, _, _, data) call('popup:' .. n .. ':' .. data.bankType) end
function StaticPopup_Hide() end

-- NgcFarm's module API
NgcFarmDB = {}
local registered
local THEME = {bg = {0, 0, 0, 1}, side = {0, 0, 0, 1}, card = {0, 0, 0, 1}, line = {0, 0, 0, 1}, control = {0, 0, 0, 1}, controlEdge = {.2, .2, .2, 1}, dim = {.5, .5, .5}}
NgcFarmAPI = {
    DB = function(id) NgcFarmDB.modules = NgcFarmDB.modules or {}; NgcFarmDB.modules[id] = NgcFarmDB.modules[id] or {}; return NgcFarmDB.modules[id] end,
    Open = function(id) call('open:' .. id) return true end,
    RegisterModule = function(m) registered = m end,
    Money = function(c) return c .. 'c' end,
    UI = {THEME = THEME, GOLD = {1, 1, 0}, skin = function(f, bg, edge) f.skinEdge = edge end, tooltip = function() end,
        label = function(p, t) local f = CreateFrame('FontString', nil, p); f.text = t; return f end,
        button = function(p, t, x, y, w, fn) local f = CreateFrame('Button', nil, p); f.text = t; f:SetScript('OnClick', fn); return f end,
        edit = function(p) return CreateFrame('EditBox', nil, p) end,
        toggle = function(p) return CreateFrame('CheckButton', nil, p) end},
}
SlashCmdList.NGCFARM = function(a) call('ngcfarm:' .. a) end

local ns = {}
for _, name in ipairs({'Core.lua', 'Slots.lua', 'Footer.lua', 'Split.lua', 'Grid.lua', 'Window.lua', 'Takeover.lua', 'Bank.lua', 'UI.lua'}) do assert(loadfile(name))('NgcFarm_Bags', ns) end
local B = ns.B
local S, W, T = B.Slots, B.Window, B.Takeover
local function fire(event, ...) if W.events.events[event] then W.events.scripts.OnEvent(W.events, event, ...) end end
local function order() local o = {}; for _, e in ipairs(W.order) do local it = bags[e.bag][e.slot]; o[#o + 1] = it and it.id or 0 end return o end
local function head(n) return table.concat({unpack(order(), 1, n)}, ' ') end
local function changed(...) for _, b in ipairs({...}) do fire('BAG_UPDATE', b) end fire('BAG_UPDATE_DELAYED'); step() end

local tests = {}
-- Click Split and let it run; returns the ids slot by slot.
local function split(during)
    MAY_MOVE = true; W.frame.split.scripts.OnClick()
    for i = 1, 4000 do if not B.Split.run then break end; if during then during(i) end; step() end
    assert(not B.Split.run, 'it ends'); MAY_MOVE = false; assert(not held, 'nothing left on the cursor')
end
local function ids(bag) local o = {}; for s = 1, size[bag] do o[s] = bags[bag][s] and bags[bag][s].id or 0 end return table.concat(o, ' ') end
local function census()
    local n = {}
    for b = -1, 5 do for _, it in pairs(bags[b]) do n[#n + 1] = it.id .. 'x' .. it.count end end
    table.sort(n); return table.concat(n, ' ')
end
local function bankEvent(event, ...) if B.Bank.events.events[event] then B.Bank.events.scripts.OnEvent(B.Bank.events, event, ...) end end
local function openBank() BankFrame:Show(); bankEvent('BANKFRAME_OPENED'); step() end
local function closeBank() bankEvent('BANKFRAME_CLOSED'); BankFrame:Hide(); step() end
local function test(name, fn) tests[#tests + 1] = {name, fn} end
local function reset()
    combat, cursor = false, false; step(10)
    held, DELAY, REFUSE, moves, MAY_MOVE, FAMILY, NAMES, DEAD = nil, .1, nil, 0, false, nil, nil, nil
    CloseAllBags(); W.Hide(); step(10)
    if B.Bank.open then closeBank() end
    setBags(); setBank(); BANK_MAY, modifier, EnhanceQoL = nil, false, nil; COMBINED = true; loadedAddons = {}; gamepad = false; NgcFarmDB = {}
    T.Apply(); B.Bank.Apply(); fire('PLAYER_REGEN_ENABLED'); step(10); calls = {}; sounds = {}; chat = {}; GameTooltip.owner = nil
end

test('registered, defaults on', function()
    assert(registered.id == 'bags' and registered.Build and registered.shortcut.Open)
    assert(B.Get('qualityBorders') == true and B.Get('split') == true and T.active)
end)
test('one window: every regular slot in one grid, the Reagent Bag in its own row below', function()
    size[5] = 12; changed(5)
    ToggleAllBags()
    assert(W.IsShown() and #W.order == 22 and W.reagentSlots == 12)
    local low = 0
    for _, e in ipairs(W.order) do low = math.min(low, S.Get(e.bag, e.slot).button.point[5]); assert(e.bag <= 4) end
    for slot = 1, 12 do assert(S.Get(5, slot).button.point[5] < low - S.SIZE, 'reagent slot below the grid') end
    assert(W.frame.reagent.title:IsShown())
    local btn = S.Get(1, 3).button
    assert(btn:GetID() == 3 and btn:GetParent():GetID() == 1, 'the ids the template reads')
end)
test('no Reagent Bag: no row', function() ToggleAllBags(); assert(W.reagentSlots == 0 and not W.frame.reagent.title:IsShown()) end)
test('Split moves the items in order of category, class, quality; nothing lost, stacks as they were', function()
    put(0, 1, 14); put(0, 3, 13, 5); put(0, 9, 12); put(1, 2, 10); put(1, 4, 11); put(0, 2, 13, 20); put(0, 16, 15, 3)
    local before = census(); ToggleAllBags(); split()
    assert(ids(0) == '10 11 14 12 13 13 15 0 0 0 0 0 0 0 0 0', ids(0)); assert(ids(1) == '0 0 0 0 0 0')
    assert(census() == before and #chat == 0 and B.DB().splitView == true)
    local n = moves; split(); assert(moves == n, 'in order already: no move')
end)
test('Split: full bags, by trades, few moves, one batch at a time', function()
    local pool = {15, 13, 12, 14, 11, 10}
    for s = 1, 16 do put(0, s, pool[s % 6 + 1], s) end; for s = 1, 6 do put(1, s, pool[s], s) end
    local before = census(); ToggleAllBags(); split()
    assert(census() == before); assert(moves <= 21, 'at most slots - 1: ' .. moves)
    local seen, last = {}, nil
    for b = 0, 1 do for s = 1, size[b] do local id = bags[b][s].id; if id ~= last then assert(not seen[id], 'together'); seen[id] = true; last = id end end end
    assert(bags[0][1].id == 10 and bags[1][6].id == 15)
end)
test('Split: two swapped items are one move', function()
    put(0, 1, 13); put(0, 2, 10); ToggleAllBags(); split(); assert(moves == 1 and ids(0):find('^10 13'))
    put(0, 1, 13); put(0, 2, 12); put(0, 3, 10); put(0, 4, 10); moves = 0; split(); assert(moves == 2 and ids(0):find('^10 10 12 13'), moves)
end)
test('Split never touches the Reagent Bag, the keyring or a quiver', function()
    size[5] = 6; size[2] = 4; FAMILY = {[2] = 1}
    put(5, 1, 15); put(5, 2, 10); put(-1, 1, 13); put(-1, 2, 10); put(2, 1, 13); put(2, 2, 10); put(0, 4, 11); put(0, 5, 10)
    changed(2, 5); ToggleAllBags(); split()
    assert(ids(5) == '15 10 0 0 0 0' and ids(-1) == '13 10 0 0' and ids(2) == '13 10 0 0' and ids(0):find('^10 11 0'))
    assert(W.order[#W.order].bag == 2 and W.order[#W.order].group == 'bag2', 'the quiver is a group of its own')
end)
test('Split works around a locked item and says so', function()
    put(0, 1, 13, 1, true); put(0, 2, 12); put(0, 3, 10); ToggleAllBags(); split()
    assert(ids(0):find('^13 10 12') and chat[1]:find('1 item could not', 1, true), ids(0))
end)
for _, how in ipairs({'cursor', 'silent'}) do
    test('Split: moves the game refuses (' .. how .. ') do not hang it or lose items', function()
        put(0, 1, 13); put(0, 2, 12); put(0, 3, 13, 4); put(0, 5, 10); put(0, 6, 11); REFUSE = how
        local before = census(); ToggleAllBags(); split()
        assert(census() == before and #chat == 1 and chat[1]:find('stayed', 1, true), chat[1])
        for _, slots in pairs(bags) do for _, it in pairs(slots) do assert(not it.locked) end end
    end)
end
test('Split stops when a fight starts; refused in one', function()
    for s = 1, 16 do put(0, s, ({15, 13, 12, 11, 10})[s % 5 + 1]) end
    local before = census(); ToggleAllBags()
    split(function(i) if i == 2 then combat = true; fire('PLAYER_REGEN_DISABLED') end end)
    local n = moves; assert(chat[1]:find('combat', 1, true)); step(5); assert(moves == n and census() == before)
    for _, can in ipairs({B.CanSort, B.Split.Can}) do
        local allowed, reason = can()
        assert(not allowed and reason:find('Unavailable during combat', 1, true))
    end
    MAY_MOVE = true; W.frame.split.scripts.OnClick(); assert(not B.Split.run and #chat == 2)
end)
test('Split: loot meanwhile joins in; an item in hand makes it wait, then stop', function()
    for s = 1, 12 do put(0, s, ({15, 13, 12, 11, 10})[s % 5 + 1]) end; ToggleAllBags()
    split(function(i) if i == 3 then put(0, 16, 10) end end)
    assert(ids(0):find('^10 10 10') and #chat == 0, ids(0))
    put(0, 1, 13); put(0, 5, 10); put(0, 2, 15)
    split(function(i) if i == 1 then cursor = true end end)
    assert(chat[1]:find('cursor', 1, true)); cursor = false
end)
test('Split only by a click, never with Sort, dead or switched off', function()
    put(0, 1, 13); put(0, 2, 10); ToggleAllBags(); changed(0); step(5); assert(moves == 0)
    fire('PLAYER_ENTERING_WORLD'); step(5); assert(moves == 0)
    DEAD = true; assert(not B.Split.Start()); DEAD = nil
    B.Set('split', false); assert(not B.Split.Start()); B.Set('split', true)
    cursor = true; assert(not B.Split.Start()); cursor = false
    W.frame.sort.scripts.OnClick(); assert(calls.SortBags == 1 and not B.Split.Start()); step(5)
    MAY_MOVE = true; assert(B.Split.Start()); assert(not B.Sort() and calls.SortBags == 1); assert(not B.Split.Start(), 'one at a time')
    for _ = 1, 100 do step() end; assert(calls.SortBags == 1 and not B.Split.run)
end)
test('the Reagent Bag keeps its order', function()
    size[5] = 4; put(5, 1, 15); put(5, 2, 10); changed(5)
    ToggleAllBags()
    assert(S.Get(5, 1).button.point[4] < S.Get(5, 2).button.point[4])
    for _, e in ipairs(W.order) do assert(e.bag ~= 5) end
end)
test('the order on screen is the order of the slots; looting never shifts it', function()
    put(0, 1, 13); put(0, 2, 10); ToggleAllBags(); assert(head(2) == '13 10')
    split(); assert(head(2) == '10 13'); put(0, 5, 11); changed(0)
    for i, e in ipairs(W.order) do assert(e.bag * 16 + e.slot == i) end
    assert(S.Get(0, 5).id == 11 and S.Get(0, 5).button.point[4] - S.Get(0, 4).button.point[4] == S.size + 4)
end)
test('only changed bags are drawn, once per burst; nothing while closed', function()
    ToggleAllBags(); step(); calls = {}
    fire('BAG_UPDATE', 1); fire('BAG_UPDATE', 1); fire('BAG_UPDATE_DELAYED'); fire('BAG_UPDATE_DELAYED'); step()
    assert(calls.info == 6, 'the 6 slots of bag 1: ' .. tostring(calls.info))
    step(); ToggleAllBags(); step(); calls = {}
    changed(0, 1); assert(not calls.info)
end)
test('Sort: Blizzard once, refused in combat, ends the gaps', function()
    put(0, 1, 10); put(0, 2, 13); ToggleAllBags(); split(); assert(W.order[1].group and B.SplitView())
    W.frame.sort.scripts.OnClick()
    assert(calls.SortBags == 1 and not W.order[1].group and moves == 0, 'plain grid, no move of our own')
    step(10); combat = true; W.frame.sort.scripts.OnClick()
    assert(calls.SortBags == 1 and #chat == 1)
end)
test('quality borders on and off', function()
    put(0, 1, 11); ToggleAllBags()
    local e = S.Get(0, 1).edges[1]; local free = S.Get(0, 2).edges[1]
    assert(e.color[2] == 1 and e.color[1] == 0 and free.color[1] < .3, 'green instead of the neutral one')
    B.Set('qualityBorders', false); assert(e.color[1] == free.color[1] and e.color[2] == free.color[2])
    B.Set('qualityBorders', true); assert(e.color[2] == 1 and e.h == 1 and free.h == 1, 'the same width')
end)
test('one border: quest gold in its place, small marks, no frames of the template', function()
    put(0, 1, 12); bags[0][1].quest = {isQuestItem = true, questID = 5, isActive = false}
    put(0, 2, 11); bags[0][2].new = true; ToggleAllBags()
    local c, n = S.Get(0, 1), S.Get(0, 2)
    assert(#c.edges == 4 and c.edges[1].color[1] == 1 and c.edges[1].color[3] == 0 and c.quest.shown and not c.new.shown)
    assert(n.new.shown and not n.quest.shown); n.button.hooks.OnEnter(); assert(not n.new.shown)
    for _, k in ipairs({'IconBorder', 'IconQuestTexture', 'NewItemTexture', 'BattlepayItemTexture', 'flash'}) do assert(not c.button[k].shown, k) end
    put(0, 1, nil); changed(0); assert(c.edges[1].color[1] < .3 and not c.quest.shown)
end)
test('borders and gaps are whole pixels at any scale', function()
    PixelUtil = {GetNearestPixelSize = function(v, scale, min) local f = 768 / 1080
        local n = math.floor(v * scale / f + .5); if min and n < min then n = min end return n * f / scale end}
    SCALE = .64; put(0, 1, 10); put(0, 2, 11); ToggleAllBags()
    local function px(v) return v * SCALE / (768 / 1080) end
    local function whole(v) return math.abs(px(v) - math.floor(px(v) + .5)) < 1e-6 end
    local a, b = S.Get(0, 1), S.Get(0, 2)
    assert(math.abs(px(a.edges[1].h) - 1) < 1e-6 and math.abs(px(a.edges[3].w) - 1) < 1e-6)
    assert(whole(a.button.w) and whole(b.button.point[4] - a.button.point[4]))
    PixelUtil, SCALE = nil, nil; fire('UI_SCALE_CHANGED'); assert(a.edges[1].h == 1 and a.button.w == 37, 'redrawn')
end)
test('after Split: a gap between types, every slot once and real', function()
    put(0, 1, 13); put(0, 2, 11); put(0, 3, 10); put(0, 4, 11); put(0, 5, 14); put(1, 1, 15); put(1, 2, 12)
    B.Set('headers', false); ToggleAllBags(); split()
    local step, at, groups = S.size + 4, {}, {}
    for i, e in ipairs(W.order) do
        local c = S.Get(e.bag, e.slot); local x, y = c.button.point[4], c.button.point[5]
        assert(c.button:GetID() == e.slot and c.button:GetParent():GetID() == e.bag and c.button:IsShown())
        assert(not at[x .. ':' .. y], 'two slots in one place'); at[x .. ':' .. y] = true
        assert(x >= 10 and x + S.size <= W.frame.w - 10 + .01, 'inside the window')
        local p = W.order[i - 1]
        if p then
            local pc = S.Get(p.bag, p.slot).button.point
            if p.group == e.group then assert((x - pc[4] == step and y == pc[5]) or (x == 10 and pc[5] - y == step), 'together')
            else assert((x - pc[4] == step + 12 and y == pc[5]) or (x == 10 and pc[5] - y == step + 12), 'the gap') end
        end
        groups[e.group] = true
    end
    local n = 0; for _ in pairs(groups) do n = n + 1 end
    assert(n == 5 and #W.order == 22, 'weapon, armor, consumable, trade goods, free: ' .. n)
    B.Set('categoryGap', 'large')
    local a, b = S.Get(0, 1).button.point, S.Get(0, 2).button.point; assert(b[4] - a[4] == step + 20 and a[5] == b[5])
    B.Set('categoryGap', 'huge'); assert(B.Get('categoryGap') == 'large')
    B.Set('categoryGap', 'off'); b = S.Get(0, 2).button.point; assert(b[4] - S.Get(0, 1).button.point[4] == step and not W.order[1].group)
    end)
test('after Split: a name above every category, nothing overlaps; off, and gone after Sort', function()
    put(0, 1, 13); put(0, 2, 11); put(0, 3, 10); put(0, 4, 11); put(0, 5, 12); put(1, 1, 15); size[2] = 4; FAMILY = {[2] = 1}
    changed(2); ToggleAllBags(); for _, l in ipairs(W.headers) do assert(not l.shown) end
    split()
    local names, taken, h = {}, {}, 1
    for i, e in ipairs(W.order) do
        local c = S.Get(e.bag, e.slot).button.point
        if i == 1 or W.order[i - 1].group ~= e.group then
            local l = W.headers[h]; h = h + 1; names[#names + 1] = l.text
            assert(l.shown and l.point[2] == c[4] and l.point[3] - c[5] == 15, 'right above its first slot')
            for _, o in ipairs(taken) do assert(o[2] ~= l.point[3] or o[1] < l.point[2], 'names overlap') end
            taken[#taken + 1] = {l.point[2] + l:GetStringWidth(), l.point[3]}
            assert(l.point[2] + l:GetStringWidth() <= W.frame.w - 10)
        end
        assert(-c[5] + S.size < W.frame.h)
    end
    assert(table.concat(names, ',') == 'Weapons,Armor,Consumables,Trade goods,Free slots,Special bag', table.concat(names, ','))
    local first, wide = S.Get(0, 1).button.point, S.Get(0, 2).button.point
    assert(wide[4] - first[4] >= #'Weapons' * 6, 'room for the name over one slot')
    B.Set('categoryGap', 'off'); assert(W.headers[1].shown and W.order[1].group)
    B.Set('headers', false); assert(not W.headers[1].shown and not W.order[1].group)
    B.Set('headers', true); W.frame.sort.scripts.OnClick(); for _, l in ipairs(W.headers) do assert(not l.shown) end
end)
test('a used up item leaves its slot in its group', function()
    put(0, 1, 10); put(0, 2, 11); put(0, 3, 11); put(0, 4, 13); ToggleAllBags(); split()
    put(0, 2, nil); changed(0); ToggleAllBags(); step(); ToggleAllBags()
    assert(W.order[2].group == W.order[1].group and W.order[5].group == 'free')
end)
test('a big group over several rows, the next one below it', function()
    size[1] = 30; for s = 1, 25 do put(1, s, 13) end; put(1, 26, 15, 9); put(0, 1, 11); changed(0, 1); B.Set('headers', false); ToggleAllBags(); split()
    local first, second = S.Get(0, 1).button.point, S.Get(0, 2).button.point
    assert(bags[1][11].id == 15 and W.columns < 26 and second[4] == 10 and first[5] - second[5] == S.size + 4 + 12, ids(1))
    assert(-S.Get(1, 30).button.point[5] + S.size < W.frame.h)
end)
test('count, lock, cooldown, tooltip', function()
    put(0, 1, 12, 7); bags[0][1].cd = 30; ToggleAllBags()
    local c = S.Get(0, 1); local btn = c.button
    assert(btn.Count.text == 7 and btn.Count.shown and btn.Cooldown.cooldown[2] == 30)
    bags[0][1].locked = true; fire('ITEM_LOCK_CHANGED', 0, 1); assert(btn.icon.desaturated == true)
    fire('ITEM_LOCK_CHANGED', 16)                   -- an equipped item
    GameTooltip.owner = btn; calls = {}; changed(0); assert(calls.UpdateTooltip == 1)
    put(0, 1, nil); changed(0); assert(not btn.icon.shown and not btn.Count.shown and not btn.Cooldown.cooldown)
end)
test('a new bag in combat has its slots at once, from the spare buttons', function()
    ToggleAllBags(); step(); local n = buttons
    combat = true; size[2] = 36; fire('BAG_CONTAINER_UPDATE'); changed(2)
    assert(buttons == n and #W.order == 58 and S.Get(2, 36).placed and S.Get(2, 36).button:IsShown())
end)
test('a bag bigger than the spares, in combat: the rest after the fight', function()
    ToggleAllBags(); step(); local n = buttons
    combat = true; size[3] = 40; fire('BAG_CONTAINER_UPDATE'); changed(3)
    assert(buttons == n and S.Get(3, 36).placed and not S.Get(3, 37))
    combat = false; fire('PLAYER_REGEN_ENABLED'); step()
    assert(buttons == n + 4 and S.Get(3, 40).placed)
end)
test('a bag taken off: its slots go, the window shrinks', function()
    ToggleAllBags(); step(); local h = W.frame.h
    size[1] = 0; changed(1)
    assert(#W.order == 16 and not S.Get(1, 1).button:IsShown() and W.frame.h <= h)
end)
for _, combined in ipairs({true, false}) do
    local mode = combined and ' (combined bags)' or ' (separate bags)'
    test('keys open and close' .. mode, function()
        COMBINED = combined; size[5] = 6; changed(5)
        for _, open in ipairs({function() ToggleAllBags() end, function() ToggleBackpack() end, function() ToggleBag(1) end, function() ToggleBag(5) end}) do
            for _, close in ipairs({function() ToggleAllBags() end, function() ToggleBackpack() end, function() ToggleBag(1) end, function() ToggleBag(5) end, function() CloseAllBags() end}) do
                step(); open(); assert(W.IsShown(), 'open'); step(); close(); assert(not W.IsShown(), 'closed'); assert(not T.BlizzardOpen())
            end
        end
        for i = 1, 7 do assert(not _G['ContainerFrame' .. i]:GetParent():IsShown(), 'never seen') end
        assert(not ContainerFrameCombinedBags:GetParent():IsShown())
    end)
    test('a vendor opens and closes them; opened before by hand they stay' .. mode, function()
        COMBINED = combined
        local vendor = CreateFrame('Frame', 'MerchantFrame')
        OpenAllBags(vendor); assert(W.IsShown()); step(); CloseAllBags(vendor); assert(not W.IsShown())
        step(); ToggleAllBags(); step(); OpenAllBags(vendor); step(); CloseAllBags(vendor); assert(W.IsShown(), 'opened by hand')
    end)
    test('Close button, then one key press opens again' .. mode, function()
        COMBINED = combined
        ToggleAllBags(); step(); W.frame.close.scripts.OnClick()
        assert(not W.IsShown() and not T.BlizzardOpen() and T.active, 'closed, module still on')
        step(); ToggleAllBags(); assert(W.IsShown())
    end)
    test('open and close from NgcFarm' .. mode, function()
        COMBINED = combined
        assert(registered.shortcut.Open() == true and W.IsShown()); step()
        assert(registered.shortcut.Open() == true and not W.IsShown())
    end)
end
test('the game keyring button opens our window with the keyring row', function()
    put(-1, 1, 12); ToggleBag(-1)
    assert(W.IsShown() and S.Get(-1, 1).placed and S.Get(-1, 1).id == 12 and W.frame.keyring.title:IsShown())
    assert(S.Get(-1, 1).button:GetParent():GetID() == -1)
    for i = 1, 7 do assert(not _G['ContainerFrame' .. i]:GetParent():IsShown(), 'never seen') end
    step(); ToggleBag(-1); assert(not W.IsShown())
    step(); ToggleAllBags(); assert(W.IsShown() and not S.Get(-1, 1).placed, 'no row by default')
    step(); ToggleBag(-1); assert(W.IsShown() and S.Get(-1, 1).placed)
    step(); ToggleBag(-1); assert(W.IsShown() and not S.Get(-1, 1).placed)
    step(); ToggleBag(-1); step(); ToggleAllBags(); assert(not W.IsShown() and not T.BlizzardOpen())
end)
test('the key in the footer: only the row; a key dropped goes in', function()
    local key = B.Footer.key.scripts.OnClick
    ToggleAllBags(); step(); key(); assert(S.Get(-1, 1).placed); step(); key(); assert(not S.Get(-1, 1).placed and W.IsShown())
    CloseAllBags(); step(); ToggleBag(-1); step(); key(); assert(W.IsShown() and not S.Get(-1, 1).placed, 'the window stays')
    step(); ToggleAllBags(); assert(not W.IsShown(), 'one press closes it')
    step(); ToggleAllBags(); cursor = true; key(); assert(calls.putkey == 1 and not S.Get(-1, 1).placed)
end)
test('the Reagent Bag stays below the keyring, in one row up to 18 slots', function()
    size[5] = 18; changed(5); ToggleAllBags(); B.Footer.key.scripts.OnClick()
    local y = S.Get(5, 1).button.point[5]
    for slot = 1, 18 do assert(S.Get(5, slot).button.point[5] == y) end
    assert(y < S.Get(-1, 4).button.point[5] and -y + S.SIZE < W.frame.h)
end)
test('search by name, any case, at once; moves nothing; cleared on close', function()
    NAMES = {[10] = 'Iron Sword', [11] = '\195\137p\195\169e', [12] = 'Bread'}
    put(0, 1, 10); put(0, 2, 11); put(0, 3, 12); ToggleAllBags()
    local function dim() return (S.Get(0, 1).dim.shown and 1 or 0) .. (S.Get(0, 2).dim.shown and 1 or 0) .. (S.Get(0, 3).dim.shown and 1 or 0) end
    assert(dim() == '000'); W.frame.search:SetText('iRON'); assert(dim() == '011' and not S.Get(0, 4).dim.shown)
    W.frame.search:SetText('\195\169P'); assert(dim() == '101'); W.frame.search:SetText('%'); assert(dim() == '111')
    put(0, 4, 12); changed(0); assert(S.Get(0, 4).dim.shown, 'a new item too')
    W.frame.search:SetText(''); assert(dim() == '000' and moves == 0)
    W.frame.search:SetText('bread'); step(); ToggleAllBags(); step(); ToggleAllBags(); assert(dim() == '000')
end)
test('footer: free slots, gold, bags', function()
    put(0, 1, 10); ToggleAllBags(); local F = B.Footer
    assert(F.free.text == '21 / 22 free' and F.money.text == '12345c', F.free.text)
    assert(W.frame.free.text == '21 / 22 free', 'in the toolbar too')
    put(0, 2, 11); changed(0); assert(W.frame.free.text == '20 / 22 free', 'follows the bags')
    bags[0][2] = nil; changed(0)
    money = 5; fire('PLAYER_MONEY'); assert(F.money.text == '5c'); money = 12345
    assert(#F.bags == 5 and F.bags[1].icon.shown and not F.bags[2].icon.shown)
    local b = F.bags[2]
    b.scripts.OnClick(b); assert(not calls['put:32'], 'nothing on the cursor')
    cursor = true; b.scripts.OnReceiveDrag(b); assert(calls['put:32'] == 1)
    F.bags[1].scripts.OnDragStart(); assert(calls['pickup:31'] == 1)
    F.bags[1].scripts.OnEnter(F.bags[1]); assert(S.Get(1, 1).mark.shown and not S.Get(0, 1).mark.shown)
    F.bags[1].scripts.OnLeave(); assert(not S.Get(1, 1).mark.shown)
end)
test('Alt-Z hides the UI without closing the bags', function()
    ToggleAllBags(); W.frame.scripts.OnHide(W.frame)
    assert(T.BlizzardOpen() and #sounds == 1)
end)
test('another bag addon: stands down, until turned on by hand', function()
    loadedAddons.EllesmereUIBags = true; T.Apply()
    assert(not T.active and ContainerFrame1:GetParent() == ContainerFrameContainer and ContainerFrameCombinedBags:GetParent() == UIParent)
    ToggleAllBags(); assert(not W.IsShown()); step(); CloseAllBags(); step()
    SlashCmdList.NGCFARMBAGS(''); assert(W.IsShown() and not T.BlizzardOpen(), 'opens on its own'); step()
    B.Set('replace', true); assert(T.active and not W.IsShown()); step(); ToggleAllBags(); assert(W.IsShown())
end)
test('Gamepad interface: Blizzard bags stay', function() gamepad = true; T.Apply(); assert(not T.active and T.reason == 'gamepad') end)
test('replace off hands the bags back at once', function()
    ToggleAllBags(); step(); B.Set('replace', false)
    assert(not W.IsShown() and not T.active and ContainerFrame1:GetParent() == ContainerFrameContainer)
end)
test('toolbar: NgcFarm opens the main window, or raises it', function()
    ToggleAllBags(); W.frame.main.scripts.OnClick(); assert(calls['ngcfarm:show'] == 1)
    NgcFarmPanel = CreateFrame('Frame'); W.frame.main.scripts.OnClick(); assert(calls['ngcfarm:show'] == 1, 'never closes it'); NgcFarmPanel = nil
end)
test('position is saved by the bottom right corner', function()
    ToggleAllBags(); W.frame.right, W.frame.bottom = 900, 50; W.frame.bar.scripts.OnDragStop()
    local p = NgcFarmDB.modules.bags.windowPos; assert(p.x == -100 and p.y == 50 and W.frame.point[1] == 'BOTTOMRIGHT')
    W.ResetPosition(); assert(not NgcFarmDB.modules.bags.windowPos)
end)
test('grip: the left edge follows the mouse, the right corner stays; saved; right-click 100%', function()
    ToggleAllBags(); local f, g = W.frame, W.frame.grip.scripts
    NgcFarmDB.modules.bags.windowPos = {x = -100, y = 50}; W.Anchor(); f.right = 900
    MOUSE = 500; g.OnMouseDown(f.grip, 'LeftButton'); MOUSE = 420; f.grip.scripts.OnUpdate()
    assert(f.scale == 1.2 and NgcFarmDB.modules.bags.windowScale == 1.2)
    assert(math.abs(f.point[4] * 1.2 + 100) < 1e-6 and math.abs(f.point[5] * 1.2 - 50) < 1e-6, 'corner stays')
    MOUSE = -9999; f.grip.scripts.OnUpdate(); assert(f.scale == 1.6); MOUSE = 880; f.grip.scripts.OnUpdate(); assert(f.scale == .6)
    MOUSE = 420; f.grip.scripts.OnUpdate(); g.OnMouseUp(f.grip, 'LeftButton'); assert(not f.grip.scripts.OnUpdate and f.scale == 1.2)
    f.right, f.bottom = 750, 25; f.bar.scripts.OnDragStop()
    local p = NgcFarmDB.modules.bags.windowPos; assert(math.abs(p.x + 100) < 1e-6 and math.abs(p.y - 30) < 1e-6, 'moved while scaled')
    MOUSE = 420; g.OnMouseDown(f.grip, 'LeftButton'); f.grip.scripts.OnHide(); assert(not W.scaling and not f.grip.scripts.OnUpdate)
    f.right = 750; MOUSE = 500; g.OnMouseDown(f.grip, 'LeftButton'); MOUSE = 400; f.grip.scripts.OnUpdate(); g.OnMouseUp(f.grip, 'LeftButton')
    assert(f.scale == 1.5, 'from 120%: 400 wide to 500')
    g.OnMouseUp(f.grip, 'RightButton'); assert(f.scale == 1 and NgcFarmDB.modules.bags.windowScale == 1)
    W.SetScale(1.3); W.ResetPosition(); assert(f.scale == 1 and not NgcFarmDB.modules.bags.windowScale)
    NgcFarmDB.modules.bags.windowScale = 'x'; assert(W.Scale() == 1)
end)
test('settings page', function()
    local page = CreateFrame('Frame'); registered.Build(page, NgcFarmAPI)
    local t = page.toggles.split; assert(t.checked == true); t.checked = false; t.scripts.OnClick(t)
    assert(B.Get('split') == false and page.toggles.replace.checked == true)
    local g = page.toggles.categoryGap; assert(g.text == 'Medium'); g.scripts.OnClick(g); assert(g.text == 'Large' and B.Get('categoryGap') == 'large')
    registered.OnShow(page); assert(page.status.text:find('in place of', 1, true))
end)

local K = B.Bank
test('bank: our window in place of Blizzard\'s, with the bags; closes with it', function()
    put(6, 3, 10); put(0, 1, 11); openBank()
    assert(K.IsShown() and W.IsShown() and #K.order == 24 and not calls['blizzard bank seen'])
    local c = S.Get(6, 3); assert(c.button:GetID() == 3 and c.button:GetParent():GetID() == 6 and c.id == 10 and c.button:IsShown())
    assert(S.Get(0, 1).button:IsShown() and #W.order == 22, 'the bags keep their slots')
    W.Rebuild(); assert(c.button:IsShown() and c.placed, 'and the bank its own')
    assert(K.frame.free.text == '23 / 24 free' and not K.frame.extra.shown)
    closeBank(); assert(not K.IsShown() and not W.IsShown() and not calls.CloseBankFrame)
end)
test('bank: bags opened by hand stay; Close and Escape end the visit once', function()
    ToggleAllBags(); step(); openBank(); K.frame.close.scripts.OnClick()
    assert(calls.CloseBankFrame == 1 and W.IsShown()); closeBank(); assert(calls.CloseBankFrame == 1)
    openBank(); local listed; for _, n in ipairs(UISpecialFrames) do if n == 'NgcFarmBankWindow' then listed = true end end
    assert(listed); K.frame.scripts.OnHide(K.frame); assert(calls.CloseBankFrame == 1, 'Alt-Z keeps it')
end)
test('bank: Split and Sort work on the bank only, apart from the bags', function()
    put(6, 1, 13); put(6, 2, 12); put(6, 5, 10); put(0, 1, 13); put(0, 2, 10); openBank()
    BANK_MAY = {[6] = true, [7] = true}; MAY_MOVE = true; K.frame.split.scripts.OnClick()
    for _ = 1, 400 do if not B.Split.run then break end; step() end
    assert(not B.Split.run and ids(6):find('^10 12 13 0') and ids(0):find('^13 10'), ids(6))
    assert(K.order[1].group == 1 and K.headers[1].shown and not W.order[1].group and not B.SplitView())
    K.frame.sort.scripts.OnClick(); assert(calls['SortBank:0'] == 1 and not calls.SortBags and not K.order[1].group)
end)
test('bank: closing it stops its Split', function()
    for s = 1, 20 do put(6, s, ({15, 13, 12, 11, 10})[s % 5 + 1]) end; openBank()
    BANK_MAY = {[6] = true}; MAY_MOVE = true; K.frame.split.scripts.OnClick(); step(); closeBank()
    local n = moves; assert(not B.Split.run and chat[1]:find('closed', 1, true)); step(5); assert(moves == n)
end)
test('bank: search, new item, lock, a bag put in', function()
    NAMES = {[10] = 'Sword', [11] = 'Helm'}; put(6, 1, 10); put(6, 2, 11); put(0, 1, 11); openBank()
    K.frame.search:SetText('SWO'); assert(not S.Get(6, 1).dim.shown and S.Get(6, 2).dim.shown and not S.Get(0, 1).dim.shown)
    put(6, 4, 11); bankEvent('BAG_UPDATE', 6); step(); assert(S.Get(6, 4).id == 11 and S.Get(6, 4).dim.shown)
    bags[6][1].locked = true; bankEvent('ITEM_LOCK_CHANGED', 6, 1); assert(S.Get(6, 1).button.icon.desaturated)
    size[7] = 10; bags[-2][2] = {id = 10, count = 1}; bankEvent('BAG_CONTAINER_UPDATE'); step()
    assert(#K.order == 34 and K.bags[2].icon.shown and not K.bags[1].shown)
    K.bags[2].scripts.OnEnter(K.bags[2]); assert(S.Get(7, 1).mark.shown and calls['bagtip:-2:2'] == 1)
    K.bags[2].scripts.OnClick(); assert(calls['bankbag:2'] == 1)
end)
test('bank: Blizzard\'s button over the next slot to buy; none bought yet', function()
    openBank(); assert(K.buy.shown and K.bags[3].plus.shown and K.buy.attributes.overrideBankType == 0)
    BANK.tabs[0] = {6, 7, 8}; size[8] = 0; bankEvent('BANK_TABS_CHANGED', 0); step(); assert(not K.buy.shown)
    BANK.tabs[0] = {}; bankEvent('BANK_TABS_CHANGED', 0); step()
    assert(K.buy.shown and K.bags[1].shown and K.frame.message.shown and #K.order == 0)
end)
test('Warband bank: right-click in the bags goes there, else the game\'s own click', function()
    BANK.view[2] = true; put(0, 1, 10); put(0, 2, 12); put(0, 3, 11); bags[0][3].refund = true
    local used = {}; local old = C_Container.UseContainerItem; C_Container.UseContainerItem = function(...) used[#used + 1] = {...} end
    openBank(); local c = S.Get(0, 1); assert(not (c.catcher and c.catcher.shown), 'character bank: untouched')
    K.frame.view.scripts.OnClick(); assert(#K.order == 20 and K.frame.extra.shown and K.frame.money.text == '77c' and c.catcher.shown)
    c.catcher.scripts.OnClick(); assert(#used == 1 and used[1][1] == 0 and used[1][2] == 1 and used[1][4] == 2)
    S.Get(0, 2).catcher.scripts.OnClick(); S.Get(0, 3).catcher.scripts.OnClick(); S.Get(0, 9).catcher.scripts.OnClick()
    assert(#used == 1 and #chat == 2); K.frame.deposit.scripts.OnClick(); assert(not calls['auto:2'] and #chat == 3)
    bags[0][3].refund = nil; K.frame.deposit.scripts.OnClick(); assert(calls['auto:2'] == 1)
    K.frame.give.scripts.OnClick(); assert(calls['popup:BANK_MONEY_DEPOSIT:2'] == 1)
    modifier = true; bankEvent('MODIFIER_STATE_CHANGED'); assert(not c.catcher.shown); modifier = false; bankEvent('MODIFIER_STATE_CHANGED'); assert(c.catcher.shown)
    combat = true; bankEvent('PLAYER_REGEN_DISABLED'); assert(not c.catcher.shown); combat = false; bankEvent('PLAYER_REGEN_ENABLED'); assert(c.catcher.shown)
    K.frame.view.scripts.OnClick(); assert(not c.catcher.shown and #K.order == 24); K.frame.view.scripts.OnClick()
    closeBank(); assert(not c.catcher.shown, 'gone with the bank'); C_Container.UseContainerItem = old
end)
test('Warband bank in use elsewhere, or the only one', function()
    BANK.view = {[0] = false, [2] = true}; openBank(); assert(K.type == 2 and #K.order == 20); closeBank()
    BANK.locked = 1; openBank(); assert(#K.order == 0 and K.frame.message.shown and not K.frame.extra.shown)
    K.frame.sort.scripts.OnClick(); assert(not calls['SortBank:2'] and #chat == 1)
end)
test('bank opened in a fight: missing slots come after it', function()
    size[6] = 60; combat = true; openBank(); assert(K.missing and not S.Get(6, 60))
    combat = false; bankEvent('PLAYER_REGEN_ENABLED'); step(); assert(S.Get(6, 60).placed and not K.missing)
end)
test('bank off, bags off, another bag addon: Blizzard\'s bank stays', function()
    assert(K.active and BankFrame.parent ~= UIParent)
    B.Set('bank', false); assert(not K.active and BankFrame.parent == UIParent); openBank(); assert(not K.IsShown()); closeBank()
    B.Set('bank', true); assert(K.active); B.Set('replace', false); assert(not K.active and BankFrame.parent == UIParent)
    loadedAddons.Baganator = true; B.Set('replace', true); assert(T.active and not K.active)
    loadedAddons = {EnhanceQoLBags = true}; local on = false; EnhanceQoL = {Bags = {IsEnabled = function() return on end}}
    K.Apply(); assert(K.active, 'loaded, its bags off'); on = true; K.Apply(); assert(not K.active)
end)
test('EllesmereUI Bags under ours: its bank is hidden, and given back', function()
    B.Set('bank', false); EUI_BankFrame = CreateFrame('Frame', 'EUI_BankFrame', UIParent); EUI_BankFrame.shown = false
    loadedAddons.EllesmereUIBags = true; B.Set('replace', true); B.Set('bank', true)
    assert(K.active and not EUI_BankFrame.parent.shown); openBank(); assert(K.IsShown()); closeBank()
    B.Set('bank', false); assert(EUI_BankFrame.parent == UIParent); EUI_BankFrame = nil
end)
test('bank window: place saved, scaled with the bags', function()
    openBank(); K.frame.left, K.frame.top = 100, 700; K.frame.bar.scripts.OnDragStop()
    local p = NgcFarmDB.modules.bags.bankPos; assert(p.x == 100 and p.y == -100 and K.frame.point[1] == 'TOPLEFT')
    W.SetScale(1.25); assert(K.frame.scale == 1.25 and K.frame.point[4] == 80); W.ResetPosition(); assert(not NgcFarmDB.modules.bags.bankPos and K.frame.scale == 1)
end)

test('bank grip: the right edge follows the mouse, the bags keep their scale', function()
    openBank(); local f, g = K.frame, K.frame.grip.scripts; f.left = 100
    MOUSE = 500; g.OnMouseDown(f.grip, 'LeftButton'); MOUSE = 580; f.grip.scripts.OnUpdate(); g.OnMouseUp(f.grip, 'LeftButton')
    assert(f.scale == 1.2 and NgcFarmDB.modules.bags.bankScale == 1.2 and W.Scale() == 1 and not f.grip.scripts.OnUpdate)
    assert(math.abs(f.point[4] * 1.2 - 40) < 1e-6, 'the left corner stays')
    W.SetScale(.8); assert(f.scale == 1.2, 'its own from now on')
    g.OnMouseUp(f.grip, 'RightButton'); assert(f.scale == 1 and W.Scale() == .8)
    MOUSE = 500; g.OnMouseDown(f.grip, 'LeftButton'); MOUSE = 9999; f.grip.scripts.OnUpdate(); assert(f.scale == 1.6); closeBank(); assert(not K.scaling)
    W.ResetPosition(); assert(not NgcFarmDB.modules.bags.bankScale and f.scale == 1)
end)

test('banker chat: the bank option at once; not with Shift, a quest, another npc or switched off', function()
    local options, quests, shift, chosen = {}, 0, false, {}
    IsShiftKeyDown = function() return shift end
    C_GossipInfo = {GetOptions = function() return options end, GetNumAvailableQuests = function() return quests end,
        GetNumActiveQuests = function() return 0 end, SelectOption = function(id) chosen[#chosen + 1] = id end}
    options = {{name = 'Gildia', icon = 132053, gossipOptionID = 5}, {name = 'Bank', icon = 132050, gossipOptionID = 7}}
    bankEvent('GOSSIP_SHOW'); assert(#chosen == 1 and chosen[1] == 7)
    shift = true; bankEvent('GOSSIP_SHOW'); shift = false; quests = 1; bankEvent('GOSSIP_SHOW'); quests = 0; assert(#chosen == 1)
    B.Set('skipGossip', false); bankEvent('GOSSIP_SHOW'); assert(#chosen == 1); B.Set('skipGossip', true)
    options = {{name = 'I would like to check my deposit box.', icon = 132053, gossipOptionID = 9}}; bankEvent('GOSSIP_SHOW'); assert(chosen[2] == 9)
    options = {{name = 'Train me', icon = 132058, gossipOptionID = 3}}; bankEvent('GOSSIP_SHOW'); assert(#chosen == 2)
    C_GossipInfo = nil
end)

setBank()
T.events.scripts.OnEvent(T.events, 'PLAYER_LOGIN'); fire('PLAYER_ENTERING_WORLD'); step(2)
assert(calls.consoleport == 1, 'ConsolePort knows the window')
for _ = 1, 30 do step() end
assert(S.spared and S.Get(4, 36), 'spare buttons made over the next frames')
local passed, failed = 0, {}
for _, t in ipairs(tests) do
    local ok, err = xpcall(function() reset(); t[2]() end, function(e) return tostring(e) .. '\n' .. debug.traceback() end)
    if ok then passed = passed + 1 else failed[#failed + 1] = t[1] .. ': ' .. err end
end
for _, f in ipairs(failed) do print('FAIL ' .. f) end
print(passed .. '/' .. #tests .. ' passed')
return passed, #tests, table.concat(failed, '\n')
