# Chief Skarnub dialogue and trust port

## Source
- `Hex-crpg/campaign2Dialogue.js`: `chief_skarnub`, `offerGoblinFavor`.
- `Hex-crpg/campaign2World.js`: `buildGoblinCamp`, including the 60-gold gift requirement and the original one-time `giftedIn` unlock.

## Implemented in this pass
- Persistent relationship profile for Chief Skarnub, using the existing non-companion relationship store and save/load bridge.
- Source-authored opening greeting and the initial bargain, read-the-chief, threat and leave choices.
- The source's 60-gold gift gate, implemented as a one-time keyed relationship event. It deducts no inventory itself: the runtime caller receives the validated remaining-gold result and must apply the transaction to the player's CharacterState.
- Gift raises persistent trust by 20 and familiarity by 2; these are the initial relationship-system tuning values for the source's boolean `giftedIn` milestone. The keyed event prevents paying repeatedly to farm trust.
- Gift unlocks the source-authored "You don't have to leave. Stay." alliance offer.
- CampaignJournal registration/start for `goblin_threat` when the player opens favour negotiations.
- Source-authored favour menu, including the Hollowmere raid option only at goblin standing 25 or higher.
- Initial post-alliance dialogue for the mine raid and scout-note / Northwatch follow-up.
- `resolve_favour` now applies the source-authored kingdom/goblin reputation changes for scouting, stealing supplies and raiding Emberlode; each favour is keyed in the quest journal to prevent repeat farming. It returns explicit region, reward and Aldric-attitude effect descriptors.
- `resolve_threat` now applies the mutually exclusive diplomacy, permanent-alliance, assault, stealth-succession and betrayal reputation outcomes, completes `goblin_threat`, and returns the source-authored region/XP/Aldric consequence descriptors. Diplomacy requires goblin standing 40; alliance requires the recorded 60-gold gift.

## Live dialogue routing and remaining work

- PR #710 (stacked on #707) routes Chief Skarnub's live greeting through the shared local dialogue service. The route now exposes the 60-gold gift, favour negotiation/menu, relationship read, threat response, high-standing diplomacy and permanent-alliance branches.
- The gift transaction now deducts player gold exactly once and persists the chief's trust/familiarity milestone through `PersistentCharacterRelationshipStore`. The gift unlocks the alliance choice.
- Favour choices now apply their source reputation and journal consequences, region effects, XP and mine-raid gold. The 25-standing Hollowmere raid remains a distinct betrayal resolution.
- Alliance/diplomacy choices now apply their campaign rewards, Aldric relationship changes and the persistent `ser_aldric_rescued` world flag. A pending-departure flag is recorded for the betrayal path when the source consequence requires Aldric to leave.
- The allied chief's mine-raid and scout-note/Northwatch follow-up dialogue remains routed through the existing shared service.

Still outstanding:
- End-to-end in-world interaction validation for the streamed chief actor after #707 lands.
- The source's dynamic `readTheRoom` / `getLeverageOptions` skill/leverage text is represented by a persistent relationship read, not yet a full context-sensitive skill check.
- The captive Aldric's physical camp presentation and captive-to-recruitment transition remain separate from the party companion record; the rescue flag is not proof that the actor has been physically freed or recruited.
- PR #711 routes Nix's patron-question dialogue through the live NPC interaction service and hands alliance recruitment to the shared companion recruitment path. Stealth succession remains explicitly gated on the future chief-assassination world flag and is not presented as a working stealth system.
- Connect the camp's guards, finite patrols and scout-note prop to the streamed world actor/interaction system, and extend the post-Northwatch war-mission branch after its required siege systems are available.

This is a content/state and dialogue-routing milestone, not a claim that the Skarn-tooth camp is already a fully playable 3D location.
