# Party conversation dynamics port

Source: `ScottENOC/Hex-crpg/partyConversationDynamics.js`.

## Implemented in Silverhart

- Player choice evidence is written through `CompanionCampaignRuntimeStore.record_player_choice()` and the existing persistent `PlayerBehaviourEvidenceState`. Stable evidence keys prevent a replayed choice from inflating a tag score.
- Semantic behaviour tags are scored cumulatively and can gate optional player answers. The source triad's hierarchical and delegate answers now use the source threshold and remain hidden until the player has demonstrated the corresponding pattern.
- Character class levels, race and skill ranks can qualify a perspective. `find_contributors()` searches the active party, including the player when requested, and ranks qualified skill contributors.
- Source companion public/whisper/defer profiles and the source Queen Seraphine policy tags are retained. All nine direct policy outcomes record their exact source behaviour tags, with `queen_decides` recording delegation rather than misattributing the Queen's effective policy to the player.
- The six outcomes with source-authored spoken companion reactions now preserve their public, whisper and deferred lines. They route through `CompanionPartyReactionService`, retaining the source one-immediate/one-deferred cap. A fresh verified perception snapshot is required for immediate delivery; unknown or stale perception queues the line rather than guessing who heard it.
- Immediate Queen reactions are returned as `party_reaction_presentation` and displayed by the existing `CampaignAmbientDialoguePresenter` in the active HollowTankard world adapter. Deferred lines use the existing persistent private-reaction queue and privacy rules.
- Private reaction dialogue uses the existing shared private-reaction response flow, including listen/later/close outcomes and behaviour evidence.

## Deliberate Silverhart adaptations

- Behaviour evidence is not a morality score. The source's semantic tags remain authored evidence; individual dialogue content decides which tags matter.
- Character expertise is read from `CharacterState.class_levels`, `skills`, `free_skill_ranks` and `npc_innate_skills`. No parallel progression or skill system is introduced.
- Hearing and privacy are not inferred from raw distances in this service. Silverhart's verified perception snapshot is authoritative.
- Queen Seraphine's governance dialogue arc is not yet in Silverhart's campaign content. Its source outcome tags and reactions are ported as `queen_reactions()`, ready for the Queen dialogue integration; no nonexistent Queen choices are fabricated.

## Validation

`tests/test_party_conversation_dynamics_service.gd` covers idempotent evidence, save/restore, behaviour-gated options, skill/class contributor qualification and the Queen tag adapter. `tests/test_seraphine_governance_arc_content.gd` checks all six authored reaction sets, the immediate/deferred pair, exact source lines, and confirms that delegating the decision to the Queen records only the delegation tag and triggers no player-choice interjection. The triad service regression also covers the actual player-facing option flow.
