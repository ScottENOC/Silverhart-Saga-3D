class_name AraRuntimeGarmentGeometryCache
extends RefCounted
## Persistent cache for completed runtime garment geometry. Entries contain only
## serializable mesh arrays and metadata, never live Godot scene or rig objects.

const CACHE_FORMAT_VERSION := 1
const CACHE_DIRECTORY := "user://ara_runtime_garment_geometry_cache"

static func load_parts(identity: String) -> Dictionary:
	if identity.is_empty():
		return {"hit": false, "reason": "missing_identity"}
	var path := _entry_path(identity)
	if not FileAccess.file_exists(path):
		return {"hit": false, "reason": "not_found"}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"hit": false, "reason": "unreadable"}
	var payload: Variant = file.get_var(false)
	file.close()
	if not payload is Dictionary or int(payload.get("format", -1)) != CACHE_FORMAT_VERSION:
		return {"hit": false, "reason": "invalid_payload"}
	if String(payload.get("identity", "")) != identity:
		return {"hit": false, "reason": "identity_mismatch"}
	var parts: Variant = payload.get("parts", null)
	if not _valid_parts(parts):
		return {"hit": false, "reason": "invalid_parts"}
	return {"hit": true, "parts": parts}

static func save_parts(identity: String, parts: Variant) -> bool:
	if identity.is_empty() or not _valid_parts(parts):
		return false
	var directory := ProjectSettings.globalize_path(CACHE_DIRECTORY)
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		push_warning("Could not create Ara garment geometry cache directory.")
		return false
	var file := FileAccess.open(_entry_path(identity), FileAccess.WRITE)
	if file == null:
		push_warning("Could not write Ara garment geometry cache entry.")
		return false
	file.store_var({"format": CACHE_FORMAT_VERSION, "identity": identity, "parts": parts}, false)
	file.flush()
	var error := file.get_error()
	file.close()
	return error == OK

static func _entry_path(identity: String) -> String:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(identity.to_utf8_buffer())
	return CACHE_DIRECTORY + "/" + hashing.finish().hex_encode() + ".bin"

static func _valid_parts(value: Variant) -> bool:
	if not value is Array or value.is_empty():
		return false
	for value_part in value:
		if not value_part is Dictionary:
			return false
		var part: Dictionary = value_part
		var positions: Variant = part.get("positions", null)
		var normals: Variant = part.get("normals", null)
		var uvs: Variant = part.get("uvs", null)
		var indices: Variant = part.get("indices", null)
		var joints: Variant = part.get("joints", null)
		var weights: Variant = part.get("weights", null)
		if not positions is PackedFloat32Array or positions.is_empty() or positions.size() % 3 != 0:
			return false
		var count: int = int(positions.size() / 3)
		if not normals is PackedFloat32Array or normals.size() != positions.size():
			return false
		if not uvs is PackedFloat32Array or uvs.size() != count * 2:
			return false
		if not indices is PackedInt32Array or indices.is_empty() or indices.size() % 3 != 0:
			return false
		if not joints is PackedInt32Array or joints.size() != count * 4:
			return false
		if not weights is PackedFloat32Array or weights.size() != joints.size():
			return false
	return true
