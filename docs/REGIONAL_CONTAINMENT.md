# E3 — regional and continental containment

Base: `61a9dd0d0f20297bbbd8131f6aed8f2ceb5c0066` (E2), review 2026-12-03. Scope: canonical physical geography in the effective Octo catalogue. This is not a quest-filing change or a review of live portal availability.

## Decisions

The original three Stories continent gaps (Blackrock Mountain, Caverns of Time exterior and Grim Reaches) are resolved in the physical containment graph. A further 13 previously reviewed cross-zone places receive explicit regional memberships. **16 existing entities, 32 new `within` edges, zero new identities, zero changes to primary parents or identifier/content bindings.** All existing geographical associations remain.

The source is the pinned Octo native reconciliation: [reviewed identity policy](../tools/locations/octo_policy.py) CROSS_ZONE groups, [native area reconciliation](geo-audit-v4/area-reconciliation.csv), the pre-existing reviewed region associations in Locations/Data.lua, and [G5.8 coverage](geo-audit-v4/G5.8-wmo-coverage.csv). AreaTable aliases and legacy map-region keys corroborate the previously reviewed geographical contexts. We explicitly select only the following physical regional memberships; no global inference from association or map coverage. These are area-level memberships, including places spanning multiple regions, not exact polygon boundaries. In particular, the legacy Lordamere Lake filing differs between stages; the existing reviewed Alterac Mountains/Silverpine associations are used, not the legacy Hillsbrad key. Native boundary geometry was not re-extracted.

| Entity | Reviewed containment contexts | Pinned native AreaTable group |
|---|---|---|
| `blackrock_mountain` | `burning_steppes`, `searing_gorge` | 25, 254, 1445 |
| `bulwark` | `tirisfal_glades`, `western_plaguelands` | 152, 813 |
| `caverns_of_time.exterior` | `tanaris` | 1941, 2300 |
| `darrowmere_lake` | `eastern_plaguelands`, `western_plaguelands` | 2297, 2299 |
| `dun_algaz` | `loch_modan`, `wetlands` | 269, 836, 837 |
| `great_lift` | `barrens`, `thousand_needles` | 485, 1718 |
| `grim_reaches` | `eastern_kingdoms` | 5016, 5602 |
| `lordamere_lake` | `alterac_mountains`, `silverpine_forest` | 170, 1338, 1339 |
| `north_gate_pass` | `dun_morogh`, `loch_modan` | 807, 838 |
| `silverpine_forest.greymane_wall` | `gilneas`, `silverpine_forest` | 230, 5203 |
| `south_gate_pass` | `dun_morogh`, `loch_modan` | 805, 839 |
| `southfury_river` | `ashenvale`, `azshara`, `barrens`, `durotar` | 377, 814, 815, 878, 879 |
| `talondeep_path` | `ashenvale`, `stonetalon_mountains` | 1276, 1277 |
| `thandol_span` | `arathi_highlands`, `wetlands` | 330, 880, 881 |
| `thondroril_river` | `eastern_plaguelands`, `western_plaguelands` | 2619, 2620 |
| `thoradins_wall` | `arathi_highlands`, `hillsbrad_foothills` | 293, 1057, 1857 |

Grim Reaches is a zone in Eastern Kingdoms; G5 retired the earlier Highlands identity. Its existing Grim Batol Memorial child inherits continent membership. Do not attach Grim Reaches to Wetlands or assign the retired Highlands as its parent. The Caverns of Time outdoor landmark belongs to Tanaris; the instance itself remains distinct. Blackrock Mountain belongs to both Searing Gorge and Burning Steppes, with no exclusive regional parent. Present-day Thoradin's Wall remains separate from its historical Old Hillsbrad counterpart.

## API and semantics

- `GetParent` and `GetAncestors` retain their primary-navigation meaning and unchanged results.
- `GetContainingLocations` returns the sorted, deduplicated transitive closure of primary parent and explicit within edges; excludes self.
- `GetContinents` returns all physical containing continents (or self for a continent). An unknown result is empty. The query does not use entranceIn, exteriorOf, associatedWith, map artwork, or implicit numerical ID equivalence.
- `IsWithin` already follows both containment paths; the newly reviewed memberships become visible to existing context queries. No automatic discovery inheritance or new content bindings are introduced.
- Instance access regions may be derived separately from E1 entrance targets. An instanced map is not physically placed inside an outdoor zone by this change.

## Holds and non-goals

- Named seas are intentionally not assigned to a single adjacent continent or every coastal zone. Association is retained for Great Sea, Forbidding Sea, Veiled Sea and South Seas.
- No new containment for other ambiguous root entities (including historical scenarios, transport maps, unclassified locations or instance interiors). Existing G5 holds for copied terrain and shared geometry remain intact.
- The six city presentation parents remain priority 4. Entity classifications and seasonal availability remain priorities 5 and 6.
- Stories still uses its existing presentation metadata and has not been migrated to the new closure API. No quest categories changed.
- The review is based on checked-in native-derived decisions and evidence summaries, not fresh client measurements. Additional boundary claims require native evidence.

## Regression coverage

The new effective registry test checks each reviewed direct relation, both-region membership, continent closure through descendants, preservation of primary parents and old associations, historical separation, absence of implicit instance/sea containment, deterministic ordering and unknown handling.
