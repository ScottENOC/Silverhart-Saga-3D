# Hex-crpg `campaign2World.js` dialogue call-site ledger

**Source:** `ScottENOC/Hex-crpg` pinned commit `4de96f16889d43cae91e03832c8eb1c1b4b00e42`  
**File:** `campaign2World.js` (5,687 lines)  
**Scan:** 34 direct `showDialogue(...)` call-sites; 22 `label:` declarations.  
**Status:** All rows start `unreconciled`. These calls are separate from the 376 call-sites in `campaign2Dialogue.js`.

## Rules

A row is only reconciled when its target dialogue node/service, complete text, options, gates, state effects, repeat behaviour, actor/world route and regression evidence are identified. Journal/note/prop interactions are dialogue content too; don't omit them because they are not NPC conversations. Dynamic `activeScene.text` must be traced to its source records.

## Call-sites

| # | Source line | Enclosing function (nearest detected) | Source excerpt | Port status |
|---:|---:|---|---|---|
| 1 | 859 | `buildGoblinCamp` | `window.showDialogue(chief, "Huh. Didn't expect that. Maybe you're not just another human come to run us off.", [{ label: "...", action: () => {} }]);` | fully mapped/tested: exact `GIFT_RESPONSE`, one-time gift gate and relationship effect covered by target unit test |
| 2 | 1232 | `readSunkenDeepWarning` | `window.showDialogue({ name: 'Weathered Rune-Plaque', customImage: 'journal' },` | unreconciled |
| 3 | 1861 | `readCryptEntranceNote` | `window.showDialogue({ name: "A Warning, Carved in Bone", customImage: 'journal' },` | unreconciled |
| 4 | 1940 | `readLichPhylacteryCoreNote` | `window.showDialogue({ name: 'Corvin Ashgrave\'s Phylactery', customImage: 'altar_unholy' },` | target text/state/choice/effect mapping found; object route exists; branch regression test still needed |
| 5 | 1944 | `readLichPhylacteryCoreNote` | `window.showDialogue({ name: 'Corvin Ashgrave\'s Phylactery', customImage: 'altar_unholy' },` | target text/options/effect mapping found; active/spent state covered in service; branch regression test still needed |
| 6 | 3319 | `readWizardTowerTome` | `window.showDialogue({ name: "Thessaly's Tome", customImage: 'journal' },` | unreconciled |
| 7 | 3334 | `quest` | `window.showDialogue({ name: "Thessaly's Ledger", customImage: 'journal' },` | unreconciled |
| 8 | 3340 | `quest` | `window.showDialogue({ name: "Thessaly's Ledger", customImage: 'journal' },` | unreconciled |
| 9 | 3415 | `readSunkenCaveLedger` | `window.showDialogue({ name: "Smuggler's Ledger", customImage: 'journal' },` | unreconciled |
| 10 | 3498 | `openTunnelJunction` | `window.showDialogue({ name: "Tunnel Junction", customImage: 'journal' }, "Old brick, worn smooth by years of foot traffic. Passages lead off in more than one direction.", options);` | source body and dynamic choices mapped; content/network/travel tests cover choices and routes, but do not assert the exact body text |
| 11 | 3602 | `readVampireGrave` | `window.showDialogue({ name: "A Shallow Grave", customImage: 'journal' },` | target grave visuals mapped; source journal dialogue/fang interaction not mapped |
| 12 | 3608 | `readVampireGrave` | `window.showDialogue({ name: "A Shallow Grave", customImage: 'journal' },` | target grave visuals mapped; source journal dialogue/fang interaction not mapped |
| 13 | 4349 | `readSignpost` | `window.showDialogue({ name: 'Signpost', customImage: 'journal' },` | unreconciled |
| 14 | 4508 | `buildReddale` | `window.showDialogue(guardEntity, "Much obliged. Won't remember seeing you.", [{ label: "Good.", action: () => {} }]);` | unreconciled |
| 15 | 4598 | `buildReddale` | `window.showDialogue(steward, "The manor's a big place. A man can't watch every hallway at once.", [{ label: "Good.", action: () => {} }]);` | unreconciled |
| 16 | 5382 | `activeScene` | `window.showDialogue({ name: activeScene.title }, activeScene.text, [{ label: "Understood.", action: () => {} }]);` | unreconciled |
| 17 | 5520 | `readAbandonedHouseJournal` | `window.showDialogue({ name: 'Journal', customImage: 'journal' },` | target abandoned-house encounter/journal action exists; source knowledge-gated journal text variants are absent |
| 18 | 5524 | `readAbandonedHouseJournal` | `window.showDialogue({ name: 'Journal', customImage: 'journal' },` | target abandoned-house encounter/journal action exists; source knowledge-gated journal text variants are absent |
| 19 | 5536 | `readDiscipleNote` | `window.showDialogue({ name: 'Note', customImage: 'journal' }, "Nothing left here worth reading again.");` | target note/evidence interaction route found; source note text and read-state parity open |
| 20 | 5541 | `readDiscipleNote` | `window.showDialogue({ name: 'Note', customImage: 'journal' },` | target evidence item/acquisition route found; source note text and read-state parity open |
| 21 | 5557 | `interactPhylacteryAltar` | `window.showDialogue(npc, "The altar is cold and empty now — whatever answered here once, it doesn't any longer.");` | unreconciled |
| 22 | 5564 | `interactPhylacteryAltar` | `window.showDialogue(npc,` | unreconciled |
| 23 | 5572 | `interactPhylacteryAltar` | `window.showDialogue(npc, "The altar hums faintly — it knows what you're carrying.", [` | unreconciled |
| 24 | 5579 | `interactPhylacteryAltar` | `window.showDialogue({ name: 'A Cold Voice', customImage: 'altar_unholy' },` | unreconciled |
| 25 | 5598 | `interactPhylacteryAltar` | `window.showDialogue(npc, "A cold ritual altar, long disturbed. There's nothing left to take.");` | unreconciled |
| 26 | 5613 | `readGoblinScoutNote` | `window.showDialogue({ name: 'Note', customImage: 'journal' },` | source full note text exists in `GoblinThreatFollowupContent`, but active world route returns a shorter summary via `ReddaleWatchQuestContent`; reconcile route/text |
| 27 | 5624 | `readEmberlodeLedger` | `window.showDialogue({ name: 'Ledger', customImage: 'journal' },` | unreconciled |
| 28 | 5628 | `readEmberlodeLedger` | `window.showDialogue({ name: 'Ledger', customImage: 'journal' },` | unreconciled |
| 29 | 5651 | `readSilverhartBountyBoard` | `window.showDialogue({ name: 'Bounty Board', customImage: 'journal' }, "The notice has been struck through — paid out.");` | unreconciled |
| 30 | 5655 | `readSilverhartBountyBoard` | `window.showDialogue({ name: 'Bounty Board', customImage: 'journal' }, "WANTED: Nix the Cutpurse, for repeated theft in the Commons market. 25 gold, paid on proof of the deed.");` | unreconciled |
| 31 | 5659 | `readSilverhartBountyBoard` | `window.showDialogue({ name: 'Bounty Board', customImage: 'journal' }, "Nothing else posted worth the walk.");` | unreconciled |
| 32 | 5664 | `readSilverhartBountyBoard` | `window.showDialogue({ name: 'Bounty Board', customImage: 'journal' }, "WANTED: Nix the Cutpurse, for repeated theft in the Commons market. 25 gold, paid on proof of the deed.");` | unreconciled |
| 33 | 5672 | `readDeepholdsMineLedger` | `window.showDialogue({ name: 'Ledger', customImage: 'journal' },` | unreconciled |
| 34 | 5676 | `readDeepholdsMineLedger` | `window.showDialogue({ name: 'Ledger', customImage: 'journal' },` | unreconciled |

## Remaining source content clusters without complete parity

- Sunken Deep warning plaque and crypt entrance note.
- Thessaly's tower tome and corruption-ledger text, including the active-quest evidence item.
- Sunken Cave smuggler ledger and its Rook clue.
- Vampire grave journal text, fang pickup and follow-up interaction (physical grave presentation is present).
- Signpost text assembled from the current landmark names.
- Reddale guard and manor-steward bribe-success dialogue.
- Ironbond arc endgame scene text and its battle-stage branches.
- Abandoned-house journal's Knowledge: Religion and non-specialist text variants.
- Disciple note's authored letter text (the evidence item/acquisition route exists).
- Ritual altar shard pickup/return/bind dialogue branches, which are distinct from the barrow phylactery-core interaction.
- Emberlode production-ledger state variants.
- Silverhart Commons bounty-board states and Nix the Cutpurse quest activation/completion.
- Deepholds mine-ledger state variants.

## Confirmed and partial target mapping — 2026-12-06

| Source area | Target evidence on `dev` | Assessment |
|---|---|---|
| Chief Skarnub gift response (source line 859) | `GoblinThreatCampaignContent.GIFT_RESPONSE` is the exact source sentence. `give_chief_gift` returns it after the one-time 60-gold gift and relationship update; `tests/test_goblin_threat_campaign_content.gd` checks the one-time gift and alliance unlock. | **Text, gate and effect mapped; focused target test exists.** |
| Tunnel junction (source line 3498) | `Campaign2TunnelInteractionContent.junction_prompt` uses the exact source body and builds destination/return choices from the live network. `tests/test_campaign2_tunnel_interaction_content.gd`, `test_campaign2_tunnel_network.gd` and `test_campaign2_tunnel_network_runtime.gd` cover choices, graph and travel. | **Mapped and regression-tested.** |
| Corvin's phylactery core (source lines 1940–1973) | `CampaignLocalQuestDialogueService` routes object ID `lich_phylactery_core` to `NecromancerHuntQuestContent.dialogue_for_phylactery_core`. Active/spent text, destroy/bind/leave choices, faction/region effects, skills and lich flags match the source behaviour. | **Content, choice and effect mapping found.** The target runtime test currently checks the physical prop placement, not the dialogue branches/effects; add focused branch regression coverage. |
| Goblin scout note (source line 5613) | The exact source note text exists as `GoblinThreatFollowupContent.SCOUT_NOTE_TEXT`, but the active world-object route goes through `ReddaleWatchQuestContent.dialogue_for_goblin_scout_note`, which presents a shorter summary. `tests/test_goblin_scout_note_world_interaction.gd` covers the clicked prop route, one-time read flag and -3 Hollowmere security effect. | **Route/effect tested; active text is not source-faithful.** Reconcile the route to the full authored note or explicitly accept the summary as a deliberate rewrite. |
| Vampire grave (source lines 3602–3608) | `WorldVampireGravePresentation` builds the source-described shallow earth, sheep carcass, throat punctures, fang and journal at the canonical coordinate. `tests/test_world_vampire_grave_presentation.gd` verifies those visuals. | **Physical presentation mapped; read dialogue, fang pickup and interaction effects are not mapped.** |
| Abandoned-house journal (source lines 5520–5524) | `AbandonedHouseDialogueService` supports the encounter and a journal-read action. | **Route/action partial only.** The source's two Knowledge: Religion-dependent journal texts are not present in the target service; the current read action is a placeholder prompt. |
| Disciple note (source lines 5536–5541) | `CampaignLocalQuestDialogueService.grant_disciple_evidence` and `DiscipleExposedQuestContent.grant_evidence` provide a one-time quest-evidence item route. | **Evidence acquisition partial.** The source folded-letter presentation/text is not reproduced by the target note route. |
| Remaining 23 call-sites | No specific target method/route with matching content was established in this pass. | **Unmapped.** Keep all rows open; do not close them based on related quest state or nearby NPC dialogue. |

The 34 source call-sites now divide into **one fully mapped/tested interaction**, **ten with some target content/route/presentation evidence but incomplete parity or branch/text tests**, and **23 with no target mapping established**. These are mapping statuses, not completion percentages.

## Notes

The direct call count is not a unique-line count: several calls are mutually exclusive state variants or repeated terminal responses. The 22 label declarations also include non-dialogue destination metadata in the tunnel junction, so each option must be classified rather than counted as a player choice by regex alone. The source baseline remains pinned to `4de96f16889d43cae91e03832c8eb1c1b4b00e42`.
