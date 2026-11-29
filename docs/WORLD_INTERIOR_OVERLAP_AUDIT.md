# Continuous interior overlap audit

Audit scope: 42 currently eligible single-room, single-ground-floor interiors, generated through the production floor-map builder.

## Findings

- 0 floor-to-floor overlaps.
- 2 building pairs previously had floor-to-perimeter-wall intersections: Reddale Inn / Reddale Smithy and Silverhart Stables / Silverhart Clothier.
- 5 building pairs have coincident perimeter-wall cells. These are boundary adjacency, not overlapping walkable rooms.
- Corstane Manor's source footprint is asymmetric. Its source builder shifts the west wall one column inward and moves the door to (36,-502). The settlement catalogue now carries the exact explicit floor and wall masks from the multi-storey location definition instead of relying on a symmetric half-width/half-height approximation.

## Generic boundary resolution

`Campaign2BuildingBoundaryResolver` accepts a batch of authored building floor/wall masks. A wall cell occupying another building's walkable floor is converted into a single shared face between the two walkable cells. Coincident wall cells are deduplicated. The resolver returns normalized per-building wall masks and shared boundary geometry; it does not change building centres, dimensions, floor cells, or movement ownership.

The overlap audit feeds its complete eligible batch through this resolver and verifies that the known floor/wall pairs become shared faces rather than blocked neighbour floor cells.

## Remaining validation

The resolver now supplies shared boundary geometry to the generic integration layer, but the 3D building presenter still needs to consume `shared_wall_edges` when emitting wall meshes and collision faces. Roof overhangs, wall thickness, furniture, and neighbouring terrain props also remain outside this axial-mask audit. Multi-room and multi-storey overlap auditing is the next expansion.
