# Campaign 2 NPC identity and alias reconciliation — source/runtime trace

## Purpose

Resolve the mismatch between the legacy named-NPC roster and supplemental campaign profiles before creating authoritative household membership or NPC residence data. This is a source/data audit. It does not rename runtime IDs, merge CharacterState records, or assign homes.

## Inputs and counts

- `data/characters/legacy_named_npcs.json`: 98 records.
- `data/characters/campaign2_named_npc_profiles.json`: 62 records.
- `data/characters/hollowmere_npcs.json`: opening cast; excluded from those counts.
- `data/campaign/campaign2_named_npc_placements.json`: campaign-owned floor placements.
- `data/world/campaign2_settlement_layouts.json`: settlement NPC placements and legacy character fallback data.

A punctuation/case-normalised display-name comparison gives 33 supplemental records with a display name also present in the legacy roster and 29 without an exact legacy display-name match. These are record-level counts, not unique-person counts. Duplicate display names exist in both sources.

The supplemental file's claim that it is outside a 120-person baseline is not supported by the 98-record legacy list and must not be treated as a reconciled population total.

## Important runtime finding: these lists are not an alias registry

The earlier inventory identified plausible name matches and described them as candidate aliases. Tracing the runtime loader shows that this interpretation is unsafe:

- `Campaign2CharacterDefinitionRegistry` currently loads `data/world/campaign2_settlement_layouts.json` as its legacy character source when `data/characters/campaign2_characters.json` is absent. That catalogue file is not present on current `dev`.
- It then loads `data/characters/campaign2_named_npc_profiles.json`.
- Supplemental records merge into a pre-existing definition only when their **IDs are exactly equal**. A different ID is registered as a separate key; the loader does not resolve aliases.
- `data/characters/legacy_named_npcs.json` is not read by this runtime registry.

Therefore a matching display name or a likely source-identity match does not currently mean two IDs resolve to one CharacterState. Do not add alias metadata or merge records until the intended canonical-ID contract and all callers are deliberately migrated.

## Verified runtime references

### Kragmoor

`data/world/campaign2_multistory_locations.json` places these supplemental IDs:

- `dwarf_king` — King Balrik Deepholm.
- `hall_guard_01` — dwarf male.
- `hall_guard_02` — dwarf female.
- `deepholds_trader` — Ingra Silvertongue.
- `deepholds_runesmith` — Thrain Emberhand.
- `deepholds_foreman` — Foreman Dornik Coalbeard.

The registry test explicitly checks that `dwarf_king` resolves as a dwarf and `hall_guard_02` remains female. The quest service recognises both `dwarf_king` and the legacy-style Balrik key/name forms; it also recognises the foreman's supplemental ID and name-derived forms. This is explicit call-site compatibility, not proof that the registry has unified the records.

Do not map the Hall Guards by display name. The supplemental source attributes do establish the two records' genders (male/female), but their runtime IDs are already used by the floor placement manifest and should remain stable unless a full migration is implemented.

### Northwatch and Silverhart Palace

- `northwatch_commander` is present in the settlement layout and is checked by the registry test for its authored position, character profile, equipment and dialogue route.
- `queen_seraphine_corrin` appears in both settlement layout and multi-story palace placement data. The registry test checks the palace floor, dialogue ID and authored hex.

These are live IDs, not merely roster candidates.

### Bone Trader

The supplemental profile file contains both `bone_trader` and `the_bone_trader_human_male`, both named The Bone Trader and both carrying the `bone_trader` dialogue route. The multi-story barrow placement uses `bone_trader`; the registry test separately checks that both profile keys resolve and checks the legacy-key dialogue mapping.

This is the clearest duplicate-identity candidate, but it is not safe to collapse now: the current runtime registry exposes both keys independently, and at least one world placement uses the shorter key. A future migration must preserve save compatibility and redirect every placement, dialogue and interaction caller before removing either key.

### Quest-spawned profiles

The registry test checks that `hendra_wells`, `tam_wells` and `renn_ashby` resolve from supplemental profiles without world positions. This confirms that they are character-owned quest profiles, not missing settlement placements. Their same-name entries in the legacy roster are not automatically aliases because the loader does not match by name.

### Bowmaster Ellandrie

The supplemental profile `sylvan_bowmaster` explicitly documents the source legacy key `bowmaster_ellandrie_elf_female`. The registry test checks the supplemental key and its live dialogue ID, equipment, faction and appearance. This is source evidence for a relationship between the keys, but current registry lookup still treats the supplemental ID as its own key.

## Candidate identity relationships — not runtime aliases

These source pairs are useful migration evidence only. They must not be treated as aliases until callers, saves and actor state are migrated:

| Supplemental ID | Legacy roster ID | Display name |
|---|---|---|
| `hendra_wells` | `hendra_wells_human_female` | Hendra Wells |
| `tam_wells` | `tam_wells_human_male` | Tam Wells |
| `healer_sylwen` | `healer_sylwen_elf_female` | Healer Sylwen |
| `renn_ashby` | `renn_ashby_human_female` | Renn Ashby |
| `dwarf_king` | `king_balrik_deepholm_dwarf_male` | King Balrik Deepholm |
| `deepholds_trader` | `ingra_silvertongue_dwarf_female` | Ingra Silvertongue |
| `deepholds_runesmith` | `thrain_emberhand_dwarf_male` | Thrain Emberhand |
| `deepholds_foreman` | `foreman_dornik_coalbeard_dwarf_male` | Foreman Dornik Coalbeard |
| `northwatch_commander` | `commander_ysolde_hart_human_female` | Commander Ysolde Hart |
| `elder_nessa_wren` | `elder_nessa_wren_elf_female` | Elder Nessa Wren |
| `sylvan_bowmaster` | `bowmaster_ellandrie_elf_female` | Bowmaster Ellandrie |
| `queen_seraphine_corrin` | `queen_seraphine_corrin_human_female` | Queen Seraphine Corrin |

The two Hall Guard supplemental IDs are not in this table because they are role-labelled distinct actors, not a safe same-person match. Likewise, the two Bone Trader keys require a separate explicit migration decision.

## Unmatched supplemental profiles

The 29 supplemental records without exact legacy display-name matches remain valid source content pending identity/runtime review; a missing roster match is not grounds to drop them.

### Millbrook
- Edda Crowl (`millbrook_edda_crowl`)
- Bran Tallow (`millbrook_bran_tallow`)
- Brother Cale (`millbrook_brother_cale`)
- Marda Pell (`millbrook_marda_pell`)
- Iven Noll (`millbrook_iven_noll`)
- Rilla Noll (`millbrook_rilla_noll`)
- Tom Ewer (`millbrook_tom_ewer`)
- Mae Ewer (`millbrook_mae_ewer`)
- Elsin Ward (`millbrook_elsin_ward`)
- Pate Durn (`millbrook_pate_durn`)
- Sella Durn (`millbrook_sella_durn`)
- Nim Orrel (`millbrook_nim_orrel`)

### Emberlode
- Mara Quill (`emberlode_mara_quill`)
- Hobb Fen (`emberlode_hobb_fen`)
- Dorrin Slate (`emberlode_dorrin_slate`)
- Tansy Pike (`emberlode_tansy_pike`)
- Sister Anwen (`emberlode_sister_anwen`)
- Jory Kest (`emberlode_jory_kest`)
- Elka Marrow (`emberlode_elka_marrow`)
- Perrin Doss (`emberlode_perrin_doss`)
- Nessa Vane (`emberlode_nessa_vane`)
- Cal Wren (`emberlode_cal_wren`)

### Other source content
- Preceptor Garran Vey (`preceptor_garran_vey`)
- Queen Aelwen Sil'thandriel (`queen_aelwen_silthandriel`)
- Inquisitor Halden Voss (`inquisitor_halden_voss`)
- Witch Hunter Perren (`witch_hunter_perren`)
- Witch Hunter Oswin (`witch_hunter_oswin`)
- Crown Archivist Merra Vale (`crown_archivist_merra_vale`)
- Elspeth Vane (`elspeth_vane`)

## Next implementation sequence

1. Establish the canonical identity contract for `CharacterState`, streamed actors and save records. Decide whether aliases are lookup-only or whether all world/quest/save references must be migrated to one canonical ID.
2. Build a complete reference ledger for every proposed pair across placements, dialogue, quests, assets, relationship state and saves. The source/runtime trace above is a focused first pass, not proof that every call site has been enumerated.
3. If a migration is approved, implement explicit alias resolution at a single registry boundary, with collision validation and tests proving both IDs resolve to one identity while distinct same-name characters remain separate.
4. Add save/load compatibility coverage before changing any persisted IDs.
5. Only after identity reconciliation, audit residences and household/family relationships independently. An identity alias does not prove kinship, co-residence or home location.

## Acceptance criteria

- Every canonical identity decision has source-backed evidence.
- Existing placement, dialogue and quest IDs remain functional during migration.
- Distinct same-name people and role-labelled guards remain distinct.
- Alias resolution cannot create duplicate CharacterState instances.
- Save/load round-trips preserve identity.
- No family, household or residence assignment is inferred from display-name matches.


## Persistence and spawn contract discovered during follow-up

The identity key is more deeply embedded than the profile registry alone:

- `WorldSimulation.register_character()` stores each state in `characters[state.id]` and rejects duplicate IDs. Party membership also stores those IDs.
- `CampaignCharacterSpawner.spawn_character()` uses the supplied ID for the actor cache, creates `CharacterState` with that ID, registers it, and stores the same ID in actor metadata.
- Character save diffs are keyed by `CharacterState.id`. The snapshot builder persists character diffs, party IDs and dynamic campaign-character records.
- The snapshot restorer recreates full records using their saved IDs, restores delta records against the exact same ID, and restores party membership from saved ID strings. Persistent relationship and companion runtime stores are also part of the save snapshot.

This means a lookup-only alias is not enough to make two actor IDs one identity. If two aliases are spawned, the simulation can hold two CharacterState records; if an ID is renamed without migration, old save diffs or party IDs may no longer resolve. Any future alias implementation must normalise IDs **before** actor-cache lookup and state creation, and must include an explicit save-version migration (or a proven backward-compatible resolver) for character diffs, dynamic records, party membership, relationship state and actor appearance. Do not change persisted IDs in this documentation-only step.

## Follow-up reference ledger: verified call-site detail

The focused source pass now includes the live loader and quest compatibility paths. It narrows several of the earlier candidate relationships:

| ID(s) | Verified runtime use | Decision |
|---|---|---|
| `hendra_wells`, `tam_wells`, `renn_ashby` | Registry tests explicitly load these supplemental definitions as quest profiles without settlement positions. | Keep these as active supplemental IDs. Do not rewrite them to the legacy roster keys merely because names match. |
| `dwarf_king` | Used by the Kragmoor multi-story placement. `DeepholdsQuestContent.dialogue_for_npc()` explicitly accepts `dwarf_king` and legacy-style Balrik key/name variants. | The supplemental ID is active. Quest compatibility is a hand-written dialogue condition, not registry aliasing. |
| `deepholds_foreman`, `deepholds_runesmith` | Used by the Kragmoor multi-story placement. The quest content directly names both supplemental IDs; it also accepts the foreman's name-derived variants. | Keep the supplemental IDs active. |
| `hall_guard_01`, `hall_guard_02` | Used by Kragmoor placement; registry tests preserve the female identity of `hall_guard_02`. Profiles distinguish male and female guards. | Preserve as two distinct actors. They are role labels, not a same-person alias pair. |
| `northwatch_commander` | Appears in settlement layout; registry tests check its authored position, equipment/profile and dialogue route. | Active world identity; don't collapse into roster key. |
| `queen_seraphine_corrin` | Appears in settlement layout and palace multi-story placement; registry test checks floor, dialogue ID and authored hex. | Active world identity; don't collapse into roster key. |
| `sylvan_bowmaster` | Supplemental source explicitly records legacy key `bowmaster_ellandrie_elf_female`; registry test checks the supplemental ID's dialogue, equipment, faction and appearance. | Strong source-level identity relationship, but supplemental key remains active. A migration must update its live dialogue and placement callers. |
| `bone_trader`, `the_bone_trader_human_male` | Both profiles are loaded as separate registry keys. Both share the same display name/dialogue route. The barrow placement uses `bone_trader`; the registry test checks both IDs and the legacy-key dialogue route. | Confirmed duplicate runtime identity candidate. Neither key is currently obsolete; choose a canonical key only as part of a caller + save migration. |

### Scope correction

The multi-story placement evidence is in `data/world/campaign2_multistory_locations.json`, not solely in `data/campaign/campaign2_named_npc_placements.json`. The latter registry is a separate location/floor actor-placement source. The two placement systems must both be included in the final ledger.

The current loader checks for `data/characters/campaign2_characters.json`, but that catalogue is absent from the current `dev` tree. It therefore falls back to settlement-layout NPC records, then merges supplemental profiles by exact ID. The 98-record `legacy_named_npcs.json` file remains an audit/source inventory and is not loaded by this registry.

### What is not yet proven

This pass is not an exhaustive repository-wide string scan. It confirms the runtime references listed above and the relevant registry/quest contracts, but it does not establish that every proposed pair is unused in every asset manifest, interaction table, event payload, or save fixture. The remaining candidate pairs (Sylwen, Ingra, Thrain, Dornik, Ysolde and Nessa Wren) must stay as source-level candidates until those references are enumerated. In particular, matching name/race/gender is evidence of identity but not sufficient proof that either runtime key can be retired.

## Test-backed constraints from the identity registry suite

The existing `tests/test_campaign2_character_definition_registry.gd` adds further acceptance constraints:

- Hendra, Tam and Renn must resolve without world positions; Renn's Ironbond faction, dialogue route and authored appearance are asserted.
- Commander Ysolde's Northwatch placement is asserted at axial `(268, -22)`, alongside her dialogue ID, class, equipment and appearance.
- Bowmaster Ellandrie is explicitly asserted under `sylvan_bowmaster`, including the live dialogue ID, elven faction, bow equipment and appearance. The separate teaching quest module uses `sylvan_bowmaster` as its NPC key.
- The legacy Bone Trader profile key `the_bone_trader_human_male` is asserted with dialogue route `bone_trader`; the shorter `bone_trader` key is also asserted as a separately resolvable profile. The barrow placement uses the shorter key.
- Queen Seraphine is asserted under `queen_seraphine_corrin`, including the `silverhart_queen` dialogue route, faction and authored fighter/equipment profile.
- The test asserts the female identity of `hall_guard_02`, independently of the shared “Hall Guard” display label.

These tests are valuable regression contracts, but they currently assert separate lookups for the Bone Trader IDs rather than proving a single canonical CharacterState. A future migration must intentionally replace or extend those assertions; simply changing the registry's lookup behaviour would silently invalidate the existing contract.
