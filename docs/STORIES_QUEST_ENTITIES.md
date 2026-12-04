# Q1 — normalized quest entities

Base: 8479e0b9bb2a5d2fff4fbf183908eb87fbaaf0f6. S1–S7 were CI green at that base.

QuestEntities.lua is the UI-independent structural provider over the existing shipped corpus. It loads before SpeakerResolver and reads data lazily. No new generated database, persistent cache, second source of truth or voice-pack migration. The original numeric quest ID is the identity.

`SSCQuestEntities:Get(id)` returns a fresh entity with id, baseTitle, catalogue (scoped source references and original sortID), eligibility masks, previousID, optional chainLabel and noText. The base title is source text, not a translated title. Source references are catalogue memberships, not objective geography. `GetLocationAssignments(id)` resolves these references against the shared registry, preserving context and unresolved statuses. The registry remains authoritative for names and classification. `Each()` supports transient iteration, `SourceToken()` supplies opaque corpus identity for UI invalidation, and cheap title/existence queries avoid normalizing every entry during sorting. No source table is mutated.

QuestCatalog and QuestsTab no longer access the raw corpus directly. The chain index consumes normalized predecessor IDs, eligibility uses normalized masks, the tree consumes resolved category assignments, and source sort labels come from the provider. Catalog Entry returns the normalized structural entity. Tests load the provider before the catalog as in the manifest.

Q2 will normalize participant/speaker relationships and migrate SpeakerResolver's remaining raw accesses; Q3/Q4 handle stages and locale-aware content. Existing participant, dialogue and voice-pack resolution are deliberately untouched. The future independent database can replace the provider's source without changing its consumers.

The regression audits all 6,646 normalized records and every raw category reference, tests absence/replacement/recovery, chain label and source non-mutation, and preserves existing full-corpus/24-character navigation and global-chain tests.
