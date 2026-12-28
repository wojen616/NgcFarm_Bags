local _, ns = ...
-- Lays the slots of a window out, for the bags and the bank. host: .frame, and .headers for the names.
local B = ns.B
local S = B.Slots
local G = {GAP = 4, PAD = 10, HEADER = 15}          -- between slots, window edge, the name above a category
B.Grid = G
local API = _G.NgcFarmAPI

-- From one slot to the next, and the space between them. After S.Measure.
function G.Step(frame)
    local gap = S.Snap(G.GAP, frame, 1)
    return S.size + gap, gap
end
-- The labels above the categories, made once and used again.
local function header(host, i, text)
    local label = host.headers[i]
    if not label then
        local dim = API.UI.THEME.dim
        label = API.UI.label(host.frame, '', 0, 0, 160, 11)
        label:SetTextColor(dim[1], dim[2], dim[3])
        host.headers[i] = label
    end
    label:SetText(text); label:Show()
    return label
end
local function place(host, e, x, y)
    local cell = S.Get(e.bag, e.slot)
    if cell then S.Place(cell, host.frame, x, y) end
end
local function grid(host, list, columns, top)
    local step = G.Step(host.frame)
    for i, e in ipairs(list) do
        place(host, e, G.PAD + (i - 1) % columns * step, top - math.floor((i - 1) / columns) * step)
    end
    return top - math.ceil(#list / columns) * step
end
-- Each group together, the next one beside it when it fits into the row, or below; between them the
-- category gap, in both directions.
local function groups(host, list, columns, top)
    local f = host.frame
    local step, gap = G.Step(f)
    local extra = B.GAPS[B.Get('categoryGap')]
    local between, width = extra > 0 and S.Snap(extra, f, 1) or 0, columns * step - gap
    local head = B.Get('headers') and S.Snap(G.HEADER, f, 1) or 0
    local x, i, count = 0, 1, 0
    top = top - head
    while i <= #list do
        local n = 1
        while list[i + n] and list[i + n].group == list[i].group do n = n + 1 end
        -- a small group is as wide as its name
        local wide, label = n * step - gap, nil
        if head > 0 then
            count = count + 1
            label = header(host, count, B.GroupName(list[i].group))
            wide = math.max(wide, S.Snap(label:GetStringWidth() + 4, f, 1))
        end
        if x > 0 and x + wide > width + .01 then x, top = 0, top - step - between - head end
        if label then label:ClearAllPoints(); label:SetPoint('TOPLEFT', G.PAD + x, top + head) end
        for k = 0, n - 1 do
            place(host, list[i + k], G.PAD + x + k % columns * step, top - math.floor(k / columns) * step)
        end
        top = top - (math.ceil(n / columns) - 1) * step
        x = x + wide + gap + between      -- past the width after several rows
        i = i + n
    end
    return #list > 0 and top - step or top
end
-- Places the slots {bag, slot, group} from top down; returns where the next thing goes.
function G.Lay(host, list, columns, top, grouped)
    return (grouped and groups or grid)(host, list, columns, top)
end
