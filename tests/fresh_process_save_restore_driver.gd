extends SceneTree

const SLOT := "test_slot"
const SAVE_SCHEMA := preload("res://scripts/save/campaign_save_schema.gd")
const SAVE_MANAGER_SCRIPT := preload("res://scripts/save/save_manager.gd")
const COMPANION_RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")

var save_manager: Node
const PLAYER_PROFILE := {
	"name": "Fresh Process Test Hero",
	"race": "human",
	"character_class": "fighter",
	"difficulty_mode": "normal",
	"game_mode": "campaign",
	"campaign_id": "2",
	"body_variant": "female",
	"gender_presentation": "Feminine",
	"pronouns": "she/her"
}

var failures := 0
var mode := ""
var cycle := 0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--mode="):
			mode = arg.trim_prefix("--mode=")
		elif arg.begins_with("--cycle="):
			cycle = int(arg.trim_prefix("--cycle="))
	call_deferred("_run")

func _run() -> void:
	if mode not in ["writer", "reader", "cleanup"] or cycle not in [1, 2]:
		_fail("Invalid process-driver arguments: mode=%s cycle=%d" % [mode, cycle])
		quit(2)
		return
	# `--script` runs a custom SceneTree MainLoop and does not expose project
	# autoloads as compile-time singleton identifiers. Resolve the autoload
	# dynamically; instantiate the production script only if this runner mode
	# did not create the configured autoload node.
	save_manager = root.get_node_or_null("SaveManager")
	if save_manager == null:
		save_manager = SAVE_MANAGER_SCRIPT.new()
		save_manager.name = "SaveManager"
		root.add_child(save_manager)
	save_manager.configure_run(false, false)
	if mode == "writer":
		await _run_writer()
	elif mode == "reader":
		await _run_reader()
	else:
		var cleanup: Dictionary = save_manager.delete_slot(SLOT, true)
		print("[FreshProcessSave] cleanup result=%s" % cleanup)
	quit(1 if failures > 0 else 0)

func _run_writer() -> void:
	print("[FreshProcessSave] cycle=%d role=writer pid=%d booting real campaign" % [cycle, OS.get_process_id()])
	var scene_error := change_scene_to_file("res://scenes/main.tscn")
	_check(scene_error == OK, "Writer must launch the real campaign scene")
	if scene_error != OK:
		return
	var world_root: Node = null
	for _frame in range(120):
		await process_frame
		world_root = _find_world_root()
		if world_root != null:
			break
	_check(world_root != null, "The real main scene must add WorldRoot to the SceneTree")
	if world_root == null:
		return
	_check(world_root.has_method("_on_character_created"), "Active WorldRoot must expose the normal campaign creation entrypoint")
	if not world_root.has_method("_on_character_created"):
		return
	await world_root.call("_on_character_created", PLAYER_PROFILE.duplicate(true))
	var tavern: Node = null
	for _frame in range(900):
		await process_frame
		if is_instance_valid(world_root):
			tavern = world_root.get("tavern") as Node
		if tavern != null and tavern.get("simulation") != null and tavern.get("camera_rig") != null:
			break
	_check(tavern != null, "Writer must wait for the real HollowTankard campaign runtime")
	if tavern == null:
		return
	var simulation := tavern.get("simulation") as Node
	_check(simulation != null, "Writer must access WorldRoot's shared WorldSimulation")
	if simulation == null:
		return
	var player: Variant = simulation.get_character("player")
	_check(player != null, "Live campaign must contain the player")
	if player == null:
		return
	_check_campaign_starting_garments(simulation)
	_check_reyna_identity(simulation, "writer")
	_record_reyna_relationship_probe(simulation)

	# Give one equipped starting garment a distinctive appearance value so the
	# reader proves that equipment appearance data survives the disk boundary.
	var shirt_item: Dictionary = player.equipped_item_data.get("shirt", {})
	_check(not shirt_item.is_empty(), "Player starting outfit must include an equipped shirt")
	if not shirt_item.is_empty():
		var shirt_appearance: Dictionary = shirt_item.get("garment_appearance", {}).duplicate(true)
		shirt_appearance["opacity"] = 0.73
		shirt_item["garment_appearance"] = shirt_appearance
		player.equipped_item_data["shirt"] = shirt_item

	# Exercise a real camera input path and persistent simulation state before
	# invoking the production snapshot builder.
	var camera := tavern.get("camera_rig") as Node
	_check(camera != null, "Live campaign camera rig must exist")
	if camera != null:
		var before_zoom := float(camera.get("zoom_distance"))
		var wheel := InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_UP
		wheel.pressed = true
		camera.call("_unhandled_input", wheel)
		_check(float(camera.get("zoom_distance")) < before_zoom, "Mouse-wheel camera input must change live zoom")
	player.gold = 2468 + cycle
	player.health = 37 + cycle
	simulation.clock.world_seconds = 54321.0 + float(cycle)
	simulation.clock.tick_index = 700 + cycle
	simulation.campaign_journal.faction_standings["fresh_process_probe"] = -3.0 - float(cycle)

	var snapshot: Dictionary = tavern.call("_build_save_snapshot")
	var schema_result: Dictionary = SAVE_SCHEMA.validate_snapshot(snapshot)
	_check(bool(schema_result.get("ok", false)), "Production campaign snapshot must satisfy the save schema: %s" % schema_result)
	_check(int(snapshot.get("character_diffs", {}).get("player", {}).get("gold", -1)) == 2468 + cycle, "Production snapshot must contain the live player gold mutation")
	_check(is_equal_approx(float(snapshot.get("camera", {}).get("zoom_distance", 0.0)), float(camera.get("zoom_distance"))), "Production snapshot must contain the exercised camera state")
	_check_reyna_relationship_snapshot(snapshot, "writer")
	if failures > 0:
		return
	save_manager.delete_slot(SLOT, true)
	var saved: Dictionary = save_manager.save_snapshot(SLOT, snapshot, "Fresh Process Acceptance Cycle %d" % cycle)
	_check(bool(saved.get("ok", false)), "Production SaveManager must write the live campaign snapshot: %s" % saved)
	_check(FileAccess.file_exists("user://saves/test_slot.sav"), "Writer must leave a durable save file for the next process")
	if failures == 0:
		print("[FreshProcessSave] cycle=%d writer_saved player_gold=%d world_seconds=%.1f camera_zoom=%.2f" % [cycle, player.gold, simulation.clock.world_seconds, float(camera.get("zoom_distance"))])

func _run_reader() -> void:
	print("[FreshProcessSave] cycle=%d role=reader pid=%d loading from disk in a fresh process" % [cycle, OS.get_process_id()])
	var loaded: Dictionary = save_manager.load_snapshot(SLOT)
	_check(bool(loaded.get("ok", false)), "Fresh reader process must load the writer's disk slot: %s" % loaded)
	if not bool(loaded.get("ok", false)):
		return
	var snapshot: Dictionary = loaded.get("snapshot", {})
	var expected_gold := 2468 + cycle
	_check(int(snapshot.get("character_diffs", {}).get("player", {}).get("gold", -1)) == expected_gold, "Disk snapshot must contain writer's live player gold")
	save_manager.set_pending_load(snapshot)
	var scene_error := change_scene_to_file("res://scenes/main.tscn")
	_check(scene_error == OK, "Reader must launch the real campaign from the disk-loaded snapshot")
	if scene_error != OK:
		return
	var world_root: Node = null
	var tavern: Node = null
	for _frame in range(900):
		await process_frame
		world_root = _find_world_root()
		if world_root != null:
			tavern = world_root.get("tavern") as Node
		if tavern != null and tavern.get("simulation") != null and tavern.get("camera_rig") != null:
			break
	_check(tavern != null, "Fresh reader must restore the campaign runtime from disk")
	if tavern == null:
		return
	var simulation := tavern.get("simulation") as Node
	_check(simulation != null, "Restored WorldRoot must own the campaign simulation")
	if simulation == null:
		return
	var player: Variant = simulation.get_character("player")
	_check(player != null, "Restored campaign must contain the player")
	_check_reyna_identity(simulation, "reader")
	_check_reyna_relationship_roundtrip(simulation, snapshot)
	if player != null:
		_check(player.gold == expected_gold, "Restored player gold must match the writer process")
		_check(player.health == 37 + cycle, "Restored player health must match the writer process")
		_check_campaign_starting_garments(simulation)
		var restored_shirt: Dictionary = player.equipped_item_data.get("shirt", {})
		var restored_appearance: Dictionary = restored_shirt.get("garment_appearance", {})
		_check(is_equal_approx(float(restored_appearance.get("opacity", -1.0)), 0.73), "Restored starting-shirt appearance must match the writer process")
	_check(is_equal_approx(simulation.clock.world_seconds, 54321.0 + float(cycle)), "Restored world clock must match the writer process")
	_check(simulation.clock.tick_index == 700 + cycle, "Restored world tick must match the writer process")
	_check(is_equal_approx(float(simulation.campaign_journal.faction_standings.get("fresh_process_probe", 0.0)), -3.0 - float(cycle)), "Restored faction standing must match the writer process")
	var camera := tavern.get("camera_rig") as Node
	if camera != null:
		var expected_zoom := float(snapshot.get("camera", {}).get("zoom_distance", -1.0))
		_check(is_equal_approx(float(camera.get("zoom_distance")), expected_zoom), "Restored camera zoom must match the writer process")
	_check(String(snapshot.get("player_profile", {}).get("name", "")) == String(PLAYER_PROFILE.name), "The saved player profile must survive the process boundary")
	if failures == 0:
		print("[FreshProcessSave] cycle=%d reader_restored player_gold=%d world_seconds=%.1f camera_zoom=%.2f" % [cycle, player.gold if player != null else -1, simulation.clock.world_seconds, float(camera.get("zoom_distance")) if camera != null else -1.0])
		save_manager.delete_slot(SLOT, true)

func _check_reyna_identity(simulation: Node, phase: String) -> void:
	var canonical: Variant = simulation.get_character("companion_reyna_fletcher")
	var legacy_lookup: Variant = simulation.get_character("reyna_fletcher")
	_check(canonical != null, "%s must resolve canonical Reyna CharacterState." % phase)
	_check(legacy_lookup == canonical, "%s legacy lookup must resolve the exact canonical Reyna instance." % phase)
	var character_registry: Dictionary = simulation.get("characters")
	_check(character_registry.has("companion_reyna_fletcher"), "%s registry must contain canonical Reyna key." % phase)
	_check(not character_registry.has("reyna_fletcher"), "%s registry must not contain a duplicate legacy Reyna key." % phase)
	if canonical != null:
		_check(canonical.id == "companion_reyna_fletcher", "%s Reyna CharacterState.id must be canonical." % phase)
		_check(canonical.axial == Vector2i(6, 198), "%s Reyna must retain authored Farmstead placement (6, 198); found %s." % [phase, canonical.axial])


func _record_reyna_relationship_probe(simulation: Node) -> void:
	var relationships = COMPANION_RUNTIME_STORE.relationship_state_for(simulation)
	_check(relationships != null, "Writer must resolve companion relationship runtime state.")
	if relationships == null:
		return
	relationships.ensure("reyna_fletcher", "feminine")
	var before: Dictionary = relationships.snapshot("reyna_fletcher")
	var changed: Dictionary = relationships.adjust(
		"reyna_fletcher",
		{"trust": 4.0, "friendship": 3.0},
		"fresh-process persistence acceptance probe"
	)
	_check(bool(changed.get("ok", false)), "Writer must record deterministic relationship progress under narrative profile key reyna_fletcher.")
	var profile_state: Dictionary = relationships.snapshot("reyna_fletcher")
	_check(not profile_state.is_empty(), "Writer must retain Reyna relationship profile key reyna_fletcher.")
	_check(profile_state.get("companion_id", "") == "reyna_fletcher", "Writer must not rename Reyna's narrative relationship profile to the live actor ID.")
	_check(float(profile_state.get("trust", -1.0)) == minf(100.0, float(before.get("trust", 0.0)) + 4.0), "Writer must apply the exact deterministic trust change before saving.")
	_check(float(profile_state.get("friendship", -1.0)) == minf(100.0, float(before.get("friendship", 0.0)) + 3.0), "Writer must apply the exact deterministic friendship change before saving.")


func _check_reyna_relationship_snapshot(snapshot: Dictionary, phase: String) -> void:
	var runtime: Dictionary = snapshot.get("companion_campaign_runtime", {})
	var relationship_data: Dictionary = runtime.get("relationships", {})
	var companions: Dictionary = relationship_data.get("companions", {})
	_check(companions.has("reyna_fletcher"), "%s save snapshot must retain narrative relationship key reyna_fletcher." % phase)
	_check(not companions.has("companion_reyna_fletcher"), "%s save snapshot must not rename narrative relationship key to canonical live actor ID." % phase)
	if companions.has("reyna_fletcher"):
		var profile: Dictionary = companions["reyna_fletcher"]
		_check(float(profile.get("trust", -1.0)) >= 14.0, "%s snapshot must contain the changed Reyna trust value." % phase)
		_check(float(profile.get("friendship", -1.0)) >= 19.0, "%s snapshot must contain the changed Reyna friendship value." % phase)


func _check_reyna_relationship_roundtrip(simulation: Node, snapshot: Dictionary) -> void:
	_check_reyna_relationship_snapshot(snapshot, "reader")
	var expected_runtime: Dictionary = snapshot.get("companion_campaign_runtime", {})
	var expected_relationships: Dictionary = expected_runtime.get("relationships", {})
	var expected_companions: Dictionary = expected_relationships.get("companions", {})
	if not expected_companions.has("reyna_fletcher"):
		return
	var relationships = COMPANION_RUNTIME_STORE.relationship_state_for(simulation)
	_check(relationships != null, "Reader must restore companion relationship runtime state.")
	if relationships == null:
		return
	var restored: Dictionary = relationships.snapshot("reyna_fletcher")
	var expected: Dictionary = expected_companions["reyna_fletcher"]
	_check(float(restored.get("trust", -1.0)) == float(expected.get("trust", -2.0)), "Reader must preserve Reyna trust progress under profile key reyna_fletcher.")
	_check(float(restored.get("friendship", -1.0)) == float(expected.get("friendship", -2.0)), "Reader must preserve Reyna friendship progress under profile key reyna_fletcher.")
	var actual_relationships: Dictionary = relationships.to_dict().get("companions", {})
	_check(actual_relationships.has("reyna_fletcher") and not actual_relationships.has("companion_reyna_fletcher"), "Reader relationship state must retain narrative profile identity without creating a live-ID duplicate.")


func _check_campaign_starting_garments(simulation: Node) -> void:
	_check_equipped_garments(simulation, "player", ["bikini_top", "briefs", "skirt", "fatigue_shirt"])
	_check_equipped_garments(simulation, "tomlin_brask", ["briefs", "trousers", "uniform_shirt", "leather_armor"])
	_check_equipped_garments(simulation, "hask_greel", ["briefs", "trousers", "uniform_shirt", "leather_armor"])
	_check_equipped_garments(simulation, "rowan_fletcher", ["briefs", "trousers", "tattered_shirt", "leather_armor"])


func _check_equipped_garments(simulation: Node, character_id: String, expected_garments: Array) -> void:
	var state: Variant = simulation.get_character(character_id)
	_check(state != null, "Campaign must contain starting character %s" % character_id)
	if state == null:
		return
	var equipped_garments: Array[String] = []
	for item_value in state.equipped_item_data.values():
		if not item_value is Dictionary:
			continue
		var item: Dictionary = item_value
		var garment_id := String(item.get("garment_visual", item.get("id", "")))
		if not garment_id.is_empty() and garment_id not in equipped_garments:
			equipped_garments.append(garment_id)
	for garment_value in expected_garments:
		var expected_id := String(garment_value)
		_check(expected_id in equipped_garments, "Starting character %s must retain equipped garment %s" % [character_id, expected_id])


func _find_world_root() -> Node:
	if is_instance_valid(current_scene) and current_scene.has_method("_on_character_created"):
		return current_scene
	var named_root := root.get_node_or_null("WorldRoot")
	if named_root != null:
		return named_root
	for child in root.get_children():
		if child is Node and child.has_method("_on_character_created"):
			return child
	return null

func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_fail(message)

func _fail(message: String) -> void:
	failures += 1
	push_error("[FreshProcessSave] " + message)
