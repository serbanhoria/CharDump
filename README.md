# CharDump

A small World of Warcraft addon for **WoW Forever**. It saves a snapshot of your character
(gear, bags, bank, talents, stats, professions, quest log) and builds a list of
bag, bank and keyring items you can safely delete or sell.

## Install

1. Open the [latest release](https://github.com/serbanhoria/CharDump/releases/latest).
2. Under **Assets**, download **CharDump.zip**. (Not "Source code": that one has a folder named
   `CharDump-<version>` with extra files, and WoW only loads the addon from a folder named exactly
   `CharDump`.)
3. Unzip it into `World of Warcraft\_forever_\Interface\AddOns\`. The zip contains one folder,
   `CharDump`, so you end up with `...\Interface\AddOns\CharDump\CharDump.toc`.
4. Restart the game. If it shows as out of date, tick **Load out of date AddOns** in the AddOns list.

To update, delete the old `CharDump` folder and unzip the new release in its place. Your saved
data is kept: it lives in the `WTF` folder, not in the addon folder.

### Publishing a new version (maintainers)

Raise `## Version:` in `CharDump.toc` and push to `main`. The
[Release workflow](.github/workflows/release.yml) builds `CharDump.zip` with `tools/package.sh`,
checks it, and publishes it as release `v<version>`. It can also be started by hand from the
**Actions** tab (Release, then **Run workflow**); a version that is already released is skipped.
To build the zip locally, run `tools/package.sh`.

## Use

| Action | What it does |
|---|---|
| Minimap button, left-click | Show or hide the cleanup window |
| Minimap button, right-click | Save your character snapshot (then `/reload` to write it to disk) |
| Minimap button, drag | Move the button around the minimap |
| `/chardump` | Save your character snapshot |
| `/chardump list` | Show or hide the delete list |
| `/chardump minimap` | Hide or show the minimap button |

CharDump is also in the game's addon menu next to the minimap.

### In your bags

- **Bag icons:** items get a small corner icon: red X = safe to delete, gold coin = sell,
  yellow ? = check first, ! = keep for a quest in your log. With
  [Baganator](https://www.curseforge.com/wow/addons/baganator) the icon is a Baganator corner widget
  (move or turn it off under Baganator's *Icons* settings) and grey junk keeps Baganator's own coin.
  Without Baganator the icons go on the game's own bags.
- **Tooltips:** hover any item you own (bags, bank, chat links) to see its CharDump verdict and the quest
  reason.
- **Baganator button:** a CharDump button at the bottom of the backpack opens the cleanup list; the
  number on it is safe-to-delete + grey junk.

### The cleanup window

**Right-click any item** in the window to see the quests it is connected to, each with its level and
your status: in your quest log, not done yet, done, or not for your race or class. From there:

- For a quest in your log: its **objectives and progress**, and **Show on map**, which selects the quest
  in your quest log and opens its map. On WoW Forever the quest log is a side panel of the world map;
  if it is hidden (full-screen map, or you closed it), press **L** to see the selected quest.
- Quests with the same name, like the city *A Donation of Runecloth* quests, share one line that
  opens to each quest giver.
- **Quest giver** name, zone and coordinates for a quest you haven't done, with **Show on map** and
  **Set a waypoint** (a TomTom arrow if TomTom is installed, otherwise the game's map pin).
- **Link quest in chat**.

Quest giver locations come from QuestieDB, so they need Questie. Opening the quest log or map is
skipped during combat and in controller mode, where it can break the map or crash WoW Forever.

Items in your bags are grouped in sections you can fold, with icons and quality colors. Items in your
bank have their own foldable **In your bank** section at the bottom, with each item's verdict and the
time the bank was last checked (the game only lets addons read the bank while it is open). Hover a row for the item
tooltip, Shift-click to link it in chat. **Sell junk** sells grey items while a vendor is open, 12 per
click so you can buy any back. **Copy as text** shows the plain list for Ctrl+C.

The bank can only be read while it is open: open your bank once and CharDump remembers
it. Each character gets its own list.

### The delete list

CharDump looks every bag, bank and keyring item up in two quest databases and checks each quest
that uses the item against your character:

1. **Built in: CMaNGOS Classic-DB.** Every original Classic quest and the items it needs, uses,
   hands out or is started by. Shipped with CharDump in `CharDumpData.lua`, so it works without any
   other addon.
2. **Live: QuestieDB**, if [Questie](https://github.com/Questie/Questie) is installed. Also covers
   the new WoW Forever quests, and updates whenever you update Questie.

When both know an item, the more careful answer wins: an item is only safe when every quest either
database knows for it is finished, or is not for your race or class.

| Section | Meaning |
|---|---|
| **Safe to delete** | Every quest that uses the item is finished, or is not for your race or class. The reason and the database are shown next to the item. |
| **Grey junk** | Grey-quality items: sell them to a vendor. |
| **Sell, don't delete** | Recipes, cards and old gear that are worth money. |
| **Check first** | A quest you haven't done yet still uses the item, or the item starts one, or it is a WoW Forever item neither database knows. |
| **Keep** | The item is needed for a quest in your quest log. |

Crafting materials and consumables are only ever marked **Keep** (when a quest in your log needs
them), never safe: many repeatable turn-in quests accept them.

### Delete list as a text file on your Desktop

WoW addons cannot write files outside the game's save folder, so a small helper does it:

- **Make Delete List.bat**: double-click after a `/reload`. It writes
  `WoW delete list.txt` to your Desktop and opens it.
- **Auto Delete List (keep open).bat**: leave it running while you play. The text file is
  rewritten every time the game saves (`/reload`, logout, exit).

Windows may show a "protect your PC" warning the first time: click *More info*, then *Run anyway*.

## Where the data is saved

`_forever_\WTF\Account\<account>\SavedVariables\CharDump.lua`

| Variable | Contents |
|---|---|
| `CharDumpDB` | One snapshot per character |
| `CharDumpDeleteList` | One delete list per character |
| `CharDumpSettings` | Minimap button position |

## Files

| File | Purpose |
|---|---|
| `CharDump.toc` | Addon manifest (Interface 16001 = WoW Forever) |
| `CharDumpData.lua` | Built-in quest database, generated from CMaNGOS Classic-DB |
| `CharDump.lua` | The addon |
| `Make-DeleteList.ps1` | Desktop helper (PowerShell) |
| `*.bat` | Double-click launchers for the helper |
| `tools/build_cmangos_data.py` | Rebuilds `CharDumpData.lua` |
| `tools/check_wow_api.py` | Checks that every game API CharDump uses exists in a client version |
| `tools/package.sh` | Builds the release zip |

## Rebuilding the built-in database

1. Clone [cmangos/classic-db](https://github.com/cmangos/classic-db) and load it into MariaDB or
   MySQL: `Full_DB/*.sql.gz` first, then every file in `Updates/` in numeric order.
2. Run:
   ```bash
   python3 tools/build_cmangos_data.py --mysql "mariadb -uroot" --db classicmangos \
       --source "CMaNGOS classic-db <commit>" > CharDumpData.lua
   ```

## Checking against a new game version

Blizzard's interface code for WoW Forever is mirrored on GitHub
([Gethe/wow-ui-source](https://github.com/Gethe/wow-ui-source/tree/forever)) together with an API list
generated from the client ([Ketho/BlizzardInterfaceResources](https://github.com/Ketho/BlizzardInterfaceResources/tree/forever)).
After a game patch, check that everything CharDump calls still exists:

```bash
git clone --depth 1 --branch forever https://github.com/Ketho/BlizzardInterfaceResources /tmp/bir
git clone --depth 1 --branch forever https://github.com/Gethe/wow-ui-source /tmp/ui
python3 tools/check_wow_api.py /tmp/bir /tmp/ui
```

## License and credits

CharDump is released under the **GNU General Public License v3** (see `LICENSE`).

- Quest data in `CharDumpData.lua` comes from [CMaNGOS Classic-DB](https://github.com/cmangos/classic-db),
  released under the GPL v3. Its license and copyright notice are in `licenses/`.
- Live quest data comes from [QuestieDB](https://github.com/Questie/QuestieDB) when it is installed;
  CharDump reads it through QuestieDB's public interface and does not include any of its data.
- World of Warcraft content and materials are trademarks and copyrights of Blizzard or its
  licensors. CharDump is a free, non-commercial fan project and is not affiliated with Blizzard.
