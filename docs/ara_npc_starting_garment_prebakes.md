# Ara NPC starting-outfit prebakes

## Goal

Remove native garment geometry generation from the first presentation of authored Hollowmere NPCs. The player remains fully dynamic because character creation and later player clothing changes must support arbitrary body and garment settings.

## Current implementation in this change

- `AraPrebakedStartingOutfit` loads one packed, skinned starting-outfit scene per authored NPC.
- A manifest must match the exact source body GLB SHA-256, the post-shaping body signature, and each requested garment's geometry signature.
- Only matching garments are attached. A missing or stale garment remains on the existing runtime-generation fallback; a cache mismatch can never silently attach a wrong fit.
- Materials, colours, opacity, and layer priority remain runtime appearance data. Geometry is baked.
- `AraCharacterActor.apply_equipment_visuals()` checks the generic NPC prebake after Wren's existing one-off standard-bra path and before invoking the runtime generator.
- The batch baker uses the campaign NPC factory, starting loadouts, and NPC garment allocator, then runs the production actor attachment path to verify every generated starting garment is loaded from a prebake rather than regenerated.
- The player is deliberately excluded.

## Batch scope

The current `art/characters/hollowmere/profiles.json` / `data/characters/hollowmere_npcs.json` source contains 22 entries: 21 authored NPC/companion bodies and the player avatar. The batch baker processes the 21 non-player entries. Dagna's body asset exists, but she does not yet have an authored Hollowmere profile/loadout record in this source set; she should be added when her starting outfit is authored rather than assigning her an invented outfit here.

The batch covers garments already supported by `AraRuntimeGarmentGenerator`. Static equipment and accessories continue through their existing fitted-asset paths.

## Build and validation

After importing the project assets:

```sh
godot --headless --path . --script res://tools/bake_hollowmere_starting_garments.gd
```

The script writes `starting_outfit.tscn` and `manifest.json` under:

```
art/characters/ara_runtime/garments/prebaked/<character_id>/
```

It then removes the temporary generated meshes and calls the actual `AraCharacterActor.apply_equipment_visuals()` path. It fails if any supported starting garment is missing, unskinned, or attached from a runtime-generated mesh instead of the prebake.

The GitHub Actions workflow runs the bake and verification on the PR, commits the generated scenes to the same-repository PR branch, and uploads the scenes as an artifact. A job-level actor guard skips the workflow when that generated-assets commit triggers a PR synchronization event, preventing a bot-commit/workflow-trigger loop. A manual `workflow_dispatch` on another target branch (for example, `dev`) runs the same bake and commits the generated assets there.

## NPC clothing changes after startup

This change only prebakes starting outfits. The next runtime phase is an NPC garment work queue:

1. Keep the player's equipment path immediate and dynamic.
2. When an NPC changes clothes, keep the currently visible outfit until a complete replacement is ready.
3. Coalesce repeated changes for the same NPC so obsolete requests are discarded.
4. Prioritise visible/nearby NPCs and spread off-screen NPC work across idle time; pause low-priority work during combat and blocking dialogue.
5. Move pure geometry and skin-weight calculations to a worker thread, while keeping scene-tree access, mesh resource attachment, and the final outfit swap on the main thread.
6. Reuse exact body/geometry cache entries where valid; invalidate on body, fit, or garment geometry changes.

The current generator is synchronous and touches live scene resources. Merely deferring it to another frame would still cause a long frame hitch, so the queue must not be described as genuinely background until the geometry/skin-transfer stage has been separated into a thread-safe worker and measured. Starting-outfit prebakes remove that expensive path for authored NPCs at game start in the meantime.
