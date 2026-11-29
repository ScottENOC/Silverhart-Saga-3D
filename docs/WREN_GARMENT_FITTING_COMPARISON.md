# Wren garment-fitting comparison (research only)

This isolated experiment uses the accepted Wren GLB as the source body. It does not edit Wren, the live Ara garment generator, runtime equipment, or accepted companion assets.

## Current test: deformation plus a briefs prototype

The harness now builds a surface-derived briefs prototype with:
- an explicit waist/hip envelope and curved leg-opening boundaries;
- a separate edge-piping curve following the cut boundary;
- a small solidify thickness and bevel for a fabric-like preview;
- two fitting representations built from the same pattern topology.

Both fitting methods now use normals and nearest-surface measurements from the **full Wren body topology**, rather than comparing against only the selected garment patch. This distinction matters: the earlier patch-only clearance calculation was not a valid test of body penetration or float.

The harness also renders each candidate on the visible Wren body from front, side, and back. Six PNG previews are included in the workflow artifact.

The two representations are:

1. **Surface extraction** — copy the pattern's body triangles and offset them along the body surface normals.
2. **Barycentric binding** — store three body vertex indices, barycentric weights, and a normal offset for each garment vertex, then reconstruct it from those body triangles.

This is deliberately still a surface-derived prototype. It is not yet an independently authored fabric pattern, sewn garment, cloth simulation, or production-ready briefs model. The silhouette is selected from body topology using explicit pattern boundaries; the current face-level boundary selection may still need refinement to eliminate a faceted cut edge. Boundary piping is now emitted as connected paths instead of hundreds of independent two-point segments. The harness reports both boundary-edge and path counts; small boundary loops still need inspection before the cut lines can be considered final.

## Body-shape stress tests

Four repeatable geometric shape changes are applied to the actual accepted Wren mesh:
- waist narrowed by 8%;
- hips widened by 10%;
- thighs widened by 12%;
- all three changes combined.

For each deformed body, the harness rebuilds the surface normals and measures the resulting garment vertices against the deformed body surface. It records minimum, mean, and maximum surface distance for both fitting methods. These are controlled stress-test deformations, not authored Ara morph presets. The next gate is to run the same tests against actual supported Ara morph outputs once those source presets/GLBs are available.

The neutral-pose report also records the barycentric round-trip error separately from garment-to-body clearance. These are different measurements and must not be conflated.

## Outputs

- \`surface_derived_briefs.glb\`
- \`barycentric_briefs.glb\`
- \`comparison.json\`

Run locally with Blender:

\`\`\`bash
blender --background --python-exit-code 1 \\
  --python tools/blender/compare_wren_garment_fitting.py -- \\
  --input-glb art/characters/companions/wren.glb \\
  --output-dir build/wren-fitting-comparison \\
  --offset-mm 2.5
\`\`\`

## Validation gates before adoption

1. Review the briefs prototype from front, side, and back; confirm waistband and leg openings are clean and coverage is continuous.
2. Compare clearance across all four body-shape stress tests; investigate any penetration, excessive float, or method divergence.
3. Refine the pattern boundaries into smooth cut curves and separate front/back/gusset panels with explicit seam construction.
4. Test actual Ara body morph presets and animation/skin weights.
5. Add and validate body-hide masks so skin does not show through or poke through the garment.
6. Only then connect a validated garment asset to the modular equipment pipeline.

## Scope exclusions

This experiment does not solve the bikini-top fitting problem. It does not change the accepted Wren bikini top, briefs, piercing, body mesh, or runtime catalogue. It must not be merged into \`dev\` as production clothing without the validation gates above.
