#!/usr/bin/env python3
"""Check that the game APIs CharDump.lua uses exist in a WoW client version.

Uses Ketho's BlizzardInterfaceResources (generated from the game client) and Gethe's mirror of the
game's own interface code, e.g. for WoW Forever:
  git clone --depth 1 --branch forever https://github.com/Ketho/BlizzardInterfaceResources /tmp/bir
  git clone --depth 1 --branch forever https://github.com/Gethe/wow-ui-source /tmp/ui
  python3 tools/check_wow_api.py /tmp/bir /tmp/ui

Checks namespaced C_ functions, registered events, and a list of Blizzard UI globals CharDump relies on.
Names from other addons (Questie, Baganator, TomTom) are not checked.
"""
import os
import re
import sys

UI_GLOBALS = [
    "MenuUtil", "TooltipDataProcessor", "UiMapPoint", "ChatFrameUtil", "ITEM_QUALITY_COLORS",
    "InputUtil", "WorldMapFrame", "QuestMapFrame", "ContainerFrameCombinedBags", "GameTooltip",
    "ItemRefTooltip", "Minimap", "UIParent", "UISpecialFrames", "GetQuestUiMapID", "InCombatLockdown",
    "hooksecurefunc", "GetCursorPosition", "IsModifiedClick", "UnitRace", "UnitClass", "UnitName",
]


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    res_dir = os.path.join(sys.argv[1], "Resources")
    read = lambda f: open(os.path.join(res_dir, f), encoding="utf-8", errors="ignore").read()
    api, events, framexml = read("GlobalAPI.lua"), read("Events.lua"), read("FrameXML.lua")
    parts = [api, framexml, read("Frames.lua"), read("Mixins.lua")]
    for root, _, files in os.walk(os.path.join(sys.argv[2], "Interface")):
        for f in files:
            if f.endswith((".lua", ".xml")) and "APIDocumentation" not in root:
                parts.append(open(os.path.join(root, f), encoding="utf-8", errors="ignore").read())
    everything = "\n".join(parts)
    here = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    code = re.sub(r"--[^\n]*", "", open(os.path.join(here, "CharDump.lua"), encoding="utf-8").read())

    namespaced = sorted(set(re.findall(r"\b(C_[A-Za-z]+\.[A-Za-z_]+)", code)))
    used_events = sorted(set(re.findall(r'RegisterEvent\("([A-Z_]+)"\)', code)))
    missing = [n for n in namespaced if f'"{n}"' not in api]
    missing += [f"event {e}" for e in used_events if f'"{e}"' not in events]
    missing += [g for g in UI_GLOBALS if g in code and not re.search(r"\b" + re.escape(g) + r"\b", everything)]

    print(f"Checked {len(namespaced)} C_ functions, {len(used_events)} events, "
          f"{sum(g in code for g in UI_GLOBALS)} UI globals")
    if missing:
        print("Not found in this client version:")
        for m in missing:
            print("  " + m)
        sys.exit(1)
    print("All found.")


if __name__ == "__main__":
    main()
