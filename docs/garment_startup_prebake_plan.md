# Startup garment profiling and prebake plan

## Current implementation

The original profiling-only plan has been superseded by the general starting-outfit prebake path.

- `AraPrebakedStartingOutfit` validates a PackedScene against the exact source body GLB hash, body-shape signature and requested garment geometry signatures.
- Authored NPC starting outfits are batch-baked using the campaign NPC factory, starting loadouts and NPC garment allocator.
- Matching prebaked skinned meshes are attached on initial actor setup; material, colour and opacity remain driven by the equipped item instance.
- Missing or stale entries are rejected per garment and fall back to the native runtime generator. Later wardrobe changes use dependency-aware runtime generation.
- The player/custom-body path remains dynamic unless an exact matching prebake is present.

See [Ara NPC starting-outfit prebakes](ara_npc_starting_garment_prebakes.md) for the current build, manifest and validation contract.

## Profiling

`AraCharacterActor.apply_equipment_visuals()` emits one set of `[GarmentStartupProfile]` measurements for the first application on each actor instance:

- `body_shaping`: equipment appearance collection and body-shape refresh.
- `geometry_generation`: attachment reset, runtime request/signature preparation, prebake validation/attachment and any runtime geometry generation.
- `attachment_materials_and_source_visibility`: applying appearances and hiding/revealing source garment surfaces.
- `total`: full first equipment-visual pass, including equipment props and portrait refresh.

These are first-application measurements per actor instance, not timings for subsequent tailor changes. Compare the same campaign and build when evaluating startup changes. Record actor count, garment count and per-stage milliseconds; do not claim a startup improvement from isolated synthetic timings.

## Remaining performance work

The native generator still runs synchronously from the actor's equipment-visual application path. A data-only helper, `AraRuntimeGarmentBackgroundWorker`, exists for worker-thread geometry/skin preparation, but it is not yet integrated into the actor path. The next performance stage is to separate thread-safe geometry and skin calculations from scene-tree/resource attachment, integrate the worker without accessing Nodes or Mesh resources off-thread, and measure the real campaign startup and wardrobe-change paths.

Do not describe garment generation as genuinely background until the worker is wired into the actor, the scene/resource boundary is enforced, and production timings demonstrate the result.
