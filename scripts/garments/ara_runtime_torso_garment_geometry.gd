class_name AraRuntimeTorsoGarmentGeometry
extends RefCounted
## First procedural upper-body pattern block: a fitted, sleeveless torso garment.
## It is built from the live wearer's torso/hip surface and transferred to their rig.
## Sleeves, collars and loose drape are separate pattern pieces planned as follow-ups.

const DEFAULTS := {
	"ease_dm": 0.035,
	"hem_depth_dm": 0.012,
	"tile": 0.25,
	"relax": 2,
	"lower_fraction": 0.06,
	"upper_fraction": 0.94
}

static func build(body: AraRuntimeBody, appearance: Dictionary = {}) -> Dictionary:
	if body == null or body.info.size() != body.regions.size() or body.face_verts.is_empty():
		return _failure("Torso garment requires a complete live Ara body surface.")
	var p := DEFAULTS.duplicate(true)
	p["ease_dm"] = clampf(float(appearance.get("torso_garment_ease_dm", p.ease_dm)), 0.005, 0.16)
	p["hem_depth_dm"] = clampf(float(appearance.get("torso_garment_hem_depth_dm", p.hem_depth_dm)), 0.0, 0.06)
	p["tile"] = clampf(float(appearance.get("torso_garment_tile", p.tile)), 0.05, 1.0)
	p["relax"] = clampi(int(appearance.get("torso_garment_relax", p.relax)), 0, 8)
	var hip_y := float(body.landmarks.get("hip_y", 0.0))
	var neck_y := float(body.landmarks.get("neck_y", 0.0))
	var span := neck_y - hip_y
	if span <= 0.05:
		return _failure("Live Ara torso landmarks have an invalid vertical span.")
	var lower_y := hip_y + span * clampf(float(appearance.get("torso_garment_lower_fraction", p.lower_fraction)), 0.0, 0.4)
	var upper_y := hip_y + span * clampf(float(appearance.get("torso_garment_upper_fraction", p.upper_fraction)), 0.6, 1.0)
	if upper_y <= lower_y:
		return _failure("Torso garment pattern has an invalid hem-to-neck range.")
	var covers := func(info: Dictionary, point: Vector3) -> bool:
		var region := int(info.get("region", 255))
		return region in [AraRuntimeBody.REGION_TORSO, AraRuntimeBody.REGION_HIPS] and point.y >= lower_y and point.y <= upper_y
	var offset := func(_info: Dictionary, _point: Vector3) -> float:
		return float(p.ease_dm)
	var built := AraRuntimeShellGeometry.build_shell(body, {
		"covers": covers,
		"offset": offset,
		"hem_depth": float(p.hem_depth_dm),
		"tile": float(p.tile),
		"relax": int(p.relax)
	})
	if not built.get("ok", false):
		return _failure(String(built.get("error", "Live torso garment shell construction failed.")))
	var mesh: Dictionary = built.mesh
	if mesh.get("positions", PackedFloat32Array()).is_empty() or mesh.get("ref", PackedInt32Array()).size() != mesh.get("positions", PackedFloat32Array()).size() / 3:
		return _failure("Torso garment shell did not preserve source-vertex skin references.")
	var covered_faces := 0
	for value in built.get("covered", PackedByteArray()):
		if int(value) > 0:
			covered_faces += 1
	return {
		"ok": true,
		"mesh": mesh,
		"diagnostics": {
			"covered_faces": covered_faces,
			"ease_dm": float(p.ease_dm),
			"lower_y": lower_y,
			"upper_y": upper_y,
			"pattern": "fitted_sleeveless_torso_shell"
		}
	}

static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
