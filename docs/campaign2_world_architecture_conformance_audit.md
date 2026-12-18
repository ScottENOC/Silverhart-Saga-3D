# Campaign 2 World Architecture Conformance Audit

**Audit date:** 2026-12-17  
**Baseline:** `dev` at `d45130027831e4e9f29de3799f4d25649887d8d0`  
**Implementation branch:** `feat/unified-world-population-and-housing-20261217`  
**Architecture authority:** [ADR 0001 — Continuous world, modular authored data, streamed presentation](adr/0001-continuous-world-and-streamed-presentation.md)

## Executive finding

The continuous-world architecture is documented and several core systems are implemented, but the running game is not yet conformant end-to-end.

This branch makes a substantial first vertical slice of the world-population migration:

- `WorldRoot` registers 93 authored logical character states before location presentation or chunk loading.
- Hollowmere now enters the same population registry as other settlements. Its Ara `model_id` is translated to the stable `game_id`; model IDs no longer become CharacterState IDs.
- Settlement and multi-storey character presenters require existing world states. The Hollowmere actor spawner reuses an existing state instead of resetting its position, inventory or time points.
- Hollowmere's Oskar/Bram starting-cell collision is corrected in authored placement data.
- `HollowTankard` no longer creates a second `Campaign2WorldCellLoader` or terrain-data object, loads a fixed radius around (0,0), or creates a second regional runtime host.
- `Campaign2CampaignTerrainStream` reuses the terrain provider and cell loader owned by `WorldSimulation` and passes the full settlement catalogue to the generic builder.

Important work remains. HollowTankard still creates the opening cast's 3D actors itself, the full Hollowmere settlement presenter is not chunked, conditional quest actors and authored creatures are not all in the global population registry, and the residence register is still data-only. This branch does not claim to complete the migration or retire HollowTankard.

## First world-population implementation

`Campaign2WorldCharacterRegistry` is a `WorldRoot`-owned startup service. It combines:

- canonical settlement placements, including Hollowmere;
- multi-storey floor actor placements;
- campaign-owned interior placements.

The previous 94 placement rows and 83 raw IDs are joined by 13 Hollowmere opening-cast placements. The resulting expected population is 93 canonical CharacterState records after the three existing identity aliases are applied. The focused regression asserts the 93 records exist while the world-cell loader has loaded zero chunks.

Hollowmere's adapter reads `hollowmere_npcs.json` and translates each Ara model ID to its stable `game_id`. The character-definition registry loads those profiles while retaining `model_id` as presentation metadata. The player marker is not registered as an NPC. Deferred companions remain unplaced until their actual recruitment locations are authored.

The registry creates missing states in one validated batch before `Campaign2LocationLoader` loads Hollowmere. Existing saved states and their current positions are preserved; authored start positions do not overwrite characters who have moved. The one narrow migration moves Old Mac only when his saved position is exactly the obsolete Hollowmere spawn (12,58), to his canonical Farmstead position (1,194).

`Campaign2SettlementBuilder` and `Campaign2MultiStoryLocationRuntime` are presentation-only for named actors: they require an existing world state and cannot make chunk/floor loading the condition of existence. `CampaignCharacterSpawner` also reuses an existing state rather than replacing it. This prevents the location's opening actor setup from creating a second logical Wren, Garrick or other registered NPC.

The registry does not yet include all conditional quest actors or authored creatures. It also cannot create the 22 Millbrook/Emberlode residents who have profiles but no world placements, or the three Silverhart residents whose current definitions and placements are still missing. Those gaps remain explicit; no profiles, locations or homes are invented.

## Conformance matrix

| Domain | Intended authority | Current implementation | Status |
|---|---|---|---|
| World geography and coordinates | One world-coordinate system; world/region data | `Campaign2WorldTerrainData`, canonical settlement registry and regional terrain providers | **Mostly conformant** |
| Settlement authoring | Data definitions consumed by shared factories/presenters | Canonical settlement definitions and `Campaign2SettlementBuilder`; Hollowmere still has a full-location presenter | **Partial** |
| Character identity/definitions | One canonical character-definition catalogue | `Campaign2CharacterDefinitionRegistry`; Hollowmere `game_id`/model crosswalk now merged, but legacy fallback catalogue remains | **Migration incomplete** |
| World character population | Persistent world-owned character records independent of loaded chunks | `Campaign2WorldCharacterRegistry` registers 93 settlement/multi-storey/campaign placements before location loading | **Partial** |
| World placements | One validated world placement authority, with explicit alternate contexts | Shared registry includes Hollowmere and resolves three source conflicts by explicit priority | **Partial** |
| 3D chunk streaming | Load nearby presentation; retire distant presentation without changing simulation | `Campaign2CampaignTerrainStream` uses the shared world stream and one simulation-owned cell loader; Hollowmere settlement presentation is still location-wide | **Partial** |
| Logical world-cell materialisation | Load cells on demand; preserve runtime changes independently of presentation | One `WorldSimulation.world_cell_loader` and terrain provider; no unload/eviction path | **Needs an explicit memory/persistence policy** |
| Character save/persistence | Persistent state survives presentation destruction/recreation | `WorldSimulation.characters` owns registered states and snapshots persist them; authored population is not yet complete | **Partial** |
| NPC residence/households | Authored home assignments and household state independent of scene loading | Evidence-backed residence register; no generic world residence/schedule runtime yet | **Not conformant** |
| Location composition | Thin location data/adapters; shared services own lifecycle | Shared composition path exists, but `hollow_tankard.gd` remains a 4,304-line location/world controller | **Not conformant** |

## Character identity and placement findings

### Canonical identity

`Campaign2CharacterDefinitionRegistry` remains a definition lookup, not the live population of the world. Its preferred catalogue path, `data/characters/campaign2_characters.json`, is still absent; it falls back to legacy settlement layouts and merges supplemental profiles.

Hollowmere's `placements.gd` continues to use Ara model IDs as presentation keys. The settlement adapter now resolves those keys through `hollowmere_npcs.json` and emits the stable `game_id` as `character_id`. The model ID remains a separate presentation attribute. This is an adapter boundary, not a second world-population system.

The original actor-placement sources contain 94 rows and 83 raw IDs. The 13 placed Hollowmere opening characters add 13 rows; after the existing three aliases, the global registry expects 93 canonical identities. Eleven IDs occur in both settlement and multi-storey sources. These are identity overlaps, not additional people:

- Queen Seraphine Corrin
- Chancellor Merric Vane
- Court Wizard Thessaly
- Royal Guards Denna, Corwin, Ashe, Petra, Osric and Isolde
- Tessa Nightshade
- Corvin Ashe

Three identities have different positions between settlement and campaign-owned placement sources:

| Canonical character | Settlement placement | Campaign-owned placement |
|---|---:|---:|
| Guildmaster Petra Voss | (146,35) | (145,33) |
| Baron Corwin Aldervale | (146,15) | (145,13) |
| High Cleric Adelram | (14,-450) | (14,-452) |

These are not safe to merge by whichever source loads first. Campaign-owned records describe interior contexts, so the population model still needs an explicit primary/current location and a defined transition into the interior context.

### Population versus presentation

The registry creates all 93 currently authored and placed named-character states before the opening location loads. It does not load chunks or create actors. Settlement and multi-storey presenters consume the states; existing save positions are preserved.

HollowTankard still creates the opening cast's 3D actors during location initialisation. This is a presentation-lifecycle violation even though those actors now reuse the registry's existing CharacterState. The next step is to have the shared settlement/chunk presenter own those actor nodes and dispose/recreate them as chunks load and unload. The local location controller must not remain the actor factory for the opening population.

Conditional quest actors and creatures still have other creation paths. They must be divided into persistent authored world actors and genuinely conditional encounter actors, then registered through the appropriate shared population/encounter service before their presentation is created. A chunk or floor load must never decide whether a persistent character exists.

### Old Mac and Farmstead

The duplicate Old Mac spawn from HollowTankard has been removed. The registry owns Old Mac at (1,194) and Reyna Fletcher at (6,198). The rescue destination, Reyna shelter/clue and farmstead dire-wolf coordinates have been translated into the Farmstead's canonical world frame while preserving their authored offsets.

The shelter/clue/wolf physical presentation is still created by HollowTankard. It must move to streamed world-feature and encounter ownership. The exact Old Mac save migration remains limited to the obsolete source position (12,58); other saved positions are not reset.

### Hollowmere starting-cell collision

Oskar Vinn and tavern patron Bram Fenwick were both authored at (3,-2). The collision is now resolved in `data/settlements/hollowmere/placements.gd`: Bram's start is (4,-2), and the registry regression checks that this is a walkable world cell. The Hollowmere opening actor wrapper now uses the registered state's saved position, or the authored player start; it does not search for a different starting hex. The general spawn-search helper remains for genuinely dynamic encounter placement and is not the authority for authored NPC starts.

### Companion placement completeness

- **Wren Talbot:** included in the Hollowmere population under stable ID `companion_wren_talbot`.
- **Reyna Fletcher:** canonical profile/placement exists at Old Mac's Farmstead; the registry creates her state before the Farmstead chunk is loaded.
- **Mirabel Quill:** canonical profile/placement exists at Reddale; the registry creates her state before the Reddale chunk is loaded.
- **Ser Aldric Thorne:** a Hollowmere companion profile exists, but he is marked `awaiting_recruitment_region` and has no authored world placement in the sources audited here. His recruitment location must be authored; do not invent one.
- **Dagna:** no current character definition or world placement was found in the audited sources. Her profile and placement must be authored before she can be registered or teleported to. Do not fabricate her attributes or location.

The Dev Mode controls should distinguish “not yet authored/placed” from “not currently loaded”. A placed-but-unloaded companion must still exist in the registry and be teleportable.

## Streaming findings

`WorldSimulation` owns one `Campaign2WorldCellLoader`, which owns the shared `Campaign2WorldTerrainData`. `Campaign2WorldCharacterRegistry` reads that provider before location loading. `Campaign2CampaignTerrainStream` reuses the same provider and loader; it no longer constructs another terrain-data instance or excludes Hollowmere from the settlement catalogue.

HollowTankard no longer constructs a second cell loader/terrain provider, calls `load_around(..., 4)`, or creates `Campaign2RegionalWorldRuntimeHost`. The active campaign terrain stream loads nearby chunks through the shared world stream. The generic settlement builder respects each settlement's presentation mode, so Hollowmere's `location_presenter` mode is not drawn a second time as chunked buildings.

This is an intermediate composition, not the final target. `WorldSettlementPresenter` still presents Hollowmere as a full location rather than a disposable per-chunk presentation. The opening cast's actors are still created by HollowTankard. Those must move into the same chunk lifecycle as other settlement actors before Hollowmere is fully conformant.

`Campaign2WorldCellLoader` materialises logical gameplay cells into `HexMapData` and currently has no unload path. Runtime terrain, doors, occupancy and other changes must not be lost when a presentation chunk unloads. Do not add logical-cell eviction until those mutations have a persistent owner and a tested reconstruction path.

## Housing and household findings

The residence register contains 29 evidence-backed residents:

- 15 have authored home assignments: eight Millbrook cottage residents across five homes, Petra Hollis in her original Millbrook house, three Silverhart residents and three Hollowmere residents.
- 14 remain `todo_build_home`: four Millbrook service/workplace residents and ten Emberlode residents.

The Millbrook map update preserves Petra's original house and adds five source-positioned cottages for the eight named residents. The three other legacy cottage sites are not added because the agreed target is five additional homes, not an eight-cottage restoration. The three Hollowmere resident IDs use stable `game_id` values and their existing authored home-building IDs.

The population registry now includes the three placed Hollowmere residents. The other 22 Millbrook/Emberlode resident records still have no world actor placements; the three Silverhart residents remain legacy-roster-only and need current runtime profiles and placements. The residence assignments are therefore world-design facts, not claims that every resident currently has a live actor or occupies their home.

The residence register is not yet consumed by a generic NPC residence service. `CampaignDwellingState.residents` belongs to the player-owned dwelling system; it is not a world-wide resident registry. `CampaignHouseholdWorldService` remains hard-coded around Halvard Greer and the Silverhart Manor. It must not become the global housing god object.

The next housing layer should be a shared residence/household service keyed by stable character and building IDs. It should read authored residence assignments, own NPC residence/schedule state, and integrate with the existing save owner. It must not infer family relationships, bed assignments or occupancy from names. Sleeping capacity must resolve to actual authored sleeping places and must not be inferred from house floor area alone.

## Settlement and location ownership

Hollowmere's authored geometry and placement data are split into domain modules and consumed through shared adapters and presenters. `data/world/locations/hollowmere.gd` still registers `hollow_tankard.gd` as its `interior_controller`.

HollowTankard remains approximately 4,304 lines and still owns far more than tavern interaction: opening-cast actor creation, Farmstead quest prop/creature presentation, household service setup, campaign dialogue/quest wiring and other location-level responsibilities. The duplicate world loader, fixed opening radius, duplicate regional runtime host and manual Old Mac spawn have been removed, but the controller itself is not retired.

The intended migration is not to rename this script or move its responsibilities into another settlement-specific monolith. Extract the remaining responsibilities into shared domain services and data-owned adapters, make `WorldRoot` the composition root, leave the tavern as a thin presentation/interaction component, and delete `hollow_tankard.gd` once no call sites depend on it.

## Required remediation sequence

1. **Complete canonical population.** The registry now covers 93 currently authored, placed named characters. Add persistent authored creatures and conditional quest actors through shared state/encounter factories. Add missing resident placements only after their profiles and authored locations exist. Do not fabricate Dagna's profile or Aldric's recruitment location.
2. **Move opening actor presentation into chunk lifecycle.** HollowTankard must stop creating the opening cast's actors. The shared settlement presenter should create one actor for a registered state when its owning chunk loads, transfer/reparent it when ownership changes, and dispose only the actor node when the chunk unloads.
3. **Generic residence runtime.** Consume the residence register through a shared service; support home identity, household co-residence, routines and physical sleeping capacity with persistent state. Keep family links and bed assignments unset until authored.
4. **Stream world features and encounters.** Move the Farmstead shelter/clue/wolf and other conditional quest props into generic world-feature/encounter ownership. Preserve authored world coordinates and quest state across chunk unload/reload.
5. **Remove the HollowTankard world-controller role.** Extract local cast setup, tavern interaction, household service, quest/encounter wiring and other cross-domain responsibilities into shared owners. Then remove the obsolete controller reference and file.
6. **Logical-cell memory policy.** Measure loaded-cell growth during long travel. Add eviction only after mutable cell state has a save/rebuild contract; presentation unloading must remain independent.

## Acceptance criteria

- Every authored placed persistent character has exactly one `CharacterState` before its chunk or interior is loaded.
- Loading a chunk/floor creates presentation only; unloading it never removes or resets character state.
- Re-entering a chunk presents the same character state, including moved position, health, inventory, relationships, recruitment and schedule state.
- One canonical character ID cannot produce duplicate simultaneous actors across settlement and interior contexts.
- Remote developer teleport works for every authored, placed companion even when its destination was not previously loaded.
- Unplaced companions are reported as missing authored data, not as a streaming failure.
- Every resident `home_id` resolves to a canonical building; home assignments survive save/load.
- Settlement-specific scripts no longer own world population, campaign simulation or global streaming lifecycle.
- The 3D world remains continuous and chunk load/unload order does not alter logical world state.
