# Campaign 2 dialogue call-site ledger

**Source:** `ScottENOC/Hex-crpg/campaign2Dialogue.js`  
**Source branch:** `main`  
**Source commit:** `4de96f16889d43cae91e03832c8eb1c1b4b00e42`  
**Source size:** 6013 lines  
**Scope:** direct `showDialogue(...)` call-sites in this file only. This excludes companion/evergreen modules, ambient chatter, dynamic dialogue builders and the separate keyed `dialogue.js` entries.

## How to use this ledger

Each row is one syntactic call-site, not one spoken line. A single call-site may contain several follow-up lines and multiple choices. Record the target dialogue resource/service and then verify speaker, entry conditions, choice availability, state effects, repeat behaviour and save/load persistence before marking it complete.

Statuses: `unreconciled`, `mapped_unverified`, `branch_tested`, `runtime_validated`. All rows begin `unreconciled`; do not advance a row merely because similar wording exists in the target.

| Call-site | Source line | Source excerpt | Target mapping | Status |
|---:|---:|---|---|---|
| 1 | 77 | `window.showDialogue(npc, "Spare a coin? Times are hard in Hollowmere just now. Wasn't always like this.", [` | — | unreconciled |
| 2 | 90 | `window.showDialogue(npc, "Business is good these days — Hollowmere's doing well for itself. Care to see my wares? Just trinkets, nothing you can't liv` | — | unreconciled |
| 3 | 108 | `window.showDialogue(npc, text, [{ label: "Thanks for the news.", action: () => {} }]);` | — | unreconciled |
| 4 | 114 | `window.showDialogue(npc, greeting, [` | — | unreconciled |
| 5 | 123 | `window.showDialogue(npc, greeting, [` | — | unreconciled |
| 6 | 131 | `window.showDialogue(npc, "Quiet little village, Hollowmere. Most days, anyway.", [` | — | unreconciled |
| 7 | 134 | `window.showDialogue(npc, "My cousin rode with the Silverhart levy up to the borderlands, fighting off orc raiders. Last letter said the raids have got` | — | unreconciled |
| 8 | 138 | `window.showDialogue(npc, "My cousin rode with the Silverhart levy up to the borderlands, fighting off orc raiders. Last letter said the raids have got` | — | unreconciled |
| 9 | 160 | `window.showDialogue(npc, "Good bout, that. I'll get my revenge one of these days.", brawlOptions);` | — | unreconciled |
| 10 | 163 | `window.showDialogue(npc, "First time in Hollowmere? Mind the Ironbond lot if they're about.", [` | — | unreconciled |
| 11 | 167 | `window.showDialogue(npc, "Ha! Thought you'd never ask. Don't hold back on my account.", [` | — | unreconciled |
| 12 | 174 | `window.showDialogue(npc, "Only that the levies keep marching north. Orc raiders on the border, apparently — worse than usual this year. Half tempted t` | — | unreconciled |
| 13 | 185 | `window.showDialogue(npc, "Three of our men were due back from Hollowmere weeks ago. Never arrived, never sent word. You wouldn't know anything about t` | — | unreconciled |
| 14 | 193 | `window.showDialogue(npc, "Three of our men went missing near here a while back. Left enough behind that we know what happened, at least — small mercy ` | — | unreconciled |
| 15 | 205 | `window.showDialogue(npc, anyDone` | — | unreconciled |
| 16 | 240 | `window.showDialogue(npc, prompt, subOptions);` | — | unreconciled |
| 17 | 244 | `window.showDialogue(npc, "Name it and I'll build it, so long as you bring the materials — or the coin to cover them.", options);` | — | unreconciled |
| 18 | 248 | `window.showDialogue(npc, "Well, at least someone's finally doing something with that place. Better a living soul than another empty house drawing rats` | — | unreconciled |
| 19 | 253 | `window.showDialogue(npc, "That empty manor's been sitting there for years — no heir, no upkeep, just an eyesore drawing rats and worse. The crown real` | — | unreconciled |
| 20 | 259 | `window.showDialogue(npc, "I know what you are. Get away from my horses.", [{ label: "...", action: () => {} }]);` | — | unreconciled |
| 21 | 263 | `window.showDialogue(npc, "Fine animals, every one — but they're wasted on someone who's never learned to sit a saddle. Come back once you've picked up` | — | unreconciled |
| 22 | 279 | `window.showDialogue(npc, 'A ${tier.label.toLowerCase()} horse runs ${price} gold — pick your color.', colorOptions);` | — | unreconciled |
| 23 | 302 | `window.showDialogue(npc, '${window.HORSE_PRICE} gold buys you a plain horse — pay more and it comes already trained, with armor to match. I can also f` | — | unreconciled |
| 24 | 311 | `window.showDialogue(npc, "Out. Now. Before you frighten the other customers.", [{ label: "...", action: () => {} }]);` | — | unreconciled |
| 25 | 318 | `window.showDialogue(npc, "Mm? Oh — we're closed for the night. Come back after sunrise.", [{ label: "Sorry to wake you.", action: () => {} }]);` | — | unreconciled |
| 26 | 321 | `window.showDialogue(npc, "Something for court, or something plainer for the road? Either way, it's all just for show — doesn't stop a blade any better` | — | unreconciled |
| 27 | 328 | `window.showDialogue(npc, "Not to you. Not for any price.", [{ label: "...", action: () => {} }]);` | — | unreconciled |
| 28 | 332 | `window.showDialogue(npc, "Shop's closed. Wares like these don't sell themselves at all hours — try again in the morning.", [{ label: "Fair enough.", a` | — | unreconciled |
| 29 | 335 | `window.showDialogue(npc, "Every piece here is genuine, and priced like it. Careful browsing — some of these will empty a purse fast.", [` | — | unreconciled |
| 30 | 342 | `window.showDialogue(npc, "Not to you.", [{ label: "...", action: () => {} }]);` | — | unreconciled |
| 31 | 358 | `window.showDialogue(npc, tone, [` | — | unreconciled |
| 32 | 372 | `window.showDialogue(npc, "We're still finding our feet out here. Come back once the Company's better established in these parts.", [{ label: "I'll che` | — | unreconciled |
| 33 | 376 | `window.showDialogue(npc, "The Company doesn't arm strangers. Prove you're worth the trust and we'll talk.", [{ label: "Understood.", action: () => {} ` | — | unreconciled |
| 34 | 379 | `window.showDialogue(npc, "Ironbond doesn't stock what the crown's armorers do — we stock what they can't get anymore.", [` | — | unreconciled |
| 35 | 390 | `window.showDialogue(npc, "You're not welcome here. Corvin's word, not mine — take it up with him if you've got a death wish.", [{ label: "...", action` | — | unreconciled |
| 36 | 399 | `window.showDialogue(npc, hasHeavyRogue` | — | unreconciled |
| 37 | 423 | `action: () => window.showDialogue(npc, "You've earned enough trust for this: the Guild's had its own way in and out of this city for longer than the C` | — | unreconciled |
| 38 | 458 | `action: () => window.showDialogue(npc, "There's a job, if you're feeling bold. A crew calling themselves free of the Guild is squatting some old sea-c` | — | unreconciled |
| 39 | 474 | `action: () => window.showDialogue(npc, "Sea-caves west of the road. Rook Talvane and whatever's left of his crew. You'll know it when you smell the br` | — | unreconciled |
| 40 | 481 | `action: () => window.showDialogue(npc, "Blew it once already, did you? Rook's crew will be jumpy now. Still owe us that cache.", [` | — | unreconciled |
| 41 | 488 | `window.showDialogue(npc, member` | — | unreconciled |
| 42 | 497 | `window.showDialogue(npc, "You've got some nerve, showing your face here after that. Walk away while you still can.", [{ label: "...", action: () => {}` | — | unreconciled |
| 43 | 503 | `window.showDialogue(npc, "Perrin Vance's strongbox, at the general goods store. Get in, get it, don't get seen. Come back when it's done — or when you` | — | unreconciled |
| 44 | 518 | `window.showDialogue(npc, "Wasn't the quiet way I'd have picked, but the debt's the debt. Rougher than the guild likes, but it's done.", [` | — | unreconciled |
| 45 | 523 | `window.showDialogue(npc, "Marsh Dobbins, out in the Warrens. He's been ducking our collector for a month. However you get it out of him, get it.", [` | — | unreconciled |
| 46 | 541 | `window.showDialogue(npc, "Good. The Crown's ear on us just went quiet — that's worth more to me than the coin. You've got real weight now.", [` | — | unreconciled |
| 47 | 546 | `window.showDialogue(npc, "Silas Crane. He's been selling us out to the Crown for months. Doesn't matter how — just make sure he doesn't talk again.", ` | — | unreconciled |
| 48 | 555 | `window.showDialogue(npc, "The Chancellor's own strongbox, in the council chamber. This is the one that matters — don't get caught, and don't come back` | — | unreconciled |
| 49 | 561 | `window.showDialogue(npc, "You robbed the Chancellor blind and walked out clean. That's not odd jobs anymore — that's legend. You're one of us, no ques` | — | unreconciled |
| 50 | 567 | `window.showDialogue(npc, "There's one more thing, if you've got the nerve for it. The Chancellor keeps a strongbox in the council chamber — Kingdom se` | — | unreconciled |
| 51 | 602 | `window.showDialogue(npc, "Twice now you've come through. There's bigger work for a full member of this guild — keep earning it.", [` | — | unreconciled |
| 52 | 608 | `window.showDialogue(npc, "You've done right by us twice now. There's a harder job, if you want it — Silas Crane's been selling word of guild business ` | — | unreconciled |
| 53 | 624 | `window.showDialogue(npc, "Clean work, the strongbox. You're one of ours now, in the loose sense — odd jobs, the fence's ordinary stock. There's actual` | — | unreconciled |
| 54 | 644 | `window.showDialogue(npc, rogueGreeting, [` | — | unreconciled |
| 55 | 680 | `window.showDialogue(npc, standing >= 50` | — | unreconciled |
| 56 | 694 | `window.showDialogue(npc, "Whatever you're selling, I'm not buying. And whatever I owe, I don't have it. Move along.", [{ label: "...", action: () => {` | — | unreconciled |
| 57 | 698 | `window.showDialogue(npc, "We're square. I told you, I'm good for it.", [{ label: "See that you stay that way.", action: () => {} }]);` | — | unreconciled |
| 58 | 708 | `window.showDialogue(npc, "Look, I know why you're here. I just need more time, I—", [` | — | unreconciled |
| 59 | 712 | `window.showDialogue(npc, "...Corvin. Right. Here — take it, just don't let him send anyone worse next time.", [` | — | unreconciled |
| 60 | 732 | `window.showDialogue(npc, "Don't know what you've heard, but I'm nobody. Just a man minding his own business.", [{ label: "...", action: () => {} }]);` | — | unreconciled |
| 61 | 741 | `window.showDialogue(npc, "I've heard what you've become. Take your coin somewhere else.", [{ label: "...", action: () => {} }]);` | — | unreconciled |
| 62 | 745 | `window.showDialogue(npc, "Store's shut for the night — I'm asleep back here. Come by after sunrise.", [{ label: "Sorry to bother you.", action: () => ` | — | unreconciled |
| 63 | 763 | `window.showDialogue(npc, "Welcome to Hallow's Goods. Soldier-grade gear, fair prices — what's left of my stock, anyway.", [` | — | unreconciled |
| 64 | 772 | `window.showDialogue(npc, "That delivery business is sorted, thanks to you.", [{ label: "Anytime.", action: () => {} }]);` | — | unreconciled |
| 65 | 779 | `window.showDialogue(npc, "Killed the little thief, did you? Where's my delivery, then?", [{ label: "...", action: () => {} }]);` | — | unreconciled |
| 66 | 787 | `window.showDialogue(npc, "My goods! Much obliged, traveler.", [{ label: "Happy to help.", action: () => {} }]);` | — | unreconciled |
| 67 | 789 | `window.showDialogue(npc, "That goblin scout's still out there with my delivery, far as I know.", [{ label: "I'll deal with it.", action: () => {} }]);` | — | unreconciled |
| 68 | 793 | `window.showDialogue(npc, "A goblin scout snatched a delivery of mine not far from here — just south and west of the shop. Little thing, shouldn't be h` | — | unreconciled |
| 69 | 829 | `window.showDialogue(npc, "Everything here came off someone who isn't using it anymore. Coin's coin, and I don't ask questions — you shouldn't either.", [` | `CampaignLocalQuestDialogueService.dialogue_for_npc(bone_trader)` → `bone_trader_open_shop` → `CampaignMerchantService`; `tests/test_bone_trader_dialogue_route.gd`, `tests/test_campaign_merchant_service.gd`, `tests/test_bone_trader_runtime_spawn.gd` | branch_tested |
| 70 | 839 | `window.showDialogue(npc, "My boy Tam's always off exploring — never listens. But it's been since yesterday, and he always comes home by dark. He was h` | `HollowTankard` generic NPC interaction → `CampaignLocalQuestDialogueService.dialogue_for_npc(hendra_wells)` / `greeting_for_character` → `MissingChildQuestContent`; Hendra has authored opening placement in `HOLLOWMERE_PLACEMENTS.CHARACTER_STARTS`; `tests/test_campaign_quest_service.gd` (`_test_missing_child_quest_time_branches`) covers dialogue states, 3-day branch, outcomes and journal persistence; Tam/wolf actor presentation remains a world-adapter gap | branch_tested |
| 71 | 860 | `window.showDialogue(npc, "Please, if you find anything out there...", [{ label: "I'm still looking.", action: () => {} }]);` | `HollowTankard` generic NPC interaction → `CampaignLocalQuestDialogueService.dialogue_for_npc(hendra_wells)` / `greeting_for_character` → `MissingChildQuestContent`; Hendra has authored opening placement in `HOLLOWMERE_PLACEMENTS.CHARACTER_STARTS`; `tests/test_campaign_quest_service.gd` (`_test_missing_child_quest_time_branches`) covers dialogue states, 3-day branch, outcomes and journal persistence; Tam/wolf actor presentation remains a world-adapter gap | branch_tested |
| 72 | 864 | `window.showDialogue(npc, "Tam! Oh, thank the gods!", [` | `HollowTankard` generic NPC interaction → `CampaignLocalQuestDialogueService.dialogue_for_npc(hendra_wells)` / `greeting_for_character` → `MissingChildQuestContent`; Hendra has authored opening placement in `HOLLOWMERE_PLACEMENTS.CHARACTER_STARTS`; `tests/test_campaign_quest_service.gd` (`_test_missing_child_quest_time_branches`) covers dialogue states, 3-day branch, outcomes and journal persistence; Tam/wolf actor presentation remains a world-adapter gap | branch_tested |
| 73 | 879 | `window.showDialogue(npc, "You... you found him. Oh, Tam.", [` | `HollowTankard` generic NPC interaction → `CampaignLocalQuestDialogueService.dialogue_for_npc(hendra_wells)` / `greeting_for_character` → `MissingChildQuestContent`; Hendra has authored opening placement in `HOLLOWMERE_PLACEMENTS.CHARACTER_STARTS`; `tests/test_campaign_quest_service.gd` (`_test_missing_child_quest_time_branches`) covers dialogue states, 3-day branch, outcomes and journal persistence; Tam/wolf actor presentation remains a world-adapter gap | branch_tested |
| 74 | 893 | `window.showDialogue(npc, "Thank you again, for what it's worth now.", [{ label: "...", action: () => {} }]);` | `HollowTankard` generic NPC interaction → `CampaignLocalQuestDialogueService.dialogue_for_npc(hendra_wells)` / `greeting_for_character` → `MissingChildQuestContent`; Hendra has authored opening placement in `HOLLOWMERE_PLACEMENTS.CHARACTER_STARTS`; `tests/test_campaign_quest_service.gd` (`_test_missing_child_quest_time_branches`) covers dialogue states, 3-day branch, outcomes and journal persistence; Tam/wolf actor presentation remains a world-adapter gap | branch_tested |
| 75 | 900 | `window.showDialogue(npc, "Wolves been at my pasture the past few nights. Lost two sheep already — can't fight 'em off alone anymore.", [` | `HollowTankard` Old Mac interaction → `FarmWolvesQuest.greeting/resolve_dialogue_choice`; `_check_farm_wolf_proximity` → `_start_farm_wolf_encounter`; `tests/test_farm_wolves_quest.gd`, `tests/test_farm_wolves_quest_lifecycle.gd` | branch_tested |
| 76 | 920 | `window.showDialogue(npc, "They usually come round the pasture fence, after dark. Best go take a look.", [` | `HollowTankard` Old Mac interaction → `FarmWolvesQuest.greeting/resolve_dialogue_choice`; `_check_farm_wolf_proximity` → `_start_farm_wolf_encounter`; `tests/test_farm_wolves_quest.gd`, `tests/test_farm_wolves_quest_lifecycle.gd` | branch_tested |
| 77 | 929 | `window.showDialogue(npc, "Still hear 'em out there. Best finish the job.", [{ label: "Back to it.", action: () => {} }]);` | `HollowTankard` Old Mac interaction → `FarmWolvesQuest.greeting/resolve_dialogue_choice`; `_check_farm_wolf_proximity` → `_start_farm_wolf_encounter`; `tests/test_farm_wolves_quest.gd`, `tests/test_farm_wolves_quest_lifecycle.gd` | branch_tested |
| 78 | 931 | `window.showDialogue(npc, "You got 'em! By God, every last one. That's a weight off, truly.", [` | `HollowTankard` Old Mac interaction → `FarmWolvesQuest.greeting/resolve_dialogue_choice`; `_check_farm_wolf_proximity` → `_start_farm_wolf_encounter`; `tests/test_farm_wolves_quest.gd`, `tests/test_farm_wolves_quest_lifecycle.gd` | branch_tested |
| 79 | 951 | `window.showDialogue(npc, "Pasture's quiet now, thanks to you.", [{ label: "Good.", action: () => {} }]);` | `HollowTankard` Old Mac interaction → `FarmWolvesQuest.greeting/resolve_dialogue_choice`; `_check_farm_wolf_proximity` → `_start_farm_wolf_encounter`; `tests/test_farm_wolves_quest.gd`, `tests/test_farm_wolves_quest_lifecycle.gd` | branch_tested |
| 80 | 964 | `window.showDialogue(npc, "Something on your mind?", [` | — | unreconciled |
| 81 | 993 | `window.showDialogue(npc, "That disciple was one thread. Whatever she served isn't done — there are crypts north of here, past that ruined house, that ` | `CampaignLocalQuestDialogueService._captain_dialogue_with_counsel` → `DiscipleExposedContent.dialogue_for_captain` / `NecromancerHuntQuestContent.dialogue_for_captain`; choice resolution in `CampaignLocalQuestDialogueService`; `tests/test_campaign_quest_service.gd` (`_test_disciple_exposed_source_flow`, `_test_necromancer_hunt_source_flow`, lichdom resolution cases) | branch_tested |
| 82 | 1009 | `window.showDialogue(npc, "Careful going in. Whatever's down there has had a long time to get stronger.", [{ label: "I'll manage.", action: () => {} }]` | `CampaignLocalQuestDialogueService._captain_dialogue_with_counsel` → `DiscipleExposedContent.dialogue_for_captain` / `NecromancerHuntQuestContent.dialogue_for_captain`; choice resolution in `CampaignLocalQuestDialogueService`; `tests/test_campaign_quest_service.gd` (`_test_disciple_exposed_source_flow`, `_test_necromancer_hunt_source_flow`, lichdom resolution cases) | branch_tested |
| 83 | 1016 | `window.showDialogue(npc, "Corvin Ashgrave. That's the name it goes by now, if it's still a 'who' at all. Whatever it built in that crypt, it finished ` | `CampaignLocalQuestDialogueService._captain_dialogue_with_counsel` → `DiscipleExposedContent.dialogue_for_captain` / `NecromancerHuntQuestContent.dialogue_for_captain`; choice resolution in `CampaignLocalQuestDialogueService`; `tests/test_campaign_quest_service.gd` (`_test_disciple_exposed_source_flow`, `_test_necromancer_hunt_source_flow`, lichdom resolution cases) | branch_tested |
| 84 | 1032 | `window.showDialogue(npc, "Whatever's out there past the crypt, it's had time to get worse. Watch yourself.", [{ label: "I will.", action: () => {} }])` | `CampaignLocalQuestDialogueService._captain_dialogue_with_counsel` → `DiscipleExposedContent.dialogue_for_captain` / `NecromancerHuntQuestContent.dialogue_for_captain`; choice resolution in `CampaignLocalQuestDialogueService`; `tests/test_campaign_quest_service.gd` (`_test_disciple_exposed_source_flow`, `_test_necromancer_hunt_source_flow`, lichdom resolution cases) | branch_tested |
| 85 | 1036 | `window.showDialogue(npc, "You came back changed. I don't know what happened out there, and some days I'm not sure I want to.", [{ label: "...", action` | `CampaignLocalQuestDialogueService._captain_dialogue_with_counsel` → `DiscipleExposedContent.dialogue_for_captain` / `NecromancerHuntQuestContent.dialogue_for_captain`; choice resolution in `CampaignLocalQuestDialogueService`; `tests/test_campaign_quest_service.gd` (`_test_disciple_exposed_source_flow`, `_test_necromancer_hunt_source_flow`, lichdom resolution cases) | branch_tested |
| 86 | 1040 | `window.showDialogue(npc, "Ashgrave's gone for good this time. You've done more for this town than the Watch ever could.", [{ label: "Just doing what's` | `CampaignLocalQuestDialogueService._captain_dialogue_with_counsel` → `DiscipleExposedContent.dialogue_for_captain` / `NecromancerHuntQuestContent.dialogue_for_captain`; choice resolution in `CampaignLocalQuestDialogueService`; `tests/test_campaign_quest_service.gd` (`_test_disciple_exposed_source_flow`, `_test_necromancer_hunt_source_flow`, lichdom resolution cases) | branch_tested |
| 87 | 1043 | `window.showDialogue(npc, "You did what none of us could. Reddale won't forget it.", [{ label: "Just doing what's needed.", action: () => {} }]);` | `CampaignLocalQuestDialogueService._captain_dialogue_with_counsel` → `DiscipleExposedContent.dialogue_for_captain` / `NecromancerHuntQuestContent.dialogue_for_captain`; choice resolution in `CampaignLocalQuestDialogueService`; `tests/test_campaign_quest_service.gd` (`_test_disciple_exposed_source_flow`, `_test_necromancer_hunt_source_flow`, lichdom resolution cases) | branch_tested |
| 88 | 1050 | `window.showDialogue(npc, "Two of my watchmen went out on the east road patrol three days back. Never came home. I fear the worst, but I can't spare an` | No target quest/dialogue handler found for `reddale_missing_watch`; source acceptance expects `triggerReddaleMissingWatch`; no encounter adapter or matching quest test found | unreconciled |
| 89 | 1073 | `window.showDialogue(npc, "Head out along the east road. Whatever got them didn't leave much sign — watch yourself.", [` | No target quest/dialogue handler found for `reddale_missing_watch`; source acceptance expects `triggerReddaleMissingWatch`; no encounter adapter or matching quest test found | unreconciled |
| 90 | 1077 | `window.showDialogue(npc, "Goblins, this far out? That's further than they've ever ranged before — worth knowing, and worth worrying about. My thanks, ` | No target quest/dialogue handler found for `reddale_missing_watch`; source acceptance expects `triggerReddaleMissingWatch`; no encounter adapter or matching quest test found | unreconciled |
| 91 | 1101 | `window.showDialogue(npc, "One more thing, while you're here. Traders coming up the east road talk of tracks that aren't goblin-make — heavier, further` | No target quest/dialogue handler found for `eyes_on_border`; source gate depends on `goblinScoutNoteRead` or an aggressive `goblin_threat` resolution and expects `triggerEyesOnBorder`; no encounter adapter or matching quest test found | unreconciled |
| 92 | 1121 | `window.showDialogue(npc, "Still out there, last I heard. Watch the road east.", [{ label: "On it.", action: () => {} }]);` | No target quest/dialogue handler found for `eyes_on_border`; source gate depends on `goblinScoutNoteRead` or an aggressive `goblin_threat` resolution and expects `triggerEyesOnBorder`; no encounter adapter or matching quest test found | unreconciled |
| 93 | 1123 | `window.showDialogue(npc, "One scout down, and you got a good look at their gear — that's Silverhart border-levy make, not tribal. Someone's testing ho` | No target quest/dialogue handler found for `eyes_on_border`; source gate depends on `goblinScoutNoteRead` or an aggressive `goblin_threat` resolution and expects `triggerEyesOnBorder`; no encounter adapter or matching quest test found | unreconciled |
| 94 | 1140 | `window.showDialogue(npc, "Keep your nose clean in Reddale and we won't have trouble.", [` | — | unreconciled |
| 95 | 1145 | `window.showDialogue(npc, text, [{ label: "Understood.", action: () => {} }]);` | — | unreconciled |
| 96 | 1158 | `window.showDialogue(npc, text, [...followUps, { label: "Noted.", action: () => {} }]);` | — | unreconciled |
| 97 | 1182 | `window.showDialogue(npc, "Captain Rennick runs the watch here — if there's work needs doing, she's the one to ask. Me, I just mind the gate.", baseOpt` | — | unreconciled |
| 98 | 1189 | `window.showDialogue(npc, "Have you decided which way this goes? Ironbond's man is still waiting on an answer.", [` | — | unreconciled |
| 99 | 1220 | `window.showDialogue(npc, "The Ironbond Company sent a man 'round last week — talking protection fees, same as they did in Hollowmere by all accounts. ` | — | unreconciled |
| 100 | 1245 | `window.showDialogue(npc, 'Any progress on "${window.IRONBOND_ARC_MISSION_TYPES[activeMission.type]?.label}"?', [` | — | unreconciled |
| 101 | 1253 | `window.showDialogue(npc, "I'll be honest — pushing back on the Company one shipment at a time feels like bailing out a ship with a cup. Someone above ` | — | unreconciled |
| 102 | 1265 | `window.showDialogue(npc, isMid` | — | unreconciled |
| 103 | 1277 | `window.showDialogue(npc, tone, [` | — | unreconciled |
| 104 | 1291 | `window.showDialogue(npc, "Is that... you found one? A blue stone, just like I asked.", [` | — | unreconciled |
| 105 | 1305 | `window.showDialogue(npc, "Still keeping an eye out for that blue stone? No rush.", [{ label: "I'll find one.", action: () => {} }]);` | — | unreconciled |
| 106 | 1311 | `window.showDialogue(npc, "Welcome to Reddale. Rooms are warm and the ale's better than the road food, I promise you that.\n\nSince you're asking after` | — | unreconciled |
| 107 | 1315 | `window.showDialogue(npc, "Welcome to Reddale. Rooms are warm and the ale's better than the road food, I promise you that.", [` | — | unreconciled |
| 108 | 1324 | `window.showDialogue(npc, "Funny you ask — my mother always wore a blue stone, before we lost everything on the road here. If you ever find one out the` | — | unreconciled |
| 109 | 1334 | `window.showDialogue(npc, text, [{ label: "Thanks.", action: () => {} }]);` | — | unreconciled |
| 110 | 1343 | `window.showDialogue(npc, "I don't sell to your kind. Move along.", [{ label: "...", action: () => {} }]);` | — | unreconciled |
| 111 | 1347 | `window.showDialogue(npc, "Forge's cold and I'm off for the night. Come back with the sun.", [{ label: "Alright.", action: () => {} }]);` | — | unreconciled |
| 112 | 1350 | `window.showDialogue(npc, "Reddale's a waypoint, not a city — but the road wears down blades and armor same as anywhere. I keep enough stock to fix you` | — | unreconciled |
| 113 | 1370 | `window.showDialogue(npc, "Herbs for a cough, a bad hip, a bad night's sleep — that's all I sell. Anything else?", [` | — | unreconciled |
| 114 | 1381 | `window.showDialogue(npc, "Herbs for a cough, a bad hip, a bad night's sleep — that's all I sell. Anything else?", [` | — | unreconciled |
| 115 | 1386 | `window.showDialogue(npc, revealText, [` | — | unreconciled |
| 116 | 1399 | `action: () => window.showDialogue(npc, "\"The Vessel-Seeker\"? I sell herbs. Whatever you think you saw, keep it to yourself — for your own sake, if n` | — | unreconciled |
| 117 | 1416 | `window.showDialogue(npc, "You've a sharp eye. Sharper than most who come through here.", options);` | — | unreconciled |
| 118 | 1429 | `window.showDialogue(npc, "The Baron is occupied. State your business, or don't waste my time.", [` | — | unreconciled |
| 119 | 1435 | `window.showDialogue(npc, text, [...followUps, { label: "Noted.", action: () => {} }]);` | — | unreconciled |
| 120 | 1450 | `window.showDialogue(npc, "I know Ironbond's coin when I smell it on someone. You've been pretending to court their favor so you could slip into my man` | — | unreconciled |
| 121 | 1473 | `window.showDialogue(npc, "A tribute, is it? Let's see it, then.", [` | — | unreconciled |
| 122 | 1489 | `window.showDialogue(npc, "Still no tribute? A red stone isn't so hard to find, surely.", [{ label: "Still looking.", action: () => {} }]);` | — | unreconciled |
| 123 | 1497 | `window.showDialogue(npc, "You look like someone who's been somewhere they shouldn't. Tell me you found something.", [` | — | unreconciled |
| 124 | 1530 | `window.showDialogue(npc, "Still nothing from the guildhouse? Take your time — but not too much of it.", [{ label: "Working on it.", action: () => {} }` | — | unreconciled |
| 125 | 1535 | `window.showDialogue(npc, "Word reached me you were caught snooping around the guildhouse. That's put us both in a poor position. I won't ask that of y` | — | unreconciled |
| 126 | 1540 | `window.showDialogue(npc, "Ironbond's books don't add up, and Voss won't open them for any tax man I send. I need someone who isn't a tax man. Get into` | — | unreconciled |
| 127 | 1570 | `window.showDialogue(npc, "Reddale answers to me, same as the rest of the barony. Mind your business here and we'll get along fine. Bring a gift worth ` | — | unreconciled |
| 128 | 1587 | `window.showDialogue(npc, "Reddale answers to me, same as the rest of the barony. Mind your business here and we'll get along fine.", [` | — | unreconciled |
| 129 | 1605 | `window.showDialogue(npc, "I know why you're really here. The Baron's got you creeping through my guildhouse, doesn't he? Don't bother lying — I've see` | — | unreconciled |
| 130 | 1628 | `window.showDialogue(npc, "You've the look of someone who's been in the manor and not through the front door. Well?", [` | — | unreconciled |
| 131 | 1659 | `window.showDialogue(npc, "Still no word from the manor? No rush — but the Baron isn't getting any less greedy while we wait.", [{ label: "Working on i` | — | unreconciled |
| 132 | 1664 | `window.showDialogue(npc, "I heard his steward caught someone poking around the manor. That was meant to stay quiet. I won't send you back in.", [{ lab` | — | unreconciled |
| 133 | 1669 | `window.showDialogue(npc, "The Baron's tariffs have crept up twice this year and his own books somehow never show it. I need proof, not rumors. Get int` | — | unreconciled |
| 134 | 1708 | `window.showDialogue(npc, 'Still working on "${window.IRONBOND_ARC_MISSION_TYPES[activeMission.type]?.label}"? Take your time — but not too much of it.` | — | unreconciled |
| 135 | 1716 | `window.showDialogue(npc, "Between us — something's wrong in this guildhouse. Orders come down that don't trace back to anyone I trust, ledgers balance` | — | unreconciled |
| 136 | 1723 | `window.showDialogue(npc, window.ironbondArc.crownInfiltrationRevealed` | — | unreconciled |
| 137 | 1732 | `window.showDialogue(npc, "The Guild looks after its own here in Reddale. Trade fair with us and we'll do the same for you.", [` | — | unreconciled |
| 138 | 1737 | `window.showDialogue(npc, "Baa.", [{ label: "...", action: () => {} }]);` | — | unreconciled |
| 139 | 1741 | `window.showDialogue(npc, "Please... cut me loose. I came out here to deal with this goblin problem myself, and, well — here we are. Whatever you decid` | — | unreconciled |
| 140 | 1754 | `window.showDialogue(npc, "That's the last of it dead, then. Good riddance — it's cost Old Mac more grain than he can spare. I owe you for the help. I'` | — | unreconciled |
| 141 | 1760 | `window.showDialogue(npc, "Careful — there's a bear gone bold, raiding the grain stores at night. I've been tracking it a few days now. Help me finish ` | — | unreconciled |
| 142 | 1771 | `window.showDialogue(npc, "The nest's cleared, then — I felt them go quiet from here. Whatever's still readable in there is mine now, and I owe you for` | — | unreconciled |
| 143 | 1777 | `window.showDialogue(npc, "There's a ruin nearby with something in it worth reading — old enough to matter, if the rumors are even half true. Spiders h` | — | unreconciled |
| 144 | 1789 | `window.showDialogue(npc, "Three bundles, gathered clean — you've got a feel for this place. The grove doesn't need me the way it used to. I think I'm ` | — | unreconciled |
| 145 | 1805 | `window.showDialogue(npc, "The Elder keeps the grove's peace; I mostly just gather. Bring me three bundles of herbs from the patches here and I'll know` | — | unreconciled |
| 146 | 1814 | `window.showDialogue(npc, "Nothing for you here, human.", [{ label: "...", action: () => {} }]);` | — | unreconciled |
| 147 | 1817 | `window.showDialogue(npc, "Ha! Ally's coin spends same as anyone's. Look, take, pay.", [` | — | unreconciled |
| 148 | 1830 | `window.showDialogue(npc, "Hold's still standing. What is it?", [{ label: "Nothing, carry on.", action: () => {} }]);` | — | unreconciled |
| 149 | 1838 | `window.showDialogue(npc, "Skarnak's Hold remembers who dealt with the troll, and Kesh trades with you properly now — but I've had my fill of sitting b` | — | unreconciled |
| 150 | 1844 | `window.showDialogue(npc, "Skarnak's Hold remembers who dealt with the troll. Kesh will trade with you properly now.", [{ label: "Good to know.", actio` | — | unreconciled |
| 151 | 1854 | `window.showDialogue(npc, "The denning troll stops taking our scouts, and a stranger's the one who stopped it. Good work. You've earned a proper welcom` | — | unreconciled |
| 152 | 1857 | `window.showDialogue(npc, "That troll still denning east of here? Deal with it and we'll talk properly.", [{ label: "Working on it.", action: () => {} ` | — | unreconciled |
| 153 | 1860 | `window.showDialogue(npc, "Humans don't usually walk in here and expect to walk out. Something's been picking off our scouts and cattle east of the sto` | — | unreconciled |
| 154 | 1877 | `window.showDialogue(npc, "Nothing for you here, human.", [{ label: "...", action: () => {} }]);` | — | unreconciled |
| 155 | 1880 | `window.showDialogue(npc, "Coin's coin. What do you need?", [` | — | unreconciled |
| 156 | 1894 | `window.showDialogue(npc, "We have nothing left to discuss.", [{ label: "...", action: () => {} }]);` | — | unreconciled |
| 157 | 1907 | `window.showDialogue(npc, "You've proven useful, human. There's a bigger prize than a mine — the warband pressing Northwatch Fort could use eyes and a ` | — | unreconciled |
| 158 | 1924 | `window.showDialogue(npc, "Northwatch still stands. Get in there and help our warband bring it down.", [{ label: "On it.", action: () => {} }]);` | — | unreconciled |
| 159 | 1930 | `window.showDialogue(npc, 'Still out on that ${activeMission.title.toLowerCase()}. Bring me word when it's done.', [` | — | unreconciled |
| 160 | 1940 | `window.showDialogue(npc, "Northwatch is ours, but the humans won't stop pushing back. Keep the pressure on them and there's a place for you at my fire` | — | unreconciled |
| 161 | 1944 | `window.showDialogue(npc, "We're settled here, thanks to you. That mine haul didn't hurt either.", [{ label: "Good.", action: () => {} }]);` | — | unreconciled |
| 162 | 1948 | `window.showDialogue(npc, "Since you've let us stay... there's a mining camp down the west road. Rich pickings, if you're willing to lead us there.", [` | — | unreconciled |
| 163 | 1963 | `window.showDialogue(npc, "Well? Are we raiding that mine or not?", [` | — | unreconciled |
| 164 | 1978 | `window.showDialogue(npc, "You've done right by us. Truth told, this land's more trouble than it's worth — humans always come eventually. Guarantee us ` | — | unreconciled |
| 165 | 2007 | `window.showDialogue(npc, "Hah. A human with sense. Bring me what I ask, and we'll get along fine.", [` | — | unreconciled |
| 166 | 2017 | `window.showDialogue(npc, text, [` | — | unreconciled |
| 167 | 2058 | `window.showDialogue(npc, "Another human, come to gawk or to fight? Speak quick.", baseOptions);` | — | unreconciled |
| 168 | 2064 | `window.showDialogue(npc, "You... you killed him. Skarnub was going to get us all killed clinging to this ground anyway. Truth told, I've wanted to mov` | — | unreconciled |
| 169 | 2072 | `window.showDialogue(npc, "Still watching your back. What is it?", [{ label: "Nothing, carry on.", action: () => {} }]);` | — | unreconciled |
| 170 | 2075 | `window.showDialogue(npc, "We're not going anywhere now — you saw to that. Skarnub speaks for us, but I never much liked sitting still watching a road.` | — | unreconciled |
| 171 | 2082 | `window.showDialogue(npc, "We're already gone from here, or will be soon enough.", [{ label: "Good.", action: () => {} }]);` | — | unreconciled |
| 172 | 2085 | `window.showDialogue(npc, "Something you need? Speak quick, this isn't a place for wandering humans.", [` | — | unreconciled |
| 173 | 2087 | `window.showDialogue(npc, "You think Skarnub chose this ground? We were told to sit here, watch the roads, count what comes and goes. Somebody's paying` | — | unreconciled |
| 174 | 2088 | `{ label: "Who told you to watch us?", action: () => window.showDialogue(npc, "Someone with a lot more banners than we've got. That's all you're gettin` | — | unreconciled |
| 175 | 2099 | `window.showDialogue(npc, "Ashveil's gone, and good riddance. Sheep haven't slept easier in a generation. Millbrook won't forget it, traveler — nor wil` | — | unreconciled |
| 176 | 2105 | `window.showDialogue(npc, "You're back — and you're standing, so I take it Ashveil isn't anymore?", [` | — | unreconciled |
| 177 | 2114 | `window.showDialogue(npc, "Gods above. You actually did it. I don't know how Millbrook thanks someone for that, but I'll make sure it does — and the cr` | — | unreconciled |
| 178 | 2120 | `window.showDialogue(npc, "Please tell me you're not going up there without a real plan. Ashveil's no wolf pack — that thing burned the Aldric barn to ` | — | unreconciled |
| 179 | 2125 | `window.showDialogue(npc, "Don't get many travelers this far. Word is something's stirred up trouble on the road south of here — a house gone quiet, no` | — | unreconciled |
| 180 | 2128 | `action: () => window.showDialogue(npc, "Then you know more than I care to. Keep whatever you found to yourself, if you can.", [{ label: "Noted.", acti` | — | unreconciled |
| 181 | 2133 | `window.showDialogue(npc, "You've heard, then. Something's nested out east in the high rocks — nobody's seen it up close and lived to draw it proper, b` | — | unreconciled |
| 182 | 2145 | `window.showDialogue(npc, "Brave, or mad — we'll see which. I've marked roughly where the smoke rises from, out past the ridgeline. Understand me: this` | — | unreconciled |
| 183 | 2159 | `window.showDialogue(npc, "Word is the toll problem sorted itself out. Good riddance.", [{ label: "Wasn't easy.", action: () => {} }]);` | — | unreconciled |
| 184 | 2169 | `window.showDialogue(npc, "You actually did it? Travelers on that road owe you a drink or ten.", [{ label: "Glad to help.", action: () => {} }]);` | — | unreconciled |
| 185 | 2171 | `window.showDialogue(npc, "Still charging a toll in blood, last I heard.", [{ label: "I'll finish it.", action: () => {} }]);` | — | unreconciled |
| 186 | 2175 | `window.showDialogue(npc, "A trader passed through cursing about an ogre camped past the old abandoned house, demanding a 'toll' off anyone using the r` | — | unreconciled |
| 187 | 2189 | `action: () => window.showDialogue(npc, "Just that Millbrook keeps its head down and its doors locked at night, same as always.", [{ label: "Wise.", ac` | — | unreconciled |
| 188 | 2206 | `window.showDialogue(npc, "Goblins came down out of nowhere and cleaned us out — strongbox, ore stores, the lot. Nobody killed, small mercy, but we've ` | — | unreconciled |
| 189 | 2213 | `window.showDialogue(npc, "Word reached us you've made peace with the Skarn-tooth tribe. Peace for Hollowmere, maybe — but they're still sitting right ` | — | unreconciled |
| 190 | 2220 | `window.showDialogue(npc, "Whatever's happening with the goblins now, it's worse, not better. We've pulled everyone we can spare back behind the hall d` | — | unreconciled |
| 191 | 2227 | `window.showDialogue(npc, "First wagon home safe, thanks to you. We'll remember that, out here.", [` | — | unreconciled |
| 192 | 2248 | `window.showDialogue(npc, "Wagon's loaded and hitched whenever you're ready to see it down the road.", [` | — | unreconciled |
| 193 | 2256 | `window.showDialogue(npc, "Word reached us the Skarn-tooth business is settled. Can't tell you what that's worth to us — we've been running half-crews ` | — | unreconciled |
| 194 | 2274 | `window.showDialogue(npc, "You're not from around here. Careful on that road — the Skarn-tooth tribe's dug in east of here, and they've taken three car` | — | unreconciled |
| 195 | 2288 | `window.showDialogue(npc, "Still no word the road's any safer. Whatever you're doing about those goblins, we're all hoping it works.", [` | — | unreconciled |
| 196 | 2297 | `window.showDialogue(npc, "We're still picking up the pieces from that raid. Didn't see it coming, not after word came the goblins had settled down.", ` | — | unreconciled |
| 197 | 2301 | `window.showDialogue(npc, "Settled with Hollowmere or not, that camp's still sitting right on our road. Doesn't fill me with confidence.", [` | — | unreconciled |
| 198 | 2305 | `window.showDialogue(npc, "First good night's sleep I've had in a season, knowing the road's clear. Corran says we might even be back to full crews by ` | — | unreconciled |
| 199 | 2314 | `window.showDialogue(npc, text, [{ label: "Thanks.", action: () => {} }]);` | — | unreconciled |
| 200 | 2316 | `window.showDialogue(npc, "Ore's still in the ground same as ever — it's getting it out that's the trouble. Nobody wants to run the west road with the ` | — | unreconciled |
| 201 | 2336 | `window.showDialogue(npc, "I still don't sleep easy seeing you on this street, but you kept your word to us. That's more than most of your lot manage —` | — | unreconciled |
| 202 | 2342 | `window.showDialogue(npc, 'Well? What word do you bring of your ${leaderNoun}'s true plans?', [` | — | unreconciled |
| 203 | 2348 | `window.showDialogue(npc, "A greenskin, bold as you like, walking Hollowmere's own streets? Give me one reason the Watch shouldn't drag you out right n` | — | unreconciled |
| 204 | 2384 | `window.showDialogue(npc, "Is that... you found it! My mother's locket, after all these years.", [` | — | unreconciled |
| 205 | 2397 | `window.showDialogue(npc, "Still keeping an eye out for that locket, I hope? I lost it somewhere near the old chapel.", [` | — | unreconciled |
| 206 | 2408 | `window.showDialogue(npc, "You've done more for Hollowmere than most ever do. There's... one more thing, if you're willing to hear it. West of here, pa` | — | unreconciled |
| 207 | 2420 | `window.showDialogue(npc, "How you handle it is your business — fight them off, talk them down, whatever ends with Hollowmere safe. Just... be careful.` | — | unreconciled |
| 208 | 2429 | `window.showDialogue(npc, opening, [{ label: "Noted.", action: () => {} }]);` | — | unreconciled |
| 209 | 2433 | `window.showDialogue(npc, opening, [` | — | unreconciled |
| 210 | 2444 | `window.showDialogue(npc, "Wait — is that... my mother's locket? You already have it! However did you find it out there?", [` | — | unreconciled |
| 211 | 2462 | `window.showDialogue(npc, "As it happens... I lost my mother's locket years back, somewhere near the old chapel. Silly to still hope, but if you ever s` | — | unreconciled |
| 212 | 2483 | `window.showDialogue(npc, "Oh — sorry, didn't mean to stare. My boy Tomas went off with the border levy three months back. Fighting orc raiders up past` | — | unreconciled |
| 213 | 2487 | `window.showDialogue(npc, "A letter, once, back in Brightsun. Said the raids were getting worse — more of them, better organized than the raiding parti` | — | unreconciled |
| 214 | 2509 | `window.showDialogue(npc, "Guards! Get that thing out of my hall before I have it removed the hard way.", [{ label: "...", action: () => {} }]);` | — | unreconciled |
| 215 | 2540 | `window.showDialogue(npc, greenskinLine, [{ label: "I'll keep you informed.", action: () => {} }]);` | — | unreconciled |
| 216 | 2558 | `window.showDialogue(npc, ironbondLine, [{ label: "Understood.", action: () => {} }]);` | — | unreconciled |
| 217 | 2576 | `window.showDialogue(npc, necroLine, [{ label: "I'll watch for it.", action: () => {} }]);` | — | unreconciled |
| 218 | 2589 | `action: () => window.showDialogue(npc, "I trust it's serving you well. Silverhart's better for having someone worth the address living there.", [` | — | unreconciled |
| 219 | 2597 | `window.showDialogue(npc, "Few enough have earned the right to ask. Go on.", [` | — | unreconciled |
| 220 | 2603 | `window.showDialogue(npc, "Done. It's stood empty long enough, and you've more than earned an address inside these walls. See that it doesn't sit derel` | — | unreconciled |
| 221 | 2618 | `action: () => window.showDialogue(npc, "Show me.", [` | — | unreconciled |
| 222 | 2640 | `window.showDialogue(npc, "A tunnel — into MY council chamber? Guards! Seal it, brick by brick if you must, and find out who dug it. You've done the cr` | — | unreconciled |
| 223 | 2648 | `window.showDialogue(npc, line, options);` | — | unreconciled |
| 224 | 2651 | `window.showDialogue(npc, "Her Majesty's ledgers, her letters, her patience with petitioners — all mine to mind, in that order. If you've business with` | — | unreconciled |
| 225 | 2655 | `window.showDialogue(npc, "Nothing Her Majesty says in open court, if that's what you're asking. Orc raids past Aldervale, worse than the old stories —` | — | unreconciled |
| 226 | 2667 | `window.showDialogue(npc, "You've the look of someone with something to say. Out with it.", [` | — | unreconciled |
| 227 | 2693 | `window.showDialogue(npc, line, [` | — | unreconciled |
| 228 | 2714 | `window.showDialogue(npc, line, [{ label: "Understood.", action: () => {} }]);` | — | unreconciled |
| 229 | 2719 | `window.showDialogue(npc, "Court Wizard Thessaly has undermined my family at court one too many times. If you're capable of quiet work, find me somethi` | — | unreconciled |
| 230 | 2741 | `window.showDialogue(npc, "You found something? Let's see it.", [` | — | unreconciled |
| 231 | 2746 | `window.showDialogue(npc, "Still nothing? She keeps her secrets close, but she's not careful enough to have none at all.", [` | — | unreconciled |
| 232 | 2773 | `window.showDialogue(npc, line, [` | — | unreconciled |
| 233 | 2789 | `window.showDialogue(npc, askLine, [` | — | unreconciled |
| 234 | 2801 | `window.showDialogue(npc, "The Queen's own seal — she saw you, then. Silverhart will remember this.", [` | — | unreconciled |
| 235 | 2815 | `window.showDialogue(npc, "South, past the forest edge — the Sylvan Court doesn't grant an audience lightly, but you've earned enough goodwill to ask."` | — | unreconciled |
| 236 | 2819 | `window.showDialogue(npc, "The Accord holds. Small thanks to you, it holds.", [{ label: "Glad to help.", action: () => {} }]);` | — | unreconciled |
| 237 | 2822 | `window.showDialogue(npc, "The Sylvan Court remembers a kindness. Small as it was — but if you're the sort who carries things carefully, there's a bigg` | — | unreconciled |
| 238 | 2849 | `action: () => window.showDialogue(npc, "It is, more than herbs. Someone still teaching that is worth more to the Court than a bundle of clippings — bu` | — | unreconciled |
| 239 | 2853 | `window.showDialogue(npc, opening, options);` | — | unreconciled |
| 240 | 2866 | `window.showDialogue(npc, "Carry that back to Elarion safely — the Accord is only as good as the hands that carry it.", [{ label: "I will.", action: ()` | — | unreconciled |
| 241 | 2869 | `window.showDialogue(npc, "Elarion's envoy, at last. Silverhart remembers its neighbors after all — tell him the Court remembers too.", [` | — | unreconciled |
| 242 | 2879 | `window.showDialogue(npc, "Silverhart and the Silver Leaf, at peace a while longer. Good.", [{ label: "Glad to help.", action: () => {} }]);` | — | unreconciled |
| 243 | 2882 | `window.showDialogue(npc, "You come unannounced — Sylvan halls aren't warm to strangers. But you're welcome to rest before you go.", [{ label: "Thank y` | — | unreconciled |
| 244 | 2885 | `window.showDialogue(npc, "The Silverleaf Archive holds what the Court remembers and the rest of the world forgot — the old wars with the Deepholds, th` | — | unreconciled |
| 245 | 2886 | `{ label: "Tell me of the Deepholds.", action: () => window.showDialogue(npc, "Old rivals turned older friends. The mountain and the wood share more bo` | — | unreconciled |
| 246 | 2899 | `window.showDialogue(npc, "These will do nicely — the sickbed's been full since the frost came early this year.", [` | — | unreconciled |
| 247 | 2913 | `window.showDialogue(npc, 'Still ${HERBS_NEEDED} herbs short, by my count. Take your time — the sick aren't going anywhere, thank the Leaf.', [{ label:` | — | unreconciled |
| 248 | 2917 | `window.showDialogue(npc, "The sickbed's quieter for it. My thanks, still.", [{ label: "Glad to help.", action: () => {} }]);` | — | unreconciled |
| 249 | 2920 | `window.showDialogue(npc, 'Frost came early this year, and the sickbed's fuller for it. ${HERBS_NEEDED} herbs would let me brew what I need — more than` | — | unreconciled |
| 250 | 2935 | `window.showDialogue(npc, "Fifteen gold, as agreed. Not charity — a toll, same as any trade road. The Deepholds don't forget who pays their way.", [` | — | unreconciled |
| 251 | 2948 | `window.showDialogue(npc, "Fifteen gold, when you have it. The Deepholds trade in iron and good sense, in roughly that order.", [{ label: "Soon.", acti` | — | unreconciled |
| 252 | 2956 | `window.showDialogue(npc, "One more thing, if you're willing. A letter for the King, sealed — I'd send it by our own courier, but the passes have been ` | — | unreconciled |
| 253 | 2974 | `window.showDialogue(npc, "Straight to the King's own hand, mind — not the seneschal, not a guard captain.", [{ label: "Understood.", action: () => {} ` | — | unreconciled |
| 254 | 2978 | `window.showDialogue(npc, "Word came back from Kragmoor already — you made a good account of yourself there. That'll do more for relations between our ` | — | unreconciled |
| 255 | 2982 | `window.showDialogue(npc, "Silverhart's been fair with us. Long may that last — and you've done your part toward it.", [{ label: "Long may it last.", a` | — | unreconciled |
| 256 | 2985 | `window.showDialogue(npc, "The Deepholds trade in iron and good sense, in roughly that order. A trade toll of fifteen gold would smooth the road betwee` | — | unreconciled |
| 257 | 3002 | `window.showDialogue(npc, "Elder Marta had your word for it, then? Good. Aldenreach likes to know its friendlier gestures actually land somewhere.", [` | — | unreconciled |
| 258 | 3013 | `window.showDialogue(npc, "Still waiting to hear whether Hollowmere's elder got my word. No rush — just don't forget.", [{ label: "I haven't.", action:` | — | unreconciled |
| 259 | 3017 | `window.showDialogue(npc, "Aldenreach and Silverhart haven't gone to war in three generations. Small favors like yours are most of why.", [{ label: "Gl` | — | unreconciled |
| 260 | 3020 | `window.showDialogue(npc, "Aldenreach and Silverhart haven't gone to war in three generations. My whole posting here is to keep it that way, one dull t` | — | unreconciled |
| 261 | 3039 | `window.showDialogue(npc, "The greenskin camp west of Hollowmere — word is it's settled, one way or another. That's the first good dispatch I've had ca` | — | unreconciled |
| 262 | 3050 | `window.showDialogue(npc, "Corvane sent me to watch the greenskin trouble on Silverhart's border and report back. So far: it's trouble, and it's on the` | — | unreconciled |
| 263 | 3054 | `window.showDialogue(npc, "The border's quieter these days. Corvane appreciates knowing why.", [{ label: "Good to hear.", action: () => {} }]);` | — | unreconciled |
| 264 | 3057 | `window.showDialogue(npc, "Corvane sent me to watch the greenskin trouble on Silverhart's border and report back. So far: it's trouble, and it's on the` | — | unreconciled |
| 265 | 3083 | `window.showDialogue(npc, "Wick Hallow, was it? He came around. That's Hollowmere's general store carrying Ironbond stock, from this week on. Good work` | — | unreconciled |
| 266 | 3095 | `window.showDialogue(npc, line + " Still waiting on that storekeeper in Hollowmere, if you get the chance.", [{ label: "Working on it.", action: () => ` | — | unreconciled |
| 267 | 3099 | `window.showDialogue(npc, line, [{ label: "Noted.", action: () => {} }]);` | — | unreconciled |
| 268 | 3102 | `window.showDialogue(npc, line + " There's a general store out in Hollowmere — Wick Hallow's place. Convince him to carry Ironbond stock and there's co` | — | unreconciled |
| 269 | 3121 | `window.showDialogue(npc, "A fang, drained of its own blood rather than another's — just as the old texts describe. So it's true, then. Something in th` | — | unreconciled |
| 270 | 3134 | `window.showDialogue(npc, "Still nothing from the west? Livestock drained, not torn — that's not wolves, whatever the farmers want to believe. Keep loo` | — | unreconciled |
| 271 | 3138 | `window.showDialogue(npc, "The Grand Cathedral keeps the gods' peace over the whole kingdom — and thanks to you, we now know a little more of what we'r` | — | unreconciled |
| 272 | 3141 | `window.showDialogue(npc, "The Grand Cathedral keeps the gods' peace over the whole kingdom — a bigger flock than Hollowmere's little chapel, but the s` | — | unreconciled |
| 273 | 3154 | `window.showDialogue(npc, "No one I know will march with you. Not for any price.", [{ label: "...", action: () => {} }]);` | — | unreconciled |
| 274 | 3162 | `window.showDialogue(npc, 'Looking for some extra muscle? ${cost} gold and I'll find you a capable fighter. ${roomLine}', [` | — | unreconciled |
| 275 | 3200 | `window.showDialogue(npc, 'Spent your points somewhere you regret? For ${cost} gold I'll set every skill you've bought back to points, keeping only wha` | `CampaignLocalQuestDialogueService.dialogue_for_npc(old_hessa_dwarf_female)` → `old_hessa_retrain` → `SkillProgression.respec`; `tests/test_old_hessa_retraining.gd` and `tests/test_skill_progression_ui.gd` | mapped_unverified |
| 276 | 3234 | `window.showDialogue(npc,` | — | unreconciled |
| 277 | 3241 | `window.showDialogue(npc, "Wren watches the change in silence. “Right. I needed to know what I felt when I looked at you like this.”", [` | — | unreconciled |
| 278 | 3244 | `window.showDialogue(npc, "“And I think I finally understand the problem. I care about you. The shape I kept trying to force that feeling into was the ` | — | unreconciled |
| 279 | 3248 | `{ label: "“Why?”", action: () => window.showDialogue(npc, "“Because I trust you enough to ask. And because I would rather know what I actually feel th` | — | unreconciled |
| 280 | 3253 | `window.showDialogue(npc,` | — | unreconciled |
| 281 | 3270 | `window.showDialogue(npc, line, [{ label: "Fair enough.", action: () => {} }]);` | — | unreconciled |
| 282 | 3275 | `action: () => window.showDialogue(npc, "Went north a couple years back — work in Millbrook, they said. Stopped writing after the first winter. I used ` | — | unreconciled |
| 283 | 3280 | `action: () => window.showDialogue(npc, "First few days I kept waiting for you to correct my sword grip and quote me a proverb about patience. You have` | — | unreconciled |
| 284 | 3286 | `action: () => window.showDialogue(npc, "Makes my skin crawl a bit, if I'm honest — the good kind of crawl, like standing too close to a cliff edge. I ` | — | unreconciled |
| 285 | 3290 | `window.showDialogue(npc, "What's on your mind?", options);` | — | unreconciled |
| 286 | 3298 | `action: () => window.showDialogue(npc,` | — | unreconciled |
| 287 | 3300 | `[{ label: "That sounds dangerous.", action: () => window.showDialogue(npc, "Only if I stop taking notes.", [{ label: "Fair enough.", action: () => {} ` | — | unreconciled |
| 288 | 3310 | `window.showDialogue(npc, "Mm? You have my attention. Most of it.", options);` | — | unreconciled |
| 289 | 3323 | `window.showDialogue(npc, line, [{ label: "A fair answer.", action: () => {} }]);` | — | unreconciled |
| 290 | 3328 | `action: () => window.showDialogue(npc, "That it costs more than the sword arm ever will, and that's exactly why it's worth spending. I've watched you ` | — | unreconciled |
| 291 | 3333 | `action: () => window.showDialogue(npc, "Stubborn as a mountain and twice as hard to move once you've dug in — I mean that as the highest compliment I'` | — | unreconciled |
| 292 | 3339 | `action: () => window.showDialogue(npc, "That we don't get to choose easy fights, only honest ones. Glad to have someone else who understands that at m` | — | unreconciled |
| 293 | 3343 | `window.showDialogue(npc, "You wished to speak with me?", options);` | — | unreconciled |
| 294 | 3351 | `action: () => window.showDialogue(npc, attitude >= 70` | — | unreconciled |
| 295 | 3357 | `action: () => window.showDialogue(npc, "Anything moving on the road worth reporting back — troop counts, wagons, who came and went from Hollowmere. Sm` | — | unreconciled |
| 296 | 3362 | `action: () => window.showDialogue(npc, "Right. You'd know better than these humans ever will.", [{ label: "...", action: () => {} }])` | — | unreconciled |
| 297 | 3366 | `window.showDialogue(npc, "Yeah?", options);` | — | unreconciled |
| 298 | 3374 | `action: () => window.showDialogue(npc, attitude >= 70` | — | unreconciled |
| 299 | 3380 | `action: () => window.showDialogue(npc, "A stockade full of scouts and cattle-counting isn't what I bled to build a name doing. You're headed for somet` | — | unreconciled |
| 300 | 3385 | `action: () => window.showDialogue(npc, "Good. Less explaining, more fighting.", [{ label: "...", action: () => {} }])` | — | unreconciled |
| 301 | 3389 | `window.showDialogue(npc, "Yeah?", options);` | — | unreconciled |
| 302 | 3403 | `window.showDialogue(npc, 'Welcome to the Antler. ${rumor}', [` | — | unreconciled |
| 303 | 3404 | `{ label: "Anything else?", action: () => window.showDialogue(npc, rumors[Math.floor(Math.random() * rumors.length)], [{ label: "Thanks.", action: () =` | — | unreconciled |
| 304 | 3410 | `window.showDialogue(npc, "I've got my eye on you. Keep it clean while you're in my Commons.", [{ label: "...", action: () => {} }]);` | — | unreconciled |
| 305 | 3415 | `window.showDialogue(npc, "That cutpurse still owes the crown for three purses I know of. Board's got the bounty if you're the one to collect it.", [{ ` | — | unreconciled |
| 306 | 3419 | `window.showDialogue(npc, "Market's been quieter since you dealt with that thief. Good work.", [{ label: "Just doing my part.", action: () => {} }]);` | — | unreconciled |
| 307 | 3422 | `window.showDialogue(npc, "Keep to yourself and we won't have trouble. There's a bounty board by the market if you're after honest coin.", [{ label: "N` | — | unreconciled |
| 308 | 3425 | `window.showDialogue(npc, "Quiet out here. That's exactly how I like it — close enough to the wall to feel safe, far enough from the palace to be left ` | — | unreconciled |
| 309 | 3428 | `window.showDialogue(npc, "You don't see many strangers out this far. Most people stick to the districts near the gate.", [{ label: "Just passing throu` | — | unreconciled |
| 310 | 3431 | `window.showDialogue(npc, "The wall keeps the worst of it out, they say. I still lock my door at night.", [{ label: "Can't blame you.", action: () => {` | — | unreconciled |
| 311 | 3472 | `window.showDialogue(dray \\|\\| garrick, "What do you do?", [` | — | unreconciled |
| 312 | 3603 | `window.showDialogue(garrick, "Three Ironbond men, dead in my tavern. If word gets back to the Company before we're ready for it, they'll send twice as` | — | unreconciled |
| 313 | 3668 | `window.showDialogue(dray, "You handled that back there without making a mess of it. The Company can use people like that.", [` | — | unreconciled |
| 314 | 3672 | `window.showDialogue(dray, "A courier of ours went dark on the North Road with a satchel of signed contracts. Bring it back, and there's coin in it for` | — | unreconciled |
| 315 | 3708 | `window.showDialogue(target, "Ashgrave doesn't lower his blade, but he stops advancing. \"You didn't come all this way just to swing at a dead man. Say` | — | unreconciled |
| 316 | 3735 | `window.showDialogue(target, "They eye you warily, weapon still raised.", [` | — | unreconciled |
| 317 | 3742 | `window.showDialogue(target, "It doesn't seem interested in talking.", [` | — | unreconciled |
| 318 | 4368 | `window.showDialogue(npc, "Northwatch needs every blade it can get. If you're headed that way, the commander will have use for you.", [` | — | unreconciled |
| 319 | 4374 | `window.showDialogue(npc, "Quartermaster's business, mostly — counting spears and grain sacks. Nothing that concerns you.", [` | — | unreconciled |
| 320 | 4384 | `window.showDialogue(npc, openingLine, [` | — | unreconciled |
| 321 | 4403 | `window.showDialogue(npc, 'Still on that ${activeMission.title.toLowerCase()}, I take it. Report back once it's done.', [` | — | unreconciled |
| 322 | 4413 | `window.showDialogue(npc, "That engine won't trouble this wall again — but the war isn't won. If you want to keep pressing the greenskins back, I've go` | — | unreconciled |
| 323 | 4416 | `window.showDialogue(npc, "That engine won't trouble this wall again. Well fought.", [` | — | unreconciled |
| 324 | 4422 | `window.showDialogue(npc, "Go — that engine won't wait for us to finish talking.", [` | — | unreconciled |
| 325 | 4427 | `window.showDialogue(npc, "You're the outside help Voss sent word of. Good — I can't spare a single soldier off this wall, not with that engine still b` | — | unreconciled |
| 326 | 5165 | `window.showDialogue(npc, "Brother Alden gives you a brief nod, still watching the walls. \"Questions can wait — help however you can.\"");` | — | unreconciled |
| 327 | 5169 | `window.showDialogue(npc, "\"Glad to be fighting alongside you now.\"");` | — | unreconciled |
| 328 | 5172 | `window.showDialogue(npc, "Brother Alden lowers his guard, breathing hard but very much alive. \"Brother Alden, of the Silverhart monastery — posted he` | — | unreconciled |
| 329 | 5312 | `window.showDialogue(npc, "Plenty a human could do for us, if they've the stomach for it.", options);` | — | unreconciled |
| 330 | 5515 | `window.showDialogue(npc, line, [{ label: "I understand.", action: () => {} }]);` | — | unreconciled |
| 331 | 5520 | `window.showDialogue(npc, "The grove remembers a friend. Go well — and listen for hoofbeats, when you need them most.", [` | — | unreconciled |
| 332 | 5529 | `window.showDialogue(npc, "The spring still runs foul. Something's denned upstream and won't be reasoned with — deal with it, and we'll talk.", [` | — | unreconciled |
| 333 | 5534 | `window.showDialogue(npc, "The water runs clear again — I felt it the moment the den broke. You've more respect for this place than most who wear a cro` | — | unreconciled |
| 334 | 5543 | `window.showDialogue(npc, "There's one who still runs wild and free, southwest of this grove — I won't pretend to know exactly where; she keeps her own` | — | unreconciled |
| 335 | 5552 | `window.showDialogue(npc, "Few find this place who aren't looking for it, and fewer still who should. What is it you want here?", [` | — | unreconciled |
| 336 | 5556 | `window.showDialogue(npc, "Stories. Always stories, never respect. Prove you've something more than curiosity — the spring below has run foul for a wee` | — | unreconciled |
| 337 | 5603 | `window.showDialogue(npc, "A creature of old legend watches you a long moment, utterly still — then turns and is gone before you can take a single step` | — | unreconciled |
| 338 | 5609 | `window.showDialogue(npc, "It doesn't flee. It watches you approach, head lowered, one measured step at a time — weighing you the way the grove itself ` | — | unreconciled |
| 339 | 5615 | `window.showDialogue(npc, "It closes the last of the distance itself and presses its brow briefly to your hand — then withdraws, watching, waiting to b` | — | unreconciled |
| 340 | 5632 | `window.showDialogue(npc, "A human, carrying Brokk's own seal. He always did trust a stranger's face over one of our own couriers on a bad road — can't` | — | unreconciled |
| 341 | 5663 | `window.showDialogue(npc, "The lower tunnels have gone quiet the right way, for once. The Deepholds don't forget a debt like that — take this, pulled f` | — | unreconciled |
| 342 | 5666 | `window.showDialogue(npc, "Whatever's nesting in the lower tunnels is still down there, near as the foreman can tell. Mind yourself.", [{ label: "I'll ` | — | unreconciled |
| 343 | 5685 | `window.showDialogue(npc, "Clear it out and the Deepholds won't forget it. Dornik can point you to the sealed gallery.", [{ label: "I'll see to it.", a` | — | unreconciled |
| 344 | 5689 | `options.push({ label: "Tell me of the Deepholds.", action: () => window.showDialogue(npc, "One hold, one mountain, one king to answer for it — Kragmoo` | — | unreconciled |
| 345 | 5691 | `window.showDialogue(npc, opening, options);` | — | unreconciled |
| 346 | 5698 | `window.showDialogue(npc, "Third gallery's sealed off — something moved in a few weeks back, webbing thick as rope. Lost two crews before I called the ` | — | unreconciled |
| 347 | 5703 | `window.showDialogue(npc, "Sealed gallery's due north of the hall, straight tunnel. Whatever's in there, it's still in there.", [{ label: "On my way.",` | — | unreconciled |
| 348 | 5705 | `window.showDialogue(npc, "Crews are already back at the vein. Whatever you did down there, it worked.", [{ label: "Good.", action: () => {} }]);` | — | unreconciled |
| 349 | 5712 | `window.showDialogue(npc, "The Vault doesn't open for strangers.", [{ label: "...", action: () => {} }]);` | — | unreconciled |
| 350 | 5715 | `window.showDialogue(npc, "Kragmoor steel, if you can afford it.", [` | — | unreconciled |
| 351 | 5745 | `window.showDialogue(npc, "You actually found one. Most who claim it are lying, or dead before they can prove it.", [` | — | unreconciled |
| 352 | 5753 | `window.showDialogue(npc, "Bring me the makings and enough coin for my time, and I'll turn them into something worth carrying. That much, I owe anyone ` | — | unreconciled |
| 353 | 5759 | `window.showDialogue(npc, "A shard of starmetal, still. Rare enough that most smiths go a whole life without touching one.", [{ label: "I'll keep looki` | — | unreconciled |
| 354 | 5771 | `window.showDialogue(npc, "You've done right by the mountain — I've heard as much. But I don't work rune-forged steel for just anyone who walks in off ` | — | unreconciled |
| 355 | 5773 | `window.showDialogue(npc, "The forge isn't a curiosity for tourists. Earn the mountain's trust first, then we'll talk.", [{ label: "Understood.", actio` | — | unreconciled |
| 356 | 5785 | `window.showDialogue(npc, isDwarf` | — | unreconciled |
| 357 | 5797 | `window.showDialogue(npc, "Now the forge answers your own hand. Use it well.", [{ label: "My thanks.", action: () => {} }]);` | — | unreconciled |
| 358 | 5803 | `window.showDialogue(npc, 'Still need ${needed - have} more shard${needed - have > 1 ? 's' : ''} of starmetal before I'll teach you anything.', [{ labe` | — | unreconciled |
| 359 | 5818 | `window.showDialogue(npc, isDwarf` | — | unreconciled |
| 360 | 5837 | `window.showDialogue(npc, "Bring me what it needs, and the coin to make it worth my time.", recipeOptions);` | — | unreconciled |
| 361 | 5841 | `options.push({ label: "Tell me of the Runeforge.", action: () => window.showDialogue(npc, "Every hold has its forge-secrets. Ours is starmetal — falle` | — | unreconciled |
| 362 | 5843 | `window.showDialogue(npc, trusted ? "Back again. What do you need from the forge?" : "The forge isn't a curiosity for tourists. Earn the mountain's tru` | — | unreconciled |
| 363 | 5863 | `window.showDialogue(npc, text, [{ label: "Thanks for the word.", action: () => {} }]);` | — | unreconciled |
| 364 | 5871 | `window.showDialogue(npc, "Nothing on you worth buying, looks like. Bring me meat or hide from something you've hunted.", [{ label: "Fair enough.", act` | — | unreconciled |
| 365 | 5878 | `window.showDialogue(npc, 'Good haul. That's ${meatCount}x meat and ${hideCount}x hide off your hands. (+${earned} gold)', [{ label: "Pleasure doing bu` | — | unreconciled |
| 366 | 5884 | `window.showDialogue(npc, greeting, [sellOption, newsOption, { label: "Good hunting.", action: () => {} }]);` | — | unreconciled |
| 367 | 5911 | `window.showDialogue(npc, isElf` | — | unreconciled |
| 368 | 5927 | `window.showDialogue(npc, "The craft's yours now. Mind the grain of the wood, and the hide won't fight you.", [{ label: "My thanks.", action: () => {} ` | — | unreconciled |
| 369 | 5933 | `window.showDialogue(npc, 'Still need ${Math.max(0, needHide - haveHide)} more hide and ${Math.max(0, needWood - haveWood)} more wood before I'll teach` | — | unreconciled |
| 370 | 5948 | `window.showDialogue(npc, isElf` | — | unreconciled |
| 371 | 5965 | `window.showDialogue(npc, "Bring me the makings, and I'll turn them into something worth carrying.", recipeOptions);` | — | unreconciled |
| 372 | 5969 | `options.push({ label: "Tell me of the craft.", action: () => window.showDialogue(npc, "Every hunter brings me hide sooner or later. What I make of it ` | — | unreconciled |
| 373 | 5971 | `window.showDialogue(npc, trusted ? "Back again. What do you need?" : "The Court's craft isn't a curiosity for tourists. Earn our trust first, then we'` | — | unreconciled |
| 374 | 5984 | `window.showDialogue(npc, "We'd best keep moving.", [{ label: "Safe travels.", action: () => {} }]);` | — | unreconciled |
| 375 | 5996 | `window.showDialogue(npc, "Much obliged. Keep your eyes on the tree line — the roads haven't been kind lately.", [{ label: "I'll manage.", action: () =` | — | unreconciled |
| 376 | 6011 | `window.showDialogue(npc, greeting, options);` | — | unreconciled |

**Total:** 376 direct call-sites.

## First reconciliation targets

Start with the opening Hollowmere conversations and the high-priority quest speakers, then work outward by independent NPC/quest. Keep the target mapping column explicit; where the source call-site branches into a quest effect, link the matching service and regression test rather than merely naming the NPC.
