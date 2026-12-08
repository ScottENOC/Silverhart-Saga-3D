# Thieves' Guild campaign port and stealth placeholders

## Scope decision

The Thieves' Guild quest chain is being ported in campaign order, but the two source quests that require stealth missions must not pretend that the stealth system is implemented.

The first pass may register the quest, preserve its prerequisites, dialogue, completion state and source rewards, then resolve the stealth objective through an explicitly named **temporary auto-success placeholder**. The placeholder exists only to let the rest of the authored quest chain be played and tested. It is not the intended gameplay and must be easy to find and remove when the real stealth mission is ready.

## Source-authored chain

Source: `Hex-crpg/campaign2Dialogue.js`, `thieves_guildmaster`, `thieves_guild_debtor` and `thieves_guild_informant`.

1. **Initiation** (`guild_initiation`) — Corvin Ashe asks the player to steal Perrin Vance's strongbox at the general goods store without being seen, then return to him. Source reward: +25 Thieves' Guild standing and +20 standing knowledge. **Temporary placeholder:** accepting completes the quest immediately and applies the source success reward. No guard detection, evidence, stealth roll or physical strongbox is simulated.
2. **A Favor for the Guild** (`guild_favor`) — after Initiation, collect Marsh Dobbins's debt in the Warrens. The source allows the player to demand payment, let Marsh off (losing Guild standing), or kill him and take the coin. The normal payment path gives +20 gold and +10 Guild standing; the lethal path is resolved by the source's actor-death/loot flow.
3. **Blood Price** (`guild_blood_price`) — after the debt is settled, kill Silas Crane, the Crown's informant. Source success gives +40 gold, +20 Guild standing, -15 Silverhart Kingdom standing and 150 XP.
4. **The Big Score** (`guild_big_score`) — after the first three quests, and only at 50+ Guild standing, steal Chancellor Merric Vane's strongbox in the council chamber without being seen. Source success gives +100 gold, +30 Guild standing and 400 XP. This also requires the stealth placeholder until the real system exists.

## Optional side job — The Sunken Cache

Source: `Hex-crpg/campaign2Dialogue.js`, `thieves_guild_fence` (offered independently of Corvin's four-rung chain).

Tessa Nightshade, the capital fence, and Del Ashworth, an outlying fence, offer the job once Thieves' Guild standing reaches 20. Rook Talvane's rival smugglers are squatting in sea-caves west of Silverhart. The source allows either sneaking past Rook or fighting through the hideout. Recovering the cache gives +60 gold, +150 XP and +20 Thieves' Guild standing.

**Temporary placeholder:** accepting the job records `stealth_placeholder_auto_success`, sets `stealth_placeholder:guild_sunken_cache`, completes the quest and applies those source rewards. It does not spawn Rook or his crew, build the sea-cave floors, run stealth detection or combat, or create the physical `guild_cache_prize` evidence item. The cave and its encounter remain world-integration work; the placeholder is not a playable stealth/combat mission.

## Placeholder rules

- Keep the source quest IDs and prerequisite order; do not invent a parallel quest chain.
- Mark placeholder completions in quest decisions/world flags with a stable, searchable key such as `stealth_placeholder:<quest_id>`.
- Expose the temporary status clearly in developer-facing status text and tests. Do not silently describe the objective as physically completed.
- Do not apply failure penalties, guard suspicion, stolen-item evidence, or detection outcomes: none of those systems is being simulated by auto-success.
- When real stealth missions are integrated, replace the placeholder resolution at the content-module boundary. Preserve quest IDs, prerequisites, accepted/completed states and source-authored rewards so saves and dialogue do not need a second migration.
- Do not auto-complete the non-stealth quests. Their actual social, actor-death and reputation consequences must be implemented against existing campaign systems.

## Stealth system dependency — deliberately deferred

The existing vision foundation is geometric LOS plus a separate probability helper. It is not a complete stealth simulation. The future system must derive stealth/detection from the character and situation, not from a fixed actor-level score alone:

- **Appearance and silhouette:** what the observer can actually see about the character, including exposed body/clothing coverage and visually distinctive features.
- **Camouflage:** contrast between the character's visible colours/materials and the surrounding terrain, vegetation, architecture and lighting.
- **Equipment visibility:** carried weapons, shields, armour and other objects that change outline, reflect light or otherwise make the character conspicuous.
- **Noise:** movement speed, movement surface, actions, armour and carried equipment; noise should create hearing/suspicion observations even without line of sight.
- **Observer knowledge:** each observer maintains its own sightings, uncertainty and last-known position. A successful detection is not a global reveal.
- **AI response:** investigate, search, pursue, share sightings where justified, and eventually lose contact.
- **Shared contracts:** combat targeting, AI perception, stealth and player presentation consume common visibility/knowledge rules; the UI is not the source of truth.

Clothing, armour and item definitions are not yet sufficiently implemented to provide trustworthy appearance, material, equipment and noise inputs. Therefore the full system is deferred until those data foundations exist. Do not build a temporary clothing/item schema just to make these two quests work.

## Completion criteria for removing the placeholder

- Character appearance and clothing/equipment expose stable, data-driven visibility and noise properties.
- Terrain/surface/lighting provide the environmental camouflage and sound context.
- LOS, visual detection and hearing feed observer-specific knowledge.
- Suspicion, investigation, pursuit and loss of contact work in a continuous world.
- Stealth mission success/failure can deliver the original quest evidence/rewards and consequences.
- Tests cover visual concealment, camouflage, equipment visibility/noise, hearing without LOS, per-observer memory, and both clean and detected outcomes.

## Current implementation slice

- The central quest registry defines all four source quest IDs and their prerequisite order.
- Corvin, Marsh Dobbins and Silas Crane are routed by their stable actor IDs through the shared campaign dialogue service.
- **Initiation** is explicitly auto-completed as a temporary stealth placeholder, with the source +25 Guild standing / +20 knowledge reward.
- **A Favor for the Guild** now follows the source progression: Corvin offers it after Initiation; Marsh can be pressed for payment (+20 gold, +10 Guild standing / +15 knowledge), or forgiven (-5 standing / +10 knowledge) without completing the quest. Killing Marsh satisfies the objective through the ordinary character lifecycle; returning to Corvin completes it and awards +15 gold / +5 Guild standing / +15 knowledge.
- **Blood Price** is offered after the debt is resolved. Silas's actual death updates the quest objective through `WorldSimulation`'s character lifecycle signal; Corvin's turn-in completes the quest and awards +40 gold, +150 XP, +20 Guild standing / +20 knowledge, and -15 Silverhart Kingdom standing / +15 knowledge.
- **The Big Score** is offered only after the first three quests and at 50+ Guild standing. Accepting it currently uses the same explicit stealth placeholder, records `resolution=stealth_placeholder_auto_success`, sets `stealth_placeholder:guild_big_score`, and applies +100 gold, +400 XP, +30 Guild standing / +25 knowledge.
- The two stealth missions remain clearly marked placeholders. No detection, evidence, guard suspicion, physical strongboxes or stealth rolls are simulated. The non-stealth debt and kill objectives are resolved against existing campaign journal and character lifecycle state.
