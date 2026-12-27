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

local WHITE = 'Interface\\Buttons\\WHITE8X8'
local EMPTY, EDGE = {.085, .085, .092, 1}, {.2, .2, .22, 1}
local EDGE_PX, QUALITY_PX = 1, 2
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
local function paintEdge(cell, r, g, b, px)
    for i, t in ipairs(cell.edges) do
        t:SetColorTexture(r, g, b, 1)
        if i <= 2 then t:SetHeight(px) else t:SetWidth(px) end
    end
end

local function flat(texture, r, g, b, a)
    if not texture then return end
    texture:SetTexture(WHITE); texture:SetVertexColor(r, g, b, a)
    texture:ClearAllPoints(); texture:SetAllPoints()
end

local function make(bag, slot, window)
    local holder = S.holders[bag]
    if not holder then
        holder = CreateFrame('Frame', nil, window)
        holder:SetID(bag)
        holder:SetAllPoints(window)
        S.holders[bag] = holder
    end
    local btn = CreateFrame('ItemButton', nil, holder, 'ContainerFrameItemButtonTemplate')
    btn:SetID(slot)
    btn:SetSize(S.SIZE, S.SIZE)
    local cell = {button = btn, bag = bag, slot = slot}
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
    btn.icon:ClearAllPoints()
    btn.icon:SetPoint('TOPLEFT', 1, -1); btn.icon:SetPoint('BOTTOMRIGHT', -1, 1)
    btn.icon:SetTexCoord(.07, .93, .07, .93)
    -- border and count above the cooldown
    local overlay = CreateFrame('Frame', nil, btn)
    overlay:SetAllPoints()
    cell.overlay, cell.edges = overlay, edgeTextures(overlay)
    btn.Count:SetParent(overlay)
    btn.Count:ClearAllPoints(); btn.Count:SetPoint('BOTTOMRIGHT', -3, 3)
    paintEdge(cell, EDGE[1], EDGE[2], EDGE[3], EDGE_PX)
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
function S.Ensure(window)
    local complete, fight = true, B.InCombat()
    local ids = B.BagIds()
    for _, list in ipairs({ids.regular, ids.reagent, ids.keyring}) do
        for _, bag in ipairs(list) do
            for slot = 1, B.NumSlots(bag) do
                if not S.Get(bag, slot) then
                    if fight then complete = false else make(bag, slot, window) end
                end
            end
        end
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
                make(bag, slot, window)
                left = left - 1
            end
        end
    end
    S.spared = true
end

function S.Place(cell, window, x, y)
    local btn = cell.button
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
function S.Begin()
    for _, slots in pairs(S.cells) do for _, cell in pairs(slots) do cell.placed = nil end end
end
function S.End()
    for _, slots in pairs(S.cells) do
        for _, cell in pairs(slots) do if not cell.placed then cell.button:Hide() end end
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
    if c then paintEdge(cell, c.r, c.g, c.b, QUALITY_PX) else paintEdge(cell, EDGE[1], EDGE[2], EDGE[3], EDGE_PX) end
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
    cell.dim:SetShown(info and info.isFiltered and true or false)
end
-- Marks the slots of one bag (nil: none).
function S.MarkBag(bag)
    S.Each(function(cell) cell.mark:SetShown(cell.bag == bag) end)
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
    S.PaintBorder(cell)
    S.PaintCooldown(cell)
    -- quest, new item and (at a vendor) junk marks: the template's own, they store nothing
    local quest = C_Container.GetContainerItemQuestInfo(bag, slot)
    btn:UpdateQuestItem(quest and quest.isQuestItem, quest and quest.questID, quest and quest.isActive)
    btn:UpdateNewItem(cell.quality)
    btn:UpdateJunkItem(cell.quality, info and info.hasNoValue)
    -- the tooltip of the slot under the mouse follows its item
    if GameTooltip and GameTooltip:GetOwner() == btn then
        if cell.id then btn:UpdateTooltip() else GameTooltip:Hide() end
    end
end
-- Each shown slot of one bag, or of all bags.
function S.Each(fn, bag)
    for id, slots in pairs(S.cells) do
        if bag == nil or bag == id then
            for _, cell in pairs(slots) do if cell.placed then fn(cell) end end
        end
    end
end
