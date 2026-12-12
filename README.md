# CharDump

A small World of Warcraft addon for **WoW Forever**. It saves a snapshot of your character
(gear, bags, bank, talents, stats, professions, quest log) and builds a list of
bag, bank and keyring items you can safely delete or sell.

## Install

1. Download this repository (green **Code** button, then **Download ZIP**) or a release zip.
2. Put the folder in `World of Warcraft\_forever_\Interface\AddOns\`.
3. **The folder must be named exactly `CharDump`.** GitHub's ZIP download names it
   `CharDump-main`, so rename it.
4. Restart the game. If it shows as out of date, tick **Load out of date AddOns** in the AddOns list.

## Use

| Action | What it does |
|---|---|
| Minimap button, left-click | Show or hide the delete list |
| Minimap button, right-click | Save your character snapshot (then `/reload` to write it to disk) |
| Minimap button, drag | Move the button around the minimap |
| `/chardump` | Save your character snapshot |
| `/chardump list` | Show or hide the delete list |
| `/chardump minimap` | Hide or show the minimap button |

CharDump is also in the game's addon menu next to the minimap.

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

## Rebuilding the built-in database

1. Clone [cmangos/classic-db](https://github.com/cmangos/classic-db) and load it into MariaDB or
   MySQL: `Full_DB/*.sql.gz` first, then every file in `Updates/` in numeric order.
2. Run:
   ```bash
   python3 tools/build_cmangos_data.py --mysql "mariadb -uroot" --db classicmangos \
       --source "CMaNGOS classic-db <commit>" > CharDumpData.lua
   ```

## License and credits

CharDump is released under the **GNU General Public License v3** (see `LICENSE`).

- Quest data in `CharDumpData.lua` comes from [CMaNGOS Classic-DB](https://github.com/cmangos/classic-db),
  released under the GPL v3. Its license and copyright notice are in `licenses/`.
- Live quest data comes from [QuestieDB](https://github.com/Questie/QuestieDB) when it is installed;
  CharDump reads it through QuestieDB's public interface and does not include any of its data.
- World of Warcraft content and materials are trademarks and copyrights of Blizzard or its
  licensors. CharDump is a free, non-commercial fan project and is not affiliated with Blizzard.
