extends RefCounted
## Item-specific attachment data for equipment when it is carried but not held.
## Positions and rotations are local to the named skeleton bone.
##
## These are initial placement values, not animation data. The sword transform
## deliberately lives in one profile so it can be tuned from an in-game preview
## without changing the shared equipment attachment or IK code.

const PROFILES := {
	# Starting one-handed swords are drawn with the right hand, so the scabbard
	# belongs on the character's left hip for a cross-body draw. The blade points
	# down and angles slightly behind the character. The prop's authored long
	# axis is assumed to be +Y; confirm exact local orientation in-game.
	"sword": {
		"bone_aliases": ["Hips", "Hip", "Pelvis"],
		"surface_region": "hip_left",
		"surface_min_weight": 0.25,
		"surface_max_samples": 0,
		"surface_offset": 0.018,
		"blade_axis": Vector3(0.0, -0.88, -0.47).normalized(),
		"fallback_surface_normal": Vector3.LEFT,
		"position": Vector3(-0.16, -0.10, -0.09)
	}
}


static func get_profile(prop_id: String) -> Dictionary:
	if not PROFILES.has(prop_id):
		return {}
	return (PROFILES[prop_id] as Dictionary).duplicate(true)
