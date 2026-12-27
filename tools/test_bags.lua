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
    'UpdateJunkItem', 'AddLine', 'RegisterForClicks', 'ClearFocus'}) do F[k] = function() end end
function F:SetColorTexture(...) self.color = {...} end
function F:SetScript(k, v) self.scripts[k] = v end
function F:HookScript(k, fn) self.hooks = self.hooks or {}; self.hooks[k] = fn end
function F:GetEffectiveScale() return SCALE or 1 end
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
function F:Hide() if self.shown then self.shown = false; if self.scripts.OnHide then self.scripts.OnHide(self) end end end
function F:SetText(t) self.text = t; if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end end
function F:SetInventoryItem() return false end
function F:GetText() return self.text end
function F:SetChecked(v) self.checked = v end
function F:GetChecked() return self.checked end
function F:SetTexture(t) self.texture = t end
function F:SetDesaturated(v) self.desaturated = v end
function F:SetCooldown(s, d) self.cooldown = {s, d} end
function F:Clear() self.cooldown = nil end
function F:GetRight() return self.right end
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
UIParent = CreateFrame('Frame', 'UIParent'); UIParent.right, UIParent.bottom = 1000, 0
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
Enum = {BagIndex = {Keyring = -1, Backpack = 0, ReagentBag = 5},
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
    GetContainerNumFreeSlots = function(b) local n = size[b]; for _ in pairs(bags[b]) do n = n - 1 end return n, 0 end,
    GetContainerItemInfo = function(b, s)
        call('info')
        local it = bags[b][s]
        if it then return {itemID = it.id, iconFileID = it.id, stackCount = it.count, isFiltered = (SEARCH or '') ~= '' and SEARCH ~= tostring(it.id), isLocked = it.locked or false, quality = ITEMS[it.id][3], hyperlink = 'x'} end
    end,
    GetContainerItemCooldown = function(b, s) local it = bags[b][s]; if it and it.cd then return 90, it.cd, 1 end return 0, 0, 1 end,
    GetContainerItemQuestInfo = function(b, s) local it = bags[b][s]; return it and it.quest or {isQuestItem = false, isActive = false} end,
    SortBags = function() call('SortBags') end,
    ContainerIDToInventoryID = function(b) return 30 + b end,
    SetItemSearch = function(s) SEARCH = s end,
}
for _, k in ipairs({'PickupContainerItem', 'SplitContainerItem', 'UseContainerItem'}) do C_Container[k] = function() error('the addon moved or used an item: ' .. k) end end
C_Item = {GetItemInfoInstant = function(id) local i = ITEMS[id]; return id, '', '', '', 1, i[1], i[2] end}
C_NewItems = {IsNewItem = function(b, s) return bags[b][s] ~= nil and bags[b][s].new or false end, RemoveNewItem = function() call('RemoveNewItem') end}
local green = {r = 0, g = 1, b = 0}
ColorManager = {GetColorDataForBagItemQuality = function(q) if q and q >= 1 then return green end end}
C_ActionBar = {ShouldShowKeyring = function() return true end}
function GetKeyRingSize() return math.min(size[-1], 4) end
local cursor, money = false, 12345
function CursorHasItem() return cursor end
function PutItemInBag(inv) call('put:' .. inv) end
function PickupBagFromSlot(inv) call('pickup:' .. inv) end
function PutKeyInKeyRing() call('putkey') end
function GetInventoryItemTexture(_, inv) return (size[inv - 30] or 0) > 0 and 'bag' or nil end
function GetMoney() return money end
ConsolePort = {AddInterfaceCursorFrame = function(_, f) call('consoleport'); assert(f == NgcFarmBagsWindow and f.scripts.OnShow and f.scripts.OnHide and not f.shown) end}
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
for _, name in ipairs({'Core.lua', 'Slots.lua', 'Footer.lua', 'Window.lua', 'Takeover.lua', 'UI.lua'}) do assert(loadfile(name))('NgcFarm_Bags', ns) end
local B = ns.B
local S, W, T = B.Slots, B.Window, B.Takeover
local function fire(event, ...) if W.events.events[event] then W.events.scripts.OnEvent(W.events, event, ...) end end
local function order() local o = {}; for _, e in ipairs(W.order) do local it = bags[e.bag][e.slot]; o[#o + 1] = it and it.id or 0 end return o end
local function head(n) return table.concat({unpack(order(), 1, n)}, ' ') end
local function changed(...) for _, b in ipairs({...}) do fire('BAG_UPDATE', b) end fire('BAG_UPDATE_DELAYED'); step() end

local tests = {}
local function test(name, fn) tests[#tests + 1] = {name, fn} end
local function reset()
    combat, cursor = false, false; step(10)
    CloseAllBags(); W.Hide(); step(10)
    setBags(); COMBINED = true; loadedAddons = {}; gamepad = false; NgcFarmDB = {}
    T.Apply(); fire('PLAYER_REGEN_ENABLED'); step(10); calls = {}; sounds = {}; chat = {}; GameTooltip.owner = nil
end

test('registered, defaults on', function()
    assert(registered.id == 'bags' and registered.Build and registered.shortcut.Open)
    assert(B.Get('qualityBorders') == true and B.Get('organize') == true and T.active)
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
test('organize: by type, gray last, free slots at the end; off: bag order', function()
    put(0, 1, 14); put(0, 3, 13, 5); put(0, 9, 12); put(1, 2, 10); put(1, 4, 11); put(0, 2, 13, 20)
    ToggleAllBags()
    assert(head(7) == '10 11 12 13 13 14 0', head(7))
    assert(W.order[4].slot == 2, 'the bigger stack first')
    B.Set('organize', false)
    assert(head(4) == '14 13 13 0', head(4))
    assert(NgcFarmDB.modules.bags.organize == false, 'saved')
end)
test('the Reagent Bag keeps its order', function()
    size[5] = 4; put(5, 1, 15); put(5, 2, 10); changed(5)
    ToggleAllBags()
    assert(S.Get(5, 1).button.point[4] < S.Get(5, 2).button.point[4])
    for _, e in ipairs(W.order) do assert(e.bag ~= 5) end
end)
test('looting changes one slot and never the order; opening again orders', function()
    put(0, 1, 13); ToggleAllBags()
    put(0, 5, 10); changed(0)
    assert(head(1) == '13', 'order kept'); assert(S.Get(0, 5).id == 10, 'item drawn')
    step(); ToggleAllBags(); step(); ToggleAllBags()
    assert(head(2) == '10 13', head(2))
end)
test('only changed bags are drawn, once per burst; nothing while closed', function()
    ToggleAllBags(); step(); calls = {}
    fire('BAG_UPDATE', 1); fire('BAG_UPDATE', 1); fire('BAG_UPDATE_DELAYED'); fire('BAG_UPDATE_DELAYED'); step()
    assert(calls.info == 6, 'the 6 slots of bag 1: ' .. tostring(calls.info))
    step(); ToggleAllBags(); step(); calls = {}
    changed(0, 1); assert(not calls.info)
end)
test('Sort: Blizzard once, order follows while it settles, refused in combat', function()
    put(0, 5, 13); ToggleAllBags(); step()
    W.frame.sort.scripts.OnClick()
    assert(calls.SortBags == 1)
    put(0, 5, nil); put(0, 1, 13); put(0, 2, 10); changed(0)
    assert(head(3) == '10 13 0', head(3))
    step(10); put(0, 3, 11); changed(0)
    assert(head(3) == '10 13 11', 'settled: no reordering'); assert(calls.SortBags == 1)
    combat = true; W.frame.sort.scripts.OnClick()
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
test('groups: same type together, a gap between types, every slot once and real', function()
    put(0, 1, 13); put(0, 2, 11); put(0, 3, 10); put(0, 4, 11); put(0, 5, 14); put(1, 1, 15); put(1, 2, 12)
    ToggleAllBags()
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
    assert(n == 6 and #W.order == 22, 'weapon, armor, consumable, trade goods, gray, free: ' .. n)
    B.Set('categoryGap', 'large')
    local a, b = S.Get(0, 3).button.point, S.Get(0, 2).button.point; assert(b[4] - a[4] == step + 20 and a[5] == b[5])
    B.Set('categoryGap', 'huge'); assert(B.Get('categoryGap') == 'large')
end)
test('a big group over several rows, the next one below it', function()
    size[1] = 30; for s = 1, 25 do put(1, s, 13) end; put(0, 1, 14); changed(0, 1); ToggleAllBags()
    local last, grey = S.Get(1, 25).button.point, S.Get(0, 1).button.point
    assert(W.columns < 25 and grey[4] == 10 and last[5] - grey[5] == S.size + 4 + 12)
    assert(-S.Get(0, 16).button.point[5] + S.size < W.frame.h)
end)
test('By type switch: at once, saved, shows its state, page follows', function()
    put(0, 1, 13); put(0, 2, 10); ToggleAllBags(); local t = W.frame.types
    local on = t.skinEdge; assert(head(2) == '10 13')
    t.scripts.OnClick()
    assert(head(2) == '13 10' and NgcFarmDB.modules.bags.organize == false and t.skinEdge ~= on)
    local a, b = S.Get(0, 1).button.point, S.Get(0, 2).button.point; assert(b[4] - a[4] == S.size + 4, 'plain grid')
    assert(not calls.SortBags); t.scripts.OnClick(); assert(head(2) == '10 13' and t.skinEdge == on)
end)
test('grouping never touches the Reagent Bag', function()
    size[5] = 6; for s, id in ipairs({15, 10, 14, 11}) do put(5, s, id) end; changed(5); ToggleAllBags()
    for s = 2, 6 do assert(S.Get(5, s).button.point[4] - S.Get(5, s - 1).button.point[4] == S.size + 4) end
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
test('search dims the other items and is cleared on close', function()
    put(0, 1, 10); put(0, 2, 11); ToggleAllBags()
    W.frame.search:SetText('10'); fire('INVENTORY_SEARCH_UPDATE')
    assert(SEARCH == '10' and S.Get(0, 2).dim.shown and not S.Get(0, 1).dim.shown and not S.Get(0, 3).dim.shown)
    put(0, 3, 11); changed(0); assert(S.Get(0, 3).dim.shown, 'a new item too')
    step(); ToggleAllBags(); assert(SEARCH == ''); step(); ToggleAllBags(); assert(not S.Get(0, 2).dim.shown)
end)
test('footer: free slots, gold, bags', function()
    put(0, 1, 10); ToggleAllBags(); local F = B.Footer
    assert(F.free.text == '21 / 22 free' and F.money.text == '12345c', F.free.text)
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
test('settings page', function()
    local page = CreateFrame('Frame'); registered.Build(page, NgcFarmAPI)
    local t = page.toggles.organize; assert(t.checked == true); t.checked = false; t.scripts.OnClick(t)
    assert(B.Get('organize') == false and page.toggles.replace.checked == true)
    local g = page.toggles.categoryGap; assert(g.text == 'Medium'); g.scripts.OnClick(g); assert(g.text == 'Large' and B.Get('categoryGap') == 'large')
    registered.OnShow(page); assert(page.status.text:find('in place of', 1, true))
end)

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
