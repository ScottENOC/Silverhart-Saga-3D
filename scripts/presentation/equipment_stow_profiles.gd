extends RefCounted
## Item-specific attachment data for equipment when it is carried but not held.
## Positions and rotations are local to the named skeleton bone.
##
## Surface-backed fields are preferred when a reviewed anatomical mask exists.
## The bone transform remains a temporary fallback for bodies not yet painted.

const PROFILES := {
	# Right-hand draw: grip/hilt at the character's left hip. The prop's authored
	# long axis is +Y, so this axis makes the blade point down and backwards (-Z
	# in Ara skeleton space), never up. The surface resolver aligns +Z to the
	# outward hip normal while preserving this down/back axis.
	"sword": {
		"bone_aliases": ["Hips", "Hip", "Pelvis"],
		"surface_region": "hip_left",
		"surface_min_weight": 0.25,
		"surface_max_samples": 0,
		"surface_offset": 0.018,
		"blade_axis": Vector3(0.0, -0.88, -0.47).normalized(),
		"position": Vector3(-0.16, -0.10, -0.09),
		"rotation_degrees": Vector3(15.0, 0.0, 180.0)
	}
}


static func get_profile(prop_id: String) -> Dictionary:
	if not PROFILES.has(prop_id):
		return {}
	return (PROFILES[prop_id] as Dictionary).duplicate(true)
