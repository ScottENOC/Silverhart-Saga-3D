# Party conversation dynamics and campaign reaction rollout audit

**Audit date:** 2026-12-06  
**Source:** `partyConversationDynamics.js`, `partyConversationRollout.js`, and their focused tests at Hex-crpg commit `4de96f16889d43cae91e03832c8eb1c1b4b00e42`  
**Target:** Silverhart Saga 3D `dev` at `60eb23b9308819aac2809720bf88cde578612718`  
**Related:** [Secondary dialogue source-to-port ledger](hex_crpg_secondary_dialogue_port_ledger.md), [Seraphine governance arc audit](hex_crpg_seraphine_governance_arc_audit.md)

## Executive finding

**The source's general party-conversation system is not ported as a whole.** Silverhart has a focused, useful implementation for the Vessel-Seeker / necromancer hunt: companion-specific counsel at three quest stages and once-only relationship/affinity rewards on completion. Silverhart also has a pair-based camp conversation service. Those are not equivalents of the source's player-behaviour history, expertise-aware option shaping, privacy/hearing-aware reaction channels, deferred private-conversation queue, Queen-policy reactions, or broad campaign-outcome rollout.

The target implementation is therefore assessed as **partial and feature-specific**. Some of the source's intended outcomes and authored voices are represented in the hunt counsel, but the general framework and most cross-quest reactions remain unported or unverified.

## 1. Source: player behaviour, party expertise and conversation channels

`partyConversationDynamics.js` is a runtime-wide conversation layer, not merely a pool of companion barks.

| Capability | Source behaviour | Target comparison |
|---|---|---|
| Behaviour history | Records player choices by stable source/choice/context key; deduplicates repeated evidence; accumulates weighted behavioural tags with bounded weights and observation history. | No equivalent general player-choice history/tag service found in the reviewed target tree. Target relationship axes are not a substitute: these tags describe observed player conduct and inform later dialogue. |
| Voice adaptation | Adds a small number of eligible authored player-voice variants while retaining baseline options. | No general option-shaping service driven by accumulated behavioural evidence found. |
| Party expertise | Finds party contributors by skill, class/level and race; can use a companion's expertise rather than requiring the player character to qualify. | Target character/class/skill data exists, but no matching general dialogue-option expertise selector was identified in the inspected target services. |
| Companion expression profiles | Gives each companion different public/whisper/defer probabilities. Wren and Aldric are more likely to speak publicly; Reyna favours whispers; Fenn and Alden more often defer. | No equivalent general channel selector found. |
| Privacy and hearing | Uses dialogue-hearing volume ranges, distance and line of sight to estimate privacy and identify NPCs who overhear whispers. | The target audit did not find an integrated dialogue-hearing/privacy layer for companion reactions. |
| Deferred conversation queue | Merges related concerns per companion, escalates urgency, waits for sufficient privacy, expires stale concerns, and offers private follow-up choices. | No equivalent persisted queue/availability/expiry flow found in the reviewed target content. |
| Private response memory | Listening, deferring and closing a companion down become behavioural evidence for later dialogue. | No equivalent general feedback loop identified. |
| Queen policy hooks | Wraps options marked with `decisionOutcome`, records the player's policy choice, and emits outcome-specific companion reactions. | Queen baseline dialogue exists, but no general option decorator or policy-reaction hook was found in target Queen content. |

The source's six companion expression profiles are deliberately differentiated:

| Companion | Public | Whisper | Defer |
|---|---:|---:|---:|
| Wren | 0.68 | 0.14 | 0.18 |
| Ser Aldric | 0.56 | 0.12 | 0.32 |
| Mirabel | 0.38 | 0.43 | 0.19 |
| Fenn | 0.14 | 0.20 | 0.66 |
| Reyna | 0.14 | 0.68 | 0.18 |
| Brother Alden | 0.10 | 0.16 | 0.74 |

These are selection weights, not guarantees. The chosen channel also depends on urgency, sensitivity, available authored text, preferred channel and privacy. The source can let one companion react immediately and queue another for a later private conversation rather than having everyone speak at once.

### Queen policy reactions

The source tags all ten governance resolutions for behavioural history:

`public_audit`, `emergency_seizure`, `brokered_limits`, `equal_law`, `security_zones`, `collective_penalties`, `charter_review`, `narrow_seals`, `royal_secrets`, and `queen_decides`.

It also authors immediate/deferred reaction content for six outcomes:
- `emergency_seizure`: Aldric and Reyna;
- `collective_penalties`: Wren, Reyna and Alden;
- `royal_secrets`: Mirabel, Reyna and Alden;
- `public_audit`: deferred Mirabel response;
- `equal_law`: deferred Wren response;
- `charter_review`: deferred Reyna response.

The system chooses a channel and avoids dumping every reaction into the same immediate exchange. The Queen-specific reaction strings and behaviour tags are documented in `partyConversationDynamics.js` lines 10–25; the recording/deferred queue and dialogue wrapping are lines 31–60.

**Implication for the Seraphine port:** the governance arc audit's companion approval deltas are not the whole reaction feature. The source also has independent player-behaviour tags and companion-authored responses that depend on who is present and whether the conversation can be overheard.

## 2. Source: campaign outcome rollout

`partyConversationRollout.js` registers **20 quest IDs and 80 authored outcome specifications**. Each mapped completion can record behavioural evidence once; ten specific quest/outcome combinations additionally trigger cross-companion reactions.

### The 20 mapped quest catalogues

| Quest ID | Outcome coverage |
|---|---|
| `aelwen_living_accord` | `marked_buffer`, `joint_stewardship`, `press_silverhart` |
| `balrik_last_hold` | `seal_below`, `survey_only`, `bounded_reclamation` |
| `wizard_vendetta` | `queen`, `wizard`, `noble` |
| `wren_price_of_silence` | `protect_petra`, `proof`, `vengeance`, `leverage`, `wren_leads` |
| `wren_crown_quiet_hand` | `public_inquiry`, `restore_names`, `bury_for_stability`, `wren_decides` |
| `aldric_broken_vigil` | `spare_patrol`, `public_accountability`, `private_closure`, `buried_for_money` |
| `aldric_measure_of_oath` | `literal_obedience`, `release`, `bounded_service`, `aldric_decides` |
| `mirabel_unquiet_concordance` | `restricted_research`, `experiment`, `open_copy`, `destroy_appendix`, `mirabel_leads` |
| `fenn_living_boundary` | `restore_channel`, `split_channel`, `drain_marsh`, `fenn_leads` |
| `reyna_empty_blind` | `turn_in`, `witness_deal`, `double_agent`, `let_disappear`, `reyna_leads` |
| `alden_uncounted` | `restore_names`, `close_record`, `keep_sealed`, `alden_leads` |
| `aldric_weight_of_command` | `shared_command`, `take_every_burden`, `refuse_command`, `companion_decides` |
| `mirabel_borrowed_voice` | `limited_testimony`, `full_reconstruction`, `refuse_method`, `companion_decides` |
| `mirabel_place_for_dangerous_books` | `accept_curatorship`, `shared_archive`, `keep_wandering`, `companion_decides` |
| `fenn_fire_in_understory` | `mosaic_burn`, `obey_rule`, `hand_clear`, `companion_decides` |
| `fenn_groves_answer` | `return_traditional`, `changed_charter`, `remain_outside`, `companion_decides` |
| `reyna_shared_watch` | `joint_watch`, `reyna_centre`, `private_network`, `companion_decides` |
| `reyna_rangers_writ` | `take_writ`, `distributed_charter`, `reject_writ`, `companion_decides` |
| `alden_missing_sixth` | `return_and_name`, `pursue_network`, `close_record`, `companion_decides` |
| `alden_rule_for_living` | `take_office`, `rotating_ministry`, `return_contemplation`, `companion_decides` |

The catalogue distinguishes a companion-delegated resolution from the concrete policy that ultimately took effect. Behaviour history records agency/trust rather than falsely attributing the companion's concrete policy to the player. Cross-reactions use the effective resolution when one exists. Completed old saves are backfilled with behavioural evidence without replaying old companion reactions; new completions are processed once.

### Ten authored cross-companion reaction routes

| Quest and outcome | Reacting companion | Concern |
|---|---|---|
| `aelwen_living_accord:press_silverhart` | Fenn | Farmland pressure and the elven/forest boundary |
| `balrik_last_hold:survey_only` | Mirabel | Restraint around the sealed Deep |
| `wizard_vendetta:wizard` | Aldric | Independent accountability for accusations against the powerful |
| `wizard_vendetta:noble` | Reyna | Political weaponisation of evidence |
| `wren_price_of_silence:vengeance` | Alden | Anger versus a proportionate verdict |
| `wren_price_of_silence:leverage` | Reyna | Turning evidence into currency |
| `aldric_broken_vigil:buried_for_money` | Wren | Paying for silence after discovering institutional wrongdoing |
| `reyna_empty_blind:double_agent` | Alden | Treating a frightened compromised scout as a person |
| `alden_uncounted:keep_sealed` | Wren | Human cost of sealing missing-person/burial records |
| `mirabel_borrowed_voice:full_reconstruction` | Alden | Ethical boundary around reconstructing a dead person's testimony |

The rollout also provides explicit opt-in helpers for ordinary authored dialogue, so a scene can record player-choice evidence without automatically classifying generic shop or inn chatter. It exposes registry inspection and safely ignores unmapped outcomes.

## 3. Target: what is genuinely present

### Vessel-Seeker / necromancer hunt reactivity

Target file: `scripts/simulation/companion_major_quest_reactivity_content.gd`.

This is a real feature, not just a similarly named placeholder:
- `apply_hunt_completion_reactivity` applies once-only relationship and affinity rewards when `necromancer_hunt` completes;
- rewards are applied to present companions from an explicit table, with stable event keys and a journal guard against replay;
- the party witness list is recorded in journal decisions;
- `counsel_lines` provides stage-specific lines for the six companions at `hunt`, `lich` and `parley`;
- the lines react to companion quest resolutions and arc state, such as Aldric's Broken Vigil, Mirabel's Concordance, Wren's arc, Reyna's Empty Blind and Alden's Uncounted.

Target test evidence is in `tests/test_campaign_quest_service.gd`, `_test_vessel_seeker_companion_completion_reactivity` (around lines 1326–1418). It checks the actual relationship/affinity deltas, records all party witnesses, confirms Wren is a witness but is not incorrectly given a completion reward, and proves a repeated application is ignored.

### Important limits of that target port

- The completion reward table is specifically for the Vessel-Seeker hunt. It is not the source's 20-quest/80-outcome behavioural rollout.
- The target counsel content has three hunt stages, not the source's general public/whisper/defer reaction system.
- The target test exercises completion rewards and idempotency. It does not test `counsel_lines`, `menu_dialogue` or `line_dialogue`, their actor/panel route, or all six companions' three-stage text.
- The source's player-choice history, expertise-aware dialogue option shaping, privacy/hearing calculation, overhearing, deferred conversation queue and private response loop were not found in the reviewed target services.
- The target's `CampCompanionDialogueService` is a separate pair-conversation feature. Pair exchange coverage is not proof of outcome-triggered cross-companion reactions or three-person/party-wide decision review.
- The target's Queen dialogue content has baseline Queen conversations and the evidence/tunnel interactions described in the Seraphine audit, but no equivalent of the source's `decisionOutcome` decoration and Queen-policy reaction routing was found.

### Runtime wiring remains to be proven

The focused target test directly invokes the completion reactivity method. The content class exposes counsel menu/line builders, but the reviewed target tree did not establish a production caller or an end-to-end UI route for those counsel builders. Treat the content and tested reward method as present; treat in-world presentation wiring and all-stage dialogue regression coverage as unverified until traced/tested.

## 4. Source test coverage and target test gap

The pinned source tests:
- `tests-unit/party-conversation-dynamics.test.js`: 16 tests covering tag deduplication and accumulation, contradictory evidence, voice variants, expertise, companion channel differences, privacy/deferred queue/expiry, queue merging, private response evidence, old-save defaults, Queen policy reactions, Queen-decides tagging, private follow-up injection and dialogue-hearing/overhearing.
- `tests-unit/party-conversation-rollout.test.js`: 9 tests covering registry breadth, save backfill without replayed reactions, one-time quest completion processing, delegated decisions versus effective policy, cross-companion response to delegated outcomes, major quest behavioural evidence, safe unmapped outcomes, opt-in ordinary dialogue and shared expertise/voice helpers.

Target:
- `tests/test_campaign_quest_service.gd` has a focused hunt completion-reaction test, including real relationship/affinity deltas and idempotency.
- No target test for a general party-conversation dynamics service or 20-quest/80-outcome rollout was found.
- No target test for the hunt `counsel_lines` / `menu_dialogue` / `line_dialogue` API or its in-world presentation route was found in the reviewed tree.

The target test is a useful foundation. It should not be described as parity for the source suites.

## 5. Port plan and acceptance criteria

Port this as shared campaign-domain services, not a scene-specific HUD or a second dialogue UI framework.

1. **Player behaviour state:** add a save/load-persistent, bounded, deduplicated observation/tag model with stable source/choice/context IDs and witnessed-party metadata.
2. **Option shaping:** add an opt-in dialogue helper that keeps baseline options, adds only eligible authored variants, and checks class/skill/race requirements against the whole party.
3. **Party expertise:** use authoritative target character progression/skills; test that a companion can satisfy a check when the player cannot.
4. **Reaction routing:** provide public, whisper and deferred channels with companion-specific tendencies, sensitivity/urgency rules and available-text fallbacks.
5. **Hearing/privacy:** integrate with a single world dialogue-hearing model; account for distance and line of sight and report overhearing where appropriate.
6. **Deferred conversations:** persist/merge pending issues, urgency, privacy threshold, expiry and response state; inject private options into the companion's existing dialogue route without replacing its normal topics.
7. **Campaign outcome registry:** port all 20 quest IDs and 80 outcome mappings; handle delegated decisions separately from effective resolutions and backfill old saves without replaying old reactions.
8. **Cross-companion content:** port all ten outcome-specific reactions and their delivery channel/context, while respecting who is actually in the party.
9. **Queen integration:** connect the three-chapter governance decisions to behavioural tags and the six authored Queen-policy reaction outcomes, in addition to the policy approval effects tracked in the Seraphine audit.
10. **Runtime ownership:** keep content in data/content modules, state/effects in campaign-domain services, and presentation in the existing dialogue UI. Avoid global presenter monkey-patching and location-owned quest logic.
11. **Regression coverage:** port/adapt the source's 16 dynamics and 9 rollout behaviours; add target table-driven tests for all 80 outcomes, all ten cross-reaction routes, save/load, dedupe, party membership, delegated/effective resolutions, privacy, overhearing, queue merge/expiry and Queen outcomes.
12. **Hunt counsel:** add tests for every companion/stage line, all content gates and the actual in-world menu/line route before marking the existing target counsel surface fully integrated.

## Conclusion

Silverhart has a tested, once-only Vessel-Seeker completion reward implementation and authored six-companion counsel content for three stages. That is a useful vertical slice. It does **not** close the broader Hex-crpg party conversation port: the 20-quest/80-outcome behaviour rollout, ten cross-companion reactions, player-behaviour memory, expertise-based options, public/whisper/deferred delivery and privacy-aware private follow-ups remain missing or unverified. Keep this as a separate high-priority shared-system port, with the hunt reactivity as an existing slice to build on rather than rewrite.
