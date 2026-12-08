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

## Canvas ridge tent

- **Canvas Ridge Tent:** vinish.dev, [Free Tent and Canopy 3D Models](https://vinish.dev/free-3d-models/tents-and-canopies), direct GLB: `https://vinish-models.pages.dev/tents-and-canopies/canvas-ridge-tent.glb`. CC BY 4.0; commercial use is permitted with attribution. Published dimensions 3.95 × 4.65 × 1.93 m; 4,772 triangles; 385 KB. Project path: `art/environment/camp/canvas_ridge_tent.glb`.
- The model has an open, tied-back entrance, canvas panels, wooden ridge supports and guy ropes. It is used with the game's existing authoritative bedroll positions rather than replacing the sleeping-position system.
- Required credit: **Canvas Ridge Tent** by vinish.dev (https://vinish.dev/free-3d-models/), CC BY 4.0.
