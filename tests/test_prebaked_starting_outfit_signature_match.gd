extends SceneTree
## Verifies prebaked garment signatures compare geometry data, not JSON key order.
## Run with: godot --headless --path . --script res://tests/test_prebaked_starting_outfit_signature_match.gd

const PREBAKED_OUTFIT = preload("res://scripts/garments/ara_prebaked_starting_outfit.gd")
const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")


func _initialize() -> void:
	var expected_layer := "{\"garment\":\"shirt\",\"fit_sliders\":{\"length\":1.0}}"
	var reordered_layer := "{\"fit_sliders\":{\"length\":1.0},\"garment\":\"shirt\"}"
	var expected := JSON.stringify({
		"garment": "leather_armor",
		"body_shape_signature": "base-v1:female",
		"fitting_layers": {"shirt": expected_layer}
	})
	var reordered := JSON.stringify({
		"fitting_layers": {"shirt": reordered_layer},
		"body_shape_signature": "base-v1:female",
		"garment": "leather_armor"
	})
	assert(expected_layer != reordered_layer, "Fixture must use different nested JSON key order.")
	assert(PREBAKED_OUTFIT._geometry_signatures_match(expected, reordered), "Equivalent geometry signatures must match regardless of JSON key order.")
	var changed_layer := "{\"fit_sliders\":{\"length\":0.5},\"garment\":\"shirt\"}"
	var changed := JSON.stringify({
		"fitting_layers": {"shirt": changed_layer},
		"body_shape_signature": "base-v1:female",
		"garment": "leather_armor"
	})
	assert(not PREBAKED_OUTFIT._geometry_signatures_match(expected, changed), "Different garment geometry must not match.")
	var opaque_expected := JSON.stringify({"garment": "leather_armor", "fitting_layers": {"legacy_layer": ""}})
	var opaque_same := JSON.stringify({"fitting_layers": {"legacy_layer": ""}, "garment": "leather_armor"})
	var opaque_changed := JSON.stringify({"fitting_layers": {"legacy_layer": "not-json"}, "garment": "leather_armor"})
	assert(PREBAKED_OUTFIT._geometry_signatures_match(opaque_expected, opaque_same), "Empty opaque fitting-layer signatures must compare without JSON parse errors.")
	assert(not PREBAKED_OUTFIT._geometry_signatures_match(opaque_expected, opaque_changed), "Different opaque fitting-layer signatures must not match.")
	var actor := ACTOR_SCRIPT.new() as AraCharacterActor
	actor.body_shape_signature = "test-body"
	var appearances := {
		"bra": {"coverage": 0.75},
		"shirt": {"top_params": {"sleeve_length": 0.5}},
		"leather_armor": {}
	}
	var runtime_requests := {"leather_armor": {}}
	actor._prepare_armour_fitting_request(
		["bra", "shirt", "leather_armor"],
		appearances,
		runtime_requests
	)
	var requested_appearance: Dictionary = runtime_requests["leather_armor"]
	var requested_layers: Dictionary = requested_appearance.get("fitting_layers", {})
	assert(requested_layers.size() == 2, "Production armour request must retain all underlying generated clothing layers.")
	assert(requested_layers.has("bra") and requested_layers.has("shirt"), "Production armour request must retain each underlying garment signature.")
	var production_signature_value: Variant = JSON.parse_string(actor._runtime_garment_geometry_signature("leather_armor", requested_appearance))
	assert(production_signature_value is Dictionary, "Production armour signature must remain valid JSON data.")
	var production_signature: Dictionary = production_signature_value
	var signature_layers: Dictionary = production_signature.get("fitting_layers", {})
	assert(signature_layers.size() == 2, "The exact signature sent to production attachment must include the underlying clothing layers.")
	actor.free()
		print("PREBAKED_STARTING_OUTFIT_SIGNATURE_MATCH_TEST: PASS")
	quit(0)
