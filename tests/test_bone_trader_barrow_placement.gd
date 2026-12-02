extends SceneTree

const REGISTRY := preload("res://scripts/world/campaign2_multistory_location_registry.gd")


func _initialize() -> void:
	var registry := REGISTRY.new()
	if not registry.validation_errors.is_empty():
		push_error("Multi-story location registry is invalid: " + str(registry.validation_errors))
		quit(1)
		return
	var barrow := registry.get_definition("corvin_ashgrave_barrow")
	if barrow.is_empty():
		push_error("The Barrow of Corvin Ashgrave must resolve.")
		quit(1)
		return
	var floors: Array = barrow.get("floors", [])
	if floors.is_empty():
		push_error("The barrow must retain its source-authored ground floor.")
		quit(1)
		return
	var matches: Array[Dictionary] = []
	var match_floor_indices: Array[int] = []
	for floor_index in range(floors.size()):
		var floor_data: Dictionary = floors[floor_index]
		for actor_variant in floor_data.get("actors", []):
			if actor_variant is Dictionary and String(actor_variant.get("id", "")) == "bone_trader":
				matches.append(actor_variant)
				match_floor_indices.append(floor_index)
	if matches.size() != 1:
		push_error("The barrow must contain exactly one Bone Trader actor placement across all floors.")
		quit(1)
		return
	if match_floor_indices[0] != 0:
		push_error("The Bone Trader must be placed on the ground-floor antechamber.")
		quit(1)
		return
	var actor := matches[0]
	var position: Dictionary = actor.get("position", {})
	var anchor: Dictionary = barrow.get("anchor", {})
	if String(actor.get("name", "")) != "The Bone Trader" or String(actor.get("dialogue_id", "")) != "bone_trader":
		push_error("The placed actor must preserve the source identity and dialogue route.")
		quit(1)
		return
	if int(position.get("q", 999999)) - int(anchor.get("q", 0)) != 1 or int(position.get("r", 999999)) - int(anchor.get("r", 0)) != 2:
		push_error("The Bone Trader must use the source buildLichBarrow offset (+1 q, +2 r) from the antechamber centre.")
		quit(1)
		return
	print("Bone Trader barrow placement tests passed.")
	quit(0)
