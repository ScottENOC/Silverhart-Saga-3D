extends RefCounted
## Item-specific attachment data for equipment when it is carried but not held.
## Positions and rotations are local to the named skeleton bone.
##
## These are presentation profiles only. Inventory/equipment state remains owned
## by CharacterState. Keep weapon-family placement here so every actor uses the
## same stow rules and future authored profiles can tune individual items.

const PROFILES := {
	# One-handed sword: scabbard on the left hip for a cross-body right-hand draw.
	"sword": {
		"bone_aliases": ["Hips", "Hip", "Pelvis"],
		"position": Vector3(-0.16, -0.10, -0.09),
		"rotation_degrees": Vector3(15.0, 0.0, 180.0)
	},
	# Knives and daggers sit on the belt. Offset to the opposite hip from the
	# sword so a character can carry more than one without sharing one mount.
	"knife": {
		"bone_aliases": ["Hips", "Hip", "Pelvis"],
		"position": Vector3(0.16, -0.08, -0.08),
		"rotation_degrees": Vector3(0.0, 0.0, 90.0)
	},
	"axe": {
		"bone_aliases": ["Spine2", "Spine1", "Chest", "Spine", "Hips", "Pelvis"],
		"position": Vector3(-0.20, 0.08, -0.12),
		"rotation_degrees": Vector3(0.0, 0.0, 90.0)
	},
	"mace": {
		"bone_aliases": ["Spine2", "Spine1", "Chest", "Spine", "Hips", "Pelvis"],
		"position": Vector3(0.20, 0.08, -0.12),
		"rotation_degrees": Vector3(0.0, 0.0, -90.0)
	},
	"club": {
		"bone_aliases": ["Spine2", "Spine1", "Chest", "Spine", "Hips", "Pelvis"],
		"position": Vector3(-0.20, 0.08, -0.12),
		"rotation_degrees": Vector3(0.0, 0.0, 90.0)
	},
	# Long hafted weapons and bows are carried diagonally across the back.
	"spear": {
		"bone_aliases": ["Spine2", "Spine1", "Chest", "Spine"],
		"position": Vector3(0.10, 0.10, -0.16),
		"rotation_degrees": Vector3(25.0, 0.0, -35.0)
	},
	"silverhart_bow": {
		"bone_aliases": ["Spine2", "Spine1", "Chest", "Spine"],
		"position": Vector3(-0.12, 0.10, -0.15),
		"rotation_degrees": Vector3(-20.0, 0.0, 35.0)
	}
}


static func get_profile(prop_id: String) -> Dictionary:
	if not PROFILES.has(prop_id):
		return {}
	return (PROFILES[prop_id] as Dictionary).duplicate(true)


static func get_profile_for_item(item_id: String) -> Dictionary:
	var prop_id := ""
	match item_id:
		"sword", "sword_arrow_deflection", "starforged_blade":
			prop_id = "sword"
		"dagger", "featherweight_dagger":
			prop_id = "knife"
		"axe", "hatchet":
			prop_id = "axe"
		"spear", "stormcaller_spear":
			prop_id = "spear"
		"bow", "nightowl_bow", "hunting_bow":
			prop_id = "silverhart_bow"
		"club", "ashenwood_club":
			prop_id = "club"
		"mace":
			prop_id = "mace"
	return get_profile(prop_id)
