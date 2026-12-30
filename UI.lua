local _, ns = ...
-- The Bags page in the NgcFarm window (Modules -> Bags), the module registration and /ngcbags.
local B = ns.B
local T = B.Takeover
local UI = {}
B.UI = UI
local API = _G.NgcFarmAPI

-- One line per switch: a new setting is added here and in B.DEFAULTS.
UI.SETTINGS = {
    {key = 'qualityBorders', text = 'Quality-colored item borders', tip = {"Colors each slot's border by the item's quality."}},
    {key = 'split', text = 'Split button', tip = {'Groups items in regular bags by type:', 'weapons, armor, consumables, trade goods, quest items, recipes, bags, other.', 'Keeps stacks intact. Skips specialty bags and the keyring.'}},
    {key = 'headers', text = 'Names above item types', tip = {'Seen after Split, until the next Sort.'}},
    {key = 'categoryGap', text = 'Space between item types', values = B.GAP_ORDER, tip = {'Seen after Split, until the next Sort.', 'Click to change: off, small, medium, large.'}},
    {key = 'bank', text = 'Bank window', tip = {'The bank in a window like this one, with search, Sort and Split.', "Off: Blizzard's bank. Needs Replace Blizzard bags."}},
    {key = 'skipGossip', text = 'Skip banker chat', tip = {'A banker opens the bank at once.', 'Hold Shift to see the chat. It also stays when the banker has a quest.'}},
    {key = 'replace', text = 'Replace Blizzard bags', get = function() return T.active or B.Get('replace') == true end,
        tip = {'The bag keys and buttons, vendors and the bank open this window.', 'On by default, unless another bag addon is on.'}},
}
local function get(s) if s.get then return s.get() end return B.Get(s.key) end

function UI.Build(page)
    UI.page = page
    local kit = API.UI
    local g, dim = kit.GOLD, kit.THEME.dim
    page.logo = page:CreateTexture(nil, 'ARTWORK')
    page.logo:SetSize(40, 40); page.logo:SetPoint('TOPLEFT', 20, -10)
    page.logo:SetTexture(B.LOGO)
    local title = kit.label(page, 'BAGS', 70, -16, 400, 15); title:SetTextColor(g[1], g[2], g[3])
    local sub = kit.label(page, 'All your bags in one window, with the Reagent Bag in its own row.', 70, -36, 700, 12)
    sub:SetTextColor(dim[1], dim[2], dim[3])
    page.toggles = {}
    local y = -76
    for _, s in ipairs(UI.SETTINGS) do
        kit.label(page, s.text, 22, y - 4, 240, 13)
        local t
        if s.values then
            t = kit.button(page, '', 270, y, 90, function()
                local at = 1
                for i, v in ipairs(s.values) do if v == get(s) then at = i end end
                B.Set(s.key, s.values[at % #s.values + 1])
            end)
        else
            t = kit.toggle(page, 270, y - 2)
            t:SetScript('OnClick', function(self) B.Set(s.key, self:GetChecked()); UI.Paint() end)
        end
        t:SetScript('OnEnter', function(self) kit.tooltip(self, s.text, s.tip) end)
        t:SetScript('OnLeave', function() GameTooltip:Hide() end)
        page.toggles[s.key] = t
        y = y - 32
    end
    page.status = kit.label(page, '', 22, y - 4, 960, 12)
    page.status:SetTextColor(dim[1], dim[2], dim[3])
    y = y - 34
    page.open = kit.button(page, 'Open bags', 22, y, 130, UI.Toggle)
    page.reset = kit.button(page, 'Reset windows', 160, y, 130, function() B.Window.ResetPosition() end)
    local help = kit.label(page, 'Drag the toolbar to move the window, its bottom left corner to scale it. In the search box, Esc clears it. Chat: /ngcbags (open or close), /ngcbags config (this page).', 22, y - 40, 960, 11)
    help:SetTextColor(dim[1], dim[2], dim[3])
    UI.Paint()
end
function UI.Paint()
    local page = UI.page
    if not page then return end
    for _, s in ipairs(UI.SETTINGS) do
        local t = page.toggles[s.key]
        if s.values then t:SetText((get(s):gsub('^%l', string.upper))) else t:SetChecked(get(s) and true or false) end
    end
    page.status:SetText(T.StatusText())
end
function UI.Toggle()
    local ok, why = B.Toggle()
    if not ok then B.Say(why) end
    return ok, why
end
B.OnChange(UI.Paint)

if API and API.RegisterModule then
    API.RegisterModule({id = 'bags', name = 'Bags', icon = B.ICON,
        description = 'All your bags in one window, with the Reagent Bag in its own row.',
        Build = UI.Build, OnShow = UI.Paint,
        shortcut = {label = 'Bags', action = 'Open bags', Open = function() return B.Toggle() end,
            Hint = function()
                local free, slots = B.Space(B.BagIds().regular)
                return ('%d of %d slots free.'):format(free, slots)
            end}})
end

SLASH_NGCFARMBAGS1 = '/ngcbags'
if SlashCmdList then
    SlashCmdList.NGCFARMBAGS = function(msg)
        msg = tostring(msg or ''):lower()
        if msg:find('config', 1, true) or msg:find('options', 1, true) then API.Open('bags') else UI.Toggle() end
    end
end
