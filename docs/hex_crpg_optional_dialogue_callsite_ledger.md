# Hex-crpg optional dialogue call-site ledger

**Source baseline:** `ScottENOC/Hex-crpg` commit `4de96f16889d43cae91e03832c8eb1c1b4b00e42`  
**Audit date:** 2026-12-06

## Why this ledger exists

The earlier direct-call scan used `showDialogue(` and missed JavaScript optional-chain invocations written as `showDialogue?.(`. Those calls are real dialogue presentation paths when the presenter exists. This ledger records the optional-chain invocations found during focused reinspection of known dialogue-bearing modules.

Counts below are regex invocation counts, not unique dialogue scenes. Multiple invocations can share a source line. The line list gives the source lines containing one or more optional calls. This is a focused follow-up, not a proof that every optional call in all 212 root files has been found.

## Confirmed optional-chain call sites

| Source file | Optional `showDialogue?.(...)` invocations | Source lines | Audit consequence |
|---|---:|---|---|
| `seraphineArc.js` | 16 | 36, 55, 62, 64, 67, 69 | Queen governance arc and alignment/review branches; not represented by the target's existing Queen topic conversations. |
| `wrenCrownQuietHand.js` | 18 | 132, 155, 157, 170, 173, 179, 181, 185, 194, 205, 209, 214, 225, 305, 335, 350, 352, 407 | These are part of the chapter already ported and branch-tested in PR #752; include them in source call-site totals, not as a newly missing feature. |
| `aldricMeasureOfOath.js` | 11 | 172, 194, 204, 216, 227, 229, 315, 345, 358, 359, 406 | Source chapter has dialogue despite zero ordinary-call matches; target branch mapping remains open. |
| `ordinaryDialogueConsequences.js` | 1 | 199 | Additional optional presentation path in ordinary choice follow-up. |
| `companionQuestChains.js` | 5 | 147, 148, 151, 152 | Chapter consultation/reckoning/resolution presentation; source text payload comparison is already documented separately. |
| `companionRelationshipMoments.js` | 1 | 575 | Repeatable relationship-moment presentation. |
| `partyConversationDynamics.js` | 1 | 54 | Party reaction/conversation presentation. |
| `aldenUncounted.js` | 4 | 228, 238, 259, 373 | Add four optional presentation calls to the 12 ordinary calls. |
| `mirabelUnquietConcordance.js` | 3 | 359, 446, 505 | Add three optional presentation calls to the 27 ordinary calls. |
| `wrenPriceOfSilence.js` | 9 | 216, 227, 242, 250, 261, 272, 287, 293, 327 | Add nine optional presentation calls to the 14 ordinary calls. |
| `persistentCharacterCrossReactivity.js` | 1 | 184 | Optional cross-character reaction presentation. |

**Total in this focused sample: 70 optional-chain invocations across 11 files.** This is not the total optional-call count across the source repository.

## Important Queen Seraphine finding

`seraphineArc.js` contains 16 optional dialogue invocations and 45 labelled authored decision/counsel options. Its three sequential governance chapters are:

1. **The Crown and the Company** — counsel from Chancellor Merric Vane and Petra Voss; choose public audit, emergency seizure or brokered limits.
2. **The Border Decree** — counsel from Commander Elira Hart and Elder Marta; choose equal law, security zones or collective penalties.
3. **What the Crown May Hide** — counsel from Court Wizard Thessaly and High Cleric Adelram; choose charter review, narrow seals or royal secrets.

The source also records companion approval reactions, Queen autonomy/decision outcomes, policy and faction/region effects, a companion-choice review, and a post-arc player-alignment conversation.

Target comparison: `persistent_character_dialogue_content.gd` does implement Queen Seraphine's persistent topics, personal-burden conversation, manor request/follow-up, wizard-evidence route and Chancellor-tunnel report. Those are genuine partial overlaps. However, the target tree has no equivalent three-chapter governance quest chain, no six-counsellor consultation flow, no nine policy outcomes, no companion decision-review surface for these outcomes, and no post-arc alignment branch matching the source. The Queen's baseline conversation is therefore **partly ported; the governance arc remains unported/unverified**. Do not treat the existence of the Queen's target dialogue service as proof of this arc's completion.

## Count correction

- `campaign2Dialogue.js`: 376 ordinary invocations; no optional-chain calls found in this check.
- `campaign2World.js`: 34 ordinary invocations; no optional-chain calls found in this check.
- `wildernessIncidents.js` and `wildernessConsequences.js`: one ordinary invocation each; no optional-chain dialogue calls found in this check.
- Several chapter modules previously reported as zero ordinary calls do contain optional-chain invocations. Their zero counts must not be read as zero dialogue.

Future inventory refreshes should count both `showDialogue(` and `showDialogue?.(`, and distinguish dialogue presentation from message-log notifications.
