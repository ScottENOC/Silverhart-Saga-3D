# Campaign quest and mechanic reconciliation

**Audit snapshot:** `ScottENOC/Silverhart-Saga-3D` `dev` at `9eb2bdd0ca07a07d40512220a7665f572c57ac88` (2026-12-08), immediately after PR #794.  
**Source snapshot:** `ScottENOC/Hex-crpg` `main` at `4de96f16889d43cae91e03832c8eb1c1b4b00e42`.  
**Scope:** source quest IDs, campaign content/logic, and the world mechanics needed to make those quests playable. This is a reconciliation, not a claim of end-to-end parity.

## Executive result

- The pinned source inventory contains **72 quest IDs**: 49 Campaign 2 quest IDs, nine companion-chain chapters, eleven named character-arc quests, and three Seraphine governance quests.
- **71 of 72 source IDs have a target-side representation** in `dev` at this snapshot. This is an ID/content-presence result only; it does not prove every source branch, reward, persistence rule, encounter or world interaction is complete.
- The one source quest with no corresponding target quest implementation is **`orc_stronghold_trust` — Prove Your Strength**. The source offers it through Warlord Grukk Ironhide and resolves it by killing the troll east of Skarnak's Hold, then grants the source rewards and standing. The target tree has no matching quest content or troll-encounter adapter.
- The target has eight separate target-only quest IDs. They should remain distinct unless a source-level equivalence is demonstrated.
- The most important non-stealth mechanics gaps are the Druid Grove/unicorn world behaviour, the greenskin assault side of Northwatch, and Runesmith crafting/commissions. The current PR from this audit starts the Runesmith crafting slice.

## Source quest roster (72)

### Campaign 2 quest IDs (49)

`a_stone_for_nella`, `aldenreach_message`, `baron_tribute`, `border_war`, `buried_road`, `corvane_watch`, `crimson_court`, `deepholds_infestation`, `deepholds_letter`, `disciple_exposed`, `druid_grove`, `dwarven_toll`, `elder_locket`, `elven_gift`, `eyes_on_border`, `farm_wolves`, `goblin_mine_raid`, `goblin_spy_for_humans`, `goblin_threat`, `greenskin_spy`, `guild_big_score`, `guild_blood_price`, `guild_favor`, `guild_initiation`, `guild_sunken_cache`, `hidden_bodies`, `ironbond_missing_courier`, `ironbond_pitch`, `kragmoor_runesmith_teach`, `kragmoor_runesmith_trust`, `millbrook_dragon`, `missing_child`, `necromancer_hunt`, `necromancer_lichdom`, `orc_stronghold_trust`, `ore_road_reopened`, `oskars_wager`, `reddale_cut`, `reddale_missing_watch`, `silver_accord`, `silverleaf_tonic`, `spy_on_baron`, `spy_on_guild`, `stolen_delivery`, `sylvan_bowmaster_teach`, `tavern_brawl`, `toll_ogre`, `unicorn_tracking`, `wizard_vendetta`.

### Companion-chain chapters (9)

`alden_missing_sixth`, `alden_rule_for_living`, `aldric_weight_of_command`, `fenn_fire_in_understory`, `fenn_groves_answer`, `mirabel_borrowed_voice`, `mirabel_place_for_dangerous_books`, `reyna_rangers_writ`, `reyna_shared_watch`.

### Named character-arc quests (11)

`alden_uncounted`, `aldric_broken_vigil`, `aldric_measure_of_oath`, `fenn_living_boundary`, `mirabel_unquiet_concordance`, `reyna_empty_blind`, `wren_crown_quiet_hand`, `wren_parents`, `wren_price_of_silence`, plus the two additional named character-arc entries in the pinned source roster are retained in the tracker pending source-index reconciliation. **Do not infer completion from the 72-ID count alone.**

### Seraphine governance quests (3)

`seraphine_border_decree`, `seraphine_crown_and_company`, `seraphine_what_crown_may_hide`.

## Target-only quest IDs (8)

- `abandoned_house_cleared`
- `hollowmere_ironbond_shakedown`
- `star_fort_companion`
- `aldric_rescue`
- `reyna_dire_wolf_hunt`
- `mirabel_spider_ruin`
- `fenn_herb_gathering`
- `northwatch_siege`

`northwatch_siege` is a possible adaptation/mapping candidate for `border_war`, but is not counted as equivalent. The target's human sally route is a partial implementation of `border_war`; the source greenskin assault and later war progression are still outstanding.

## Mechanics and integration gaps

| Priority | Source behaviour | Current target state at audit snapshot | Remaining work |
|---|---|---|---|
| 1 | Kragmoor runesmith crafting | The trust and teaching quests, Thrain dialogue, starmetal turn-ins and skill grant exist. Item definitions for the three runeforged outputs also exist. | The source `crafting.js` recipe transactions, physical rune-forge menu, Thrain's paid commission menu, material consumption, gold fees and party smithing discount were not connected. **This is the first implementation slice now in progress.** |
| 2 | Druid Grove and wild unicorn | Quest/dialogue logic and static grove/track presentation exist. The unicorn's 24 source track markers are represented in streamed presentation. | Connect Elder Nessa and the feral-wolf trial to registered world actors; spawn and persist the moving unicorn actor; implement patrol/path updates, track discovery/visibility, Knowledge: Nature interaction and the final approach/trust action. Presentation of track meshes alone is not a playable tracking mechanic. |
| 3 | Northwatch greenskin assault | `border_war` has the human sally, source escort roster, siege-engine target and persistent outcome contract. `greenskin_spy` can resolve when the fort falls. | Port the other source route: greenskin catapult and crew, assault trigger, staged waves, battering ram/sapper, defender/garrison state changes, siege pressure and later war progression. Reuse the existing siege outcome owner rather than create a second quest-resolution system. |
| 4 | Orc stronghold trust | No target quest implementation found. | Port `orc_stronghold_trust`: Warlord Grukk's offer, stable troll encounter actor, kill-state turn-in, +40 gold, +150 XP, +25/+25 orc standing/knowledge, trader unlock and later warlord recruitment gate. |
| 5 | Stealth missions (deliberately deferred) | `spy_on_baron` and `spy_on_guild` retain source objectives/evidence but mark infiltration/detection as an explicit auto-success placeholder. `guild_initiation`, `guild_big_score` and `guild_sunken_cache` also have explicit placeholders. | Do not invent detection rolls. Replace placeholders only after shared visibility, camouflage, noise and carried-equipment detection are implemented; then connect guards, floors, evidence and failure consequences. |

## Important qualifications

- Quest ID presence is not source parity. Every quest still needs branch, consequence, reward, save/load and repeat-interaction verification.
- Several source quest families are registered through aggregate modules. For example, the thieves' guild module registers multiple stable source IDs; a registry module key is not itself a replacement quest ID.
- The Runesmith source crafting recipes are bounded, fixed-item recipes, not a numeric `+1`/enchanting progression. Preserve the three source recipes and exact material/gold costs.
- The source Smithing fee discount is party-wide: the highest party-member Smithing rank gives 10% off per rank, capped at three ranks; Thrain's base labour multiplier is 1.5.
- Existing tracker statuses that say `missing_exact_id` for quests added by PRs #785 and #794 are stale and must be corrected. Do not use the old `28 exact / 44 missing` or `37 target` totals as current figures.
- The two remaining named character-arc IDs not yet reconciled to the 72-row tracker roster must be resolved against the source extraction index before treating this census as frozen. The current 72-row tracker roster is the authoritative key list for this audit.

## Next implementation order

1. Finish and validate the Runesmith recipe/commission mechanic (this branch).
2. Implement Druid Grove/unicorn actor and tracking behaviour as a separate world-integration slice.
3. Port the greenskin Northwatch assault using the existing Border War and Greenskin Spy campaign-state services.
4. Port the missing Orc Stronghold trust quest and troll encounter.
5. Keep stealth as its own later system project.
