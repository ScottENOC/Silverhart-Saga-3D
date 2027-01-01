# Ara character and equipment asset pipeline

## Separate medieval hand props

The pinned Ara 3D Gen source has a grip-origin prop pipeline and a WeaponR rig socket. Silverhart patches that pinned checkout during the build (the upstream source is not vendored) to add:

- sword and knife (Ara originals)
- axe, spear, bow, mace and wooden club (Silverhart procedural additions)

Each is exported as its own GLB prop, with the origin at the hand grip. The props are colour/material independent: equipment variants such as the Starforged Blade can reuse the sword mesh and apply a different material treatment at runtime.

The manual GitHub Actions workflow, **Build Ara Medieval Props**, produces these exports on demand. It is deliberately separate from the main Wren Workshop workflow so ordinary builds do not incur seven extra Ara generator runs. It uploads a versioned prop bundle and runs a Godot import smoke test.

## Standalone armour blockouts

A second manual workflow, **Build Ara Medieval Armour Props**, creates three shield silhouettes (round, kite and heater) and four helmet silhouettes (nasal helm, kettle hat, great helm and bascinet) as independent GLBs using Blender. These are first-pass blockout meshes, not fitted or visually approved equipment. Their attachment origins and dimensions need review against the actual male and female Ara character exports before runtime use.

Shields are intended for a left-hand/off-hand attachment; helmets for a head attachment. They remain independent from the character body so equipment can be changed without regenerating a person.

## Existing game item mapping

| Game item IDs | Visual asset |
|---|---|
| sword, starforged_blade, sword_arrow_deflection | sword |
| dagger, featherweight_dagger | knife |
| axe | axe |
| spear, stormcaller_spear | spear |
| bow, hunting_bow, nightowl_bow | bow |
| club, ashenwood_club | club |
| (future) mace | mace |
| wooden_shield | round_shield |
| nasal_helm | nasal_helm |

The other shield and helmet assets are additional visual variants for future catalogue entries.

## Hairstyles

See [ARA_HAIR_PIPELINE.md](ARA_HAIR_PIPELINE.md). Hair is extracted from Ara's material groups with its skin weights preserved, exported as standalone skinned GLBs, and selected in the player creator. Hair colour is applied as a runtime material tint. Hair assets are separate from clothing and the body.

## Procedural clothing and equipment

Clothing is item-driven and generated against the wearer's actual body. It is not selected from per-character fitted garment GLBs.

The authoritative data flow is:

1. `CharacterState.inventory` and `CharacterState.equipped_item_data` own item instances and equipped slots.
2. Each equipped garment item carries its own appearance and fit data: material/pattern, colours, opacity, optional region overrides and garment-specific fit controls.
3. `AraCharacterActor.apply_equipment_visuals()` reads the equipped item map, refreshes body shaping, and resolves the visible garment layers.
4. `AraRuntimeGarmentGenerator` extracts the live wearer's body surface and Skin binding, builds the native garment geometry, fits layers in catalogue order, applies collision correction, transfers skin weights from anatomical triangles and attaches the resulting meshes to that wearer's Skeleton3D.
5. `GarmentAppearance` applies item-instance material, colour, texture and opacity. Those appearance choices are not baked into the garment geometry.

The native generator currently accepts these visual IDs: `corset`, `bra`, `bikini_top`, `briefs`, `lace_briefs`, `fishnet_briefs`, `skirt`, `pants`, `trousers`, `shorts`, `shirt`, `tunic`, `long_tunic`, `uniform_shirt`, `fatigue_shirt`, `tattered_shirt`, `dress`, `leather_armor` and `leather_cap`. In the current inventory path, lower underwear uses the `briefs` visual; `bikini_bottom` is an old asset name, not the current native generator ID.

The generator uses the stored character body GLB as anatomy input. It does not regenerate or replace that body, and it does not use body-creator slider values as garment-fit controls. Garment pattern controls remain on the garment item.

### Starting-outfit prebakes

For authored starting outfits, `AraPrebakedStartingOutfit` can attach a pre-generated PackedScene of skinned garment meshes. A manifest must match the exact body GLB hash, body-shape signature and requested garment geometry signatures. Materials and colours are still applied from the live item data.

A matching prebake is a performance cache of geometry produced by the same native garment pipeline; it is not a separate garment-authoring system or a per-character GLB catalogue. A missing or stale entry is rejected and the actor falls back to native runtime generation. Later wardrobe changes use the runtime path so stale outer layers cannot be reintroduced.

The NPC batch bake and its validation contract are documented in [Ara NPC starting-outfit prebakes](ara_npc_starting_garment_prebakes.md). The player/custom-body path remains dynamic unless an exact matching starting-outfit prebake exists.

### Migration boundary

The actor still contains a legacy fitted-GLB fallback for visual categories that have not yet been moved to native generation. That fallback is not the source of truth for the supported visual IDs listed above. The older per-character bikini-top, bikini-bottom and skirt exports are not required by the current generated path and should not be restored to the active asset tree. Footwear remains a separate unfinished area and is not part of the current garment-generation acceptance gate.

## Held shields

Shield GLBs use one frame: origin at the centre of the fist on the handle, +X along the handle, +Y up the forearm toward the elbow, +Z out of the face. `scripts/presentation/shield_mount.gd` fits that frame to any character from its hand joints, follows the live forearm, and curls the fingers round the handle. `tests/test_shield_mount.gd` checks the grip.
