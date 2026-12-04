# S2 — entity-driven Stories classification

Base: a31d4cc64890af0f5b89231750a062a3945a311e (S1). The shared registry is now the sole source of resolved entity names, kinds, dungeon/raid distinctions, PvP badges and physical continent ancestry. No registry data or generated quest records change.

## Canonical assignment description

S1 assignments now expose `location` and optional `contextLocation`, each a description of a resolved entity:

- `id`, localized `name`, `kind`
- `instanceType` only for dungeon or raid
- `iconType="pvp"` only for arena or battleground
- `continents`: all physical containing continents from GetContinents, independent of entrances or source filing.

Unresolved references have no description. Ready registry classifications never fall back to old raid/PvP lists or Turtle instanceType. The old lists remain only for registry-unavailable compatibility; source labels may still display unresolved entries. Name and instance fallback calls are lazy. Descriptions are cached only for a single tree build; public calls return fresh data.

## Presentation boundary

The existing zone/area/instance category keys and grouping stay intact. Their data nodes expose `entityKind` separately from the legacy rendering kind. The old instanceType="seasonal" is no longer emitted for Winter Veil Vale; its existing event filing hint is retained as `legacySeasonal` until E6. No event date or availability inference.

Continent selection uses the complete physical containment closure and only projects a unique continent to an upstream map ID. Existing source continent hints may still supply the legacy tree's filing when physical ancestry is missing. This is not a canonical geographic assertion. Entrance and city navigation rules, numeric category IDs, source context, subtitles and source filing remain compatibility concerns until S3–S5. In particular, Molten Core's physical continent list is empty even though its legacy quest filing context has a continent.

## Validation

Full shipped roster, category memberships, original chain keys, unknown history and scoped provenance remain covered by the S1 regression. New checks compare every assignment and resolved tree node with the registry, poison redundant legacy name/instance lookups to ensure they are not used for resolved locations, verify Winter Veil Vale's kind versus event filing, and test the lack of physical containment for Molten Core. The existing registry-unavailable PvP regression remains unchanged.

No persistence, audio, quest text, completion or source-data changes. No S3 tree rebuild, S4 entrance-based filing or E6 availability implementation in this commit.
