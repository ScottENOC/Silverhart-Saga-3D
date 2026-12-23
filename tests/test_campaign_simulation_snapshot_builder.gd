extends SceneTree

const BUILDER := preload("res://scripts/campaign/campaign_simulation_snapshot_builder.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Snapshot Hero", Vector2i.ZERO)
	player.side = "player"
	simulation.register_character(player)
	simulation.clock.world_seconds = 4321.0
	_check(simulation.world_objects.register_object("snapshot_site", "snapshot_chest", "storage_chest", {"container_items": [{"id": "game_meat", "instance_id": "snapshot_meat", "quantity": 1}]}), "Mutable world object should register before snapshot.")

	simulation.campaign_dwellings.owned["crossroads_cottage"] = true
	simulation.campaign_dwellings.placed_furniture["crossroads_cottage"] = [{"instance_id": "snapshot_bed", "item_id": "bed_single", "position": Vector2.ZERO, "rotation_degrees": 0, "floor_index": 0}]
	simulation.campaign_dwellings.residents["rowan_fletcher"] = {"character_id": "rowan_fletcher", "dwelling_id": "crossroads_cottage", "preferred_activity": "watch", "household_role": "resident", "duties": ["watch"]}
	var character_diffs := {"player": {"health": 27}}
	var appearance_diffs := {"wren_talbot": {"hair": "braid01"}}
	var dynamic_characters := {"traveller_01": {"id": "traveller_01", "display_name": "Traveller"}}
	var snapshot: Dictionary = BUILDER.build(
		simulation,
		character_diffs,
		appearance_diffs,
		"player",
		0,
		"hollow_tankard_upper",
		dynamic_characters
	)

	_check(not snapshot.is_empty(), "A valid simulation should produce a campaign snapshot.")
	_check(snapshot.get("character_diffs", {}).get("player", {}).get("health", 0) == 27, "Character diffs should be included.")
	_check(snapshot.get("appearance_diffs", {}).get("wren_talbot", {}).get("hair", "") == "braid01", "Appearance diffs should be included.")
	_check(snapshot.get("party_member_ids", []) == ["player"], "The canonical party roster should come from WorldSimulation.")
	_check(snapshot.get("active_character_id", "") == "player" and int(snapshot.get("active_party_index", -1)) == 0, "Active party selection should be captured.")
	_check(snapshot.get("active_multistory_location_id", "") == "hollow_tankard_upper", "The active multi-story location should be captured.")
	_check(is_equal_approx(float(snapshot.get("clock", {}).get("world_seconds", 0.0)), 4321.0), "The campaign clock should be captured.")
	_check(snapshot.get("dynamic_campaign_characters", {}).has("traveller_01"), "Dynamic campaign character records should be included.")
	_check(snapshot.has("mutable_map_cells") and snapshot["mutable_map_cells"] is Dictionary, "Persistent mutable map-cell overrides should be included in campaign snapshots.")
	_check(snapshot.get("world_objects", {}).get("objects", {}).get("snapshot_site", {}).has("snapshot_chest"), "Mutable world-object state should be included in campaign snapshots.")
	_check(snapshot.get("campaign_dwellings", {}).get("residents", {}).has("rowan_fletcher"), "Household occupancy and schedule inputs should be included in campaign snapshots.")
	_check(not snapshot.has("world_flags") and not snapshot.has("camera") and not snapshot.has("location"), "Location flags, camera and location identity must remain outside the shared simulation snapshot.")

	character_diffs["player"]["health"] = 1
	appearance_diffs["wren_talbot"]["hair"] = "short"
	dynamic_characters.clear()
	_check(snapshot.get("character_diffs", {}).get("player", {}).get("health", 0) == 27, "Input character diffs should be copied into the snapshot.")
	_check(snapshot.get("appearance_diffs", {}).get("wren_talbot", {}).get("hair", "") == "braid01", "Input appearance diffs should be copied into the snapshot.")
	_check(snapshot.get("dynamic_campaign_characters", {}).has("traveller_01"), "Dynamic character records should be copied into the snapshot.")

	_check(bool(BUILDER.validate_save_boundary(simulation).get("ok", false)), "A quiescent simulation should be eligible for saving.")
	simulation.is_in_combat = true
	_check(String(BUILDER.validate_save_boundary(simulation).get("reason", "")) == "combat_in_progress", "An active encounter must block campaign saving.")
	_check(BUILDER.build(simulation, character_diffs, appearance_diffs, "player", 0, "", dynamic_characters).is_empty(), "The snapshot builder must refuse to capture an active encounter.")
	simulation.is_in_combat = false
	simulation.pending_reaction = {"request_id": 1}
	_check(String(BUILDER.validate_save_boundary(simulation).get("reason", "")) == "combat_action_pending", "A pending reaction must block campaign saving.")
	simulation.pending_reaction.clear()
	simulation.pending_attack_context = {"attacker_id": "player"}
	_check(String(BUILDER.validate_save_boundary(simulation).get("reason", "")) == "combat_action_pending", "A pending attack action must block campaign saving.")
	simulation.pending_attack_context.clear()
	simulation.pending_move_context = {"mover_id": "player"}
	_check(String(BUILDER.validate_save_boundary(simulation).get("reason", "")) == "combat_action_pending", "A pending movement action must block campaign saving.")
	simulation.pending_move_context.clear()
	simulation.pending_spell_context = {"caster_id": "player"}
	_check(String(BUILDER.validate_save_boundary(simulation).get("reason", "")) == "combat_action_pending", "A pending spell action must block campaign saving.")
	simulation.pending_spell_context.clear()
	_check(BUILDER.build(null, {}, {}, "", 0, "", {}).is_empty(), "A missing simulation should return an empty snapshot.")

	simulation.free()
	if failures > 0:
		push_error("%d campaign simulation snapshot builder assertion(s) failed." % failures)
		quit(1)
	else:
		print("Campaign simulation snapshot builder tests passed.")
		quit(0)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error("FAIL: " + message)
