# Persistent world-feature contract: quest actors and creatures

## Status

Architecture contract plus the first runtime performance slice for PR #992 follow-up item 2. The shared chunk presenter is now wired into the regional stream; broader interior-specific reconciliation and presenter migration remain outstanding.

## Runtime implementation progress

The runtime keeps a chunk-to-entity spatial index inside `WorldSimulation` and maintains it on registration, restore, movement, relocation, mount/dismount, recruitment, dismissal, and removal. The active set is rebuilt only when the player crosses a 24-hex chunk boundary or the registry/party is restored; ordinary entity changes update only that entity's memberships.

Routine clock-driven time-point regeneration, status effects, spell-effect timers, and health regeneration iterate the active set rather than all registered characters. The active set covers the player's 3x3 chunk neighbourhood plus party members and explicitly pinned participants. Quest sequences and scripted encounters can pin a registered actor or creature with `set_character_simulation_active` for the duration of the interaction, then release it; this does not load a visual actor. Combat turn selection and initiative setup use the bounded active population, so remote actors do not become accidental combatants merely because they are registered. Standalone simulations without a registered player retain their all-registered behaviour; registering the player switches to spatial culling.

Persistent remote entities remain in `characters`, the save data, and their spatial buckets. They are not deleted or updated just because they are outside the active neighbourhood. A shared `Campaign2WorldEntityChunkPresenter` now queries only the chunk's spatial bucket and binds eligible registered NPCs and creatures to disposable chunk visuals. It reuses/reparents an existing streamed visual when an entity crosses chunk boundaries, while leaving location-owned actors and transient wilderness ambience under their existing owners. The presenter never creates logical population. Interior-specific reconciliation and broad presenter migration remain separate work; no coarse offline catch-up is added.

## Problem

The world-character registry creates logical `CharacterState` records for authored named actors, while several creature and quest systems still own their own spawn/presentation lifecycles. In particular, `WildernessCreatureSpawnService` currently creates ambient `CreatureActor` nodes as travel-triggered presentation. A node created by a movement callback is not a durable world entity: unloading its chunk or pruning it by distance can erase the only representation of that individual.

This produces different lifecycle rules for entities that should participate in the same continuous world.

## Authority and ownership

1. **Logical existence is owned by `WorldSimulation`.** Every persistent actor or creature has one stable ID and one authoritative simulation state record. A loaded 3D node is never the authority for existence, quest status, health, position, ownership, or creature identity.
2. **`CharacterState` remains the common gameplay actor state** for entities that can occupy the hex world, move, interact, mount, or enter combat. Its existing creature fields (`creature_kind`, animal attributes, size, footprint, movement mode, temperament, mount data) are the creature-specific extension; do not create a parallel creature-only simulation registry.
3. **Authored identity and initial placement are definitions, not runtime existence.** Registries resolve stable IDs and authored defaults. They may create missing initial states during new-world population, but must not overwrite an existing saved state or re-create an entity because a chunk loaded.
4. **Presentation is disposable.** Chunk/interior presenters create a visual actor for an already-registered state and release that node when the presentation leaves range. Re-entering the chunk binds a new presentation to the same logical state.
5. **Quest state stays with campaign/quest state owners.** Quest services refer to stable entity IDs and update simulation/campaign state; they must not use a scene node's lifetime as the quest actor's lifetime.

## Required entity lifecycle

- `defined`: an authored definition exists; this alone does not imply that an entity is currently spawned.
- `registered`: one logical state with a stable ID exists in `WorldSimulation`.
- `presented`: an optional visual node is currently bound to that state.
- `unpresented`: visual node has been released; logical state remains registered and saveable.
- `retired`: entity is deliberately removed/consumed/dead according to gameplay rules. Retirement is explicit state, not an incidental consequence of distance or chunk unload.

A presentation node must be recoverable from the logical state and definition. It must not silently create a second logical entity.

## Identity and persistence rules

- Use stable, deterministic IDs for authored and quest-owned individuals; never derive identity from a scene instance ID, node name, chunk coordinate, or random spawn call.
- Save all gameplay-relevant state through the existing `WorldSimulation.to_dict/load_dict` character-state path (or a clearly versioned extension if a non-character world feature is proven necessary).
- Keep current saved positions and state authoritative on restore. Authored placements are initial defaults and validation references, not recurring teleport instructions.
- A missing presentation is not a missing character. A missing logical state is not repaired by a presentation callback.
- For ambient wildlife, define an explicit policy: either a stable, persistent individual registered in simulation, or deliberately transient visual ambience that is not a quest target, combatant, mount, loot owner, or persistent individual. Do not let one service blur these two categories.

## Simulation activity and performance contract

Persistence must not imply per-frame or per-clock-tick work for every entity in the world. The world may contain a large population spread across many chunks; a global scan or update of every character on every tick is not an acceptable steady-state design.

- **Separate persistence from activity.** Every registered entity remains in the authoritative save/state registry, but only entities in the active simulation set receive frequent simulation work.
- **Active set is spatially bounded.** Build the active set from entities whose occupied footprint intersects the player's active simulation neighbourhood, plus explicit always-active exceptions (player/party, current combatants, and entities participating in an active scripted sequence).
- **Use a spatial index, not a per-tick world scan.** Maintain entity-to-chunk and chunk-to-entity membership incrementally on registration, movement, footprint changes, and removal. Query only nearby chunk buckets when the active region changes. Do not iterate every entity to decide who is nearby on every frame or clock tick.
- **Tick only active entities.** Health regeneration, poison/withering, timed spell effects, AI decisions, movement planning, and other per-entity periodic work run only for active entities. A remote entity with no active interaction receives no routine health updates merely because world time advances.
- **No hidden catch-up storm.** On activation, do not replay every missed frame or every historical tick. Apply only explicitly designed coarse offline rules where gameplay requires them; otherwise preserve the last authoritative state. Any elapsed-time catch-up must be bounded, deterministic, and covered by tests.
- **Keep global systems global only when their cost is independent of entity count.** World clock, weather, campaign deadlines, and other genuinely world-wide systems may continue to advance without scanning all actors.
- **Combat and scripted exceptions are explicit.** All combat participants and entities directly involved in an active quest sequence are promoted into the active set and removed from it when the interaction ends. A remote quest actor is not continuously ticked merely because it is quest-relevant.
- **Presentation has a separate budget.** Only entities in loaded presentation chunks get visual nodes, physics/animation processing, and interaction colliders. Releasing a visual node must not affect logical state.

`WorldSimulation._on_clock_ticked` now iterates the bounded active set for time-point regeneration, status effects, spell effects, and health regeneration. The same active population is used for combat turn selection. This removes the steady-state all-character clock scan; future entity behaviours must join the active-set contract rather than adding their own global per-tick loops.

## Chunk streaming contract

1. World population and quest-state restoration happen independently of chunk presentation.
2. When a chunk becomes visible, the presenter queries authoritative logical entities whose occupied footprint intersects that chunk and binds presentations for eligible entities.
3. When a chunk leaves the presentation window, release only presentation resources. Do not unregister, kill, reset, or relocate the logical entity.
4. Presentation reconciliation is idempotent: repeated load/unload cycles cannot duplicate an entity, reset its state, or cause quest events twice.
5. Movement across chunk boundaries updates the one logical state first; presentation follows the state.

## Implementation sequence

1. Add a small, tested world-entity lifecycle/definition contract around existing `CharacterState` and `WorldSimulation`; avoid a second source of truth.
2. Add a shared presenter/reconciler that binds and releases actor/creature presentation by stable ID as chunks enter and leave the active window.
3. Migrate authored quest actors and existing creature encounter actors onto that contract without changing quest outcomes, combat rules, authored placement, or creature-specific rigs.
4. Separate transient ambient wildlife visuals from persistent creature individuals. Migrate any ambient creature that can become interactive, targetable, mountable, or quest-relevant to persistent simulation state.
5. Add round-trip save/load, duplicate-registration, chunk unload/reload, boundary-crossing, quest-state continuity, and creature-footprint regression tests.
6. Remove obsolete per-feature spawn ownership only after all callers and tests use the shared lifecycle.

## Non-goals and constraints

- Do not reintroduce a Hollowmere-specific or regional NPC spawn list.
- Do not move campaign quest logic into `WorldRoot`, a chunk streamer, or a presentation actor.
- Do not replace the existing shared `WorldSimulation` / `CharacterState` authority with a parallel actor registry.
- Do not force all creatures onto the humanoid Ara rig. Creature presentation keeps its own model, skeleton, and animation setup.
- Do not change creature AI, combat balance, quest outcomes, or spawn locations as incidental parts of the lifecycle migration.
- Do not treat the current ambient wildlife node cap/pruning as proof of persistent creature simulation.

## Acceptance criteria

- The same stable entity ID resolves to the same logical state before and after any number of chunk presentation unload/reload cycles.
- Quest actor state and creature state survive save/load and remain independent of visual node lifetime.
- Chunk presentation is idempotent and does not register, duplicate, reset, or retire logical entities.
- A creature can retain its own rig and animation implementation while sharing the same logical lifecycle contract as a humanoid quest actor.
- Routine per-entity clock work and combat turn selection are bounded to the active neighbourhood plus party members; remote registered entities are not updated on each world tick.
- Transient ambience is explicitly distinguished from persistent creatures and cannot accidentally become a quest/combat entity.
- Existing world population, movement, combat, mounting, quest, and save/restore tests remain green.
