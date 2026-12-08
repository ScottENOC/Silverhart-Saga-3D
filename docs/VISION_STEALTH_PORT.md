# Vision, line of sight and stealth port

## Integrated foundation (this branch)

- `VisionRules` provides a reusable hex LOS query, range calculation, source-backed skill modifiers, a nightfall-only distant-light cue, and a separate stealth-detection probability query.
- Tests cover base and modified vision range, low-light exemptions, perception/stealth bonuses, clear LOS, explicit blockers, ridge occlusion, and range boundaries.
- The LOS API is deliberately a spatial query. It does **not** decide whether a hidden target is detected, what an NPC remembers, or what an AI should do.

## Explicitly not integrated yet

The original feature branch also contains a Hollowmere fog renderer and profiling instrumentation. Those pieces are not included in this foundation merge: they are tightly coupled to `HollowTankard`, have not passed their dedicated fog test, and do not persist exploration through campaign save/load. They need a separate architecture/integration pass.

The stealth probability helper reproduces the source game's distance, perception, carried-light and low-light modifiers. It is deliberately not an integrated detection loop: callers must first pass the ordinary vision/LOS gate, compute the target's current stealth score, roll the chance, and store the spotted result in that observer's own knowledge state. The distant-light helper likewise returns only a vague cue; it does not identify an actor or reveal an exact position.\n\nThe following gameplay remains future work, not completed functionality:

- Applying stealth-detection probability to visible concealed targets, including a persistent per-observer spotted-state contract.
- Light-source propagation into the scene, renderer integration, and the source's detailed low-light model.
- Hearing, movement/casting noise, and suspicion accumulation.
- Per-character knowledge and memory, including last-known positions and timestamps.
- Enemy investigation, search, pursuit, loss of contact, and shared sightings.
- Player exploration/fog persistence.
- Reuse of the same visibility/perception contracts by ranged attacks and AI target selection.
- Doors, buildings, and dynamic obstruction state in LOS.

## Architecture constraints for the next phase

Keep these concepts distinct:

1. **Spatial visibility** — can observer A geometrically see hex/target B, given range, terrain, elevation, doors and lighting?
2. **Character knowledge** — what has this particular character observed or heard, when, and with what confidence? This includes stale last-known positions.
3. **Detection** — has an observer actually detected a concealed target? Geometric visibility alone must not reveal every hidden actor.
4. **Presentation** — what the player is currently shown, what has been explored, and what is hidden by fog. This must not become the source of truth for AI knowledge.
5. **AI policy** — what to do with current observations and uncertain memories: investigate, search, pursue, guard, or abandon.

Combat targeting, exploration, stealth, and AI should consume shared query/contracts rather than maintain separate line-of-sight implementations. Do not let an AI read the player's visibility map or current hidden actor position directly.

## Source behaviour to preserve

The original `Hex-crpg` behaviour includes vision modifiers, hex-ray LOS, terrain/elevation obstruction, stealth scoring, lighting, hearing, remembered opponents, shared sightings, and movement/casting effects on stealth. Port those behaviours deliberately, documenting any 3D design deviations rather than silently simplifying them.

## Distant-light observation rule (implemented, integration pending)

- `VisionRules.can_notice_distant_light` allows a vague light cue beyond normal vision only at nightfall and only for a source that emits light.
- The caller supplies the maximum light-notice range; this rule does not invent a universal radius or scan the map itself.
- The helper returns only a boolean and accepts no actor reference, so it cannot identify the source or expose an exact target position.
- This is a simulation rule foundation. World light-source discovery, occlusion, rendering, and AI response still need integration.

## Known limitations of the current query

- Missing intermediate map cells conservatively block LOS; callers must load the relevant spatial area.
- The initial low-light implementation uses the source's 0.2 range factor and racial exemptions but does not calculate dynamic light fields.
- Blocker height and terrain opacity are currently cell metadata; integration with actual door/building state remains to be designed.
- The current helper skill IDs/ranks are source-backed but are not yet wired to the complete skill progression/effect architecture.


## Appearance, camouflage, equipment and noise — design requirement

The full stealth implementation is intentionally deferred until clothing, equipment and item data are mature enough to provide real inputs. Detection must not be based only on a generic stealth skill or a fixed character modifier.

- Visual detection should consider the actual visible character: silhouette, exposed/clothed regions, colour/material appearance and distinctive features.
- Camouflage should compare those visible properties with the current surroundings, including terrain, vegetation, architecture and lighting.
- Carried equipment should affect visibility where it changes silhouette, reflects light or presents a distinctive outline.
- Hearing should consider movement and action noise, surface, speed, armour and carried equipment, and should work independently of LOS.
- Each observer must retain its own knowledge, suspicion and last-known position; detection must not become a global reveal.

Do not invent a temporary clothing or item schema to satisfy the Thieves' Guild missions. The dependency and the temporary quest-completion plan are tracked in [Thieves' Guild campaign port](THIEVES_GUILD_CAMPAIGN_PORT.md). The first pass may register the source quest chain and temporarily auto-complete only the stealth-dependent quests, with an explicit `stealth_placeholder:<quest_id>` marker. Replace those placeholders when the full inputs and observer/AI loop are available.
