local _, ns = ...
-- The bottom bar of the bags window: the bags put on, the keyring, free slots and gold.
--  * A bag icon: drop a bag on it to put it on (or an item, to put it into that bag), drag it off to
--    take the bag off, the way Blizzard's bag buttons do. Under the mouse it marks the bag's slots.
--  * The key opens and closes the keyring row; a key dropped on it goes into the keyring.
local B = ns.B
local S = B.Slots
local F = {bags = {}}
B.Footer = F

local API = _G.NgcFarmAPI
local ICON, GAP = 22, 3
local KEY_ICON = 'Interface\\Icons\\INV_Misc_Key_03'

local function iconButton(parent, x)
    local kit = API.UI
    local b = CreateFrame('Button', nil, parent, 'BackdropTemplate')
    b:SetSize(ICON, ICON); b:SetPoint('LEFT', x, 0)
    kit.skin(b, kit.THEME.control, kit.THEME.controlEdge)
    b.icon = b:CreateTexture(nil, 'ARTWORK')
    b.icon:SetPoint('TOPLEFT', 1, -1); b.icon:SetPoint('BOTTOMRIGHT', -1, 1)
    b.icon:SetTexCoord(.07, .93, .07, .93)
    b:RegisterForClicks('LeftButtonUp')
    return b
end
local function bagButton(parent, bag, reagent, x)
    local b = iconButton(parent, x)
    b.bag, b.inventory = bag, C_Container.ContainerIDToInventoryID(bag)
    local function drop() if CursorHasItem() then PutItemInBag(b.inventory) end end
    b:RegisterForDrag('LeftButton')
    b:SetScript('OnClick', drop)
    b:SetScript('OnReceiveDrag', drop)
    b:SetScript('OnDragStart', function() PickupBagFromSlot(b.inventory) end)
    b:SetScript('OnEnter', function(self)
        S.MarkBag(bag)
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
        if not GameTooltip:SetInventoryItem('player', b.inventory) then
            GameTooltip:SetText(reagent and 'Empty Reagent Bag slot' or 'Empty bag slot')
        end
        GameTooltip:Show()
    end)
    b:SetScript('OnLeave', function() S.MarkBag(nil); GameTooltip:Hide() end)
    return b
end

function F.Create(window, height)
    local kit = API.UI
    local T = kit.THEME
    local f = CreateFrame('Frame', nil, window)
    F.frame = f
    f:SetPoint('BOTTOMLEFT', 18, 1); f:SetPoint('BOTTOMRIGHT', -10, 1); f:SetHeight(height - 1)
    local rule = f:CreateTexture(nil, 'ARTWORK')
    rule:SetPoint('TOPLEFT', -17, 0); rule:SetPoint('TOPRIGHT', 9, 0); rule:SetHeight(1)
    rule:SetColorTexture(T.line[1], T.line[2], T.line[3], 1)

    local x, ids = 0, B.BagIds()
    local function add(b) x = x + ICON + GAP; return b end
    local backpack = B.BagIndex('Backpack') or 0
    for _, bag in ipairs(ids.regular) do
        if bag ~= backpack then F.bags[#F.bags + 1] = add(bagButton(f, bag, false, x)) end
    end
    x = x + GAP
    for _, bag in ipairs(ids.reagent) do F.bags[#F.bags + 1] = add(bagButton(f, bag, true, x)) end
    if ids.keyring[1] then
        x = x + GAP
        local key = add(iconButton(f, x))
        F.key = key
        key.icon:SetTexture(KEY_ICON)
        local function drop() if CursorHasItem() then PutKeyInKeyRing(); return true end end
        key:SetScript('OnClick', function() if not drop() then B.Takeover.ToggleKeyring() end end)
        key:SetScript('OnReceiveDrag', drop)
        key:SetScript('OnEnter', function(self) kit.tooltip(self, 'Keyring', {'Show or hide the keyring row.'}) end)
        key:SetScript('OnLeave', function() GameTooltip:Hide() end)
    end
    F.free = kit.label(f, '', 0, 0, 90, 12)
    F.free:ClearAllPoints(); F.free:SetPoint('LEFT', x + 8, 0)
    F.free:SetTextColor(T.dim[1], T.dim[2], T.dim[3])
    F.money = kit.label(f, '', 0, 0, 170, 12)
    F.money:ClearAllPoints(); F.money:SetPoint('RIGHT', 0, 0)
    F.money:SetJustifyH('RIGHT')
end

function F.Paint()
    if not F.frame then return end
    for _, b in ipairs(F.bags) do
        local icon = GetInventoryItemTexture('player', b.inventory)
        b.icon:SetShown(icon ~= nil)
        if icon then b.icon:SetTexture(icon) end
    end
    if F.key then F.key:SetAlpha(B.Window.KeyringShown() and 1 or .55) end
    local free, slots = B.Space(B.BagIds().regular)
    local text = ('%d / %d free'):format(free, slots)
    F.free:SetText(text)
    B.Window.frame.free:SetText(text)               -- the same count in the toolbar
    F.money:SetText(API.Money(GetMoney()))
end
