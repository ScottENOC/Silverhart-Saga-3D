# Hex-crpg dialogue source-file ledger

**Audit date:** 2026-12-06  
**Source:** [ScottENOC/Hex-crpg](https://github.com/ScottENOC/Hex-crpg) `main` at `4de96f16889d43cae91e03832c8eb1c1b4b00e42`  
**Target:** [ScottENOC/Silverhart-Saga-3D](https://github.com/ScottENOC/Silverhart-Saga-3D) `dev` at `60eb23b9308819aac2809720bf88cde578612718` (includes merged PR #752)  
**Purpose:** file-level inventory of source files that contain authored dialogue, dialogue selection, companion conversations, or dialogue-triggered narrative consequences. This is the navigation/index layer; detailed branch parity remains in the call-site and quest ledgers.

## How this ledger is meant to work

This file answers **which source files must be audited**. It does not claim every line or branch in them has been mapped. The full root-level scan and source-to-target findings for secondary modules are recorded in [the secondary dialogue port ledger](hex_crpg_secondary_dialogue_port_ledger.md).

Use the following statuses:

- `ported_partial` — a corresponding target implementation exists for some of the source material, but full source branch/effect parity is not demonstrated.
- `ported_chapter_branch_tested` — the named chapter's target content and consequential choices have focused regression coverage; this does not certify unrelated dialogue in the same source file or full in-world presentation.
- `inventory_only` — source file is identified as dialogue-bearing, but no complete target mapping has been established.
- `needs_scope_review` — the file can affect dialogue selection or consequences, but its authored spoken content versus supporting logic still needs classification.

A source file can contain several independent dialogue trees. Do not mark the whole file complete because one quest or character within it has been ported. Update the status only with target file(s), tests, and the exact covered functions/keys. The source baseline is pinned; if Hex-crpg changes, refresh the inventory rather than silently moving the baseline.

## A. Main NPC dialogue and keyed dialogue

| Hex-crpg source file | Dialogue surface | Current Silverhart target evidence | Status / remaining audit |
|---|---|---|---|
| `campaign2Dialogue.js` | Main Campaign 2 NPC conversation trees; 376 direct `showDialogue` call-sites and 570 `label:` choice declarations in the pinned source scan; includes quest gates and world consequences | `scripts/quests/campaign_local_quest_dialogue_service.gd`, `scripts/simulation/companion_campaign_dialogue_service.gd`, persistent-character dialogue services, NPC interaction dispatcher and quest-specific services | `ported_partial`. The 376-row [call-site ledger](campaign2_dialogue_callsite_ledger.md) remains the authoritative per-call-site checklist; most rows still need explicit mapping and branch evidence. |
| `campaign2World.js` | Scripted world/prop/journal dialogue, bribe responses, phylactery interactions and other quest/world scenes; 34 direct `showDialogue` calls in addition to the central 376 | `scripts/quests/campaign_local_quest_dialogue_service.gd`, `scripts/simulation/necromancer_hunt_quest_content.gd`, Reddale Watch and other quest content | `ported_partial`. The separate [world call-site ledger](campaign2_world_dialogue_callsite_ledger.md) tracks all 34; phylactery text/options are mapped, scout-note/disciple routes are found, and the remaining routes/effects are open. |
| `dialogue.js` | 16 keyed/static dialogue entries, including one-off or event dialogue | Shared campaign conversation presentation and various quest/event services | `inventory_only`. Add a key-by-key ledger; do not assume the 376 `showDialogue` rows include these entries. |
| `dialogueHearing.js` | Dialogue audibility/hearing and interaction-adjacent behaviour; may gate which dialogue can be heard | Target interaction/presentation systems | `needs_scope_review`. Separate authored text from hearing/range mechanics. |
| `disguiseDialogueSystem.js` | Disguise-related dialogue behaviour and reactions | Disguise/identity systems and campaign dialogue services | `needs_scope_review`. Inventory every authored line, identity check and reaction; do not count mechanical UI strings as NPC conversation without checking. |
| `ordinaryDialogueConsequences.js` | Consequences of ordinary dialogue choices; persistent state and follow-up reactions | `PersistentCharacterDialogueContent`, campaign journal and typed world-effect services | `ported_partial`. Audit each source hook/effect and prove the target dispatcher applies it. |
| `persistentCharacterDialogueHooks.js` | Event hooks that add or change persistent-character conversations | `PersistentCharacterDialogueContent`, persistent-character dialogue service and relationship state | `ported_partial`. Map each hook, gate, repeat rule and effect; static content presence is insufficient. |

## B. Companion dialogue, relationships, banter and evergreen conversations

| Hex-crpg source file | Dialogue surface | Current Silverhart target evidence | Status / remaining audit |
|---|---|---|---|
| `companionQuestChains.js` | Nine companion quest chapters, authored scenes, choices and resolutions | `data/quests/companion_quest_chains.json`, `CompanionQuestChainState`, `CompanionCampaignDialogueService` | `ported_partial`: all nine chapter IDs and 63/63 checked authored text strings match the target JSON; the four generic stage labels are replaced by simplified target prompts. Current state tests cover one Aldric chapter, not every chapter's branches or in-world actor route. See the [secondary port ledger](hex_crpg_secondary_dialogue_port_ledger.md). |
| `companionRelationshipMoments.js` | Repeatable relationship, camp, watch, weather and affection dialogue pools | `companion_relationship_moment_content.gd` and relationship/camp selection services | `ported_partial`. Audit each companion's pools, selector eligibility, cooldowns and save/load. |
| `companionRelationships.js` | Relationship dialogue state, thresholds and relationship-triggered responses | Companion relationship state and dialogue services | `ported_partial`. Verify threshold parity and all dialogue-facing consequences. |
| `companionAffinity.js` | Affinity/attraction state that gates or changes conversations | Companion relationship/affinity state | `needs_scope_review`. Mostly supporting state; enumerate any direct spoken content separately. |
| `companionRomance.js` | Romance conversations, conflict scenes, choice branches and relationship outcomes | Companion relationship state stores attraction/romantic bond and agreements; no matching authored romance conversation service found | `inventory_only` for the authored scenes. The relationship model is not proof that Wren's source conflict/commitment scenes have been ported. |
| `companionPersonalityConversations.js` | Repeatable personality topics and character-specific authored responses | Companion campaign dialogue service / personality data | `ported_partial`. Reconcile topic registrations and every character's variants. |
| `companionEvergreenPersonalityClues.js` | Persistent personality clues surfaced through conversation | Personality-knowledge state and companion dialogue services | `inventory_only`. Trace all topic sources, eligibility and effects. |
| `companionConversationMemory.js` | Conversation memory, prior-topic tracking and repeat/cooldown behaviour | Companion runtime/campaign state | `needs_scope_review`. Separate storage mechanics from the authored conversation inventory. |
| `companionContextualBanter.js` | Context-triggered companion lines and pair exchanges | Camp and companion dialogue services | `ported_partial`. Map all pairings and world-event triggers, not just existing Wren/Aldric exchanges. |
| `companionTriadConversations.js` | Three-person companion conversations | No complete target mapping established | `inventory_only`. |
| `partyConversationDynamics.js` | Player voice, party expertise, companion interjections and deferred private conversations | Party/camp dialogue presentation and conversation services | `inventory_only`. Scan confirms authored speaker/conversation records; map selector gates and every outcome. |
| `partyConversationRollout.js` | Companion reactions across authored campaign outcomes | Campaign dialogue and companion reaction services | `inventory_only`. Map all event keys and speaker variants; do not assume rollout logic equals content parity. |


| `otherCompanionEvergreenDialogue.js` | Evergreen topics for companions other than Wren | Companion dialogue service and companion-specific content | `ported_partial`. Reconcile character/topic by character/topic. |
| `wrenAldricEvergreenDialogue.js` | Wren and Aldric repeatable conversation-memory topics | Wren/Aldric companion dialogue services | `ported_partial`. Wren's Crown aftermath and other topic coverage must be reconciled against merged #748/#749/#752 work; remaining evergreen topics are not assumed complete. |
| `wrenCharacterArc.js` | Wren's character-development talk topics and state evolution | Wren character-arc state and companion campaign dialogue service | `ported_partial`. Verify all original prompts, variants and idempotent state effects. |
| `wrenParentsInvestigation.js` | Wren's parents investigation, evidence dialogue and resolutions | Wren quest content and campaign dialogue services | `ported_partial`; merged #748. Recheck exact line/branch parity and live world interaction separately. |
| `wrenPriceOfSilence.js` | Wren's Reddale investigation, evidence gates and resolutions | Wren quest content and campaign dialogue services | `ported_partial`; merged before this audit refresh. Stealth remains a documented auto-success placeholder; do not count physical infiltration parity. |
| `wrenCrownQuietHand.js` | Wren's Crown archive investigation, Queen's authorisation, Elspeth Vane confrontation and final decisions; 18 optional-chain dialogue invocations | Wren Crown chapter and local NPC dialogue routes | `ported_chapter_branch_tested` for the chapter content in merged PR #752. Continue to verify live actor availability and presentation; unrelated Wren evergreen dialogue in other files remains open. Optional calls are included in the [optional-call ledger](hex_crpg_optional_dialogue_callsite_ledger.md). |


## C. Ambient, personality and persistent-character conversation pools

| Hex-crpg source file | Dialogue surface | Current Silverhart target evidence | Status / remaining audit |
|---|---|---|---|
| `ambientChatterExpansion.js` | Ambient NPC/party chatter pools | No complete source-to-target line map | `inventory_only`. |
| `ambientChatterPersonality.js` | Personality-weighted ambient chatter | Personality/companion state foundations | `inventory_only`. |
| `ambientChatterRelationships.js` | Relationship-sensitive ambient chatter | Relationship state foundations | `inventory_only`. |

| `persistentCharacterRelationships.js` | Persistent NPC relationship state and conversation consequences | Persistent relationship state | `needs_scope_review`. Audit authored dialogue separately from relationship mechanics. |
| `persistentCharacterCrossReactivity.js` | Cross-character reactions to persistent NPC/companion events | Persistent-character dialogue content and relationship state | `inventory_only`. Source scan confirms authored reaction text/labels; no complete source event/reaction mapping established. |
| `companionMajorQuestReactivity.js` | Companion reactions to major campaign events | `companion_major_quest_reactivity_content.gd` | `ported_partial`. Verify each companion and each event stage. |

## D. Character- and quest-specific authored dialogue modules

These files are dialogue-bearing source modules in addition to the central tree. The target status is deliberately conservative: a corresponding quest resource or a source ID match is not sufficient evidence that the dialogue branches are ported.

| Hex-crpg source file | Character / subject | Target evidence / status |
|---|---|---|
| `aelwenLivingAccord.js` | Queen Aelwen's Living Accord | `ported_partial`; target chapter/content exists, branch parity and runtime route remain to be evidenced. |
| `adelramCathedralShepherd.js` | High Cleric Adelram's persistent-character dialogue | `inventory_only`; source scan confirms labelled dialogue, but target branch mapping is not yet established. |
| `aldenUncounted.js` | Brother Alden's Uncounted | `ported_partial`; merged quest content; verify all source dialogue and in-world triggers. |
| `aldricIndependentRecruitment.js` | Aldric captive/recruitment dialogue and outcomes | `ported_partial`; recruitment path exists, audit captive lifecycle and all player outcomes. |
| `aldricMeasureOfOath.js` | Aldric's Measure of Oath; 11 optional-chain dialogue invocations despite zero ordinary-call matches | `inventory_only`; no complete port evidence in this audit. See the [optional-call ledger](hex_crpg_optional_dialogue_callsite_ledger.md). |
| `aldricBrokenVigil.js` | Aldric's Broken Vigil | `ported_partial`; merged chapter content, verify source branch parity and runtime NPC route. |
| `balrikLastHold.js` | Balrik's Last Hold | `ported_partial`; target chapter exists, exact source branch/effect mapping outstanding. |
| `fennLivingBoundary.js` | Fenn's Living Boundary | `ported_partial`; merged chapter content and follow-on unlock, runtime branch validation remains. |
| `mirabelDisguiseSelfDialogue.js` | Mirabel's Disguise Self conversation | `inventory_only`; distinct from Unquiet Concordance and still needs a separate source-to-target port decision. |
| `mirabelUnquietConcordance.js` | Mirabel's Unquiet Concordance | `ported_chapter_branch_tested`; merged PR #752 covers source sequence, Corvin/Thessaly clues, appendix access placeholder and four resolutions. In-world reachability remains separate. |
| `reynaEmptyBlind.js` | Reyna's Empty Blind | `ported_partial`; target chapter exists, exact branch/effect parity still needs row-level comparison. |
| `seraphineArc.js` | Queen Seraphine's persistent topics plus a three-chapter governance arc; 16 optional-chain dialogue invocations and 45 labelled decision/counsel options | `ported_partial` only for baseline Queen topics/manor/wizard-evidence/Chancellor-tunnel conversations. The three-chapter governance arc, six-counsellor flow, nine policy outcomes, companion review and post-arc alignment are unported/unverified. See the [optional-call ledger](hex_crpg_optional_dialogue_callsite_ledger.md). |
| `aelwenLivingAccord.js` | Aelwen's personal chapter | `ported_partial`; retain separate from Queen Seraphine and from generic elven-queen dialogue IDs. |
| `thessalyCourtWizard.js` | Court Wizard Thessaly's source dialogue and archive role | `ported_partial`; Mirabel's Unquiet Concordance uses Thessaly for a chapter clue, but her full source conversation remains unaudited. |
| `ilsaWatchCaptain.js` | Captain Ilsa Rennick's watch dialogue | `inventory_only`; map all watch, patrol and quest follow-ups. |
| `petraIronbondFactor.js` | Factor/merchant and Ironbond conversation | `ported_partial`; selected merchant/quest dialogue exists; reconcile all source branches. |
| `lichHunt.js` | Vessel-Seeker/lich-hunt NPC dialogue and parley | `ported_partial`; target quest logic exists; source speaker lines, parley gates and consequences require full comparison. |
| `thrainRuneKeeper.js` | Thrain's rune-keeper dialogue | `inventory_only`; verify target route and source-specific teaching/trust branches. |
| `nessaGroveWarden.js` | Nessa's grove-warden dialogue | `ported_partial`; Fenn quest route includes Nessa, but her entire source dialogue is not certified. |
| `emberlodeExpansion.js` | Emberlode resident conversations and expansion NPC dialogue | `inventory_only`; reconcile each dialogue-bearing resident/tree. |
| `millbrookContent.js` | Millbrook residents and expansion dialogue content | `inventory_only`; reconcile dialogue strings, branches and NPC routes. |
| `campaign2Content.js` | NPC definitions, dialogue IDs, quest hooks and content metadata (not primarily the spoken dialogue implementation) | `needs_scope_review`; use as the index linking speakers/IDs to the actual dialogue modules. |

## E. Files requiring a secondary scan

The root source inventory also includes files whose names do not prove they contain authored dialogue. Search their contents for dialogue APIs, text pools, choice labels and conversation registration before either adding or excluding them:

- `worldChunkStreaming.js` and `npcBuilder.js` — world streaming/NPC construction dependencies; the dialogue-bearing `campaign2World.js` is now in section A with its own 34-row call-site ledger.
- `companionDecisionAnticipation.js`, `companionObservedPersonality.js`, `companionPersonalityKnowledge.js`, `companionRelationshipProgression.js`, `companionRelationshipMoments.js`, `companionWorldAgency.js` — possible dialogue selectors, state hooks or authored reaction pools.
- `characterBanter.js`, `disguiseSelfRoster.js`, `disguiseSelfSystem.js`, `hollowmereSocialFabric.js`, `silverhartAvenueDetours.js`, `silverhartCapitalCompletion.js` — inspect for embedded authored lines and route-specific text.
- Other files should be added when a content scan finds actual authored conversation text or registers a dialogue tree; do not add every file containing a UI label.

## F. Relationship to the other audit documents

- [Campaign 2 content-gap audit](campaign2_content_gap_audit.md) owns the overall NPC/dialogue/quest gap summary.
- [Campaign 2 dialogue call-site ledger](campaign2_dialogue_callsite_ledger.md) owns the 376 direct `campaign2Dialogue.js` call-sites.
- [NPC and dialogue extraction index](campaign2_npc_dialogue_index.md) owns the extracted display names and explicit `dialogueId` values.
- [Wren dialogue source inventory](wren_dialogue_source_inventory.md) owns deeper Wren-specific source analysis.
- [Hex-crpg NPC, companion and dialogue port audit](hex_crpg_npc_dialogue_port_audit.md) owns the broader NPC/companion/dialogue audit summary.

Do not duplicate the 376 call-site rows here. This file is the source-file index across the wider dialogue surface.

## G. Immediate remaining work

1. Complete a content scan of every source file in sections A–E for actual dialogue registration, text pools, choice labels, optional-call syntax and event-driven lines. Record source line ranges and stable keys/functions.
2. Expand the call-site ledger beyond `campaign2Dialogue.js`: add separate ledgers for `dialogue.js`, ambient pools, companion evergreen/personality/banter modules and the quest-specific files.
3. For every source tree/branch, record target resource/service, exact branch mapping, gate, state effects, repeat/cooldown semantics, save/load evidence and runtime route.
4. Reconcile the source inventory with the target after each dialogue PR. In particular, PR #752 closes the Mirabel Concordance and Wren Crown chapter content only; it does not close all dialogue in their source modules or all evergreen Wren/Mirabel conversations.
5. Keep missing source material visible. Do not convert a source file to complete based on a quest ID, similar wording, a passing isolated content test or a working generic dialogue panel.

## Audit limitation

This is a structured file-level inventory from the pinned root JavaScript file listing and prior source audits. It is not yet a fully automated AST census of every dialogue registration in every listed file. Some modules may contain dialogue only in a subset of functions; some candidate files may be supporting logic rather than authored dialogue. Section E explicitly preserves that uncertainty. The next source-analysis pass should confirm exact line/function inventories and split supporting mechanics from authored text before claiming exhaustive coverage.


## H. Verified source-content scan — 2026-12-06

The pinned Git tree contains **212 root-level JavaScript files** (490 JavaScript files total including subdirectories). The following findings come from fetching and scanning the actual pinned source files, not inferring from filenames. Counts are literal regex counts from the source text; they are navigation aids, not counts of unique dialogue lines or scenes.

### Confirmed authored dialogue / conversation modules

| Source file | Direct `showDialogue(...)` calls | Other source markers | Audit implication |
|---|---:|---|---|
| `campaign2Dialogue.js` | 376 | 570 `label:` declarations | Confirms the existing central call-site ledger scope. |
| `dialogue.js` | 0 | 16 keyed `dialogueData` entries | The file also installs image-load diagnostics, but it does contain 16 actual keyed ambient/arena narration entries. Keep it in scope as a separate key ledger. |
| `aelwenLivingAccord.js` | 10 | 20 labels | Confirmed chapter dialogue. |
| `aldenUncounted.js` | 12 | 39 labels | Confirmed chapter dialogue. |
| `aldricBrokenVigil.js` | 13 | 31 labels | Confirmed chapter dialogue. |
| `aldricIndependentRecruitment.js` | 3 | 6 labels | Confirmed recruitment dialogue. |
| `aldricMeasureOfOath.js` | 0 | 23 labels; one `dialogueId` | Dialogue is represented through its own labelled/registered structure; a `showDialogue` count alone would miss it. |
| `balrikLastHold.js` | 8 | 15 labels | Confirmed chapter dialogue. |
| `fennLivingBoundary.js` | 12 | 39 labels | Confirmed chapter dialogue. |
| `mirabelUnquietConcordance.js` | 27 | 61 labels | Confirmed chapter dialogue. |
| `reynaEmptyBlind.js` | 17 | 38 labels | Confirmed chapter dialogue. |
| `wrenCharacterArc.js` | 10 | 20 labels | Confirmed character-arc dialogue. |
| `wrenParentsInvestigation.js` | 9 | 34 labels | Confirmed chapter dialogue. |
| `wrenPriceOfSilence.js` | 14 | 49 labels | Confirmed chapter dialogue. |
| `wrenCrownQuietHand.js` | 0 | 31 labels; three `dialogueId` references | Chapter dialogue is not expressed as direct `showDialogue` calls. |
| `mirabelDisguiseSelfDialogue.js` | 1 | 32 labels | Confirmed distinct Disguise Self topic/action dialogue surface. |
| `thessalyCourtWizard.js` | 3 | 6 labels | Confirmed persistent-character dialogue. |
| `seraphineArc.js` | 0 | 45 labels | Confirmed labelled governance dialogue; inspect optional-call/registration paths. |
| `petraIronbondFactor.js` | 0 | 6 labels | Confirmed dialogue-bearing persistent-character module. |
| `nessaGroveWarden.js` | 0 | 6 labels | Confirmed dialogue-bearing persistent-character module. |
| `thrainRuneKeeper.js` | 0 | 6 labels | Confirmed dialogue-bearing persistent-character module. |
| `ilsaWatchCaptain.js` | 0 | 6 labels | Confirmed dialogue-bearing persistent-character module. |
| `adelramCathedralShepherd.js` | 0 | 6 labels | **Newly added omission:** confirmed persistent-character dialogue module. |
| `emberlodeExpansion.js` | 23 | 37 labels | **Newly added omission:** confirmed dialogue-bearing expansion module. |
| `millbrookContent.js` | 14 | 22 labels | **Newly added omission:** confirmed dialogue-bearing expansion module. |

### Companion conversation and reaction systems confirmed by source scan

These files do not all use `showDialogue`; several expose authored topic pools, speaker/line records, or labelled conversation options. They must be audited at the content and selector level rather than counted only through the central API.

- `characterBanter.js` — 27 banter markers and 50 speaker markers; party-member one-liners and exchanges.
- `companionContextualBanter.js` — 23 banter markers; contextual companion moments.
- `companionConversationMemory.js` — 22 conversation markers and 11 dialogue markers; memory, salience and cooldown support.
- `companionPersonalityConversations.js` — six conversation markers and 12 labels; personality-topic conversations.
- `companionTriadConversations.js` — ten conversation markers and three choice declarations; three-person party discussions.
- `companionRelationshipMoments.js` — five `dialogueId` references and eight conversation markers; authored relationship moments.
- `otherCompanionEvergreenDialogue.js` — 29 labels; evergreen topics for Mirabel, Fenn, Reyna and Alden.
- `wrenAldricEvergreenDialogue.js` — 19 labels; Wren/Aldric evergreen topic pools.
- `partyConversationDynamics.js` — 23 conversation markers, 14 speaker markers and four labels; player voice, expertise and companion interjections.
- `partyConversationRollout.js` — eight dialogue markers and four conversation markers; rollout of companion reactions across campaign outcomes.
- `persistentCharacterCrossReactivity.js` — 21 dialogue markers and seven labels; cross-character reactions.
- `ambientChatterExpansion.js`, `ambientChatterPersonality.js`, and `ambientChatterRelationships.js` — confirmed ambient chatter selector/context layers; source text should be inventoried separately from their selection mechanics.
- `companionMajorQuestReactivity.js` — two direct `showDialogue` calls; companion reactions to major quest beats.

### Supporting systems that need content/mechanics separation

- `companionAffinity.js`, `companionRelationships.js`, `companionRomance.js`, `companionRelationshipProgression.js`, `companionDecisionAnticipation.js`, `companionObservedPersonality.js`, `companionPersonalityKnowledge.js`, `companionEvergreenPersonalityClues.js`, `companionPhysicalAffection.js`, `companionFashionPreferences.js`, `companionWorldAgency.js`, and `companionProgression.js` are real source modules. Their authored dialogue versus state/eligibility/selection responsibilities are now separated in the [secondary dialogue port ledger](hex_crpg_secondary_dialogue_port_ledger.md).
- `dialogueHearing.js` is an audibility/overhearing system and `disguiseDialogueSystem.js` contains disguise-related dialogue consequences; both need line-level classification.
- `espionageQuests.js` and `lichHunt.js` are quest-mechanics modules; the current scan did not establish standalone authored dialogue payloads in them. Their referenced dialogue in other modules still needs to be followed.

### Corrections to the earlier candidate list

- `adelramCathedralShepherd.js`, `emberlodeExpansion.js`, and `millbrookContent.js` were missing from the first inventory and are now confirmed as dialogue-bearing.
- `partyConversationDynamics.js`, `partyConversationRollout.js`, and `persistentCharacterCrossReactivity.js` were already listed as secondary candidates; the content scan confirms they belong in the active conversation/reaction inventory.
- `millbrookExpansion.js` exists but the initial source scan found no direct dialogue/conversation/speaker/label markers. Keep it as a world/content expansion dependency, not a dialogue-bearing source file unless a deeper string/registration scan finds otherwise.
- `lichHunt.js` and `espionageQuests.js` exist, but the current marker scan did not find authored dialogue payloads. They remain quest-logic dependencies, not counted dialogue files at this stage.
- `dialogue.js` is not merely an image-diagnostics file: it also defines the 16 keyed entries consumed by `triggerAmbientDialogue(key)`.

### Limits of this scan

The follow-up pass fetched and scanned **all 212 root-level JavaScript files** and recorded secondary source-to-target findings in [the secondary dialogue port ledger](hex_crpg_secondary_dialogue_port_ledger.md). This remains a marker scan, not an AST census; it has not yet covered the 278 JavaScript files in subdirectories, followed every dynamic registration, or proven target runtime parity. The source baseline remains pinned to `4de96f16889d43cae91e03832c8eb1c1b4b00e42`.


### Additional source scan: world and disguise dependencies

A second pass inspected the previously listed secondary candidates and found one major dialogue-bearing omission:

| Source file | Direct `showDialogue(...)` calls | Other markers | Classification |
|---|---:|---|---|
| `campaign2World.js` | 34 | 24 `dialogueId` references, 22 labels, 43 `showMessage(...)` calls | **Add to active dialogue inventory.** It contains authored/scripted world dialogue and cannot be treated only as map/world construction. Split NPC speech and choice trees from generic messages/tutorial/system text before parity counting. |
| `npcBuilder.js` | 0 | Three `dialogueId` references | Dialogue-routing/registration dependency; follow each ID to its owning source tree, but do not count it as a separate spoken-content module yet. |
| `disguiseSelfRoster.js` | 0 | Dialogue-related references only | Roster/state support; no authored speech or choice labels found in this marker scan. |
| `disguiseSelfSystem.js` | 0 | Dialogue-related references only | Appearance/state support; no authored speech or choice labels found in this marker scan. |
| `worldChunkStreaming.js`, `hollowmereSocialFabric.js`, `silverhartAvenueDetours.js`, `silverhartCapitalCompletion.js`, `millbrookExpansion.js`, `questLog.js` | 0 | No dialogue/conversation/speaker/label markers in the selected scan | Not dialogue-bearing based on this pass; retain only as world/NPC/quest dependencies where referenced. |

This confirms that the initial inventory was not yet complete: `campaign2World.js` contains a significant authored dialogue surface in addition to `campaign2Dialogue.js`. Its 34 direct calls must be added to the source-to-target branch audit as a distinct ledger, not folded into the 376 central-tree call-sites. The combined direct-call count across those two files is 410, but that is still not a unique-line count and excludes keyed dialogue and conversation pools.


The 34 direct `campaign2World.js` calls now have their own [line-level call-site ledger](campaign2_world_dialogue_callsite_ledger.md). All 34 rows begin unreconciled. This is deliberately separate from the 376-row `campaign2Dialogue.js` ledger: the two source files together account for 410 direct `showDialogue(...)` call-sites before keyed dialogue and authored conversation pools are considered.


## I. Full root-level scan completion — 2026-12-06

All **212 root-level JavaScript files** at the pinned source commit have now been fetched and scanned. The scan confirmed additional dialogue-bearing content in `companionRomance.js`, `companionProgression.js`, `companionRelationshipProgression.js`, `companionRelationships.js`, `companionWorldAgency.js`, `fashionMarket.js`, `wildernessIncidents.js`, `wildernessConsequences.js`, `partyConversationDynamics.js`, `partyConversationRollout.js`, `ordinaryDialogueConsequences.js`, and the roadside/object-interaction modules. It also distinguished these from support files that only register `dialogueId` values, call `showMessage` for system notifications, or present generic UI.

The detailed target comparison—including confirmed exact data parity for the nine companion quest-chain chapters, newly identified content gaps, and support-only files—is in [the secondary dialogue port ledger](hex_crpg_secondary_dialogue_port_ledger.md). The root-level scan does not include the 278 JavaScript files in subdirectories; those remain the next source-tree pass.


### Additional verified files: wilderness incident dialogue

The continued scan found two more authored dialogue-bearing source modules that were absent from the original inventory:

| Source file | Direct `showDialogue(...)` calls | Other markers | Audit implication |
|---|---:|---|---|
| `wildernessIncidents.js` | 1 | 20 `label:` declarations | Dynamic roadside/ruin/camp incidents: investigate, salvage, follow tracks, help or rob travellers, disable snares, tend memorials, etc. The single call presents a selected incident template; the content pool and resolution branches are the real audit surface. |
| `wildernessConsequences.js` | 1 | 15 `label:` declarations | Faction-specific traveller/merchant encounters and consequence choices, including goblin, thieves' guild, necromancer and lich outcomes. |
| `wildernessFactionBeliefs.js` | 0 | 10 `label:` declarations | Selector/choice-gating support for faction beliefs and access. Treat as a dependency of wilderness consequence dialogue, not an additional spoken-content module. |

The source also contains supporting systems which should not be miscounted as dialogue:
- `leverage.js` builds persuasion hints and payment-choice labels; it references `dialogueId` but has no direct dialogue presenter call.
- `ironbondArc.js` creates mission titles and generic `showMessage` notifications; it has no authored conversation tree.
- `trapSystem.js` has trap descriptions and action-menu labels, not NPC dialogue.
- `expeditionSystem.js` and `campSystem.js` contain status/action labels, not dialogue trees in this scan.

### Target-side gap check

The current `dev` tree has encounter and wilderness systems (including `combat_encounter_service.gd`, `hollowmere_encounter.gd`, `campaign_lich_hunt_encounter_resolver.gd`, wilderness resource harvesting and creature spawning). However, the targeted search did not find a general roadside/ruin/camp incident content service or a factional traveller/merchant conversation service corresponding to `wildernessIncidents.js` and `wildernessConsequences.js`. This is a **likely unported content area**, not a proven absence across every runtime entry point; it needs a deliberate content-port decision and target design rather than being silently marked complete.

The two files add two direct `showDialogue(...)` call-sites. Across `campaign2Dialogue.js`, `campaign2World.js`, `wildernessIncidents.js`, and `wildernessConsequences.js`, the inspected files now account for **412 direct call-sites** (376 + 34 + 1 + 1). This remains a call-site count, not a unique dialogue-line count.


## Optional-chain dialogue call-site follow-up

A focused reinspection found 70 optional-chain `showDialogue?.(...)` invocations across 11 dialogue-bearing modules that a plain `showDialogue(...)` regex misses. The separate [optional dialogue call-site ledger](hex_crpg_optional_dialogue_callsite_ledger.md) lists each file, source line and count. It also clarifies the Queen Seraphine gap: her target persistent-character topics exist, but the source's three-chapter governance arc remains unported/unverified. Future counts must include both ordinary and optional-chain calls.


### Seraphine governance branch audit

The focused [Queen Seraphine governance arc audit](hex_crpg_seraphine_governance_arc_audit.md) now maps the source's three chapter IDs, six counsellor routes, nine policy outcomes and their faction/region/companion effects, cumulative posture, Queen-decides behaviour and final alignment. It also checks the target quest registry and tests: the Queen's existing persistent topics are a partial baseline only, and none of the three governance quest IDs is registered on the audited `dev` base. The audit includes the source test limitations and target implementation acceptance criteria.


### Party conversation and campaign reaction rollout audit

The new [party conversation dynamics and reaction audit](hex_crpg_party_conversation_reactivity_audit.md) compares the source's 20-quest/80-outcome behavioural rollout, ten cross-companion reactions and player-behaviour/privacy/expertise conversation layer against Silverhart's focused Vessel-Seeker reactivity slice. The hunt completion reward method has target regression coverage, while counsel presentation wiring and general party conversation parity remain unverified/unported.
