# Parametric skirt

The skirt generator is selected for all `--garment skirt` builds. It creates cross-section rings from the wearer's body, then opens them toward the designed hem. The body GLB is never modified.

| Flag | Meaning | Default |
|---|---|---:|
| `--skirt-top` (0–1) | Waist height between the hip-based low and upper waist range | 0.5 |
| `--skirt-length-cm` (8–120) | Length down from the waist; clamped to keep the hem within 8 cm below the ankle | 45 |
| `--skirt-hem-width-ratio` | Hem width as a multiple of the wearer's measured hip width | 1.12 |
| `--skirt-hem-depth-ratio` | Front/back radius divided by lateral radius at the hem | 0.9 |
| `--skirt-flare-start` (0–1) | Fraction of the length where the skirt starts opening out | 0 |
| `--skirt-flare-curve` | Controls how progressively the skirt opens toward the hem | 1.1 |
| `--skirt-profile` | Explicit comma-separated `u:m` profile; overrides flare start/curve | none |
| `--skirt-looseness` (0–1) | 0 follows the body; 1 tents over small features | 0.2 |
| `--skirt-ease-cm` | Clearance over the body below the waist | 0.35 |
| `--skirt-over briefs|none` | Whether to clear the skirt over a fitted brief mesh | briefs |
| `--skirt-slit-left/right/front/back` | Slit height above the hem, in cm | none |
| `--skirt-slit-width-cm` | Opening width at the hem | 8 |
| `--opacity` (0–1) | Fabric and waistband opacity | 1 |
| `--color` / `--accent` | Fabric and waistband colours | dark / accent |

## Pipeline

For female NPCs and companions, the build order is briefs, skirt, then top. The skirt OBJ is first cleared against the body, then cleared twice against the actual fitted briefs OBJ. `check_pair.py` fails the build if any nearby skirt vertex remains within 0.5 mm of the briefs along the local body normal. The briefs OBJ hash is included in the skirt cache key, so changing brief fit forces a skirt rebuild.

For wearers without briefs, use `--skirt-over none`; the skirt uses skin clearance instead.

## Known limits

Skirts currently use plain colour rather than the 31 game fabric textures. Slit edges are not hemmed and skirts do not have cloth physics.
