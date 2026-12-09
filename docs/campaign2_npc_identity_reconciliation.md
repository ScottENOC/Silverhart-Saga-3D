# Campaign 2 NPC identity and alias reconciliation — step 1

## Purpose

Resolve the mismatch between the legacy named-NPC roster and supplemental campaign profiles before creating authoritative household membership or NPC residence data. This is a source/data audit only. It does not rename runtime IDs, merge CharacterState records, or assign homes.

## Inputs inspected on `dev` at merge commit `9e8fb41cfaba8bfb1267e7b26fd5411e61d99f34`

- `data/characters/legacy_named_npcs.json`: 98 records.
- `data/characters/campaign2_named_npc_profiles.json`: 62 records.
- `data/characters/hollowmere_npcs.json`: opening cast; intentionally not added to either roster count.
- `data/campaign/campaign2_named_npc_placements.json`: scene placements, not identity proof or residence assignments.
- `data/world/campaign2_settlement_layouts.json`: settlement placement/building data, not a canonical identity register.

The supplemental profile file's description says its records are outside a 120-person baseline. That statement is not supported by the current 98-record extracted legacy list and must not be treated as a reconciled population total.

## Name-match results

A conservative comparison normalised display names by case and punctuation only:

- 33 supplemental records have a display name also present in the legacy roster.
- 29 supplemental records have no exact display-name match in the legacy roster.
- These are record-level matches, not a count of unique people. The supplemental list itself contains duplicate display names, and the legacy list contains multiple distinct people with the same role-name.

**Do not deduplicate on display name alone.** For example, the legacy roster contains two Corvin Ashe records with different race/gender identity IDs. It also contains male and female Hall Guard entries; a role label is not a personal identity.

## Candidate stable-ID aliases with supporting source labels

These pairs have a single matching named person in the legacy roster and a source/profile label that identifies the same person. They are candidates for explicit alias metadata; they are not permission to rewrite IDs used by runtime systems.

| Supplemental profile ID | Legacy roster ID | Display name | Evidence |
|---|---|---|---|
| `hendra_wells` | `hendra_wells_human_female` | Hendra Wells | Supplemental source label `campaign2BackgroundPatrons`; legacy record has same name. |
| `tam_wells` | `tam_wells_human_male` | Tam Wells | Supplemental source label `campaign2Tam`; legacy record has same name. |
| `healer_sylwen` | `healer_sylwen_elf_female` | Healer Sylwen | Supplemental source label `campaign2ElfHealer`; legacy record has same name. |
| `renn_ashby` | `renn_ashby_human_female` | Renn Ashby | Supplemental source label `campaign2GuildInvestigator`; legacy record has same name. |
| `dwarf_king` | `king_balrik_deepholm_dwarf_male` | King Balrik Deepholm | Supplemental source label `campaign2DwarfKing`; legacy record has same name. |
| `deepholds_trader` | `ingra_silvertongue_dwarf_female` | Ingra Silvertongue | Supplemental source label `campaign2DwarfTrader`; legacy record has same name. |
| `deepholds_runesmith` | `thrain_emberhand_dwarf_male` | Thrain Emberhand | Supplemental source label `campaign2DwarfRunesmith`; legacy record has same name. |
| `deepholds_foreman` | `foreman_dornik_coalbeard_dwarf_male` | Foreman Dornik Coalbeard | Supplemental source label `campaign2DwarfForeman`; legacy record has same name. |
| `northwatch_commander` | `commander_ysolde_hart_human_female` | Commander Ysolde Hart | Supplemental source label `campaign2NorthwatchCommander`; legacy record has same name. |
| `elder_nessa_wren` | `elder_nessa_wren_elf_female` | Elder Nessa Wren | Supplemental source label `campaign2DruidElder`; legacy record has same name. |
| `sylvan_bowmaster` | `bowmaster_ellandrie_elf_female` | Bowmaster Ellandrie | Supplemental source explicitly records the legacy key `bowmaster_ellandrie_elf_female`. |
| `queen_seraphine_corrin` | `queen_seraphine_corrin_human_female` | Queen Seraphine Corrin | Supplemental source label `campaign2SilverhartQueen`; legacy record has same name. |

The supplemental IDs `the_bone_trader_human_male` and `bone_trader` both name The Bone Trader and both cite `campaign2BoneTrader`. The legacy roster has `the_bone_trader_human_male`. Treat `bone_trader` as a likely alias of that legacy identity, but trace every runtime reference before adding it to an alias registry; do not create a second person or discard the old key.

## Ambiguous role-name records — no alias assigned

- Supplemental `hall_guard_01` and `hall_guard_02` both display as “Hall Guard”.
- The legacy roster has `hall_guard_dwarf_male` and `hall_guard_dwarf_female`.
- The source arrays identify two guard records, but name-only matching cannot establish which supplemental record corresponds to which legacy race/gender record. Keep all four IDs distinct until source record order and profile attributes are verified. Do not use “Hall Guard” as a canonical person name.

The same rule applies to any generic role label, including “Tavern Patron” or “Guild Assassin”, if future source extracts reveal multiple distinct people with that label.

## Supplemental profiles without a legacy display-name match

These 29 records must remain separate from the legacy roster until their identity and runtime status are checked. A missing name match does not mean they are invalid or should be dropped.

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

## Next verification before runtime alias data

1. Search all current runtime, save, quest, placement and asset references for each candidate supplemental and legacy ID.
2. Check source-builder record order and race/gender fields for the two Hall Guards; do not infer correspondence from array position unless the source data makes that mapping stable.
3. Verify the two Bone Trader IDs are alternate keys for one source actor in all relevant call sites.
4. Only then add explicit aliases to a data-driven identity registry, with tests proving alias resolution returns one canonical CharacterState and never merges distinct people.
5. Keep residence/household assignment as a separate later step. Identity equivalence does not prove kinship, co-residence or home location.

## Acceptance criteria

- Every alias has source-backed evidence and a canonical target ID.
- Ambiguous role names remain unresolved rather than being merged.
- Distinct same-name people remain distinct.
- Every alias is tested against actual runtime references and save/load compatibility.
- No household or family relationship is inferred from an identity alias.
