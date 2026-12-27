local _, ns = ...
-- The bags window: toolbar (NgcFarm, Sort, Close), the regular slots in one grid, the Reagent Bag
-- in its own row at the bottom.
--  * Closed: bag events only mark bags as changed; nothing is drawn.
--  * Open: only the slots of the bags that changed are drawn again, once per burst of events.
--  * The order of the slots is set when the window opens, when a setting or the size of a bag
--    changes and while Blizzard's sort runs. A looted, used or moved item changes only its own
--    slot, so nothing jumps under the mouse.
local B = ns.B
local S = B.Slots
local W = {dirty = {}}
B.Window = W

local API = _G.NgcFarmAPI
local MEDIA = 'Interface\\AddOns\\NgcFarm_Bags\\Media\\'
B.ICON, B.LOGO = MEDIA .. 'bags', MEDIA .. 'bags_logo'
local GAP, PAD, BAR = 4, 10, 36                     -- between slots, window edge, toolbar height
local REAGENT_HEAD = 26                             -- line and title above the Reagent Bag
local MIN_COLUMNS, MAX_COLUMNS = 10, 18
local DEFAULT_X, DEFAULT_Y = -80, 110               -- from the bottom right corner of the screen

local function kit() return API.UI end
local function theme() return kit().THEME end
local function hover(f, title, lines)
    f:SetScript('OnEnter', function(self)
        local l = lines
        if type(l) == 'function' then l = l() end
        kit().tooltip(self, title, l)
    end)
    f:SetScript('OnLeave', function() GameTooltip:Hide() end)
end

-- Opens the NgcFarm window, or brings it to the front when it is already open.
function W.OpenNgcFarm()
    local panel = _G.NgcFarmPanel
    if panel and panel:IsShown() then panel:Raise(); return true end
    if SlashCmdList and SlashCmdList.NGCFARM then SlashCmdList.NGCFARM('show'); return true end
    return API.Open('bags')
end

---------------------------------------------------------------------------------------------
-- Position: the bottom right corner is kept, so the window grows up and to the left.
---------------------------------------------------------------------------------------------
function W.Anchor()
    local p = B.DB().windowPos
    local x, y = DEFAULT_X, DEFAULT_Y
    if type(p) == 'table' and B.Num(p.x) and B.Num(p.y) then x, y = p.x, p.y end
    W.frame:ClearAllPoints()
    W.frame:SetPoint('BOTTOMRIGHT', UIParent, 'BOTTOMRIGHT', x, y)
end
function W.SavePosition()
    local right, bottom, edge = W.frame:GetRight(), W.frame:GetBottom(), UIParent:GetRight()
    if right and bottom and edge then B.DB().windowPos = {x = right - edge, y = bottom - (UIParent:GetBottom() or 0)} end
    W.Anchor()
end
function W.ResetPosition()
    B.DB().windowPos = nil
    if W.frame then W.Anchor() end
end

---------------------------------------------------------------------------------------------
-- The frame
---------------------------------------------------------------------------------------------
function W.Create()
    if W.frame then return W.frame end
    local T, g = theme(), kit().GOLD
    local f = CreateFrame('Frame', 'NgcFarmBagsWindow', UIParent, 'BackdropTemplate')
    W.frame = f
    f:Hide()
    f:SetSize(430, 300)
    f:SetFrameStrata('HIGH')
    f:SetClampedToScreen(true); f:SetMovable(true); f:EnableMouse(true)
    kit().skin(f, T.bg, T.line)

    local bar = CreateFrame('Frame', nil, f, 'BackdropTemplate')
    bar:SetPoint('TOPLEFT', 1, -1); bar:SetPoint('TOPRIGHT', -1, -1); bar:SetHeight(BAR - 2)
    kit().skin(bar, T.side or T.card, T.side or T.card)
    bar:EnableMouse(true); bar:RegisterForDrag('LeftButton')
    bar:SetScript('OnDragStart', function() f:StartMoving() end)
    bar:SetScript('OnDragStop', function() f:StopMovingOrSizing(); W.SavePosition() end)
    f.bar = bar
    local rule = f:CreateTexture(nil, 'ARTWORK')
    rule:SetPoint('TOPLEFT', 1, -BAR); rule:SetPoint('TOPRIGHT', -1, -BAR); rule:SetHeight(1)
    rule:SetColorTexture(T.line[1], T.line[2], T.line[3], 1)

    f.main = kit().button(bar, '', 6, -5, 30, W.OpenNgcFarm)
    f.main.icon = f.main:CreateTexture(nil, 'ARTWORK')
    f.main.icon:SetSize(20, 20); f.main.icon:SetPoint('CENTER')
    f.main.icon:SetTexture('Interface\\AddOns\\NgcFarm\\Media\\icon')
    hover(f.main, 'NgcFarm', {'Open the NgcFarm window.'})

    f.sort = kit().button(bar, 'Sort', 0, 0, 90, function()
        local ok, why = B.Sort()
        if not ok then B.Say(why) end
    end)
    f.sort:ClearAllPoints(); f.sort:SetPoint('CENTER', bar, 'CENTER', 0, 0)
    hover(f.sort, 'Sort', function()
        local ok, why = B.CanSort()
        if not ok then return {{why, warn = true}} end
        return {"Blizzard's bag sorting."}
    end)

    f.close = kit().button(bar, '|cffff3b3bx|r', 0, 0, 30, function() W.Close() end)
    f.close:ClearAllPoints(); f.close:SetPoint('RIGHT', bar, 'RIGHT', -6, 0)
    hover(f.close, 'Close', {})

    f.reagentRule = f:CreateTexture(nil, 'ARTWORK'); f.reagentRule:SetHeight(1)
    f.reagentRule:SetColorTexture(g[1], g[2], g[3], .45)
    f.reagentTitle = kit().label(f, 'Reagent Bag', PAD, 0, 200, 11)
    f.reagentTitle:SetTextColor(g[1], g[2], g[3])

    f:SetScript('OnShow', W.OnShow)
    f:SetScript('OnHide', W.OnHide)
    W.Anchor()
    W.UpdateSort()
    return f
end
-- Greyed in combat; still hoverable, its tooltip and a click say why.
function W.UpdateSort(fight)
    if not W.frame then return end
    if fight == nil then fight = B.InCombat() end
    W.frame.sort:SetAlpha(fight and .4 or 1)
end

---------------------------------------------------------------------------------------------
-- Layout
---------------------------------------------------------------------------------------------
function W.Columns(slots)
    return math.max(MIN_COLUMNS, math.min(MAX_COLUMNS, math.ceil(math.sqrt(slots * 1.5))))
end
-- The sizes of all bags as text: a change means a new layout.
function W.Sizes()
    local ids, out = B.BagIds(), {}
    for _, list in ipairs({ids.regular, ids.reagent}) do
        for _, bag in ipairs(list) do out[#out + 1] = B.NumSlots(bag) end
    end
    return table.concat(out, ',')
end
function W.Layout()
    local f = W.frame
    S.Ensure(f)
    S.Begin()
    local step = S.SIZE + GAP
    local order = B.Order()
    local columns = W.Columns(#order)
    local function grid(list, top)
        for i, e in ipairs(list) do
            local cell = S.Get(e.bag, e.slot)
            if cell then S.Place(cell, f, PAD + (i - 1) % columns * step, top - math.floor((i - 1) / columns) * step) end
        end
        return top - math.ceil(#list / columns) * step
    end
    local y = grid(order, -BAR - PAD)
    local reagent = {}
    for _, bag in ipairs(B.BagIds().reagent) do
        for slot = 1, B.NumSlots(bag) do reagent[#reagent + 1] = {bag = bag, slot = slot} end
    end
    local has = #reagent > 0
    f.reagentRule:SetShown(has); f.reagentTitle:SetShown(has)
    if has then
        y = y - 2
        f.reagentRule:ClearAllPoints()
        f.reagentRule:SetPoint('TOPLEFT', PAD, y); f.reagentRule:SetPoint('TOPRIGHT', -PAD, y)
        f.reagentTitle:ClearAllPoints(); f.reagentTitle:SetPoint('TOPLEFT', PAD, y - 7)
        y = grid(reagent, y - REAGENT_HEAD + 2)
    end
    S.End()
    f:SetSize(PAD * 2 + columns * step - GAP, -y - GAP + PAD)
    W.order, W.columns, W.reagentSlots, W.sizes = order, columns, #reagent, W.Sizes()
end
function W.Rebuild()
    if not (W.frame and W.frame:IsShown()) then return end
    W.dirty = {}
    W.Layout()
    S.Each(S.Paint)
end

---------------------------------------------------------------------------------------------
-- Open and close. Takeover.lua decides who asks; the window itself knows nothing of it.
---------------------------------------------------------------------------------------------
function W.IsShown() return W.frame ~= nil and W.frame:IsShown() and true or false end
function W.Show()
    W.Create()
    if not W.frame:IsShown() then W.frame:Show() end
end
function W.Hide() if W.IsShown() then W.frame:Hide() end end
function W.OnShow()
    B.Sound('IG_BACKPACK_OPEN')
    W.UpdateSort()
    W.Rebuild()
end
function W.OnHide(self)
    if self:IsShown() then return end               -- only the whole UI was hidden (Alt-Z)
    B.Sound('IG_BACKPACK_CLOSE')
    -- seen now: as Blizzard's bags do when they close
    if C_NewItems and C_NewItems.RemoveNewItem then
        S.Each(function(cell) if cell.id then C_NewItems.RemoveNewItem(cell.bag, cell.slot) end end)
    end
    if W.onClosed then W.onClosed() end
end
function W.Close() W.Hide() end

---------------------------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------------------------
-- Draws what changed since the last time (window open only).
function W.Flush()
    if not W.IsShown() then return end
    if W.all or W.sizes ~= W.Sizes() or B.Sorting() then
        W.all = nil
        W.Rebuild()
        return
    end
    local dirty = W.dirty
    W.dirty = {}
    for bag in pairs(dirty) do S.Each(S.Paint, bag) end
end
local pending
function W.Soon()
    if pending or not W.IsShown() then return end
    pending = true
    B.Later(0, function() pending = nil; W.Flush() end)
end
local function markAll()
    for bag in pairs(B.BagIds().kind) do W.dirty[bag] = true end
    W.Soon()
end
-- Buttons for new slots are made in time (outside combat), before the window is opened in a fight.
function W.Prepare()
    if B.InCombat() then return end
    W.Create()
    S.Ensure(W.frame)
end

local handlers = {}
function handlers.BAG_UPDATE(bag) if B.BagIds().kind[bag] then W.dirty[bag] = true end end
function handlers.BAG_UPDATE_DELAYED()
    if W.prepared ~= W.Sizes() and not B.InCombat() then W.Prepare(); W.prepared = W.Sizes() end
    W.Soon()
end
function handlers.BAG_CONTAINER_UPDATE() handlers.BAG_UPDATE_DELAYED() end
function handlers.PLAYER_ENTERING_WORLD() handlers.BAG_UPDATE_DELAYED() end
function handlers.ITEM_LOCK_CHANGED(bag, slot)
    if not slot or not W.IsShown() then return end   -- no slot: an equipped item
    local cell = S.Get(bag, slot)
    if cell and cell.placed then S.PaintLock(cell) end
end
function handlers.BAG_UPDATE_COOLDOWN() if W.IsShown() then S.Each(S.PaintCooldown) end end
handlers.BAG_NEW_ITEMS_UPDATED = markAll
handlers.QUEST_ACCEPTED = markAll
function handlers.UNIT_QUEST_LOG_CHANGED(unit) if unit == 'player' then markAll() end end
handlers.MERCHANT_SHOW = markAll                    -- the junk mark is shown only at a vendor
handlers.MERCHANT_CLOSED = markAll
function handlers.GET_ITEM_INFO_RECEIVED(id)        -- the quality of an item was not known yet
    if not W.IsShown() then return end
    S.Each(function(cell) if cell.id == id and not cell.quality then W.dirty[cell.bag] = true; W.Soon() end end)
end
function handlers.PLAYER_REGEN_DISABLED() W.UpdateSort(true) end
function handlers.PLAYER_REGEN_ENABLED()
    W.UpdateSort(false)
    if S.missing then W.all = true; S.missing = nil end
    handlers.BAG_UPDATE_DELAYED()
end
local events = CreateFrame('Frame')
for event in pairs(handlers) do pcall(events.RegisterEvent, events, event) end
events:SetScript('OnEvent', function(_, event, ...) handlers[event](...) end)
W.events = events

B.OnChange(function(what)
    if what == 'qualityBorders' then S.Each(S.PaintBorder)
    elseif what == 'organize' then W.Rebuild() end
end)
