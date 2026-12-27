# NgcFarm Bags

An [NgcFarm](../NgcFarm) module (NgcFarm window → **Modules → Bags**, or the module menu) that shows the
backpack and all bags in **one window**, with the **Reagent Bag** in its own row at the bottom. It opens
in place of Blizzard's bags: same keys, same bag buttons, same vendors and bank.

## Use

- **Toolbar**, left to right: the NgcFarm icon opens the NgcFarm window (or brings it to the front), **Sort** runs
  Blizzard's own bag sorting (not in combat), **By type** switches the grouping by item type (lit while on), **x** closes the window. Drag the toolbar to move it.
- **Items** are Blizzard's own item buttons: tooltip, drag and drop, right-click, splitting, chat links,
  selling and cooldowns work as in Blizzard's bags.
- **Search** (under the toolbar) is Blizzard's item search; other items are dimmed. Esc clears it, and so
  does closing the window.
- **Bottom bar**: the bags put on (drop a bag to put it on, drag it off to take it off, point at it to
  mark its slots), the **keyring** key, free slots (without the Reagent Bag) and gold.
- **Keyring**: the key, or the game's own keyring button, shows its row above the Reagent Bag.
- `/ngcbags` opens or closes the window, `/ngcbags config` opens the settings.

## Settings

| Setting | Default | What it does |
|---|---|---|
| Quality-colored item borders | on | The slot border in Blizzard's color for the item's quality. |
| Organize by item type | on | Shows items of one type in a group, gray items last. Same as **By type** in the toolbar. |
| Space between item types | medium | Small, medium or large gap between the groups. |
| Replace Blizzard bags | on, unless another bag addon is on | Opens this window in place of Blizzard's bags. |

Settings are shared by the account and kept in NgcFarm's saved data (`NgcFarmDB.modules.bags`).

**Organize by item type** changes only where a slot is drawn; every slot stays a real bag slot, so dragging
items works as usual. It changes only the order on screen: **no item is ever moved**, and the Reagent Bag
is not part of it. The order is set when the window opens, when a setting or a bag changes, and after
**Sort**. An item looted while the window is open appears in a free slot and joins its type at the next opening.

## Good to know

- **Another bag addon** (EllesmereUI Bags, Enhance QoL Bags, Baganator, Bagnon...): this module leaves the
  bag keys to it and says so once. Disable the other one, or turn on **Replace Blizzard bags**.
- **Gamepad interface style**: its D-pad works only in Blizzard's bags, so they stay.
- Each slot has **one** thin border: gray, in the quality color, or gold for a quest item. A small **!** marks an
  item that starts a quest, a small gold square one you have not looked at yet.
- **ConsolePort**: the window is registered with its cursor.
- A bag put on in combat shows its slots at once, up to 36; the rest of a bigger one after the fight.
- The Reagent Bag stays in one row up to 18 slots.

## Development

`python3 -m unittest tools/test_bags.py` (needs `lupa`; or `luajit tools/test_bags.lua`) and
`tools/test_with_ngcfarm.py` (needs the NgcFarm checkout next to this one) use a mocked WoW API.
`tools/build_release.py` makes the package, `tools/make_icon.py` the icons.
