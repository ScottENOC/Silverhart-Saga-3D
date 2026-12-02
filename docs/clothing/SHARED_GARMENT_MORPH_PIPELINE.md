# Shared garment morph pipeline

## Canonical body sources

The project already has the canonical player bodies; do not introduce another
base-body family:

- Female: `art/characters/ara_runtime/ara_player_female_body.glb`.
  `.github/workflows/build-player-ara-bodies.yml` builds this from a neutral Ara
  female profile and applies `plan_female_anatomy_subdivision.py` followed by
  `add_female_anatomy_surface.py`.
- Male: `art/characters/ara_runtime/ara_player_male_body.glb`. The same workflow
  applies the dedicated `add_male_anatomy.py` pass.

The first shared clothing build is female because the current vendored garment
catalogue supplies the bikini top, bikini bottom and Silverhart skirt patterns.
`tools/ara_native/build-canonical-female-garments.sh` fits these once against
the canonical female GLB. It stages review/runtime GLBs under `build/` and
records body hashes and attachment reports; it does not publish or overwrite
runtime assets. The bottom uses the Ara string cut (front triangle, cheeky rear panel and side ties), not traditional briefs. Its lowest crotch boundary uses the accepted body's underside projection when a horizontal radial ray would pass through the gap between the legs; the fallback is bounded against the measured crotch clearance.
The male canonical body remains the source for a later male garment family.

## Current state

The runtime clothing attachment already accepts skinned garment GLBs and applies
body blend-shape values to the garment meshes when they are present. The Blender
attachment step transfers all shape keys from the accepted body's anatomical
skin meshes onto the generated garment using the same nearest-triangle,
barycentric interpolation used for skin weights.

The six legacy `body_*` controls are art-direction blockouts. They are not a
complete Ara shape model. Companion profiles carry additional controls in
`params.modifiers`, plus Ara macro controls such as `breastSize` and
`breastFirmness`.

## Detailed Ara modifiers

1. Generate a neutral base body with the modifier omitted (Ara's neutral value
   is zero when no modifier is present).
2. Generate a second body with one modifier set to -1 or +1. Keep the base
   profile, topology/detail, skeleton, anatomy and export settings unchanged.
3. Run `tools/blender/build_ara_shape_key_library.py` with the base and each
   variant. For a bipolar slider, generate both directions.
4. The tool verifies the skin mesh names and vertex correspondence. It refuses
   unproven vertex matches.
5. The resulting keys are named
   `ara_modifier__<normalised-slider-id>__negative/positive`.
6. Generate the canonical garment against the neutral base body. Run
   `tools/blender/attach_ara_character_garment.py` against that same body.
   Its existing shape-key transfer automatically gives the garment the same
   detailed modifier keys.
7. The runtime reads the original Ara modifier IDs and applies the signed
   values to both body and attached garments.

## Important limits

- Do not generate one deployed garment GLB per companion/NPC as the final
  architecture. Per-wearer builds may still be used for diagnostics and
  comparison.
- Do not globally scale a garment to imitate body changes.
- Do not alter or overwrite Wren's established shared bikini assets during
  this work.
- The committed canonical body GLBs are anatomy-integrated but do not yet contain the complete reusable Ara morph library. The staged canonical garments therefore establish the neutral fit only; do not switch runtime assets until the body morph library has been built, transferred, and visually checked.
- The generic macro blockouts do not yet cover Ara's full macro lattice:
  gender, age, ethnicity, muscle, weight, height, proportions, breast size and
  firmness need a separately generated and validated target set.
- The current script builds named shape keys from explicit variant GLBs; it
  does not generate those variants automatically. The next stage is to
  automate the controlled Ara variant matrix and produce canonical body +
  garment review renders.
