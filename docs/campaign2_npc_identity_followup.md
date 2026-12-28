# Campaign 2 NPC identity audit — follow-up findings

## Scope

Follow-up to the initial identity/source audit, checked against `dev` after Bone Trader reconciliation PR #872 merged. This pass distinguishes live runtime identities from legacy roster records, dialogue compatibility strings, and NPCs not yet implemented. It does not infer aliases from display names alone.

## Confirmed decisions

| Character | Active runtime ID | Legacy/source ID | Finding |
|---|---|---|---|
| The Bone Trader | `bone_trader` | `the_bone_trader_human_male` | Reconciled by PR #872. The legacy ID resolves to the canonical identity; placements and save restoration were updated there. |
| Ingra Silvertongue | `deepholds_trader` | `ingra_silvertongue_dwarf_female` | Kragmoor placement and dialogue use `deepholds_trader`. Keep it as the active ID. |
| Thrain Emberhand | `deepholds_runesmith` | `thrain_emberhand_dwarf_male` | Kragmoor placement and quest service use `deepholds_runesmith`; older string is accepted by quest dialogue. Keep active ID. |
| Foreman Dornik Coalbeard | `deepholds_foreman` | `foreman_dornik_coalbeard_dwarf_male` | Kragmoor placement and quest service use `deepholds_foreman`; name-derived strings are compatibility checks. Keep active ID. |
| Commander Ysolde Hart | `northwatch_commander` | `commander_ysolde_hart_human_female` | Settlement placement, registry test and live dialogue route use `northwatch_commander`. Keep active ID. |
| Elder Nessa Wren | `elder_nessa_wren` | `elder_nessa_wren_elf_female` | Grove layout, supplemental profile and actor-registry sync use only `elder_nessa_wren`. Legacy record remains source material, not a live actor. |
| Bowmaster Ellandrie | `sylvan_bowmaster` | `bowmaster_ellandrie_elf_female` | Registry test and teaching quest use `sylvan_bowmaster`; keep it as active ID. World-stream placement still needs a complete source trace before any migration. |

## Nessa cleanup

The `NESSA_IDS` constant in `scripts/simulation/druid_grove_quest_content.gd` listed both the legacy roster key and the active ID, but had no call sites. It did not implement alias resolution or compatibility. This follow-up removes that dead constant.

Evidence checked on `dev`:

- `data/world/emberwood_grove_layout.json` places `elder_nessa_wren` at the authored grove position.
- `data/characters/campaign2_named_npc_profiles.json` defines `elder_nessa_wren`, including her druid profile and dialogue ID.
- `scripts/world/hollow_tankard.gd::_sync_druid_grove_actor_registry()` synchronises `elder_nessa_wren` and does not enumerate the legacy ID.
- `data/characters/legacy_named_npcs.json` retains `elder_nessa_wren_elf_female` with a detailed appearance profile. Keep this record as source/reference data; it is not evidence of a second runtime actor.

## Sylwen status: not yet a migration candidate

The supplemental profile inventory contains an actual character definition for `healer_sylwen` (elf, female, druid; dialogue ID `elf_healer`), while the legacy roster contains `healer_sylwen_elf_female`. However, I found no placement for either key, no `elf_healer` route in `hollow_tankard.gd`, no Sylwen mapping in `persistent_character_dialogue_content.gd`, and no dedicated Sylwen dialogue implementation. The existing `elf_archivist_dialogue_content.gd` is a separate NPC and does not handle Sylwen.

Decision: Sylwen has authored profile data but is not currently wired as a spawned, interactable NPC. Classify this as an implementation/content gap, not a duplicate live actor. Do not create an alias or collapse IDs until a real spawn/dialogue call site exists.

## Policy change: old saves are not a compatibility constraint

The project owner has explicitly authorised breaking old saves for this identity work. Therefore future canonicalisation does not need to preserve legacy save IDs or build a save-version migration solely for backward compatibility.

That does not justify blind global renaming. Before changing a live ID, enumerate and update all current references together: definition/profile, placement manifests and world streams, actor metadata/cache, quest/dialogue routing, relationship keys, simulation registration and current save snapshot code. Add tests that assert one canonical CharacterState and no duplicate actor. Retain legacy roster records where they carry source/appearance information, unless there is a separate reason to delete them.

## Remaining work

1. Trace the world-stream placement source for `sylvan_bowmaster` and confirm it is the only active Ellandrie actor.
2. Continue the unmatched and matched profile audit, prioritising NPCs with live placements and quest/dialogue references.
3. For any genuine duplicate runtime identity, select one canonical ID and update all current references in one change. Old-save compatibility is explicitly out of scope.
4. Separately audit missing NPC implementations such as Sylwen; do not mistake an unimplemented source profile for a duplicate live actor.

## Validation note

This follow-up includes a one-line dead-constant removal. The change still needs the repository's relevant GDScript and campaign validation workflows; this document does not claim those checks have run.
