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

## Runtime fallback

Before external files are installed, the camp presenter keeps procedural fallback meshes so the camp remains usable. Once the GLBs exist at the paths above, the real canvas backpack replaces the box-built rucksack and the cast-iron skillet replaces the temporary pan. Food ingredients remain procedural until a visually compatible food prop is selected.
