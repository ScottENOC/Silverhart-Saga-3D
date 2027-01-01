extends SceneTree
## Identical Wren startup benchmark, copied into both the PR and base-dev checkout.
## Measures actor configure plus the actual allocated equipment visual path.
const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const BODY_SHAPING = preload("res://scripts/garments/ara_runtime_body_shaping.gd")
const NPC_GARMENT_ALLOCATOR = preload("res://scripts/simulation/npc_garment_allocator.gd")
const BODY_PATH := "res://art/characters/companions/wren.glb"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var state := CharacterState.new("companion_wren_talbot", "Wren Talbot", Vector2i.ZERO)
	state.race = "human"
	state.gender_presentation = "Feminine"
	state.progression_mode = "npc"
	state.tags.append("garment_fitting_supported")
	var allocation_started := Time.get_ticks_usec()
	var allocation_ok := NPC_GARMENT_ALLOCATOR.apply_to_state(state, {"race": "human", "params": {"gender": 0}})
	var allocation_ms := _elapsed_ms(allocation_started)
	if not allocation_ok and state.equipped_item_data.is_empty():
		_fail("Wren starting equipment allocation failed.")
		return
	var actor := ACTOR_SCRIPT.new() as AraCharacterActor
	actor.name = "WrenStartupBenchmark"
	actor.character_id = "companion_wren_talbot"
	actor.body_variant = "female"
	root.add_child(actor)
	var configure_started := Time.get_ticks_usec()
	if not actor.configure(BODY_PATH):
		_fail("Wren actor configure failed.")
		return
	await process_frame
	var configure_ms := _elapsed_ms(configure_started)
	var appearances := {}
	for slot_value in state.equipped_item_data:
		var item: Dictionary = state.equipped_item_data[slot_value]
		var visual := String(item.get("garment_visual", item.get("id", "")))
		var appearance: Dictionary = item.get("garment_appearance", {})
		if not visual.is_empty() and not appearance.is_empty():
			appearances[visual] = appearance
	actor.body_shape_signature = BODY_SHAPING.refresh_model(actor.model_root, "female", appearances)
	var visual_started := Time.get_ticks_usec()
	actor.apply_equipment_visuals(state.equipped_item_data)
	await process_frame
	await process_frame
	var visuals_ms := _elapsed_ms(visual_started)
	var mesh_counts := {}
	for garment_id in actor.garment_attachments:
		mesh_counts[String(garment_id)] = actor.garment_attachments[garment_id].size()
	print("WREN_STARTUP_COMPARISON " + JSON.stringify({
		"allocator_ms": allocation_ms,
		"configure_ms": configure_ms,
		"equipment_visuals_ms": visuals_ms,
		"total_ms": allocation_ms + configure_ms + visuals_ms,
		"equipped_slots": state.equipped_item_data.keys(),
		"garment_mesh_counts": mesh_counts,
		"equipped_underTop_style": String(state.equipped_item_data.get("underTop", {}).get("garment_style_id", ""))
	}))
	quit(0)

func _elapsed_ms(started_usec: int) -> float:
	return float(Time.get_ticks_usec() - started_usec) / 1000.0

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
