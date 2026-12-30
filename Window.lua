local _, ns = ...
-- The bags window: toolbar (NgcFarm, free slots, Sort, Split, Close), search, the regular slots in one grid
-- (after Split in categories, each with its name and a gap), the keyring
-- while it is opened, the Reagent Bag in its own row at the bottom, the footer (Footer.lua).
--  * Closed: bag events only mark bags as changed; nothing is drawn.
--  * Open: only the slots of the bags that changed are drawn again, once per burst of events.
--  * The gaps are set when the window opens, after Split or Sort and when a setting or the size of
--    a bag changes. A looted, used or moved item changes only its own slot, so nothing jumps under
--    the mouse.
local B = ns.B
local S, G = B.Slots, B.Grid
local W = {dirty = {}}
B.Window = W

local API = _G.NgcFarmAPI
local MEDIA = 'Interface\\AddOns\\NgcFarm_Bags\\Media\\'
B.ICON, B.LOGO = MEDIA .. 'bags', MEDIA .. 'bags_logo'
local PAD, BAR = G.PAD, 36                          -- window edge, toolbar height
local SECTION_HEAD = 26                             -- line and title above the keyring and the Reagent Bag
local SEARCH, FOOT = 31, 32                         -- height of the search row and the footer
W.BAR, W.SEARCH, W.FOOT = BAR, SEARCH, FOOT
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

W.Hover = hover

-- Opens the NgcFarm window, or brings it to the front when it is already open.
function W.OpenNgcFarm()
    local panel = _G.NgcFarmPanel
    if panel and panel:IsShown() then panel:Raise(); return true end
    if SlashCmdList and SlashCmdList.NGCFARM then SlashCmdList.NGCFARM('show'); return true end
    return API.Open('bags')
end

---------------------------------------------------------------------------------------------
-- Position: the bottom right corner is kept, so the window grows up and to the left, also when it is
-- scaled. windowPos and windowScale: in units of the screen (UIParent), whatever the scale.
---------------------------------------------------------------------------------------------
W.MIN_SCALE, W.MAX_SCALE = .6, 1.6
function W.Scale()
    local s = B.Num(B.DB().windowScale) or 1
    return math.max(W.MIN_SCALE, math.min(W.MAX_SCALE, s))
end
function W.Anchor()
    local p = B.DB().windowPos
    local x, y = DEFAULT_X, DEFAULT_Y
    if type(p) == 'table' and B.Num(p.x) and B.Num(p.y) then x, y = p.x, p.y end
    local s = W.Scale()
    W.frame:SetScale(s)
    W.frame:ClearAllPoints()
    W.frame:SetPoint('BOTTOMRIGHT', UIParent, 'BOTTOMRIGHT', x / s, y / s)     -- offsets count in the frame's scale
end
function W.SavePosition()
    local right, bottom, edge = W.frame:GetRight(), W.frame:GetBottom(), UIParent:GetRight()
    local s = W.Scale()
    if right and bottom and edge then B.DB().windowPos = {x = right * s - edge, y = bottom * s - (UIParent:GetBottom() or 0)} end
    W.Anchor()
end
function W.SetScale(scale)
    B.DB().windowScale = W.Limit(scale)
    W.Anchor()
    B.Bank.Anchor()                                 -- the bank follows until it has a scale of its own
end
function W.Limit(scale)
    return math.max(W.MIN_SCALE, math.min(W.MAX_SCALE, math.floor(scale * 100 + .5) / 100))
end
function W.Scaled() W.Rebuild(); B.Bank.Rebuild() end
-- The grip in a bottom corner: the edge on its side follows the mouse, the opposite corner stays. The
-- slots are laid out anew (whole pixels) at the end. host: .frame, Scale, SetScale, Scaled
function W.NewGrip(host, side)
    local f = host.frame
    local grip = CreateFrame('Button', nil, f)
    f.grip = grip
    local left = side == 'LEFT'
    grip:SetSize(14, 14); grip:SetPoint('BOTTOM' .. side, left and 2 or -2, 2)
    for key, file in pairs({Normal = 'Up', Highlight = 'Highlight', Pushed = 'Down'}) do
        grip['Set' .. key .. 'Texture'](grip, 'Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-' .. file)
        local texture = grip['Get' .. key .. 'Texture'](grip)
        if left and texture then texture:SetTexCoord(1, 0, 0, 1) end      -- drawn for the right corner
    end
    local function tip()
        kit().tooltip(grip, ('Scale: %d%%'):format(host.Scale() * 100 + .5), {'Drag to scale the window.', 'Right-click: 100%.'})
    end
    local function start()
        local from, fixed = W.CursorX(), left and f:GetRight() or not left and f:GetLeft()
        if not fixed then return end
        local before = host.Scale()
        fixed = fixed * before
        local width = math.abs(from - fixed)
        if width < 50 then return end
        host.scaling = true
        grip:SetScript('OnUpdate', function()
            local now = left and fixed - W.CursorX() or not left and W.CursorX() - fixed
            local scale = before * now / width
            if math.abs(scale - host.Scale()) >= .01 then host.SetScale(scale) end
            tip()
        end)
    end
    local function stop()
        if not host.scaling then return end
        host.scaling = nil
        grip:SetScript('OnUpdate', nil)
        host.Scaled()
    end
    grip:SetScript('OnMouseDown', function(_, button) if button == 'LeftButton' then start() end end)
    grip:SetScript('OnMouseUp', function(_, button)
        stop()
        if button == 'RightButton' then host.SetScale(1); host.Scaled(); tip() end
    end)
    grip:SetScript('OnHide', stop)
    grip:SetScript('OnEnter', tip)
    grip:SetScript('OnLeave', function() if not host.scaling then GameTooltip:Hide() end end)
end
function W.CursorX() return (GetCursorPosition()) / UIParent:GetEffectiveScale() end
function W.ResetPosition()
    B.DB().windowPos, B.DB().windowScale, B.DB().bankPos, B.DB().bankScale = nil, nil, nil, nil
    if W.frame then W.Anchor(); W.Rebuild() end
    B.Bank.Anchor(); B.Bank.Rebuild()
end

---------------------------------------------------------------------------------------------
-- The frame
---------------------------------------------------------------------------------------------
-- A window with the toolbar to drag it by; the bank is made with it too.
function W.NewFrame(name, moved)
    local T = theme()
    local f = CreateFrame('Frame', name, UIParent, 'BackdropTemplate')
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
    bar:SetScript('OnDragStop', function() f:StopMovingOrSizing(); moved() end)
    f.bar = bar
    local rule = f:CreateTexture(nil, 'ARTWORK')
    rule:SetPoint('TOPLEFT', 1, -BAR); rule:SetPoint('TOPRIGHT', -1, -BAR); rule:SetHeight(1)
    rule:SetColorTexture(T.line[1], T.line[2], T.line[3], 1)
    f.close = kit().button(bar, '|cffff3b3bx|r', 0, 0, 30, function() f:Hide() end)
    f.close:ClearAllPoints(); f.close:SetPoint('RIGHT', bar, 'RIGHT', -6, 0)
    hover(f.close, 'Close', {})
    return f
end
-- by item name; other items are dimmed
function W.NewSearch(f, changed)
    local dim = theme().dim
    f.search = kit().edit(f, PAD, -BAR - 7, 200)
    f.search:SetPoint('TOPRIGHT', -PAD, -BAR - 7)
    f.search.hint = kit().label(f.search, 'Search', 8, -5, 120, 12)
    f.search.hint:SetTextColor(dim[1], dim[2], dim[3])
    f.search:SetScript('OnTextChanged', function(self)
        local text = self:GetText() or ''
        self.hint:SetShown(text == '')
        changed(text)
    end)
    f.search:SetScript('OnEscapePressed', function(self) self:SetText(''); self:ClearFocus() end)
end
function W.Create()
    if W.frame then return W.frame end
    local g = kit().GOLD
    local f = W.NewFrame('NgcFarmBagsWindow', function() W.SavePosition() end)
    local bar = f.bar
    W.frame = f

    f.main = kit().button(bar, '', 6, -5, 30, W.OpenNgcFarm)
    f.main.icon = f.main:CreateTexture(nil, 'ARTWORK')
    f.main.icon:SetSize(20, 20); f.main.icon:SetPoint('CENTER')
    f.main.icon:SetTexture('Interface\\AddOns\\NgcFarm\\Media\\icon')
    hover(f.main, 'NgcFarm', {'Open the NgcFarm window.'})
    -- free slots, between the NgcFarm icon and Sort; Footer.Paint fills it
    local dim = theme().dim
    f.free = kit().label(bar, '', 0, 0, 84, 12)
    f.free:ClearAllPoints(); f.free:SetPoint('LEFT', f.main, 'RIGHT', 8, 0)
    f.free:SetTextColor(dim[1], dim[2], dim[3])

    f.sort = kit().button(bar, 'Sort', 0, 0, 84, function()
        local ok, why = B.Sort()
        if not ok then B.Say(why) end
    end)
    f.sort:ClearAllPoints(); f.sort:SetPoint('CENTER', bar, 'CENTER', -45, 0)
    hover(f.sort, 'Sort', function()
        local ok, why = B.CanSort()
        if not ok then return {{why, warn = true}} end
        return {"Blizzard's bag sorting."}
    end)

    f.split = kit().button(bar, 'Split', 0, 0, 84, function()
        local ok, why = B.Split.Start()
        if not ok then B.Say(why) end
    end)
    f.split:ClearAllPoints(); f.split:SetPoint('CENTER', bar, 'CENTER', 45, 0)
    hover(f.split, 'Split', function()
        local ok, why = B.Split.Can()
        if not ok then return {{why, warn = true}} end
        return {'Groups items by type in regular bags. Stacks stay intact.', 'Skips specialty bags and the keyring.'}
    end)

    W.NewSearch(f, function(text) W.Search(text) end)

    local function section(title)
        local s = {rule = f:CreateTexture(nil, 'ARTWORK'), title = kit().label(f, title, PAD, 0, 200, 11)}
        s.rule:SetHeight(1); s.rule:SetColorTexture(g[1], g[2], g[3], .45)
        s.title:SetTextColor(g[1], g[2], g[3])
        return s
    end
    f.keyring, f.reagent = section('Keyring'), section('Reagent Bag')
    B.Footer.Create(f, FOOT)

    -- bottom left: the bottom right corner stays where it is
    W.NewGrip(W, 'LEFT')

    f:SetScript('OnShow', W.OnShow)
    f:SetScript('OnHide', W.OnHide)
    W.Anchor()
    W.UpdateTools()
    -- ConsolePort: its cursor can move over this window (it wants OnShow / OnHide set before)
    if type(ConsolePort) == 'table' and ConsolePort.AddInterfaceCursorFrame then ConsolePort:AddInterfaceCursorFrame(f) end
    return f
end
-- Sort and Split, greyed when they cannot run; still hoverable, the tooltip and a click say why.
function W.UpdateTools(fight)
    if not W.frame then return end
    if fight == nil then fight = B.InCombat() end
    local stop = fight or B.Split.run
    W.frame.sort:SetAlpha(stop and .4 or 1)
    W.frame.split:SetAlpha((stop or not B.Get('split')) and .4 or 1)
end

---------------------------------------------------------------------------------------------
-- Search: by name, upper and lower case alike (also accented Latin letters, two bytes in UTF-8).
---------------------------------------------------------------------------------------------
local function lower(text)
    return (text:lower():gsub('\195([\128-\150\152-\158])', function(c) return '\195' .. string.char(c:byte() + 32) end))
end
W.query = ''
function W.Query(text) return lower(text:match('^%s*(.-)%s*$')) end
function W.Fits(name, query)
    if query == '' then return true end
    return type(name) == 'string' and lower(name):find(query, 1, true) ~= nil
end
function W.Matches(name) return W.Fits(name, W.query) end
function W.Search(text)
    local query = W.Query(text)
    if query == W.query then return end
    W.query = query
    if W.IsShown() then S.Each(function(cell) S.PaintSearch(cell) end) end
end

---------------------------------------------------------------------------------------------
-- Layout
---------------------------------------------------------------------------------------------
-- Wide enough for the Reagent Bag in one row, up to MAX_COLUMNS.
function W.Columns(slots, reagent)
    return math.max(MIN_COLUMNS, math.min(MAX_COLUMNS, math.max(math.ceil(math.sqrt(slots * 1.5)), reagent or 0)))
end
-- The keyring row: opened with the footer's key, or with the game's keyring button (Takeover.lua).
function W.KeyringShown() return W.keyring == true or (W.keyringAsked ~= nil and W.keyringAsked()) end
-- The sizes of all bags as text: a change means a new layout.
function W.Sizes()
    local ids, out = B.BagIds(), {}
    for _, list in ipairs({ids.regular, ids.reagent}) do
        for _, bag in ipairs(list) do out[#out + 1] = B.NumSlots(bag) end
    end
    if W.KeyringShown() then for _, bag in ipairs(ids.keyring) do out[#out + 1] = 'k' .. B.NumSlots(bag) end end
    return table.concat(out, ',')
end
W.headers = {}
function W.Layout()
    local f = W.frame
    for _, label in ipairs(W.headers) do label:Hide() end
    S.Measure(f)
    S.Ensure(f)
    S.Begin(W)
    local step, gap = G.Step(f)
    local order = B.Order()
    local function slotsOf(bags)
        local list = {}
        for _, bag in ipairs(bags) do for slot = 1, B.NumSlots(bag) do list[#list + 1] = {bag = bag, slot = slot} end end
        return list
    end
    local reagent = slotsOf(B.BagIds().reagent)
    local columns = W.Columns(#order, #reagent)
    local y = G.Lay(W, order, columns, -BAR - SEARCH - PAD + 2, B.SplitView())
    local function section(s, list)
        s.rule:SetShown(#list > 0); s.title:SetShown(#list > 0)
        if #list == 0 then return end
        y = y - 2
        s.rule:ClearAllPoints()
        s.rule:SetPoint('TOPLEFT', PAD, y); s.rule:SetPoint('TOPRIGHT', -PAD, y)
        s.title:ClearAllPoints(); s.title:SetPoint('TOPLEFT', PAD, y - 7)
        y = G.Lay(W, list, columns, y - SECTION_HEAD + 2)
    end
    section(f.keyring, W.KeyringShown() and slotsOf(B.BagIds().keyring) or {})
    section(f.reagent, reagent)
    S.End(W)
    f:SetSize(PAD * 2 + columns * step - gap, -y - gap + PAD + FOOT)
    W.order, W.columns, W.reagentSlots, W.sizes = order, columns, #reagent, W.Sizes()
end
function W.Rebuild()
    if not (W.frame and W.frame:IsShown()) then return end
    W.dirty = {}
    W.Layout()
    S.Each(S.Paint)
    B.Footer.Paint()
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
    W.UpdateTools()
    W.Rebuild()
end
function W.OnHide(self)
    if self:IsShown() then return end               -- only the whole UI was hidden (Alt-Z)
    B.Sound('IG_BACKPACK_CLOSE')
    -- seen now: as Blizzard's bags do when they close
    if C_NewItems and C_NewItems.RemoveNewItem then
        S.Each(function(cell) if cell.id then C_NewItems.RemoveNewItem(cell.bag, cell.slot) end end)
    end
    W.keyring = nil
    W.frame.search:SetText(''); W.frame.search:ClearFocus()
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
    B.Footer.Paint()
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
    S.MakeSpares(W.frame)
end

local handlers = {}
function handlers.BAG_UPDATE(bag) if B.BagIds().kind[bag] then W.dirty[bag] = true end end
function handlers.BAG_UPDATE_DELAYED()
    if (W.prepared ~= W.Sizes() or not S.spared) and not B.InCombat() then W.Prepare(); W.prepared = W.Sizes() end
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
local function rescaled() W.Rebuild() end
handlers.UI_SCALE_CHANGED, handlers.DISPLAY_SIZE_CHANGED = rescaled, rescaled
function handlers.PLAYER_MONEY() if W.IsShown() then B.Footer.Paint() end end
function handlers.PLAYER_REGEN_DISABLED()
    W.UpdateTools(true)
    B.Split.Finish('combat.')
end
function handlers.PLAYER_REGEN_ENABLED()
    W.UpdateTools(false)
    if S.missing then W.all = true; S.missing = nil end
    handlers.BAG_UPDATE_DELAYED()
end
local events = CreateFrame('Frame')
for event in pairs(handlers) do pcall(events.RegisterEvent, events, event) end
events:SetScript('OnEvent', function(_, event, ...) handlers[event](...) end)
W.events = events

B.OnChange(function(what)
    if what == 'qualityBorders' then S.Each(S.PaintBorder)
    elseif what == 'split' then W.UpdateTools(); if not B.Split.run then W.Rebuild() end
    elseif what == 'view' or what == 'categoryGap' or what == 'headers' then W.Rebuild() end
end)
