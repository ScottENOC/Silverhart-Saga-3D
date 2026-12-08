# Companion evergreen conversation-memory port

## Source contract

Hex-crpg's `companionConversationMemory.js` maintains per-companion topic-use state, a meaningful-conversation history capped at 40 entries, the most recent meaningful conversation, and the last selected line variant. Its default hub presents four eligible topics, ranked by salience:

- authored priority;
- +15 for an unused topic;
- a repeat-use penalty capped at 18 points;
- +10 for reactive topics;
- +18 for story-milestone topics.

The source uses campaign/world time for cooldowns and max-use gates. Silverhart retains its existing campaign-time eligibility checks and authored quest/relationship variants.

## Silverhart implementation

- `topics_for_companion` and `topics_for_character` continue to expose the complete eligible inventory to tests and other campaign systems.
- The player-facing companion and world-NPC dialogue hubs now use `suggested_topics_for_companion` / `suggested_topics_for_character`, which apply the source default limit and salience ordering.
- Per-companion memory records each meaningful topic, subject, campaign timestamp, use count and selected authored line variant. It retains the last meaningful entry and the most recent 40 history entries.
- The existing `CompanionCampaignRuntimeStore` already serializes this service's state, so the additional history is saved and restored with the campaign without a parallel persistence mechanism.
- Full eligible topic inventory remains available to quest/domain services; the four-topic limit applies only to the player-facing evergreen suggestions.

## Validation

`tests/test_companion_evergreen_dialogue_service.gd` covers salience ranking, the four-topic limit, exact variant/history recording, save/restore, and the 40-entry history cap, alongside the existing source topic and eligibility regressions.
