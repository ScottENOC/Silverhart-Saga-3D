extends SceneTree
## Verifies prebaked garment signatures compare geometry data, not JSON key order.
## Run with: godot --headless --path . --script res://tests/test_prebaked_starting_outfit_signature_match.gd

const PREBAKED_OUTFIT = preload("res://scripts/garments/ara_prebaked_starting_outfit.gd")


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
	print("PREBAKED_STARTING_OUTFIT_SIGNATURE_MATCH_TEST: PASS")
	quit(0)
