# S5 — remove obsolete Stories geography dependencies

Base: 1f29c65e0f3c7388fece60c1465aada0df1fa5d9 (S4). S4 passed all four triggered CI workflows.

- One canonical assignment resolver, navigation policy and renderer, including registry-unavailable mode. Removed the numeric projection, legacy tree builder, private name/classification fallbacks and old source-to-display crosswalks. The two continent keys now use canonical IDs and the Stories UI opens them by default.
- TurtleAreaMeta is no longer loaded or shipped in the addon. The original source metadata is preserved unchanged in [archive/TurtleAreaMeta.lua](archive/TurtleAreaMeta.lua) for historical filing provenance and offline review. Raw quest fields remain unchanged. The old table's parent hints are not part of the raw quest record; no longer attach them as canonical runtime assignment context. Explicit zone context on upstream dungeon quest records remains in the assignment provenance.
- Subtitles now show the canonical catalogued location (e.g. Molten Core rather than its inherited filing zone); unresolved references are labeled explicitly. These are catalogued locations, not verified objectives.
- If the registry is unavailable, retain every quest in scoped held groups under Other Lands, rather than maintaining a second geographic catalog or guessing entity kinds. No history lost. The registry is loaded before Stories in normal startup.
- Shared MapNames/DungeonNames/Compendium compatibility tables are retained, not deleted from shared Core. Places still consumes CITY_IN. QuestState's existing MapName compatibility method remains available; QuestCatalog no longer calls it or any shared legacy name helpers.
- Removed unused legacySeasonal tree flag; it was a source filing hint, not actual availability. Winter Veil Vale remains a zone in Other Lands. E6 is still outstanding; the archived table preserves the historic seasonal hint.

No changes to quest IDs, chain grouping, dialogue, audio, registry data or storage. Tests now compare independent raw-source memberships in both resolved and unavailable mode, verify canonical roots and navigation, ensure the tree works without legacy globals, preserve all source scopes/unknown history, and test multi-context instance deduplication. The release gate counts actual distinct quest-area references rather than requiring the old table.

The offline inventory generator continues to read the archived table, preserving historical reference counts and seed-audit inputs. The location-generation workflow tracks the archived path and includes it in its audit artifact.
