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
| 1 | 859 | `buildGoblinCamp` | `window.showDialogue(chief, "Huh. Didn't expect that. Maybe you're not just another human come to run us off.", [{ label: "...", action: () => {} }]);` | target dialogue text exact (`GIFT_RESPONSE`); one-time gift/relationship gate covered by target unit test |
| 2 | 1232 | `readSunkenDeepWarning` | `window.showDialogue({ name: 'Weathered Rune-Plaque', customImage: 'journal' },` | unreconciled |
| 3 | 1861 | `readCryptEntranceNote` | `window.showDialogue({ name: "A Warning, Carved in Bone", customImage: 'journal' },` | unreconciled |
| 4 | 1940 | `readLichPhylacteryCoreNote` | `window.showDialogue({ name: 'Corvin Ashgrave\'s Phylactery', customImage: 'altar_unholy' },` | target text/state/choice/effect mapping found; object route exists; branch regression test still needed |
| 5 | 1944 | `readLichPhylacteryCoreNote` | `window.showDialogue({ name: 'Corvin Ashgrave\'s Phylactery', customImage: 'altar_unholy' },` | target text/options/effect mapping found; active/spent state covered in service; branch regression test still needed |
| 6 | 3319 | `readWizardTowerTome` | `window.showDialogue({ name: "Thessaly's Tome", customImage: 'journal' },` | unreconciled |
| 7 | 3334 | `quest` | `window.showDialogue({ name: "Thessaly's Ledger", customImage: 'journal' },` | unreconciled |
| 8 | 3340 | `quest` | `window.showDialogue({ name: "Thessaly's Ledger", customImage: 'journal' },` | unreconciled |
| 9 | 3415 | `readSunkenCaveLedger` | `window.showDialogue({ name: "Smuggler's Ledger", customImage: 'journal' },` | unreconciled |
| 10 | 3498 | `openTunnelJunction` | `window.showDialogue({ name: "Tunnel Junction", customImage: 'journal' }, "Old brick, worn smooth by years of foot traffic. Passages lead off in more than one direction.", options);` | target body and dynamic tunnel choices mapped; content, network and travel have focused target tests |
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

## Important content clusters to map

- Goblin chief bribe-success response.
- Sunken Deep warning plaque and crypt entrance note.
- Corvin Ashgrave phylactery: already-destroyed/bound state, two active choices and defer option.
- Thessaly's tower tome and ledger: clue text and inventory-dependent outcomes.
- Sunken Cave smuggler ledger and tunnel junction dynamic destinations.
- Vampire grave discovery and ashen-fang pickup.
- Signpost text assembled from current landmark names.
- Reddale guard/steward bribe-success responses.
- Ironbond arc endgame dynamic scene text.
- Necromancer journal knowledge-gated variants, disciple note, phylactery altar branches and ritual responses.
- Goblin scout note and mine ledger state variants.
- Silverhart bounty board: completed/active/unstarted states and quest activation.

## Notes

The direct call count is not a unique-line count: several calls are mutually exclusive state variants or repeated terminal responses. The 22 label declarations also include non-dialogue destination metadata in the tunnel junction, so each option must be classified rather than counted as a player choice by regex alone. The initial source scan counted 34 direct calls; this ledger is the line-level checklist for that separate file.


## Initial target comparison — 2026-12-06

A first target-side trace confirms some of this file is already represented, but not all 34 rows have a proven destination:

| Source area | Target evidence found on `dev` | Current assessment |
|---|---|---|
| Corvin's phylactery core (source lines 1940–1973) | `CampaignLocalQuestDialogueService` routes object ID `lich_phylactery_core` to `NecromancerHuntQuestContent.dialogue_for_phylactery_core`; target exposes destroy/bind/leave choices and the same core description. | **Confirmed content/choice mapping** for this interaction. Still verify the in-world prop route and all post-choice effects against the source callbacks. |
| Goblin scout note (source line 5613) | `CampaignLocalQuestDialogueService` routes `goblin_scout_note` to the Reddale Watch content. | **Route found**; exact text and effect parity still need a direct source-to-target comparison. |
| Disciple note/evidence (source lines 5536–5541) | `CampaignLocalQuestDialogueService` grants/serves Disciple Exposed content and routes disciple dialogue. | **Related target content found**; confirm the note's source text, one-time acquisition and evidence effects. |
| Corvin's wider lich-hunt dialogue | `NecromancerHuntQuestContent` contains the phylactery scene, decisions, quest state and aftermath. | **Partial mapping**; source's read-note variants, journal clues and all outcomes still need reconciliation. |
| Thessaly's tome/ledger and persistent reactions | Persistent-character dialogue content includes Thessaly state/reaction handling. | **Related character state found**, but no direct evidence yet that the two source prop interactions and their full texts are ported. |
| Remaining world calls | Candidate target services exist for local quest dialogue, Emberlode/Millbrook residents, Ironbond, and persistent characters. | **Unreconciled** until each call-site is assigned to a specific target method/test. |

Important: a keyword hit or a related quest service is not proof of parity. The source's literal wording often differs from target wording; the confirmed phylactery interaction is the one clear exact-content/choice match from this first pass. Keep the other rows open until their target method and regression evidence are recorded.
