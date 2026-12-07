# Party conversation dynamics port

Source: `ScottENOC/Hex-crpg/partyConversationDynamics.js`.

## Implemented in Silverhart

- Player choice evidence is written through `CompanionCampaignRuntimeStore.record_player_choice()` and the existing persistent `PlayerBehaviourEvidenceState`. Stable evidence keys prevent a replayed choice from inflating a tag score.
- Semantic behaviour tags are scored cumulatively and can gate optional player answers. The source triad's hierarchical and delegate answers now use the source threshold and remain hidden until the player has demonstrated the corresponding pattern.
- Character class levels, race and skill ranks can qualify a perspective. `find_contributors()` searches the active party, including the player when requested, and ranks qualified skill contributors.
- Source companion public/whisper/defer profiles and the source Queen Seraphine policy tags/reaction text are retained. Reaction delivery uses `CompanionPartyReactionService`, which only trusts a fresh verified perception snapshot; unavailable or stale perception defers rather than guessing.
- Private reaction dialogue uses the existing shared private-reaction response flow, including listen/later/close outcomes and behaviour evidence.

## Deliberate Silverhart adaptations

- Behaviour evidence is not a morality score. The source's semantic tags remain authored evidence; individual dialogue content decides which tags matter.
- Character expertise is read from `CharacterState.class_levels`, `skills`, `free_skill_ranks` and `npc_innate_skills`. No parallel progression or skill system is introduced.
- Hearing and privacy are not inferred from raw distances in this service. Silverhart's verified perception snapshot is authoritative.
- Queen Seraphine's governance dialogue arc is not yet in Silverhart's campaign content. Its source outcome tags and reactions are ported as `queen_reactions()`, ready for the Queen dialogue integration; no nonexistent Queen choices are fabricated.

## Validation

`tests/test_party_conversation_dynamics_service.gd` covers idempotent evidence, save/restore, behaviour-gated options, skill/class contributor qualification and Queen reaction routing. The triad service regression also covers the actual player-facing option flow.
