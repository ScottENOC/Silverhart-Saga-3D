extends SceneTree

const SERVICE = preload("res://scripts/simulation/campaign_clothing_service.gd")

func _initialize() -> void:
	var supported := SERVICE.supported_garments()
	var ids: Array[String] = []
	for garment in supported:
		ids.append(String(garment.get("id", "")))
	assert(ids.has("trousers"), "Developer tailor must offer live-generated trousers.")
	assert(ids.has("shorts"), "Developer tailor must offer live-generated shorts.")
	for garment_id in ["trousers", "shorts"]:
		var appearance := SERVICE.default_tailor_appearance(garment_id)
		var default_validation := SERVICE.validate_appearance(garment_id, appearance)
		assert(bool(default_validation.get("ok", false)), "%s default tailor appearance should validate." % garment_id)
		var expected_length := 0.3 if garment_id == "shorts" else 1.0
		assert(is_equal_approx(float(default_validation.appearance.fit_sliders.length), expected_length), "%s should have the correct default hem length." % garment_id)
		appearance["fit_sliders"] = {"top": 0.55, "length": expected_length, "seat_fit": 0.55, "thigh_fit": 0.5, "calf_fit": 0.5, "hem_fit": 0.5}
		appearance["elasticity"] = 0.5
		appearance["back_ruching"] = 0.0
		var validated := SERVICE.validate_appearance(garment_id, appearance)
		assert(bool(validated.get("ok", false)), "%s tailor appearance should validate: %s" % [garment_id, String(validated.get("reason", ""))])
	print("CAMPAIGN_PANTS_CLOTHING_SERVICE_TEST_OK")
	quit(0)
