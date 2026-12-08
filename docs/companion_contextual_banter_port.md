# Companion contextual banter port

Source: `ScottENOC/Hex-crpg/companionContextualBanter.js` (main).

## Authored content included

- Six core companions: Wren Talbot, Ser Aldric Thorne, Mirabel Quill, Fenn Oakheart, Reyna Fletcher and Brother Alden.
- All 15 companion-pair banter sets (three exchanges per pair, 45 exchanges total).
- All 30 companion-opinion lines (each companion's opinion of the other five).
- All 62 contextual reactions across ten event categories: hard fight, player badly hurt, companion badly hurt, camp ambush, first shared tent, return home, first shared watch, rainy camp, relationship strain and reconciliation. Wren has two extra variants in the source.

## Silverhart runtime mapping

`CompanionContextualBanterContent` holds the source-authored text. `CompanionContextualBanterService` selects it and integrates with the existing campaign conversation service and campaign coordinator.

Pair relationships use `WorldSimulation.companion_bonds`, not a second warmth meter. The source pair-warmth values seed only missing familiarity, friendship and trust baselines. Romance and attraction begin unchanged and are never inferred from banter. Directional bonds and their history are already part of the world save; event queues, visit counts, cooldowns and pair selection are saved by `CompanionCampaignRuntimeStore`.

Autonomous pair banter observes the source's three-hour general cooldown and four-hour per-pair cooldown. Companion opinions become available after pair familiarity reaches 18 and respect the source two-day topic cooldown. Context events are offered as normal companion-talk topics so they do not interrupt combat or overwrite another dialogue panel.

Camp start, combat start/end, party movement and relationship transitions are connected through `CampaignCoordinator`. Location-return reactions are exposed through `notify_location_changed` for the location host to call when it has a confirmed location transition.

## Validation

`tests/test_companion_contextual_banter_service.gd` covers all six content profiles, all pairings, relationship seeding, banter selection, opinion eligibility/cooldown, contextual event consumption, camp triggers and persistence.
