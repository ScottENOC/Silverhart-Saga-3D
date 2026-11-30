# Architecture remediation plan — one world, one runtime

**Status:** active architecture worklist  
**Applies to:** Silverhart Saga 3D, Campaign 2 world and campaign runtime  
**Working branch:** `feature/shared-building-walls-corstane-footprint-20261129`  
**Integration target:** `dev`  
**Authority:** [ADR 0001 — Continuous world, modular authored data, streamed presentation](adr/0001-continuous-world-and-streamed-presentation.md)

This document records architectural mistakes and risks that are visible in the current implementation, the direction we are taking to correct them, and rules intended to stop new work from making them worse. It is an implementation worklist, not permission for a wholesale rewrite.

## 1. The intended architecture

Silverhart Saga has **one continuous logical world and one campaign runtime**.

- One world coordinate system and one authoritative logical map.
- One `WorldSimulation` for the active campaign.
- One set of authoritative registries for buildings, doors, characters, quests and other persistent entities.
- Authored world, region, settlement, building and floor definitions are data, not separate game implementations.
- Reusable systems interpret that data and create disposable presentation.
- Streaming loads and unloads presentation around the player. It does not create another world, simulation, coordinate origin or state owner.
- Multi-storey interiors, caves and tunnels are connected parts of that same world. They may have different floor/elevation values and different presentation, but are not independent game sessions or teleporting level instances.
- Tests exercise the production systems and data. A test scene may provide a controlled fixture, but it must not grow into a parallel implementation of the game.

The strategic overview map, if retained, is a navigation/reference layer. It is not a second playable world. The regional world is the actual game world, not a preview of one.

## 2. Architectural mistakes and risks identified

These are concrete issues or risks in the current code, not a claim that every related feature is wholly broken.

### A-01 — A separate regional-world preview has become a second implementation

**Evidence:** `scenes/prototypes/campaign2_regional_world_preview.tscn` loads `scripts/world/campaign2_regional_world_preview.gd`. That script constructs its own `WorldSimulation` (`RegionalEcologySimulation`), settlement builder, multi-storey registry, player actor, movement controller, camera, UI, terrain and chunk nodes. It also loads location runtimes itself.

**Why this is wrong:** it is not merely a screenshot or passive preview. It is a second runtime path for a substantial part of the regional world. Features can work in that scene but not in the actual campaign; fixes can be made twice; and the two simulations can disagree about map, doors, actors or persistence.

**Correction:** promote the regional streaming/world implementation into the production campaign runtime. The production world should own it and supply the one campaign simulation. Remove the word and concept “preview” from the production map path. Retire the standalone regional preview scene and its independent runtime only after its useful capabilities have been migrated and production-world tests cover them. Do not delete it prematurely if it is still the only working implementation of a required capability.

**Rule:** no new gameplay feature may be implemented only in `campaign2_regional_world_preview.gd`. No second `WorldSimulation` may be created for the same campaign.

### A-02 — The production composition root is still centred on Hollowmere and the tavern

**Evidence:** `scripts/world/world_root.gd` creates the campaign simulation and generic location loader, but then expects the starting location to provide both a settlement presenter and an `interior_controller` stored as `tavern`. It directly registers settlement animals and applies the player profile through that controller.

**Why this is wrong:** the campaign root still knows the identity and implementation details of its starting location. This makes it harder to start elsewhere, stream another settlement, or test the world without loading the tavern. It also encourages the tavern controller to become a global world manager.

**Correction:** make the root a true campaign composition root: construct the campaign session/services, load the world data provider and streaming service, then attach the starting player to the world. Location-specific behaviour must be declared by location data and reusable capabilities. The root should not need to know that Hollowmere has a tavern.

**Rule:** adding a settlement or changing the starting location must not require a new location-ID branch in `WorldRoot`.

### A-03 — The tavern controller has accumulated responsibilities outside its location

**Evidence:** `hollow_tankard.gd` has historically handled player input/movement, party selection, location transitions, multi-storey runtimes, tunnel travel, campaign UI and tavern interactions. The recent host work moves multi-storey runtime ownership out, but the controller still delegates transitions and actor registration.

**Why this is wrong:** a location script becomes a de facto world/session manager. That couples unrelated locations to Hollowmere's implementation and makes it difficult to replace the tavern without breaking global movement or travel.

**Correction:** continue moving reusable responsibilities to explicit services: player/party controller, world interaction resolver, transition service, campaign UI coordinator and world runtime host. Keep the tavern responsible only for tavern-specific interactions and authored content. Extract one responsibility at a time, preserving behaviour with tests.

**Rule:** a location component may request a world action through an injected interface; it must not own global movement, world transitions, party lifecycle, or the lifetime of other locations.

### A-04 — Visual world composition and logical world integration are separate pipelines

**Evidence:** `WorldSettlementFeatureComposer` and `WorldBuildingFactory` create settlement/building presentation. `Campaign2ContinuousInteriorIntegrator` separately merges interior floor/wall geometry into the logical `WorldSimulation` map and registers buildings/doors. The regional preview has its own orchestration path for terrain, chunk composition and location loading.

**Why this is wrong:** the same authored building can be rendered one way and represented logically another way. A visual doorway may not match the registered door threshold; a wall may look shared but block the wrong edge; a chunk can display a feature that the logical map does not know about.

**Correction:** establish one validated authored-geometry model and one coordinate transform. Derive both presentation and logical collision/navigation from that model through separate adapters with shared IDs and tests. Keep rendering factories free of simulation side effects; keep logical integration free of scene-node assumptions. Do not duplicate the geometry rules.

**Rule:** one authored footprint, one door definition and one stable ID must drive all relevant representations. Any unavoidable adapter must be tested against the same source definition.

### A-05 — Ownership boundaries have been blurred between location, campaign and presentation

**Evidence:** the new `Campaign2MultiStoryRuntimeHost` is campaign-owned under `WorldRoot`, but location components still receive it as a service and call into it. The host owns runtime nodes and party actor registrations. This is a step in the right direction, but the integration contract and transition entry points still need to become independent of the tavern.

**Why this matters:** moving a node to a new parent does not by itself complete an ownership refactor. If the old location remains the only caller or coordinator, the old coupling survives behind a new host.

**Correction:** keep the host as the sole owner of multi-storey runtime lifecycles; move transition discovery and activation to a world-level transition service/controller; make every location expose transition data through the common registry. Party actor registration must be driven by the campaign party service, not by whichever location is active.

**Rule:** ownership is defined by who creates, mutates, persists and destroys a resource—not just by its scene-tree parent.

### A-06 — Runtime state and authored definitions can be confused during loading

**Evidence:** location definitions, multi-storey floor data, building registries and saved runtime data are loaded through different paths. The host can cache runtimes by location ID; the loader can also create runtimes. Save restoration currently reconstructs the starting location before applying saved changes.

**Why this is risky:** multiple loaders or caches can create duplicate runtime instances or restore different snapshots. Authored defaults can overwrite saved door, floor, ownership or actor state if lifecycle order is wrong.

**Correction:** formalise one lifecycle: load and validate authored definitions; create/register authoritative simulation state; apply save data; then create/recreate presentation from the resulting state. A runtime cache must have one owner and one invalidation policy. Loading the same stable ID twice must return the same active runtime or a controlled failure, never two competing owners.

**Rule:** authored data describes defaults; save/runtime state wins after restoration. Presentation must never reset authoritative state.

### A-07 — Some map concepts still have prototype and production naming/entry-point ambiguity

**Evidence:** the project contains both macro and regional prototype scenes. CI smoke-tests the regional prototype scene. The macro overview explicitly links to the regional preview scene.

**Why this is risky:** a developer can reasonably mistake a prototype scene for the actual campaign map, and CI can pass while the production campaign path remains unwired.

**Correction:** classify every scene as one of: production entry point, isolated test fixture, or temporary prototype. Update CI to smoke-test the production world entry point and test world services headlessly. Retain a strategic overview only if it is an intentional reference/navigation screen; it must not create a second playable simulation. Remove obsolete prototype references after migration.

**Rule:** CI success for a prototype is not evidence that the production world works.

## 3. Target responsibility map

| Responsibility | Sole authority / owner | Must not be owned by |
|---|---|---|
| Campaign lifecycle and service composition | `WorldRoot` / campaign session | Hollow Tankard or a settlement |
| Persistent gameplay rules/state | `WorldSimulation` and domain registries | 3D actors, UI, chunk nodes |
| World coordinate system and world queries | Canonical world data provider | Preview scripts or local scene offsets |
| Region/settlement authored content | Validated data definitions | Location-specific generator scripts |
| Chunk streaming and loaded presentation set | World streaming service | Individual settlements |
| Building/door identity and mutable state | Building/door registries in simulation | Mesh nodes or door animation |
| Interior geometry | Shared floor/footprint data and geometry resolver | Separate hand-maintained visual and logical layouts |
| Multi-storey runtime lifecycle | Campaign multi-storey runtime host | Tavern or other location controller |
| Party membership and actor-to-state mapping | Campaign party/actor coordination service | Active location runtime |
| Character/NPC state | CharacterState and simulation registries | Character model instances |
| Presentation nodes | Reusable presenters/factories | Authoritative gameplay decisions |
| Quests, dialogue and relationships | Campaign domain systems and data | Location scene scripts |
| Save/load | One campaign persistence service and versioned schema | Individual location nodes |

This table describes the target. Where the current implementation does not yet meet it, the gaps belong in the phases below.

## 4. Remediation sequence

Do not attempt a broad rewrite. Each phase should be a focused change set with a known baseline, explicit tests and a rollback point.

### Phase 0 — Stop adding parallel architecture (immediate)

- [ ] Treat the regional preview as legacy migration source, not the place for new gameplay features.
- [ ] Inventory its capabilities and call sites: terrain/hydrology, chunk streaming, settlement composition, vegetation/ecology, movement, player actor, location travel, multi-storey access and UI.
- [ ] For each capability, mark whether it already exists in production, exists only in the preview, or is missing.
- [ ] Classify the macro map as strategic reference/navigation or remove it if it has no approved player-facing role.
- [ ] Update contributor/PR rules: new world features must target the production path.

**Exit:** a capability-by-capability migration table exists; no capability is deleted or silently lost.

### Phase 1 — Establish the real production world runtime

- [ ] Define the campaign session/composition root and its service lifetime.
- [ ] Ensure exactly one `WorldSimulation` is created for a campaign.
- [ ] Wire the canonical world data provider and chunk streaming service into the production world.
- [ ] Move the preview's required regional streaming capabilities into reusable production services/presenters.
- [ ] Make the player and party use the same world map, movement rules and registries as NPCs and locations.
- [ ] Replace the production world's Hollowmere/tavern-specific assumptions with data-driven starting-location composition.
- [ ] Make save restoration use the same production runtime path as a new campaign.

**Exit:** the normal game entry point loads the real regional world; the player can move in it; no second simulation or alternate map path is required.

### Phase 2 — Unify authored geometry and world integration

- [ ] Define the canonical coordinate/transform contract for region, settlement, building, room, floor and chunk coordinates.
- [ ] Validate source footprints, floor masks, wall masks, entrances, thresholds and room/building links before integration.
- [ ] Derive rendered walls/floors/doors and logical walkability/blocking from the same validated definitions.
- [ ] Resolve shared walls once, including boundaries crossing building and chunk boundaries.
- [ ] Ensure floor/elevation scoping prevents one storey's walls from blocking another storey.
- [ ] Keep building/door runtime state in simulation and reconstruct presentation from it.

**Exit:** visual geometry, movement, pathfinding, line of sight and door interaction agree for ordinary, shared-wall, irregular, multi-room and multi-storey buildings.

### Phase 3 — Remove location-as-world-manager coupling

- [ ] Extract player movement/input and party selection into player/campaign controllers.
- [ ] Extract world transition discovery/activation into a world-level transition service.
- [ ] Keep the multi-storey host as sole owner of runtime lifecycles.
- [ ] Make stairs, ladders, lifts, tunnel mouths and doors use common transition contracts.
- [ ] Ensure party members transition together and are placed safely at the destination.
- [ ] Reduce Hollow Tankard to its own authored interactions and content.

**Exit:** the player can enter/leave sites and travel between floors without Hollow Tankard participating as a global coordinator.

### Phase 4 — Complete streaming, persistence and simulation lifecycle

- [ ] Separate persistent entity state from loaded presentation nodes.
- [ ] Stream terrain, settlements, buildings, creatures and NPC presentation by world-space bounds.
- [ ] Preserve deterministic feature placement across chunk load order and reload.
- [ ] Ensure unloaded NPCs and creatures continue to have the intended simulation/schedule behaviour.
- [ ] Apply saved state before creating presentation; test doors, inventory/equipment, party, quests, NPC state and world changes.
- [ ] Define cache eviction and runtime unload rules; no duplicated active location runtimes.

**Exit:** unload/reload, travel and save/load do not reset or duplicate authoritative world state.

### Phase 5 — Remove obsolete parallel paths

- [ ] Once production parity and tests are demonstrated, remove `campaign2_regional_world_preview.tscn` and its standalone runtime script, or retain only a minimal test fixture that instantiates production services.
- [ ] Remove stale preview navigation links and CI smoke tests.
- [ ] Make CI test the production world scene plus headless service/data suites.
- [ ] Keep any strategic overview explicitly non-authoritative and non-playable, if retained.

**Exit:** there is one playable world implementation. Test fixtures compose production systems rather than reimplementing them.

## 5. Mandatory architecture guardrails

Every new world/interior feature must satisfy these checks before merge:

1. **Single authority:** identify the one owner of each piece of mutable state.
2. **Single coordinate contract:** state the coordinate frame and use the canonical conversion/transform.
3. **Data first:** location-specific differences are authored data unless a genuinely reusable system capability is missing.
4. **No parallel runtime:** do not create another simulation, map, movement controller or registry for the same campaign.
5. **Presentation is disposable:** deleting/recreating a mesh or actor must not change gameplay state.
6. **Explicit dependencies:** inject services; avoid scene-tree searches and location-ID conditionals as hidden dependency injection.
7. **No cross-layer authority:** renderers do not decide movement, doors, combat or quest outcomes.
8. **One transition contract:** all physical transitions preserve world continuity and party state.
9. **Test the production path:** tests must exercise the same factories, registries, data and services used by the game.
10. **No unproven cleanup:** do not delete an old path until callers, state ownership, feature coverage and equivalence tests are documented.
11. **No god-object replacement:** splitting a large script is not success if its responsibilities become a tightly coupled web of new scripts.
12. **Behaviour-preserving refactors:** separate structural changes from gameplay changes wherever practical.

## 6. Required automated checks

- One campaign creates exactly one authoritative `WorldSimulation`.
- The production world and test harness resolve the same world coordinate to the same terrain, settlement, building and floor.
- The same authored building definition produces matching visual and logical footprints, walls and door thresholds.
- Shared boundaries are represented once and block movement/line of sight correctly.
- A door's open/closed/locked state is authoritative and survives presentation unload/reload and save/load.
- A stair/tunnel transition changes the active floor/location without changing the world coordinate frame or dropping party members.
- Party actors are registered once and all active party members transition safely.
- Loading the same location twice does not create duplicate active runtime ownership.
- Chunk load order and unload/reload do not change world state or deterministic placement.
- The production world entry scene passes a headless smoke test; preview-scene success alone is insufficient.
- No test depends on a second simulation that is not present in the production campaign.

## 7. Current status and immediate priorities

| Item | Current finding | Next action |
|---|---|---|
| Continuous-world decision | Accepted in ADR 0001 | Preserve as binding architecture |
| Regional preview | Standalone scene creates its own simulation, map/player/camera/UI and location runtime | Stop feature development there; audit and migrate capabilities |
| Production composition | `WorldRoot` creates the campaign simulation and multi-storey host but still expects Hollowmere settlement + tavern roles | Make production world/session data-driven |
| Multi-storey ownership | Campaign-owned host exists; location loader injects it | Finish removing tavern as transition coordinator; add host/party lifecycle tests |
| Building boundaries | Shared-boundary resolver and geometry audits are in progress on the current feature branch | Validate same geometry drives visual and logical map |
| Compound interiors | Palace/Guild compounds and vertical sites need production integration | Integrate through common geometry + transition systems, not bespoke preview code |
| Persistence | Save restoration rebuilds starting world before applying saved state | Prove ordering and duplicate-runtime prevention with lifecycle tests |
| CI | Workflow smoke-tests the regional preview | Add production-world smoke test before retiring preview smoke test |

**Immediate next task:** complete the Phase 0 capability inventory for `campaign2_regional_world_preview.gd`, comparing each responsibility with the production world path. Then implement Phase 1 in small steps. Do not simply delete the preview: migrate any capability that currently exists only there into the actual game first.

## 8. Change-control policy

- Work on a focused feature branch; target `dev`.
- Do not push to or merge into `main` without explicit permission.
- Do not merge this architecture work merely because a headless prototype test passes.
- Before each change, record the base commit and relevant current behaviour.
- Add or update a narrow regression test before/with the refactor.
- Run targeted tests, then the full Godot validation workflow.
- Record the exact tested commit and any outstanding visual/in-game checks.
- Ask for review before destructive migrations, broad API changes or removal of legacy paths.
