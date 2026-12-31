extends SceneTree

const WORLD_SIMULATION_SCRIPT = preload("res://scripts/simulation/world_simulation.gd")
const CHARACTER_STATE_SCRIPT = preload("res://scripts/simulation/character_state.gd")
const PREPARED_SPELL_SCRIPT = preload("res://scripts/simulation/prepared_spell.gd")
const ACTION_REQUEST_SCRIPT = preload("res://scripts/simulation/simulation_action_request.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_firebolt_targets_stable_world_object()
	_test_invalid_object_targets_do_not_spend_resources()
	_test_unsupported_spell_and_material_are_rejected()
	if failures > 0:
		push_error("%d spell/world-object assertion(s) failed." % failures)
		quit(1)
		return
	print("Spell world-object target tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error("FAIL: " + message)


func _new_setup() -> Dictionary:
	var simulation := WORLD_SIMULATION_SCRIPT.new()
	var caster := CHARACTER_STATE_SCRIPT.new("caster", "Caster", Vector2i.ZERO)
	caster.side = "player"
	caster.current_mana = 30
	caster.max_mana = 30
	caster.time_points = 100.0
	caster.unlocked_base_spells.append("firebolt")
	var prepared := PREPARED_SPELL_SCRIPT.create("firebolt")
	caster.prepared_spells.append(prepared.to_dict())
	simulation.register_character(caster)
	return {"simulation": simulation, "caster": caster, "prepared": prepared}


func _register_oak_door(simulation: WorldSimulation, object_id: String, hex: Vector2i) -> bool:
	return simulation.world_objects.register_object("test_location", object_id, "door", {
		"position": {"q": hex.x, "r": hex.y},
		"material_id": "oak",
		"material_tags": ["wood", "combustible"],
		"interaction_capabilities": ["heat", "ignite", "wet", "freeze", "extinguish"]
	})


func _test_firebolt_targets_stable_world_object() -> void:
	var setup := _new_setup()
	var simulation: WorldSimulation = setup["simulation"]
	var caster: CharacterState = setup["caster"]
	var prepared: PreparedSpell = setup["prepared"]
	_check(_register_oak_door(simulation, "oak_door", Vector2i(2, 0)), "Authored oak door should register with stable identity and material capabilities.")
	var request := ACTION_REQUEST_SCRIPT.cast_spell_at_world_object(caster.id, "test_location", "oak_door", prepared)
	var result: Dictionary = simulation.submit_action(request, 42)
	var object_state := simulation.world_objects.get_object("test_location", "oak_door")
	var environmental: Dictionary = object_state.get("environmental_state", {})
	var effect: Dictionary = result.get("world_object_effect", {})
	_check(bool(result.get("ok", false)), "Firebolt should resolve against an explicitly targeted world object.")
	_check(String(result.get("target_id", "")) == "oak_door", "The shared action result should identify the stable object target.")
	_check(bool(effect.get("ok", false)) and String(effect.get("outcome", "")) == "ignited", "Firebolt should use the environmental resolver to ignite combustible wood.")
	_check(bool(environmental.get("burning", false)), "Ignition should persist in authoritative world-object state.")
	_check(caster.current_mana == 25 and is_equal_approx(caster.time_points, 90.0), "A successful object-targeted cast should pay the normal Firebolt costs.")
	simulation.free()


func _test_invalid_object_targets_do_not_spend_resources() -> void:
	var setup := _new_setup()
	var simulation: WorldSimulation = setup["simulation"]
	var caster: CharacterState = setup["caster"]
	var prepared: PreparedSpell = setup["prepared"]
	_register_oak_door(simulation, "distant_door", Vector2i(99, 0))
	var distant := simulation.submit_action(
		ACTION_REQUEST_SCRIPT.cast_spell_at_world_object(caster.id, "test_location", "distant_door", prepared),
		42
	)
	_check(not bool(distant.get("ok", false)) and String(distant.get("reason", "")) == "target_out_of_range", "Out-of-range world objects should be rejected.")
	_check(caster.current_mana == 30 and is_equal_approx(caster.time_points, 100.0), "Rejected object targets must not spend spell resources.")
	var missing := simulation.submit_action(
		ACTION_REQUEST_SCRIPT.cast_spell_at_world_object(caster.id, "test_location", "missing_door", prepared),
		42
	)
	_check(not bool(missing.get("ok", false)) and String(missing.get("reason", "")) == "world_object_missing", "Unknown stable object IDs should be rejected.")
	_check(caster.current_mana == 30 and is_equal_approx(caster.time_points, 100.0), "Missing object rejection must not spend resources.")
	simulation.free()


func _test_unsupported_spell_and_material_are_rejected() -> void:
	var setup := _new_setup()
	var simulation: WorldSimulation = setup["simulation"]
	var caster: CharacterState = setup["caster"]
	var firebolt: PreparedSpell = setup["prepared"]
	simulation.world_objects.register_object("test_location", "stone_wall", "wall", {
		"position": {"q": 2, "r": 0},
		"material_id": "stone",
		"material_tags": ["stone"],
		"interaction_capabilities": ["damage"]
	})
	var unsupported := simulation.submit_action(
		ACTION_REQUEST_SCRIPT.cast_spell_at_world_object(caster.id, "test_location", "stone_wall", firebolt),
		42
	)
	_check(not bool(unsupported.get("ok", false)) and String(unsupported.get("reason", "")) == "world_object_rejects_fire", "Objects without heat/ignite capabilities should reject Firebolt before payment.")
	_check(caster.current_mana == 30 and is_equal_approx(caster.time_points, 100.0), "Unsupported material reactions must not spend resources.")
	var heal := PREPARED_SPELL_SCRIPT.create("heal")
	caster.unlocked_base_spells.append("heal")
	caster.prepared_spells.append(heal.to_dict())
	var wrong_spell := simulation.submit_action(
		ACTION_REQUEST_SCRIPT.cast_spell_at_world_object(caster.id, "test_location", "stone_wall", heal),
		42
	)
	_check(not bool(wrong_spell.get("ok", false)) and String(wrong_spell.get("reason", "")) == "spell_world_object_target_not_supported", "World-object target support must be explicit per spell.")
	simulation.free()
