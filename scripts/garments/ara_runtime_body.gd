class_name AraRuntimeBody
extends RefCounted
## Native port of the TypeScript Ara garment Body coordinate model.
## Positions use Ara XYZ decimetres; theta is radians, with zero facing +Z.

const REGION_HEAD := 0
const REGION_NECK := 1
const REGION_TORSO := 2
const REGION_HIPS := 3
const REGION_UPPERARM := 4
const REGION_LOWERARM := 5
const REGION_HAND := 6
const REGION_UPPERLEG := 7
const REGION_LOWERLEG := 8
const REGION_FOOT := 9

var coords := PackedFloat32Array()
var normals := PackedFloat32Array()
var regions := PackedByteArray()
var face_sizes := PackedByteArray()
var face_verts := PackedInt32Array()
var info: Array[Dictionary] = []
var side_labels := PackedInt32Array()
var landmarks: Dictionary = {}
var _joint_positions: Dictionary = {}
var _joint_indices: Dictionary = {}
var _by_region: Dictionary = {}


static func create(surface: Dictionary) -> Dictionary:
	var body := AraRuntimeBody.new()
	body.coords = surface.get("coords", PackedFloat32Array())
	body.normals = surface.get("normals", PackedFloat32Array())
	body.regions = surface.get("regions", PackedByteArray())
	body.face_sizes = surface.get("face_sizes", PackedByteArray())
	body.face_verts = surface.get("face_verts", PackedInt32Array())
	body.side_labels = surface.get("side_labels", PackedInt32Array())
	body._joint_positions = surface.get("joint_positions", {})
	body._joint_indices = surface.get("joints", {})
	if body.coords.size() != body.regions.size() * 3 or body.normals.size() != body.coords.size():
		return {"ok": false, "error": "Ara Body received inconsistent coordinate, normal and region arrays."}
	if not body.side_labels.is_empty() and body.side_labels.size() != body.regions.size():
		return {"ok": false, "error": "Ara Body side labels do not match its fitting vertices."}
	if body.regions.is_empty():
		return {"ok": false, "error": "Ara Body received no fitting vertices."}
	var built := body._build_coordinate_model()
	if not built.ok:
		return built
	return {"ok": true, "body": body}


func joint(name: String) -> Vector3:
	var value: Variant = _joint_positions.get(name, _joint_positions.get(name + "____head", null))
	if value != null:
		return _as_vector3(value)
	var indices: Array = _joint_indices.get(name, _joint_indices.get(name + "____head", []))
	if indices.is_empty():
		return Vector3.ZERO
	var total := Vector3.ZERO
	for vertex in indices:
		total += p(int(vertex))
	return total / float(indices.size())


func axis(region: int, side: int) -> Array[Vector3]:
	var names: Array = _limb_bones(region)
	if names.is_empty():
		return []
	return [_joint_with_side(String(names[0]), side), _joint_with_side(String(names[1]), side)]


func verts(region: int, side: int = 0) -> Array[int]:
	var output: Array[int] = []
	for vertex in _by_region.get(region, []):
		if side == 0 or int(info[vertex].side) == side:
			output.append(vertex)
	return output


func p(vertex: int) -> Vector3:
	var offset := vertex * 3
	return Vector3(coords[offset], coords[offset + 1], coords[offset + 2])


func _build_coordinate_model() -> Dictionary:
	var head_min := INF
	var head_max := -INF
	var torso_z := 0.0
	var torso_count := 0
	var head_z := 0.0
	var head_count := 0
	for vertex in range(regions.size()):
		var region := int(regions[vertex])
		if region == 255:
			continue
		if not _by_region.has(region):
			_by_region[region] = []
		_by_region[region].append(vertex)
		var position := p(vertex)
		if region == REGION_HEAD:
			head_min = minf(head_min, position.y)
			head_max = maxf(head_max, position.y)
			head_z += position.z
			head_count += 1
		elif region == REGION_TORSO:
			torso_z += position.z
			torso_count += 1
	if head_count == 0 or torso_count == 0:
		return {"ok": false, "error": "Ara Body requires both head and torso fitting vertices."}

	var left_hip := _joint_with_side("upperleg01", 1)
	var right_hip := _joint_with_side("upperleg01", -1)
	var neck := joint("neck01____head")
	var left_shoulder := _joint_with_side("upperarm01", 1)
	var right_shoulder := _joint_with_side("upperarm01", -1)
	var hip_y := (left_hip.y + right_hip.y) * 0.5
	var neck_y := neck.y
	var shoulder_x := (absf(left_shoulder.x) + absf(right_shoulder.x)) * 0.5
	if absf(neck_y - hip_y) < 0.000001 or absf(head_max - head_min) < 0.000001:
		return {"ok": false, "error": "Ara Body has a degenerate torso or head landmark axis."}
	landmarks = {
		"shoulder_x": shoulder_x,
		"hip_y": hip_y,
		"neck_y": neck_y,
		"torso_z": torso_z / float(torso_count),
		"chin_y": head_min,
		"crown_y": head_max,
		"head_z": head_z / float(head_count)
	}

	info.resize(regions.size())
	var limb_frames: Dictionary = {}
	for vertex in range(regions.size()):
		var region := int(regions[vertex])
		var position := p(vertex)
		var side := _side_for_vertex(vertex, position)
		var trunk_t := (position.y - hip_y) / (neck_y - hip_y)
		var trunk_theta := atan2(position.x, position.z - float(landmarks.torso_z))
		var lateral := absf(position.x)
		if region == 255:
			info[vertex] = {"region": region, "side": side, "t": 0.0, "theta": 0.0, "tt": trunk_t, "tth": trunk_theta, "ax": lateral}
		elif region in [REGION_TORSO, REGION_HIPS, REGION_NECK]:
			info[vertex] = {"region": region, "side": side, "t": trunk_t, "theta": trunk_theta, "tt": trunk_t, "tth": trunk_theta, "ax": lateral}
		elif region == REGION_HEAD:
			info[vertex] = {
				"region": region, "side": side,
				"t": (position.y - head_min) / (head_max - head_min),
				"theta": atan2(position.x, position.z - float(landmarks.head_z)),
				"tt": trunk_t, "tth": trunk_theta, "ax": lateral
			}
		else:
			var key := "%d:%d" % [region, side]
			if not limb_frames.has(key):
				var endpoints := axis(region, side)
				if endpoints.size() != 2:
					return {"ok": false, "error": "Ara Body is missing limb-axis landmarks for region %d, side %d." % [region, side]}
				var a: Vector3 = endpoints[0]
				var b: Vector3 = endpoints[1]
				var delta := b - a
				var length := delta.length()
				if length < 0.000001:
					return {"ok": false, "error": "Ara Body has a zero-length limb axis for region %d, side %d." % [region, side]}
				var direction := delta / length
				var reference := Vector3.UP if region == REGION_FOOT else Vector3(0.0, 0.0, 1.0)
				var front := _normalise(reference - direction * reference.dot(direction))
				var lateral_axis := front.cross(direction)
				limb_frames[key] = {"a": a, "d": direction, "len": length, "side": lateral_axis, "front": front}
			var frame: Dictionary = limb_frames[key]
			var relative: Vector3 = position - frame.a
			var t := relative.dot(frame.d) / float(frame.len)
			var theta := atan2(relative.dot(frame.side) * -1.0, relative.dot(frame.front))
			info[vertex] = {"region": region, "side": side, "t": t, "theta": theta, "tt": trunk_t, "tth": trunk_theta, "ax": lateral}
	return {"ok": true}


func _side_for_vertex(vertex: int, position: Vector3) -> int:
	if side_labels.size() == regions.size() and int(side_labels[vertex]) in [-1, 1]:
		return int(side_labels[vertex])
	return 1 if position.x >= 0.0 else -1


func _joint_with_side(base: String, side: int) -> Vector3:
	return joint("%s.%s____head" % [base, "L" if side > 0 else "R"])


func _limb_bones(region: int) -> Array:
	match region:
		REGION_UPPERARM: return ["upperarm01", "lowerarm01"]
		REGION_LOWERARM: return ["lowerarm01", "wrist"]
		REGION_HAND: return ["wrist", "finger3-3"]
		REGION_UPPERLEG: return ["upperleg01", "lowerleg01"]
		REGION_LOWERLEG: return ["lowerleg01", "foot"]
		REGION_FOOT: return ["foot", "toe3-1"]
	return []


static func _normalise(value: Vector3) -> Vector3:
	var length := value.length()
	return value / length if length > 0.000000001 else Vector3.ZERO


static func _as_vector3(value: Variant) -> Vector3:
	if value is Vector3:
		return value
	if value is Array or value is PackedFloat32Array or value is PackedFloat64Array:
		if value.size() >= 3:
			return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return Vector3.ZERO


static func hash3(x: float, y: float, z: float) -> float:
	var value := sin(x * 127.1 + y * 311.7 + z * 74.7) * 43758.5453
	return value - floor(value)


static func noise3(x: float, y: float, z: float) -> float:
	var xi := floori(x)
	var yi := floori(y)
	var zi := floori(z)
	var xf := x - float(xi)
	var yf := y - float(yi)
	var zf := z - float(zi)
	var u := _smooth(xf)
	var v := _smooth(yf)
	var w := _smooth(zf)
	var x00 := lerpf(hash3(xi, yi, zi), hash3(xi + 1, yi, zi), u)
	var x10 := lerpf(hash3(xi, yi + 1, zi), hash3(xi + 1, yi + 1, zi), u)
	var x01 := lerpf(hash3(xi, yi, zi + 1), hash3(xi + 1, yi, zi + 1), u)
	var x11 := lerpf(hash3(xi, yi + 1, zi + 1), hash3(xi + 1, yi + 1, zi + 1), u)
	return lerpf(lerpf(x00, x10, v), lerpf(x01, x11, v), w)


static func _smooth(value: float) -> float:
	return value * value * (3.0 - 2.0 * value)
