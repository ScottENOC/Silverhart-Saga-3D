# Native Ara top and dress builder

The native top builder constructs a fitted garment from the wearer's current Ara body surface. It uses the same coordinate model, horizontal convex-hull sampling, ring lofting, barycentric skin transfer and mesh assembly as the existing native skirt/runtime path. It does not use a cached garment GLB.

## Runtime sequence

1. Assemble the current wearer's body surfaces with `AraRuntimeBodySurfaceAssembler`.
2. Create an `AraRuntimeBody` from the returned `surface`.
3. Call `AraRuntimeTopBuilder.build(body, params)`.
4. Transfer skin weights with `AraRuntimeSkinning.transfer_runtime_skin_weights(parts, surface.skin_source, spatial_cache)`.
5. Assemble each part with `AraRuntimeMeshAssembler.build_part` and attach through `AraRuntimeGarmentMeshAdapter`.

The returned `parts` each contain a PolyMesh, `skin_at` lookup positions and a stable `source_garment` identifier.

## Controls

All lengths are user-facing centimetres; Ara geometry coordinates are decimetres.

| Control | Range | Effect |
|---|---:|---|
| Sleeve length | 0–1.6 | No sleeve, short sleeve, or extended sleeve along the upper/lower arm path |
| Sleeve ease | 0–2 cm | Adds clearance around the arm |
| Sleeve flare | 0–1 | Widens the sleeve towards its open end |
| Armhole size | 0–1 | Reserved fit control; retained in normalized params for future armhole shaping |
| Hem length | 25–120 cm | Controls shirt/tunic/dress length |
| Hem curve / tilt | -1–1 | Applies a gentle shaped or asymmetric hem |
| Hem width | 1–1.8 | Widens the lower silhouette |
| Looseness | 0–2 cm | Adds fabric ease |
| Flare start / curve | 0–1 / 0.25–3 | Controls where and how the lower silhouette flares |
| Fabric stretch | 0–1 | Reduces ease for stretch fabrics |
| Neckline | round, scoop, V, square, boat | Selects the top-edge profile |
| Neckline depth / width | 0–25 cm / 0.25–1 | Adjusts front opening depth and width |
| Back neckline depth | 0–20 cm | Adjusts the rear top edge |

## Current limitations

This is the first native torso-and-sleeve loft implementation, not a complete tailoring pattern system. Neckline shaping is applied to the upper edge of the loft; armhole shaping is currently a retained parameter and needs a dedicated cut/clip operation. Collar stands, plackets, darts, seams, lining, and layered fabric collision are not generated here. Sleeve geometry is sampled from the wearer's A-pose arm surfaces. Fit and penetration must be checked on live Wren and at least one differently shaped body before production use.
