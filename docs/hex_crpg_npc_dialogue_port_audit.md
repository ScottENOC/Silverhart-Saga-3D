# Hex-crpg NPC, companion and dialogue port audit

**Audit date:** 2026-12-02  
**Target branch:** `dev` (audit started from `aa44c6123db2092fc82c5a8cbee04e0a28033418`)  
**Source baseline:** `ScottENOC/Hex-crpg` `main` at `4de96f16889d43cae91e03832c8eb1c1b4b00e42`  
**Scope:** named NPC identities, companion story/relationship content, dialogue call-sites and runtime integration. This is an inventory and gap report, not a claim of end-to-end parity.

## Executive summary

| Area | Source inventory | Target evidence on `dev` | Assessment |
|---|---:|---|---|
| Named NPCs | 98 core roster records + 22 Millbrook/Emberlode expansion residents = **120** | 32 unique profile names, 57 unique non-empty settlement-placement names (58 placement entries), 2 names present in both | **82/120 source roster records (68%)** have a matching target profile or settlement placement by normalized display-name frequency. 38 have no match in those two runtime-facing datasets. |
| Hollowmere starting cast | 22 authored entries | 22 Hollowmere NPC entries | Starting cast has a full authored roster record; this does not by itself prove every actor or interaction is validated in-game. |
| Companion relationship moments | 244 authored moments in source | Target relationship moment content/state integration | Substantially ported; needs branch-by-branch behavioural parity validation. |
| Companion quest chapters | 9 authored chapters in source chain data | Target chapter definitions/state service | Chapter data exists; earlier prerequisites, individual dialogue and world triggers are not all complete. |
| Campaign 2 conversation trees | 376 `showDialogue(...)` call-sites and 570 `label:` choice declarations in `campaign2Dialogue.js` | Multiple target conversation/quest services; no proven one-to-one call-site ledger | **Not fully reconciled.** Do not turn raw string counts into a completion percentage. |
| Static keyed dialogue | 16 keyed entries in `dialogue.js` | Target dialogue services/presentation pipeline | Needs key-by-key mapping and in-game verification. |

The 82/120 NPC figure is deliberately conservative and mechanical: it counts an exact normalized display-name match in either `data/characters/campaign2_named_npc_profiles.json`, `data/characters/hollowmere_npcs.json`, or `data/world/campaign2_settlement_layouts.json`. It does **not** count a source-only legacy appearance record as an active target profile. It also does not claim the matched NPC is fully integrated or playable.

## 1. Named NPC reconciliation

### Source roster

The 120 source/audit keys comprise:
- **98 core Campaign 2 named NPC records** from the source legacy named-NPC roster.
- **12 Millbrook residents**.
- **10 Emberlode residents**.

### Current target-facing records

On the audited `dev` snapshot:
- `campaign2_named_npc_profiles.json` and `hollowmere_npcs.json` contain **32 unique non-empty display names**.
- `campaign2_settlement_layouts.json` contains **58 NPC placement entries**, representing **57 unique non-empty names**, across its settlement layouts.
- **2** names appear in both profile and placement datasets.
- The target profile/placement union contains **87** unique names. By matching duplicate display names by frequency, **82 of the 120 source roster records** are represented; those are **80 unique source display names**. Seven target-only names sit outside the source roster: Wren Talbot, Bram Fenwick, Player Character, Nix Sharpear, Warlord Grukk Ironhide, Brother Alden and Snik Fangtooth. The source's 98 core records contain 96 unique display names (two duplicate names are intentionally retained as separate actor records).

### Core source names with no target profile or settlement placement match

These 16 names remain unmatched in the audited runtime-facing datasets:
1. Tavern Patron
2. Guild Assassin
3. Tomas Wren
4. Del Ashworth
5. The Bone Trader
6. Old Hessa
7. Fort Soldier Halric
8. Fort Soldier Wenna
9. Fort Soldier Dunstan
10. Fort Soldier Ysolt
11. Fort Soldier Bram
12. Fort Soldier Cadha
13. Sentinel Ilyndra
14. Sentinel Thaeril
15. Loremaster Faelan
16. Bowmaster Ellandrie

### Expansion residents with no target placement/profile match

**Millbrook (12):** Edda Crowl, Bran Tallow, Brother Cale, Marda Pell, Iven Noll, Rilla Noll, Tom Ewer, Mae Ewer, Elsin Ward, Pate Durn, Sella Durn and Nim Orrel.

**Emberlode (10):** Mara Quill, Hobb Fen, Dorrin Slate, Tansy Pike, Sister Anwen, Jory Kest, Elka Marrow, Perrin Doss, Nessa Vane and Cal Wren.

The current Millbrook layout contains Petra Hollis and Quartermaster Rurik Voss; the current Emberlode layout contains Corran Vale, Bettina Marrow and Rennik Coalmarrow. Those are not substitutes for the 22 named expansion residents above.

### Recent additions already accounted for

- **PR #616 – Commander Ysolde Hart:** merged; uses her existing identity and Northwatch placement/interaction rather than creating a duplicate.
- **PR #617 – Fenn's The Living Boundary:** merged; adds Elder Nessa's profile/placement and wires Fenn's dialogue, clues, resolutions and follow-on unlock.
- **PR #618 – Aldric's The Broken Vigil:** merged after all three latest-head workflows passed. Adds Aldric's post-recruitment quest and reuses existing Guildmaster Petra Voss and Baron Corwin Aldervale; no duplicate NPCs or placements.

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

- **Merged:** Alden – *The Uncounted* (#613); Fenn – *The Living Boundary* (#617); Aldric – *The Broken Vigil* (#618).
- **Earlier target companion quests already present:** examples include Wren's *Parents*, *Price of Silence* and *Crown's Quiet Hand*; Mirabel's *Unquiet Concordance*; Reyna's *Empty Blind*; Balrik's *Last Hold*; Aelwen's *Living Accord*.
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

1. **Close the 38-record NPC gap** in source order, starting with NPCs required by active quest chains (the six Northwatch soldiers, the two Sil'thandriel sentinels, Loremaster Faelan, Bowmaster Ellandrie, Guild Assassin and The Bone Trader). Do not add map placements on unvalidated upper/underground floors; identity and dialogue work can proceed independently.
2. **Create the source-call-site dialogue ledger** for `campaign2Dialogue.js`, grouped by NPC and quest. Port independent NPC conversation trees in separate PRs when they do not share the same NPC or state dependencies.
3. **Finish companion story integration** chapter-by-chapter, preserving each source trigger, choice, relationship effect, party outcome and post-quest reactivity.
4. **Run end-to-end validation** with the real NPC spawned in the world, interact, traverse every available branch, save/reload, and verify the persisted outcome.

## 6. Audit limitations

- This is a static comparison of the source `main` snapshot and target `dev` data/code surfaces.
- Exact normalized name matching can miss aliases or intentional renames. Any alias must be documented explicitly before it counts as a match.
- Profile/placement presence is not proof of correct model, actor registration, dialogue routing, floor validity or in-game reachability.
- Dialogue call-site counts are source complexity indicators, not unique utterance counts or a port percentage.
- The audit should be refreshed as NPC and dialogue PRs merge; the source and target commit SHAs above define this snapshot.

## 7. Post-snapshot follow-up — Bowmaster Ellandrie

The static audit above is pinned to the `dev` base before the Bowmaster profile follow-up. A closer source/target check found that her leatherworking lesson was already implemented in `SylvanBowmasterTeachContent`, routed through `CampaignLocalQuestDialogueService`, and exercised by `test_campaign_quest_service.gd`. The gap was the character-owned identity profile, not the quest dialogue logic.

The follow-up adds profile ID `sylvan_bowmaster` (the ID expected by the existing dialogue service), explicitly maps it to source roster key `bowmaster_ellandrie_elf_female`, and validates the identity/appearance in `test_campaign2_character_definition_registry.gd`. It intentionally adds **no coordinates or physical placement**: the source NPC belongs to Sil'thandriel's upper-canopy city, and the world stream must own placement after that multi-story location is validated.

Once this follow-up merges, the source-roster-record/profile-or-placement match rises from **82/120 to 83/120**; **37 records** remain unmatched in those two datasets. Bowmaster still does not count as end-to-end validated until the actor is placed, spawned, and interacted with in the running world.
