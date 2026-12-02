extends SceneTree

var _failures := 0
var _camp_actor_probes: Dictionary = {}
var _camp_animal_care_events := 0
var _camp_night_events := 0

const EquipmentStowProfiles = preload("res://scripts/presentation/equipment_stow_profiles.gd")


class CampActivityProbe extends RefCounted:
	var last_activity: String = ""
	var activity_count: int = 0

	func play_camp_activity(activity: String) -> bool:
		last_activity = activity
		activity_count += 1
		return true


func _camp_actor_for_id(character_id: String) -> Object:
	return _camp_actor_probes.get(character_id)


func _on_camp_action_committed(event: SimulationEvent) -> void:
	if event.event_type == "camp_animal_care":
		_camp_animal_care_events += 1

func _on_camp_night_encounter_resolved(result: Dictionary) -> void:
	_camp_night_events += 1


func _initialize() -> void:
	_test_starting_camp_inventory()
	_test_two_person_canvas_tent_capacity()
	_test_site_validation()
	_test_activity_planning_and_player_override()
	_test_tent_capacity_and_relationship_matching()
	_test_indoor_floor_sleeping_and_security()
	_test_general_camp_occupant_registry()
	_test_overnight_guest_sleep_and_dawn_departure()
	_test_world_camp_animal_care_integration()
	_test_scheduled_horse_care_routine()
	_test_night_resolution_and_save_load()
	_test_night_watch_rotation_and_detection()
	_test_world_simulation_integration()
	_test_companions_walk_to_camp_stations()
	_test_dwelling_layout_station_selection()
	_test_evening_routine_progression()
	_test_livable_dwelling_avoids_unneeded_tent_setup()
	_test_world_weather_state_and_camp_integration()
	_test_dwelling_station_presentation()
	_test_tent_roof_ridge_geometry()
	_test_bedroll_hex_alignment()
	_test_ara_camp_animation_mapping()
	_test_equipment_stow_profiles()
	if _failures > 0:
		push_error("%d camp simulation assertion(s) failed." % _failures)
		quit(1)
		return
	print("Camp simulation tests passed.")
	quit(0)


func _test_equipment_stow_profiles() -> void:
	var sword_profile := EquipmentStowProfiles.get_profile("sword")
	_check(not sword_profile.is_empty(), "One-handed swords should have a dedicated stow profile.")
	_check(sword_profile.get("bone_aliases", []) == ["Hips", "Hip", "Pelvis"], "The starting sword should attach to the pelvis/hip bone.")
	var sword_position: Vector3 = sword_profile.get("position", Vector3.ZERO)
	var sword_rotation: Vector3 = sword_profile.get("rotation_degrees", Vector3.ZERO)
	_check(sword_position.x < 0.0 and sword_position.y < 0.0, "A right-hand-drawn starting sword should sit at the character's left hip, below the pelvis origin.")
	_check(sword_position.z > 0.0, "The sword should angle slightly behind the character in the Ara model coordinate frame.")
	_check(absf(sword_rotation.x) > 0.0 and is_equal_approx(absf(sword_rotation.z), 180.0), "The sword profile should rotate the blade down and slightly backwards.")
	_check(EquipmentStowProfiles.get_profile("round_shield").is_empty(), "Other equipment types should not inherit the sword's stow placement.")
	var returned_profile := EquipmentStowProfiles.get_profile("sword")
	returned_profile["position"] = Vector3.ZERO
	_check(EquipmentStowProfiles.get_profile("sword").get("position", Vector3.ZERO) != Vector3.ZERO, "Callers must not mutate the shared sword stow profile.")
	_check(EquipmentStowProfiles.get_profile("dagger").is_empty(), "Unconfigured item types must remain unstowed rather than inheriting sword placement.")


func _check(condition: bool, message: String = "Assertion failed") -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _test_starting_camp_inventory() -> void:
	var world := WorldSimulation.new()
	for q in range(-4, 5):
		for r in range(-4, 5):
			var hex := Vector2i(q, r)
			if HexGrid.distance(Vector2i.ZERO, hex) <= 4:
				world.map_data.add_cell(hex, 0.0, true, "grass")
	var player_profile := {
		"name": "Player", "race": "human", "character_class": "fighter",
		"campaign_id": "2", "gender_presentation": "Masculine"
	}
	var player := CampaignCharacterFactory.create_player_state(player_profile, "player", Vector2i(-1, 0))
	var wren_profile := {
		"extra_inventory": ["rucksack"],
		"party": {"starts_in_party": true, "never_voluntarily_leaves": true}
	}
	var wren := CampaignCharacterFactory.create_npc_state(
		"companion_wren_talbot", "Wren", Vector2i(1, 0),
		wren_profile, CampaignCharacterFactory.load_starting_loadouts()
	)
