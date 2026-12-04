# S3 — unified Stories geographical tree

Base: b634a927db38e0aeb0ca35467aad2be8f5f3b937 (S2). Replace the parallel zone, instance and Turtle area bucket/build/attach loops with one placement graph and one recursive renderer. All resolved placements reference the canonical entity description from S2. Different views of an entity are presentation placements, not separate geographical identities.

## Boundaries

- `NewGeography` is the temporary legacy filing adapter. It consumes S1/S2's projected assignments, ensures required enclosing locations, and resolves source filing into parent keys. It retains numeric UI keys, legacy source contexts, and old city/area grouping until S4. Unknown scoped references are kept without native guessing.
- `BuildGeography` consumes uniform placement records: key, entity description, label/rendering kind, parent key, direct quest IDs and display order. It creates and attaches all geographical nodes through one path. No source-specific collections in the renderer. Instance placements appear before direct quest leaves; city/area placements follow, preserving previous order. Canonical identity is not confused with a placement key, since an instance can have several source filing contexts.
- A direct quest is inserted once per placement; the existing unique-ID subtree counts and chain grouping remain. All malformed parent cycles/missing parents route affected placements to Other Lands rather than losing quests or recursing indefinitely.
- The existing two continent keys, Other Lands, nongeographical sections, labels, filtering, legacy map/dungeon/area fields and history remain compatible. No change to imported quest data, registry, storage, audio, quest pages, or UI state keys.
- S4 will replace the legacy placement policy with canonical navigation from entrances, exteriors, containment and cityRegion relationships. S5 removes compatibility metadata after consumer audit. S3 intentionally does not choose new filing contexts or consolidate distinct legacy placements.

## Validation

The existing full-corpus roster/category/chain tests remain. New tests compare every direct geographical placement against independently indexed projected membership, reject duplicate quest leaves, verify deterministic child order and exercise malformed cyclic source parents. Existing unavailable-registry and unknown-ID behavior remains covered. These tests do not verify quest objectives or live client rendering.
