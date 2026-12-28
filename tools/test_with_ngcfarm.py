"""NgcFarm_Bags inside the real NgcFarm window: NgcFarm's own test harness (tools/test_main_window.lua,
mocked WoW API, Lua 5.1) loads NgcFarm's UI and Modules, then Bags registers and its page is built with
the real NgcFarm look (NgcFarmAPI.UI); settings land in NgcFarmDB.modules.bags.
NgcFarm checkout: $NGCFARM or ../NgcFarm. Skipped when it is not there.
Run: python3 -m unittest tools/test_with_ngcfarm.py"""
import os
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
NGCFARM = pathlib.Path(os.environ.get('NGCFARM', ROOT.parent / 'NgcFarm'))
HARNESS = NGCFARM / 'tools' / 'test_main_window.lua'
RUNNER = 'for _, name in ipairs(order) do\n    fresh()'

TEST = r'''
test('Bags: page and toolbar with the real NgcFarm', function()
    for _, name in ipairs({'MapOverlay.lua', 'Modules.lua', 'UI.lua'}) do
        assert(loadchunk(read(name), '@' .. name))('NgcFarm', ns)
    end
    local M = getmetatable(UIParent)
    for _, k in ipairs({'EnableKeyboard', 'SetPropagateKeyboardInput', 'EnableMouseWheel', 'SetTexCoord', 'SetWordWrap',
        'SetDisabledTexture', 'SetAlpha', 'SetDrawLayer', 'Raise', 'SetVertexColor', 'SetScale',
        'SetNormalTexture', 'SetPushedTexture', 'SetHighlightTexture', 'GetNormalTexture', 'GetPushedTexture'}) do M[k] = M[k] or function() end end
    function M:GetHighlightTexture() return CreateFrame() end
    function M:SetShown(v) self.shown = v end
    Enum = {BagIndex = {Keyring = -1, Backpack = 0, ReagentBag = 5}}
    C_Container = {GetContainerNumSlots = function() return 0 end, GetContainerNumFreeSlots = function() return 0, 0 end,
        ContainerIDToInventoryID = function(b) return 30 + b end}
    local bns = {}
    for _, name in ipairs({'Core.lua', 'Slots.lua', 'Footer.lua', 'Split.lua', 'Grid.lua', 'Window.lua', 'Takeover.lua', 'Bank.lua', 'UI.lua'}) do
        local f = assert(io.open(BAGS_ROOT .. '/' .. name, 'rb')); local text = f:read('*a'); f:close()
        assert(loadchunk(text, '@' .. name))('NgcFarm_Bags', bns)
    end
    local B = bns.B
    ns.UI:Toggle()
    local panel, button = ns.UI.panel, nil
    for _, b in ipairs(panel.moduleButtons) do if b.moduleID == 'bags' then button = b end end
    assert(button and button:GetText():find('NgcFarm_Bags\\Media\\bags', 1, true), 'Modules entry with icon')
    button.scripts.OnClick(button)
    local page = panel.modulePages.bags
    assert(panel.tab == 'module:bags' and page and not page.error, page and page.error and page.error:GetText())
    local t = page.toggles.qualityBorders
    assert(t:GetChecked() == true)
    t:SetChecked(false); t.scripts.OnClick(t)
    assert(NgcFarmDB.modules.bags.qualityBorders == false, 'saved with NgcFarm')
    local sc = ns.Modules.Shortcut('bags')
    assert(sc.label == 'Bags' and sc.action == 'Open bags' and sc.state == 'ready', 'module menu')
    local f = B.Window.Create()
    panel:Hide(); f.main.scripts.OnClick(); assert(panel:IsShown(), 'the toolbar button opens NgcFarm')
    f.main.scripts.OnClick(); assert(panel:IsShown(), 'and never closes it')
end)
'''


@unittest.skipUnless(HARNESS.exists(), 'NgcFarm checkout not found')
class WithNgcFarmTest(unittest.TestCase):
    def test_page_in_ngcfarm(self):
        from lupa.lua51 import LuaRuntime
        text = HARNESS.read_text(encoding='utf-8')
        self.assertIn(RUNNER, text)
        text = text.replace(RUNNER, TEST + "\norder = {'Bags: page and toolbar with the real NgcFarm'}\n" + RUNNER)
        lua = LuaRuntime(unpack_returned_tuples=True)
        lua.globals().ROOT = str(NGCFARM).replace('\\', '/')
        lua.globals().BAGS_ROOT = str(ROOT).replace('\\', '/')
        lua.globals().NO_EXIT = True
        lua.execute(text)
        self.assertEqual(lua.globals().TEST_FAILURES, 0)


if __name__ == '__main__':
    unittest.main()
