# Hex-crpg NPC, companion and dialogue port audit

**Audit date:** 2026-12-05  
**Target baseline:** `dev` at `75b9114e05f7f6b68a7261377c48695caabbee0b`; the target-facing counts below include this PR's two supplemental NPC additions.  
**Source baseline:** `ScottENOC/Hex-crpg` `main` at `4de96f16889d43cae91e03832c8eb1c1b4b00e42`  
**Scope:** named NPC identities, companion story/relationship content, dialogue call-sites and runtime integration. This is an inventory and gap report, not a claim of end-to-end parity.

## Executive summary

| Area | Source inventory | Target evidence on `dev` | Assessment |
|---|---:|---|---|
| Named NPCs | 98 core roster records + 22 Millbrook/Emberlode expansion residents = **120** | 35 unique profile names, 59 unique non-empty settlement-placement names (60 placement entries), 4 names present in both | **120/120 source roster records (100%)** have a matching target profile or settlement placement by normalized display-name frequency. 14 additional target-only names sit outside the source roster. |
| Hollowmere starting cast | 22 authored entries | 22 Hollowmere NPC entries | Starting cast has a full authored roster record; this does not by itself prove every actor or interaction is validated in-game. |
| Companion relationship moments | 244 authored moments in source | Target relationship moment content/state integration | Substantially ported; needs branch-by-branch behavioural parity validation. |
| Companion quest chapters | 9 authored chapters in source chain data | Target chapter definitions/state service | Chapter data exists; earlier prerequisites, individual dialogue and world triggers are not all complete. |
| Campaign 2 conversation trees | 376 `showDialogue(...)` call-sites and 570 `label:` choice declarations in `campaign2Dialogue.js` | Multiple target conversation/quest services; no proven one-to-one call-site ledger | **Not fully reconciled.** Do not turn raw string counts into a completion percentage. |
| Static keyed dialogue | 16 keyed entries in `dialogue.js` | Target dialogue services/presentation pipeline | Needs key-by-key mapping and in-game verification. |

The 120/120 NPC figure is deliberately mechanical: it counts exact normalized display-name matches in `data/characters/campaign2_named_npc_profiles.json`, `data/characters/hollowmere_npcs.json`, or `data/world/campaign2_settlement_layouts.json`. A profile and a settlement placement for the same actor count as one target identity; duplicate source display names are matched by frequency across the two target datasets. It does **not** count a source-only legacy appearance record as an active target profile, and it does not prove that every dialogue branch, quest trigger, family/home routine or runtime interaction is complete.

## 1. Named NPC reconciliation

### Source roster

The 120 source/audit keys comprise:
- **98 core Campaign 2 named NPC records** from the source legacy named-NPC roster.
- **12 Millbrook residents**.
- **10 Emberlode residents**.

### Current target-facing records

On the audited `dev` snapshot:
- `campaign2_named_npc_profiles.json` and `hollowmere_npcs.json` contain **78 unique non-empty display names**.
- `campaign2_settlement_layouts.json` contains **61 NPC placement entries**, representing **60 unique non-empty names**, across its settlement layouts.
- **6** names appear in both profile and placement datasets.
- The target profile/placement union contains **132** unique names. By matching duplicate display names by frequency, **all 120 of the 120 source roster records** are represented; those are **118 unique source display names** (two names are intentionally duplicated in the source roster, and both occurrences have target matches).
- **No source roster names remain unmatched** in these three audited runtime-facing datasets. Fourteen target-only names sit outside the 120 source roster keys: Preceptor Garran Vey, Queen Aelwen Sil'thandriel, Inquisitor Halden Voss, Witch Hunter Perren, Witch Hunter Oswin, Crown Archivist Merra Vale, Elspeth Vane, Wren Talbot, Bram Fenwick, Player Character, Nix Sharpear, Warlord Grukk Ironhide, Brother Alden and Snik Fangtooth. Merra and Elspeth are quest-specific actors from `wrenCrownQuietHand.js`, not additions to the 98-record core roster or the 120 audited roster keys. The source's 98 core records contain 96 unique display names (two duplicate names are intentionally retained as separate actor records).

### Remaining source-roster gaps

No named NPC identities from the 98 core records or the 22 Millbrook/Emberlode expansion residents remain unmatched by name in the audited profile/placement datasets. This is identity coverage only; it does not certify dialogue, schedules, homes, family relationships, quests or runtime behaviour.

### Recent additions already accounted for

- **PR #616 – Commander Ysolde Hart:** merged; uses her existing identity and Northwatch placement/interaction rather than creating a duplicate.
- **PR #617 – Fenn's The Living Boundary:** merged; adds Elder Nessa's profile/placement and wires Fenn's dialogue, clues, resolutions and follow-on unlock.
- **PR #618 – Aldric's The Broken Vigil:** merged after all three latest-head workflows passed. Adds Aldric's post-recruitment quest and reuses existing Guildmaster Petra Voss and Baron Corwin Aldervale; no duplicate NPCs or placements.
- **PR #748 – Wren's The Long Silence:** merged; ports the parents investigation, eight evidence paths, four-clue threshold, three resolutions and persistent Wren relationship/story consequences.
- **PR #749 – Wren's The Price of Silence:** open; ports the Reddale investigation, clue/skill gates, four outcomes and Silverhart lead. Its stealth infiltration remains an explicitly labelled auto-success placeholder with physical mission requirements documented as pending.
- **PR #750 – Wren's The Crown's Quiet Hand NPC preparation:** open; adds static supplemental profiles and Silverhart placements for Crown Archivist Merra Vale and Elspeth Vane. They remain outside the 98-core roster count; their detailed appearance profiles and individual GLBs are not yet authored.
- **PR #746 – Queen Seraphine's governance arc:** open; ports the three policy chapters and companion-review navigation. Learned-trait inference remains a separate shared personality-knowledge follow-up.

## 2. Companion content inventory

The source contains a broad companion content surface beyond the main quest chapters:
- `companionQuestChains.js`: nine companion quest chapters and their authored choices.
- `companionRelationshipMoments.js`: 244 authored relationship moments.
- `companionRelationships.js` and `companionAffinity.js`: relationship and affinity rules.
- `companionMajorQuestReactivity.js`: major campaign-event reactions.
- `persistentCharacterDialogueHooks.js` and `ordinaryDialogueConsequences.js`: persistent dialogue hooks and ordinary conversation consequences.
- `wrenCharacterArc.js`, `wrenAldricEvergreenDialogue.js`, `otherCompanionEvergreenDialogue.js`, and the companion personality/banter files: personal, reactive and repeatable conversations.

The target has shared foundations for companion campaign content, relationship state, quest-chain state, persistent dialogue content, major-quest reactivity and conversation routing. That is a meaningful architecture port, but the presence of these shared services is not proof that every source hook and branch is connected.

### Character-specific quest status known from the current port stream

- **Merged:** Alden – *The Uncounted* (#613); Fenn – *The Living Boundary* (#617); Aldric – *The Broken Vigil* (#618); Wren – *The Long Silence* (#748).
- **In progress:** Wren – *The Price of Silence* (#749); Wren – *The Crown's Quiet Hand* actor preparation (#750), with the chapter port still pending.
- **Other existing target companion quests:** examples include Mirabel's *Unquiet Concordance*, Reyna's *Empty Blind*, Balrik's *Last Hold* and Aelwen's *Living Accord*. Their source branch/effect parity still needs systematic reconciliation.
- **Still requiring systematic reconciliation:** the remaining chapter prerequisites, source event triggers, dialogue choices, relationship consequences, party departure/retention outcomes, rewards, and post-completion conversations for every companion.

Do not count a quest as fully ported solely because its ID, chapter data or a regression test exists. The completion bar is source branch/effect parity plus runtime access.

## 3. Dialogue source inventory

The source's main Campaign 2 conversation file, `campaign2Dialogue.js`, is large (6,013 lines) and contains:
- **376** direct `showDialogue(...)` call-sites.
- **570** `label:` choice declarations.
- Per-NPC conversation trees, quest-gated branches, follow-up responses and world-state-dependent variants.

The source `dialogue.js` contains **16** keyed static dialogue entries. Companion dialogue is also distributed across the relationship, quest-chain, banter, ambient chatter, personality, evergreen conversation and persistent-hook files listed above.

These counts are useful measures of source complexity, not counts of unique spoken lines. A single call-site can contain several follow-up lines; a line may be selected conditionally; some strings are generated or composed dynamically; and some source systems are event-driven rather than using `showDialogue`. Consequently, the earlier approximate target literal-string count is not a valid parity denominator.

### Target integration surfaces found

- `scripts/presentation/campaign_conversation_controller.gd`
- `scripts/world/campaign_npc_interaction_service.gd`
- `scripts/simulation/companion_campaign_dialogue_service.gd`
- `scripts/simulation/companion_campaign_content.gd`
- `scripts/simulation/persistent_character_dialogue_content.gd`
- `scripts/simulation/companion_major_quest_reactivity_content.gd`
- Quest-specific dialogue services for Fenn, Aldric, Alden and Reyna, plus other local/campaign quest services.

This confirms that the target has shared interaction and dialogue infrastructure and several real content integrations. It does not establish that the 376 source call-sites have been individually mapped.

## 4. Dialogue parity ledger still required

The next audit increment should build a stable source-call-site ledger rather than compare raw string totals. Each source conversation entry should receive:
1. Source file and stable key/function/call-site identifier.
2. Speaker/NPC identity and the target identity ID.
3. Entry condition (quest, location, faction, skill, relationship, time or world flag).
4. Player choices and every follow-up branch.
5. State writes and consequences (quest, inventory, reputation, relationship, party, world flags).
6. Target implementation location and test.
7. Runtime validation state: authored, routed, reachable, branch-tested, save/load-tested, visually checked.

Use these states distinctly:
- `missing`
- `content_authored`
- `routed_unverified`
- `branch_tested`
- `runtime_validated`

A line is not complete just because its text exists in a resource. A conversation is not complete until its gating, choices, state effects and return/repeat behaviour are represented.

## 5. Recommended execution order

1. **Close the 37-record NPC gap** in source order, starting with NPCs required by active quest chains (the six Northwatch soldiers, the two Sil'thandriel sentinels, Loremaster Faelan, Guild Assassin and The Bone Trader). Do not add map placements on unvalidated upper/underground floors; identity and dialogue work can proceed independently.
2. **Create the source-call-site dialogue ledger** for `campaign2Dialogue.js`, grouped by NPC and quest. Port independent NPC conversation trees in separate PRs when they do not share the same NPC or state dependencies.
3. **Finish companion story integration** chapter-by-chapter, preserving each source trigger, choice, relationship effect, party outcome and post-quest reactivity.
4. **Run end-to-end validation** with the real NPC spawned in the world, interact, traverse every available branch, save/reload, and verify the persisted outcome.

## 6. Audit limitations

- This is a static comparison of the source `main` snapshot and target `dev` data/code surfaces.
- Exact normalized name matching can miss aliases or intentional renames. Any alias must be documented explicitly before it counts as a match.
- Profile/placement presence is not proof of correct model, actor registration, dialogue routing, floor validity or in-game reachability.
- Dialogue call-site counts are source complexity indicators, not unique utterance counts or a port percentage.
- The audit should be refreshed as NPC and dialogue PRs merge; the source and target commit SHAs above define this snapshot.

## 7. Bowmaster Ellandrie — identity port complete, placement pending

PR #608 (quest) and PR #624 (identity profile) are merged. Her source-authored teaching quest is implemented and tested, and her stable `sylvan_bowmaster` profile is mapped to source roster key `bowmaster_ellandrie_elf_female`. No physical coordinates were invented: Sil'thandriel's upper-canopy actor placement remains a world-stream dependency. Bowmaster therefore counts in the 83/120 identity/profile-or-placement inventory but is not end-to-end validated until the actor is placed, spawned and interacted with in the running world.


## 8. Refresh — 2026-12-02

This refresh is pinned to target `dev` at `4bd3ebbfc3ace4e7fd76ca225bca69e1d3c2faea` and source `Hex-crpg/main` at `4de96f16889d43cae91e03832c8eb1c1b4b00e42`.

### Confirmed changes since the earlier campaign audit

- **PR #608 — The Bow Remembers the Hand:** merged. The source-authored Bowmaster teaching quest is implemented and tested, including the race/standing gates, material requirements, skill award and faction consequences.
- **PR #624 — Bowmaster Ellandrie profile:** merged. Adds the stable `sylvan_bowmaster` identity mapped to source roster key `bowmaster_ellandrie_elf_female`. It intentionally does not invent a Sil'thandriel upper-canopy coordinate.
- **PR #613 — Alden's The Uncounted:** merged. Adds the companion quest integration and its tested campaign-state consequences.
- **PR #616 — Commander Hart interaction:** merged. Connects the existing Northwatch commander identity to a dedicated live interaction without duplicating her.
- **PR #617 — Fenn's The Living Boundary:** merged. Adds the Elder Nessa profile/placement, Fenn's clue and resolution dialogue, persistent consequences and follow-on unlock.
- **PR #618 — Aldric's The Broken Vigil:** merged after all three latest-head workflows passed. Adds the companion quest's evidence-gated branch, four resolutions and persistent relationship/faction/world consequences.

### Refreshed NPC baseline

The target-facing datasets now contain 33 unique non-empty names across the two profile catalogues, 57 unique non-empty settlement-placement names (58 entries), with two names represented in both. Matching by normalized display name and duplicate frequency gives **83 of 120 source roster records represented** and **37 unmatched**. This is a record-presence measure only. The 37 unmatched records include the six Northwatch soldiers, the two Sil'thandriel sentinels, Loremaster Faelan, Guild Assassin, The Bone Trader, Old Hessa, Tomas Wren and Del Ashworth, plus the 22 Millbrook/Emberlode residents.

### Dialogue call-site baseline

A fresh scan of the pinned 6,013-line `campaign2Dialogue.js` source confirms **376 direct `showDialogue(...)` call-sites**. These are call-sites, not unique lines. The source's 570 `label:` choice declarations and 69 explicit `dialogueId` values remain separate inventories. The companion and evergreen dialogue modules are additional scope and must not be treated as covered by this Campaign 2 file count.

A new `campaign2_dialogue_callsite_ledger.md` records all 376 source call-sites by source line and ordinal. Every row starts as unreconciled; a row only advances when its target node, choice branches, gates and effects have been checked. This is the baseline for measuring dialogue migration without pretending a raw text-string comparison is parity.

### Companion integration status update

The merged work above closes the following individual companion/campaign integrations: Alden's *The Uncounted*, Fenn's *The Living Boundary*, Aldric's *The Broken Vigil*, and the Bowmaster's teaching interaction. These are distinct from the nine later companion chapter definitions already present in the shared chain data. The latter still require chapter-by-chapter checks for prerequisites, dialogue routing, world triggers, relationship deltas, party outcomes and save/load behaviour.

The audit remains intentionally conservative: authored text or a passing isolated content test does not prove the actor is spawned at the right place or that every branch is reachable in the running world.


## 9. Refresh — 2026-12-06 (after PR #752)

The source-file-level inventory is now maintained separately in [Hex-crpg dialogue source-file ledger](hex_crpg_dialogue_source_file_ledger.md). That ledger identifies the main conversation registry, keyed dialogue, companion/evergreen systems, ambient pools, persistent-character hooks and character/quest-specific modules. It deliberately distinguishes authored dialogue from supporting selection/state logic and marks uncertain files for a secondary content scan.

**PR #752 is merged** at target commit `60eb23b9308819aac2809720bf88cde578612718`. Its Wren *The Crown's Quiet Hand* and Mirabel *Unquiet Concordance* chapters have focused content/branch regression coverage. Update the chapter rows in the file-level ledger accordingly, but do not treat either source file as wholly complete: Wren's evergreen and other personal dialogue, and Mirabel's separate Disguise Self conversation, remain distinct audit items. Thessaly and Corvin's chapter-specific clue routes are evidence for those chapter paths, not proof that all their original NPC conversations have been ported.

The existing [376-call-site ledger](campaign2_dialogue_callsite_ledger.md) remains scoped to direct `showDialogue(...)` calls in `campaign2Dialogue.js`. It is not a complete inventory of the other dialogue-bearing source modules. The next pass must extend call-site/branch-level tracking to keyed `dialogue.js` entries, ambient chatter, evergreen/personality conversations, contextual banter, and quest-specific modules.

**No dialogue completion percentage is reported.** Until each source tree has a target mapping and branch/effect evidence, the correct state is partial or unreconciled.


### Verified source-file scan update — 2026-12-06

A direct fetch-and-scan of the pinned Hex-crpg tree has now confirmed additional dialogue-bearing modules that were missing from the initial index: `adelramCathedralShepherd.js`, `emberlodeExpansion.js`, and `millbrookContent.js`. It also confirms that `partyConversationDynamics.js`, `partyConversationRollout.js`, and `persistentCharacterCrossReactivity.js` contain authored conversation/reaction material and must be included in the active audit, not left as generic secondary candidates. The 16 keyed entries in `dialogue.js` are real ambient/arena dialogue despite that file also containing image diagnostics.

The source ledger now records the full root-level scan: all 212 root-level JavaScript files were fetched and marker-scanned. This remains a partial content scan of the repository as a whole because 278 JavaScript files sit in subdirectories, and the scan is not an AST census. No aggregate completion percentage is justified.


The source scan also found **34 additional direct `showDialogue(...)` call-sites in `campaign2World.js`** (5,687 lines, with 22 `label:` declarations). These include journal/prop interactions, Corvin's phylactery choices, Thessaly's notes, necromancer evidence, bribe responses, the Ironbond endgame scene and the Silverhart bounty board. They are now tracked separately in [the Campaign 2 world call-site ledger](campaign2_world_dialogue_callsite_ledger.md). The deeper target comparison now confirms one fully mapped/tested interaction: Chief Skarnub's gift response. The Thieves' Guild tunnel junction's body/choices are mapped and its route is tested, but the exact body text is not asserted by the current test. The phylactery-core text/options/effects and several other routes have partial mapping but need focused branch tests or source-text reconciliation; the goblin scout-note world route currently presents a summary rather than the full source note. The vampire grave has physical presentation but not its read/fang interaction. The updated ledger records two fully mapped/tested rows, nine partial rows and 23 rows with no target mapping established. The two large Campaign 2 files therefore have 410 direct call-sites combined (376 + 34), before keyed dialogue and ambient/companion pools are counted.


### Campaign 2 world dialogue mapping update — 2026-12-06

The follow-up target trace found:
- Chief Skarnub's post-gift response is an exact text match in `GoblinThreatCampaignContent.GIFT_RESPONSE`; the one-time gift and alliance unlock are covered by a target unit test.
- The Thieves' Guild tunnel junction body and dynamic travel/return choices are represented by `Campaign2TunnelInteractionContent`; dedicated content, network and runtime tests cover the route.
- Corvin's phylactery-core text, spent state, destroy/bind/leave choices and consequence descriptors are present in `NecromancerHuntQuestContent`; a focused target test for those dialogue branches/effects is still missing.
- The goblin scout-note full source text exists in a follow-up content constant, but the active world-object route uses a shorter summary through the Reddale Watch service.
- The vampire grave's physical dressing is present and tested; the source journal text and fang pickup interaction are not mapped.
- The abandoned-house journal action and disciple evidence-item route exist, but their original source note text/variants are not reproduced.

See the [34-row Campaign 2 world ledger](campaign2_world_dialogue_callsite_ledger.md) for the row-by-row status.


### Wilderness dialogue gap found — 2026-12-06

The continued source scan found two further dialogue-bearing modules: `wildernessIncidents.js` and `wildernessConsequences.js`. Together they add two direct `showDialogue(...)` presenter call-sites, but their content pools contain multiple selectable incident and factional encounter branches. `wildernessFactionBeliefs.js` supplies the gating/choice logic and is tracked as a dependency rather than separate dialogue content.

The current Silverhart `dev` tree contains wilderness harvesting/spawning and several scripted encounter resolvers, but the targeted audit did not find a general roadside/ruin/camp incident content service or a factional traveller/merchant conversation service. This is a likely unported content area and is now called out in the source ledger. It still needs an explicit port decision and a dedicated implementation/validation plan; no target parity is claimed.

The inspected direct-call count is now 412 across four files: `campaign2Dialogue.js` (376), `campaign2World.js` (34), `wildernessIncidents.js` (1) and `wildernessConsequences.js` (1). This is not a unique-line or total-dialogue count.


### Focused follow-up: two further confirmed companion/vendor gaps — 2026-12-06

A direct re-open of the source and target implementations confirms that Wren's romance dialogue remains missing even though the target relationship state supports attraction, romantic bonds and agreements. The source has six direct dialogue call-sites and meaningful accept/end/defer branches; no corresponding target romance conversation service or branch test was found.

The Silverhart fashion-market source also remains unported as a feature. Its four named vendor NPCs and five dialogue-tree keys are absent from the target merchant catalogue. The target merchant service supports static stock and purchases, but not the source's daily colour/opacity/metal variants, bespoke garment/armour design or delayed commissions. The source-to-target detail is recorded in the [secondary dialogue port ledger](hex_crpg_secondary_dialogue_port_ledger.md).


### Queen Seraphine governance arc gap — 2026-12-06

The optional-chain audit found 16 `showDialogue?.(...)` invocations in `seraphineArc.js` plus 45 labelled options. This module contains three sequential governance chapters: The Crown and the Company, The Border Decree, and What the Crown May Hide. Each requires two named counsellor consultations before the Queen resolves one of three policy outcomes; the arc also applies faction/region/companion consequences, offers companion decision review, and ends with a player-alignment conversation.

The target `PersistentCharacterDialogueContent` does contain Queen Seraphine's baseline topics, personal-burden conversation, manor request/follow-up, wizard-evidence route and Chancellor-tunnel report. It does **not** contain the source's three-chapter governance chain, six-counsellor flow, nine policy outcomes, companion decision-review surface or post-arc alignment branch. The Queen is therefore partly ported, but this governance arc remains a concrete content gap. See the [optional-call ledger](hex_crpg_optional_dialogue_callsite_ledger.md) and [secondary port ledger](hex_crpg_secondary_dialogue_port_ledger.md).

The optional-call pass also found 18 missed presenter invocations in Wren Crown, 11 in Aldric Measure of Oath, and additional optional calls in Alden, Mirabel, Wren Price of Silence and companion/reaction modules. Counts based only on the ordinary `showDialogue(` spelling are incomplete; the new ledger records 70 optional-chain invocations across 11 inspected modules.
