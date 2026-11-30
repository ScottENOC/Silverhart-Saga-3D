# Campaign source-port status

**Source:** `ScottENOC/Hex-crpg`, `main`  
**Target:** `ScottENOC/Silverhart-Saga-3D`, `dev` plus isolated campaign feature branches  
**Status date:** 2026-11-29  
**Policy:** Preserve authored campaign behaviour and character-specific writing. A 3D adaptation may change presentation or spatial execution, but must not silently simplify the underlying choice, quest or relationship outcome.

This document distinguishes existing target functionality from the source systems that still need migration. A file existing in the 3D repository is not, by itself, evidence that the complete original feature has been ported.

**Detailed content gap ledger:** [Campaign 2 content gap audit](campaign2_content_gap_audit.md) — pinned source-to-target NPC roster, dialogue-volume and quest-ID reconciliation, with outstanding items and migration checklists (2026-11-26).

## Existing 3D campaign foundations

| Area | Existing target implementation | Current assessment |
|---|---|---|
| Campaign quest state | `scripts/simulation/campaign_journal.gd` | Basic quest lifecycle, objectives, decisions, faction/NPC standings, merchant influence and serialization exist. The stacked necromancer port extends this with persistent campaign world flags and source-initialized regional security/prosperity values, plus clock-driven delayed escalation. It remains a foundation, not yet a complete event-driven quest engine. |
| Hollowmere opening | `scripts/simulation/hollowmere_campaign_content.gd` | The Ironbond shakedown has opening lines, three response choices, reputation cascades and conditional greetings. The full source dialogue/event chain still needs comparison and migration. |
| Companion first contact | `scripts/simulation/companion_campaign_content.gd` | First-contact and recruitment gates exist for eight companions, with several companion quests. This is not the same as porting their full personal quest chains or relationship stories. |
| Farm quest | `scripts/simulation/farm_wolves_quest.gd` | A 3D wolf/farm quest adaptation exists. |
| NPC identity/presentation | `data/characters/hollowmere_npcs.json`, `data/characters/legacy_named_npcs.json`, character registries and actor factory | Authored identities and visual definitions exist. Persistent campaign identity and world placement still need a shared runtime contract with the map stream. |
| Dialogue UI | `scripts/ui/campaign_dialogue_panel.gd` | A presentation panel exists. Dialogue content/conditions/consequences are still distributed through campaign content scripts. |
| World events | `scripts/simulation/simulation_event.gd` and `world_simulation.gd` | A simulation event pathway exists. The original quest and NPC systems have not all been migrated to consume it. |

## New relationship-state foundation in this branch

Added `scripts/simulation/companion_relationship_state.gd`, based on the original:

- `companionAffinity.js`
- `companionRelationships.js`
- `companionRelationshipProgression.js`
- `companionRomance.js`

It preserves separate axes for approval, familiarity, trust, friendship, romantic bond and attraction. It also carries authored presentation-dependent hard caps, companion-specific relationship styles, explicit agreements and breach responses, relationship interpretation/voice lines, idempotent conversation/event keys, bounded history and save/load support. Wren’s original shakedown, goblin-favour, goblin-resolution, personal-dialogue and parents-search affinity/disposition consequences are also migrated as keyed events.

The six companions with authored affinity/romance profiles in the source are Wren Talbot, Ser Aldric Thorne, Fenn Oakheart, Reyna Fletcher, Mirabel Quill and Brother Alden. The source's other two recruitable companions, Warlord Grukk Ironhide and Snik Fangtooth, do not have equivalent profiles in `companionAffinity.js`; this port does not invent romance profiles for them.

Important source-specific rules retained in the data:

- Wren starts at familiarity 35 and trust 25, and is the anchor companion. Her romantic and attraction caps differ by player gender presentation.
- Aldric's authored romantic/attraction caps are strongly presentation-dependent and his relationship style is exclusive, with a one-time reconciliation rule.
- Fenn, Reyna and Mirabel have open relationship styles and authored casual/FWB/group-relationship support; their attraction/romantic caps differ by character.
- Brother Alden has zero attraction caps but can form romantic bonds. His sexual exclusivity is open while romantic exclusivity is exclusive.
- Attraction, romantic bond, friendship, approval, familiarity and trust are not interchangeable. A threshold or accumulated meter is not consent.
- Relationship agreements record romantic exclusivity and sexual exclusivity separately. Breach handling preserves the different CNM, Aldric, Alden and Wren responses; Wren’s response receives her authored security value from the caller.
- Unique personal-dialogue familiarity and shared-party-day familiarity have separate source-derived caps (60 and 50 respectively).

The companion and persistent non-companion relationship models remain separate serialisable owners rather than fields on `CharacterState`. Both are attached to the authoritative `WorldSimulation` through campaign runtime stores and are included in `CampaignSimulationSnapshotBuilder` / `CampaignSimulationSnapshotRestorer`. Persistent NPC approval synchronises with `CampaignJournal` standing. Companion personal-dialogue familiarity is keyed by dialogue content (not conversation time), and shared-party familiarity advances from the simulation world clock for companions currently in the party. The UI and source-specific story hooks still need incremental runtime integration.

## Source systems still requiring port work

| Original source | Responsibility | Port status |
|---|---|---|
| `campaign2Dialogue.js` | Campaign 2 authored dialogue trees, conditional lines and choices | Partially represented by Hollowmere content, companion first-contact dialogue, the Missing Boy content-state port and the Ore Road Reopened quest-state/encounter contract (merged PR #545). Full source call-site reconciliation, generic NPC greeting routing for Hendra/Wick/Factor/envoy/Oskar/Garrick/Renn, world actor spawns, combat callbacks and shared world-effect application remain. |
| `campaign2Content.js` | Campaign 2 NPC records, opening content and authored campaign data | NPC data has been partially migrated to JSON; full content audit remains. |
| `campaign2Dialogue.js::corran_vale`, `campaign2World.js::buildSideQuestContent` | Ore Road Reopened (`ore_road_reopened`) | Source dialogue, safe-road gates, peaceful completion and two-straggler ambush quest state are implemented in PR #545. The map/combat adapter must provide two ambush cells, spawn the shared goblin actors, call the ambush resolver, and apply the returned regional prosperity effects. |
| `campaign2Content.js::campaign2GuildInvestigator` | Renn Ashby (`renn_ashby`) | Source-authored supplemental identity, Ara appearance and `guild_investigator` dialogue ID are merged in PR #546. The delayed `hidden_bodies` encounter gate and both investigation dialogue branches are implemented and merged in PR #550; the world adapter must still spawn/register Renn at the source-authored tavern-relative cell and route her interaction. |
| `campaign2Dialogue.js::offerBodyDisposalQuest`, `triggerGuildInvestigatorEncounter`, `npcDialogueTrees.guild_investigator` | Loose Ends / Hidden Bodies (`hidden_bodies`) | The one-time body-disposal choice, completed journal state, 14-day delay, Renn's hidden/exposed investigation dialogue and -5/+10 reputation consequence are implemented and merged in PR #550. The world adapter must offer Garrick's dialogue after Dray is dead, spawn/register Renn once, and route her greeting/choices. |
| `campaign2Dialogue.js::wick_hallow`, `campaign2World.js::buildSideQuestContent` | A Snatched Delivery (`stolen_delivery`) | Source quest state, Wick offer/active/completed dialogue, corpse-and-loot-gated turn-in, +15 gold / +40 XP and five-item donation (+3 Hollowmere prosperity) are implemented and merged in PR #548. The world adapter must spawn `stolen_delivery_goblin_scout`, attach `potion_health` loot, route Wick greetings and apply the prosperity effect. |
| `campaign2Dialogue.js::ironbond_envoy`, `campaign2Dialogue.js::wick_hallow` | Good for Business (`ironbond_pitch`) | Factor/Envoy dialogue, Wick's one-time first-visit pitch, persisted merchant influence, +10 envoy standing / +15 knowledge, +20 gold and +60 XP are implemented and merged in PR #548. The generic NPC dispatcher still needs to call the service greeting API. |
| `campaign2Dialogue.js::oskar_vinn`, `startOskarDuel`, `endOskarDuel` | Oskar's Wager (`oskars_wager`) | Source dialogue, 70%-health nonlethal duel completion, Oskar reset and +10 gold / +50 XP with +10/+15 reputation are implemented and merged in PR #548. The combat adapter must call the resolver after damage and before generic death handling. |
| `campaign2Dialogue.js::oskar_vinn`, `startTavernBrawl`, `endTavernBrawl` | The Tavern Brawl (`tavern_brawl`) | The five-brawler one-shot encounter contract is implemented and merged in PR #548. The adapter must supply five enemy cells and three loose-item cells, equip chairs, make Garrick/Mira/Oskar AI allies, retain Wren (`companion_wren_talbot`) in the party, and call the brawl resolver after combat. |
| `campaign2World.js::buildSideQuestContent`, `campaign2Dialogue.js::reyna_fletcher` | Grain-raiding bear encounter and Reyna's original recruitment hook | Merged to `dev` in PR #540. The map adapter must register the neutral bear as `grain_raiding_bear`; recruitment is offered only after its persistent alive/dead state becomes dead. The Tessa/dire-wolf story remains a separate optional target quest after Reyna joins. |
| `campaign2World.js::buildSideQuestContent`, `campaign2Dialogue.js::reyna_fletcher` | Grain-raiding bear encounter and Reyna's original recruitment hook | Source dialogue and no-deadline recruitment gate are implemented in open PR #540. The map adapter must register the neutral bear as `grain_raiding_bear`; recruitment is offered only after its death. The Tessa/dire-wolf story remains a separate optional target quest after Reyna joins. |
| `companionAffinity.js` | Friendship, romantic bond, attraction, caps and authored story affinity effects | Profile/state foundation added; complete affinity event table and all effects not yet ported. |
| `companionRelationships.js` | Familiarity, trust, conversation memory and clothing-boundary policy | Core relationship axes and unique conversation keys added; clothing-boundary baseline/enforcement remains unported. |
| `companionRelationshipMoments.js` | Relationship-band personal moments and camp-aware dialogue topics | All 244 authored moments across the six core companions are ported. The existing companion dialogue service offers the topic with source relationship bands, 8/12-hour cooldowns, persistent use counts and camp watch/cold pools. The separate camp-start vignette trigger remains. |
| `companionRelationshipProgression.js` | Unique dialogue, shared time, trust events and Wren-specific story consequences | Core progression is implemented: authored starts, unique-dialogue cap, shared-party day cap, idempotent trust/disposition events and Wren story events. This PR connects content-keyed dialogue progression and automatic world-day ticking. Remaining source-specific quest hooks depend on their quest ports. |
| `companionRomance.js` | Relationship interpretation, agreements, breach handling and Wren's love/desire conflict | Relationship interpretation, explicit agreement state, separate romantic/sexual exclusivity and authored breach responses are implemented in `CompanionRelationshipState`. Reconciliation/repair and Wren's authored conflict scenes remain. |
| `companionQuestChains.js` | Multi-chapter personal quests with authored resolutions and arc changes | All nine authored chapters and their dialogue/resolution data are in `data/quests/companion_quest_chains.json`. `CompanionQuestChainState` handles prior-chapter gating, party presence, supporting-character consultation, companion-decided resolutions, journal completion, relationship/affinity effects, arc state, personality growth and chapter cooldowns. The existing companion dialogue service handles chapter prompts, actor consultation, resolution choices and XP. Earlier prerequisite companion arcs, world-event triggers and major-quest cross-reactivity remain. |
| `persistentCharacterDialogueHooks.js` | Relationship memory and existing dialogue/quest bridges | Dialogue-tree-to-character mapping, one-time audience memory, Seraphine's familiarity-gated personal question and four relationship-dependent response lines, plus all three Wizard Vendetta relationship outcomes are now represented in `PersistentCharacterDialogueContent`. Actual dialogue UI/tree wiring remains. |
| `companionMajorQuestReactivity.js` | Companion responses to major campaign decisions | Not yet ported comprehensively. |
| `companionConversationMemory.js`, `persistentCharacterDialogueHooks.js` | Conversation/event memory and callbacks | Not yet ported comprehensively. |
| `persistentCharacterRelationships.js` | Persistent non-companion relationship depth | A separate state model and tests cover all authored NPC profiles, approval/standing conversion, familiarity, trust, friendship, idempotent conversations/events, history bounds and serialisation. `PersistentCharacterRelationshipStore` synchronises approval with `CampaignJournal` and is included in the authoritative campaign snapshot builder/restorer. Dialogue-tree runtime wiring remains partial. |
| `persistentCharacterCrossReactivity.js`, `ordinaryDialogueConsequences.js` | NPC-to-NPC and ordinary dialogue consequences | Not yet ported comprehensively. |
| `eventDrivenNpcSchedules.js`, `npcRoutineScheduler.js`, `civilianPersistence.js` | Schedules, persistent civilians and event-driven routine changes | Not yet ported comprehensively. |
| `companionContextualBanter.js`, `characterBanter.js`, `ambientChatterRelationships.js` | Party banter and ambient conversation | Not yet ported comprehensively. |
| `companionWorldAgency.js`, `companionDecisionAnticipation.js`, `companionObservedPersonality.js`, `companionPersonalityKnowledge.js`, `companionEvergreenPersonalityClues.js` | Companion autonomy, anticipation and learned knowledge | Not yet ported comprehensively. |

## Port sequence

1. **Relationship-state foundation — substantially implemented.** The two state owners have migration-safe serialisation and authoritative campaign snapshot integration. Continue source-by-source parity checks for edge cases and live dialogue hooks.
2. **Port Wren's opening relationship consequences.** The Ironbond choices must update Wren's approval, trust, friendship, romantic bond and attraction according to the original source tables, independently of faction/NPC reputation.
3. **Relationship progression and memory — core loop implemented.** Personal-dialogue familiarity is content-keyed and capped; shared-party familiarity advances by elapsed world day; trust/disposition events are idempotent and serialised. Continue wiring source-specific story events as their quests are ported.
4. **Romance semantics — core state rules implemented.** Relationship interpretation, explicit agreements, separate romantic/sexual exclusivity and breach handling are present. Reconciliation/repair and Wren's authored love/desire conflict scenes remain.
5. **Persistent non-companion relationships — state and save integration implemented.** Important NPCs retain familiarity, trust, friendship and (only where authored) romantic/attraction dimensions while not spawned. The state model, source roster, reputation bridge and campaign snapshot integration are present; next connect more authored dialogue trees and event consequences.
6. **Expand campaign dialogue and quest data.** Migrate the source trees branch by branch, preserving conditions, consequences, repeat dialogue and world-state memory.
7. **Port companion quest chains and reactivity.** The nine later personal-quest chapters have data-backed journal/state rules, companion dialogue prompts, actor consultation, resolution choices and XP handling. Earlier prerequisite companion arcs, world-event triggers and authored major-quest reactivity still need porting.
8. **Relationship moments — content/state port implemented.** All 244 authored personal moments are available through the shared companion dialogue service with relationship-band selection, persistent 8/12-hour cooldowns and camp watch/cold variants. The one-off camp-start vignette event remains.
9. **Port schedules, banter and autonomous world agency.** Connect these to the agreed world event/location interfaces rather than scene-specific callbacks.

## Integration boundary

Until the map stream confirms its stable location IDs, spawn contract and world-event API:

- Keep campaign state independent of map scene nodes, hex coordinates and actor instances.
- Use stable character IDs (for example `garrick_holt`, `wren_talbot`) and stable quest/event keys.
- Keep new campaign logic in campaign-owned files. Do not modify map-owned world builders or shared movement/door files without agreement.
- Treat actor scenes as presentation of a persistent campaign character, not the owner of their identity or relationship state.


## Map and spatial audit boundary

The companion document [Campaign 2 map gap audit](campaign2_gap_audit.md) owns geography, terrain, routes, settlement/site footprints, building and interior layouts, entrances, physical-object placement and spatial traversal. This campaign status document owns the behaviour/content attached to those places: character identity and persistence, dialogue branches/effects, quest state, relationships, NPC schedules, encounter behaviour and companion/world agency.

A character or quest may appear in both documents only where the distinction is explicit: the map audit records its physical anchor or spatial dependency; this document records the actor/content/runtime behaviour. The two audits should not duplicate each other's outstanding-work lists.
| `campaign2Dialogue.js::reddale_captain`, `campaign2World.js::readDiscipleNote` | The Herbalist's Secret (`disciple_exposed`) | PR #556 adds Mirella's Knowledge: Religion / Smite Evil suspicion gate, defensive response and one-time conspiracy branch, plus the evidence-item grant contract, Captain Ilsa's evidence-gated report, immediate completion, Mirella's death, source faction/NPC reputation changes and rewards. Pending validation/merge; the world adapter must route the Reddale inn journal object's `readId: disciple_note` to the grant method, persist its one-shot read state, route both Mirella and Captain Ilsa through the shared NPC dispatcher, and apply the Hollowmere security effect. The follow-up `necromancer_hunt` offer remains a separate port. |
| `campaign2Dialogue.js::reddale_captain`, `worldTime.js`, `gameEngine.js::handleLethalDamage` | The Vessel-Seeker's Crypt (`necromancer_hunt`) and The Barrow of Corvin Ashgrave (`necromancer_lichdom`) | Stacked PR #558 adds the crypt quest behind `disciple_exposed`, Captain Ilsa's offer/active dialogue, Malachar's one-time revenant revival and final-defeat rewards, and a save-persistent three-day Corvin escalation. It also ports the barrow quest gate, phylactery destroy/bind choices, source faction/region consequences, Corvin's combat parley/alliance, lich skill ranks and their melee-heal, withering and damage-reduction effects, plus the companion-fallout event. Pending CI and merge behind #556. The world adapter must supply stable `necromancer_boss` / `corvin_ashgrave_lich` actor tags and connect the physical `lich_phylactery_core` object's interaction to the shared quest dialogue service; spatial placement remains in the map stream. |
| `lichHunt.js`, `campaign2Dialogue.js::checkLichHunterEncounter`, `gameEngine.js::handleLethalDamage` | The Silver Flame's Hunt (ongoing lich consequence; no standalone quest ID) | Stacked PR #561 includes persistent crown awareness, human-kill pressure, escalating waves, source-positioned hunter spawning through the shared Ara character pipeline, automatic shared-combat encounters, save restoration for active hunter parties, wilderness patrol checks during world ticks outside the source 35-hex Hollowmere crossroads safety radius, partial respite after a defeated wave, and a permanent chapterhouse resolution. The last registered character tagged `lich_chapterhouse_defender` being killed now triggers the campaign resolution automatically, stops further hunts and awards +200 gold once; the public resolver also refuses to pay while tagged defenders remain alive or have not been registered. Regression tests cover pressure, wave retry/acknowledgement, combat resolution, easy difficulty, wilderness thresholds/stable IDs, one-shot reward and chapterhouse event routing. Latest Godot validation pending. The map stream owns the chapterhouse's physical location, layout and three defender actors; it must tag those character states `lich_chapterhouse_defender`. |
| `campaign2Dialogue.js::reddale_reeve` | Reeve Aldous Finch (`reeve_aldous_finch`) | Existing Reddale settlement placement is reused. The source-authored influence-gated greeting, 40-point offer threshold, two resolution branches and faction/NPC/merchant-influence consequences are implemented and merged in PR #552; the generic NPC dispatcher must route the Reeve's interaction. |
