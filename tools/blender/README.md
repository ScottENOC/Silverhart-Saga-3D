# Blender character finishing tools

These scripts run in Blender's background Python environment against exported GLB assets.

## Inspect a generated character

```bash
blender --background --python tools/blender/inspect_character.py -- --input character.glb --output-dir /tmp/character-review
```

The script imports the GLB, reports mesh/material/armature statistics, and renders front, side, rear and three-quarter review images. It is deliberately non-destructive.

## Adult anatomical finishing

`add_adult_anatomy.py` is a geometry-blockout utility for adult character assets. It adds a separate, clearly named anatomy mesh group to a copy of the imported model. It is not a substitute for a topology-aware sculpt pass: proportions, attachment, skin transitions and deformation must be reviewed in Blender before treating the result as final.

The anatomy profile is explicit (`female`, `male`, or `none`); the script rejects non-adult metadata. It does not infer anatomy from a character name or body slider. Use it only on adult base bodies, before clothing is fitted. Keep the anatomy meshes in the same armature/deformation workflow as the body before production use.

```bash
blender --background --python tools/blender/add_adult_anatomy.py -- --input adult_base.glb --output adult_base_anatomy.glb --profile female --adult
```

The generated blockout is intended for review and refinement, not sexualised presentation.

## Reusable Ara body and garment morphs

`build_ara_shape_key_library.py` creates relative shape keys from separately
generated Ara body variants. Every variant must use the same base character,
detail level, anatomy options and topology. The tool verifies mesh identity and
vertex correspondence (using exact topology or the dedicated Ara
CorrespondenceID channel); it refuses an unconstrained nearest-vertex guess.

For a detailed Ara modifier, generate the neutral body with that modifier
omitted, then generate one variant with the modifier at -1 or +1:

```bash
blender --background --python tools/blender/build_ara_shape_key_library.py -- \
  --base build/ara/neutral.glb \
  --modifier-variant 'cheek/cheek-bones:decr|incr:negative=build/ara/cheek-low.glb' \
  --modifier-variant 'cheek/cheek-bones:decr|incr:positive=build/ara/cheek-high.glb' \
  --output art/characters/ara_runtime/ara_person_female_morphs.glb \
  --report build/ara/morph-library-report.json
```

The resulting shape names are
`ara_modifier__<normalised-slider-id>__negative` and
`ara_modifier__<normalised-slider-id>__positive`. Runtime profiles keep the
original Ara slider IDs and signed -1..1 values. The actor applies the matching
directional key to both the body and every attached garment. The garment
attachment step transfers all source body shape keys by barycentric
interpolation, so garments share the same deformation controls.

This is the detailed-modifier path; it does not claim that the six legacy
`body_*` blockout keys cover Ara's complete macro morph lattice. Macro
parameter targets (including age, gender, ethnicity, breast size/firmness,
muscle, weight, height and proportions) need their own generated target set
and range validation before the generic shared garment assets can replace
wearer-specific fits.

### Macro morph targets

The same builder accepts named `--variant KEY=GLB` inputs for Ara macro
parameters. Use keys `ara_macro__<parameter>__negative` and
`ara_macro__<parameter>__positive`, for example
`ara_macro__breast_size__positive`. Generate each variant from the same
neutral base profile, changing only that one Ara macro parameter. Runtime
profiles express macro parameters on Ara's 0..1 scale; the actor converts the
neutral 0.5 midpoint into the corresponding negative/positive blend-shape
weight. Current wired macro IDs include age, muscle, weight, height,
proportions, breastSize and breastFirmness. Male and female base meshes need
separate shape-key libraries; gender is a base selection, not a deformation
applied across incompatible anatomy.

The profile's original `modifiers` dictionary is passed through unchanged.
Each modifier is clamped to Ara's documented -1..1 range and drives its
matching directional key. The six old `body_*` keys remain compatibility
blockouts and are not the source of truth for detailed character appearance.
