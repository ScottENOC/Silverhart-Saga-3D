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

**Current runtime coverage:** the nine `CompanionQuestChainState` chapters now record their requested outcome through the shared evidence API at resolution time. Eight earlier companion quest dialogue services trigger a completed-quest sync after each choice, and completed outcomes across all 20 mappings are backfilled idempotently when a companion conversation opens. The three mainline outcomes (`aelwen_living_accord`, `balrik_last_hold`, `wizard_vendetta`) therefore backfill on the next companion conversation rather than at the exact completion call-site. Chapter resolution returns its matching cross-reaction data, but public/whisper/deferred presentation is not yet implemented. No polling or guessed hearing-distance thresholds are added to the evidence state.

Regression coverage asserts the 20/80/10 inventory and source tags in `tests/test_companion_behaviour_outcome_content.gd`, plus delegated chapter recording, effective-outcome cross-reaction lookup and idempotent old-save backfill in `tests/test_companion_behaviour_outcome_integration.gd`.

## Phase 3 — remaining source-module audit

The companion interaction policy in Hex-crpg `partyConversationDynamics.js` (source commit `0a8965b03ad5d881b00290449979ec411e8bb188`) exposes these additional behaviours. Their target status is now explicit:

| Source capability | Silverhart status |
|---|---|
| Persistent authored player-choice evidence | Implemented in `PlayerBehaviourEvidenceState` |
| 20 quest / 80 outcome tags and 10 cross-companion reactions | Data imported; nine chapter outcomes record immediately, eight companion quest services sync after choices, and remaining completed mappings backfill on companion conversation |
| Source/target resolution reconciliation | Implemented with explicit aliases and target-only outcome interpretations |
| Companion skill/class/race perspectives and party expertise | Not yet ported into dialogue option generation |
| Behaviour-conditioned player voice variants | Not yet ported into authored dialogue choices |
| Per-companion public / whisper / deferred profiles | Not yet ported |
| Audience, hearing and line-of-sight privacy | No shared dialogue-hearing or line-of-sight policy was found in `WorldSimulation`; only world hex-distance helpers are present. Do not approximate hearing with guessed hex radii |
| Pending private conversation queue, merging, urgency and response memory | Not yet ported as a shared runtime service |
| Queen policy tags and governance reactions | Not yet ported from `partyConversationDynamics.js` |
| Conversation topic memory and personality clues | Silverhart has `CompanionEvergreenDialogueService` and separate personality/relationship services; parity against source `companionConversationMemory.js` and its topic registry still needs a branch-by-branch audit |

This separates actual port coverage from the presence of similarly named systems. In particular, having character skills and a dialogue panel is not proof that party expertise, conditional voice options or overhearing behaviour has been ported.

## Deliberately not included yet

The following source features remain separate follow-up work:

1. Runtime wiring for the now-imported 20-quest / 80-outcome mapping. The source-derived tags and 10 cross-companion reaction rules are present as data, but quest resolution owners do not all record or deliver them yet.
2. Add companion expertise/voice weighting from actual character skills, classes and races.
3. Add public / whispered / deferred reaction routing only after the world dialogue host can supply reliable audience, distance and line-of-sight facts.
4. Add the private follow-up queue with expiry, urgency, merging and response memory.
5. Add Queen Seraphine's governance reactions and cross-companion routes against real target quest outcomes.

Do not implement hearing distance as guessed hex thresholds inside this evidence service. The world host must own perception facts; the conversation policy can then consume them.

## Tests

`tests/test_player_behaviour_evidence_state.gd` covers authored tags, witness de-duplication, evidence idempotency, bounded scores, malformed values, runtime snapshot save/restore and duplicate protection after restore. The two outcome tests cover the imported 20/80/10 data and the nine chapter runtime integration. All three are included in the PR-focused campaign regression workflow.
