# Startup garment profiling and prebake plan

## Current finding

`AraCharacterActor.apply_equipment_visuals()` currently refreshes body shaping, builds runtime garment requests, tries the one-off Wren standard-bra prebake, and sends remaining requests through `AraRuntimeGarmentGenerator.attach_equipped_garments()`. The latter performs geometry construction and skin-weight transfer during actor setup.

Wren's bra implementation is a useful precedent: a committed skinned scene plus a manifest that validates both the source body hash and geometry signature. It is not yet a general NPC clothing cache.

## Profiling added

The first call to `apply_equipment_visuals()` for each actor now emits one set of `[GarmentStartupProfile]` measurements:

- `body_shaping`: equipment appearance collection and body-shape refresh.
- `geometry_generation`: attachment reset, runtime request/signature preparation, prebake validation/attachment, and any runtime geometry generation.
- `attachment_materials_and_source_visibility`: applying appearances and hiding/revealing source garment surfaces.
- `total`: full first equipment-visual pass, including equipment props and portrait refresh.

These are one-time first-application measurements per actor instance, not timings for subsequent tailor changes. Existing `[StartupProfile]` world stages remain the campaign-level context.

## Next implementation stage: general NPC prebakes

Do not generate prebakes for every NPC blindly. First capture a representative real campaign start and identify which actors spend meaningful time in `geometry_generation`. Then build a batch bake manifest for stable NPC identity + body asset hash + body-shape signature + garment geometry signature. Each entry should point to a committed skinned scene with the same validation discipline as Wren's bra.

Runtime rules:

1. Exact manifest match: attach the prebaked skinned meshes and apply material/colour appearance.
2. Missing or stale manifest: retain the current runtime generator fallback for development and explicitly log the fallback.
3. Player/custom body: keep runtime fitting unless an exact body/shape match exists.
4. Tailor changes: continue using runtime generation; never overwrite the starting prebake.
5. No silent generic fallback for authored companion bodies.

## Acceptance criteria

- Capture full new-campaign startup and save-load startup on the same machine/build.
- Report actor count, garment count, and per-stage milliseconds.
- Compare baseline and candidate with identical campaign data.
- Confirm visual parity for each prebaked character (including layering, skinning, and material regions).
- Demonstrate that stale body/geometry signatures reject the prebake safely.
- Keep the runtime generator tests and tailor workflow green.

This PR adds measurement only. It deliberately does not change garment rendering or commit guessed prebaked geometry before the measured character/body/appearance combinations are known.