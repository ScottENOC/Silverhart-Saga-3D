# Companion triad conversation port

Source: `ScottENOC/Hex-crpg/companionTriadConversations.js`.

## Ported

- All 15 authored pair-discussion scenes, including opening positions, the two companion-aligned answers, mediation and listening options.
- A pending-discussion offer with the source six-hour offer cooldown and two-hour expiry.
- Pair eligibility based on both characters being active party members and their directional companion-bond familiarity reaching the source threshold.
- Selection of the most familiar eligible pair, with stable ID tie-breaking.
- Discussion choices routed through the existing companion talk menu and dialogue panel.
- Small, symmetric friendship gain for mediation/listening outcomes, using stable event keys in `WorldSimulation.companion_bonds`.
- One-time scene history and pending state persistence through `CompanionCampaignRuntimeStore`.
- Idle-travel and camp-start offer triggers. Offers are non-blocking; the player joins by speaking to either participant.

## Runtime constraints

The source catalogue contains six characters, including Fenn and Brother Alden. Silverhart's active companion roster is intentionally smaller; triad scenes only become eligible when both authored participants are actually in the party. The scenes are retained in the content catalogue without making NPCs recruitable. Dagna is not present in the source file, so she has no invented triad scenes in this port; authored Dagna pair discussions remain a separate content gap.

The source's behaviour-shaped hierarchical and delegate answers are now backed by `PartyConversationDynamicsService`. They appear only after the corresponding authored behaviour evidence reaches the source threshold; the base four options remain unchanged. Triad outcomes record semantic choice evidence and apply the source's positive/negative pair-bond direction.

The service reuses `PlayerBehaviourEvidenceState` for persistence, `CharacterState` class/skill data for perspective qualification and expertise lookup, and `CompanionPartyReactionService` for public/whisper/deferred routing. That reaction service requires a fresh verified perception snapshot; unknown hearing/privacy is deferred rather than guessed.

The source's Queen Seraphine outcome tags and authored companion reactions are also present in the service adapter. Silverhart does not yet contain the corresponding Queen governance dialogue arc, so those reactions are exposed through `queen_reactions()` for the Queen dialogue port rather than being attached to a nonexistent choice handler. This is an explicit integration dependency, not a claim that Queen Seraphine's full dialogue is already playable.

## Validation

`tests/test_companion_triad_conversation_service.gd` checks the full 15-scene catalogue, familiarity gating, participant-only menu exposure, opening and response resolution, directional friendship changes, one-time scene exhaustion, and save/restore.
