# Shared garment morph pipeline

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
- The generic macro blockouts do not yet cover Ara's full macro lattice:
  gender, age, ethnicity, muscle, weight, height, proportions, breast size and
  firmness need a separately generated and validated target set.
- The current script builds named shape keys from explicit variant GLBs; it
  does not generate those variants automatically. The next stage is to
  automate the controlled Ara variant matrix and produce canonical body +
  garment review renders.
