# E4 — capital-city regional navigation contexts

Base: `42151afdea0a9fc568cefe6b4976a18946d86ead` (E3). The six mappings are the existing reviewed Compendium CITY_IN navigation convention, reconciled to the canonical city and zone identities and their scoped Spoken map bindings in the pinned Octo registry. This is not a new claim about exact physical boundaries, native map overlap or city ownership.

| City | Region | Continent | Existing legacy map projection |
|---|---|---|---|
| `darnassus` | `teldrassil` | `kalimdor` | 1457 → 1438 |
| `ironforge` | `dun_morogh` | `eastern_kingdoms` | 1455 → 1426 |
| `orgrimmar` | `durotar` | `kalimdor` | 1454 → 1411 |
| `stormwind_city` | `elwynn_forest` | `eastern_kingdoms` | 1453 → 1429 |
| `thunder_bluff` | `mulgore` | `kalimdor` | 1456 → 1412 |
| `undercity` | `tirisfal_glades` | `eastern_kingdoms` | 1458 → 1420 |

## Contract

- Six directional `cityRegion` relationships, no new entities and no physical parent/within changes.
- A city may have at most one reviewed regional navigation context; source kind city, target kind zone. Inverse `regionalCity` is derived by the registry, not stored independently.
- `GetCityRegions()` returns the read-only canonical mapping. `GetRelations(city,"cityRegion")` and `GetRelations(region,"regionalCity")` expose the same information.
- The Compendium's existing `CITY_IN` compatibility view is derived once at initialization from the ready registry's scoped `upstreamUiMap` content bindings. An ambiguous or absent content map is not guessed. When the registry is unavailable only, the original six legacy numeric entries remain as a compatibility fallback. The ready registry is authoritative even if it has no cityRegion rows.
- Existing Places and Stories presentation consumers continue using the same numeric compatibility view without separate runtime geographical decisions or changed category filing. No new native IDs, map ownership, discovery effects, or physical containment.
- The actual six city identities remain independently mapped to their existing continent parents. This change does not reparent city districts, alter overlap resolution, or infer geographic containment from the old tree. Instanced Gilneas City is not treated as a capital.

The new tests check forward/inverse relation coverage, scope, legacy projection parity, unchanged physical ancestry, empty registry behavior, duplicate and invalid relation rejection. The quest catalog workflow also runs for the feature branch. Exact city boundaries were not independently re-extracted from the client.
