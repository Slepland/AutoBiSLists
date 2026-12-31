# Auto BiS Lists

![logo](docs/logo.png)

Auto BiS Lists builds best-in-slot lists for your spec and writes them into AtlasLoot Favourites, so you do not have to add the items one by one.

## What you get

- **BiS now:** what you can wear at your level, without raids.
- **BiS 60 pre-raid**
- **BiS 60 with raids**

Each item has a note that says where it comes from: boss, quest or profession. Lists you made by hand are not touched.

## How to use it

Type `/bis`, or click the Auto BiS button on the AtlasLoot window, then pick your spec.

- `/bis phase 2` - include content up to that phase (1 to 6)
- `/bis clear` - delete only the automatic lists

## Requirements

AtlasLoot Classic, Pawn and Pawn Forever.

## Good to know

- These are not the lists of a guide: items are ranked with Pawn Forever's stat weights.
- Check trinkets and weapons with special effects yourself: procs are valued poorly.
- Hit cap, set bonuses, random world drops and random suffixes are not considered.
- English only.
- Since 1.0.1 it has been tested in game with a level 38 Shaman; other classes only in simulated tests. Please report odd results in the comments, with your spec and the item name.
- Quest rewards come from [QuestieDB](https://github.com/Questie/Questie) (GPLv3); level 60 weights come from Pawn Forever (MIT). This addon is not affiliated with those projects.
- The addon was written with the help of AI (Claude).

## Installation

Install it from CurseForge (project ID 1920747), or copy the addon files into `World of Warcraft/_forever_/Interface/AddOns/AtlasBiSAuto/`. The `tools` and `docs` folders are not needed in game.

## License

GPLv3, see [LICENSE.txt](LICENSE.txt).

## Tools

`tools/` holds the scripts that generated the data files, kept as they were used (comments partly in Italian). They need a local copy of the Forever client data and, where quests are involved, QuestieDB. No client or QuestieDB data is stored here.
