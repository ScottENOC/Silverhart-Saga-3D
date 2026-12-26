extends SceneTree

const ACTOR = preload("res://scripts/presentation/ara_character_actor.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var actor := ACTOR.new() as AraCharacterActor
	actor.body_shape_signature = "base-v1:female"
	actor.garment_attachments["leather_armor"] = [MeshInstance3D.new()]
	var visible_garments: Array = ["bra", "trousers", "fatigue_shirt", "leather_armor"]
	var garment_appearances: Dictionary = {
		"bra": {},
		"trousers": {},
		"fatigue_shirt": {},
		"leather_armor": {"armour_params": {}}
	}
	var priorities := {"bra": 12, "trousers": 20, "fatigue_shirt": 30, "leather_armor": 50}
	var initial_layers: Dictionary = {
		"bra": actor._runtime_garment_geometry_signature("bra", garment_appearances.bra),
		"trousers": actor._runtime_garment_geometry_signature("trousers", garment_appearances.trousers),
		"fatigue_shirt": actor._runtime_garment_geometry_signature("fatigue_shirt", garment_appearances.fatigue_shirt)
	}
	var fitted_appearance: Dictionary = {"armour_params": {}, "fitting_layers": initial_layers}
	actor.garment_attachment_signatures["leather_armor"] = actor._runtime_garment_geometry_signature("leather_armor", fitted_appearance)

	# The initial scan happens before fitting_layers is attached. The helper must
	# clear that provisional mismatch when the complete layered signature matches.
	var unchanged_requests: Dictionary = {"leather_armor": {}}
	actor._prepare_armour_fitting_request(visible_garments, garment_appearances, unchanged_requests, priorities)
	assert(not unchanged_requests.has("leather_armor"), "Unchanged already-fitted armour must not regenerate on every equipment refresh.")

	# A real geometry change to an inner garment must change the armour signature.
	garment_appearances["fatigue_shirt"] = {"top_params": {"hem_height": 58.0}}
	var changed_requests: Dictionary = {}
	actor._prepare_armour_fitting_request(visible_garments, garment_appearances, changed_requests, priorities)
	assert(changed_requests.has("leather_armor"), "Changing an inner garment's geometry must request a fresh outer armour fit.")
	assert(changed_requests.leather_armor.has("fitting_layers"), "The runtime armour request must carry the inner-layer signatures.")
	print("ARA_ARMOUR_FITTING_LAYER_SIGNATURE_OK")
	quit(0)
