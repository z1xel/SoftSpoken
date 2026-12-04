# S1 — canonical Stories location assignments

Base: e407dfccdc8bb932054cb210ef29348ab840e361 (E5). This stage does not change the geographical tree or generated quest records. The previous resolver mixed source lookup with legacy filing. The canonical assignment layer now resolves all three source fields through one scoped reference resolver. The existing tree and subtitles consume a compatibility projection of the same assignments.

## Assignment contract

`SSCQuestCatalog:GetLocationAssignments(questID)` returns a fresh ordered list. Each item contains:

- `locationID`, `status`: canonical catalogued place and resolution outcome (resolved, unknown, unavailable or another registry outcome). An unresolved place has no fabricated identity.
- `source`: field, namespace, scope, original value, locationID and status. The supported field mappings are zones → upstreamUiMap/spoken_classic; dungeon → instanceMap/vanilla_instance_catalog; turtleArea → areaTable/tortoise_snapshot.
- `contextLocationID`, `context`: optional reviewed source filing location, using the same reference format. This is not an independently verified quest objective, portal or physical containment relation.
- `provenance`: ordered source/context pairs. Deduplication is by canonical place plus filing context, or scoped source key if unresolved. Original repeated and aliased references are retained.

Source precedence is unchanged: nonempty zones (with optional dungeon), otherwise positive turtleArea; sort is not geography. The normalized model does not classify the place or derive navigation parents, and never consults native map APIs. Unknown references remain visible to the legacy projection. A registry that is not ready yields unavailable references rather than guessed IDs. No new database, persistent cache or changes to quest IDs, text, audio, chain grouping or journal storage.

## Compatibility and tests

`GetGeography`, `GeographyLabel` and `BuildTree` retain their existing behavior and category keys by projecting the normalized assignments. Existing source area metadata stays until the presentation refactor; the new canonical API is independent of legacy category kinds and numeric display IDs. The regression covers all 6,646 shipped quest records, original category rosters, discovered unknown quests, scope collisions, source/context provenance, duplicate and multi-zone assignments, registry unavailability and retry, and non-mutation. It also verifies the normalized assignment and legacy projection identify the same place. The next stages can use the normalized list directly for classification and hierarchy.

This is a structural normalization of the existing catalog, not a quest-by-quest audit of actual objectives, availability or physical geography. S2–S7 and E6 remain separate tasks.
