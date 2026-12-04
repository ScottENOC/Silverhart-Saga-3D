# Camp prop assets

## Selected CC0 assets

- **Backpack:** [Tevy — Canvas Backpack with Bedroll](https://tevy.dev/models/canvas-backpack-bedroll), pinned v1 GLB. CC0 1.0. Expected project path: `art/environment/camp/canvas_backpack_bedroll.glb`. Dimensions reported by the author: 0.44 × 0.56 × 0.30 m; LOD0 is 7,160 triangles.
- **Cookware:** [Polytus — Cookware](https://polytus.itch.io/cookware), GLB pack. CC0. Place the downloaded GLBs in `art/environment/camp/cookware/`; the camp presentation selects the first filename containing `skillet` or `frying`.

The downloader/import helper is `python tools/import-camp-assets.py`. It fetches the pinned Tevy backpack. Download `Cookware-glb.zip` from the Polytus itch.io page (choose **“No thanks, just take me to the downloads”**) and pass its path as `--cookware-zip`.

Example:

```bash
python tools/import-camp-assets.py --cookware-zip ~/Downloads/Cookware-glb.zip
```

Open the project in Godot after the download so the editor imports the GLBs. Keep these source and licence records with the assets. Both sources publish the models as CC0 1.0.

## Runtime fallback

Before the external files are installed, the camp presenter keeps its simple procedural fallback so the camp remains usable. Once the GLBs exist at the paths above, they are loaded automatically: the real canvas backpack replaces the box-built rucksack, and a matching cookware GLB replaces the temporary pan. Food ingredients remain procedural until a visually compatible food prop is selected.
