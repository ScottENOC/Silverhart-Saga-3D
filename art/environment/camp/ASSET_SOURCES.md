# Camp prop assets

## Selected CC0 assets

- **Backpack:** [Tevy — Canvas Backpack with Bedroll](https://tevy.dev/models/canvas-backpack-bedroll), pinned v1 GLB. CC0 1.0. Project path: `art/environment/camp/canvas_backpack_bedroll.glb`. Dimensions reported by the author: 0.44 × 0.56 × 0.30 m; LOD0 is 7,160 triangles.
- **Cookware:** [Innerscene — Cast-iron skillet](https://www.innerscene.com/tools/library/3d-parts/cast-iron-skillet-dd43d836), direct GLB download. CC0 / public domain. Project path: `art/environment/camp/cookware/cast-iron-skillet.glb`. Published dimensions: 0.386 × 0.273 × 0.058 m; textured black seasoned finish, helper handle and long main handle.
- **Optional cookware set:** [Polytus — Cookware](https://polytus.itch.io/cookware), GLB pack, CC0. If preferred, put the downloaded GLBs in `art/environment/camp/cookware/`; the camp presentation selects the first filename containing `skillet` or `frying`.

The importer `python tools/import-camp-assets.py` fetches both the pinned Tevy backpack and the Innerscene cast-iron skillet. It can also import the Polytus ZIP when supplied:

```bash
python tools/import-camp-assets.py --cookware-zip ~/Downloads/Cookware-glb.zip
```

Open the project in Godot after the download so the editor imports the GLBs. Keep these source and licence records with the assets. The selected backpack, skillet and optional Polytus pack are published as CC0.

## Godot compatibility conversion

The Tevy source GLB uses `EXT_meshopt_compression` and `KHR_mesh_quantization`, which the project's Godot 4.7.2 import pipeline does not currently support. Keep the source licence and source URL above, but convert the downloaded file before committing it:

- `tools/convert-camp-glb.mjs` decodes Meshopt and dequantizes the vertex attributes with glTF-Transform.
- `tools/import-camp-assets.py` installs the pinned converter dependencies and performs this conversion automatically.
- The GitHub import workflow performs the same conversion and validates that the resulting GLB no longer requires either unsupported extension.

The converted game asset remains a GLB and preserves the model's scene, materials and textures; it is not a hand-built replacement.

## Runtime fallback

Before external files are installed, the camp presenter keeps procedural fallback meshes so the camp remains usable. Once the GLBs exist at the paths above, the real canvas backpack replaces the box-built rucksack and the cast-iron skillet replaces the temporary pan. Food ingredients remain procedural until a visually compatible food prop is selected.


## Medieval tent

- **Medieval Tent:** Grab3D Cozy Medieval Kit, pinned model download `https://grab3d.com/dl/medieval-tent/medieval-tent.glb`. CC0 1.0; no attribution required. Published dimensions 5.96 × 5.96 × 3.98 m, 14,832 triangles, 2K base-colour/roughness/metallic/normal textures. Project path: `art/environment/camp/medieval_tent.glb`.
- Import with `python tools/import-camp-tent.py`. The camp presenter loads this GLB when present and retains the established in-game canvas tent as a fallback when it is absent.
- The model includes its own interior bedroll, so the presenter does not overlay a second procedural bedroll inside imported tents. Open-air sleepers continue to receive their normal bedroll props.
