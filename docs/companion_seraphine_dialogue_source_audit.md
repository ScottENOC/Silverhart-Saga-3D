# Companion and Queen Seraphine dialogue parity audit

**Audit date:** 2026-12-04  
**Source:** `ScottENOC/Hex-crpg` `main`, pinned at `4de96f16889d43cae91e03832c8eb1c1b4b00e42` where available from the Wren source inventory.  
**Target:** `ScottENOC/Silverhart-Saga-3D` `dev`, inspected 2026-12-04.  
**Purpose:** distinguish source-authored dialogue, target implementation, open port work, and genuine gaps. A file or closed PR is not by itself proof of runtime parity.

## Roster boundary

The source relationship/dialogue roster is six characters: Wren Talbot, Ser Aldric Thorne, Mirabel Quill, Fenn Oakheart, Reyna Fletcher, and Brother Alden. **Dagna is not in Hex-crpg.** She is deliberately excluded from this parity audit; her original dialogue and personality work will be authored after the source port is complete. Do not count the absence of Dagna from source catalogues as a porting defect, and do not invent dialogue to fill it.

Fenn and Brother Alden are source dialogue characters but are not members of Silverhart's five-companion roster. Their NPC dialogue routes should remain separate from recruitable-companion membership.

## Executive status

| Source area | Silverhart evidence/status | Remaining work |
|---|---|---|
| Companion relationship profiles, relationship interpretation and authored relationship voice lines | Existing relationship-state implementation on `dev`; original relationship port predates this audit | Verify all source agreement/breach mechanics and save/load behaviour; do not create another relationship meter |
| Relationship and camp moments | Existing `CompanionRelationshipMomentContent` and service on `dev` | Runtime trigger/selection parity remains distinct from content presence |
| Wren character-arc topics | `WrenCharacterArcState` on `dev`; familiarity-gated stay topic and post-parents reflection are present | Wren's source quest completion flag must be backed by the actual quest port |
| Companion evergreen/conversation-memory pools | PR #744's `CompanionEvergreenDialogueService` is present on `dev` | Verify final topic/variant/gate counts against both source files and exercise live presentation |
| Contextual companion banter and personality conversations | PR #729 remains open and its new services/content are not on `dev` | Complete integration, validation and merge of the canonical stack |
| Wren relationship-conflict, intimacy and Disguise Self scenes | PR #726 remains open; #729 is stacked on it | Validate exact prerequisites, all outcomes, persistence and live trigger; presentation is still prose/shared-panel rather than cinematic |
| Companion triad discussions | PR #739 remains open, stacked on #729/#726 | The 15 core scenes are authored in the port; optional player-behaviour-shaped response variants remain missing |
| Major quest reactivity | Existing `CompanionMajorQuestReactivityContent` and later evergreen reflections cover parts of this | Reconcile every source trigger/outcome and ensure no source reaction is silently omitted |
| Queen Seraphine audience and recurring topics | #270 and follow-up context/streamed-interaction work (#499, #508, #292) are represented on `dev` | Complete branch/effect parity audit against source, especially one-shot effects and unlock gates |
| Queen Seraphine three-chapter governance arc | PR #746 is open and contains the three source chapters | Validate all three chapters and add missing companion-perspective/reaction features listed below |

## Companion source inventory

### Shared source catalogues

- `companionContextualBanter.js`: 15 pairings, 45 exchanges, 30 companion-opinion lines, and contextual reactions across ten event categories. PR #729 is the current canonical port candidate; older #728/#731/#732 work is superseded/overlapping and must not be merged as duplicate implementations.
- `companionPersonalityConversations.js`: 12 topics and 36 authored variants across the six source characters. PR #729 is the current canonical port candidate.
- `companionTriadConversations.js`: 15 pair-discussion scenes. PR #739 ports the four core response paths and the discussion lifecycle. It explicitly defers optional variants supplied by `partyConversationDynamics.js`.
- `wrenAldricEvergreenDialogue.js` and `otherCompanionEvergreenDialogue.js`: evergreen topics, finite personal anecdotes, milestone reflections and reactive dialogue. PR #744 is represented on `dev`; keep this separate from quest implementation and verify outcome-specific gates.
- `companionRomance.js`: relationship interpretation/agreements and breach rules for the six source characters, plus the dedicated Wren love-versus-attraction conversation. The source has relationship voice lines for all six, but it does not contain six separate romance-conflict cutscenes. Do not invent them.
- `companionRelationshipMoments.js`: relationship-band and camp-specific moments, already represented by Silverhart's relationship-moment content/service.
- `companionMajorQuestReactivity.js`: counsel/reactions for the Vessel-Seeker/lich storyline. Compare event-by-event with the Silverhart service and evergreen reactions.

### Wren-specific source material

The source inventory in `docs/wren_dialogue_source_inventory.md` identifies these areas:

- Main talk tree: holding-up variants, parents background, elf/wizard protagonist variants, and Disguise Self topic.
- Dedicated love-versus-attraction conflict conversation, with three materially different player responses.
- Character-arc topics: why Wren stays and the post-parents reflection.
- Relationship/camp moments, five pair-banter relationships, opinions and ten contextual reaction categories.
- Personality topics about mercy/accountability and loyalty/independence.
- Quest-linked story modules: `wrenParentsInvestigation.js`, `wrenPriceOfSilence.js`, and `wrenCrownQuietHand.js`.
- One-time lich-transformation fallout in `campaign2Dialogue.js`.

The first five areas are partly represented by existing Silverhart code and PRs #726, #729 and #744. The three Wren personal quest modules must be reconciled with the active quest-port stream rather than duplicated in a dialogue-only service. In the reviewed `dev` snapshot, `wren_parents` is referenced by Wren's arc reflection gate, but the source quest ID was not found in the reviewed companion quest-chain JSON, campaign quest registry, or local quest dialogue service. Treat that as an explicit unresolved quest-port dependency until the quest stream proves otherwise. Also check the source Price of Silence and Crown's Quiet Hand branches and their aftermath reflections.

### Other companion quest dialogue

Quest-linked personal stories are not all evergreen dialogue. The current source/target work includes Aldric's Broken Vigil and Measure of an Oath, Mirabel's Unquiet Concordance, Fenn's Living Boundary, Reyna's Empty Blind, and Brother Alden's Uncounted. Later companion chapter data is separate from ordinary personality/banter topics. Check each quest's intro, consultations, player branches, companion counsel, outcome reflections and persistent effects before marking that character's dialogue complete.

## Queen Seraphine source inventory

### Existing audience and recurring topics

Source: `campaign2Dialogue.js`, `silverhart_queen`.

The source-authored content includes:

1. Greenskin access denial until Elder Marta vouches for the player, followed by a distinct vouched greeting.
2. Standing-tiered audience greetings.
3. Greenskin topic with peaceful-alliance, destroyed-tribe and unresolved-border variants.
4. Ironbond topic with high-, low- and middle-influence variants.
5. Necromancy topic reflecting returned phylactery, carried shard, cult standing or no known evidence.
6. Inner-city manor request at 60 standing, including a different follow-up once granted.
7. Active Wizard Vendetta evidence handover.
8. Reporting the Chancellor's tunnel only when independently discovered, including sealing the passage and reputation effects.
9. Persistent personal question/response and relationship-memory progression.

Silverhart has the Queen's persistent content methods in `PersistentCharacterDialogueContent`, plus the context extraction and streamed interaction work associated with #270/#499/#508/#292. The remaining audit is to compare each source branch and effect with the live interaction resolver, not merely to check that the greeting text exists. In particular verify the 60-standing manor gate, item consumption/evidence transfer, independent tunnel-discovery gate, one-shot tunnel world effect, and all necromancy evidence variants.

### New three-chapter governance arc

Source: `seraphineArc.js`. PR #746 ports:

- **The Crown and the Company** — public audit, emergency seizure, or brokered limits.
- **The Border Decree** — equal law, security zones, or collective penalties.
- **What the Crown May Hide** — charter review, narrow seals, or royal secrets.

The port preserves named consultations, policy state, companion reactions, autonomous Queen-decides outcomes and the twelve-hour inter-chapter delay. PR #746 is open; it is not counted as merged or runtime-validated.

### Additional source systems not yet reconciled

Two adjacent source modules add important dialogue around these conversations:

- `partyConversationDynamics.js` shapes player-perspective responses from recorded choices, supports race/class/skill-qualified expertise, tracks public/whisper/deferred conversation channels, handles eavesdroppers/privacy, and queues companion reactions to Queen policy decisions. It also contains specific Wren/Aldric/Reyna/Mirabel/Alden policy reactions. Silverhart's triad PR explicitly omits the behaviour-shaped answer variants, and the reviewed Seraphine governance content does not yet contain the source's full companion-review/interjection/privacy behaviour. This is a real source-system gap, not a reason to fabricate extra lines.
- `companionDecisionAnticipation.js` supplies the source's learned-companion-perspective review of Queen policy choices. `seraphineArc.js` uses it to let the player consider how companions might interpret a policy based only on what the player has learned. The reviewed PR #746 content did not contain an equivalent companion-review flow. This should be ported or explicitly scoped as a follow-up; do not silently mark the governance arc fully dialogue-complete without it.

## Work order

1. Finish the canonical companion stack in dependency order: #726, then #729, then #739. Verify #744's merged evergreen implementation against source counts and live UI.
2. Keep Dagna excluded until all Hex-crpg source-authored companion dialogue has been reconciled.
3. Reconcile Wren's three personal quest modules with the parallel quest-port work. Do not implement duplicate quest triggers in the companion talk service.
4. Finish and validate #746's three Seraphine chapters, then add the missing companion-perspective review and the policy reactions/privacy behaviour from the source modules, reusing existing dialogue and campaign-state owners.
5. Run a final source-to-runtime matrix with each source ID, prerequisites, player options, effects, persistence and live trigger. Only then call the companion/Seraphine dialogue port complete.

## Validation rule

A source dialogue item is complete only when its authored text/branches, eligibility, effects, persistence, runtime trigger and player-visible presentation are all accounted for. A static string or content-file presence is not enough. Keep `dev` as the integration target and do not merge any PR with failed or incomplete required checks.
