# Auto BiS Lists

![logo](docs/logo.png)

Auto BiS Lists builds best-in-slot lists for your spec and writes them into AtlasLoot Favourites. It also ranks your upgrades, tells you how to get them and keeps your equipment sets up to date.

## What you get

- **BiS now:** what you can wear at your level, without raids.
- **BiS 60 pre-raid**
- **BiS 60 with raids**

Each item has a note that says where it comes from: boss, quest or profession. Lists you made by hand are not touched.

## How to use it

Click the Auto BiS button on the minimap (or type `/bis`). One window, four tabs:

- **What to get:** pick your spec and press **Scan**. You get the upgrades over what you wear, best first, with how to get each one: drop, recipe and materials, or the quest chain step by step. With TomTom one button points to the next step; with Guidelime another turns the chain into a guide. **Weights** shows the spec's weights in Pawn.
- **What to wear:** better pieces you already own (bags, bank once you have opened it, worn gear) for each Equipment Manager set. **Create / Update set** wears your best pieces, saves the set of that spec and puts your previous gear back (it asks first if a piece would bind to you). **Macro** makes a macro that wears a set; **Ignore** leaves out special sets, such as swimming or running gear.
- **To sell:** weapons and armor in bags and bank that no set uses. Pieces worth a second look are marked. Nothing is sold for you.
- **Options:** game phase, delete the automatic lists.

Every scan also writes the three lists into AtlasLoot Favourites.

## Requirements

AtlasLoot Classic, Pawn and Pawn Forever. Optional: TomTom, Guidelime, TradeSkillMaster (prices).

## Good to know

- These are not the lists of a guide: items are ranked with Pawn Forever's stat weights.
- Check trinkets and weapons with special effects yourself: procs are valued poorly.
- Hit cap, set bonuses, random world drops and random suffixes are not considered.
- English only.
- Tested in game with a level 38 Shaman; other classes only in simulated tests. Please report odd results in the comments, with your spec and the item name.
- Quest rewards come from [QuestieDB](https://github.com/Questie/Questie) (GPLv3); level 60 weights come from Pawn Forever (MIT). This addon is not affiliated with those projects.
- The addon was written with the help of AI (Claude).

## Installation

Install it from CurseForge (project ID 1920747), or copy the addon files into `World of Warcraft/_forever_/Interface/AddOns/AtlasBiSAuto/`. The `tools` and `docs` folders are not needed in game.

## License

GPLv3, see [LICENSE.txt](LICENSE.txt).

## Tools

`tools/` holds the scripts that generated the data files, kept as they were used (comments partly in Italian). They need a local copy of the Forever client data and, where quests are involved, QuestieDB. No client or QuestieDB data is stored here.

Quest chain data: `tools/generate_chains.py`, from QuestieDB.
