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

- **Safe to delete**: leftovers from old quests, checked by hand.
- **Grey junk**: any grey-quality item, sell it to a vendor.
- **Sell, don't delete**: recipes, cards and old gear that are worth money.
- **Probably leftover**: quest items that are not named in your current quests.
  Some can still belong to an open quest, so check the tooltip first.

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
| `CharDump.lua` | The addon |
| `Make-DeleteList.ps1` | Desktop helper (PowerShell) |
| `*.bat` | Double-click launchers for the helper |
