extends SceneTree
## Focused integration check for the authored barrow placement and shared actor factory.

const SIMULATION = preload("res://scripts/simulation/world_simulation.gd")
const LOCATION_LOADER = preload("res://scripts/world/campaign2_location_loader.gd")

var failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var simulation = SIMULATION.new()
	root.add_child(simulation)
	var player := CharacterState.new("player", "Test Player", Vector2i(63, -160))
	simulation.register_character(player)
	simulation.map_data.add_cell(Vector2i(63, -160), 0.0, true, "grass")
	var loaded: Dictionary = LOCATION_LOADER.load_multistory_location(root, "corvin_ashgrave_barrow", simulation)
	_check(bool(loaded.get("ok", false)), "Shared location loader must instantiate Corvin Ashgrave's barrow")
	var runtime = loaded.get("runtime")
	if runtime != null:
		_check(runtime.has_floor_actor(0, "bone_trader"), "The Bone Trader must spawn as a live ground-floor barrow actor")
		var state: CharacterState = simulation.get_character("bone_trader")
		_check(state != null and state.display_name == "The Bone Trader", "The spawned Bone Trader must have authoritative CharacterState with the authored identity")
		var floor_group: Node3D = runtime.floor_groups.get(0) as Node3D
		var actor: Node3D = null
		if floor_group != null:
			for child in floor_group.get_children():
				if child is Node3D and String(child.get_meta("campaign2_npc_id", "")) == "bone_trader":
					actor = child
					break
		_check(actor != null and String(actor.get_meta("dialogue_id", "")) == "bone_trader", "The live Bone Trader actor must expose the stable dialogue ID")
	if failures > 0:
		push_error("%d Bone Trader runtime spawn regression(s) failed." % failures)
		quit(1)
		return
	print("Bone Trader live barrow actor spawn validated.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error(message)
