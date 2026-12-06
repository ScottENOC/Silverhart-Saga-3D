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

## Deliberately not included yet

The following source features remain separate follow-up work:

1. Port the 20-quest / 80-outcome reaction rollout as data, mapping every supported outcome to explicit tags and companion reactions.
2. Add companion expertise/voice weighting from actual character skills, classes and races.
3. Add public / whispered / deferred reaction routing only after the world dialogue host can supply reliable audience, distance and line-of-sight facts.
4. Add the private follow-up queue with expiry, urgency, merging and response memory.
5. Add Queen Seraphine's governance reactions and cross-companion routes against real target quest outcomes.

Do not implement hearing distance as guessed hex thresholds inside this evidence service. The world host must own perception facts; the conversation policy can then consume them.

## Tests

`tests/test_player_behaviour_evidence_state.gd` covers authored tags, witness de-duplication, evidence idempotency, bounded scores, malformed values, runtime snapshot save/restore and duplicate protection after restore. It is included in the PR-focused campaign regression workflow.
