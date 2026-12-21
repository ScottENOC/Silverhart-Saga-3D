extends SceneTree

const WORLD_OBJECT_STATE = preload("res://scripts/simulation/campaign_world_object_state.gd")
const EFFECT_RESOLVER = preload("res://scripts/simulation/environmental_effect_resolver.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_fire_water_and_freeze_reactions()
	_test_capability_gates_and_unknown_effects()
	_test_damage_uses_persistent_object_health()
	_test_environmental_state_round_trip_and_validation()
	_test_authored_metadata_refresh_preserves_live_state()
	if failures > 0:
		push_error("%d environmental effect assertion(s) failed." % failures)
		quit(1)
		return
	print("Environmental effect resolver tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error("FAIL: " + message)

func _test_authored_metadata_refresh_preserves_live_state() -> void:
	var state := WORLD_OBJECT_STATE.new()
	_check(state.register_object("test_location", "oak_door", "door", {"max_health": 12}), "Legacy saved door should register before material metadata is authored.")
	_check(state.update_environmental_state("test_location", "oak_door", {"burning": true, "heat": 65}), "Live environmental state should be set before authored metadata refresh.")
	_check(state.register_object("test_location", "oak_door", "door", {
		"position": {"q": 3, "r": -1},
		"material_id": "oak",
		"material_tags": ["wood", "combustible"],
		"interaction_capabilities": ["heat", "ignite"]
	}), "Re-registering the same stable object should refresh authored metadata.")
	var refreshed := state.get_object("test_location", "oak_door")
	var environmental: Dictionary = refreshed.get("environmental_state", {})
	_check(String(refreshed.get("material_id", "")) == "oak" and refreshed.get("material_tags", []).has("combustible"), "New authored material metadata should be available after a save restore.")
	_check(int(refreshed.get("position", {}).get("q", 0)) == 3 and refreshed.get("interaction_capabilities", []).has("ignite"), "Authored position and interaction capabilities should refresh.")
	_check(bool(environmental.get("burning", false)) and int(environmental.get("heat", 0)) == 65, "Metadata refresh must preserve persistent environmental state.")
	_check(int(refreshed.get("health", 0)) == 12, "Metadata refresh must preserve existing object durability.")


func _new_object_state() -> CampaignWorldObjectState:
	var state := WORLD_OBJECT_STATE.new()
	var registered := state.register_object("test_location", "oak_door", "door", {
		"max_health": 12,
		"material_id": "oak",
		"material_tags": ["wood", "combustible"],
		"interaction_capabilities": ["heat", "ignite", "wet", "freeze", "extinguish", "damage", "illuminate"]
	})
	_check(registered, "A world object with valid material metadata should register.")
	return state


func _test_fire_water_and_freeze_reactions() -> void:
	var state := _new_object_state()
	var resolver := EFFECT_RESOLVER.new()
	var fire := resolver.resolve_object_effect(state, "test_location", "oak_door", {"kind": "fire", "intensity": 70})
	_check(bool(fire.get("ok", false)) and String(fire.get("outcome", "")) == "ignited", "Fire should ignite a dry combustible object with the ignite capability.")
	_check(bool(state.get_object("test_location", "oak_door").get("environmental_state", {}).get("burning", false)), "Ignition should persist in authoritative object state.")
	var water := resolver.resolve_object_effect(state, "test_location", "oak_door", {"kind": "water", "intensity": 90})
	var wet_state: Dictionary = state.get_object("test_location", "oak_door").get("environmental_state", {})
	_check(bool(water.get("ok", false)) and String(water.get("outcome", "")) == "extinguished", "Water should extinguish a burning object.")
	_check(not bool(wet_state.get("burning", true)) and int(wet_state.get("wetness", 0)) == 90, "Water should clear burning and increase wetness.")
	var refire := resolver.resolve_object_effect(state, "test_location", "oak_door", {"kind": "fire", "intensity": 80})
	_check(String(refire.get("outcome", "")) == "too_wet_to_ignite", "A saturated object should resist ignition.")
	var dry := state.update_environmental_state("test_location", "oak_door", {"wetness": 0})
	var freeze := resolver.resolve_object_effect(state, "test_location", "oak_door", {"kind": "freeze"})
	_check(dry and bool(freeze.get("ok", false)) and bool(state.get_object("test_location", "oak_door").get("environmental_state", {}).get("frozen", false)), "Freeze should set persistent frozen state when supported.")


func _test_capability_gates_and_unknown_effects() -> void:
	var state := WORLD_OBJECT_STATE.new()
	state.register_object("test_location", "stone_wall", "wall", {
		"material_id": "stone",
		"material_tags": ["stone"],
		"interaction_capabilities": ["heat", "damage"]
	})
	var resolver := EFFECT_RESOLVER.new()
	var fire := resolver.resolve_object_effect(state, "test_location", "stone_wall", {"kind": "fire"})
	_check(bool(fire.get("ok", false)) and String(fire.get("outcome", "")) == "heated", "Stone should heat without igniting when it lacks the ignite capability.")
	var water := resolver.resolve_object_effect(state, "test_location", "stone_wall", {"kind": "water"})
	_check(bool(water.get("ok", false)) and String(water.get("outcome", "")) == "unsupported", "Unsupported material reactions should safely do nothing.")
	var unknown := resolver.resolve_object_effect(state, "test_location", "stone_wall", {"kind": "teleport"})
	_check(not bool(unknown.get("ok", true)) and String(unknown.get("reason", "")) == "unknown_environmental_effect", "Unknown effect kinds should be rejected.")


func _test_damage_uses_persistent_object_health() -> void:
	var state := _new_object_state()
	var resolver := EFFECT_RESOLVER.new()
	var result := resolver.resolve_object_effect(state, "test_location", "oak_door", {"kind": "damage", "amount": 5})
	var object_state := state.get_object("test_location", "oak_door")
	_check(bool(result.get("ok", false)) and int(object_state.get("health", 0)) == 7, "Damage intent should use the existing authoritative object durability.")
	var missing := resolver.resolve_object_effect(state, "test_location", "missing", {"kind": "fire"})
	_check(not bool(missing.get("ok", true)) and String(missing.get("reason", "")) == "world_object_missing", "Missing stable object IDs should fail safely.")


func _test_environmental_state_round_trip_and_validation() -> void:
	var state := _new_object_state()
	state.update_environmental_state("test_location", "oak_door", {"burning": true, "heat": 75})
	var restored := WORLD_OBJECT_STATE.new()
	_check(restored.from_dict(state.to_dict()), "Environmental state should survive save/load.")
	var restored_environment: Dictionary = restored.get_object("test_location", "oak_door").get("environmental_state", {})
	_check(bool(restored_environment.get("burning", false)) and int(restored_environment.get("heat", 0)) == 75, "Saved heat and burning flags should be restored.")
	_check(not restored.update_environmental_state("test_location", "oak_door", {"temperature": 999}), "Unknown environmental fields should be rejected.")
	var invalid := WORLD_OBJECT_STATE.new()
	_check(not invalid.register_object("loc", "bad", "wall", {"material_tags": ["stone", "stone"]}), "Duplicate material tags should be rejected.")
