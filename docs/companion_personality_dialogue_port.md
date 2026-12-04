# Companion personality conversation port

Source: `ScottENOC/Hex-crpg/companionPersonalityConversations.js` (main).

## Ported content

All six authored companion pools are included, with two topics per companion and three authored variants per topic:

- Wren Talbot — mercy/accountability; freely chosen loyalty
- Ser Aldric Thorne — duty and its purpose; justice and restraint
- Mirabel Quill — dangerous knowledge; freedom and commitment
- Fenn Oakheart — stewardship; tradition and independent judgement
- Reyna Fletcher — earned trust; correctable institutions
- Brother Alden — compassion that takes sides; remembering individual names

The Alden names topic retains its source quest-presence gate for `alden_uncounted`. Topics do not expose relationship scores or tell the player which campaign choice a companion prefers.

## Silverhart runtime mapping

The content lives in `CompanionPersonalityDialogueContent`. `CompanionPersonalityDialogueService` exposes eligible topics through the existing `CompanionCampaignDialogueService` talk menu and returns ordinary dialogue payloads for the existing panel. It does not create a parallel dialogue framework.

Each topic retains its source priority, six/seven-day cooldown and three-use limit. Variant selection advances through the three authored lines and then exhausts the topic. Use counts and cooldown timestamps are included in `CompanionCampaignRuntimeStore` save data.

## Validation

`tests/test_companion_personality_dialogue_service.gd` checks all six pools, all 36 authored variants, party eligibility, cooldowns, exhaustion and save/load persistence. The test is registered in PR focused validation.
