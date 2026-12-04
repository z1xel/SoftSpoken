# E5 — remaining Stories location classifications

Base: `14784f5b9aec387b67a95e6231739e7f102f0888` (E4). Review 2026-12-03. Scope is the two remaining unknown canonical entities referenced by the current Stories Tortoise quest-area inventory, not every unknown entity in the registry.

| Canonical identity | Native AreaTable | Before | After |
|---|---:|---|---|
| `quelthalas` | 2037 | unknown | zone |
| `winter_veil_vale` | 5130 | unknown | zone |

## Quel'Thalas

The pinned Octo native reconciliation (geo-audit-v4/area-reconciliation.csv, row 2037) identifies a terrain-supported distinct area. G5 adds its own Places map/content key 102037. [Octo's new locations description](https://octowow.st/new-locations-and-maps) places its High Elf expansion at the fringes of Quel'Thalas, and [Turtle's geographical description](https://turtle-wow.fandom.com/wiki/Quel%27Thalas) describes it as a region spanning peninsulas. The existing enum uses zone for named regional geography; it has no separate kingdom/region kind. Preserve the scoped area identity and Eastern Kingdoms parent. This classification does not assert access to all of the historical kingdom, a new native map, or physical containment of Alah'Thalas and Thalassian Highlands. No merge with those distinct entities.

## Winter Veil Vale

[Turtle patch 1.16.4](https://turtle-wow.fandom.com/wiki/Patch_1.16.4) explicitly describes its conversion into an instanced zone with holiday quests. [Octo seasonal events](https://octowow.st/seasonal-events) corroborates the holiday destination; [Octo quest 40744](https://octowow.st/db/?quest=40744) identifies quests in Icepaw Village and travel through Frosty from a capital city. The pinned Octo registry has AreaTable 5130 and worldMap representation 813, with existing Places key 105130. An instanced map is not automatically a dungeon/raid. Use zone; preserve its existing separate map and child geography, no new parent, no exterior or instance access edge. Dun Morogh in TurtleAreaMeta is legacy filing, not a verified physical parent of this separate map. Seasonal availability is a separate E6 task; do not guess event dates or current accessibility.

## Changes and tests

Apply a classification-only reviewed delta after the earlier geography layers and before Registry. No canonical IDs, names, primary parents, relations, content bindings, maps, or availability values change. The 40 dungeon/raid entities and E1/E2 counts remain unchanged. Existing Stories filing for area 2037 and 5130, including the legacy seasonal presentation metadata, is retained and covered by the full roster regression. The effective POI export now follows the manifest to prevent omitting E1–E5 layers. The native evidence is checked-in reconciliation plus public descriptions, not a new client extraction or live access test. Other unknown native entities are intentionally not classified in this stage.
