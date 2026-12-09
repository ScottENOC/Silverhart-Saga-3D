extends SceneTree

const WORLD_OBJECT_STATE := preload("res://scripts/simulation/campaign_world_object_state.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var state = WORLD_OBJECT_STATE.new()
	var stored_item := {
		"id": "game_meat",
		"instance_id": "vault_meat_01",
		"quantity": 2,
		"stackable": true
	}
	_check(state.register_object("silverhart_thieves_guild", "guild_vault_chest", "storage_chest", {
		"container_items": [stored_item]
	}), "Authored storage chest should register under its stable location/object identity.")
	_check(not state.register_object("silverhart_thieves_guild", "guild_vault_chest", "table"), "A stable object ID must not silently change object type.")
	_check(state.set_container_opened("silverhart_thieves_guild", "guild_vault_chest", true), "Container open state should be mutable.")
	var recipient := CharacterState.new("player", "Test Hero")
	var transfer := state.take_container_item("silverhart_thieves_guild", "guild_vault_chest", "vault_meat_01", recipient)
	_check(bool(transfer.get("ok", false)), "A stored item should transfer to the recipient inventory.")
	_check(recipient.inventory.size() == 1 and String(recipient.inventory[0].get("instance_id", "")) == "vault_meat_01", "Container transfer should preserve the original item instance.")
	_check(state.get_object("silverhart_thieves_guild", "guild_vault_chest").get("container_items", []).is_empty(), "A successfully transferred item should be removed from the container.")

	_check(state.register_object("hollowmere", "broken_crate", "crate", {"max_health": 10}), "A durable object should register with its authored health.")
	var damage := state.damage_object("hollowmere", "broken_crate", 4)
	_check(bool(damage.get("ok", false)) and int(damage.get("health", 0)) == 6, "Damage should update authoritative object health.")
	damage = state.damage_object("hollowmere", "broken_crate", 6)
	_check(bool(damage.get("ok", false)) and bool(damage.get("destroyed", false)), "Damage reducing health to zero should mark the object destroyed.")

	var saved := state.to_dict()
	var restored = WORLD_OBJECT_STATE.new()
	_check(restored.from_dict(saved), "Valid world-object state should deserialize.")
	var restored_chest := restored.get_object("silverhart_thieves_guild", "guild_vault_chest")
	_check(bool(restored_chest.get("opened", false)) and restored_chest.get("container_items", []).is_empty(), "Container open state and emptied contents should survive save/load.")
	var restored_crate := restored.get_object("hollowmere", "broken_crate")
	_check(bool(restored_crate.get("destroyed", false)) and int(restored_crate.get("health", -1)) == 0, "Destruction and remaining health should survive save/load.")

	var invalid := saved.duplicate(true)
	invalid["objects"]["silverhart_thieves_guild"]["guild_vault_chest"]["container_items"] = [{"id": "game_meat", "instance_id": "", "quantity": 1}]
	_check(not restored.from_dict(invalid), "Invalid container item instances should reject the complete state payload.")
	_check(bool(restored.get_object("silverhart_thieves_guild", "guild_vault_chest").get("opened", false)), "A rejected payload must not partially overwrite current state.")

	recipient.free()
	if failures > 0:
		push_error("%d persistent world-object state assertion(s) failed." % failures)
		quit(1)
	else:
		print("Persistent world-object state tests passed.")
		quit(0)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error("FAIL: " + message)
