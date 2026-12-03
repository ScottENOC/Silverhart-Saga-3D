extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var actor := ACTOR_SCRIPT.new() as AraCharacterActor
	var profile := {
		"ageYears": 45,
		"muscle": 0.7,
		"weight": 0.35,
		"height": 0.55,
		"proportions": 0.82,
		"breastSize": 0.86,
		"breastFirmness": 0.6,
		"modifiers": {
			"hip/hip-scale-horiz": 0.2,
			"hip/hip-scale-depth": 0.2,
			"buttocks/buttocks-volume": 0.2,
			"armslegs/upperarm-shoulder-muscle:decr|incr": -0.15
		}
	}

	assert(is_equal_approx(actor._ara_profile_morph_weight(profile, "ara_age_high"), 0.3076923))
	assert(is_equal_approx(actor._ara_profile_morph_weight(profile, "ara_age_low"), 0.0))
	assert(is_equal_approx(actor._ara_profile_morph_weight(profile, "ara_muscle_low"), 0.0))
	assert(is_equal_approx(actor._ara_profile_morph_weight(profile, "ara_muscle_high"), 0.4))
	assert(is_equal_approx(actor._ara_profile_morph_weight(profile, "ara_breast_size_high"), 0.72))
	assert(is_equal_approx(actor._ara_profile_morph_weight(profile, "ara_breast_firmness_high"), 0.11111111))
	assert(is_equal_approx(actor._ara_profile_morph_weight(profile, "ara_mod_hip_hip_scale_horiz_high"), 0.2))
	assert(is_equal_approx(actor._ara_profile_morph_weight(profile, "ara_mod_hip_hip_scale_depth_high"), 0.2))
	assert(is_equal_approx(actor._ara_profile_morph_weight(profile, "ara_mod_buttocks_buttocks_volume_high"), 0.2))
	assert(is_equal_approx(actor._ara_profile_morph_weight(profile, "ara_mod_armslegs_upperarm_shoulder_muscle_decr_incr_low"), 0.15))
	assert(is_equal_approx(actor._ara_profile_morph_weight(profile, "ara_mod_armslegs_upperarm_shoulder_muscle_decr_incr_high"), 0.0))
	assert(is_equal_approx(actor._ara_profile_morph_weight(profile, "ara_weight_low"), 0.3))
	assert(actor._ara_profile_morph_weight(profile, "ara_mod_unknown_parameter_high") < 0.0)

	actor.free()
	print("ARA_PROFILE_GARMENT_MORPH_MAPPING_TEST: PASS")
	quit(0)
