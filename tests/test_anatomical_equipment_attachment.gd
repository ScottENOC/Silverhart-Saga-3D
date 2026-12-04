extends SceneTree

const Resolver = preload("res://scripts/characters/anatomical_equipment_attachment_resolver.gd")
const StowProfiles = preload("res://scripts/presentation/equipment_stow_profiles.gd")


func _initialize() -> void:
	var sword_profile := StowProfiles.get_profile("sword")
	assert(String(sword_profile.get("surface_region", "")) == "hip_left", "Sword hilt must use the left hip region")
	var configured_axis: Vector3 = sword_profile.get("blade_axis", Vector3.ZERO)
	assert(configured_axis.y < -0.65 and configured_axis.z < -0.25, "Configured sword axis must point down and backwards")

	var frame := Resolver.make_surface_frame(
		Vector3(-0.18, 0.92, -0.02),
		Vector3(-0.7, 0.1, 0.7),
		configured_axis,
		float(sword_profile.get("surface_offset", 0.018))
	)
	assert(frame != Transform3D.IDENTITY, "A valid hip surface should produce an attachment frame")
	assert(frame.origin.distance_to(Vector3(-0.18, 0.92, -0.02) + Vector3(-0.7, 0.1, 0.7).normalized() * 0.018) < 0.0001,
		"The hilt/grip origin must be anchored at the hip surface with a small clearance")
	assert(frame.basis.y.y < -0.65, "The sword's long axis must point predominantly down")
	assert(frame.basis.y.z < -0.25, "The sword's long axis must angle backwards, not forwards")
	assert(Resolver.is_down_and_back(frame), "Sword stow orientation must pass the down-and-back constraint")
	print("ANATOMICAL_EQUIPMENT_ATTACHMENT_TEST: PASS")
	quit(0)
