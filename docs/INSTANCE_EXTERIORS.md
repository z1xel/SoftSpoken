# E2 — instance exterior completeness

Base: `de61bf4e77b0692d4a68e401c48337cb49a5a5b1` (E1). Scope: the 40 dungeon/raid entities in the effective Octo catalogue, not battlegrounds, arenas or unclassified locations. Review 2026-12-03.

**Result:** 25 existing exterior relationships retained; 4 new relationships (3 using existing canonical outdoor locations, 1 new unbound landmark), 29/40 instances now have an explicit exterior. All 40 reviewed. The remaining 11 are explicitly accounted for below, not presumed to have missing entities.

An `exteriorOf` edge identifies an outdoor/non-instanced counterpart of a particular instance, not any place from which the instance can be entered. A shared complex may have more than one instance. A same-name or copied WMO, an entrance region, or an outdoor view of an inaccessible structure does not by itself justify an additional entity. Existing IDs, content bindings, map subjects, split-area rules and parent relationships are unchanged. No new Places POI, lore entry or discovery behavior is generated.

## Accepted additions

| Exterior ID | Instance ID | Evidence and limitation |
|---|---|---|
| `deadwind_pass.karazhan` | `tower_of_karazhan` | G5.8 WMO coverage R/map 0/area 2562 and the existing parent in Deadwind Pass; [Karazhan](https://turtle-wow.fandom.com/wiki/Karazhan), [Tower of Karazhan](https://turtle-wow.fandom.com/wiki/Tower_of_Karazhan), [Deadwind Pass](https://turtle-wow.fandom.com/wiki/Deadwind_Pass). The exterior is the shared tower complex, not a second raid. |
| `deadwind_pass.karazhan` | `lower_karazhan_halls` | Same outdoor tower; [Lower Karazhan Halls](https://turtle-wow.fandom.com/wiki/Lower_Karazhan_Halls) and [Octo Karazhan 10 guide](https://octowow.st/forum/viewtopic.php?t=1684) identify the adjacent instance in the tower. This does not resolve G5's held map 532/814 shared room assignments. |
| `stormwrought_castle` | `stormwrought_ruins` | Existing outdoor AreaTable 5570, parent Balor. [Stormwrought Castle](https://turtle-wow.fandom.com/wiki/Stormwrought_Castle) explicitly identifies the exterior; [Stormwrought Ruins](https://turtle-wow.fandom.com/wiki/Stormwrought_Ruins) identifies the instance inside the ruins. [Original patch announcement](https://forum.turtlecraft.gg/viewtopic.php?f=63&t=17688) corroborates the fortress. Preserve the distinct `stormwrought_ruins.stormwrought_castle` interior subzone; Treacherous Crags is an alternate entrance, not another castle. |
| `stormwind_stockade.exterior` | `stormwind_stockade` | The non-instanced prison building by the canals is documented in [Warcraft Wiki](https://warcraft.wiki.gg/wiki/Stormwind_Stockade), [Classic Stockade](https://warcraft.wiki.gg/wiki/Stormwind_Stockade_%28Classic%29) (quest giver outside), and [Turtle Canals](https://turtle-wow.fandom.com/wiki/Canals_%28Stormwind_City%29). G5 defines `stormwind_city.canals`; AreaTable 717 belongs to the instance, not this building. Allocate only a geographically distinct unbound landmark with a descriptive qualified label, no invented source ID or map/lore/discovery binding. E1 entrance is refined from city to landmark. Exact Octo live placement not tested. |

## Retained existing exterior pairs

- `blackfathom_deeps.exterior` → `blackfathom_deeps`
- `caverns_of_time.exterior` → `caverns_of_time`
- `dire_maul.exterior` → `dire_maul`
- `dragonmaw_retreat.exterior` → `dragonmaw_retreat`
- `frostmane_hollow.exterior` → `frostmane_hollow`
- `gilneas_city.exterior` → `gilneas_city`
- `gnomeregan.exterior` → `gnomeregan`
- `razorfen_downs.exterior` → `razorfen_downs`
- `razorfen_kraul.exterior` → `razorfen_kraul`
- `ruins_of_ahnqiraj.exterior` → `ruins_of_ahnqiraj`
- `shadowfang_keep.exterior` → `shadowfang_keep`
- `stratholme.exterior` → `stratholme`
- `timbermaw_hold.exterior` → `timbermaw_hold`
- `uldaman.exterior` → `uldaman`
- `zulfarrak.exterior` → `zulfarrak`
- `zulgurub.exterior` → `zulgurub`
- `maraudon.exterior` → `maraudon`
- `hateforge_quarry.exterior` → `hateforge_quarry`
- `deadmines.exterior` → `deadmines`
- `karazhan_crypt.exterior` → `karazhan_crypt`
- `scarlet_monastery.exterior` → `scarlet_monastery`
- `scholomance.exterior` → `scholomance`
- `wailing_caverns.exterior` → `wailing_caverns`
- `sunken_temple.exterior` → `sunken_temple`
- `onyxias_lair.exterior` → `onyxias_lair`

## No allocation / holds

| Instance | Disposition | Rationale |
|---|---|---|
| `ahnqiraj_temple` | Hold facade identity | G5.8 row R/map 1/area 0 explicitly holds shared Ahn Qiraj facade; [Classic AQ40](https://www.wowhead.com/classic/guide/temple-ahnqiraj-aq40-overview-classic-wow) confirms access through gates, not a distinct temple exterior identity. Do not equate the shared gate complex with the AQ40 temple exterior. |
| `blackrock_depths` | Shared entrance context only | Blackrock Mountain is not a separate copy of Depths. |
| `blackrock_spire` | Shared entrance context only | Blackrock Mountain is the access complex, not a separate Spire identity. |
| `blackwing_lair` | Nested entrance only | E1 mountain/Spire access is not a non-instanced counterpart of the raid. |
| `crescent_grove` | Hold distinct grove exterior | [Octo quest 40091](https://octowow.st/db/?quest=40091) identifies waterfall near Mystral Lake, but not an independently named exterior grove. G5 native area 5077 is instanced. |
| `emerald_sanctum` | Entrance only | Emerald Gateway is the access point; distinct exterior of the Sanctum not established. |
| `molten_core` | Nested entrance only | Depths portal and mountain shortcut do not establish an outdoor Molten Core. |
| `naxxramas` | Hold separate exterior identity | [Classic Naxxramas](https://warcraft.wiki.gg/wiki/Naxxramas_%28Classic%29) and [original quest](https://warcraft.wiki.gg/wiki/Quest%3AThe_Dread_Citadel_-_Naxxramas) identify the floating citadel and access in Plaguewood. No independently recognized non-instanced exterior area confirmed; do not create a duplicate necropolis. |
| `ragefire_chasm` | Entrance only | G5 recognizes `orgrimmar.cleft_of_shadow` outside and holds the duplicated map 389 Cleft context. The Cleft is not itself an outdoor Ragefire Chasm. |
| `stormwind_vault` | Hold separate prison exterior | [Classic Vault](https://warcraft.wiki.gg/wiki/Stormwind_Vault) documents a separate prison building; [Turtle Vault](https://turtle-wow.fandom.com/wiki/Stormwind_Vault) and [Mirror Lake](https://turtle-wow.fandom.com/wiki/Mirror_Lake) support city and waterfall entrance contexts. Exact correspondence of the Octo city portal to that building still needs corroboration. The waterfall is an access route, not the prison exterior. |
| `windhorn_canyon` | Hold cave identity | [Octo forum report](https://octowow.st/forum/viewtopic.php?t=755) mentions a cave approach (search-index evidence; forum requires login for full text). G5-native-context-review holds map 819/declared 820/area 5641 copied terrain; existing Windhorn Caverns (5731) is distinct. Do not infer an exterior relation from shared names or reused geometry. |

Additional E1 entrance precision candidates (separate from E2): Mystral Lake for Crescent Grove, Plaguewood for Naxxramas, Cleft of Shadow for Ragefire Chasm, and the Gates for AQ40. These are not `exteriorOf` relationships and are not changed here.

## Validation

The effective registry test checks all 40 instances against the explicit 11 no-allocation dispositions, validates inverse edges and no containment implications, preserves the native identifier bindings, and verifies the new landmark has no identifiers, content keys or maps. Existing source material is the pinned client-derived G5 review in `docs/geo-audit-v4/`; public references supply additional geographic corroboration (some accessible only as search excerpts). No new raw DBC/WMO extraction or live client testing was performed. Seasonal and unclassified entities remain out of scope.
