# Hex-crpg secondary dialogue source-to-port ledger

**Audit date:** 2026-12-06  
**Source baseline:** `ScottENOC/Hex-crpg` commit `4de96f16889d43cae91e03832c8eb1c1b4b00e42`  
**Target reviewed:** `ScottENOC/Silverhart-Saga-3D` branch `dev` (the documentation PR base is `60eb23b9308819aac2809720bf88cde578612718`)  
**Related index:** [Hex-crpg dialogue source-file ledger](hex_crpg_dialogue_source_file_ledger.md)

This is the second-layer audit for dialogue surfaces found outside the two large Campaign 2 files and the previously inventoried companion/quest modules. It records target evidence and gaps; it is not a claim that every source line has been ported.

## Scan scope and method

- Fetched and scanned **all 212 root-level JavaScript files** in the pinned source tree.
- Marker scan included direct `showDialogue(...)` and `showMessage(...)` calls, `dialogueId`, `dialogueData`, `triggerAmbientDialogue`, speaker/conversation/banter/topic fields, labels, and literal text/line fields.
- Counts are literal source-marker counts, not unique spoken-line counts. The scan is not an AST parse and does not prove every dynamically assembled string was found.
- The tree contains 490 JavaScript files in total including subdirectories. Nested JavaScript files have not yet been included in this root-level pass.

## A. Newly verified dialogue payloads and target comparison

| Source module | Source evidence | Target evidence | Assessment |
|---|---|---|---|
| `companionQuestChains.js` | Nine authored personal-quest chapters for Aldric, Mirabel, Fenn, Reyna and Alden. | `data/quests/companion_quest_chains.json`, `CompanionQuestChainState`, `CompanionCampaignDialogueService`. | **Content payload ported exactly; integration/branch coverage partial.** All 9 chapter IDs match. A comparison of the source chapter payload found 63/63 long authored intro/actor/reckoning/resolution-line strings exactly in target JSON. 36/40 source `label:` strings are in the JSON; the four absent labels are generic interaction-stage labels (`What do you want from this?`, `We will see it through.`, `Stay with them a while.`, `Not yet.`). The target service replaces these with a simpler start/consult/resolve prompt flow, so exact stage-text and interaction parity is not established. Existing `test_companion_quest_chain_state.gd` checks the 9-chapter catalogue and one Aldric chapter's prerequisites, consultation, companion-decides outcome, relationship effects, cooldown and save/load. It does not branch-test all nine chapters or the in-world actor routes. |
| `companionProgression.js` | Three direct dialogue calls in Brother Alden's Northwatch recruitment/party-state conversation. | `CompanionCampaignContent` and `CompanionCampaignDialogueService`; the target contains the source's distinctive “posted here to help hold the wall” passage. | **Partial mapping confirmed.** Recruitment content exists; separately verify all three source states (not yet recruitable, already in party, post-battle offer), options, and route tests. |
| `companionRelationshipProgression.js` | One direct Wren dialogue call plus Wren's remembered promise/search dialogue and relationship progression hooks. | Wren parents-investigation service and companion relationship state; three of five longer source strings checked were exact matches in the candidate target files. | **Partial.** The broader Wren parents quest is present, but the reminder/promise prompt and its trigger/idempotency need explicit source-to-target coverage. |
| `companionWorldAgency.js` | Alternative companion recruitment/stage wrapper for Reyna, Mirabel, Fenn and Alden; one direct dialogue call, stage-specific text and recruitment gates. | Companion first-contact/recruitment content and the shared companion campaign dialogue service exist. | **Partial / unproven parity.** The target has a recruitment framework, but no stage-by-stage mapping of the source's alternative world-agency states, travel stages, herb gate and party-entry effects has been established. |
| `companionRomance.js` | Six direct dialogue calls; Wren's love/attraction mismatch, commitment, pause and relationship-conflict branches, plus authored companion relationship voice lines. | Target companion relationship state stores romantic bond, attraction caps and relationship agreements; relationship-moment and campaign dialogue systems exist. | **Dialogue gap.** The relationship model is not proof of the source's authored romance scenes. No matching target romance conversation/service or exact scene text was found in the reviewed target files. |
| `companionRelationships.js` | One direct dialogue call for dynamic clothing/body-boundary feedback. | Target companion relationship state and shared dialogue UI. | **Unreconciled content.** State/UI foundations exist, but the source boundary wording, trigger conditions, repeat behaviour and effects have not been mapped to a target method/test. |
| `ordinaryDialogueConsequences.js` | Authored public/whisper/deferred companion reactions to ordinary quest and faction choices; six longer reaction strings and multiple speaker/topic records. | Persistent-character dialogue and companion major-quest reactivity services are present. | **No direct source-line mapping established.** Candidate target services do not contain the checked source reaction strings. Reconcile event IDs, companion selection, privacy channel, queue/expiry, response choices and outcome effects. |
| `partyConversationDynamics.js` | Authored companion reactions to Queen Seraphine governance choices, player voice/expertise interjections, public/whisper/deferred channels; 38 longer literal strings in the marker scan. | Shared conversation controller/presentation and relationship systems. | **Dialogue gap / inventory-only.** A UI controller is not the content or selector. No exact source reaction mapping was found in the reviewed target content services. |
| `seraphineArc.js` | Three sequential Queen governance chapters, six counsellor consultations, nine policy outcomes, companion reactions/review, and post-arc alignment; 16 optional-chain dialogue invocations and 45 labelled options. | `PersistentCharacterDialogueContent` has Queen baseline topics, manor, wizard-evidence and Chancellor-tunnel conversations, but no equivalent three-chapter governance quest chain or matching counsel/decision/alignment routes. | **Partial baseline only; governance arc unported/unverified.** Branch-by-branch matrix, gates, all nine mechanical outcomes, companion deltas, target registry/test comparison and port acceptance checklist: [Seraphine governance arc audit](hex_crpg_seraphine_governance_arc_audit.md). Also see the [optional-call ledger](hex_crpg_optional_dialogue_callsite_ledger.md). |
| `partyConversationRollout.js` | Authored cross-companion reactions to quest resolutions; 14 longer literal strings in the marker scan. | Companion major-quest reactivity content exists for a narrower story surface. | **Partial at most; no complete mapping.** Do not treat the Corvin/Vessel-Seeker reactivity service as coverage for all rollout keys. |
| `fashionMarket.js` | Five direct vendor dialogue calls for stock, tailoring/armour commissions, opening hours and commerce restrictions; named staff include Sera Pell, Ilyra Vane, Maela Darr and Garran Kest. | Target has `CampaignMerchantService` and `campaign2_merchants.json`, but the reviewed merchant data covers Bone Trader/Del Ashworth and does not contain these fashion vendors, IDs or lines. | **Unported dialogue surface.** The target merchant framework is reusable, but this vendor dialogue and staff roster have not been ported. |
| `wildernessIncidents.js` + `wildernessConsequences.js` | Dynamic roadside incident descriptions and choices (broken cart, abandoned camp, tracks, injured traveller, poacher cache, roadside grave, lost child, stranded merchant); one direct dialogue call in each module. | Target has wilderness resource and creature-spawn systems, but no wilderness incident service/data file or corresponding incident tests were found in the reviewed tree. | **Unported feature/dialogue surface.** This is more than ambient chatter: it includes persistent incidents, choices, faction-dependent options, physical evidence and world consequences. |
| `roadsideWorldTextureV2.js` | One dialogue presentation call for roadside-world incident/texture interactions. | No direct target incident-content equivalent identified. | **Needs source/target route mapping.** Check whether its remaining responsibilities are superseded by the new wilderness incident system or are a separate source interaction. |

## B. Additional keyed, ambient and relationship content

| Source module | Source evidence | Target evidence | Assessment |
|---|---|---|---|
| `dialogue.js` | 16 keyed `dialogueData` entries; all are arena/lobby narration or fighter entrances. | No arena dialogue catalogue or equivalent target mode found in the reviewed target tree. | **Separate arena content surface.** Keep distinct from Campaign 2 NPC dialogue; decide whether arena content is in the port scope. |
| `characterBanter.js` | 27 banter markers, 50 speaker markers and 37 literal text/line fields; authored party exchanges. | `CampCompanionDialogueService` supports pair exchanges and has broad pair-coverage tests in `test_camp_companion_dialogue.gd`. | **Partial.** Target camp dialogue exists, but source pair/topic/line parity and the source selector's contexts are not yet reconciled. |
| `companionContextualBanter.js` | Context-triggered companion banter pool (23 banter markers). | Camp companion dialogue and ambient systems. | **Partial / unproven.** Map source contexts and line pools against target camp and world-event triggers. |
| `companionTriadConversations.js` | Three-person conversation pools (10 conversation markers and authored choice/text fields). | Target camp service currently demonstrates pair exchanges; no triad equivalent/test was found. | **Unported or not evidenced.** Pair dialogue must not be counted as triad coverage. |
| `companionPersonalityConversations.js` | Personality-topic conversations and 12 labelled choices. | `CompanionEvergreenDialogueService`. | **Partial.** Map all topic IDs, character-specific variants, gates, cooldowns and effects. |
| `otherCompanionEvergreenDialogue.js`, `wrenAldricEvergreenDialogue.js` | Evergreen topic pools for non-Wren companions and Wren/Aldric. | `CompanionEvergreenDialogueService`. | **Partial.** Service exists; verify all source topics and per-character branches, not just service availability. |
| `companionRelationshipMoments.js` | Five dialogue IDs and eight conversation markers for relationship moments. | `CompanionRelationshipMomentContent` and `CompanionRelationshipMomentService`. | **Partial.** Target content/service exist; reconcile pool-by-pool and test cooldown/use history/save-load. |
| `companionPhysicalAffection.js` | Player-to-companion gesture topics (hug, hand-holding, kiss) with camp, friendship, romance and boundary gates; source unit tests cover all six companions. | Target relationship state stores romance/agreements, and camp pair dialogue exists; no equivalent player-companion gesture-topic service or presentation test found. | **Unported interaction surface.** Relationship axes and pair banter do not implement player-initiated affection options. |
| `companionMajorQuestReactivity.js` | Two direct dialogue calls for major quest reactions. | `CompanionMajorQuestReactivityContent`. | **Partial.** Target file exists; verify every source event key and reaction. |
| `persistentCharacterCrossReactivity.js` | Authored cross-character reactions, speaker lines and labels. | Persistent-character/companion reactivity foundations. | **Unreconciled.** No complete event-key and reaction mapping established. |
| `persistentCharacterDialogueHooks.js` | One direct dialogue call plus dialogue-ID hooks and topic metadata. | `PersistentCharacterDialogueContent` and persistent-character relationship state. | **Partial / unproven.** Map each hook to an actual target event and dialogue outcome. |
| `ambientChatterExpansion.js`, `ambientChatterPersonality.js`, `ambientChatterRelationships.js` | Ambient conversation selection layers with personality/relationship context. | `AmbientChatter` selector and campaign ambient presentation. | **Mechanics partly represented; content parity unproven.** Separate selection/cooldown rules from source text pools. |
| `dialogueHearing.js` | Hearing-volume, audibility and speech-bubble routing; speaker/text are supplied dynamically. | Campaign ambient presenter and shared world/presentation systems. | **Mechanics mapping only.** The presenter does not prove source hearing-radius, privacy or overhearing parity. |

## C. Dialogue references and support files (not additional authored dialogue counts)

These files contain dialogue IDs, route hooks, generic messages or UI presentation. They are required to follow registrations and call paths, but their marker counts must not be added to authored spoken-line totals.

- `campaign2Content.js`: 76 `dialogueId` references in NPC/companion definitions; this is primarily a roster/registration index. Follow every ID to its owning content tree and verify the target actor registration.
- `npcBuilder.js`: three `dialogueId` references; NPC construction/routing dependency.
- `identityPresentation.js`: reads `dialogueData` and calls `triggerAmbientDialogue` for pronoun-aware presentation; not the owner of the keyed lines.
- `npcReliability.js`, `wildernessLivingWorld.js`, `worldPulse.js`, `worldTime.js`, and `leverage.js`: dialogue/event references or selection support; no separate authored conversation payload was established in this pass.
- `gameEngine.js`: six direct dialogue calls. One is the Campaign 2 Chief Skarnub assassination prompt; the others are Arena Announcer/shopkeeper/mercenary recruiter, arena flavour fallback and generic fallback. The file also contains 198 `showMessage` calls, most of which are action/system notifications and must not be counted as dialogue.
- `ui.js`: two direct dialogue calls; one is the generic skill-point-pool selection prompt. The rest of the file is interaction UI and message-log plumbing.
- `crafting.js`: two Rune Forge object-interaction prompts; not ordinary NPC conversation, but still a source interaction surface.
- `partyInventory.js`: one dynamic storage-chest description/choice prompt; object-interaction dialogue.
- `companionAffinity.js`, `companionConversationMemory.js`, `companionDecisionAnticipation.js`, `companionObservedPersonality.js`, `companionPersonalityKnowledge.js`, `companionEvergreenPersonalityClues.js`, `companionFashionPreferences.js`, `companionRelationshipProgression.js`, and `companionWorldAgency.js`: state, knowledge, selection, eligibility and progression dependencies. Their authored text/choice payloads are tracked in sections A/B where present. `companionDecisionAnticipation.js` also adds a pre-decision companion-review action; `companionFashionPreferences.js` contains outfit-opinion rules, not a standalone dialogue tree.
- `disguiseDialogueSystem.js`, `disguiseSelfRoster.js`, and `disguiseSelfSystem.js`: disguise state and response/identity mechanics; the marker scan did not establish a separate complete spoken-content pool.
- `espionageQuests.js`, `lichHunt.js`, `ironbondArc.js`, and other `showMessage`-only modules: quest/system narration and notifications; inspect each message where it represents an in-world note or authored narrative, but do not equate every message-log notification with dialogue.

## D. Immediate reconciliation priorities

1. **High:** finish all nine `companionQuestChains.js` chapter routes and branch tests; current target data text is exact, but only Aldric has a focused state test.
1a. **High:** port Queen Seraphine's three-chapter governance arc (`seraphineArc.js`), including six counsellor routes, policy outcomes, companion reactions and final alignment; current target Queen topics are only a partial overlap.
2. **High:** decide and port the missing Wren romance conversation scenes and the companion relationship-boundary dialogue, or explicitly defer them.
3. **High:** map `ordinaryDialogueConsequences.js`, `partyConversationDynamics.js` and `partyConversationRollout.js` by event key, companion, delivery channel, response and effect.
4. **Medium:** port or defer the fashion-market vendor conversations and persistent roadside incidents, including their state/evidence/consequence rules.
5. **Medium:** reconcile the source ambient/banter/triad pools against target camp, evergreen and ambient services.
6. **Medium:** follow every `campaign2Content.js` `dialogueId` and `gameEngine.js` campaign interaction to its owning source/target route.
7. **Later:** scan the remaining 278 nested JavaScript files and follow dynamically loaded modules not covered by the root-level scan.

No aggregate completion percentage is claimed. A target state model, UI presenter, or service with a similar name is not evidence that the source's authored dialogue and branches have been ported.


## E. Source-side regression coverage at the pinned Hex-crpg commit

The source repository has focused tests for many of these modules. These tests define behaviour that the target port must preserve; their existence does **not** count as target validation.

| Source test | Behaviour it protects |
|---|---|
| `tests-unit/companion-quest-chains.test.js` | All nine chapters, predecessor/consultation flow, direct and companion-decides outcomes, chapter-three unlock, option decoration. |
| `tests-unit/companion-world-agency.test.js` | Deferred recruitment locations/stages for Reyna, Mirabel, Fenn and Alden; persistence, idempotency and Fenn's three-herb gate. |
| `tests-unit/party-conversation-dynamics.test.js` | Behavioural evidence, party expertise, player voice, privacy channels, deferred reaction queue and Queen policy reactions. |
| `tests-unit/party-conversation-rollout.test.js` | Quest-outcome registry, backfill, cross-companion reactions and ordinary dialogue opt-in. |
| `tests-unit/ordinary-dialogue-consequences.test.js` | Choice metadata, idempotency, failed-action suppression, companion follow-up, nested scene context and expertise routes. |
| `tests-unit/persistent-character-cross-reactivity.test.js` | Seraphine/Thessaly/Adelram/Petra/Ilsa cross-character network, dialogue option gates and idempotent friendship-only effects. |
| `tests-unit/companion-triad-conversations.test.js` | Triad scene eligibility, stationary/combat gates, genuine player choices, witnessed behaviour, once-only resolution and all fifteen companion pairs. |
| `tests-unit/companion-contextual-banter.test.js` | Context queues for injury, camp ambush, tent, watch, rain, return-home, strain/reconciliation and once-only consumption. |
| `tests-unit/companion-relationship-moments.test.js` | Authored relationship pools for six core companions, relationship bands and camp/watch/shelter context. |
| `tests-unit/companion-physical-affection.test.js` | Hug/kiss/hand-holding eligibility, camp gating, romance agreements and Wren/Alden-specific boundaries. |
| `tests-unit/companion-fashion-preferences.test.js` | Companion-specific outfit opinions, transparency/colour preferences and temporary attraction effects. |
| `tests/companion-romance-foundation.spec.js` | Wren's love/desire-conflict dialogue, orientations, relationship styles and agreement breach outcomes. |
| `tests/companion-relationship-progression.spec.js` | Familiarity/trust progression, unique conversation rewards and idempotent event keys. |
| `tests/wilderness-incidents.spec.js` | Persistent incident save state, discovery, broken-cart follow-up, traveller outcomes and expiry. |
| `tests/roadside-world-texture-v2.spec.js` | Five deterministic roadside micro-locations, one-time searches and flavour-only cairn behaviour. |
| `tests/reactive-ambient-chatter.spec.js` and `tests/ambient-chatter-personality.spec.js` | Hundreds of authored ambient exchanges, social-role eligibility, relationship context, state-reactive topics and repeat suppression. |
| `tests/character-banter.spec.js` | Multi-line party exchanges, once-only barks, condition gating, cadence and save/load persistence. |
| `tests/companion-clothing-boundaries.spec.js` | Familiarity/trust gates for companion-directed clothing changes and opacity boundaries. |

### Target-side evidence currently available

- `tests/test_companion_quest_chain_state.gd` confirms the nine-chapter catalogue but exercises the state/consult/resolve path with Aldric only. It does not yet mirror the source's all-nine chapter tests or the complete actor/reckoning presentation.
- `tests/test_camp_companion_dialogue.gd` gives useful target coverage for pair exchanges, authored camp banter, morning routines and the companion roster. It is not evidence of source triad-scene parity or all contextual-banter triggers.
- `tests/test_companion_relationship_state.gd` covers relationship axes, attraction caps, romance agreements and save/load. It does not cover the source's full Wren romance dialogue branches, physical-affection topic presentation or source relationship-conversation payloads.
- `tests/test_companion_evergreen_dialogue_service.gd`, `tests/test_persistent_character_dialogue_content.gd` and `tests/test_persistent_character_relationship_state.gd` cover target services/state, but need source key-by-key comparison before they can close the source inventory rows.
- The target tree has `tests/test_campaign_merchant_service.gd` for its current merchant framework, but the tested target merchant data does not include the source fashion-market staff or dialogue.
- Target wilderness tests currently cover resource visuals and creature spawning; no incident-equivalent test/service was found.

This source/target test distinction is important: a comprehensive source regression suite tells us exactly what behaviour exists in Hex-crpg. The port audit still needs matching target coverage for each behaviour that is retained.


## F. Nested source-tree follow-up

The recursive source tree has 278 JavaScript files in subdirectories: 18 utility/performance scripts, 53 unit-test files, 206 browser-test files and one vendor file. The 18 utility/performance scripts were checked for dialogue APIs and content markers; none contained a separate authored dialogue payload (one star-fort simulation helper mentions dialogue but does not call a dialogue API or define a conversation pool).

A filename-based inventory identified 63 test files relevant to dialogue, companions, relationships, ambient chatter, NPC dialogue or quests. Focused source tests from that set were inspected for the behaviours listed in section E. This is not a complete content scan of all 259 nested test files; tests are evidence about source behaviour, not dialogue payload modules. No additional root-level inventory changes were needed from the utility-script pass.


## G. Deeper Campaign 2 world-call mapping

The separate [34-row `campaign2World.js` ledger](campaign2_world_dialogue_callsite_ledger.md) now has a stronger target trace:

- **Chief Skarnub gift response:** exact source sentence is `GoblinThreatCampaignContent.GIFT_RESPONSE`. The 60-gold one-time gift records the relationship event and unlocks alliance; `tests/test_goblin_threat_campaign_content.gd` covers it.
- **Thieves' Guild tunnel junction:** `Campaign2TunnelInteractionContent.junction_prompt` preserves the exact junction body and builds live destination/return choices. `tests/test_campaign2_tunnel_interaction_content.gd`, `test_campaign2_tunnel_network.gd` and `test_campaign2_tunnel_network_runtime.gd` cover the content, graph and travel behaviour.
- **Corvin's phylactery core:** `CampaignLocalQuestDialogueService.dialogue_for_world_object` routes the stable object ID to `NecromancerHuntQuestContent.dialogue_for_phylactery_core`. Active/spent text, three choices, skill grants, faction effects, region-security change and lich flags match the source. The target boss-runtime test checks that the physical core is present, but a focused test for the dialogue choice branches/effects was not found.
- **Goblin scout note:** the full source text is preserved in `GoblinThreatFollowupContent.SCOUT_NOTE_TEXT`, but the live object click routes to `ReddaleWatchQuestContent.dialogue_for_goblin_scout_note`, which displays a summary. The target test verifies the click route, one-time flag and security consequence, not the full text. This is a concrete route/content mismatch to resolve.
- **Vampire grave:** target physical presentation preserves the source-described sheep carcass, throat punctures, fang and buried journal at the canonical coordinate. Its test verifies visuals/stream ownership only; the source read text, fang pickup and follow-up item interaction remain unported.
- **Abandoned-house journal:** target encounter service offers a journal-read action, but the source's Knowledge: Religion and ordinary-knowledge text variants are absent.
- **Disciple note:** target evidence-item acquisition exists, but the source folded-letter text is absent from the active world-object route.

These examples show why the call-site ledger distinguishes exact text, interaction route, effects, and regression tests. A physical prop or a related quest service alone does not close a dialogue row.


## G. Focused follow-up: romance and fashion-market gaps

The source files and target merchant/relationship services were re-opened for a direct comparison after the wider root-file scan.

### Wren romance dialogue (companionRomance.js)

- Source contains six direct showDialogue(...) call-sites. The reviewed Wren path includes the love/attraction mismatch conversation, the secure versus insecure breakup response, a commitment choice, a strained-mismatch branch, and a defer/uncertain branch. The source changes relationship agreement/state as the player responds; these are not merely flavour lines.
- Target CompanionRelationshipState and test_companion_relationship_state.gd cover relationship axes, attraction caps, romantic bond/agreement state and persistence. The target tree has no dedicated romance conversation service, Wren mismatch/commitment scene content, or dialogue branch test corresponding to those six calls.
- **Conclusion: source romance conversation content remains unported/unverified.** Existing relationship-state parity must not close this row. A future port needs the authored dialogue, state transitions, all three major player paths (accept the mismatch, end it, defer), and idempotent/save-load tests.

### Silverhart fashion market (fashionMarket.js)

- Source has four named staff NPCs: Sera Pell (garment seller), Ilyra Vane (master tailor), Maela Darr (armourer), and Garran Kest (master armourer). The module installs five dialogue-tree keys: silverhart_clothier, silverhart_fashion_stock, silverhart_tailor, silverhart_armour_stock, and silverhart_armourer.
- The dialogue distinguishes commerce shunning, shop/workshop closed hours, daily stock, bespoke garment/armour commissions, pending/ready commissions, and the player returning later. The same source module owns daily seeded colour/opacity/metal variants and delayed commission state, so porting only the opening lines would not reproduce the vendor interaction.
- Target campaign2_merchants.json currently defines eight merchant entries (Bone Trader, Del Ashworth/Tessa, Wick Hallow, Nella Brook, Perrin Vance and Hollis Vane). It contains none of the four fashion-market staff or five fashion dialogue IDs. CampaignMerchantService supports static item lists and purchases; it does not implement source daily variants, opacity/colour selection, bespoke design, or delayed commissions. test_campaign_merchant_service.gd tests current static merchant stock and purchase transactions only.
- **Conclusion: fashion-market dialogue and its associated stock/commission interaction remain unported.** Reusing the merchant service may be useful for the basic purchase transaction, but it is not a port of the source fashion-market feature.

These are independently confirmed gaps, not just files awaiting a generic scan. They should remain explicit port candidates rather than being counted as covered by the target relationship-state or merchant foundations.


## Focused follow-up: Queen Seraphine governance arc — 2026-12-06

The source module and its source regression suite were fetched at the pinned commit and compared with the target Queen content, quest registry/service, faction simulation and focused tests. The new [Seraphine governance arc audit](hex_crpg_seraphine_governance_arc_audit.md) records:

- all three stable chapter IDs, their sequential order, first-chapter Ironbond gate and 12-hour inter-chapter cooldown;
- all six named counsellor dialogue-tree hooks and the two-consultation completion gate;
- all nine policy outcome IDs, their restraint/centralisation/confidence deltas, faction/region effects and companion approval deltas;
- the Queen-decides path, cumulative political posture and final alignment branches;
- the existing Queen baseline content and reusable target infrastructure, while distinguishing these from an actual port;
- source-test limitations and target-side missing coverage, plus a concrete acceptance checklist.

The target registry currently asserts 37 registered quest modules and contains no `seraphine_crown_and_company`, `seraphine_border_decree` or `seraphine_what_crown_may_hide` definitions. The target Queen test covers the existing baseline audience/manor/evidence/tunnel interactions, not the governance chain. The generic quest and faction services are reusable foundations, not feature parity.

One additional test-quality finding: the source Seraphine test exercises only a subset of the nine explicit policy outcomes; its `adjustRegionStat` and companion-relationship callbacks are stubs. A port should have target-side table-driven assertions for all nine policy outcomes and their real campaign effects.


## Focused follow-up: party conversation dynamics and reaction rollout — 2026-12-06

The source `partyConversationDynamics.js` and `partyConversationRollout.js`, plus their 16- and 9-test source suites, were compared with the target quest registry, hunt reactivity content and focused target test.

- The source rollout contains **20 quest IDs and 80 outcome specifications**, plus **10 outcome-specific cross-companion reaction routes**. It separately tracks delegated choice versus effective policy.
- The source dynamics layer adds player-choice behavioural memory, option variants, party expertise selection, companion-specific public/whisper/defer tendencies, hearing/privacy/overhearing, and a persistent private follow-up queue.
- Source Seraphine policy choices are tagged for player-behaviour history; six outcomes have authored companion reactions. This is distinct from the nine policy approval deltas in the governance arc itself.
- Target has a real, tested Vessel-Seeker completion-reactivity slice and six-companion counsel content across hunt/lich/parley stages. Its target test asserts relationship/affinity deltas, witness recording and idempotency.
- The target slice does not establish the general 20-quest/80-outcome rollout or the privacy-aware party conversation system. The focused target test does not exercise the counsel menu/line builders or prove their in-world presentation route.

The [party conversation dynamics and reaction audit](hex_crpg_party_conversation_reactivity_audit.md) contains the complete 20-quest outcome catalogue, ten cross-reaction mapping, target evidence, test comparison and acceptance checklist. Treat the existing Vessel-Seeker work as a reusable vertical slice, not as proof that the general source system has been ported.
