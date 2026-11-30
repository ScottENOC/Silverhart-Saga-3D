# World Map 1.0 — spatial scope and acceptance

**Target:** Silverhart Saga 3D, Campaign 2 (Hollowmere opening)  
**Source reference:** Hex-crpg Campaign 2 at `4de96f16889d43cae91e03832c8eb1c1b4b00e42`  
**Purpose:** Define the spatial-content threshold for a first explorable world milestone. This is not a claim that the world is permanently complete.

## Active 1.0 work

### 1. Interior entrances and returns
- Every playable single-floor interior has an explicit stable-ID join from its exterior/site to its destination floor and interior threshold.
- Ordinary buildings are physically continuous: the player walks through the actual doorway and can walk back out. No teleport-door interaction is reintroduced.
- Exterior approach, threshold, interior landing and return path are authored/validated, including one-hex connector offsets where source geometry requires them.
- Multi-floor stair links are reciprocal, share the same authored shaft coordinate and preserve the character's location/floor state.
- Natural cave entrances and special tunnel networks use explicit source-backed transition contracts and return anchors. Fast-travel between the source's three tunnel junctions is an intentional network exception.

### 2. Player cottage and field construction
- Preserve the source plot location and road approach.
- Support a base cottage and a larger upgrade as distinct spatial states with stable building identity.
- Preserve the bed, fireplace and storage fixture positions.
- Preserve the player field's bounds, fenceable perimeter, livestock area and plantable orchard/fruit-tree spaces.
- Keep the field and cottage extensible: storage, water, food production, fuel/heat and future workspaces are facilities with stable IDs, not hard-coded mesh details.

### 3. Meaningful physical objects
- Reconcile source-authored doors, stairs, ladders, journals, ledgers, evidence, altars, ore, siege objects, signs, storage and resource nodes by purpose and stable identity.
- Confirm important objects are physically placed, reachable where appropriate and represented in the correct world/floor coordinate frame.
- Preserve dynamic state separately from presentation: door state, secret discovery, container contents, resource depletion and object ownership must not be stored only in meshes.
- Decorative vegetation, rocks, generic furniture density and procedural clutter are not counted as lost content where equivalent 3D presentation exists.

## Survival-system design constraints (future, not 1.0 mechanics)

The map should make later carrying capacity, food, warmth, water and consumable requirements possible without implementing them now.

- Storage is a separate container/inventory with a stable owner and location ID. The home chest may provide a safe place to unload carried goods; its eventual capacity policy is a gameplay decision, not a mesh property.
- A water facility anchor can later host a well, spring connection, rain barrel or cistern.
- Fields are persistent cultivation plots. Crops, harvest yields and regrowth belong to simulation data; crop rows are visual presentation only.
- Livestock and orchard trees have stable world identities and state.
- A fireplace/hearth is a heat source; a fuel-storage point can be added without changing the cottage footprint.
- Arrows, food, fuel, water and gathered resources remain inventory/resource records. Their world pickups or storage locations have stable IDs.

## Explicitly deferred beyond World Map 1.0

- Kragmoor's surface/site entrance work and any further Kragmoor-specific spatial reconciliation.
- All unresolved Silverhart spatial work: the remaining palace/barracks interior work, Corstane Manor, Builder House, three numbered outlying houses, and the two Silverhart secret-tunnel entry links. Already-portable Silverhart city geography, completed buildings and existing interiors remain as they are; no new Silverhart work is assigned to World Map 1.0.

These are not deleted or declared complete. They remain recorded as deferred work and are not required before the player can explore the current world.

## Definition of done

World Map 1.0 is ready when the three active work tracks above have source-backed spatial data, shared runtime ownership, regression tests for their critical invariants, and no known missing major map feature within the chosen scope. Visual exploration is then used to identify new defects and improvements rather than to reopen deferred regions by default.
