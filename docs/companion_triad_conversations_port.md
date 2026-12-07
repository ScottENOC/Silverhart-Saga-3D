# Companion triad conversation port

Source: `ScottENOC/Hex-crpg/companionTriadConversations.js`.

## Ported

- All 15 authored pair-discussion scenes, including opening positions, the two companion-aligned answers, mediation and listening options.
- A pending-discussion offer with the source six-hour offer cooldown and two-hour expiry.
- Source behaviour-shaped extra answers: a hierarchical “take over” response at `hierarchical >= 3`, and a delegation response at `delegates_judgement >= 3`; only one extra answer is shown.
- Triad choices now record their authored behaviour tags through the persistent player-evidence store. Taking over modestly reduces the pair bond; delegation, mediation and listening modestly improve it.
- Pair eligibility based on both characters being active party members and their directional companion-bond familiarity reaching the source threshold.
- Selection of the most familiar eligible pair, with stable ID tie-breaking.
- Discussion choices routed through the existing companion talk menu and dialogue panel.
- Small, symmetric friendship gain for mediation/listening outcomes, using stable event keys in `WorldSimulation.companion_bonds`.
- One-time scene history and pending state persistence through `CompanionCampaignRuntimeStore`.
- Idle-travel and camp-start offer triggers. Offers are non-blocking; the player joins by speaking to either participant.

## Runtime constraints

The source catalogue contains six characters, including Fenn and Brother Alden. Silverhart's active companion roster is intentionally smaller; triad scenes only become eligible when both authored participants are actually in the party. The scenes are retained in the content catalogue without making NPCs recruitable. Dagna is not present in the source file, so she has no invented triad scenes in this port; authored Dagna pair discussions remain a separate content gap.

The optional answers use the shared `CompanionBehaviourDialogueService` and the already-persistent player behaviour evidence store. The service only reveals authored variants after their source thresholds are met; it does not invent dialogue. The generic service also supports authored race/class/skill perspectives and party expertise queries using real `CharacterState` data.

## Validation

`tests/test_companion_triad_conversation_service.gd` checks the full 15-scene catalogue, familiarity gating, participant-only menu exposure, opening and response resolution, directional friendship changes, one-time scene exhaustion, and save/restore.
