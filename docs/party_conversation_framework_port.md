# Party conversation framework port — phase 1

## Purpose

This is the first runtime slice of the Hex-crpg party-conversation dynamics port. It adds a persistent, simulation-owned record of *authored evidence* from player choices. It does not assign a global moral alignment, generate dialogue, decide who heard a conversation, or change companion relationships by itself.

The source rollout covers many quest outcomes and uses them to inform companion reactions. Silverhart needs a stable shared evidence layer before those individual reactions are ported.

## Runtime API

Use `CompanionCampaignRuntimeStore.record_player_choice(...)` after the authoritative quest/journal choice has been committed:

- `simulation`
- stable, unique `evidence_key` (normally `<quest_id>:<choice_id>`)
- `source_id` (quest, campaign decision, or authored event ID)
- `choice_id`
- authored `tags` dictionary with numeric weights
- optional `context` dictionary
- optional stable `witness_ids`

Example:

```gdscript
CompanionCampaignRuntimeStore.record_player_choice(
    simulation,
    "seraphine_crown_and_company:public_audit",
    "seraphine_crown_and_company",
    "public_audit",
    {"transparency": 2.0, "institutional_trust": 1.0},
    {"audience": "court"},
    ["ser_aldric_thorne"]
)
```

The evidence service clamps each authored event's tag contribution to -10..10 and accumulated tag scores to -100..100. It rejects missing identity, empty/invalid tags, non-finite weights and duplicate evidence keys. History and deduplication keys are bounded; the latest 80 evidence records and 240 keys are retained. Witness IDs are de-duplicated and capped at 12 per record.

The runtime store emits a `player_behaviour_evidence_recorded` simulation event only when a new evidence record is accepted. The store is included in the existing `companion_campaign_runtime` campaign snapshot, with backward-compatible restore when older saves do not contain the new field.

## Architectural boundaries

- `CampaignJournal` remains authoritative for quest status and recorded decisions.
- The evidence state stores only explicit, authored interpretation tags. It does not infer tags from raw text or quest IDs.
- Companion relationship state remains separate. Recording a behaviour tag does not silently increase/decrease approval, trust, friendship, attraction or romance.
- The evidence state is presentation-agnostic. It contains witness metadata but does not decide whether a witness was in hearing range or had line of sight.
- No dialogue UI, scene, or camp-only subsystem owns this state.

## Phase 2 — source outcome inventory imported

The source module `partyConversationRollout.js` at Hex-crpg commit `5b4659798bbb6b8224c5907c825e2c627b29e64a` defines **20 quest mappings, 80 explicit resolution outcomes and 10 cross-companion reaction rules**. These have been copied into `CompanionBehaviourOutcomeContent` with the source commit pinned in the class.

The 20 quest IDs are:
- `aelwen_living_accord`, `balrik_last_hold`, `wizard_vendetta`
- `wren_price_of_silence`, `wren_crown_quiet_hand`
- `aldric_broken_vigil`, `aldric_measure_of_oath`, `aldric_weight_of_command`
- `mirabel_unquiet_concordance`, `mirabel_borrowed_voice`, `mirabel_place_for_dangerous_books`
- `fenn_living_boundary`, `fenn_fire_in_understory`, `fenn_groves_answer`
- `reyna_empty_blind`, `reyna_shared_watch`, `reyna_rangers_writ`
- `alden_uncounted`, `alden_missing_sixth`, `alden_rule_for_living`

Delegated resolutions are tagged as delegation/companion agency rather than attributing the companion's effective decision to the player. Cross-companion reactions are keyed by the effective outcome, so a delegated choice can still trigger the authored reaction to the concrete policy that was selected.

### Resolution-ID reconciliation

The source IDs are not assumed to match Silverhart IDs. `CompanionBehaviourOutcomeContent.TARGET_RESOLUTION_ALIASES` records semantic aliases, and `TARGET_ONLY_OUTCOMES` supplies explicit interpretations where Silverhart added a genuinely different resolution:
- Aldric: `literal_return` → source `literal_obedience`; `formal_release` → `release`. Silverhart's `walk_away` is target-only because refusing without release is not the same as an honest release.
- Mirabel: `preserve_open` → `open_copy`; `preserve_sealed` → `restricted_research`.
- Fenn: `preserve_marsh` → `restore_channel`; `compensate_preserve` → `split_channel`. `managed_spillway` is a target-only adaptive-governance outcome.
- Alden: `quiet_memorial`, `hunt_missing` and `rites_over_names` are target-only; they are not collapsed into the source's `close_record` or `keep_sealed` outcomes.
- Wren's `wren_leads` is an explicit delegation choice made before the final investigation resolution, so it is recorded at that choice rather than treated as the completed quest's final resolution.

Source-only delegated outcomes `mirabel_leads`, `fenn_leads`, `reyna_leads` and `alden_leads` are not fabricated where the Silverhart quest does not offer them. The nine later chapter quests do offer `companion_decides` and retain the source delegation semantics.

The campaign content-gap audit still has no target quest completion owner for `balrik_last_hold` and `wizard_vendetta`. Their source mappings are retained for the eventual quest port, but they cannot produce runtime evidence until those quests are implemented. `aelwen_living_accord` is present and its three target resolution IDs match the source.

**Current runtime coverage:** the nine `CompanionQuestChainState` chapters and Aelwen's Living Accord record their outcomes at the authoritative resolution call-site. Eight earlier companion quest dialogue services trigger a filtered completed-quest sync after each choice. The shared sync also backfills completed mapped outcomes idempotently when a companion conversation opens. The 10 authored cross-reactions are returned with supported quest-resolution results where the target quest exists; they are not yet routed through public/whisper/deferred presentation. `balrik_last_hold` and `wizard_vendetta` still have no target quest completion owner. No polling or guessed hearing-distance thresholds are added to the evidence state.

Regression coverage asserts the 20/80/10 inventory and source tags in `tests/test_companion_behaviour_outcome_content.gd`, plus delegated chapter recording, effective-outcome cross-reaction lookup and idempotent old-save backfill in `tests/test_companion_behaviour_outcome_integration.gd`.

## Phase 3 — remaining source-module audit

The companion interaction policy in Hex-crpg `partyConversationDynamics.js` (source commit `0a8965b03ad5d881b00290449979ec411e8bb188`) exposes these additional behaviours. Their target status is now explicit:

| Source capability | Silverhart status |
|---|---|
| Persistent authored player-choice evidence | Implemented in `PlayerBehaviourEvidenceState` |
| 20 quest / 80 outcome tags and 10 cross-companion reactions | Data imported; nine chapter outcomes record immediately, eight companion quest services sync after choices, and remaining completed mappings backfill on companion conversation |
| Source/target resolution reconciliation | Implemented with explicit aliases and target-only outcome interpretations |
| Companion skill/class/race perspectives and party expertise | Implemented in `CompanionBehaviourDialogueService`, reading actual `CharacterState` race, class levels and skill ranks |
| Behaviour-conditioned player voice variants | Implemented as an explicit authored-option shaper; the triad port now exposes its source hierarchical/delegate variants only after the corresponding evidence threshold is reached |
| Per-companion public / whisper / deferred profiles | Not yet ported |
| Audience, hearing and line-of-sight privacy | No shared dialogue-hearing or line-of-sight policy was found in `WorldSimulation`; only world hex-distance helpers are present. Do not approximate hearing with guessed hex radii |
| Pending private conversation queue, merging, urgency and response memory | Not yet ported as a shared runtime service |
| Queen policy tags and governance reactions | The ten source tag mappings are now recorded at Seraphine’s authoritative policy-resolution point; the separate authored companion reaction lines still need routing through the shared perception/presentation service |
| Conversation topic memory and personality clues | Silverhart has `CompanionEvergreenDialogueService` and separate personality/relationship services; parity against source `companionConversationMemory.js` and its topic registry still needs a branch-by-branch audit |

This separates actual port coverage from the presence of similarly named systems. In particular, having character skills and a dialogue panel is not proof that party expertise, conditional voice options or overhearing behaviour has been ported.

## Phase 4 — shared reaction routing and perception boundary

Added `CompanionPartyReactionState` and `CompanionPartyReactionService` as simulation-owned campaign services.

- Authored reaction rules now pass through one shared router rather than being left as unconsumed result dictionaries.
- The router uses the source-derived companion channel profiles and authored urgency/sensitivity/criticism fields to choose between available public and whisper text.
- `CampaignPartyReactionWorldAdapter` now publishes a fresh `WorldSimulation.set_dialogue_perception_snapshot` from the active Hollowmere world scene. It requires the companion to be within the existing two-hex ambient-speech range and performs a 3D physics raycast between actor eye positions; an occluding world collider prevents hearing/visibility and witness credit.
- The adapter computes privacy using the source's exact nearest-listener bands (3, 7 and 12 hexes), considering active non-party actors actually present in the scene. The two-hex audibility rule reuses the existing ambient chatter range rather than introducing a new threshold.
- Snapshots are accepted only when `verified` is true and their world-clock timestamp is within three seconds. The simulation API validates and transports the per-companion facts; it does not infer line of sight.
- If no verified channel is available, the reaction enters a bounded, deduplicated, mergeable and expiring private-conversation queue. The queue is included in campaign runtime save/restore.
- Private follow-ups are added to that companion's conversation only when the scene snapshot explicitly allows a private conversation and meets the entry's privacy threshold. The first eligible moment triggers a one-time whispered 'when you have a moment' bark; the player can listen, defer to a safer moment (which raises the privacy threshold and resets the bark), or close the discussion. Responses are recorded as explicit behaviour evidence.
- Verified witness IDs are now taken only from per-companion `witnessed_choice` facts in the same snapshot. Party membership alone no longer creates witness evidence.
- Immediate lines are returned as `party_reaction_presentation` and handed to the existing `CampaignAmbientDialoguePresenter`, which displays actor-attached, real-time-expiring speech bubbles. Whisper lines use the presenter's same text channel but retain the whisper label in presentation data.

**Integration boundary:** the active Hollowmere `HollowTankard` world adapter now configures and refreshes the shared perception adapter before companion conversations and choice resolution, and presents immediate reactions through the existing ambient presenter. Other world scenes with independent actor maps must configure the same adapter if they are to support the same reaction behaviour.

## Phase 5 — authored option shaping and Queen policy evidence

Added `CompanionBehaviourDialogueService` as a shared, presentation-agnostic query layer:

- `shape_player_options` preserves authored base options and adds only explicitly authored variants whose behaviour thresholds or character perspectives are satisfied. It never generates or rewrites dialogue text.
- `find_contributors` filters active party members using the actual `CharacterState` race, class-level and skill data. Source aliases such as Arcana → arcane and Religion → divine are reconciled.
- The triad scenes now expose the source hierarchical answer at `hierarchical >= 3` and the delegate answer at `delegates_judgement >= 3`. Only one extra answer is shown, matching the source cap. Resolving either records the authored tags; taking over slightly harms the pair bond, while delegation slightly improves it.
- Seraphine’s nine direct policy outcomes now record the exact source `QUEEN_TAGS` interpretation. Choosing “let the Queen decide” records only `delegates_judgement`; the effective policy is deliberately not misattributed to the player.
- Triad and Seraphine choices use the existing persistent player-behaviour evidence store and verified witness snapshot. No new alignment score or relationship side effect is inferred from tags.

**Remaining Queen work:** port the source’s six sets of authored Queen-policy companion reaction lines (public/whisper/deferred) through `CompanionPartyReactionService` and the verified world perception adapter. The existing Seraphine approval changes are not a substitute for those spoken reactions.
## Deliberately not included yet

The following source features remain separate follow-up work:

1. Port the missing target quest owners for `balrik_last_hold` and `wizard_vendetta`; their source outcome and reaction data is present but cannot run until those quests exist.
2. Wire the same perception/presentation adapter into any additional world scenes that do not use the HollowTankard world controller. The current active Hollowmere scene is wired; no other scene should invent its own hearing or privacy thresholds.
3. Route Queen Seraphine's source-authored companion reaction lines through the shared verified perception and ambient-dialogue presentation services.
4. Complete the branch-by-branch parity audit for companion conversation topic memory and personality clue discovery.

The private queue, expiry, merge policy, privacy thresholds, response memory and save/restore are implemented in phase 4. Do not implement hearing distance as guessed hex thresholds; the world host must own perception facts.

## Tests

`tests/test_player_behaviour_evidence_state.gd` covers authored tags, witness de-duplication, evidence idempotency, bounded scores, malformed values, runtime snapshot save/restore and duplicate protection after restore. `tests/test_companion_behaviour_outcome_content.gd` and `tests/test_companion_behaviour_outcome_integration.gd` cover the imported 20/80/10 data and target quest integration. `tests/test_companion_party_reaction_service.gd` covers verified public handoff, unknown-perception deferral, witness accuracy, private response routing, privacy thresholds and queue persistence. All four are included in PR-focused campaign validation.
