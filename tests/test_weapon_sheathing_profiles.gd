extends SceneTree

const STOW_PROFILES = preload("res://scripts/presentation/equipment_stow_profiles.gd")

var _failures: int = 0


func _initialize() -> void:
	_test_supported_weapon_families()
	_test_profiles_are_distinct_and_bone_anchored()
	if _failures > 0:
		push_error("%d weapon sheathing assertion(s) failed." % _failures)
		quit(1)
		return
	print("Weapon sheathing profile tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _test_supported_weapon_families() -> void:
	for item_id in ["sword", "sword_arrow_deflection", "starforged_blade"]:
		_check(not STOW_PROFILES.get_profile_for_item(item_id).is_empty(), "%s should have a sword scabbard profile." % item_id)
	for item_id in ["dagger", "featherweight_dagger"]:
		_check(not STOW_PROFILES.get_profile_for_item(item_id).is_empty(), "%s should have a belt knife profile." % item_id)
	for item_id in ["axe", "hatchet", "mace", "club", "ashenwood_club"]:
		_check(not STOW_PROFILES.get_profile_for_item(item_id).is_empty(), "%s should have a back carry profile." % item_id)
	for item_id in ["spear", "stormcaller_spear", "bow", "nightowl_bow", "hunting_bow"]:
		_check(not STOW_PROFILES.get_profile_for_item(item_id).is_empty(), "%s should have a long-weapon back carry profile." % item_id)
	_check(STOW_PROFILES.get_profile_for_item("unknown_weapon").is_empty(), "Unknown weapons must fail closed rather than receive an invented carry position.")


func _test_profiles_are_distinct_and_bone_anchored() -> void:
	var sword := STOW_PROFILES.get_profile("sword")
	var knife := STOW_PROFILES.get_profile("knife")
	var spear := STOW_PROFILES.get_profile("spear")
	var bow := STOW_PROFILES.get_profile("silverhart_bow")
	_check(sword.has("bone_aliases") and sword.has("position") and sword.has("rotation_degrees"), "Every stow profile must define a bone and local transform.")
	_check(sword.get("position") != knife.get("position"), "Sword and knife belt mounts must not overlap.")
	_check(spear.get("bone_aliases") == bow.get("bone_aliases"), "Spear and bow should use the shared back carry bone family.")
