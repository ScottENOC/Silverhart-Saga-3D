#!/usr/bin/env python3
"""Validate Campaign 2 authored NPC placement and residential capacity data.

This is an authoring-data audit only. It does not create or mutate campaign state,
and it deliberately does not define a save-file schema.
Run from the repository root:
    python tools/campaign2_npc_housing_audit.py
"""
from __future__ import annotations

import argparse
import json
import re
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path
from typing import Any

SETTLEMENTS_PATH = Path("data/world/campaign2_settlement_layouts.json")
MULTISTORY_PATH = Path("data/world/campaign2_multistory_locations.json")
CAMPAIGN_PLACEMENTS_PATH = Path("data/campaign/campaign2_named_npc_placements.json")
RESIDENCE_REGISTER_PATH = Path("data/campaign/campaign2_household_residences.json")
CHARACTER_PROFILES_PATH = Path("data/characters/campaign2_named_npc_profiles.json")
HOLLOWMERE_NPC_MANIFEST_PATH = Path("data/characters/hollowmere_npcs.json")
HOLLOWMERE_PLACEMENTS_PATH = Path("data/settlements/hollowmere/placements.gd")
LEGACY_NPC_ROSTER_PATH = Path("data/characters/legacy_named_npcs.json")
BED_CAPACITY = {"single": 1, "double": 2, "bunk": 2}
STABLE_ID = re.compile(r"^[a-z][a-z0-9_]*$")


def read_object(path: Path) -> dict[str, Any]:
    with path.open(encoding="utf-8") as handle:
        value = json.load(handle)
    if not isinstance(value, dict):
        raise ValueError(f"Expected a JSON object: {path}")
    return value


def _stable_id(value: Any) -> bool:
    return isinstance(value, str) and STABLE_ID.fullmatch(value) is not None


def _array(value: Any, label: str, errors: list[str]) -> list[dict[str, Any]]:
    if not isinstance(value, list):
        errors.append(f"{label} must be an array.")
        return []
    records: list[dict[str, Any]] = []
    for index, item in enumerate(value):
        if not isinstance(item, dict):
            errors.append(f"{label}[{index}] must be an object.")
        else:
            records.append(item)
    return records


def audit_data(
    settlements_data: dict[str, Any],
    multistory_data: dict[str, Any],
    campaign_placements_data: dict[str, Any],
    residence_data: dict[str, Any] | None = None,
    character_profiles_data: dict[str, Any] | None = None,
    hollowmere_npcs_data: dict[str, Any] | None = None,
    hollowmere_start_models: set[str] | None = None,
    legacy_roster_data: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Return a deterministic report; only structural defects are errors."""
    errors: list[str] = []
    actor_sources: dict[str, dict[str, dict[str, Any]]] = {
        "settlement": {},
        "multistory": {},
        "campaign": {},
    }
    actor_names: dict[str, str] = {}
    actor_bed_assignments: dict[str, str] = {}
    building_ids: set[str] = set()
    location_ids: set[str] = set()
    bed_records: dict[str, dict[str, Any]] = {}

    settlements = _array(settlements_data.get("settlements"), "settlements", errors)
    settlement_npc_rows = 0
    building_rows = 0

    def register_actor(source: str, actor: dict[str, Any], label: str) -> None:
        actor_id = actor.get("id")
        if not _stable_id(actor_id):
            errors.append(f"{label} requires a stable lowercase actor id.")
            return
        if actor_id in actor_sources[source]:
            errors.append(f"{label} duplicates actor id {actor_id} within {source} placements.")
            return
        actor_sources[source][actor_id] = actor
        name = actor.get("name", actor.get("display_name"))
        if isinstance(name, str) and name.strip():
            previous = actor_names.get(actor_id)
            if previous is not None and previous.casefold() != name.strip().casefold():
                errors.append(
                    f"Actor id {actor_id} has conflicting placement names "
                    f"{previous!r} and {name.strip()!r}."
                )
            else:
                actor_names[actor_id] = name.strip()
        character_id = actor.get("character_id")
        if character_id is not None and not _stable_id(character_id):
            errors.append(f"{label} has invalid character_id {character_id!r}.")
        bed_id = actor.get("bed_id")
        if bed_id is not None:
            if not _stable_id(bed_id):
                errors.append(f"{label} has invalid bed_id {bed_id!r}.")
            elif actor_id in actor_bed_assignments and actor_bed_assignments[actor_id] != bed_id:
                errors.append(f"Actor {actor_id} has conflicting bed assignments.")
            else:
                actor_bed_assignments[actor_id] = bed_id
        home_id = actor.get("home_id")
        if home_id is not None and not _stable_id(home_id):
            errors.append(f"{label} has invalid home_id {home_id!r}.")

    for settlement_index, settlement in enumerate(settlements):
        settlement_id = settlement.get("id", f"settlement[{settlement_index}]")
        for building_index, building in enumerate(_array(
            settlement.get("buildings", []), f"{settlement_id}.buildings", errors
        )):
            building_rows += 1
            building_id = building.get("id")
            if not _stable_id(building_id):
                errors.append(f"{settlement_id}.buildings[{building_index}] requires a stable id.")
            elif building_id in building_ids:
                errors.append(f"Duplicate authored building id {building_id}.")
            else:
                building_ids.add(building_id)
        npcs = _array(settlement.get("npcs", []), f"{settlement_id}.npcs", errors)
        for npc_index, npc in enumerate(npcs):
            settlement_npc_rows += 1
            register_actor("settlement", npc, f"{settlement_id}.npcs[{npc_index}]")

    locations = _array(multistory_data.get("locations"), "multistory locations", errors)
    multi_actor_rows = 0
    bed_rows = 0
    nominal_sleeping_places = 0
    bed_capacity_by_location: Counter[str] = Counter()

    for location_index, location in enumerate(locations):
        location_id = location.get("id")
        if not _stable_id(location_id):
            errors.append(f"multistory locations[{location_index}] requires a stable id.")
            location_id = f"invalid_location_{location_index}"
        elif location_id in location_ids:
            errors.append(f"Duplicate multi-story location id {location_id}.")
        location_ids.add(location_id)
        floors = _array(location.get("floors", []), f"{location_id}.floors", errors)
        for floor_index, floor in enumerate(floors):
            floor_number = floor.get("floor")
            if not isinstance(floor_number, int):
                errors.append(f"{location_id}.floors[{floor_index}].floor must be an integer.")
            for actor_index, actor in enumerate(_array(
                floor.get("actors", []), f"{location_id}.floor[{floor_number}].actors", errors
            )):
                multi_actor_rows += 1
                register_actor(
                    "multistory", actor,
                    f"{location_id}.floor[{floor_number}].actors[{actor_index}]",
                )
            for object_index, obj in enumerate(_array(
                floor.get("tile_objects", []),
                f"{location_id}.floor[{floor_number}].tile_objects", errors
            )):
                if obj.get("type") != "bed":
                    continue
                bed_rows += 1
                bed_id = obj.get("id")
                if not _stable_id(bed_id):
                    errors.append(
                        f"{location_id}.floor[{floor_number}].tile_objects[{object_index}] "
                        "requires a stable bed id."
                    )
                    continue
                if bed_id in bed_records:
                    errors.append(f"Duplicate authored bed id {bed_id}.")
                    continue
                bed_type = obj.get("bed_type", "single")
                if bed_type not in BED_CAPACITY:
                    errors.append(f"Bed {bed_id} has unsupported bed_type {bed_type!r}.")
                    continue
                position = obj.get("position")
                if not (
                    isinstance(position, dict)
                    and isinstance(position.get("q"), int)
                    and isinstance(position.get("r"), int)
                ):
                    errors.append(f"Bed {bed_id} requires integer axial q/r position.")
                capacity = BED_CAPACITY[bed_type]
                bed_records[bed_id] = {
                    "id": bed_id,
                    "location_id": location_id,
                    "floor": floor_number,
                    "bed_type": bed_type,
                    "capacity": capacity,
                }
                nominal_sleeping_places += capacity
                bed_capacity_by_location[location_id] += capacity

    campaign_placements = _array(
        campaign_placements_data.get("placements"), "campaign placements", errors
    )
    campaign_actor_rows = 0
    for placement_index, placement in enumerate(campaign_placements):
        location_id = placement.get("location_id")
        if not _stable_id(location_id):
            errors.append(f"campaign placements[{placement_index}] requires a stable location_id.")
        floor_number = placement.get("floor")
        if not isinstance(floor_number, int):
            errors.append(f"campaign placements[{placement_index}].floor must be an integer.")
        for actor_index, actor in enumerate(_array(
            placement.get("actors", []), f"campaign placements[{placement_index}].actors", errors
        )):
            campaign_actor_rows += 1
            register_actor(
                "campaign", actor,
                f"campaign placements[{placement_index}].actors[{actor_index}]",
            )

    # Residence assignments are authored separately from scene placement.
    # Validate them against the same canonical building IDs without copying
    # housing data into settlement or multi-story presentation records.
    residence_data = residence_data or {"residents": [], "households": [], "vacant_dwellings": []}
    residents = _array(residence_data.get("residents", []), "residence register residents", errors)
    households = _array(residence_data.get("households", []), "residence register households", errors)
    residents_by_id: dict[str, dict[str, Any]] = {}
    resident_home_assignment_count = 0
    resident_household_assignment_count = 0
    resident_todo_home_count = 0
    resident_bed_assignment_count = 0
    resident_family_relationship_count = 0
    resident_schedule_count = 0

    for resident_index, resident in enumerate(residents):
        label = f"residence register residents[{resident_index}]"
        character_id = resident.get("character_id")
        if not _stable_id(character_id):
            errors.append(f"{label} requires a stable character_id.")
            continue
        if character_id in residents_by_id:
            errors.append(f"Residence register duplicates resident {character_id}.")
            continue
        residents_by_id[character_id] = resident
        status = resident.get("housing_status")
        if status not in {"housed", "todo_build_home"}:
            errors.append(f"Resident {character_id} has unsupported housing_status {status!r}.")
        home_id = resident.get("home_id")
        if status == "housed" and home_id is None:
            errors.append(f"Resident {character_id} is housed but has no home_id.")
        if status == "todo_build_home" and home_id is not None:
            errors.append(f"Resident {character_id} is todo_build_home but already has home_id {home_id}.")
        if home_id is not None:
            if not _stable_id(home_id):
                errors.append(f"Resident {character_id} has invalid home_id {home_id!r}.")
            elif home_id not in building_ids:
                errors.append(f"Resident {character_id} references unknown home_id {home_id}.")
            else:
                resident_home_assignment_count += 1
        household_id = resident.get("household_id")
        if household_id is not None:
            if not _stable_id(household_id):
                errors.append(f"Resident {character_id} has invalid household_id {household_id!r}.")
            else:
                resident_household_assignment_count += 1
        if status == "todo_build_home":
            resident_todo_home_count += 1
        bed_id = resident.get("bed_id")
        if bed_id is not None:
            resident_bed_assignment_count += 1
            if not _stable_id(bed_id):
                errors.append(f"Resident {character_id} has invalid bed_id {bed_id!r}.")
            elif bed_id not in bed_records:
                errors.append(f"Resident {character_id} references unknown bed id {bed_id}.")
            elif character_id in actor_bed_assignments and actor_bed_assignments[character_id] != bed_id:
                errors.append(f"Resident {character_id} has conflicting bed assignments.")
            else:
                actor_bed_assignments[character_id] = bed_id
        relationships = resident.get("relationships")
        if relationships not in (None, [], {}):
            resident_family_relationship_count += 1
        schedule = resident.get("schedule")
        if resident.get("schedule_id") is not None or schedule not in (None, [], {}):
            resident_schedule_count += 1

    household_ids: set[str] = set()
    for household_index, household in enumerate(households):
        label = f"residence register households[{household_index}]"
        household_id = household.get("id")
        if not _stable_id(household_id):
            errors.append(f"{label} requires a stable id.")
            continue
        if household_id in household_ids:
            errors.append(f"Residence register duplicates household {household_id}.")
            continue
        household_ids.add(household_id)
        home_id = household.get("home_id")
        if not _stable_id(home_id):
            errors.append(f"Household {household_id} requires a stable home_id.")
        elif home_id not in building_ids:
            errors.append(f"Household {household_id} references unknown home_id {home_id}.")
        member_ids = household.get("resident_ids", [])
        if not isinstance(member_ids, list):
            errors.append(f"Household {household_id} resident_ids must be an array.")
            continue
        if any(not isinstance(resident_id, str) or not _stable_id(resident_id) for resident_id in member_ids):
            errors.append(f"Household {household_id} has invalid resident_ids.")
            continue
        if len(member_ids) != len(set(member_ids)):
            errors.append(f"Household {household_id} has duplicate resident_ids.")
        for resident_id in member_ids:
            resident = residents_by_id.get(resident_id)
            if resident is None:
                errors.append(f"Household {household_id} references unknown resident {resident_id}.")
                continue
            if resident.get("household_id") != household_id:
                errors.append(f"Resident {resident_id} does not point back to household {household_id}.")
            if resident.get("home_id") != home_id:
                errors.append(f"Resident {resident_id} and household {household_id} have different home_ids.")

    for resident_id, resident in residents_by_id.items():
        household_id = resident.get("household_id")
        if household_id is not None and household_id not in household_ids:
            errors.append(f"Resident {resident_id} references unknown household_id {household_id}.")

    vacant_dwellings = residence_data.get("vacant_dwellings", [])
    if not isinstance(vacant_dwellings, list):
        errors.append("Residence register vacant_dwellings must be an array.")
        vacant_dwellings = []
    assigned_home_ids = {
        resident.get("home_id") for resident in residents_by_id.values()
        if isinstance(resident.get("home_id"), str)
    } | {
        household.get("home_id") for household in households
        if isinstance(household.get("home_id"), str)
    }
    for vacant_home_id in vacant_dwellings:
        if not _stable_id(vacant_home_id):
            errors.append(f"Vacant dwelling has invalid building id {vacant_home_id!r}.")
        elif vacant_home_id not in building_ids:
            errors.append(f"Vacant dwelling references unknown home_id {vacant_home_id}.")
        elif vacant_home_id in assigned_home_ids:
            errors.append(f"Vacant dwelling {vacant_home_id} is also assigned to a resident.")

    # Cross-check residence IDs against the actual profile and placement sources.
    # Legacy-roster-only names are reported separately: they are not yet runtime profiles.
    character_profiles_data = character_profiles_data or {"characters": []}
    hollowmere_npcs_data = hollowmere_npcs_data or {"characters": []}
    legacy_roster_data = legacy_roster_data or {"named_npcs": []}
    hollowmere_start_models = hollowmere_start_models or set()
    runtime_definition_ids: set[str] = set()
    for profile in _array(character_profiles_data.get("characters", []), "named character profiles", errors):
        profile_id = profile.get("id")
        if _stable_id(profile_id):
            runtime_definition_ids.add(profile_id)
    for settlement in _array(settlements_data.get("settlements", []), "settlements", errors):
        for npc in _array(settlement.get("npcs", []), f"settlement {settlement.get('id', '<unknown>')} npcs", errors):
            npc_id = npc.get("id")
            if _stable_id(npc_id):
                runtime_definition_ids.add(npc_id)
    hollowmere_game_ids: set[str] = set()
    hollowmere_placed_ids: set[str] = set()
    for character in _array(hollowmere_npcs_data.get("characters", []), "Hollowmere NPC manifest", errors):
        game_id = character.get("game_id", character.get("id"))
        if _stable_id(game_id):
            hollowmere_game_ids.add(game_id)
            if character.get("id") in hollowmere_start_models:
                hollowmere_placed_ids.add(game_id)
    runtime_definition_ids.update(hollowmere_game_ids)
    legacy_roster_ids = {
        npc.get("id")
        for npc in _array(legacy_roster_data.get("named_npcs", []), "legacy named NPC roster", errors)
        if _stable_id(npc.get("id")) and npc.get("residence_evidence")
    }
    placed_actor_ids = set().union(*(set(records) for records in actor_sources.values())) | hollowmere_placed_ids
    resident_ids = set(residents_by_id)
    resident_definition_count = len(resident_ids & runtime_definition_ids)
    resident_legacy_only_count = len(resident_ids & (legacy_roster_ids - runtime_definition_ids))
    resident_missing_definition_count = len(resident_ids - runtime_definition_ids - legacy_roster_ids)
    resident_world_placement_count = len(resident_ids & placed_actor_ids)
    resident_missing_world_placement_count = len(resident_ids - placed_actor_ids)
    resident_profile_only_count = len((resident_ids & runtime_definition_ids) - placed_actor_ids)
    resident_legacy_only_unplaced_count = len((resident_ids & legacy_roster_ids) - runtime_definition_ids - placed_actor_ids)

    for actor_id, bed_id in actor_bed_assignments.items():
        if bed_id not in bed_records:
            errors.append(f"Actor {actor_id} references unknown bed id {bed_id}.")
    occupants_by_bed: Counter[str] = Counter(actor_bed_assignments.values())
    for bed_id, occupant_count in occupants_by_bed.items():
        capacity = int(bed_records.get(bed_id, {}).get("capacity", 0))
        if capacity and occupant_count > capacity:
            errors.append(
                f"Bed {bed_id} has {occupant_count} assigned actors but capacity is {capacity}."
            )

    for source, actors in actor_sources.items():
        for actor_id, actor in actors.items():
            home_id = actor.get("home_id")
            if home_id is not None and home_id not in building_ids:
                errors.append(
                    f"Actor {actor_id} references unknown home_id {home_id}; "
                    "home_id must resolve to an authored building id."
                )

    actor_rows = settlement_npc_rows + multi_actor_rows + campaign_actor_rows
    all_actor_ids = set().union(*(set(records) for records in actor_sources.values()))
    source_membership: dict[str, list[str]] = defaultdict(list)
    for source, records in actor_sources.items():
        for actor_id in records:
            source_membership[actor_id].append(source)
    overlaps = {
        actor_id: sources
        for actor_id, sources in sorted(source_membership.items())
        if len(sources) > 1
    }

    placement_home_assignment_count = sum(
        1 for records in actor_sources.values()
        for actor in records.values() if actor.get("home_id") is not None
    )
    placement_household_assignment_count = sum(
        1 for records in actor_sources.values()
        for actor in records.values() if actor.get("household_id") is not None
    )
    home_assignment_count = placement_home_assignment_count + resident_home_assignment_count
    household_assignment_count = placement_household_assignment_count + resident_household_assignment_count
    family_relationship_record_count = sum(
        1 for records in actor_sources.values()
        for actor in records.values()
        if any(actor.get(key) not in (None, [], {}) for key in ("relationships", "family", "parent_id", "child_id", "spouse_id"))
    ) + resident_family_relationship_count
    schedule_record_count = sum(
        1 for records in actor_sources.values()
        for actor in records.values()
        if actor.get("schedule_id") is not None or actor.get("schedule") not in (None, [], {})
    ) + resident_schedule_count

    emberlode_capacity = bed_capacity_by_location.get("emberlode_bunkhouse", 0)
    report = {
        "ok": not errors,
        "errors": errors,
        "summary": {
            "settlement_npc_rows": settlement_npc_rows,
            "multistory_actor_rows": multi_actor_rows,
            "campaign_actor_rows": campaign_actor_rows,
            "placement_actor_rows": actor_rows,
            "unique_placement_actor_ids": len(all_actor_ids),
            "cross_source_actor_overlap_count": len(overlaps),
            "settlement_building_rows": building_rows,
            "bed_object_count": bed_rows,
            "nominal_sleeping_places": nominal_sleeping_places,
            "emberlode_bunkhouse_sleeping_places": emberlode_capacity,
            "authored_home_assignment_rows": home_assignment_count,
            "authored_household_assignment_rows": household_assignment_count,
            "residence_register_resident_rows": len(residents_by_id),
            "resident_home_assignment_rows": resident_home_assignment_count,
            "resident_household_assignment_rows": resident_household_assignment_count,
            "resident_todo_home_rows": resident_todo_home_count,
            "household_definition_rows": len(household_ids),
            "vacant_dwellings_rows": len(vacant_dwellings),
            "resident_runtime_definition_rows": resident_definition_count,
            "resident_legacy_only_rows": resident_legacy_only_count,
            "resident_missing_definition_rows": resident_missing_definition_count,
            "resident_world_placement_rows": resident_world_placement_count,
            "resident_missing_world_placement_rows": resident_missing_world_placement_count,
            "resident_profile_only_unplaced_rows": resident_profile_only_count,
            "resident_legacy_only_unplaced_rows": resident_legacy_only_unplaced_count,
            "authored_family_relationship_record_rows": family_relationship_record_count,
            "authored_placement_schedule_record_rows": schedule_record_count,
            "authored_bed_assignment_rows": len(actor_bed_assignments),
        },
        "cross_source_actor_overlaps": overlaps,
        "bed_capacity_by_location": dict(sorted(bed_capacity_by_location.items())),
        "bed_objects": [bed_records[key] for key in sorted(bed_records)],
        "persistence_boundary": {
            "save_schema_version": 2,
            "save_schema_changed": False,
            "snapshot_section": "campaign_dwellings",
            "simulation_owner": "WorldSimulation.campaign_dwellings",
            "state_owner": "CampaignDwellingState",
            "existing_persisted_fields": [
                "owned", "upgrades", "furniture_inventory", "placed_furniture",
                "residents", "steward_breakfast_day", "steward_supper_day",
                "steward_meals_ready", "next_furniture_instance_id",
            ],
            "schedule_model": (
                "Resident routines are derived by CampaignDwellingState.resident_schedule_for "
                "from each saved resident record; there is no separate schedule table."
            ),
            "reason": (
                "This audit validates shipped authoring data only. Existing player-dwelling "
                "residents already persist through WorldSimulation.campaign_dwellings and "
                "the required campaign_dwellings snapshot section. Do not create a parallel "
                "NPC housing save section. Any expansion to settlement NPC residences must "
                "reuse this state owner where semantics fit, or be explicitly coordinated "
                "with the save-system work across the schema, snapshot builder, restorer, "
                "preflight validation and round-trip tests."
            ),
        },
    }
    return report


def read_hollowmere_start_models(root: Path) -> set[str]:
    source = (root / HOLLOWMERE_PLACEMENTS_PATH).read_text(encoding="utf-8")
    match = re.search(r"const\\s+CHARACTER_STARTS\\s*:=\\s*\\{([\\s\\S]*?)\\n\\}", source)
    if match is None:
        raise ValueError(f"Could not find CHARACTER_STARTS in {HOLLOWMERE_PLACEMENTS_PATH}")
    return set(re.findall(r'"([^"]+)"\\s*:\\s*Vector2i\\(', match.group(1)))


def build_report(root: Path) -> dict[str, Any]:
    return audit_data(
        read_object(root / SETTLEMENTS_PATH),
        read_object(root / MULTISTORY_PATH),
        read_object(root / CAMPAIGN_PLACEMENTS_PATH),
        read_object(root / RESIDENCE_REGISTER_PATH),
        read_object(root / CHARACTER_PROFILES_PATH),
        read_object(root / HOLLOWMERE_NPC_MANIFEST_PATH),
        read_hollowmere_start_models(root),
        read_object(root / LEGACY_NPC_ROSTER_PATH),
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path.cwd())
    parser.add_argument("--json-out", type=Path)
    args = parser.parse_args()
    try:
        report = build_report(args.root)
    except (OSError, json.JSONDecodeError, ValueError) as exc:
        print(f"Campaign 2 NPC housing audit could not read source data: {exc}", file=sys.stderr)
        return 2
    rendered = json.dumps(report, indent=2, ensure_ascii=False) + "\n"
    if args.json_out:
        args.json_out.parent.mkdir(parents=True, exist_ok=True)
        args.json_out.write_text(rendered, encoding="utf-8")
    print(rendered, end="")
    return 0 if report["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
