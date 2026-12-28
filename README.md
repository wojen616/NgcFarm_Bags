# NgcFarm Bags

An [NgcFarm](../NgcFarm) module (NgcFarm window → **Modules → Bags**, or the module menu) that shows the
backpack and all bags in **one window**, with the **Reagent Bag** in its own row at the bottom. It opens
in place of Blizzard's bags: same keys, same bag buttons, same vendors and bank.

## Use

- **Toolbar**, left to right: the NgcFarm icon opens the NgcFarm window (or brings it to the front), the free
  slots (without the Reagent Bag), **Sort**
  runs Blizzard's own bag sorting, **Split** puts your items in order by type, **x** closes the window. Drag
  the toolbar to move it.
- **Scale**: drag the small grip in the bottom left corner (60 to 160%); right-click it for 100%. **Reset
  windows** in the settings restores the scale and the place.
- **Items** are Blizzard's own item buttons: tooltip, drag and drop, right-click, splitting, chat links,
  selling and cooldowns work as in Blizzard's bags.
- **Search** (under the toolbar) looks for the item name, upper or lower case; other items are dimmed. Esc
  clears it, and so does closing the window.
- **Bottom bar**: the bags put on (drop a bag to put it on, drag it off to take it off, point at it to
  mark its slots), the **keyring** key, free slots (without the Reagent Bag) and gold.
- **Keyring**: the key, or the game's own keyring button, shows its row above the Reagent Bag.
- `/ngcbags` opens or closes the window, `/ngcbags config` opens the settings.

## Bank

At a banker the bank opens in a window of its own, next to the bags, while this module replaces Blizzard's bags.

- One grid with the slots of the bank and of the bags in it. **Search**, **Sort** (Blizzard's bank sorting) and
  **Split** work as in the bags window, on this bank only.
- Right-click moves an item between the bags and the bank; drag and drop works too.
- **Bottom bar**: the bags in the bank (drop a bag to put it in, drag it out, point at it to mark its slots),
  **+** buys the next slot (Blizzard's own question comes first), free slots.
- **Warband bank**, where you can open it: the button on the left of the toolbar switches between the two. It adds
  Deposit items and depositing or withdrawing gold.
  An item that can still be refunded is not sent there by a right-click; dragging it there does not ask.
- Drag the toolbar to move it. The grip in the bottom right corner scales it (60 to 160%), right-click for
  100%; until it is used, the bank has the scale of the bags window.
- Opened in combat, slots not seen since login may appear only after the fight.
- A banker opens the bank at once; hold Shift to see the chat. It also stays when the banker has a quest.

## Settings

| Setting | Default | What it does |
|---|---|---|
| Quality-colored item borders | on | The slot border in Blizzard's color for the item's quality. |
| Split button | on | The **Split** button works. |
| Names above item types | on | The name of each type above its items after **Split**. |
| Space between item types | medium | Off, small, medium or large gap between the types after **Split**. |
| Bank window | on | The bank in this module's window. Off: Blizzard's. |
| Skip banker chat | on | A banker opens the bank at once, also Blizzard's. |
| Replace Blizzard bags | on, unless another bag addon is on | Opens this window in place of Blizzard's bags. |

Settings are shared by the account and kept in NgcFarm's saved data (`NgcFarmDB.modules.bags`).

## Split

A click on **Split** moves the items of the backpack and the regular bags: weapons, armor, consumables, trade
goods, quest items, recipes, bags and ammunition, everything else. Inside a type: by subtype, quality, item.
It never starts by itself, and it is not Blizzard's **Sort**: they never run together.

- The window then shows the name of each type above its items, with a gap between the types, until the next **Sort**. Every slot on screen is the real
  bag slot, in its real order, so dragging items works as usual and no bag slot is wasted.
- Not touched: the Reagent Bag, the keyring and bags for one kind of item (quiver, herb bag...).
- Items only trade places or go to a free slot. Stacks are neither merged nor split.
- Locked items, and items the game refuses to move, stay; a chat line says how many.
- It stops when a fight starts. Click again to go on.

## Good to know

- **Another bag addon** (EllesmereUI Bags, Enhance QoL Bags, Baganator, Bagnon...): this module leaves the
  bag keys to it and says so once. Disable the other one, or turn on **Replace Blizzard bags**.
- **The bank** stays with another bag addon that shows one. Only EllesmereUI Bags' bank is hidden when **Replace
  Blizzard bags** was turned on by hand.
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
