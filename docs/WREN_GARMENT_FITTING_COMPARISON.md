# Wren garment-fitting comparison (research only)

This isolated experiment uses the accepted Wren GLB as the source body. It does not edit Wren, the live Ara garment generator, runtime equipment, or accepted companion assets.

## Current test: deformation plus a briefs prototype

The harness now builds a surface-derived briefs prototype with:
- an explicit waist/hip envelope and curved leg-opening boundaries;
- a separate edge-piping curve following the cut boundary;
- a small solidify thickness and bevel for a fabric-like preview;
- two fitting representations built from the same pattern topology.

Both fitting methods now use normals and nearest-surface measurements from the **full Wren body topology**, rather than comparing against only the selected garment patch. This distinction matters: the earlier patch-only clearance calculation was not a valid test of body penetration or float.

The local harness renders each candidate on the visible Wren body from front, side, and back. Headless CI skips EEVEE preview rendering because Blender 5.0.1 can segfault during shutdown after successfully saving all six images; geometry and numeric checks run separately in CI. The successful preview artifact from run 32 is available for visual review.

The two representations are:

1. **Surface extraction** — copy the pattern's body triangles and offset them along the body surface normals.
2. **Barycentric binding** — store three body vertex indices, barycentric weights, and a normal offset for each garment vertex, then reconstruct it from those body triangles.

This is deliberately still a surface-derived prototype. It is not yet an independently authored fabric pattern, sewn garment, cloth simulation, or production-ready briefs model. The silhouette is selected from body topology using explicit pattern boundaries; the current face-level boundary selection may still need refinement to eliminate a faceted cut edge. Boundary piping is now emitted as connected paths instead of hundreds of independent two-point segments. The harness reports both boundary-edge and path counts; small boundary loops still need inspection before the cut lines can be considered final.

## First measured results (accepted Wren)

The first complete numeric run generated 11,464 garment vertices and 22,422 triangles. Both methods maintained a mean nearest-surface distance of approximately 2.43–2.48 mm across neutral and four deformed shapes. However, the signed-normal diagnostic found negative samples in every case (74–224 samples per 11,464 vertices), so neither method currently passes a no-penetration gate. The barycentric method was not consistently superior: it had fewer negative samples for the widened-hip and combined cases, but more for the narrowed-waist case. This is not enough evidence to select a winner.

Visual review also rejects the current pattern as a finished briefs design: its face-selected boundaries are stepped, its crotch follows the body too closely, and the overall silhouette is too broad. This confirms that a fitting method cannot substitute for garment pattern design.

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

1. Reject the current visual pattern as a finished garment; use its render only as a diagnostic for surface coverage and boundary defects.
2. Compare clearance across all four body-shape stress tests; investigate any penetration, excessive float, or method divergence.
3. Replace face-centroid selection with continuous curve clipping, then construct separate front/back/gusset panels with explicit seam allowances and stitched joins. Design coverage and leg openings independently of body-surface fitting.
4. Test actual Ara body morph presets and animation/skin weights.
5. Add and validate body-hide masks so skin does not show through or poke through the garment.
6. Only then connect a validated garment asset to the modular equipment pipeline.

## Scope exclusions

This experiment does not solve the bikini-top fitting problem. It does not change the accepted Wren bikini top, briefs, piercing, body mesh, or runtime catalogue. It must not be merged into \`dev\` as production clothing without the validation gates above.
