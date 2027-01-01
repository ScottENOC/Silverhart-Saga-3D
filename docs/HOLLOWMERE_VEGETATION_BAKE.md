# Hollowmere vegetation bake

## Purpose

The bake exporter records the existing Hollowmere forest and understorey placement
results as deterministic JSON. It is intended to make the current placement set
reviewable and suitable for a later static-data runtime path.

## Current safety boundary

This change does **not** switch the game to baked placements. The live
`WorldSettlementPresenter` continues to generate vegetation through
`WorldVegetationGenerator.generate_hex_grid`. The exporter and runtime now share
`build_hex_grid_placements`, so the exported records use the same candidate,
density, family, jitter, scale, seed, rotation and naming calculations as runtime.

The bake contains placement records, not pre-instantiated scene nodes. The
existing vegetation catalogue remains responsible for loading the GLB variants.
No chunk ownership, settlement footprint, path, stream, farm exclusion, or
3x3 regional streaming behaviour is changed.

## Generate the review artifact

Run from the repository root:

```sh
godot --headless --path . --script res://tools/ci/bake_hollowmere_vegetation.gd
```

The default output is
`build_artifacts/hollowmere_vegetation_placements.json`. An alternate path can
be supplied after Godot's `--` separator as `--output=PATH`.

The JSON includes schema version, settlement ID, hex radius, pass counts,
placement records and a SHA-256 digest of the canonical payload (excluding the
digest field itself). CI uploads the generated JSON as an artifact for inspection.

## Gate before runtime adoption

Do not switch runtime loading to the generated file until all of the following
are true:

1. The bake artifact is generated successfully in CI.
2. Runtime-vs-bake parity tests pass for both forest and understorey placements,
   including stable names, axial cells, family, seed, position, scale and rotation.
3. A before/after Hollowmere overview capture confirms the same visual placement
   and no missing GLB variants.
4. A measured startup comparison demonstrates a benefit. Do not claim a
   performance improvement from the removal of candidate evaluation alone.

The regional wilderness remains separately chunk-generated. Any later bake for
that system must be keyed by chunk and preserve the current 24-hex chunk ownership
and 3x3 streaming window.
