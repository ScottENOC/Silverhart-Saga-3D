# Campaign 2 World Architecture Conformance Audit

**Audit date:** 2026-12-16  
**Baseline:** `dev` at `6896472dc3d9dd884a0de6e615e3fb90a5c69750`  
**Architecture authority:** [ADR 0001 — Continuous world, modular authored data, streamed presentation](adr/0001-continuous-world-and-streamed-presentation.md)

## Executive finding

The continuous-world architecture is documented and several of its core systems are implemented. The game is not yet conformant end-to-end.

The central gap was **world population versus presentation streaming**. A first shared population pass is now implemented: `Campaign2WorldCharacterRegistry` combines non-Hollowmere canonical settlement placements, multi-story placements and campaign-owned placements and registers 80 persistent world `CharacterState` records before the opening location is loaded. Hollowmere is intentionally excluded from this first pass: its adapter currently emits Ara model IDs, while the legacy spawner registers `game_id` values. It does not load chunks or create 3D actors. The local Hollowmere opening cast and conditional creature/quest actors remain on separate legacy paths, so the game is not yet conformant end-to-end.

The same split appears in housing: the new residence register records authored homes, but the generic NPC runtime does not consume it. A special-purpose household service exists for Halvard Greer, while player-owned dwelling state remains a separate system.

This audit records the actual implementation and the migration sequence needed to make the running game match ADR 0001. It does not propose a new architecture or another settlement-specific workaround.

## First world-population implementation

The current branch adds `Campaign2WorldCharacterRegistry` as a `WorldRoot`-owned startup service. It reads non-Hollowmere canonical settlement definitions, multi-story floor actor placements and campaign-owned interior placements, canonicalises stable IDs, and resolves the three known source conflicts in favour of the campaign-owned positions. The result is 80 unique authored world-character records. It deliberately skips Hollowmere's local cast because `adapt_hollowmere()` currently publishes Ara model IDs (such as `elder_marta`) while `hollow_tankard.gd` registers runtime `game_id` values (such as `marta_wynfield`). The local cast must be migrated to one identity source before it can join the registry safely.

The service creates missing `CharacterState` records in one validated batch before `Campaign2LocationLoader` loads Hollowmere. Existing saved states and their current positions are preserved; the registry does not reset a character to their authored starting position after they have moved. The one exception is an exact migration of Old Mac from the known obsolete Hollowmere spawn `(12,58)` to his canonical Farmstead position `(1,194)`; other saved positions are untouched. The regression test asserts all 80 states exist while the world-cell loader has loaded zero chunks.

`Campaign2SettlementBuilder` and `Campaign2MultiStoryLocationRuntime` are now presentation-only for named actors: they require an existing world state and report an error rather than creating one when it is missing. Their actor nodes remain disposable presentation.

This first pass does not yet include Hollowmere's opening cast, whose profile/placement data is still split between `hollowmere_npcs.json`, `placements.gd` and `hollow_tankard.gd`. It also does not yet migrate conditional quest creatures or the 22 profile-backed residents without world placements. Those remain explicit follow-up work, not hidden exceptions.

## Conformance matrix

| Domain | Intended authority | Current implementation | Status |
|---|---|---|---|
| World geography and coordinates | One world-coordinate system; world/region data | `Campaign2WorldTerrainData`, canonical settlement registry and regional terrain providers | **Mostly conformant** |
| Settlement authoring | Data definitions consumed by shared factories/presenters | Canonical settlement definitions and `Campaign2SettlementBuilder`; Hollowmere has a modular data/presenter path | **Mostly conformant** |
| Character identity/definitions | One canonical character-definition catalogue | `Campaign2CharacterDefinitionRegistry`; currently falls back to legacy settlement layouts because `data/characters/campaign2_characters.json` is absent, then merges supplemental profiles | **Migration incomplete** |
| World character population | Persistent world-owned character records independent of loaded chunks | `Campaign2WorldCharacterRegistry` registers 80 canonical settlement/multi-story/campaign placements before location loading; Hollowmere's opening cast and conditional quest actors remain separate | **Partial** |
| World placements | One validated world placement authority, with explicit alternate contexts | `Campaign2WorldCharacterRegistry` merges the three canonical sources and applies explicit priority; Hollowmere local placements remain separate | **Partial** |
| 3D chunk streaming | Load nearby presentation; retire distant presentation without changing simulation | `Campaign2RegionalWorldStream` loads a 3×3 neighbourhood and queues stale chunk nodes for removal | **Mostly conformant** |
| Logical world-cell materialisation | Load cells on demand; preserve runtime changes independently of presentation | `Campaign2WorldCellLoader` loads cells but has no unload/eviction path | **Needs an explicit memory/persistence policy** |
| Character save/persistence | Persistent state survives presentation destruction/recreation | `WorldSimulation.characters` is authoritative once a state has been registered and campaign snapshots persist registered states | **Partial: population is incomplete** |
| NPC residence/households | Authored home assignments and household state independent of scene loading | Residence register is data-only; generic NPC housing/schedule runtime is absent | **Not conformant** |
| Location composition | Thin location data/adapters; shared services own lifecycle | `WorldRoot` and `Campaign2LocationLoader` provide a shared composition path, but `hollow_tankard.gd` remains a 4,304-line location/world controller | **Not conformant** |

## Character identity and placement findings

### The current registries are not a world population registry

`Campaign2CharacterDefinitionRegistry` is a definition lookup. It is not the live population of the world. Its preferred catalogue path, `data/characters/campaign2_characters.json`, is currently absent. It therefore loads character definitions from the legacy `data/world/campaign2_settlement_layouts.json` file and enriches them from `campaign2_named_npc_profiles.json`.

The current authored actor-placement rows are split across:

- 68 settlement NPC placements in `campaign2_settlement_layouts.json`;
- 23 multi-story floor actor placements in `campaign2_multistory_locations.json`;
- 3 campaign-owned interior placements in `campaign2_named_npc_placements.json`.

That is 94 placement rows and 83 raw IDs, which reduce to 80 canonical IDs after the current character-ID aliases are applied. Eleven identities are represented in both settlement and multi-story sources. They must remain one character, not two residents or two independent simulation states.

Three identities have different positions between the settlement and campaign-owned placement sources:

| Canonical character | Settlement placement | Campaign-owned placement |
|---|---:|---:|
| Guildmaster Petra Voss | (146,35) | (145,33) |
| Baron Corwin Aldervale | (146,15) | (145,13) |
| High Cleric Adelram | (14,-450) | (14,-452) |

These are not safe to silently merge by picking whichever source loads first. The campaign-owned records describe interior contexts, so the population model needs an explicit primary/current location and a defined transition into the interior context.

### State creation is currently tied to presentation

`Campaign2SettlementBuilder._add_character()` and `Campaign2MultiStoryLocationRuntime._get_or_create_settlement_character_state()` previously created missing states during presentation. Those creation paths have now been removed. Both presenters require a pre-registered state and cannot make chunk/floor loading the condition of existence.

For the 80 canonical settlement/multi-story/campaign placements, `WorldRoot` now invokes `Campaign2WorldCharacterRegistry` before location loading. Reyna and Mirabel therefore exist in `WorldSimulation.characters` even while their distant chunks are unloaded, and the Dev Mode teleport service can resolve them. Existing saved positions are preserved rather than overwritten by authored start positions.

The remaining exception is Hollowmere's local opening cast: `hollow_tankard.gd` still creates those states during location initialisation. Multi-story conditional creature actors also still have a separate lazy-state path. These are the next population migrations; they must be moved into the shared registry/state-factory boundary before the game can be called fully conformant.

### A concrete stale-position conflict: Old Mac

`HollowTankard._create_characters()` previously spawned Old Mac at the obsolete Hollowmere coordinate (12,58), conflicting with the canonical `old_mac_farmstead` placement. That manual spawn has been removed. `Campaign2WorldCharacterRegistry` now registers Old Mac at (1,194) and Reyna Fletcher at (6,198); the regional stream presents Old Mac when the Farmstead chunk is loaded.

The rescue destination, Reyna shelter/clue and farmstead dire-wolf coordinates have also been translated into the Farmstead's canonical world frame, preserving their original offsets from Old Mac. Their physical shelter/clue/wolf presentation is still created by `hollow_tankard.gd`, so it remains to be migrated to streamed world-feature/encounter presentation.

### Companion placement completeness

- **Reyna Fletcher:** canonical profile/placement exists at Old Mac's Farmstead; the new world registry creates her state before the Farmstead chunk is loaded.
- **Mirabel Quill:** canonical profile/placement exists at Reddale; the new world registry creates her state before the Reddale chunk is loaded.
- **Ser Aldric Thorne:** a Hollowmere companion profile exists, but he is marked `awaiting_recruitment_region` and has no placement in the settlement, multi-story or campaign-owned placement sources audited here. His actual recruitment location must be authored; do not invent one.
- **Dagna:** no current character definition or world placement was found in the audited sources. Her profile and placement must be authored before she can be registered or teleported to. Do not fabricate her attributes or location.

The Dev Mode controls should distinguish “not yet authored/placed” from “not currently loaded”. Once the world population registry exists, a placed-but-unloaded companion must still be teleportable.

### Local cast collisions and ad-hoc creature state

Hollowmere's `CHARACTER_STARTS` assigns both Oskar Vinn and tavern patron Bram Fenwick to (3,-2). `HollowTankard._find_valid_spawn_hex()` responds by searching every currently loaded walkable map cell and selecting the nearest unoccupied one. That makes the final placement depend on spawn order and which cells happen to be materialised, rather than an authored world position. The settlement builder's `_resolve_npc_spawn_hex()` neighbour-search fallback has been removed. The Hollowmere local spawner still uses `_find_valid_spawn_hex()` and must be migrated after its Oskar/Bram duplicate is resolved in authored placement data.

The world-population migration must validate unique authored occupancy before runtime. Resolve the Oskar/Bram collision in placement data with a tested free hex; do not preserve either global search fallback as a hidden placement system.

Multi-story creature presentation has a separate lazy-state path in `_present_floor_creatures()`: when a creature is first presented it constructs a `CharacterState` directly and assigns a hard-coded 10 maximum health. This bypasses the shared monster state factory and the project's skill-derived progression rules. Authored creature identities and conditional encounter spawns need a shared, data-driven state factory too; creature actors must not acquire different combat stats merely because a floor was loaded.

## Streaming findings

`Campaign2RegionalWorldStream` centres its presentation on the player/camera, loads nearby chunks and calls `_prune_stale_chunks()` to queue-free stale presentation nodes. This is aligned with the ADR: visual actors and terrain nodes are disposable.

`Campaign2WorldCellLoader` is intentionally different: it materialises logical gameplay cells into `HexMapData` and currently has no unload path. That is not automatically a defect. Runtime terrain, doors, occupancy and other changes must not be lost when a presentation chunk unloads. Before adding logical-cell eviction, those mutations need an explicit persistent owner and a tested reconstruction path. Do not “fix” memory growth by discarding mutated cells.

The runtime host also skips the 9×9 chunk area around Hollowmere because the opening location presenter supplies that presentation. This is a transitional exception tied to the current Hollowmere composition; it should disappear when the opening area is rendered through the same shared chunk presentation path.

## Housing and household findings

The current residence register contains 29 evidence-backed residents:

- 15 have home assignments: eight Millbrook cottage residents across five homes, Petra Hollis in her original Millbrook house, three Silverhart residents and three Hollowmere residents.
- 14 remain `todo_build_home`: four Millbrook service/workplace residents and ten Emberlode residents.

The Millbrook map update in this branch preserves Petra's original house and adds the five source-positioned cottage homes for the eight named residents. The three other legacy cottage sites are not added because the agreed target is five additional homes, not an eight-cottage restoration.

A cross-check against the actual character and placement sources finds only four matching world placements among the 29 resident IDs: Petra Hollis and the three Hollowmere locals. The 22 Millbrook/Emberlode residents have runtime profile definitions but no world placements; Osric Fenn, Greta Aldwyn and Tomlin Reed are present only in the legacy named-NPC roster, not in the current runtime profile catalogue or placement sources. The three Hollowmere resident IDs in the register now use the manifest's actual `game_id` values. The five new Millbrook cottages and the three Silverhart home assignments therefore describe intended residences, not currently inhabited 3D houses.

The register is not yet consumed by a generic NPC residence service. `CampaignDwellingState.residents` is part of the player-owned dwelling system; it is not a world-wide resident registry. `CampaignHouseholdWorldService` is hard-coded around Halvard Greer and the Silverhart Manor. It must not become the new global housing god object.

The next housing layer should be a shared residence/household service keyed by stable character and building IDs. It should read authored residence assignments, own NPC residence/schedule state, and integrate with the existing save owner. It must not duplicate `CampaignDwellingState` or infer family relationships, bed assignments or occupancy from names.

## Settlement and location ownership

`hollowmere_village.gd` is not present in the current `dev` tree. Hollowmere's authored settlement geometry and placement data are already split into domain modules and consumed through `world_settlement_presenter.gd`.

However, `data/world/locations/hollowmere.gd` still registers `hollow_tankard.gd` as the `interior_controller`. That script is 4,304 lines and still owns much more than tavern presentation: it configures location simulation, creates the opening character actors, manually spawns Old Mac, creates the regional world runtime host, creates the Halvard household service, and composes multiple campaign/UI services.

The intended migration is not to rename this script or move its responsibilities into another settlement-specific monolith. Extract the remaining responsibilities into shared systems and data-owned adapters, make `WorldRoot` the composition root, leave the tavern as a thin presentation/interaction component, and delete `hollow_tankard.gd` once no call sites depend on it.

## Required remediation sequence

1. **Complete canonical world population.** The registry now covers 80 settlement/multi-story/campaign placements. Add Hollowmere's opening cast to the same definition/placement authority, migrate conditional named quest actors and creatures, and author the 25 resident placements still missing. Do not fabricate Dagna's profile or Aldric's recruitment location.
2. **Presentation-only actor lifecycle.** Settlement and multi-story named-character presenters now require an existing `CharacterState`. Verify duplicate actor prevention across exterior/interior contexts and ensure actor unload never deletes state.
3. **Complete stale and missing placement reconciliation.** Old Mac's duplicate spawn is removed and the Farmstead quest coordinates now use the canonical world frame. Resolve the Oskar/Bram local cast collision in authored data and remove HollowTankard's neighbour-search fallback.
4. **Streaming and teleport acceptance.** Test remote teleport to Reyna and Mirabel while their chunks are unloaded, destination-cell materialisation, actor presentation, movement, chunk unload/reload, and save/load. Assert one state per canonical ID and no duplicate live actor.
5. **Generic residence runtime.** Consume the residence register through a shared service; support home identity, household co-residence, routines and sleeping capacity with persistent state. The current audit shows only four of 29 residents have matching world placements. Keep family links and bed assignments unset until authored.
6. **Remove the HollowTankard world-controller role.** Extract local cast population, shelter/clue/wolf presentation, regional stream lifecycle, household service and other cross-domain responsibilities into shared owners. Then remove the obsolete controller reference and file.
7. **Logical-cell memory policy.** Measure loaded-cell growth during long travel. Add eviction only after mutable cell state has a save/rebuild contract; presentation unloading must remain independent.

## Acceptance criteria

- Every authored placed character has exactly one persistent `CharacterState` before their chunk or interior is loaded.
- Loading a chunk/floor creates presentation only; unloading it never removes or resets character state.
- Re-entering a chunk presents the same character state, including moved position, health, inventory, relationships, recruitment and schedule state.
- One canonical character ID cannot produce duplicate simultaneous actors across settlement and interior contexts.
- Remote developer teleport works for every authored, placed companion even when their destination was not previously loaded.
- Unplaced companions are reported as missing authored data, not as a streaming failure.
- Every resident `home_id` resolves to a canonical building; home assignments survive save/load.
- Settlement-specific scripts no longer own world population, campaign simulation or global streaming lifecycle.
- The 3D world remains continuous and chunk load/unload order does not alter logical world state.

