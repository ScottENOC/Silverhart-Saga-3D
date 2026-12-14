# Campaign 2 Household and Residence Register

**Status:** initial authoring contract; no housing assignments or family relationships are asserted yet.

## Design rule

A residence is a world fact, not a convenient place to store an NPC. Never assign a character to a building merely because it has spare capacity or is nearby. A workplace, guild room, guard post, inn, dungeon or public building is not automatically someone's home.

If the authored world has no sensible home for a persistent character, record `housing_status: "todo_build_home"` and leave `home_id` unset. This is an intentional world-building backlog item, not a failed attempt to reach complete coverage. Use `review_required` where the character's permanence or plausible residence has not yet been established. Use travelling, camping, barracks or institutional statuses only when the character's actual circumstances support them.

Do not infer family, household membership or parentage from surnames, titles, roles, factions, workplaces or map proximity. Relationship records need explicit authored provenance.

## Data contract

The source of truth is `data/campaign/campaign2_household_residences.json`.

- `households` define a stable household identity and its actual home building.
- `residents` map canonical character IDs to a housing status and, where appropriate, a household/home/bed.
- `relationships` are explicit typed links between canonical character IDs and carry a source/provenance note.
- All IDs are stable lowercase identifiers. Never use display names, scene names or hex coordinates as identity.
- A home reference must resolve to a real authored building. A bed reference must resolve to a real sleeping object and remain within its authored capacity.
- A resident may be away from their home; current position and workplace do not change their residence.
- Do not create a parallel save section in this data-only stage. Runtime persistence must be designed with the existing `WorldSimulation.campaign_dwellings` / `CampaignDwellingState` owner and the save/load workstream.

## Children: future-compatible, not currently authored

The game currently has no authored child NPCs. That remains intentional; this register must not create any.

The schema nevertheless supports future child residents without redesign:
- `life_stage` may be `adult` or `child`.
- A household may contain adults and children, with each person represented by their own canonical character ID.
- `relationships` supports directed `parent`, `child`, `guardian` and `ward` links, as well as spouse, sibling and housemate links. Every relationship needs provenance.
- Home and sleeping capacity must be modelled as physical sleeping places, not just rendered bed-object counts. Future children count against the same real household/sleeping-place constraints unless the authored location explicitly provides a different arrangement.
- Do not reserve imaginary child NPCs or populate family links now. When children are authored, add them as ordinary persistent residents with explicit adult/child life stage and authored parent/guardian links.

This makes future multi-generation households possible while keeping the current world child-free.

## Why the initial register is empty

The current placement audit finds 94 placement rows but only 83 distinct placement IDs across three sources, with 11 cross-source overlaps. The roster/profile/placement sources also use different ID namespaces. Those are not yet a verified canonical-character crosswalk. Populating 83 housing records now would risk creating duplicate people or assigning homes to temporary, quest-specific or non-resident actors.

The next authoring pass must reconcile those IDs against the canonical character/profile sources, classify persistent residents separately from transient actors, then add reviewed residence decisions. Until that is done, an empty assignment is more truthful than fabricated housing. This is not a claim that every character lacks a home.

## Required review sequence

1. Reconcile placement IDs to canonical character IDs; resolve all cross-source overlaps explicitly.
2. Classify persistent residents versus quest-only, temporary, travelling and other non-resident actors.
3. For each persistent resident, either assign a plausible authored home or record `todo_build_home`; use `review_required` while the evidence is incomplete.
4. Add household membership and family relationships only where supported by authored sources.
5. Review sleeping-place geometry, access and capacity before assigning beds. Do not fill the Emberlode bunkhouse simply because it has spare capacity.
6. Keep schedules, movement, sleep behaviour and mutable occupancy out of this data-only stage. Coordinate any later persistence changes with the existing save owner.

## Current scope

- No child NPCs are added.
- No NPC home, household, family relationship or bed is invented.
- No map, runtime, save schema or schedule behaviour is changed.
