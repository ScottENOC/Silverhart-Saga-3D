# Garment fitting integration

The fitted bikini and skirt assets are generated offline from each accepted Ara body. The accepted body GLBs and their skeletons remain unchanged.

## Per-character build order

1. Export the accepted body surface.
2. Cap open loops in a temporary fitting-surface copy.
3. Generate fitted bikini briefs, including rise, front/back coverage, leg-cut and fabric-tension controls.
4. Run body clearance and cloth bridging on the brief OBJ.
5. Generate the parametric skirt from the same accepted body.
6. Run body clearance, then clear the skirt against the actual briefs OBJ twice. The pair validator fails the build if a nearby skirt vertex remains within 0.5 mm of the briefs along the local body normal.
7. Generate the bikini top, attach each garment to the accepted skeleton, and render diagnostic views.

The batch builder generates briefs before skirts and includes the briefs output hash in the skirt cache key. A changed brief fit therefore invalidates and rebuilds the skirt. Wearers without briefs use `--skirt-over none`.

## Runtime

The game loads the per-character skinned GLBs through the existing garment catalogue and equipment slots. No new equipment slot or runtime Blender fitting is introduced.

## Known limits

Skirts currently use plain colour rather than the 31 game fabric textures. Slit edges are not hemmed and skirts do not have cloth physics. Bikini boy-leg hems are not implemented.
