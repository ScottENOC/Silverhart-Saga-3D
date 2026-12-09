# Campaign 2 content gap audit — NPCs, dialogue and quests

**Source:** [Hex-crpg](https://github.com/ScottENOC/Hex-crpg), `main` at `4de96f16889d43cae91e03832c8eb1c1b4b00e42`  
**Target snapshot:** [Silverhart-Saga-3D](https://github.com/ScottENOC/Silverhart-Saga-3D), `dev` at `c05f613487c1875f1d75bafa672b2f67ada2b55b` (2026-12-04 audit reconciliation)  
**Audit date:** 2026-12-04  
**Scope:** Named NPC roster, authored dialogue volume/coverage, explicit quest IDs and campaign-content migration status.

This is the campaign-content companion to [the map-only gap audit](campaign2_gap_audit.md). The map audit owns *where* locations, actors and physical objects are placed and how the world is traversed. This document owns *who* the characters are, what they say and do, quest branches, relationship consequences, schedules, encounter behaviour and campaign-state changes. Do not copy these content gaps into the map audit.

## Executive baseline

| Content area | Source baseline | Target `dev` evidence | Gap reading |
|---|---:|---:|---|
| Named NPC roster | 120 named NPCs across three explicit rosters | All 120 stable tracker identities match current target profile or placement data | **No static identity-record gap; runtime integration remains unverified** |
| Dialogue | At least 509 explicit dialogue call-sites; at least 416 literal lines passed directly to them | About 209 direct static utterances found in the current dialogue/content files | **Partial; no complete line/branch mapping exists** |
| Quests | 72 explicit source quest IDs | 71 source IDs have target-side content or an adapted module; 8 separate target-only IDs | **1 source quest has no target implementation: `orc_stronghold_trust`** |

These are inventory counts, not a completion percentage. A profile, placement, dialogue string or quest ID is not proof that the associated actor can spawn, the full dialogue tree is reachable, or the quest's consequences work in a playable campaign.

## Current tracking policy — authoritative row-level ledger

The [Campaign 2 migration tracker](campaign2_migration_tracker.md) is now the working source of truth for individual NPC and quest rows. It preserves 120 stable NPC tracking keys (98 extracted legacy record IDs plus 22 namespaced Millbrook/Emberlode audit keys) and all 72 source quest IDs. It separates campaign-content status from world/placement status; static file presence is not treated as runtime validation.

**Temporary multi-story placement rule:** continue campaign implementation for NPCs on any eventual floor, including identity, dialogue, quest logic, relationships, inventory and persistent state. For new physical placements, use validated ground floors only. Do not add new upper-floor/underground placements until multi-story actor state, presentation and transitions are validated. Preserve existing upper-floor/underground authored placements and mark them `placement_pending_multistory_validation`; do not delete, flatten or silently relocate them.

Campaign content completion is not blocked by unresolved physical placement. The map stream owns coordinates, floor assignment, actor placement/registration, entrances, stairs and spatial quest objects. The campaign stream owns identity, dialogue, quest branches, relationships, rewards and persistent state. Track each separately and only mark end-to-end complete when both work together in a running world with persistence.

The counts above are inventory baselines, not a fresh exhaustive census of the new tracker rows. See the tracker for row-level statuses and evidence requirements.

## 1. NPC roster gap

### Counting rules

The explicit named-roster baseline is:

- `campaign2Content.js`: 98 distinct named campaign characters after excluding generic role and creature templates.
- `millbrookContent.js`: 12 named residents.
- `emberlodeExpansion.js`: 10 named residents.
- **Total: 120.**

The current comparison checks the union of `data/characters/hollowmere_npcs.json`, `data/characters/campaign2_named_npc_profiles.json`, and NPC entries in `data/world/campaign2_settlement_layouts.json` against the 120 stable source identities in the migration tracker. All 120 source identities have a matching target profile or placement record. The current files contain 53 supplemental profile entries (51 distinct display names), 59 settlement placement entries (58 distinct display names) and 22 Hollowmere profile entries. Duplicate display names are retained as separate source records where applicable; do not deduplicate identities by display name alone.

The separate `data/characters/legacy_named_npcs.json` is a migration/appearance roster of 98 core Campaign 2 entries: 12 are tagged `hollowmere_profile_available` and 86 `appearance_profile_authored`. Those records preserve identity/appearance data but are not evidence of an active world actor or settlement placement. The historical 46-name gap list is now reconciled below; do not treat it as a list of actors that are absent from the target. Renn Ashby's profile is merged in PR #546; her delayed spawn/dialogue trigger remains separate runtime work.

### Reconciled named-roster identity coverage

The old 46-name “missing” checklist mixed two categories: **44 named-roster identities** that now have supplemental identity records in `data/characters/campaign2_named_npc_profiles.json`, and **two monster-template actors** (Chief Skarnub and Gralk the Bonecaster) that are not part of the 120-name named-NPC census. Queen Aelwen is recorded under her full target display name, **Queen Aelwen Sil'thandriel**, corresponding to the source roster's “Queen Aelwen Sil”.

A fresh name-level comparison against the 120 stable NPC keys in `docs/campaign2_migration_tracker.md` confirms **120/120 source identities have a matching target profile or settlement-placement record** across the current Hollowmere, supplemental-profile and settlement-layout files. This is static identity/placement evidence only; it does not prove actor spawning, persistence, interaction routing, visual acceptance, dialogue reachability or end-to-end playability.

| Historical gap-list group | Entries in old list | Current named-roster identity records | Separate monster-template actors |
|---|---:|---:|---:|
| Core Campaign 2 | 24 | 22 | Chief Skarnub; Gralk the Bonecaster |
| Millbrook expansion | 12 | 12 | — |
| Emberlode expansion | 10 | 10 | — |
| **Total** | **46** | **44** | **2** |

Chief Skarnub and Gralk the Bonecaster now have source-backed records in the separate monster-profile registry. PR #705 added Nix Sharpear, Warlord Grukk Ironhide, Grondle, Kesh, Malachar and Corvin. These additional named actors remain outside the 120-person roster baseline and should not be used to inflate or reduce that census. The separate monster-profile registry is now connected to persistent CharacterState creation and the shared non-Ara placeholder actor path; authored placement and dialogue reachability remain separate checks.

The previous 74/46 split and the statement that the “other 72” names were covered were internally inconsistent. The current 120/120 comparison above supersedes those stale figures. Continue to use the row-level migration tracker for separate campaign-content and world/runtime status; a static record must never be marked as a placed or playable actor without the corresponding runtime evidence.

### Additional named actors to reconcile

The explicit 120-name roster does not include every named actor created by world/encounter builders. Reconcile **Nix Sharpear, Warlord Grukk Ironhide, Grondle, Kesh, Malachar the Vessel-Seeker, Corvin Ashgrave, Inquisitor Halden Voss, Witch Hunter Perren and Witch Hunter Oswin** separately; none is part of the 120-name roster baseline.

The monster-backed identity registry is now connected to a source-profile-to-`CharacterState` path in `CampaignMonsterCharacterFactory`. It applies source monster-template base HP/tags/XP values, source custom or template skills, source equipment through `ItemCatalog`, explicit boss health where supplied, faction/runtime tags and neutral/enemy side. For source `random`/`savage` default equipment, it uses a stable per-NPC archetype choice from the source pools and the source three-rank skill-spend pattern, avoiding load-to-load gear rerolls for named actors. `Campaign2SettlementBuilder` and `Campaign2MultiStoryLocationRuntime` now use the unified NPC-definition lookup and register monster-backed states through the same simulation registry as human NPCs. `CampaignCharacterActorFactory` dispatches these definitions to the clearly labelled non-Ara placeholder presenter, retaining stable NPC and dialogue metadata for proximity interaction. This is runtime capability, not proof that any actor has been placed in the world.

- **Skarn-tooth camp:** the target settlement record is centred at `(203, 23)`. The four source-authored named monster NPCs are now placed at their exact source coordinates: Chief Skarnub `(203,22)`, Nix Sharpear `(201,23)`, Gralk `(205,23)`, and Grondle `(202,25)`. The new monster-aware settlement streamer creates persistent states and proximity-discoverable placeholder actors for these records. Captive Ser Aldric remains a separate captive/recruitment lifecycle and is not incorrectly spawned as the already-recruited companion. Nix's companion recruitment dialogue and quest gate exist in `CompanionCampaignContent`/`CompanionCampaignDialogueService`; the goblin-threat follow-up logic and Grondle's alliance-gated shop data exist in `GoblinThreatFollowupContent`. However, `CampaignLocalQuestDialogueService.dialogue_for_npc()` still does not route Nix or Grondle through the common interaction entry point. Nix's recruitable companion payload preserves the source goblin race and racial progression, but still uses the shared male Ara body rather than a dedicated goblin companion model.
- **Skarnak's Hold:** Warlord Grukk Ironhide `(428,15)` and Kesh `(427,19)` are now placed at their exact source coordinates and use the same persistent monster-NPC streaming path. Their source dialogue IDs `orc_warlord` and `orc_trader` are present in the profile records, but their dialogue trees and common interaction routes still need to be ported. Finite source guard patrols and the denning troll encounter remain separate work.
- **Silver Flame Chapterhouse:** Inquisitor Halden Voss `(-40,-346)`, Witch Hunter Perren `(-41,-345)` and Witch Hunter Oswin `(-37,-345)` are now present at their source-authored positions through the shared multi-story actor runtime. Their source `isLichChapterhouseDefender` marker is retained as the `lich_chapterhouse_defender` state tag and their Silverhart faction is preserved. They remain neutral until the player-lich hostility/activation lifecycle is implemented; the source dialogue/encounter behaviour is not yet playable.
- **Vessel-Seeker's Crypt and Corvin Ashgrave's Barrow:** source Malachar the Vessel-Seeker is now placed at the ritual-chamber centre `(49,-154)` and Corvin Ashgrave at the lich-sanctum centre `(72,-160)`, both through the monster-backed persistent actor runtime. Corvin's source phylactery-core journal/interactable is restored at `(63,-162)` and routes through `dialogue_for_world_object()` into the existing lich-hunt content. The Bone Trader remains in the antechamber. The source wraith escorts and crypt/barrow zombie/wraith guards are still absent; those generic hostile-creature placements need a separate combatant-spawn path rather than pretending they are named NPC profiles. The target lich-hunt/lichdom quest logic and parley consequences exist, but these locations are not yet end-to-end playable encounters.

The settlement and multi-story placement pass now covers the four named goblin camp NPCs, two named orc stronghold NPCs, three Silver Flame chapterhouse defenders, Malachar and Corvin. The next runtime implementation should connect the remaining source dialogue IDs and choice consequences to the common interaction entry point, and add the generic hostile-creature placement path for guards and wraith escorts. Keep the actor factory's current placeholder presentation clearly labelled until authored goblin/orc/revenant assets are available; do not disguise that visual limitation as completed character art.

## 2. Dialogue coverage

### Source volume

The source scan found:

| Source module | Explicit call-sites | Literal lines passed directly |
|---|---:|---:|
| `campaign2Dialogue.js` | 376 | 325 |
| `wrenCharacterArc.js` | 10 | 8 |
| `wrenParentsInvestigation.js` | 9 | 2 |
| `wrenPriceOfSilence.js` | 14 | 12 |
| `mirabelDisguiseSelfDialogue.js` | 1 | 0 |
| `aelwenLivingAccord.js` | 10 | 4 |
| `aldenUncounted.js` | 12 | 9 |
| `aldricBrokenVigil.js` | 13 | 10 |
| `balrikLastHold.js` | 8 | 2 |
| `fennLivingBoundary.js` | 12 | 8 |
| `mirabelUnquietConcordance.js` | 27 | 23 |
| `reynaEmptyBlind.js` | 17 | 13 |
| **Total counted** | **509** | **416** |

This is a lower-bound source count. It does not include the optional-call syntax in `seraphineArc.js`, ambient chatter pools, all evergreen companion conversations, generated text or choice labels. A call-site is not necessarily a unique spoken line; the literal-line count excludes text assembled dynamically.

### Target volume and status

The previous target scan found approximately **209 direct static utterances**, comprising 125 direct string properties/assignments, 15 goblin conversation calls, 60 camp-companion profile lines and 9 campaign-memory openers. This count predates the now-present PR #556/#558 content and PR #698's Thieves' Guild dialogue; rerun the target utterance census before treating 209 as a current total.

The target also contains the nine later companion quest chapters and their authored text/resolution data. Their 144 text-bearing fields, and the 25 text strings in the Fenn prerequisite quest, are not counted in the historical 209 direct-utterance figure; they are data/narration fields and are represented in both source and target.

**Current status: Partial.** Hollowmere opening dialogue, companion first-contact content, selected persistent-character dialogue, goblin/Skarnub content and several companion quest conversations are represented. There is not yet a line-by-line source-to-target dialogue map proving all original speakers, conditions, choices, follow-ups and effects are present. Do not interpret 209 versus 416 as a precise 50% completion result.

### Dialogue migration checklist

- [ ] Reconcile all 69 source `dialogueId` values from the NPC content index with target dialogue resources and interaction routes.
- [ ] Map the 376 `campaign2Dialogue.js` call-sites to target dialogue nodes, marking each branch and consequence.
- [ ] Map the 133 additional arc-module call-sites listed above.
- [ ] Add the optional `seraphineArc.js` dialogue and any ambient/evergreen pools to the next source census.
- [ ] For every migrated tree, verify speaker, exact authored text, choice labels, conditions, repeat behaviour, quest effects, relationship effects, inventory/reward effects and world-state consequences.
- [ ] Add regression coverage for consequential branches, not just dialogue text construction.

The existing [NPC and dialogue extraction index](campaign2_npc_dialogue_index.md) remains the source-name/dialogue-ID index; this audit records migration gaps and volume, not a replacement for that index.

## 3. Quest ID reconciliation

### Counts

- Source: **72 explicit quest IDs** — 49 from the Campaign 2 dialogue/index scan, nine companion quest chapters, eleven named character-arc quests and three Seraphine arc quests.
- Historical target inventory at the 2026-11-26 snapshot: **59 unique registered quest IDs**. This count is superseded by the current reconciliation below; aggregate modules and adapted quest content mean the current source coverage cannot be inferred from the old registry total.
- Historical exact-ID overlap at the 2026-11-26 snapshot: **51** (superseded).
- Historical unmatched source IDs at that snapshot: **21** (superseded).
- Current reconciliation: **71 of 72** source IDs have target-side content or an adapted module; **`orc_stronghold_trust`** has no target implementation found.
- Target-only IDs: **8**. See [the 2026-12-08 quest mechanics reconciliation](campaign2_quest_mechanics_reconciliation_2026-12-08.md).

An exact-ID difference is not proof that an entire storyline is absent. Some target quests may be adapted or renamed; those need an explicit source-to-target mapping and branch/consequence verification before being treated as migrated.

### Semantic review of the eight target-only IDs

I compared each target definition and its stated objective against the source quest definitions and the source's non-quest encounter/recruitment scripts. **None of the eight is a defensible one-to-one replacement for a source quest ID.** One has meaningful overlap with a source quest arc, but only at sub-plot/encounter level.

| Target-only ID | Closest source material | Assessment | Migration decision |
|---|---|---|---|
| `abandoned_house_cleared` | `necromancer_hunt`; abandoned-house/undead encounter material | **Related location, different objective.** Source `necromancer_hunt` sends the player to the necromancer's crypt *past* the abandoned house after the disciple thread. The target quest clears three guardians *inside* the house. | Keep separate. Treat as an added encounter/clearance step that may lead into the source necromancer chain; it does not replace `necromancer_hunt`. |
| `hollowmere_ironbond_shakedown` | Source Hollowmere opening scene in `campaign2Dialogue.js`; `ironbond_pitch` | **Opening scene adapted into a journal quest.** The source has the same Dray/Garrick shakedown sequence, but no matching source quest ID. `ironbond_pitch` is a different task: persuading Wick Hallow to stock Ironbond goods. | Keep as a new target quest wrapper for a source event. Do not map it to `ironbond_pitch`. |
| `star_fort_companion` | `goblin_threat`, `goblin_mine_raid` | **No defensible equivalence found.** The source quests concern Skarn-tooth relations and a raid on Emberlode's gold mine; the target quest concerns resolving the Star Fort encounter in favour of the greenskins to recruit Snik. | Keep as a distinct target encounter/recruitment quest. Do not retire either source quest. |
| `aldric_rescue` | `aldricIndependentRecruitment.js`; Aldric's later `aldric_measure_of_oath` / `aldric_broken_vigil` arcs | **Source event adapted into a formal target quest.** The source explicitly has a tied captive who can be freed, recruited immediately or allowed to travel independently, but that rescue itself is not one of the 72 explicit source quest IDs. The later personal arcs are separate. | Keep as a new journal quest representing an existing source rescue/recruitment event. Do not map it to Aldric's later personal quests. |
| `reyna_dire_wolf_hunt` | Tessa / Old Mac farmstead story | **Distinct child-rescue story.** The target uses Tessa and an abandoned shepherd's shelter; the source `missing_child` uses Hendra and Tam Wells on the west road. The target's dire-wolf threat is also a separate farmstead problem from the source's two-wolf encounter. | Keep the Tessa/Reyna quest separate. The source `missing_child` is now represented by its own quest ID and must not be treated as replaced by this story. |
| `mirabel_spider_ruin` | Source Mirabel recruitment/recovery event; `mirabel_unquiet_concordance` | **Recruitment prerequisite formalised as a target quest.** The source's later Concordance arc explicitly treats the book recovered from the spider ruin as its inciting object, but the recovery itself is not a separate source quest ID. | Keep as a new target quest wrapper for the source recruitment beat. It does not replace `mirabel_unquiet_concordance`. |
| `fenn_herb_gathering` | `silverleaf_tonic`; `fenn_living_boundary` | **Thematic similarity only.** `silverleaf_tonic` asks for herbs for Healer Sylwen in Sil'thandriel; target `fenn_herb_gathering` asks for three bundles for Fenn. `fenn_living_boundary` is a later, separate companion quest. | Keep separate. Do not map the herb errands merely because both request herbs. |
| `northwatch_siege` | `border_war`; source `northwatchSiegeSpawn.js` and Northwatch siege/war scripts | **Strong partial overlap, not full quest equivalence.** The source `border_war` sends the player to Northwatch's garrison and opens a broader war/mission progression. The source also has a distinct siege activation/spawn system. Target `northwatch_siege` records the defenders' successful resolution of a siege and unlocks Alden's recruitment. | Map as a candidate for the Northwatch siege encounter/sub-stage of `border_war`; retain the wider border-war objectives, missions, outcomes and follow-up until separately ported. |

**Net result:** the current target registry contains 59 unique quest definitions. **51 match source IDs exactly**, **21 source IDs remain unmatched**, and **8 target IDs are additions/adaptations**. `northwatch_siege` remains a partial-mapping candidate for `border_war`, not an accepted equivalence. Three target-only quests formalise source events that were not separate quest IDs (`hollowmere_ironbond_shakedown`, `aldric_rescue`, `mirabel_spider_ruin`); the remaining five are new or related-but-distinct content. The source census reconciles: 50 exact matches plus 22 unmatched IDs.

### Historical source IDs without an exact target ID (2026-11-26 snapshot) — 21; superseded by the 2026-12-08 reconciliation

**Campaign 2 dialogue/index IDs — 11**

- [ ] `crimson_court`
- [ ] `deepholds_infestation`
- [ ] `druid_grove`
- [x] `guild_sunken_cache` — exact quest ID and source fence offer ported in PR #730; sea-cave location, Rook Talvane encounter and stealth/combat integration remain pending.
- [ ] `kragmoor_runesmith_teach`
- [ ] `kragmoor_runesmith_trust`
- [ ] `millbrook_dragon`
- [ ] `spy_on_baron`
- [ ] `spy_on_guild`
- [ ] `unicorn_tracking`
- [x] `wizard_vendetta` — source three-way resolution, evidence pickup and physical tower-ledger interaction are ported; validate the in-engine click presentation.

**Additional named character arcs — 8**

- [ ] `aelwen_living_accord`
- [ ] `aldric_broken_vigil`
- [ ] `aldric_measure_of_oath`
- [ ] `balrik_last_hold`
- [ ] `mirabel_unquiet_concordance`
- [ ] `wren_parents`
- [ ] `wren_price_of_silence`
- [ ] `wren_crown_quiet_hand`

**Seraphine arc — 3**

- [ ] `seraphine_crown_and_company`
- [ ] `seraphine_border_decree`
- [ ] `seraphine_what_crown_may_hide`

**Reconciliation notes (2026-12-04):** PRs #556 and #558 were closed as superseded because their content modules, registry/service routing, persistent campaign state and runtime integration were already present on `dev`; `disciple_exposed`, `necromancer_hunt` and `necromancer_lichdom` are therefore exact matches. PR #698 added the four source quest IDs `guild_initiation`, `guild_favor`, `guild_blood_price` and `guild_big_score`. The three companion prerequisite quests `fenn_living_boundary`, `reyna_empty_blind` and `alden_uncounted` are also registered on `dev`; they are exact matches, not target-only or missing arcs.

Two Thieves' Guild chain missions are explicitly documented auto-success placeholders: `guild_initiation` and `guild_big_score`. `A Favor for the Guild` and `Blood Price` use their ordinary social/character-lifecycle paths. The optional `guild_sunken_cache` side job is also ported with a temporary auto-success placeholder because its sea-cave location, Rook encounter and stealth/combat integration are not yet in the world runtime. Do not implement false stealth checks before vision can account for appearance, camouflage, equipment and noise; the remaining equipment/clothing systems are not mature enough for source-faithful stealth.

### Exact ID matches already present — 51

`a_stone_for_nella`, `alden_missing_sixth`, `alden_rule_for_living`, `alden_uncounted`, `aldenreach_message`, `aldric_weight_of_command`, `baron_tribute`, `border_war`, `buried_road`, `corvane_watch`, `deepholds_letter`, `disciple_exposed`, `dwarven_toll`, `elder_locket`, `elven_gift`, `eyes_on_border`, `farm_wolves`, `fenn_fire_in_understory`, `fenn_groves_answer`, `fenn_living_boundary`, `goblin_mine_raid`, `goblin_spy_for_humans`, `goblin_threat`, `greenskin_spy`, `guild_big_score`, `guild_blood_price`, `guild_favor`, `guild_initiation`, `guild_sunken_cache`, `hidden_bodies`, `ironbond_missing_courier`, `ironbond_pitch`, `mirabel_borrowed_voice`, `mirabel_place_for_dangerous_books`, `missing_child`, `necromancer_hunt`, `necromancer_lichdom`, `orc_stronghold_trust`, `ore_road_reopened`, `oskars_wager`, `reddale_cut`, `reddale_missing_watch`, `reyna_empty_blind`, `reyna_rangers_writ`, `reyna_shared_watch`, `silver_accord`, `silverleaf_tonic`, `stolen_delivery`, `sylvan_bowmaster_teach`, `tavern_brawl`, `toll_ogre`, `wizard_vendetta`

### Target-only quest IDs — 8

`abandoned_house_cleared`, `hollowmere_ironbond_shakedown`, `star_fort_companion`, `aldric_rescue`, `reyna_dire_wolf_hunt`, `mirabel_spider_ruin`, `fenn_herb_gathering`, `northwatch_siege`

The remaining semantic relationship to investigate is `northwatch_siege` versus `border_war`. This is a **partial mapping candidate**, not an accepted equivalence.
### Quest IDs with partial content implementation

**The Missing Courier — `ironbond_missing_courier`**

- [x] Added `IronbondMissingCourierContent` with Dray Coltayne's source offer, accept/decline choices, journal registration, and the source's +10 Ironbond reputation / +10 knowledge on acceptance.
- [x] Added headless regression coverage for decline, acceptance, one-time faction reward and journal save/restore.
- [x] Connected the offer and choice handling to Dray Coltayne's existing Hollowmere actor (`dialogue_id: dray_coltayne`, authored placement `Vector2i(-1, 6)`) and registered the quest with the campaign journal at startup. Merged in PR #445 (`bdad41d`) after all latest-head validation checks passed, including the 118-step Godot suite.
- [ ] The source itself contains no courier recovery encounter or completion branch; those gameplay stages remain unported. Count this as a playable offer/acceptance beat, not a complete quest.

**The Missing Boy — `missing_child`**

- [x] Added the exact source quest ID and authored Hendra offer, waiting, live-rescue and corpse turn-in dialogue.
- [x] Ported the three-in-game-day outcome gate: approaching the encounter before the deadline requests Tam plus two wolves; at or after the deadline it requests the corpse marker. The quest service uses a stable encounter-location ID and receives proximity from the world layer rather than owning map coordinates.
- [x] Preserved source rewards: live outcome +30 gold / +200 XP / +20 Hendra reputation / +20 knowledge; corpse outcome +10 gold / +80 XP / +5 Hendra reputation / +20 knowledge. Nature knowledge controls the corpse clue wording.
- [x] Added regression coverage for both timing branches, invalid outcome rejection, journal save/restore and duplicate reward prevention. The existing `reyna_dire_wolf_hunt` / Tessa quest remains separate.
- [ ] Connect Hendra's greeting to the existing NPC dialogue entry point and connect the stable encounter action to the world actor-spawn/presentation path. Hendra and Tam now have supplemental identity profiles; Tam's actual encounter spawn and Hendra's greeting still need the live world/NPC interaction adapter. No HollowTankard, Hollowmere village or settlement-layout file was changed in this port.

**Ore Road Reopened — `ore_road_reopened`

- [x] A dedicated content module and central quest registration are merged in PR #545, preserving Corran Vale's post-Skarn-tooth-resolution offer, acceptance, departure and completed dialogue states.
- [x] The source diplomacy resolution completes the escort without an ambush. Assault/stealth-succession safe resolutions request two stable Skarn-tooth stragglers; the location adapter supplies their two spawn cells. Merged in PR #545 after Godot 4.7.2, combat preview and GDScript indentation checks passed.
- [x] The +40 gold / +60 XP reward is one-time. The source prosperity effects are preserved separately: cascade +8 Hollowmere prosperity and direct +15 Emberlode prosperity.
- [ ] The original PR #539 conflicted with the merged Missing Boy work and was closed; clean replay PR #545 is merged. Corran's live NPC greeting, world combat start/completion callback and application of returned effects through the shared campaign world-effect service remain integration work. Corran's live NPC greeting, world combat start/completion callback and application of the returned effects through the shared campaign world-effect service remain integration work.
- [ ] The post-completion donation of three ore for +4 Emberlode prosperity remains unported; it needs the real item-instance inventory contract.

**Oskar's Wager and The Tavern Brawl (`oskars_wager`, `tavern_brawl`)

- [x] Oskar's source dialogue and non-lethal spar are implemented and merged in PR #548: duel ends at 70% health before generic death handling, restores Oskar to neutral/full health, and awards +10 gold / +50 XP plus +10 standing / +15 knowledge.
- [x] The one-shot five-a-side follow-up is implemented as an encounter contract: Garrick, Mira and Oskar join as AI allies; Wren remains the real party member; five rowdy brawlers use improvised chairs; three loose-item piles are requested; victory awards +30 gold / +150 XP.
- [ ] The world/combat adapter must call `resolve_oskar_duel` after damage and before death handling, supply five brawler cells and three loose-item cells, create the chair-equipped brawlers, and call `resolve_tavern_brawl` after combat. The service requires Wren's canonical simulation ID `companion_wren_talbot` in the party.
- [x] Both quest content modules are merged in PR #548. The world/combat adapter and live greeting route remain outstanding; these IDs are now exact target matches.

**Good for Business — Ironbond pitch (`ironbond_pitch`)

- [x] Factor Willem Drass's offer, influence-sensitive greeting, Wick Hallow's automatic first-visit pitch flag and Factor's return dialogue are merged in PR #548.
- [x] Completion preserves the source +10 Ironbond merchant influence, +10 envoy standing / +15 knowledge, +20 gold and +60 XP, using persisted `CampaignJournal` state.
- [x] The Ironbond pitch content is merged in PR #548; the generic NPC greeting route remains outstanding.

**Wick Hallow — A Snatched Delivery (`stolen_delivery`)

- [x] The quest state, Wick's offer/active/completed dialogue, corpse-and-loot-gated turn-in, +15 gold / +40 XP reward and duplicate prevention are merged in PR #548.
- [x] Wick's separate five-item mixed fish/fruit/herbs donation is ported with the source +3 Hollowmere prosperity delta.
- [ ] The world adapter must register the neutral scout as `stolen_delivery_goblin_scout`, attach `potion_health` as its loot, and call the new Wick dialogue API. The shared world-effect adapter must apply the returned prosperity descriptor.
- [x] The Wick quest content is merged in PR #548; the generic NPC greeting route, stolen-scout spawn/loot and prosperity application remain outstanding.

**Reyna's original recruitment — the grain-raiding bear (source hook; no source quest ID)

- [x] The source dialogue and recruitment gate are implemented in open PR #540: Reyna offers help with the bear, and only offers to join after the bear is dead.
- [x] Waiting or declining has no deadline. The hook is separate from the Tessa/dire-wolf story and from Reyna's post-recruitment Empty Blind quest.
- [ ] The world adapter must place/register the neutral bear using stable simulation ID `grain_raiding_bear` and persist its alive/dead state. PR #540 deliberately does not author map coordinates.
- [x] Merged into `dev` as PR #540 after Godot 4.7.2, combat preview and GDScript indentation checks passed.

**Reyna's first personal quest — The Empty Blind (`reyna_empty_blind`)

- [x] Source quest content is ported in the isolated campaign branch for PR #533: post-recruitment/border-context gates, automatic frontier-fletching clue, Quartermaster Voss and Commander Hart investigations, Tamsin Vale confession, four resolution paths, companion viewpoints, arc and relationship consequences, and aftermath relationship modes.
- [x] Uses the existing `CompanionQuestChainState`, `CompanionCampaignDialogueService` and `CompanionRelationshipState`; tests cover party gating, all clues/outcomes, save/restore, dialogue routing and elapsed world time.
- [x] Merged in PR #533. The world adapter still needs to spawn Tamsin at the authored hunting-blind location and acknowledge the spawn through the service API.
- [ ] Keep this post-recruitment quest distinct from Reyna's original grain-raiding bear recruitment encounter below. It does not impose a recruitment deadline and cannot substitute for that encounter.

**Reyna's recruitment — the grain-raiding bear**

- [x] Verified the original source path in `campaign2World.js::buildSideQuestContent` and `campaign2Dialogue.js::reyna_fletcher`: the bear and Reyna are staged beside Old Mac's farm; while the bear lives, Reyna asks the player to help; once it is dead, she offers to join.
- [x] Confirmed there is **no time limit** or deadline check on this recruitment. Declining the request does not fail or close the opportunity; speaking to her again remains possible.
- [ ] The current target `reyna_dire_wolf_hunt` is a separate Tessa rescue story, not the source bear/recruitment hook. Decouple Reyna's recruitment from that quest rather than treating it as a replacement.
- [ ] Port the bear encounter/recruitment gate as its own content and connect it through the shared actor/dialogue interfaces. Keep `reyna_empty_blind` separate: it is Reyna's first post-recruitment companion quest and assumes she is already in the party.

**The Toll-Taker — `toll_ogre`**

- [x] Added the standalone quest content resource for Petra Hollis's source offer, active/defeated/completed dialogue states, the ogre-defeated objective and source rewards (+30 gold, +120 experience, +10 Silverhart reputation / knowledge).
- [x] Added headless regression coverage for acceptance, objective gating, one-time rewards and journal save/restore.
- [x] Connected Petra's authored world actor to the live interaction route, integrated the ogre encounter/defeat state, and wired quest registration plus save restoration. Merged in PR #443 (`dee3570`) after the full 117-step Godot suite and companion checks passed.
### Small quest ports completed

**The Baron's Tribute**

- [x] Added `BaronTributeContent` for the source accept/active/turn-in/completed dialogue states, red-gem consumption, +20 gold, +20 Baron reputation / +20 knowledge, and +10 Silverhart standing / +15 knowledge.
- [x] Added headless regression coverage for acceptance, missing-gem retry, turn-in, all rewards, item consumption and duplicate-reward prevention.
- [x] Connected the `reddale_baron` streamed actor dialogue route and `baron_tribute_*` choice handling in `HollowTankard`. The Baron's separate espionage/double-cross branches remain unported.

**A Stone for Nella**

- [x] Added `ReddaleInnkeeperContent` with the source quest ID, source dialogue gate, accept/active/turn-in/completed states, blue-gem consumption, +20 gold and +20 Nella reputation/knowledge.
- [x] Added headless regression coverage for the quest flow, missing-gem retry, journal-read gate, rumour response, item consumption and duplicate-reward prevention.
- [x] Connected the `reddale_innkeeper` streamed actor dialogue route and `nella_*` choice handling in `HollowTankard`.
- [x] Wire the source `abandonedHouseJournalRead` world flag into the optional alternate greeting. Reading the abandoned-house journal now records the flag in the Hollow Tankard save snapshot and restores it on load; Nella's streamed greeting consumes the saved flag.

**Coin for the Deepholds**

- [x] Added `DwarvenAmbassadorContent` with the source toll dialogue, 15-gold payment, quest completion, +60 experience and +10 standing / +15 knowledge for Brokk and the dwarven kingdom.
- [x] Added headless regression coverage for acceptance, insufficient funds, exact payment, rewards, reputation/knowledge and duplicate-payment prevention.
- [x] Confirmed Brokk is an authored Silverhart settlement NPC (`ambassador_brokk_stonehammer`, dialogue ID `dwarven_ambassador`) and connected his streamed greeting, toll choices, quest registration and completion feedback to the live interaction dispatcher. Added runtime-wiring regression coverage.

**Eyes on the Border**

- [x] Added `CorvaneAmbassadorContent` with source start/wait/report/completed dialogue, gated on the `goblin_threat` quest leaving its active state.
- [x] Added headless regression coverage for the active-threat gate, integration with the existing goblin resolution service, +15 gold, +60 experience, +10 standing / +15 knowledge and duplicate-claim prevention.
- [x] Confirmed Toren is an authored Silverhart settlement NPC (`ambassador_toren_aldwyn`, dialogue ID `corvane_ambassador`) and connected his streamed greeting, report choices, quest registration and completion feedback to the live interaction dispatcher. Added runtime-wiring regression coverage.

**A Missing Locket**

- [x] Added `ElderMartaContent` with the source accept/active/turn-in flow and the source's pre-found-item shortcut.
- [x] Added headless regression coverage for both normal acceptance and finding the locket before speaking to Marta, including item consumption, +20 gold, +100 experience, +15 reputation / +20 knowledge and duplicate-reward prevention.
- [x] Confirmed Elder Marta's existing Ara profile/model and authored Hollowmere placement at `Vector2i(0, -9)`; added explicit regression assertions for both.
- [x] Connected her greeting and choice handling to the live Hollow Tankard NPC interaction dispatcher and registered the quest with the campaign journal at startup.
- [x] Added a visible Tarnished Locket pickup at the source-authored chapel hex `(-14, 0)`, reachable with the normal F-key interaction. The pickup grants one stable `elder_locket` inventory instance, is idempotent, and persists its collected flag through Hollow Tankard save/restore (also recognising an already-carried locket in older saves). Added regression coverage for item grant, duplicate prevention, authored position and save-state wiring.

**A Quiet Word**

- [x] Added `AldenreachMessageContent` for the source's accept, waiting, delivered-to-elder and report-back states.
- [x] Connected Cassia's existing streamed actor dialogue route and Elder Marta's existing local interaction route; delivery is recorded when the player speaks to Marta.
- [x] Added regression coverage for the two-stage delivery, rewards (+15 gold, +60 experience, +10 Cassia reputation / +15 knowledge) and duplicate-claim prevention.
- [x] Applied source-authored Ara appearance profiles directly to the Silverhart diplomatic-quarter envoys: Cassia Wren, Elarion, Brokk Stonehammer and Toren Aldwyn. The existing settlement actor factory consumes their eye/hair colours, hairstyles, skin tones and body proportions when creating streamed Ara actors; regression coverage checks the four profiles and Cassia's dialogue identity. This uses the shared Ara base bodies, not bespoke generated GLBs.

## Cross-cutting campaign systems — outside the NPC/dialogue/quest counts

The content inventory above focuses on NPCs, dialogue and quests. Track source game systems that affect campaign rules separately rather than treating them as completed because a related UI option exists.

- [ ] **Ironman mode:** inspect the Hex-crpg source implementation and port its complete Ironman rules to Silverhart. Establish the source behaviour first, then enforce it in the authoritative campaign/save-load flow (not only in character-creator UI). Cover save restrictions, loading/resuming, and any death/restart consequences that the source actually defines with regression tests. Until this is implemented and verified, do not present Ironman as a playable mode; keep the unfinished-feature note out of player-facing character-creator copy.

## 4. Work order — smallest verifiable steps first

1. [ ] **NPC reconciliation:** resolve the 46 missing active profile/placement records, starting with named NPCs already referenced by implemented quests or dialogue. Do not generate a model before confirming the character is meant to be a persistent/spawned actor.
2. [x] **Quest semantic mapping:** reviewed the target-only IDs against source quest and event scripts. No one-to-one source quest equivalence is safe to accept yet; one partial overlap candidate remains documented above; the exact-ID gap is 44 of the 72 source IDs.
3. [ ] **Quest branch parity:** for each source quest, compare start gates, objectives, decision branches, completion, failure/alternate outcomes, rewards and world-state consequences.
4. [ ] **Dialogue tree mapping:** reconcile the 69 dialogue IDs and then map each source call-site/branch to target nodes and typed effects.
5. [ ] **Runtime integration:** verify persistence, actor spawning, interaction routing, schedules, companion reactivity and save/load. Static data alone does not close a row.
6. [ ] **Regression coverage:** add source-derived tests for each consequential branch and replay/save-load/idempotency behaviour.

## 5. Related records and source references

- [Campaign source-port status](CAMPAIGN_SOURCE_PORT_STATUS.md) — current system-level migration status and ownership boundaries.
- [NPC and dialogue extraction index](campaign2_npc_dialogue_index.md) — source display-name and dialogue-ID inventory.
- [Chief Skarnub dialogue and trust port](skarnub_campaign_dialogue_port.md) — detailed goblin chief content and remaining runtime wiring.
- [Campaign 2 map gap audit](campaign2_gap_audit.md) — spatial work only; do not move dialogue/quest gaps into it.
- [Campaign 2 source inventory](campaign2_source_inventory.md) — source builder and content extraction context.

Pinned source files: [campaign2Content.js](https://github.com/ScottENOC/Hex-crpg/blob/4de96f16889d43cae91e03832c8eb1c1b4b00e42/campaign2Content.js), [millbrookContent.js](https://github.com/ScottENOC/Hex-crpg/blob/4de96f16889d43cae91e03832c8eb1c1b4b00e42/millbrookContent.js), [emberlodeExpansion.js](https://github.com/ScottENOC/Hex-crpg/blob/4de96f16889d43cae91e03832c8eb1c1b4b00e42/emberlodeExpansion.js), [campaign2Dialogue.js](https://github.com/ScottENOC/Hex-crpg/blob/4de96f16889d43cae91e03832c8eb1c1b4b00e42/campaign2Dialogue.js).

---

**Audit limitation:** this is a source-to-target static inventory at the pinned commits above. It does not claim that every source function, runtime actor, ambient conversation, generated dialogue branch or dynamically created quest has been exhaustively enumerated. As migrations land, update the individual checklist items with target file/test evidence and retain unresolved semantic mappings as unresolved.

**Reddale's Cut — `reddale_cut`**

- [x] Added `ReddaleCutQuestContent` with Reeve Aldous Finch's source-authored offer gated on Ironbond merchant influence of at least 40 in Silverhart.
- [x] Preserved the active follow-up and both mutually exclusive resolutions: resist (-15 Ironbond standing, +15 knowledge, -15 merchant influence, +20 Reeve standing / +20 knowledge) or broker (+50 gold, +20 Ironbond standing / +15 knowledge, +15 merchant influence, -10 Reeve standing / +15 knowledge).
- [x] Added the stable `reddale_reeve` interaction route through the shared local quest dialogue service and central quest registration. Reuses the existing authored Reeve placement; no new actor or map coordinates are introduced.
- [x] Added regression coverage for the 40-point gate, quest acceptance, active follow-up, both outcomes, one-shot completion and journal save/restore.
- [ ] The source quest port is in open PR #552, stacked on #550, and awaits Godot validation/merge. The generic scene interaction dispatcher still needs to call the shared service for the Reeve if it does not already do so.

**Coin for the Deepholds**

- [x] Added `DwarvenAmbassadorContent` with the source toll dialogue, 15-gold payment, quest completion, +60 experience and +10 standing / +15 knowledge for Brokk and the dwarven kingdom.
- [x] Added headless regression coverage for acceptance, insufficient funds, exact payment, rewards, reputation/knowledge and duplicate-payment prevention.
- [x] Confirmed Brokk is an authored Silverhart settlement NPC (`ambassador_brokk_stonehammer`, dialogue ID `dwarven_ambassador`) and connected his streamed greeting, toll choices, quest registration and completion feedback to the live interaction dispatcher. Added runtime-wiring regression coverage.

**Eyes on the Border**

- [x] Added `CorvaneAmbassadorContent` with source start/wait/report/completed dialogue, gated on the `goblin_threat` quest leaving its active state.
- [x] Added headless regression coverage for the active-threat gate, integration with the existing goblin resolution service, +15 gold, +60 experience, +10 standing / +15 knowledge and duplicate-claim prevention.
- [x] Confirmed Toren is an authored Silverhart settlement NPC (`ambassador_toren_aldwyn`, dialogue ID `corvane_ambassador`) and connected his streamed greeting, report choices, quest registration and completion feedback to the live interaction dispatcher. Added runtime-wiring regression coverage.

**A Missing Locket**

- [x] Added `ElderMartaContent` with the source accept/active/turn-in flow and the source's pre-found-item shortcut.
- [x] Added headless regression coverage for both normal acceptance and finding the locket before speaking to Marta, including item consumption, +20 gold, +100 experience, +15 reputation / +20 knowledge and duplicate-reward prevention.
- [x] Confirmed Elder Marta's existing Ara profile/model and authored Hollowmere placement at `Vector2i(0, -9)`; added explicit regression assertions for both.
- [x] Connected her greeting and choice handling to the live Hollow Tankard NPC interaction dispatcher and registered the quest with the campaign journal at startup.
- [x] Added a visible Tarnished Locket pickup at the source-authored chapel hex `(-14, 0)`, reachable with the normal F-key interaction. The pickup grants one stable `elder_locket` inventory instance, is idempotent, and persists its collected flag through Hollow Tankard save/restore (also recognising an already-carried locket in older saves). Added regression coverage for item grant, duplicate prevention, authored position and save-state wiring.

**A Quiet Word**

- [x] Added `AldenreachMessageContent` for the source's accept, waiting, delivered-to-elder and report-back states.
- [x] Connected Cassia's existing streamed actor dialogue route and Elder Marta's existing local interaction route; delivery is recorded when the player speaks to Marta.
- [x] Added regression coverage for the two-stage delivery, rewards (+15 gold, +60 experience, +10 Cassia reputation / +15 knowledge) and duplicate-claim prevention.
- [x] Applied source-authored Ara appearance profiles directly to the Silverhart diplomatic-quarter envoys: Cassia Wren, Elarion, Brokk Stonehammer and Toren Aldwyn. The existing settlement actor factory consumes their eye/hair colours, hairstyles, skin tones and body proportions when creating streamed Ara actors; regression coverage checks the four profiles and Cassia's dialogue identity. This uses the shared Ara base bodies, not bespoke generated GLBs.

## 4. Work order — smallest verifiable steps first

1. [ ] **NPC reconciliation:** resolve the 46 missing active profile/placement records, starting with named NPCs already referenced by implemented quests or dialogue. Do not generate a model before confirming the character is meant to be a persistent/spawned actor.
2. [x] **Quest semantic mapping:** reviewed the target-only IDs against source quest and event scripts. No one-to-one source quest equivalence is safe to accept yet; one partial overlap candidate remains documented above; the exact-ID gap is now 44 of the 72 source IDs.
3. [ ] **Quest branch parity:** for each source quest, compare start gates, objectives, decision branches, completion, failure/alternate outcomes, rewards and world-state consequences.
4. [ ] **Dialogue tree mapping:** reconcile the 69 dialogue IDs and then map each source call-site/branch to target nodes and typed effects.
5. [ ] **Runtime integration:** verify persistence, actor spawning, interaction routing, schedules, companion reactivity and save/load. Static data alone does not close a row.
6. [ ] **Regression coverage:** add source-derived tests for each consequential branch and replay/save-load/idempotency behaviour.

## 5. Related records and source references

- [Campaign source-port status](CAMPAIGN_SOURCE_PORT_STATUS.md) — current system-level migration status and ownership boundaries.
- [NPC and dialogue extraction index](campaign2_npc_dialogue_index.md) — source display-name and dialogue-ID inventory.
- [Chief Skarnub dialogue and trust port](skarnub_campaign_dialogue_port.md) — detailed goblin chief content and remaining runtime wiring.
- [Campaign 2 map gap audit](campaign2_gap_audit.md) — spatial work only; do not move dialogue/quest gaps into it.
- [Campaign 2 source inventory](campaign2_source_inventory.md) — source builder and content extraction context.

Pinned source files: [campaign2Content.js](https://github.com/ScottENOC/Hex-crpg/blob/4de96f16889d43cae91e03832c8eb1c1b4b00e42/campaign2Content.js), [millbrookContent.js](https://github.com/ScottENOC/Hex-crpg/blob/4de96f16889d43cae91e03832c8eb1c1b4b00e42/millbrookContent.js), [emberlodeExpansion.js](https://github.com/ScottENOC/Hex-crpg/blob/4de96f16889d43cae91e03832c8eb1c1b4b00e42/emberlodeExpansion.js), [campaign2Dialogue.js](https://github.com/ScottENOC/Hex-crpg/blob/4de96f16889d43cae91e03832c8eb1c1b4b00e42/campaign2Dialogue.js).

---

**Audit limitation:** this is a source-to-target static inventory at the pinned commits above. It does not claim that every source function, runtime actor, ambient conversation, generated dialogue branch or dynamically created quest has been exhaustively enumerated. As migrations land, update the individual checklist items with target file/test evidence and retain unresolved semantic mappings as unresolved.


## Dialogue source-file ledger — 2026-12-06

The full source inventory is tracked in [hex_crpg_dialogue_source_file_ledger.md](hex_crpg_dialogue_source_file_ledger.md), with detailed secondary source-to-target comparisons in [hex_crpg_secondary_dialogue_port_ledger.md](hex_crpg_secondary_dialogue_port_ledger.md). Use these alongside the two direct call-site ledgers:
- [376-call-site `campaign2Dialogue.js` ledger](campaign2_dialogue_callsite_ledger.md)
- [34-call-site `campaign2World.js` ledger](campaign2_world_dialogue_callsite_ledger.md)

The two large Campaign 2 files contain 410 direct `showDialogue(...)` call-sites combined. The full root-level source scan covered all 212 root JavaScript files. The wider source tree contains 278 nested JavaScript files; utility scripts were checked and dialogue-relevant source tests inventoried, but the nested test suite has not been exhaustively audited.

The deeper `campaign2World.js` comparison has two fully mapped/tested interactions (Chief Skarnub's gift response and the Thieves' Guild tunnel junction), nine rows with partial target content/route/presentation evidence, and 23 rows with no target mapping established. Corvin's phylactery-core content/effects are present but need focused branch tests; the active goblin scout-note route currently presents a summary rather than the full source note.

PR #752 is merged. Wren *Crown's Quiet Hand* and Mirabel *Unquiet Concordance* remain chapter-level branch-tested, not whole-source-file completion. The nine companion quest-chain chapter IDs and 63 checked authored text strings match the target JSON, but the target state test exercises Aldric only and four generic source stage labels are replaced by simplified target prompts.

The secondary ledger identifies further unproven/missing dialogue surfaces including Wren romance scenes, physical-affection topics, ordinary/party reaction pools, triad conversations, fashion-vendor dialogue and persistent roadside incidents. Target state models and presentation services are not counted as authored dialogue parity without source-to-target branch evidence. No aggregate dialogue completion percentage should be inferred.


The latest audit also identifies a distinct Queen Seraphine governance arc gap: the target persistent-character service covers baseline Queen topics and selected manor/evidence interactions, but not the source's three sequential policy chapters, six counsellor consultations, nine policy outcomes or final alignment conversation. See [the optional dialogue call-site ledger](hex_crpg_optional_dialogue_callsite_ledger.md) and [the secondary dialogue port ledger](hex_crpg_secondary_dialogue_port_ledger.md).

### Party conversation and campaign reaction rollout

A further source-to-target audit confirms a separate shared-system gap. Hex-crpg's party conversation layer tracks player behavioural evidence, adapts dialogue options to party expertise and history, routes companion reactions through public/whisper/deferred channels, and rolls authored reactions across 20 quest IDs / 80 outcomes with ten cross-companion routes. Silverhart has a tested Vessel-Seeker completion-reaction slice and six-companion counsel content, but this is not the general rollout or privacy-aware conversation system. See [the party conversation dynamics and reaction audit](hex_crpg_party_conversation_reactivity_audit.md).
