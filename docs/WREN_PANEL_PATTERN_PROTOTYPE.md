# Wren independent panel-pattern prototype (research)

This is a follow-on to PR #553. It is a new experiment branch based on the comparison work and does not change the accepted Wren GLB, runtime clothing catalogue, bikini top, briefs, or piercing.

## What changed

The earlier prototype selected whole body faces by their centroids. Its silhouette inherited the source mesh tessellation, producing visibly stepped edges and an over-wide, body-hugging shape. This experiment instead authors three separate pattern pieces:

- **Front panel:** a continuous waist curve and curved leg-opening curve define coverage in a 2D x/height pattern plane.
- **Back panel:** its own waist and leg-opening curves provide a distinct rear rise.
- **Gusset:** a separate tapered diamond-ended panel projected to the underside of the body.

The front and back panel boundaries are clipped against analytic curves cell-by-cell on a regular pattern grid. The generated panel vertices are then projected to directional front/back body-surface BVHs. The gusset is independently clipped to a tapered envelope and projected to downward-facing body surface. Each panel has its own cutline/stitch-guide curve.

The default sampling grid is 3 mm, surface offset 2.5 mm, and the pattern records a 6 mm seam allowance. The allowance is currently design metadata: it is not yet a folded seam, sewn join, or cloth simulation.

## Validation

GitHub Actions runs Blender against the accepted Wren GLB, checks that the GLB and report exist, and verifies that all three panels have non-trivial geometry and cutline boundaries. A successful CI run proves that the geometry-generation path executes and exports; it does not prove visual quality, no-penetration, fit during animation, or correct garment construction.

## Required review gates

1. Inspect front, side, back, and underside views of the exported prototype. Check that the front/back panels meet the gusset without gaps or overlaps.
2. Check the actual cutline paths and seam allowance placement; the current allowance is recorded but not physically modelled.
3. Measure full-body signed clearance and penetration across the supported Ara morphs, not just the neutral pose.
4. Add body-hide masks and test skin poke-through.
5. Test deformation/skin weights and animation.
6. Only after those gates should this be considered for integration into the modular clothing pipeline.

## Scope boundary

This is a garment-pattern construction experiment, not a production clothing change. It does not alter Wren or resolve bikini-top fitting. Do not merge into `dev` or adopt as runtime clothing without review and the validation gates above.
