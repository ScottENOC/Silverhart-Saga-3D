class_name CampaignDwellingInteriorService
extends RefCounted
## Integrates an owned player cottage into the shared regional map.
## Entry and return are ordinary walking through one authoritative world door;
## this service never creates a private map or teleports the party.

const CONTINUOUS_INTEGRATOR = preload("res://scripts/world/campaign2_continuous_interior_integrator.gd")
const LOCATION_STATE = preload("res://scripts/simulation/campaign2_multistory_location_state.gd")
const HOMESTEAD_LAYOUT = preload("res://data/settlements/hollowmere/player_homestead.gd")
const PRESENTATION_RUNTIME = preload("res://scripts/world/campaign2_multistory_location_runtime.gd")

static func integrate_owned_dwelling(
	simulation: WorldSimulation,
	dwelling_state: CampaignDwellingState,
	dwelling_id: String,
	presentation_parent: Node3D = null
) -> Dictionary:
	if simulation == null or dwelling_state == null or dwelling_id.strip_edges().is_empty():
		return {"ok": false, "reason": "invalid_dwelling_interior_arguments"}
	if dwelling_id != "crossroads_cottage":
		return {"ok": false, "reason": "dwelling_not_in_continuous_cottage_scope"}
	var profile := dwelling_state.camp_profile_for(dwelling_id)
	if profile.is_empty():
		return {"ok": false, "reason": "dwelling_not_owned"}
	var layout_id := String(profile.get("layout_id", ""))
	var upgraded := layout_id == "country_house_three_room"
	if not upgraded and layout_id != "cottage_one_room":
		return {"ok": false, "reason": "unknown_dwelling_layout", "layout_id": layout_id}

	var definition := _cottage_definition(upgraded, layout_id)
	var building := _building_definition(upgraded, layout_id)
	var link := {
		"status": "linked",
		"transition_policy": "physical_continuous_world",
		"building_ids": ["player_cottage"],
		"room_links": [{
			"floor": 0,
			"room_id": "player_cottage_ground_floor_room",
			"origin_offset": {"q": 0, "r": 0}
		}]
	}
	var location_state := LOCATION_STATE.new() as Campaign2MultiStoryLocationState
	var state_result: Dictionary = location_state.configure(definition)
	if not bool(state_result.get("ok", false)):
		return {"ok": false, "reason": "invalid_cottage_location_state", "detail": state_result}
	var integrated: Dictionary = CONTINUOUS_INTEGRATOR.integrate_building(
		simulation, building, link, definition, location_state, true
	)
	if not bool(integrated.get("ok", false)):
		return integrated

	var layout: Dictionary = HOMESTEAD_LAYOUT.COTTAGE_STATES["upgraded" if upgraded else "base"]
	var door_hex: Vector2i = layout.door
	var approach: Vector2i = layout.get("exterior_approach", Vector2i(door_hex.x, door_hex.y + 1))
	var presentation_runtime: Campaign2MultiStoryLocationRuntime = null
	if presentation_parent != null:
		var previous_presentation := presentation_parent.get_node_or_null("PlayerCottageInteriorPresentation")
		if previous_presentation != null:
			previous_presentation.free()
		presentation_runtime = PRESENTATION_RUNTIME.new() as Campaign2MultiStoryLocationRuntime
		presentation_runtime.name = "PlayerCottageInteriorPresentation"
		presentation_runtime.position = HexGrid.axial_to_world(layout.centre, HexGrid.DEFAULT_RADIUS_M)
		presentation_runtime.configure_location(definition)
		presentation_runtime.configure_campaign(simulation, {}, {})
		if presentation_runtime.location_state == null:
			presentation_runtime.free()
			return {"ok": false, "reason": "cottage_presentation_runtime_failed"}
		presentation_parent.add_child(presentation_runtime)
	return {
		"ok": true,
		"building_id": "player_cottage",
		"location_id": String(definition.get("id", "")),
		"layout_id": layout_id,
		"door_id": String(layout.door_id),
		"door_hex": door_hex,
		"exterior_approach": approach,
		"return_anchor": approach,
		"return_policy": "walk_back_through_same_physical_threshold",
		"tile_objects": (definition.floors[0].tile_objects as Array).duplicate(true),
		"presentation_runtime": presentation_runtime,
		"integrator": integrated
	}


static func _cottage_definition(upgraded: bool, layout_id: String) -> Dictionary:
	var state_key := "upgraded" if upgraded else "base"
	var layout: Dictionary = HOMESTEAD_LAYOUT.COTTAGE_STATES[state_key]
	var centre: Vector2i = layout.centre
	var objects: Array[Dictionary] = [{
		"id": String(layout.door_id),
		"type": "door_open",
		"position": _position(layout.door),
		"light_radius": 0
	}]
	for fixture_variant in layout.fixture_anchors:
		if not fixture_variant is Dictionary:
			continue
		var fixture: Dictionary = fixture_variant
		var fixture_kind := String(fixture.get("kind", ""))
		var object_type := "player_bed" if fixture_kind == "bed" else fixture_kind
		objects.append({
			"id": String(fixture.get("id", "")),
			"type": object_type,
			"position": _position(fixture.get("position", centre)),
			"light_radius": 5 if fixture_kind == "fireplace" else 0,
			"facility_role": String(fixture.get("facility_role", ""))
		})
	return {
		"id": "player_cottage_interior",
		"name": "Crossroads Country House" if upgraded else "Crossroads Cottage",
		"anchor": _position(centre),
		"layout_id": layout_id,
		"floors": [{
			"floor": 0,
			"name": "Ground Floor",
			"terrain": "wood_floor",
			"rooms": [{
				"id": "player_cottage_ground_floor_room",
				"center": _position(centre),
				"half_width": int(layout.half_q),
				"half_height": int(layout.half_r),
				"row_shift_mode": "source_building"
			}],
			"corridors": [],
			"tile_objects": objects,
			"actors": [],
			"creatures": []
		}],
		"transitions": [],
		"quest_gates": [],
		"source_notes": [
			"Source buildPlayerCottage and upgradePlayerCottage geometry is integrated into the continuous regional map.",
			"Stable facility IDs remain attached to bed, heat, storage and work-surface anchors.",
			"Upgraded storage uses the reserved homestead socket so future home storage is not lost when the source table replaces the original chest tile."
		]
	}


static func _building_definition(upgraded: bool, layout_id: String) -> Dictionary:
	var layout: Dictionary = HOMESTEAD_LAYOUT.COTTAGE_STATES["upgraded" if upgraded else "base"]
	return {
		"id": "player_cottage",
		"name": "Player Cottage",
		"center": _position(layout.centre),
		"door": _position(layout.door),
		"layout_id": layout_id,
		"kind": "player_dwelling",
		"site_id": "crossroads_plot"
	}


static func _position(hex: Vector2i) -> Dictionary:
	return {"q": hex.x, "r": hex.y}
