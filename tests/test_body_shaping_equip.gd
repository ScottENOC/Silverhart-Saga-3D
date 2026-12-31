extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const EXTRACTOR = preload("res://scripts/garments/ara_runtime_garment_surface_extractor.gd")
const ASSEMBLER = preload("res://scripts/garments/ara_runtime_body_surface_assembler.gd")
const FEMALE_BODY := "res://art/characters/ara_runtime/ara_player_female_body.glb"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	assert(ResourceLoader.exists(FEMALE_BODY), "Female Ara body asset is required for runtime body-shape regression")
	var actor := ACTOR_SCRIPT.new() as AraCharacterActor
	root.add_child(actor)
	assert(actor.configure(FEMALE_BODY), "Could not configure female Ara body")
	var before := _surface(actor.model_root)
	assert(before.get("ok", false), "Could not extract pristine Ara body")
	var before_coords: PackedFloat32Array = before.surface.coords.duplicate()

	var appearance := {
		"fit_sliders": {
			"support": 0.9,
			"compression": 0.35,
			"firmness": 0.5
		}
	}
	var signature := AraRuntimeBodyShaping.refresh_model(actor.model_root, "female", {"bra": appearance})
	assert(not signature.is_empty(), "A non-neutral bra should produce a body-shape signature")
	var shaped := _surface(actor.model_root)
	assert(shaped.get("ok", false), "Could not extract shaped Ara body")
	var shaped_coords: PackedFloat32Array = shaped.surface.coords
	var max_delta := 0.0
	for index in range(mini(before_coords.size(), shaped_coords.size())):
		max_delta = maxf(max_delta, absf(before_coords[index] - shaped_coords[index]))
	assert(max_delta > 0.0001, "Equipped support/compression should deform the live body mesh")

	var reset_signature := AraRuntimeBodyShaping.refresh_model(actor.model_root, "female", {})
	assert(reset_signature.is_empty(), "Removing the bra should clear the body-shape signature")
	var restored := _surface(actor.model_root)
	assert(restored.get("ok", false), "Could not extract restored Ara body")
	var restored_coords: PackedFloat32Array = restored.surface.coords
	var restore_error := 0.0
	for index in range(mini(before_coords.size(), restored_coords.size())):
		restore_error = maxf(restore_error, absf(before_coords[index] - restored_coords[index]))
	assert(restore_error < 0.00001, "Removing the bra should restore the exact pristine body geometry")
	print("BODY_SHAPING_EQUIP_TEST: PASS")
	actor.queue_free()
	quit(0)


func _surface(model_root: Node3D) -> Dictionary:
	var extracted := EXTRACTOR.new().extract(model_root, "female")
	if not extracted.get("ok", false):
		return extracted
	return ASSEMBLER.assemble(extracted)
