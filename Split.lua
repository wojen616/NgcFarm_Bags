local _, ns = ...
-- Split: one click puts the items of the regular bags in order by item category, for real.
--  * Only a click starts it. No event does, and it ends by itself.
--  * Regular bags only: never the Reagent Bag or the keyring, nor a bag for one kind of item (quiver,
--    herb bag...), which would refuse the others.
--  * It works in passes. A pass reads the bags anew, works out which slot should hold which item and
--    sends a few moves, each slot in one move at most. The next pass waits until the game has answered
--    them all. So an item looted or used meanwhile is simply part of the next pass.
--  * A move is pick up and put down, as by hand: two items trade places, or one goes to a free slot.
--    An item is never put onto the same item, so stacks do not merge. Full bags work too.
--  * Locked items and items the game refuses to move stay; the others are ordered around them.
--  * Nothing is kept on the cursor between two passes: a fight can stop it at any time.
-- Blizzard's Sort is a separate thing: neither calls the other, and they never run together.
local B = ns.B
-- What it works on: the bags, or the bank (Bank.lua). key: B.SplitView
local BAGS = {key = 'splitView', Bags = function() return B.BagIds().regular end}
local P = {BATCH = 8, TIMEOUT = 3, CURSOR_WAIT = 5, PASSES = 80}
B.Split = P

local function key(bag, slot) return bag * 1000 + slot end
local function itemAt(bag, slot)
    local info = B.Info(bag, slot)
    return info and B.Num(info.itemID) or nil, info and info.isLocked and true or false
end

function P.Can()
    if not B.Get('split') then return false, 'Split is off in the settings.' end
    if P.run then return false, 'Split is running.' end
    if B.InCombat() then return false, 'Unavailable during combat. Try again after the fight.' end
    if B.Sorting() then return false, "Blizzard's sort is still running." end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost('player') then return false, 'Not while dead.' end
    if P.CursorBusy() then return false, 'Put down what is on the cursor first.' end
    return true
end
function P.CursorBusy()
    return GetCursorInfo() ~= nil or CursorHasItem() or (SpellIsTargeting and SpellIsTargeting()) or false
end

-- The slots Split may use: {bag, slot, id}; stay = how many items are left where they are.
function P.Read(refused, target)
    local slots, stay = {}, 0
    for _, bag in ipairs((target or BAGS).Bags()) do
        if not B.SpecialBag(bag) then
            for slot = 1, B.NumSlots(bag) do
                local id, locked = itemAt(bag, slot)
                if id and (locked or refused[key(bag, slot)]) then stay = stay + 1
                else slots[#slots + 1] = {bag = bag, slot = slot, id = id} end
            end
        end
    end
    return slots, stay
end
-- The moves still needed, at most limit, no slot twice: {{from, to}}. Slots that already hold the right
-- item are left alone; two items that want each other's slot trade in one move.
function P.Plan(slots, limit)
    local want = {}
    for _, s in ipairs(slots) do if s.id then want[#want + 1] = B.SortKey(s.id, s.bag, s.slot) end end
    table.sort(want, B.Before)
    local holders = {}                              -- id -> the slots that hold it and should not
    for i, s in ipairs(slots) do
        s.want = want[i] and want[i].id or nil
        if s.id and s.id ~= s.want then
            holders[s.id] = holders[s.id] or {}
            table.insert(holders[s.id], s)
        end
    end
    local moves, used = {}, {}
    for _, s in ipairs(slots) do
        if #moves >= limit then break end
        if s.want and s.id ~= s.want and not used[s] then
            local from
            for _, h in ipairs(holders[s.want] or {}) do
                if not used[h] then
                    if h.want == s.id then from = h; break end
                    from = from or h
                end
            end
            if from then
                used[s], used[from] = true, true
                moves[#moves + 1] = {from = from, to = s}
            end
        end
    end
    return moves
end

function P.Start(target)
    local ok, why = P.Can()
    if not ok then return false, why end
    P.run = {target = target or BAGS, refused = {}, sent = {}, passes = 0}
    B.Notify('split')
    P.Pass()
    return true
end
-- why: a reason it could not finish, nil when it did.
function P.Finish(why)
    local run = P.run
    if not run then return end
    P.run = nil
    B.Notify('split')
    B.SetView(true, run.target.key)
    if why then B.Say('Split stopped: ' .. why)
    elseif (run.stay or 0) > 0 then
        B.Say(('Split done. %d %s could not be moved and stayed.'):format(run.stay, run.stay == 1 and 'item' or 'items'))
    end
end

function P.Pass()
    local run = P.run
    if not run then return end
    if B.InCombat() then return P.Finish('combat.') end
    if P.CursorBusy() then                          -- the player holds something: wait for it a little
        run.cursorSince = run.cursorSince or B.Now()
        if B.Now() - run.cursorSince > P.CURSOR_WAIT then return P.Finish('something is on the cursor.') end
        return B.Later(.2, function() if P.run == run then P.Pass() end end)
    end
    run.cursorSince = nil
    run.passes = run.passes + 1
    if run.passes > P.PASSES then return P.Finish('the bags keep changing.') end
    local slots, stay = P.Read(run.refused, run.target)
    run.stay = stay
    local moves = P.Plan(slots, P.BATCH)
    if #moves == 0 then return P.Finish() end
    run.sent = {}
    for _, m in ipairs(moves) do
        local from, to = m.from, m.to
        C_Container.PickupContainerItem(from.bag, from.slot)
        if not CursorHasItem() then run.refused[key(from.bag, from.slot)] = true
        else
            C_Container.PickupContainerItem(to.bag, to.slot)
            if CursorHasItem() then                 -- not taken: back to its slot
                ClearCursor()
                run.refused[key(from.bag, from.slot)] = true
            else run.sent[#run.sent + 1] = m end
        end
    end
    run.deadline = B.Now() + P.TIMEOUT
    P.Watch(run)
end
-- Has the game answered every move? A slot is settled when it is unlocked and holds what it should.
local function settled(run)
    for _, m in ipairs(run.sent) do
        local a, lockA = itemAt(m.from.bag, m.from.slot)
        local b, lockB = itemAt(m.to.bag, m.to.slot)
        if lockA or lockB or a ~= m.to.id or b ~= m.from.id then return false end
    end
    return true
end
function P.Watch(run)
    B.Later(.05, function()
        if P.run ~= run then return end
        if B.InCombat() then return P.Finish('combat.') end
        if settled(run) then return P.Pass() end
        if B.Now() < run.deadline then return P.Watch(run) end
        -- no answer: a move that changed nothing was refused, its item stays from now on
        for _, m in ipairs(run.sent) do
            if itemAt(m.from.bag, m.from.slot) == m.from.id and itemAt(m.to.bag, m.to.slot) == m.to.id then
                run.refused[key(m.from.bag, m.from.slot)] = true
            end
        end
        P.Pass()
    end)
end
