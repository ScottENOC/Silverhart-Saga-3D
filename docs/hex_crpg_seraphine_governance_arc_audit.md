# Queen Seraphine governance arc: source-to-port audit

**Audit date:** 2026-12-06  
**Source:** `ScottENOC/Hex-crpg` `seraphineArc.js` and `tests-unit/seraphine-arc.test.js` at `4de96f16889d43cae91e03832c8eb1c1b4b00e42`  
**Target:** `ScottENOC/Silverhart-Saga-3D` `dev` at `60eb23b9308819aac2809720bf88cde578612718`  
**Parent audit:** [Secondary dialogue source-to-port ledger](hex_crpg_secondary_dialogue_port_ledger.md)

## Finding

**The governance arc is not ported.** The target has a real Queen Seraphine audience, three evergreen topics, a personal-burden conversation, a manor request, a Court Wizard evidence handover and a Chancellor-tunnel report. It also has general quest registration, faction reputation/influence and companion relationship infrastructure. Those are useful foundations, but none is an equivalent of the source's three-chapter governance quest, its six mandatory counsellor conversations, nine policy outcomes, companion policy review, or post-arc alignment.

This is a source-to-target code/data comparison, not a claim that no similar behaviour could exist in an uninspected runtime path. The target quest registry and focused Queen content/test files were inspected directly.

## Source arc structure

The source installs itself as `root.seraphineArc`, with build marker `20261001-seraphine-arc-v1`. It decorates the existing Queen and counsellor dialogue trees rather than replacing the ordinary Queen audience. The three chapter IDs and gates are:

| Chapter | Stable source quest ID | Required consultations | Start condition |
|---|---|---|---|
| 1 — The Crown and the Company | `seraphine_crown_and_company` | Chancellor Merric Vane; Petra Voss | Ironbond merchant influence in Silverhart >= 25, surface power >= 25, or the player has chosen an Ironbond side |
| 2 — The Border Decree | `seraphine_border_decree` | Commander Elira Hart; Elder Marta | Chapter 1 completed, then 12 in-game hours |
| 3 — What the Crown May Hide | `seraphine_what_crown_may_hide` | Court Wizard Thessaly; High Cleric Adelram | Chapter 2 completed, then 12 in-game hours |

The first chapter starts from Ironbond's economic leverage over the Crown. The second considers the limits of emergency border powers and collective penalties. The third establishes who may inspect sealed Crown decisions and whether secrecy is reviewable. The chapter descriptions and decision prompts are authored in source lines 18–21; the start/cooldown gate is lines 23–25.

### Counsellor routes

Each chapter requires both named perspectives before its decision can be resolved. The source adds a context-specific option to the existing counsellor dialogue tree and records the consultation once. The target currently has NPC identities/dialogue foundations for these characters, but no governance consultation route or chapter-linked once-only consultation state was found.

| Source key / dialogue tree | Speaker | Chapter perspective | Source lines |
|---|---|---|---:|
| `chancellor` / `palace_chancellor` | Chancellor Merric Vane | Treasury/contract disruption and the costs of auditing, seizing or divesting Ironbond | 28–29 |
| `petra` / `reddale_guildmaster` | Petra Voss | Commercial dependence, property precedent and the consequences of freezing Company assets | 29–30 |
| `hart` / `northwatch_commander` | Commander Elira Hart | Operational value and risks of checkpoints, curfews and collective punishment | 30–31 |
| `marta` / `elder_marta` | Elder Marta | Community trust and the harm of treating whole populations as guilty | 31–32 |
| `thessaly` / `royal_wizard` | Court Wizard Thessaly | Dangerous information versus unchecked authority over the lock | 32–33 |
| `adelram` / `high_cleric` | High Cleric Adelram | Emergency action versus later independent review | 33–34 |

The consultation handler records the speaker/time and only advances the chapter to its reckoning stage after both required consultations are complete (source lines 35–36). A generic quest-state flag or an NPC's presence is not enough to reproduce this gate.

## Nine policy outcomes and their effects

The source offers three player-authored outcomes per chapter. The table records the source's authored policy, the mechanical deltas, and companion approval reactions. Values below are source deltas, not target implementation values.

| Chapter | Outcome key | Policy selected | State deltas (restraint / centralisation / confidence) | World/faction effects | Companion approval deltas |
|---|---|---|---|---|---|
| Company | `public_audit` | Public audit; ordinary warrants for provable crimes | +18 / +5 / +4 | Ironbond surface power -12; Ironbond standing -10; Crown standing +4 | Wren +3, Aldric +3, Reyna +2 |
| Company | `emergency_seizure` | Freeze Company assets and seize Crown-facing ledgers | -24 / +27 / +7 | Ironbond surface power -25; Ironbond standing -25; Crown standing +6 | Wren -2, Aldric -2, Mirabel -2, Reyna -3 |
| Company | `brokered_limits` | Divestment/conflict rules while retaining Ironbond as a counterweight | +9 / -8 / +3 | Ironbond surface power -6; Ironbond standing +3; Crown standing +2 | Mirabel +1, Fenn +1, Reyna +1 |
| Border | `equal_law` | Investigate named offenders; no collective penalties | +21 / -6 / +5 | Goblin standing +6; Crown standing +3; Aldervale security +2 | Wren +3, Aldric +3, Fenn +2, Reyna +3, Alden +2 |
| Border | `security_zones` | Temporary checkpoints, night restrictions and search powers with expiry dates | -10 / +18 / +5 | Goblin standing -8; Crown standing +2; Aldervale security +8 | Wren -1, Fenn -1, Alden -1 |
| Border | `collective_penalties` | Community liability, seizure and movement restrictions where raiders are concealed | -27 / +29 / +8 | Goblin standing -24; Crown standing +4; Aldervale security +13 | Wren -5, Aldric -4, Fenn -4, Reyna -4, Alden -5 |
| Secrets | `charter_review` | Standing independent review of sealed decisions after immediate danger | +29 / -15 / +5 | Crown standing +4 | Wren +3, Aldric +3, Mirabel +3, Reyna +3 |
| Secrets | `narrow_seals` | Case-by-case secrecy with written reasons and expiry dates; Crown retains final authority | +7 / +4 / +3 | Crown standing +2 | Mirabel +1, Reyna +1 |
| Secrets | `royal_secrets` | Permanent secret Crown council acting without external review | -31 / +28 / +9 | Crown standing +5 | Wren -4, Aldric -3, Mirabel -5, Reyna -5, Alden -2 |

Source definitions and consequence application: lines 37–55. Companion approval is only applied to companions currently in the party (not the player character), and only when the corresponding outcome is selected (lines 37–38, 54).

The source also supports a **Queen-decides** option for every chapter. Its autonomous choice is derived from accumulated restraint/centralisation and, for chapter 1, Ironbond surface power (source lines 53–55). The decision is stored separately as `resolution = queen_decides` and `effectiveResolution = <policy>`; the player receives confidence for trusting Seraphine to decide. Chapter completion awards 300 XP, or 400 XP for the final chapter.

## Cumulative political state and endgame alignment

The arc maintains a persistent player-side state object with:
- restraint, centralisation and confidence scores, each clamped to -100…100;
- policy keys for Ironbond, border and secrecy decisions;
- once-only event keys and a bounded history;
- an alignment initially set to `independent`.

The Queen's posture is derived from the accumulated values: `ruthless`, `hard_crown`, `restrained`, `rule_bound` or `pragmatic` (source lines 7–12). Existing world outcomes are folded into this state once, including wizard evidence, the Chancellor tunnel report, returned phylactery and Wren's Crown chapter resolution (line 17). This cross-quest reconciliation is an important dependency: the arc is not isolated from earlier campaign decisions.

After chapter 3, the Queen offers a final alignment conversation. Depending on the Queen's posture, the player can:
- support her as a `crown_loyalist` and become a royal agent;
- oppose her as a `crown_opponent`;
- choose `ironbond_counterweight`, strengthen Ironbond and potentially choose its side if no side was previously selected;
- remain a `crown_reformer` when the Queen's posture is not hard;
- remain an `independent_ally` without joining court;
- defer the decision.

The state transition and faction consequences are in source lines 65–67. Subsequent Queen dialogue can describe her posture and confidence in the player (lines 68–70). This is a campaign alignment consequence, not just a closing conversation.

## Target comparison

| Target area inspected | What exists | What it does not establish |
|---|---|---|
| `scripts/simulation/persistent_character_dialogue_content.gd` | Queen Seraphine's baseline audience, greenskin/Ironbond/necromancy topics, personal-burden question, manor request/follow-up, wizard-evidence choice and Chancellor-tunnel report (notably lines 124–178, 181–222, 225–266, 274–389) | No three chapter IDs, counsellor consultation state, policy decision trees, accumulated governance posture, companion policy review or final alignment branch |
| `tests/test_persistent_character_dialogue_content.gd` | Tests baseline greeting gates, topic responses, relationship memory, manor/evidence/tunnel options and tunnel faction effects | No governance chapter, six-counsellor route, nine policy branch, Queen-decides or final alignment test |
| `scripts/quests/campaign_quest_registry.gd` | Central registration for 37 quest content modules; Ironbond pitch and border-war quest modules are registered | None of the three `seraphine_*` chapter IDs is registered; the adjacent Ironbond/border quests are not substitutes for the Queen's policy chain |
| `scripts/quests/campaign_quest_service.gd` | Generic facade for registering, starting, progressing, completing and failing journal quests | It is infrastructure, not authored Queen quest content or policy effect resolution |
| `scripts/simulation/campaign_faction_simulation.gd` | Faction seeding, goblin reputation cascades and Ironbond merchant-influence drift | No Seraphine policy outcomes, regional security consequences, or governance posture/alignment logic |
| `tests/test_campaign_quest_service.gd` | Asserts the current 37 quest registrations and generic quest lifecycle | No Seraphine governance quest registration or branch coverage |

**Reusable foundations:** the target's `CampaignQuestRegistry` / `CampaignQuestService`, `CampaignJournal` faction and region-stat APIs, `PersistentCharacterRelationshipState`, the Queen's existing dialogue content, and the source-to-target companion decision/reaction infrastructure are plausible building blocks. The port should use the target simulation/journal as authoritative state rather than transplanting the source's browser globals, direct `root.showDialogue` hooks or direct mutation patterns.

## Test-coverage comparison

The pinned source test `tests-unit/seraphine-arc.test.js` covers:
- confidence separated from kingdom standing and once-only synchronization of earlier campaign consequences;
- mandatory two-person consultation before chapter resolution;
- public-audit and emergency-seizure behaviour;
- Queen-decides behaviour for restrained and hardline prior state;
- the 12-hour chapter delay;
- cumulative harsh and restrained postures;
- loyalist and Ironbond-counterweight alignment transitions;
- knowledge-gated companion decision review.

It does **not** directly assert every one of the nine outcome branches. In particular, the test stubs `adjustRegionStat` as a no-op, and its companion relationship adjustment is also a no-op; the source test therefore does not verify the actual Aldervale security delta or the full companion approval table. The port should improve on this by table-testing all nine outcomes, including every faction/region/relationship delta, rather than treating the source test as complete effect coverage.

On the target, the existing Queen test exercises baseline topics and campaign interactions only. There is no target-side governance-arc test because no target implementation was found.

## Port requirements / acceptance checklist

- [ ] Add stable definitions for all three source chapter IDs, with sequential completion and 12-hour world-time gates.
- [ ] Register the chapters centrally; keep chapter content and domain effects out of location-specific NPC scripts.
- [ ] Add the six named counsellor consultation routes and persist each consultation once against the active chapter.
- [ ] Require both consultations before exposing resolution choices; reject stale/duplicate choices safely.
- [ ] Port all nine authored policy outcomes and their exact narrative summaries.
- [ ] Apply restraint, centralisation, confidence, policy flags, Ironbond power/standing, Crown standing, goblin standing and Aldervale security deltas through authoritative campaign services.
- [ ] Apply the companion approval deltas to present party members and test missing/not-present companions.
- [ ] Add Queen-decides behaviour based on accumulated state, keeping chosen resolution and effective resolution distinct.
- [ ] Add companion decision review using only knowledge actually learned; do not display hidden numeric approval scores.
- [ ] Reconcile existing outcomes (wizard evidence, tunnel report, phylactery return and Wren Crown resolution) idempotently.
- [ ] Persist state/history/policies/alignment through save/load and verify repeat refreshes do not duplicate effects.
- [ ] Add final alignment options and their faction/quest-side consequences, including preserving any already chosen Ironbond/Crown side.
- [ ] Add target tests for every outcome, each chapter gate, consultation gating, Queen-decides thresholds, save/load, idempotency, companion absence and all alignment paths.

## Audit conclusion

The Queen's existing target conversations are a **partial baseline port**, not the governance arc. The source arc is a distinct high-priority campaign feature with three chapters, six consultation routes, nine authored policies, a cumulative political-state model, companion review/reactions and endgame alignment. Keep it open in the port ledger until the content, effects, actor routes and target regression tests are present.
