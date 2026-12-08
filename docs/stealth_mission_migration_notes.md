# Stealth mission migration notes

## Current boundary

The Hex-crpg stealth missions share one reusable mission shape: start a mission with a named guard and evidence key, check that guard's line of sight while the mission is active, fail on detection with a faction-standing penalty, and complete when the matching evidence object is searched.

Silverhart Saga 3D does **not** yet have the full stealth model needed to reproduce that behaviour faithfully. In particular, detection must account for the character's visible appearance and camouflage as well as noise and carried equipment. The character clothing/equipment/item pipeline is still being built, and the source sea-cave encounter also depends on a multi-floor location and physical actors.

Until those systems exist, the affected content modules may use an explicitly labelled auto-success placeholder. A placeholder must:

- Record `stealth_placeholder_auto_success` as the quest resolution and set a persistent `stealth_placeholder:<quest_id>` world flag.
- Award only the source-defined completion rewards and reputation changes.
- State clearly in its status message that no detection roll, stealth traversal, combat, or evidence pickup was simulated.
- Never create a fabricated evidence item, invent a detection outcome, or apply a failure penalty for an encounter that did not run.
- Keep the source mission's location, guard, evidence and failure requirements documented as pending world integration.

## The Sunken Cache

The source offers this optional side job from the Thieves' Guild fence once the player's guild standing reaches 20. Rook Talvane leads a rival smuggler crew in sea-caves west of Silverhart. The source allows either stealth past Rook or a direct fight, then rewards recovery of the cache with 60 gold, 150 XP and +20 Thieves' Guild standing.

The offer is exposed through the named capital fence Tessa Nightshade and the outlying fence Del Ashworth at the source 20-standing gate. Tessa owns the capital member-stock tier; Del retains the ordinary branch-fence stock. The current port records and completes the quest through an explicit placeholder after the fence accepts the job. It grants those source rewards, but does not spawn Rook, create the sea-cave floors, run stealth detection or combat, or add a physical `guild_cache_prize` evidence item. Those are deliberate omissions, not completed gameplay.

## Existing guild placeholders

`guild_initiation` and `guild_big_score` also remain explicitly marked stealth placeholders. The future shared stealth system should replace these content-boundary placeholders together, rather than introducing a separate bespoke detection implementation for each quest.
