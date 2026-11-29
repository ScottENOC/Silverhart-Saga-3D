# Continuous interior overlap audit

Audit scope: the 42 currently eligible, single-room, single-ground-floor interiors in the canonical settlement catalogue, using the same room-cell and perimeter-wall generation rules as `Campaign2MultiStoryFloorMapBuilder`.

## Findings

- **0 floor-to-floor overlaps** between the 42 eligible interior rooms. The current integration batch does not place one room's walkable floor on top of another room's walkable floor.
- **2 room pairs have floor-to-perimeter-wall intersections**:
  - Reddale Inn / Reddale Smithy
  - Silverhart Stables / Silverhart Clothier
- **5 room pairs have perimeter-wall cell intersections**:
  - Reddale Inn / Reddale Smithy
  - Silverhart Stables / Silverhart Clothier
  - Silverhart Dwarven Embassy / Silverhart Outlying House 3
  - Emberlode Foreman's Hall / Emberlode Bunkhouse
  - Reddale Guardhouse / Reddale Inn
- These are boundary-adjacency cases, not overlapping walkable rooms. The two floor/wall cases are a warning that the current perimeter-wall-as-blocked-hex representation is too coarse for adjoining buildings: it can consume a neighbouring room's edge cell. Do not move or shrink either building to hide this. The proper long-term representation is a shared wall edge/face between adjacent walkable cells, emitted once, rather than a blocked hex occupying the neighbouring room.
- A broad exterior-footprint comparison reports one cell shared by Silverhart Corstane Manor and North Cottage 1 at `(36,-506)`. This is **not yet a confirmed mesh collision**. Corstane Manor is explicitly marked `geometry_incomplete`; the original Hex-crpg source carves it and then shifts its west wall inward by one column, so the simple symmetric `half_q/half_r` footprint in the catalogue does not represent its final asymmetric footprint. Do not shrink North Cottage or Corstane based on this bounding-footprint result. First encode the source-authored asymmetric Corstane footprint/door geometry in the building data.
- The audit uses authored axial floor masks, not rendered mesh bounds. It does not certify roof overhangs, wall thickness, furniture placement, collision shapes, or neighbouring terrain/road props.

## Resolution policy

1. Keep the current authored building centres and room dimensions where the walkable floor masks do not overlap.
2. Treat shared perimeter intersections as a wall-edge modelling problem, not an instruction to shrink a building.
3. Resolve Corstane's asymmetric footprint from its original source geometry before integrating that interior.
4. Extend this audit to multi-room compounds and multi-storey sites before those are batch-integrated.
5. Add rendered-mesh and collision-bound checks when the generic 3D interior presenter is connected to the regional building stream.

## Automated regression

`tests/test_campaign2_continuous_interior_overlap_audit.gd` builds the eligible floor masks through the production floor-map builder and fails if two distinct eligible interiors claim the same walkable hex. It also reports the known shared perimeter cases so they remain visible during future layout changes.
