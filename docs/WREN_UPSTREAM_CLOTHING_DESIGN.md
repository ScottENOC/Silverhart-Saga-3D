# Wren upstream garment workflow (research)

This experiment uses the actual third-party **Clothing Design for Blender** add-on by Marcello Morettoni, pinned to upstream commit `86b432238464d88e3d2c5e1cf3fbf693f1e51722`. Upstream project: https://github.com/MarcelloMorettoni/opensew-2

The add-on is fetched at its pinned commit in CI rather than copied or reimplemented in this repository. Its GPL-3.0 licence and upstream authorship remain intact. The workflow uses Blender 5.2.3, matching the add-on's stated/tested Blender 5.2 baseline.

## Actual workflow being exercised

1. Import the accepted Wren GLB and select its main body mesh as the avatar.
2. Use the add-on's own body measurement system and landmark extraction.
3. Draft a parametric garment from its own pattern block (default: skirt).
4. Use its own panel arrangement, sewing relationships and cloth simulation.
5. Weld/finalise the simulated garment using its own finalisation operator.
6. Render front, three-quarter, side and back views; export a separate GLB and a JSON fit report.

This is intentionally not a custom panel generator. It is a direct integration test of the upstream add-on's own workflow on Wren's actual imported body.

## Important caveats

- The add-on's default parametric bottom is a skirt, not briefs. This first pass validates the complete pattern/sew/drape/finalise pipeline before we attempt a briefs-specific block.
- Wren's rig, arm pose, vertex groups and mesh topology may differ from the upstream authors' test avatars. Measurement and skin-weight transfer may therefore need an adapter; that is precisely what this experiment is intended to reveal.
- The generated GLB and preview images are research artifacts only. They do not replace any accepted Wren body or production equipment asset.
- A passing CI build means the real upstream pipeline completed and the required images/GLB/report exist. It does not constitute visual approval. Review the four renders and penetration report before deciding whether to adapt this approach for briefs or bikini components.

## Upstream construction principles

The upstream implementation drafts from body cross-section measurements, arranges 2D pattern pieces around the body, stitches paired pattern edges with cloth sewing springs, welds the paired vertices, lets the fabric settle under gravity and collision, then finalises thickness and transfers skin weights. Its own tests include seam-length checks and post-drape penetration checks. See upstream README and tests for the full method.
