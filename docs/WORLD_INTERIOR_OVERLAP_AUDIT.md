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

## Runtime presentation and remaining validation

The shared settlement feature composer now resolves explicit axial footprint masks as a batch before chunk presentation. It assigns each shared edge to one building, and the generic `WorldBuildingFactory` emits that wall face once. Corstane Manor's exact source floor/wall masks now drive its rendered hex-tile foundation/floor and perimeter wall faces; the source entrance threshold is used for its door presentation. The rectangular shell is not emitted for an explicit-mask building.

This is presentation geometry, not a new physics-collision implementation. Gameplay movement and door blocking continue to be governed by the authoritative simulation map and building/door registry. Roof dimensions remain the existing archetype values and need an in-game fit check against the corrected footprint. Roof overhangs, wall thickness, furniture, and neighbouring terrain props are outside this axial-mask audit. Multi-room and multi-storey overlap auditing is the next expansion.
