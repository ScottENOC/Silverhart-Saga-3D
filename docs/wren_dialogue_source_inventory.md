# Wren Talbot — Hex-crpg dialogue source inventory

**Audit date:** 2026-12-04  
**Source:** `ScottENOC/Hex-crpg` `main` at `4de96f16889d43cae91e03832c8eb1c1b4b00e42`  
**Target comparison:** `ScottENOC/Silverhart-Saga-3D` `dev` at `786b352229129931e0d53e27b3db6d2eb7f4fff1`  
**Purpose:** inventory Wren-authored dialogue and identify what should be ported independently of quest/NPC work happening in parallel. This is a source inventory and static target comparison, not a claim of full dialogue parity or runtime validation.

## Summary

Wren's dialogue is distributed across the main companion talk tree, relationship/romance systems, repeatable conversation pools, contextual banter, character-development hooks, and her personal quest modules. It is not all in `campaign2Dialogue.js`.

The main findings:

- The source has a **Disguise Self conversation** gated on a female protagonist knowing the spell. Its checked-in wording is shorter and less explicit than the emotional explanation described by the game's author; see the fidelity note below.
- There is a separate, more substantial **love-versus-attraction conflict conversation** with explicit branches and relationship consequences.
- Wren has substantial **repeatable dialogue**: relationship moments, road/home/personality topics, camp moments, and pair banter with every other core companion.
- Several foundations are already present in Silverhart: Wren's relationship-moment pools, her character-arc choices, and major-quest reactivity. The Disguise Self conversation, the dedicated romance-conflict conversation, and the broader Wren conversation-memory topic pool were not found in the inspected target dialogue services.
- Her Parents / Price of Silence / Crown's Quiet Hand conversations are quest-linked and overlap the parallel quest-port stream. They are inventoried here so they are not lost, but should not be duplicated in a separate dialogue-only port.

## 1. Main companion talk tree

Source: [`campaign2Dialogue.js`](https://github.com/ScottENOC/Hex-crpg/blob/4de96f16889d43cae91e03832c8eb1c1b4b00e42/campaign2Dialogue.js#L3220-L3291)

The `companion_wren_talbot` talk tree has:

- A root prompt: “What's on your mind?”
- **How are you holding up?** Three attitude-dependent responses (high, middling, low).
- **Tell me about your parents.** A short background disclosure about Mara and Galen travelling north to Millbrook and then ceasing to write.
- **Elf-protagonist variant.** A teasing response about expecting elven sword instruction/proverbs.
- **Wizard-class variant.** Wren admits magic makes her uneasy but trusts the protagonist not to get them both killed.
- **Disguise Self topic.** Only added when the protagonist's `gender` is `female` and the protagonist has unlocked/learned `disguise_self`.
- A generic exit option.

The separate keyed intro line `wren_intro` is also in this file (near lines 30–34): Wren's first-party greeting is light, teasing and establishes her voice.

### Disguise Self sequence — important fidelity issue

The current source branch is a short, staged exchange:

1. Wren asks whether the protagonist would try the spell as a man, for her.
2. If the player agrees, the code attempts to cast Disguise Self on the protagonist and shows Wren's reaction.
3. The player can ask “And?”, leading to Wren saying she cares about the protagonist but has been forcing the feeling into the wrong question.
4. On a later talk, the non-zero stage path says the spell did not solve anything and she does not need the protagonist to remain disguised.

There are implementation weaknesses in this old source:
- The state is stored in a global `window.disguiseSelfWrenState`, not as a clearly campaign-scoped scene record.
- The “Why?” branch's follow-up action is a no-op; it does not progress the scene or cast the spell.
- Any non-zero stage takes the same later-resolution path, so stage 1 and stage 2 are not treated distinctly.
- The spell-cast result is not checked before the dialogue proceeds.

**Narrative fidelity:** the checked-in lines do not explicitly say that Wren is not attracted to women, that she has been trying to reconcile love with her attraction to men, or that she is attracted to the male presentation produced by the spell. They say she cares about the protagonist, that the spell did not solve anything, and that she was asking the wrong question. The more precise emotional explanation supplied by the author should be treated as the intended canon when rewriting/porting this scene; do not mistake the terse legacy implementation for the full intended story.

## 2. Dedicated Wren romance-conflict conversation

Source: [`companionRomance.js`](https://github.com/ScottENOC/Hex-crpg/blob/4de96f16889d43cae91e03832c8eb1c1b4b00e42/companionRomance.js#L227-L312)

This is distinct from the Disguise Self topic and is the more developed treatment of the incompatibility.

Eligibility in `wrenConflictState()`:
- Wren's affinity presentation is feminine.
- Friendship >= 60.
- Romantic bond >= 60.
- Relationship familiarity >= 45.
- Relationship trust >= 35.

The conflict conversation itself does **not** require attraction to be below a threshold. Its opening wording changes depending on whether attraction is above zero:
- If attraction is positive, Wren acknowledges some attraction and wanting closeness.
- If it is zero, she says the physical part is not there.
- In both cases, she distinguishes loving the protagonist from wanting the same physical relationship she has wanted with men.

Player branches:
1. Accept what Wren can honestly offer; commit to the relationship with a mutual-slow physical boundary.
2. Say the protagonist needs a partner who wants them in the same way. Depending on Wren's attachment security, this can end the romance or move into a strained exchange where Wren initially offers to try harder.
3. Leave the question unresolved for now.

The mismatch-ending branches explicitly preserve care and continued companionship while allowing sadness. The code also adds a “Can we talk about us?” option to Wren's ordinary talk root when the conflict is active.

A related distinction exists in `interpretRelationship()`: the `love_desire_conflict` presentation mode is selected for feminine presentation, friendship >= 60, romantic bond >= 60 and attraction <= 30. That presentation classification is narrower than the conversation's own active predicate.

## 3. Wren's character-arc conversations

Source: [`wrenCharacterArc.js`](https://github.com/ScottENOC/Hex-crpg/blob/4de96f16889d43cae91e03832c8eb1c1b4b00e42/wrenCharacterArc.js#L371-L490)

Two authored topics are added to the normal Wren talk menu:

### “Why do you always stay?” / “Why are you still here?”

- Appears once familiarity reaches 35.
- First presentation offers four player responses about perseverance, bounded loyalty, protecting one's own, or Wren being free to leave.
- Each response changes Wren's long-term character axes and, for some choices, relationship state.
- Later presentations use a short “I'm glad you're here” response rather than replaying the original choice set.
- The opening line is selected from Wren's trust, security, loyalty and mercy state.

### “What did finding your parents change for you?”

- Appears after the `wren_parents` quest is completed.
- Offers four responses about truth, second chances, not becoming cruel, or power as protection.
- The selected response changes Wren's character arc and/or relationship state.
- The conversation's opening line varies with her mercy, security and personal-loyalty state.

The module also observes one-time story events and dialogue choices to evolve Wren's personal loyalty, mercy and attachment security. Those state changes influence later dialogue; they are not themselves additional dialogue scenes.

## 4. Repeatable relationship and camp moments

Source: [`companionRelationshipMoments.js`](https://github.com/ScottENOC/Hex-crpg/blob/4de96f16889d43cae91e03832c8eb1c1b4b00e42/companionRelationshipMoments.js#L27-L90)

Wren has **39 authored lines** in the relationship-moment pools:

| Pool | Lines | Character of the material |
|---|---:|---|
| Early | 4 | Teasing, invitation to ask questions, companionable silence |
| Friend | 5 | Familiarity, shared stories, comfortable disagreement |
| Attracted | 4 | Flirtation and noticing the protagonist |
| Romantic | 5 | Closeness, love and learning not to turn attachment into fear |
| Committed | 5 | Secure commitment and choosing each other day by day |
| Strained | 3 | Caring while angry; honesty rather than empty reassurance |
| Camp friend | 3 | Food, camp-making and Hollowmere stories |
| Camp romantic | 3 | Quiet closeness after camp settles |
| Camp committed | 3 | Familiar routines and secure affection |
| Camp watch | 2 | Wren on watch, looking after the sleeping party |
| Camp cold | 2 | Sharing shelter/warmth in bad weather |

These are renewable pools, not one-time scenes. They are selected from relationship/affinity and camp context; they should remain distinct from authored cutscene candidates.

## 5. Conversation-memory topics and personal anecdotes

Source: [`wrenAldricEvergreenDialogue.js`](https://github.com/ScottENOC/Hex-crpg/blob/4de96f16889d43cae91e03832c8eb1c1b4b00e42/wrenAldricEvergreenDialogue.js#L34-L175)

Wren has nine registered topics:

1. **Crown aftermath** — milestone topic after `wren_crown_quiet_hand`; two uses, with variants based on the Crown quest resolution and Wren's security.
2. **Injury check** — reactive topic when a party member is badly hurt.
3. **Relationship check-in** — repeatable “How are we doing?” conversation, with friendship/romance/security variants.
4. **Hollowmere** — whether she misses home; gated by Hollowmere/goblin story state.
5. **Road smalltalk** — repeatable comments about travel, weather, inns, food and waking somewhere new.
6. **Aldric** — her opinion of Aldric, with variants after his Broken Vigil story.
7. **Mirabel and magic** — how Wren's view of Mirabel and magic has evolved.
8. **Old stories about Wren** — finite personal anecdotes, including childhood pranks, the Tankard roof, practising heroic speeches, and her parents teaching her cards.
9. **Lich tension** — reactive comments if the protagonist becomes a lich.

These are offered through the conversation-memory hub, with per-topic cooldowns and use limits. They are not all one-time; the Crown aftermath and personal anecdotes have finite use counts, while road/home/relationship topics can recur after cooldowns.

## 6. Contextual party banter and Wren's opinions

Source: [`companionContextualBanter.js`](https://github.com/ScottENOC/Hex-crpg/blob/4de96f16889d43cae91e03832c8eb1c1b4b00e42/companionContextualBanter.js#L37-L171)

Wren has authored pair-banter exchanges with all five other core companions:
- Aldric
- Mirabel
- Fenn
- Reyna
- Brother Alden

There are three short exchanges for each pair (15 exchanges total). Wren also has a short opinion line about each of the five companions.

Wren has contextual lines for:
- A hard fight.
- The protagonist being badly hurt.
- Another companion being badly hurt.
- A camp ambush.
- First sharing a tent.
- Returning home.
- First shared watch.
- Rainy camp.
- Relationship strain.
- Reconciliation.

These are event/context-driven, rather than ordinary click-to-talk topics.

## 7. Wren's personality conversations

Source: [`companionPersonalityConversations.js`](https://github.com/ScottENOC/Hex-crpg/blob/4de96f16889d43cae91e03832c8eb1c1b4b00e42/companionPersonalityConversations.js#L10-L45)

Two topics are registered for Wren, each with three authored variants:
- What makes Wren decide somebody deserves another chance? (mercy, accountability and the difference between remorse and escaping consequences)
- What does loyalty mean to Wren? (freely chosen loyalty, promises, independence and the right to disagree)

These conversations teach the player how Wren thinks without exposing relationship scores or marking a particular answer as mechanically correct.

## 8. Major-quest reactivity

Source: [`companionMajorQuestReactivity.js`](https://github.com/ScottENOC/Hex-crpg/blob/4de96f16889d43cae91e03832c8eb1c1b4b00e42/companionMajorQuestReactivity.js#L97-L120)

Wren has distinct counsel at three stages of the Vessel-Seeker / lich storyline:
- **Hunt:** her line varies with her loyalty and mercy axes.
- **Lich:** a short, direct tactical response.
- **Parley:** her response varies with attachment security, explicitly warning that her staying must not be treated as permission.

This is major-story reactivity, not a Wren personal quest chapter.

## 9. Quest-linked dialogue — coordinate with the quest-port stream

These source modules contain substantial Wren dialogue, but their triggers, NPC interactions and outcomes belong with the corresponding quest port. They are listed here to make sure Wren's dialogue is not overlooked; do not create duplicate dialogue implementations while the parallel quest stream is handling them.

- [`wrenParentsInvestigation.js`](https://github.com/ScottENOC/Hex-crpg/blob/4de96f16889d43cae91e03832c8eb1c1b4b00e42/wrenParentsInvestigation.js) — the Millbrook investigation, Wren's disclosure and promise to search, evidence review, resolution with Wren, and the post-resolution reflection hook.
- [`wrenPriceOfSilence.js`](https://github.com/ScottENOC/Hex-crpg/blob/4de96f16889d43cae91e03832c8eb1c1b4b00e42/wrenPriceOfSilence.js) — Reddale investigation dialogue, Wren's evolving response to the evidence, and relationship/romance follow-up.
- [`wrenCrownQuietHand.js`](https://github.com/ScottENOC/Hex-crpg/blob/4de96f16889d43cae91e03832c8eb1c1b4b00e42/wrenCrownQuietHand.js) — Silverhart Crown archive, Queen's authorisation, Elspeth Vane confrontation, and the final justice decision.
- `campaign2Dialogue.js` also contains the Wren lich-transformation fallout: Wren remains with the protagonist when the other companions leave and becomes a vampire. This is a one-time major story event, not a talk-menu topic.

## 10. Generic ambient sources checked

The source also has generic pools in:
- `ambientChatterExpansion.js`
- `ambientChatterPersonality.js`
- `ambientChatterRelationships.js`

These files do not contain a Wren-named authored pool in the inspected source snapshot. They are still part of the broader ambient-dialogue system, but I have not attributed their generic lines to Wren without tracing the runtime selector and proving she can receive each pool. `otherCompanionEvergreenDialogue.js` also contains authored comments by other companions about Wren (notably Mirabel and Reyna); these are companion-to-player topics about Wren rather than Wren speaking.

## 11. Silverhart target comparison

Inspected target files on `dev`:

| Source content | Target evidence | Initial assessment |
|---|---|---|
| Relationship/camp moments | `scripts/simulation/companion_relationship_moment_content.gd` contains Wren's early, friend, attracted, romantic, committed, strained and camp pools | **Ported in content**; still needs runtime/selection parity verification |
| “Why do you stay?” and parents reflection | `scripts/simulation/wren_character_arc_state.gd` plus `scripts/simulation/companion_campaign_dialogue_service.gd` | **Ported in content/service** |
| Major-quest reactivity | `scripts/simulation/companion_major_quest_reactivity_content.gd` includes Wren's hunt, lich and parley lines | **Ported in content/service** |
| Camp pair conversation | `scripts/simulation/camp_companion_dialogue_service.gd` includes Wren/Aldric exchanges | **Partial**; not evidence that all five source pairings and contextual triggers are mapped |
| Main Wren talk menu and Disguise Self branch | Existing target Wren campaign dialogue service does not contain the source talk tree or spell-specific scene; the source call-site ledger still has the Disguise Self Wren line unreconciled | **Not found / missing** |
| Wren love-versus-attraction conflict | No equivalent Wren-specific conflict conversation found in the inspected target dialogue services | **Not found / missing** |
| Nine conversation-memory topics | No equivalent Wren conversation-memory topic registry found in the inspected target services | **Not found / missing** |
| Wren personality conversations | No equivalent Wren mercy/loyalty topic pair found in the inspected target services | **Not found / missing** |
| Quest-linked dialogue | Wren quest chain foundations and related target services exist; exact branch-by-branch text and effect parity remains in the broader quest audit | **Coordinate with quest stream** |

The target already has a useful shared architecture. The missing work should extend the existing `CompanionCampaignDialogueService`, relationship state and presentation pipeline; it should not introduce a second dialogue framework.

## 12. Recommended Wren dialogue port order

Keep the quest-port stream separate and avoid overlapping its quest files.

1. **Port the ordinary Wren talk menu** (holding up, parents background, elf/wizard variants) into the existing campaign dialogue service.
2. **Port the Disguise Self scene**, but rewrite it to the author's fuller intended emotional arc and implement a campaign-persistent, idempotent scene state. Preserve the spell gate and make casting success/failure explicit.
3. **Port the dedicated love-versus-attraction conflict conversation** with the source thresholds and all three player outcomes. Keep love, romantic bond, attraction and physical boundaries distinct.
4. **Port the Wren conversation-memory topics** (nine topics) into the existing conversation/companion dialogue service, with cooldown/use state persisted in campaign state.
5. **Port Wren's personality conversations** (mercy/accountability and loyalty/independence).
6. **Reconcile pair banter and contextual reactions**, mapping all five companion pairings and the ten context triggers, while reusing existing camp and major-quest systems.
7. Validate each entry's eligibility, choices, state consequences, one-time/cooldown behaviour, save/load persistence and presentation before marking it complete.

The Disguise Self and romance-conflict scenes are the strongest early cutscene candidates: both are protagonist/Wren emotional scenes with clear beats and branching outcomes. Their gameplay triggers and consequences should remain separate from their eventual animated presentation.
