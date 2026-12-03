# Ara profile-driven body morphs and reusable garments

## Decision

The production source of truth for body shape is the complete Ara character profile, not the six temporary Silverhart blockout sliders.

A character's body is described by:
- Ara's top-level body controls (adult age, muscle, weight, height, proportions, breast size and breast firmness);
- body-affecting entries in `params.modifiers` (for example stomach tone, buttock volume, hip width/depth, shoulder muscle and torso shape);
- any future body controls added to approved companion or player profiles.

Face, head, ear, skin, hair, eye, tattoo and other non-body appearance controls are not garment morphs.

## Evidence from the current project

- `docs/MAKEHUMAN_MORPH_INTEGRATION.md` records that the inspected native Ara GLB had 34 facial-expression/speech blend shapes, not Ara's body sliders.
- `tools/blender/add_body_morphs.py` creates six hand-authored geometric blockouts. These are explicitly temporary prototypes, not the official Ara body morph library.
- Approved companion profiles use additional Ara modifiers. Examples include Wren's hip scale and buttock volume, Dagna's hip/buttock modifiers, Reyna's stomach tone, Mirabel's hip/buttock and shoulder modifiers, and Aldric's torso/shoulder modifiers.
- Companion and Hollowmere body GLBs already contain their approved appearance baked into their geometry. Runtime must not apply the body deformation a second time; it must retain the original profile and apply equivalent morphs to separately attached garments.

## Neutral base profile

The first female morph set uses `character-preview/ara-female-neutral.json`, aligned to the base profile in `tools/build_ara_runtime_local.py`: seed 218, female, age 0.5, neutral muscle/weight/height/proportions/breast size, breast firmness 0.55, and the same ethnicity/detail/rig settings. The profile variants change only one body parameter at a time. This keeps the candidate base aligned with the existing Ara female body rather than using Wren's customised profile as the starting body.

## Intended asset model

One neutral base body per body variant, plus one reusable GLB per garment item.

For the female clothing rollout:
1. Export a neutral Ara female profile with the same seed, detail level, rig and anatomy-processing settings. Pin the exporter to Ara CLI 0.7.4 for every variant.
2. Export low and high Ara states for each supported body parameter, changing exactly one parameter per export.
3. Verify mesh inventory, topology or explicit correspondence IDs before creating any relative shape key. Never infer correspondence from unconstrained nearest vertices.
4. Store those Ara-derived relative morphs on the neutral body.
5. Fit each garment once to that neutral body's actual anatomy.
6. Transfer the body's full set of morph deltas to garment vertices using the existing barycentric surface transfer in `attach_ara_character_garment.py`.
7. At runtime, apply the same profile parameter values to body and garment morph targets. For already-baked companion/NPC bodies, apply the profile only to attached garments.

A low/high pair is used for each parameter around its neutral value. Scalar Ara controls use neutral 0.5 and a 0..1 range, except breast firmness which uses the canonical base value 0.55. Age is constrained to the adult range 25–90 years. Ara body modifiers use neutral 0 and a -1..1 range. Runtime blends the corresponding low or high key according to the character's authored value.

## First supported female body parameter set

Top-level Ara controls:
- `age` (adult range, 25–90 years)
- `muscle`
- `weight`
- `height`
- `proportions`
- `breastSize`
- `breastFirmness`

Body modifiers present in the approved companion profiles:
- `stomach/stomach-tone`
- `buttocks/buttocks-volume`
- `hip/hip-scale-horiz`
- `hip/hip-scale-depth`
- `armslegs/upperarm-shoulder-muscle:decr|incr`

The initial set is deliberately driven by actual body parameters used in the approved profiles. It can be extended as more customised characters or player controls are added.

## Implementation added in this branch

- `prepare_ara_morph_profiles.py` creates a neutral profile and deterministic low/high Ara profile exports for seven top-level controls and five body modifiers (24 variants).
- `build_ara_profile_morphs.py` creates shape keys only after the imported body meshes pass inventory checks and the existing topology/CorrespondenceID correspondence validation.
- `build-ara-profile-morphs.yml` exports the Ara variants, applies the same adult-anatomy pass, builds the candidate body GLB and uploads its report as an artifact.
- `AraCharacterActor` can map the original Ara profile's scalar values and modifier dictionary to the generated `ara_...` shape-key names.
- `CampaignCharacterActorFactory` preserves baked companion/NPC profile parameters for garments without re-deforming the accepted body mesh.

## Deliberate limitations

This branch establishes the morph source, export/build pipeline and runtime parameter mapping. It does not yet replace the existing shared or character-specific garment assets.

The candidate body GLB must pass the Ara export/topology build before any garment is fitted to it. The bikini top and briefs then need one canonical fit to that neutral body, retaining the existing anatomy coverage and piercing-clearance requirements. The skirt must be fitted once to the same base and receive the same transferred morph set.

No character-specific garment should be deleted or bypassed until the shared morph-driven replacement has been built, tested and visually approved. Wren's previously accepted bikini remains the visual reference during that migration.
