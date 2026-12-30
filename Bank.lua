local _, ns = ...
-- The bank window: the character bank and the Warband bank, with the slots, search, Sort and Split of
-- the bags window.
--  * Blizzard's bank frame is put under a hidden parent. It still counts as shown and still names the
--    character bank as the active one, which is what a right-click in the bags asks it. Nothing is ever
--    written into it, and no function of it is called: that would taint using items.
--  * It is therefore never told about the Warband bank. While that is on view, a right-click in the
--    bags is caught by a button of ours over each bag slot (K.WarbandClicks).
--  * Buying a slot is protected: Blizzard's own purchase button lies over the next one to buy.
--  * On only while our bags replace Blizzard's. Another addon that shows a bank keeps it, except
--    EllesmereUI Bags: when our bags were turned on over it by hand, its bank is hidden as well.
local B = ns.B
local S, W, G, T = B.Slots, B.Window, B.Grid, B.Takeover
local K = {active = false, headers = {}, dirty = {}, query = '', bags = {}, parents = {}}
B.Bank = K

local API = _G.NgcFarmAPI
local PAD, FOOT = G.PAD, W.FOOT
local DEFAULT_X, DEFAULT_Y = 40, -110               -- from the top left corner of the screen
local ICON, GAP = 22, 3
local TYPE = type(Enum) == 'table' and Enum.BankType or {}
local CHARACTER, ACCOUNT = TYPE.Character, TYPE.Account
local PARKED = {'BankFrame', 'EUI_BankFrame'}

local function bank(name, ...)
    local fn = type(C_Bank) == 'table' and C_Bank[name]
    if fn then return fn(...) end
end

---------------------------------------------------------------------------------------------
-- What the bank holds
---------------------------------------------------------------------------------------------
-- The bought tabs in order. The first is the bank itself, each other one a slot for a bag.
function K.Tabs()
    local ids = {}
    for i, tab in ipairs(K.type and bank('FetchPurchasedBankTabData', K.type) or {}) do ids[i] = tab.ID end
    return ids
end
function K.Locked() return bank('FetchBankLockedReason', K.type) ~= nil end
function K.Sizes()
    local out = {tostring(K.type), tostring(K.Locked())}
    for _, bag in ipairs(K.Tabs()) do out[#out + 1] = B.NumSlots(bag) end
    return table.concat(out, ',')
end
-- For Split and Sort; each bank remembers for itself whether it was split.
function K.Target()
    local kind = K.type
    return {key = kind == ACCOUNT and 'splitViewWarband' or 'splitViewBank', bank = true, Bags = K.Tabs,
        Sort = function() C_Container.SortBank(kind) end}
end
-- Can the items be moved now? If not: why.
function K.Usable()
    if K.Locked() then return false, 'The Warband bank is in use by another of your characters.' end
    if #K.Tabs() == 0 then return false, 'No bank slots yet.' end
    return true
end

---------------------------------------------------------------------------------------------
-- The frame
---------------------------------------------------------------------------------------------
local function say(ok, why) if not ok and why then B.Say(why) end end
local function tool(f, text, x, title, can, lines, click)
    local b = API.UI.button(f.bar, text, 0, 0, 84, click)
    b:ClearAllPoints(); b:SetPoint('CENTER', f.bar, 'CENTER', x, 0)
    W.Hover(b, title, function()
        local ok, why = K.Usable()
        if ok then ok, why = can() end
        if not ok then return {{why, warn = true}} end
        return lines
    end)
    return b
end
function K.Create()
    if K.frame then return K.frame end
    local kit = API.UI
    local dim, line = kit.THEME.dim, kit.THEME.line
    local f = W.NewFrame('NgcFarmBankWindow', function() K.SavePosition() end)
    K.frame = f
    f.view = kit.button(f.bar, '', 6, -5, 110, function() K.Switch() end)
    W.Hover(f.view, 'Bank', function()
        local other = K.Other()
        if not other then return {K.type == ACCOUNT and 'Warband bank.' or 'Character bank.'} end
        return {other == ACCOUNT and 'Click to open the Warband bank.' or 'Click to open your character bank.'}
    end)
    f.sort = tool(f, 'Sort', 25, 'Sort', B.CanSort, {"Blizzard's bank sorting."}, function()
        local ok, why = K.Usable()
        if ok then ok, why = B.Sort(K.Target()) end
        say(ok, why)
    end)
    f.split = tool(f, 'Split', 115, 'Split', B.Split.Can, {'Groups items in this bank by type. Keeps stacks intact and skips specialty bags.'}, function()
        local ok, why = K.Usable()
        if ok then ok, why = B.Split.Start(K.Target()) end
        say(ok, why)
    end)
    W.NewSearch(f, function(text) K.Search(text) end)
    f.message = kit.label(f, '', PAD, 0, 400, 12)
    f.message:SetTextColor(dim[1], dim[2], dim[3])

    local function row(y)
        local r = CreateFrame('Frame', nil, f)
        r:SetPoint('BOTTOMLEFT', PAD, y); r:SetPoint('BOTTOMRIGHT', -PAD, y); r:SetHeight(FOOT - 1)
        local rule = r:CreateTexture(nil, 'ARTWORK')
        rule:SetPoint('TOPLEFT', -PAD + 1, 0); rule:SetPoint('TOPRIGHT', PAD - 1, 0); rule:SetHeight(1)
        rule:SetColorTexture(line[1], line[2], line[3], 1)
        return r
    end
    local function rowButton(r, text, x, width, click)
        local b = kit.button(r, text, 0, 0, width, click)
        b:ClearAllPoints(); b:SetPoint(x < 0 and 'RIGHT' or 'LEFT', x < 0 and x + 1 or x, 0)
        return b
    end
    -- the bags in the bank and the free slots
    f.foot = row(1)
    f.free = kit.label(f.foot, '', 0, 0, 90, 12)
    f.free:ClearAllPoints(); f.free:SetPoint('RIGHT', -10, 0); f.free:SetJustifyH('RIGHT')
    f.free:SetTextColor(dim[1], dim[2], dim[3])
    -- only for a bank that has these
    f.extra = row(FOOT)
    f.deposit = rowButton(f.extra, 'Deposit items', 0, 110, function() K.DepositItems() end)
    W.Hover(f.deposit, 'Deposit items', {"Blizzard's button: puts everything that belongs in this bank into it."})
    f.take = rowButton(f.extra, 'Withdraw', -1, 74, function() K.Money('BANK_MONEY_WITHDRAW', 'BANK_MONEY_DEPOSIT', 'CanWithdrawMoney') end)
    W.Hover(f.take, 'Withdraw gold', {})
    f.give = rowButton(f.extra, 'Deposit', -79, 74, function() K.Money('BANK_MONEY_DEPOSIT', 'BANK_MONEY_WITHDRAW', 'CanDepositMoney') end)
    W.Hover(f.give, 'Deposit gold', {})
    f.money = kit.label(f.extra, '', 0, 0, 120, 12)
    f.money:ClearAllPoints(); f.money:SetPoint('RIGHT', -160, 0); f.money:SetJustifyH('RIGHT')

    W.NewGrip(K, 'RIGHT')
    f:SetScript('OnShow', function() K.Rebuild() end)
    f:SetScript('OnHide', K.OnHide)
    if type(UISpecialFrames) == 'table' then table.insert(UISpecialFrames, 'NgcFarmBankWindow') end      -- Escape
    K.Anchor()
    if type(ConsolePort) == 'table' and ConsolePort.AddInterfaceCursorFrame then ConsolePort:AddInterfaceCursorFrame(f) end
    return f
end

-- The top left corner is kept. The scale is that of the bags window until the bank's grip was used.
function K.Scale()
    local own = B.Num(B.DB().bankScale)
    return own and W.Limit(own) or W.Scale()
end
function K.SetScale(scale)
    B.DB().bankScale = W.Limit(scale)
    K.Anchor()
end
function K.Anchor()
    if not K.frame then return end
    local p = B.DB().bankPos
    local x, y = DEFAULT_X, DEFAULT_Y
    if type(p) == 'table' and B.Num(p.x) and B.Num(p.y) then x, y = p.x, p.y end
    local s = K.Scale()
    K.frame:SetScale(s)
    K.frame:ClearAllPoints()
    K.frame:SetPoint('TOPLEFT', UIParent, 'TOPLEFT', x / s, y / s)
end
function K.SavePosition()
    local left, top, edge = K.frame:GetLeft(), K.frame:GetTop(), UIParent:GetTop()
    local s = K.Scale()
    if left and top and edge then B.DB().bankPos = {x = left * s - (UIParent:GetLeft() or 0), y = top * s - edge} end
    K.Anchor()
end

---------------------------------------------------------------------------------------------
-- Search
---------------------------------------------------------------------------------------------
function K.Matches(name) return W.Fits(name, K.query) end
function K.Search(text)
    local query = W.Query(text)
    if query == K.query then return end
    K.query = query
    if K.IsShown() then S.Each(function(cell) S.PaintSearch(cell) end, nil, K) end
end

---------------------------------------------------------------------------------------------
-- The bags in the bank
---------------------------------------------------------------------------------------------
local function container()
    local index = Enum.BagIndex
    return K.type == ACCOUNT and index.Accountbanktab or index.Characterbanktab
end
-- The price of the next slot and whether it can be paid; nil when there is none to buy.
local function nextPrice()
    if not bank('CanPurchaseBankTab', K.type) then return nil end
    local tab = bank('FetchNextPurchasableBankTabData', K.type)
    if tab then return tab.tabCost, tab.canAfford end
end
local function bagButton(n)
    if K.bags[n] then return K.bags[n] end
    local kit = API.UI
    local b = CreateFrame('Button', nil, K.frame.foot, 'BackdropTemplate')
    K.bags[n] = b
    b:SetSize(ICON, ICON)
    kit.skin(b, kit.THEME.control, kit.THEME.controlEdge)
    b.icon = b:CreateTexture(nil, 'ARTWORK')
    b.icon:SetPoint('TOPLEFT', 1, -1); b.icon:SetPoint('BOTTOMRIGHT', -1, 1)
    b.icon:SetTexCoord(.07, .93, .07, .93)
    b.plus = kit.label(b, '+', 7, -4, 14, 13)
    b:RegisterForClicks('LeftButtonUp'); b:RegisterForDrag('LeftButton')
    local function pick() if b.bag then C_Container.PickupContainerItem(container(), n) end end
    b:SetScript('OnClick', pick); b:SetScript('OnDragStart', pick); b:SetScript('OnReceiveDrag', pick)
    b:SetScript('OnEnter', function(self)
        if not self.bag then return kit.tooltip(self, 'Bank bag slot', {'Not bought yet.'}) end
        S.MarkBag(self.bag, K)
        if not self.full then return kit.tooltip(self, 'Empty bank bag slot', {'Drop a bag here.'}) end
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
        GameTooltip:SetBagItem(container(), n)
        GameTooltip:Show()
    end)
    b:SetScript('OnLeave', function() S.MarkBag(nil, K); GameTooltip:Hide() end)
    return b
end
local function buyButton(over)
    local buy = K.buy
    if not over then
        if buy then buy:Hide() end
        return
    end
    if not buy then
        buy = CreateFrame('Button', nil, K.frame.foot, 'BankPanelPurchaseButtonScriptTemplate')
        K.buy = buy
        W.Hover(buy, 'Buy a bank slot', function()
            local price, can = nextPrice()
            return {price and {API.Money(price), warn = can == false} or 'Nothing to buy.'}
        end)
    end
    buy:SetAttribute('overrideBankType', K.type)
    buy:ClearAllPoints(); buy:SetAllPoints(over)
    buy:SetFrameLevel((over:GetFrameLevel() or 1) + 5)
    buy:Show()
end
function K.PaintFooter()
    local f, tabs = K.frame, K.Tabs()
    local most = K.Locked() and 0 or B.Num(bank('FetchMaxNumBankTabs', K.type)) or #tabs
    local x, over = 0, nil
    local price = nextPrice()
    for _, b in ipairs(K.bags) do b:Hide() end
    for n = 1, most do
        local b = bagButton(n)
        -- the first tab is the bank itself: a button only while it is not bought
        if n > 1 or #tabs == 0 then
            b.bag = tabs[n]
            local info = b.bag and B.Info(container(), n)
            b.full = info and true or false
            b.icon:SetShown(b.full)
            if info then b.icon:SetTexture(info.iconFileID) end
            local buyable = n == #tabs + 1 and price ~= nil
            b.plus:SetShown(buyable)
            b:SetAlpha((b.bag or buyable) and 1 or .35)
            b:ClearAllPoints(); b:SetPoint('LEFT', x, 0)
            b:Show()
            if buyable then over = b end
            x = x + ICON + GAP
        end
    end
    buyButton(over)
    local free, slots = B.Space(tabs)
    f.free:SetText(('%d / %d free'):format(free, slots))
    local ok = K.Usable()
    f.deposit:SetShown(ok and K.HasDeposit()); f.money:SetShown(ok and K.HasMoney())
    f.give:SetShown(ok and K.HasMoney()); f.take:SetShown(ok and K.HasMoney())
    if K.HasMoney() then f.money:SetText(API.Money(B.Num(bank('FetchDepositedMoney', K.type)) or 0)) end
end
function K.HasDeposit() return bank('DoesBankTypeSupportAutoDeposit', K.type) and true or false end
function K.HasMoney() return bank('DoesBankTypeSupportMoneyTransfer', K.type) and true or false end

-- Blizzard's own dialogs ask for the amount.
function K.Money(dialog, other, can)
    if not bank(can, K.type) then return B.Say('Not possible now.') end
    StaticPopup_Hide(other)
    StaticPopup_Show(dialog, nil, nil, {bankType = K.type})
end
-- An item just bought from a vendor loses its refund in the Warband bank. Blizzard asks first; we refuse.
local function refundable(bag, slot)
    local at = ItemLocation:CreateFromBagAndSlot(bag, slot)
    return C_Item.DoesItemExist(at) and C_Item.CanBeRefunded(at) and C_Bank.IsItemAllowedInBankType(ACCOUNT, at)
end
function K.DepositItems()
    local ok, why = K.Usable()
    if not ok then return B.Say(why) end
    if K.type == ACCOUNT then
        for bag in pairs(B.BagIds().kind) do
            for slot = 1, B.NumSlots(bag) do
                if refundable(bag, slot) then return B.Say('You carry an item that can still be refunded. In the Warband bank it could not be, so nothing was moved.') end
            end
        end
    end
    C_Bank.AutoDepositItemsIntoBank(K.type)
end

---------------------------------------------------------------------------------------------
-- Right-click in the bags while the Warband bank is on view
---------------------------------------------------------------------------------------------
local function toWarband(cell)
    local at = ItemLocation:CreateFromBagAndSlot(cell.bag, cell.slot)
    if not C_Item.DoesItemExist(at) then return end
    local ok, why = K.Usable()
    if not ok then return B.Say(why) end
    if not C_Bank.IsItemAllowedInBankType(ACCOUNT, at) then return B.Say('This item cannot go into the Warband bank.') end
    if refundable(cell.bag, cell.slot) then return B.Say('This item can still be refunded; in the Warband bank it could not be. Drag it there if you want that.') end
    C_Container.UseContainerItem(cell.bag, cell.slot, nil, ACCOUNT, false)
end
local function catcher(cell)
    local b = CreateFrame('Button', nil, cell.button)
    b:SetAllPoints()
    b:RegisterForClicks('RightButtonUp')
    b:SetPassThroughButtons('LeftButton', 'MiddleButton', 'Button4', 'Button5')
    b:SetPropagateMouseMotion(true)                 -- the slot below keeps its tooltip
    b:SetScript('OnClick', function() toWarband(cell) end)
    return b
end
-- With a modifier key or a spell that wants an item, the click is the game's, as ever.
function K.WarbandClicks()
    local on = K.IsShown() and K.type == ACCOUNT and not B.InCombat() and not IsModifiedClick()
        and not (SpellCanTargetItem and SpellCanTargetItem()) and not (SpellCanTargetItemID and SpellCanTargetItemID())
    if not on and not K.catching then return end
    K.catching = on
    for _, slots in pairs(S.cells) do
        for _, cell in pairs(slots) do
            if cell.host == W then
                if on and not cell.catcher then cell.catcher = catcher(cell) end
                if cell.catcher then
                    if on then cell.catcher:SetFrameLevel((cell.button:GetFrameLevel() or 1) + 5) end
                    cell.catcher:SetShown(on)
                end
            end
        end
    end
end

---------------------------------------------------------------------------------------------
-- Layout
---------------------------------------------------------------------------------------------
function K.IsShown() return K.frame ~= nil and K.frame:IsShown() and true or false end
function K.Other()
    local other = K.type == ACCOUNT and CHARACTER or ACCOUNT
    return other ~= nil and bank('CanViewBank', other) and other or nil
end
function K.Switch()
    local other = K.Other()
    if not other then return end
    K.StopSplit()
    K.HideDialogs()
    K.type = other
    K.Rebuild()
end
function K.UpdateTools(fight)
    if not K.frame then return end
    if fight == nil then fight = B.InCombat() end
    local stop = fight or B.Split.run or not K.Usable()
    K.frame.sort:SetAlpha(stop and .4 or 1)
    K.frame.split:SetAlpha((stop or not B.Get('split')) and .4 or 1)
end
function K.Layout()
    local f = K.frame
    for _, label in ipairs(K.headers) do label:Hide() end
    S.Measure(f)
    local ok, why = K.Usable()
    local tabs = ok and K.Tabs() or {}
    K.missing = not S.EnsureBags(tabs, f, K)
    S.Begin(K)
    local key = K.Target().key
    local order = B.Order(tabs, key)
    local columns = W.Columns(#order)
    local step, gap = G.Step(f)
    local top = -W.BAR - W.SEARCH - PAD + 2
    local y = G.Lay(K, order, columns, top, B.SplitView(key))
    f.message:SetShown(not ok)
    if not ok then
        f.message:SetText(why)
        f.message:ClearAllPoints(); f.message:SetPoint('TOPLEFT', PAD, top - 6)
        y = top - step
    end
    S.End(K)
    local extra = ok and (K.HasDeposit() or K.HasMoney())
    f.extra:SetShown(extra)
    f:SetSize(PAD * 2 + columns * step - gap, -y - gap + PAD + FOOT * (extra and 2 or 1))
    f.view:SetText(K.type == ACCOUNT and 'Warband bank' or 'Bank')
    f.view:SetAlpha(K.Other() and 1 or .6)
    K.order, K.columns, K.sizes = order, columns, K.Sizes()
end
function K.Scaled() K.Rebuild() end
function K.Rebuild()
    if not K.IsShown() or not K.type then return end
    K.dirty, K.all = {}, nil
    K.Layout()
    S.Each(S.Paint, nil, K)
    K.PaintFooter()
    K.UpdateTools()
    K.WarbandClicks()
end

---------------------------------------------------------------------------------------------
-- Open and close
---------------------------------------------------------------------------------------------
function K.Open()
    if not K.active then return end
    K.type = bank('CanViewBank', CHARACTER) and CHARACTER or ACCOUNT and bank('CanViewBank', ACCOUNT) and ACCOUNT or nil
    if not K.type then return end
    K.Create()
    K.open = true
    if K.IsShown() then K.Rebuild() else K.frame:Show() end
    OpenAllBags(BankFrame)                          -- closed again with the bank only if it opened them
end
function K.StopSplit()
    local run = B.Split.run
    if run and run.target.bank then B.Split.Finish('the bank was closed.') end
end
function K.HideDialogs()
    if not StaticPopup_Hide then return end
    for _, name in ipairs({'BANK_MONEY_DEPOSIT', 'BANK_MONEY_WITHDRAW', 'CONFIRM_BUY_BANK_TAB'}) do StaticPopup_Hide(name) end
end
function K.OnHide(self)
    if self:IsShown() then return end               -- only the whole UI was hidden (Alt-Z)
    K.StopSplit()
    K.HideDialogs()
    K.WarbandClicks()
    K.frame.search:SetText(''); K.frame.search:ClearFocus()
    if K.open then K.open = nil; C_Bank.CloseBankFrame() end
    CloseAllBags(BankFrame)
end

---------------------------------------------------------------------------------------------
-- On and off, without a reload
---------------------------------------------------------------------------------------------
-- Another addon that shows a bank of its own and is not simply hidden: its name, or nil.
function K.Conflict()
    for addon, name in pairs(T.OTHERS) do
        if addon ~= 'EllesmereUIBags' and T.Loaded(addon) then
            if addon ~= 'EnhanceQoLBags' then return name end
            local eqol = _G.EnhanceQoL              -- it may be loaded with its bags turned off
            local bags = type(eqol) == 'table' and eqol.Bags
            if not (type(bags) == 'table' and bags.IsEnabled) or bags.IsEnabled() then return name end
        end
    end
end
function K.Wanted()
    return T.active and B.Get('bank') and CHARACTER ~= nil and type(C_Bank) == 'table' and _G.BankFrame ~= nil and not K.Conflict()
end
function K.Apply()
    local wanted = K.Wanted() and true or false
    if wanted == K.active then return end
    if K.IsShown() then K.frame:Hide() end
    if BankFrame:IsShown() then                     -- at the bank right now: it closes, talk to the banker again
        C_Bank.CloseBankFrame()
        if HideUIPanel then HideUIPanel(BankFrame) end
    end
    K.active = wanted
    if wanted and not K.hidden then K.hidden = CreateFrame('Frame'); K.hidden:Hide() end
    for _, name in ipairs(PARKED) do
        local f = _G[name]
        if f and wanted then
            K.parents[name] = f:GetParent()
            f:SetParent(K.hidden)
        elseif f and K.parents[name] then
            f:SetParent(K.parents[name])
            K.parents[name] = nil
        end
    end
end

---------------------------------------------------------------------------------------------
-- The banker's chat: his bank option is chosen at once. Works with any bank window.
---------------------------------------------------------------------------------------------
local BANK_ICON = 132050                            -- Interface\GossipFrame\BankerGossipIcon
-- The option is known by its icon, in any language; the English text is for one with a plain icon.
local function bankOption()
    for _, option in ipairs(C_GossipInfo.GetOptions() or {}) do
        local name = option.name
        if option.icon == BANK_ICON or type(name) == 'string' and name:lower():find('deposit box', 1, true) then
            return option.gossipOptionID
        end
    end
end
function K.SkipGossip()
    if not B.Get('skipGossip') or not (C_GossipInfo and C_GossipInfo.GetOptions) or IsShiftKeyDown() then return end
    if (C_GossipInfo.GetNumAvailableQuests() or 0) > 0 or (C_GossipInfo.GetNumActiveQuests() or 0) > 0 then return end
    local id = bankOption()
    if id then C_GossipInfo.SelectOption(id) end
end

---------------------------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------------------------
function K.Flush()
    if not K.IsShown() then return end
    if K.all or K.sizes ~= K.Sizes() or B.Sorting() then return K.Rebuild() end
    local dirty = K.dirty
    K.dirty = {}
    for bag in pairs(dirty) do S.Each(S.Paint, bag, K) end
    K.PaintFooter()
end
local pending
function K.Soon()
    if pending or not K.IsShown() then return end
    pending = true
    B.Later(0, function() pending = nil; K.Flush() end)
end
local function all() K.all = true; K.Soon() end
local handlers = {BANKFRAME_OPENED = function() K.Open() end, GOSSIP_SHOW = function() K.SkipGossip() end}
function handlers.BANKFRAME_CLOSED()
    K.open = nil
    if K.IsShown() then K.frame:Hide() end
end
function handlers.BAG_UPDATE(bag)
    if not K.IsShown() or B.BagIds().kind[bag] then return end
    K.dirty[bag] = true
    K.Soon()
end
for _, event in ipairs({'BANK_TABS_CHANGED', 'PLAYERBANKSLOTS_CHANGED', 'PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED', 'BAG_CONTAINER_UPDATE',
    'UI_SCALE_CHANGED', 'DISPLAY_SIZE_CHANGED'}) do handlers[event] = all end
function handlers.ITEM_LOCK_CHANGED(bag, slot)
    local cell = slot and K.IsShown() and S.Get(bag, slot)
    if cell and cell.host == K and cell.placed then S.PaintLock(cell) end
end
function handlers.BAG_UPDATE_COOLDOWN() if K.IsShown() then S.Each(S.PaintCooldown, nil, K) end end
function handlers.GET_ITEM_INFO_RECEIVED(id)
    if not K.IsShown() then return end
    S.Each(function(cell) if cell.id == id and not cell.quality then K.dirty[cell.bag] = true; K.Soon() end end, nil, K)
end
function handlers.PLAYER_MONEY() if K.IsShown() then K.PaintFooter() end end
handlers.ACCOUNT_MONEY = handlers.PLAYER_MONEY
function handlers.PLAYER_REGEN_DISABLED() K.UpdateTools(true); K.WarbandClicks() end
function handlers.PLAYER_REGEN_ENABLED()
    K.UpdateTools(false)
    if K.missing then all() end
    K.WarbandClicks()
end
for _, event in ipairs({'MODIFIER_STATE_CHANGED', 'CURSOR_CHANGED', 'CURRENT_SPELL_CAST_CHANGED'}) do
    handlers[event] = function() if K.IsShown() then K.WarbandClicks() end end
end
local events = CreateFrame('Frame')
for event in pairs(handlers) do pcall(events.RegisterEvent, events, event) end
events:SetScript('OnEvent', function(_, event, ...) handlers[event](...) end)
K.events = events

B.OnChange(function(what)
    if what == 'takeover' or what == 'bank' then K.Apply()
    elseif what == 'qualityBorders' then S.Each(S.PaintBorder, nil, K)
    elseif what == 'split' then K.UpdateTools(); if not B.Split.run then K.Rebuild() end
    elseif what == 'view' or what == 'categoryGap' or what == 'headers' then K.Rebuild() end
end)
