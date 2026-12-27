# NgcFarm Bags

An [NgcFarm](../NgcFarm) module (NgcFarm window → **Modules → Bags**, or the module menu) that shows the
backpack and all bags in **one window**, with the **Reagent Bag** in its own row at the bottom. It opens
in place of Blizzard's bags: same keys, same bag buttons, same vendors and bank.

## Use

- **Toolbar**: the NgcFarm icon opens the NgcFarm window (or brings it to the front), **Sort** runs
  Blizzard's own bag sorting (not in combat), **x** closes the window. Drag the toolbar to move it.
- **Items** are Blizzard's own item buttons: tooltip, drag and drop, right-click, splitting, chat links,
  selling and cooldowns work as in Blizzard's bags.
- `/ngcbags` opens or closes the window, `/ngcbags config` opens the settings.

## Settings

| Setting | Default | What it does |
|---|---|---|
| Quality-colored item borders | on | The slot border in Blizzard's color for the item's quality. |
| Organize by item type | on | Shows items of one type together, gray items last. |
| Replace Blizzard bags | on, unless another bag addon is on | Opens this window in place of Blizzard's bags. |

Settings are shared by the account and kept in NgcFarm's saved data (`NgcFarmDB.modules.bags`).

**Organize by item type** changes only the order on screen: **no item is ever moved**, and the Reagent Bag
is not part of it. The order is set when the window opens, when a setting or a bag changes, and after
**Sort**; an item looted while the window is open appears in a free slot and joins its type at the next opening.

## Good to know

- **Another bag addon** (EllesmereUI Bags, Enhance QoL Bags, Baganator, Bagnon...): this module leaves the
  bag keys to it and says so once. Disable the other one, or turn on **Replace Blizzard bags**.
- **Gamepad interface style**: its D-pad works only in Blizzard's bags, so they stay.
- The **keyring** opens in its Blizzard window.
- A bag put on in combat shows its slots after the fight.

## Development

`python3 -m unittest tools/test_bags.py` (needs `lupa`; or `luajit tools/test_bags.lua`) and
`tools/test_with_ngcfarm.py` (needs the NgcFarm checkout next to this one) use a mocked WoW API.
`tools/build_release.py` makes the package, `tools/make_icon.py` the icons.
