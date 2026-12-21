# World-wide character catalogue — 134 canonical identities

Snapshot of the 134 canonical Ara character identities assembled by `Campaign2CharacterDefinitionRegistry` on `dev`. This is a cross-system catalogue, **not** a village-specific character or spawn list. It does not alter the unified character-loading or world-population systems.

## Status rules

- Home/region, recruitment/encounter conditions and world-map visibility are marked **Not authored** unless explicit source fields provide them. A current placement is not assumed to be a home.
- Current placement combines direct source positions from settlement definitions, multi-storey location actors, campaign-owned placements and the authored opening-world placement metadata. It is not a replacement for the runtime world registry; rows without a direct source position need reconciliation against the unified placement registry.
- **Dedicated character GLB** means an individual model file is present. **Shared Ara body GLB** means the common male/female Ara body is used, selected by CharacterState presentation.
- **Manifest + starting_outfit.tscn present; acceptance unverified** means both prebake artifacts are committed on `dev`. This is not visual or fit acceptance.
- This `dev` snapshot contains 21 character-specific prebake manifests. Reyna's legacy `reyna_fletcher` placement/profile is consolidated under `companion_reyna_fletcher`; the Farmstead placement is retained and the old dialogue route remains unchanged. That is separate from the ongoing workflow's 133/135 result.

## Source

Built from the current registry inputs: settlement character definitions, supplemental named NPC profiles, and the Hollowmere Ara character manifest (excluding the player avatar). Monster-backed profiles are excluded. Stable-ID aliases are applied from `Campaign2CharacterDefinitionRegistry`. Reyna's old character ID is now a compatibility alias only; it is not a second registered character.

The table is an audit snapshot to help consolidate identity, world placement, model and garment data into one canonical catalogue. Update it from shared registries and asset manifests, not from village-specific spawn lists.
