extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const FEMALE_BODY := "res://art/characters/ara_runtime/ara_person_body_anatomy.glb"
const MALE_BODY := "res://art/characters/ara_runtime/ara_person_male_body.glb"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var tunic := GarmentCatalog.get_garment("tunic")
	assert(not tunic.is_empty(), "Tunic must be registered in the garment catalogue")
	assert(String(tunic.get("slot", "")) == "shirt", "Tunic must occupy the shirt slot")
	assert(String(tunic.get("wear_category", "")) == "unisex", "Tunic must be selectable for either body category")
	var fit_profile: Dictionary = tunic.get("fit_profile", {})
	assert(String(fit_profile.get("layer_role", "")) == "outer", "Tunic must be an outer garment layer")
	assert(Array(fit_profile.get("fits_over_slots", [])).has("underTop"), "Female tunic fit must account for the under-top layer")

	var cases := [
		{"variant": "female", "body": FEMALE_BODY},
		{"variant": "male", "body": MALE_BODY}
	]
	for test_case in cases:
		var variant := String(test_case.variant)
		var body_path := String(test_case.body)
		assert(ResourceLoader.exists(body_path), "Missing Ara %s base body: %s" % [variant, body_path])
		var asset_path := GarmentCatalog.get_asset_path("tunic", variant)
		assert(not asset_path.is_empty() and ResourceLoader.exists(asset_path), "Missing %s layered tunic asset: %s" % [variant, asset_path])
		var candidates := GarmentCatalog.get_garments_for_slot("shirt", variant, variant)
		assert(candidates.any(func(entry: Dictionary) -> bool: return String(entry.get("id", "")) == "tunic"), "Tunic must be available to the %s NPC allocator" % variant)

		var actor := ACTOR_SCRIPT.new() as AraCharacterActor
		root.add_child(actor)
		assert(actor.configure(body_path), "Could not configure %s Ara body" % variant)
		actor.apply_player_profile({"body_variant": variant})
		actor.apply_equipment_visuals({
			"shirt": {
				"id": "tunic",
				"garment_visual": "tunic",
				"garment_style_id": "tunic"
			}
		})
		await process_frame
		var attachments: Dictionary = actor.get("garment_attachments")
		assert(attachments.has("tunic"), "Tunic did not attach to the %s Ara skeleton" % variant)
		assert(not attachments["tunic"].is_empty(), "Tunic export has no skinned mesh for %s" % variant)
		for mesh in attachments["tunic"]:
			assert(is_instance_valid(mesh) and mesh.visible, "Tunic layer is not visible for %s" % variant)
		actor.queue_free()
		await process_frame

	print("ARA_LAYERED_TUNIC_TEST: PASS (female tunic over bra fit + male unisex tunic)")
	quit(0)
