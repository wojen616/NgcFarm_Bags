local _, ns = ...
-- The item buttons. Each is Blizzard's ContainerFrameItemButtonTemplate, so clicks, drag and drop,
-- splitting, tooltips, comparing, selling, chat links and using items are the game's own code.
--  * One button per real bag slot, made once and never given to another slot. Its bag is the ID of
--    its parent (one holder frame per bag), its slot its own ID: the way the template reads them.
--  * Nothing is ever written into the button's table and its scripts are never replaced: that would
--    taint it and the game would block using items from it. Ours is kept in cells[bag][slot].
--  * Buttons are made only outside combat, for the same reason. Spare ones for bigger bags are made
--    after login, so a bag put on in a fight has its slots at once.
local B = ns.B
local S = {SIZE = 37, SPARE = 36, BATCH = 20, holders = {}, cells = {}}
B.Slots = S
S.size, S.px = S.SIZE, 1                            -- in whole screen pixels: S.Measure

local API = _G.NgcFarmAPI
local WHITE = 'Interface\\Buttons\\WHITE8X8'
-- One border per slot, one pixel wide: neutral, or in the colour of the item. Never two.
local EMPTY, EDGE, QUEST = {.08, .08, .086, 1}, {.17, .17, .185, 1}, {1, .82, 0}
local LEVEL = 8                                     -- item buttons above their window

local function edgeTextures(overlay)
    local t = {}
    for i = 1, 4 do t[i] = overlay:CreateTexture(nil, 'OVERLAY') end
    t[1]:SetPoint('TOPLEFT'); t[1]:SetPoint('TOPRIGHT')
    t[2]:SetPoint('BOTTOMLEFT'); t[2]:SetPoint('BOTTOMRIGHT')
    t[3]:SetPoint('TOPLEFT'); t[3]:SetPoint('BOTTOMLEFT')
    t[4]:SetPoint('TOPRIGHT'); t[4]:SetPoint('BOTTOMRIGHT')
    return t
end
local function paintEdge(cell, r, g, b)
    for _, t in ipairs(cell.edges) do t:SetColorTexture(r, g, b, 1) end
end
-- A length rounded to whole screen pixels (min: at least so many), so every border is equally thin
-- and every gap equally wide at any UI scale.
function S.Snap(length, frame, min)
    if not (PixelUtil and PixelUtil.GetNearestPixelSize) then return length end
    return PixelUtil.GetNearestPixelSize(length, frame:GetEffectiveScale(), min)
end
-- Slot size and border width for the scale of the window; before each layout.
function S.Measure(window) S.size, S.px = S.Snap(S.SIZE, window), S.Snap(1, window, 1) end
local function fit(cell)
    if cell.size == S.size and cell.px == S.px then return end
    cell.size, cell.px = S.size, S.px
    local btn, px = cell.button, S.px
    btn:SetSize(S.size, S.size)
    btn.icon:ClearAllPoints()
    btn.icon:SetPoint('TOPLEFT', px, -px); btn.icon:SetPoint('BOTTOMRIGHT', -px, px)
    for i, t in ipairs(cell.edges) do if i <= 2 then t:SetHeight(px) else t:SetWidth(px) end end
end

local function flat(texture, r, g, b, a)
    if not texture then return end
    texture:SetTexture(WHITE); texture:SetVertexColor(r, g, b, a)
    texture:ClearAllPoints(); texture:SetAllPoints()
end

-- host: the window's module (B.Window or B.Bank): .frame, .Matches
local function make(bag, slot, window, host)
    local holder = S.holders[bag]
    if not holder then
        holder = CreateFrame('Frame', nil, window)
        holder:SetID(bag)
        holder:SetAllPoints(window)
        S.holders[bag] = holder
    end
    local btn = CreateFrame('ItemButton', nil, holder, 'ContainerFrameItemButtonTemplate')
    btn:SetID(slot)
    local cell = {button = btn, bag = bag, slot = slot, host = host}
    -- NgcFarm look: flat dark slot, square icon, thin border
    local bg = btn:CreateTexture(nil, 'BACKGROUND')
    bg:SetAllPoints(); bg:SetColorTexture(EMPTY[1], EMPTY[2], EMPTY[3], EMPTY[4])
    local normal, pushed = btn:GetNormalTexture(), btn:GetPushedTexture()
    if btn.Mask then
        for _, t in ipairs({btn.icon, normal, pushed}) do t:RemoveMaskTexture(btn.Mask) end
    end
    if normal then normal:SetAlpha(0) end
    flat(pushed, .85, .63, .42, .25)
    flat(btn:GetHighlightTexture(), 1, 1, 1, .14)
    btn.icon:SetTexCoord(.09, .91, .09, .91)        -- without the bevel drawn into the game's icons
    -- the template's own frames and glows around a slot: ours has one border and two small marks
    for _, key in ipairs({'IconBorder', 'IconQuestTexture', 'NewItemTexture', 'BattlepayItemTexture', 'flash', 'ExtendedSlot'}) do
        if btn[key] then btn[key]:SetAlpha(0); btn[key]:Hide() end
    end
    -- border and count above the cooldown
    local overlay = CreateFrame('Frame', nil, btn)
    overlay:SetAllPoints()
    cell.overlay, cell.edges = overlay, edgeTextures(overlay)
    btn.Count:SetParent(overlay)
    btn.Count:ClearAllPoints(); btn.Count:SetPoint('BOTTOMRIGHT', -3, 3)
    fit(cell)
    paintEdge(cell, EDGE[1], EDGE[2], EDGE[3])
    cell.quest = API.UI.label(overlay, '!', 4, -3, 12, 14)          -- starts a quest
    cell.quest:SetTextColor(QUEST[1], QUEST[2], QUEST[3]); cell.quest:Hide()
    cell.new = overlay:CreateTexture(nil, 'OVERLAY', nil, 5)       -- not looked at yet
    cell.new:SetSize(5, 5); cell.new:SetPoint('TOPRIGHT', -4, -4)
    cell.new:SetColorTexture(.85, .63, .42, 1); cell.new:Hide()
    btn:HookScript('OnEnter', function() cell.new:Hide() end)       -- the template has just told the game
    cell.mark = overlay:CreateTexture(nil, 'OVERLAY', nil, 6)      -- its bag is under the mouse (footer)
    cell.mark:SetAllPoints(); cell.mark:SetColorTexture(.85, .63, .42, .3); cell.mark:Hide()
    cell.dim = overlay:CreateTexture(nil, 'OVERLAY', nil, 7)       -- not what the search looks for
    cell.dim:SetAllPoints(); cell.dim:SetColorTexture(0, 0, 0, .78); cell.dim:Hide()
    btn:Hide()
    S.cells[bag] = S.cells[bag] or {}
    S.cells[bag][slot] = cell
    return cell
end
function S.Get(bag, slot) return S.cells[bag] and S.cells[bag][slot] end

-- Makes the missing buttons of every bag. Returns false when a fight prevents it.
function S.EnsureBags(bags, window, host)
    local complete, fight = true, B.InCombat()
    for _, bag in ipairs(bags) do
        for slot = 1, B.NumSlots(bag) do
            if not S.Get(bag, slot) then
                if fight then complete = false else make(bag, slot, window, host) end
            end
        end
    end
    return complete
end
function S.Ensure(window)
    local ids, complete = B.BagIds(), true
    for _, list in ipairs({ids.regular, ids.reagent, ids.keyring}) do
        if not S.EnsureBags(list, window, B.Window) then complete = false end
    end
    S.missing = not complete
    return complete
end

-- The spare buttons, a few per frame; stops for a fight and goes on when called again.
local sparing
function S.MakeSpares(window)
    if sparing or S.spared or B.InCombat() then return end
    local left = S.BATCH
    for bag, kind in pairs(B.BagIds().kind) do
        local most = kind == 'keyring' and B.Num(C_Container.GetContainerNumSlots(bag)) or S.SPARE
        for slot = 1, most do
            if not S.Get(bag, slot) then
                if left == 0 then
                    sparing = true
                    B.Later(0, function() sparing = nil; S.MakeSpares(window) end)
                    return
                end
                make(bag, slot, window, B.Window)
                left = left - 1
            end
        end
    end
    S.spared = true
end

function S.Place(cell, window, x, y)
    local btn = cell.button
    fit(cell)
    btn:ClearAllPoints()
    btn:SetPoint('TOPLEFT', window, 'TOPLEFT', x, y)
    -- the template has a fixed frame level that does not follow the window
    local level = (window:GetFrameLevel() or 1) + LEVEL
    btn:SetFrameLevel(level)
    cell.overlay:SetFrameLevel(level + 3)
    cell.placed = true
    btn:Show()
end
-- A new layout: Begin, Place for every slot shown, End hides the rest (slots of a bag taken off).
-- Only the slots of one window.
function S.Begin(host)
    for _, slots in pairs(S.cells) do
        for _, cell in pairs(slots) do if cell.host == host then cell.placed = nil end end
    end
end
function S.End(host)
    for _, slots in pairs(S.cells) do
        for _, cell in pairs(slots) do if cell.host == host and not cell.placed then cell.button:Hide() end end
    end
end

---------------------------------------------------------------------------------------------
-- Contents
---------------------------------------------------------------------------------------------
-- Blizzard's colour for a bag item's border (with the player's colour overrides), nil for none.
function S.QualityColor(quality)
    if not quality then return nil end
    if ColorManager and ColorManager.GetColorDataForBagItemQuality then return ColorManager.GetColorDataForBagItemQuality(quality) end
    return BAG_ITEM_QUALITY_COLORS and BAG_ITEM_QUALITY_COLORS[quality]
end
function S.PaintBorder(cell)
    local c = cell.id and B.Get('qualityBorders') and S.QualityColor(cell.quality)
    if cell.id and cell.questItem then paintEdge(cell, QUEST[1], QUEST[2], QUEST[3])
    elseif c then paintEdge(cell, c.r, c.g, c.b)
    else paintEdge(cell, EDGE[1], EDGE[2], EDGE[3]) end
end
function S.PaintCooldown(cell)
    local btn = cell.button
    if not cell.id then btn.Cooldown:Clear(); return end
    local start, duration, enable = C_Container.GetContainerItemCooldown(cell.bag, cell.slot)
    CooldownFrame_Set(btn.Cooldown, start, duration, enable)
    local shade = B.Num(duration) and duration > 0 and B.Num(enable) == 0 and .4 or 1
    btn.icon:SetVertexColor(shade, shade, shade)
end
function S.PaintLock(cell, info)
    if info == nil then info = B.Info(cell.bag, cell.slot) end
    cell.button.icon:SetDesaturated(info and info.isLocked and true or false)
end
function S.PaintSearch(cell, info)
    if info == nil then info = B.Info(cell.bag, cell.slot) end
    cell.dim:SetShown(info and not cell.host.Matches(info.itemName) and true or false)
end
-- Marks the slots of one bag (nil: none).
function S.MarkBag(bag, host)
    S.Each(function(cell) cell.mark:SetShown(cell.bag == bag) end, nil, host)
end
function S.Paint(cell)
    local btn, bag, slot = cell.button, cell.bag, cell.slot
    local info = B.Info(bag, slot)
    cell.id = info and info.itemID or nil
    cell.quality = info and info.quality or nil
    if info and info.iconFileID then btn.icon:SetTexture(info.iconFileID); btn.icon:Show() else btn.icon:Hide() end
    local count = info and B.Num(info.stackCount) or 0
    if count > 1 then btn.Count:SetText(count); btn.Count:Show() else btn.Count:Hide() end
    S.PaintLock(cell, info or false)
    S.PaintSearch(cell, info or false)
    local quest = info and C_Container.GetContainerItemQuestInfo(bag, slot) or nil
    cell.questItem = quest and (quest.isQuestItem or quest.questID) and true or false
    cell.quest:SetShown(quest and quest.questID and not quest.isActive and true or false)
    cell.new:SetShown(info and C_NewItems and C_NewItems.IsNewItem and C_NewItems.IsNewItem(bag, slot) and true or false)
    S.PaintBorder(cell)
    S.PaintCooldown(cell)
    -- at a vendor: the template's own junk mark, it stores nothing
    btn:UpdateJunkItem(cell.quality, info and info.hasNoValue)
    -- the tooltip of the slot under the mouse follows its item
    if GameTooltip and GameTooltip:GetOwner() == btn then
        if cell.id then btn:UpdateTooltip() else GameTooltip:Hide() end
    end
end
-- Each shown slot of one bag, or of all bags, in the bags window or the window of host.
function S.Each(fn, bag, host)
    host = host or B.Window
    for id, slots in pairs(S.cells) do
        if bag == nil or bag == id then
            for _, cell in pairs(slots) do if cell.placed and cell.host == host then fn(cell) end end
        end
    end
end
