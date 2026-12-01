# Protagonist personality and conversational development

## Design intent

The protagonist develops a recognisable conversational voice through the player's accumulated actions and explicit dialogue choices. This is not a personality class, morality score, or source of autonomous campaign decisions. It is a shallow, evidence-based system for selecting small optional idle contributions during real-time camp chatter.

The system must never make quest decisions, spend resources, change faction state, award skills, infer consent, commit the player to a promise or relationship, or claim the player believes something they have not demonstrated. Every line must pass an agency check: would a reasonable player object that the protagonist has just made a decision, expressed a strong conviction, disclosed something personal, or promised something on their behalf? If so, it belongs in a paused, player-authored dialogue choice instead of idle chatter.

## Runtime ownership

- `ProtagonistDevelopmentState` stores persistent interests, tendencies, companion-specific shared interests, evidence keys, and a short evidence history.
- `ProtagonistDevelopmentService` records authored evidence, synchronises the player's existing class-level record, and builds eligible protagonist/companion idle exchanges.
- `CompanionCampaignRuntimeStore` serialises and restores the state alongside the existing companion relationship and quest-chain state.
- `CampPartyActivityDirector` gives protagonist/companion exchanges an occasional slot in the existing camp chatter schedule.
- `CampCompanionDialogueService` remains the companion-to-companion content service; this work does not introduce another general dialogue manager.

## Evidence model

Interests and tendencies are separate.

Interests describe subjects the protagonist knows or enjoys discussing: arcane, divine and nature magic, history, lore, wilderness, craft, combat, animals, faith, politics and people.

Tendencies describe conversational patterns: curiosity, compassion, pragmatism, courage, ambition, spirituality, sociability, restraint and independence.

Evidence is explicit, keyed and diminishing-return. A repeated action contributes less as its score grows. Missing evidence is neutral; not choosing a subject does not mean disliking it. Evidence history is capped, and event keys prevent duplicate processing.

Class progression is synchronised from the player's authoritative `CharacterState.class_levels` when camp idle dialogue is evaluated. Wizard/mage/arcane levels establish arcane interest; cleric/paladin/divine levels establish divine and faith interests; druid/ranger/nature levels establish nature and wilderness interests. This also works for existing saves without a class-level migration.

## Dialogue-choice authoring contract

Companion dialogue choices may optionally include:

```gdscript
{
    "id": "ask_about_spellcraft",
    "label": "Ask Reyna what she knows about spellcraft.",
    "protagonist_topic": "arcane_magic",
    "protagonist_evidence": {
        "interests": {"arcane_magic": 1.0},
        "tendencies": {"curiosity": 0.25},
        "shared_topic": "arcane_magic",
        "shared_interest_weight": 1.0
    }
}
```

The companion conversation builder attaches the stable companion ID to its choices. When a companion dialogue choice carrying `protagonist_evidence` is successfully resolved by the companion dialogue service, the Hollow Tankard dialogue adapter records it using a world-time event key. Choices without this metadata do not influence development. Do not infer traits by keyword-scanning the displayed prose; authors must choose the evidence deliberately.

A future generalisation can move this one adapter call into the shared campaign conversation controller when non-companion NPC dialogue also needs to contribute evidence. The current contract deliberately starts with companion conversations, which are the relevant path for relationship-specific idle banter.

## Eligibility and selection

A protagonist idle exchange requires all of the following:

- The companion is currently in the active party and can act.
- The protagonist has enough global interest in the subject (initial score threshold: 1.5).
- The protagonist has established a shared interest in that subject with this particular companion (initial score threshold: 1.5; normally around two deliberate conversations).
- The companion relationship has meaningful familiarity, trust and friendship (initial thresholds: 25 familiarity, 25 trust and 30 friendship).
- Authored dialogue exists for that companion/topic pairing.

The highest-scoring eligible topics are considered, with limited variation to avoid always selecting the same line. Wren is the first-priority companion because the initial party contains only the protagonist and Wren. Her conversation includes low-stakes topics about sword practice, travelling, campcraft, animals, old stories, people, magic, camp food and weather. This provides a varied first-party test without requiring other recruits. Reyna offers spellcraft and wilderness, Mirabel offers magical theory and history, Alden offers divine magic and faith, and Fenn offers nature magic. Selecting these options records shared-interest evidence. The matching idle dialogue pool includes Reyna and Mirabel for arcane magic, Alden for divine magic, Fenn for nature magic, Mirabel for history, and Reyna for wilderness.

The protagonist is included only in an occasional ambient slot (every third scheduled evening exchange, or when fewer than two companions are available). The player is never added to companion pair selection. The existing two-line exchange presentation is reused. Companions pause for their lines; the protagonist is not paused and remains under direct player control.

An idle exchange does not change any relationship axis. A saved eight-in-game-hour topic cooldown prevents repetitive lines without rewarding or penalising the player for autonomous chatter.

## Save compatibility

The new state is an optional versioned member of the existing companion campaign runtime snapshot. Older saves restore with an empty development state and synchronise current class levels lazily. Existing companion relationship values, quest state and dialogue history remain authoritative.

## Deliberate first-pass limits

- This is an authored dialogue framework, not generative dialogue.
- No broad personality labels are exposed to the player.
- No arbitrary NPC dialogue is inferred from the player's build.
- The first idle pool is deliberately small and only unlocks after demonstrated shared interest and relationship. Wren has the broadest initial pool so the two-person starting party can exercise the system on its own.
- Evidence must be added to specific dialogue choices as those content paths are authored or revised.
- Non-camp idle chatter and non-companion dialogue evidence are future extensions, not claimed as integrated here.

## Regression coverage

`tests/test_protagonist_development.gd` covers evidence idempotency, score persistence, companion-specific interest, relationship gating, protagonist-led exchange construction, and campaign runtime save/restore.
