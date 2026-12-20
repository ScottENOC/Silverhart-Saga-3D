extends Node
## The visible half of a bow shot. DuelBody poses the arms; this node makes the bow itself
## move with them: the string follows the string hand (V-shaped while drawn, straight when
## not), the limbs flex with the draw, and the arrow sits on the string, flies, and sticks.
##
## It reads the skeleton's current pose and a planned BowExchange, and writes only the bow's
## own visuals (string segments, the "draw" blend shape, the arrow). It never moves a bone.

const BowExchange := preload("res://scripts/combat_anim/bow_exchange.gd")
const BOW_PATH := "res://art/characters/ara_runtime/props/silverhart_bow.glb"
const ARROW_PATH := "res://art/characters/ara_runtime/props/silverhart_arrow.glb"
const FULL_DRAW_PULL_M := 0.45 ## how far the string is pulled behind its braced position at full draw
const STRING_RADIUS := 0.0022

var _skeleton: Skeleton3D
var _body: RefCounted
var _scale := 1.0
var _weapon_bone := -1
var _bow: Node3D
var _owns_bow := false
var _stave: MeshInstance3D
var _draw_shape := -1
var _braced_string: Node3D
var _markers := {}
var _segments: Array[MeshInstance3D] = []
var _arrow: Node3D
var _string_material: StandardMaterial3D
var _state := {}
var _released := {} ## arrow pose captured the frame the string let go
var _active := false


## Finds (or, for previews with no equipped bow, creates) the bow on the character.
## `arrow_parent` is where the flying arrow lives; it is placed in world space.
func setup(skeleton: Skeleton3D, body: RefCounted, arrow_parent: Node) -> bool:
	_skeleton = skeleton
	_body = body
	_scale = float(body.scale)
	_weapon_bone = skeleton.find_bone("WeaponR")
	if _weapon_bone < 0:
		return false
	var attachment := skeleton.get_node_or_null("Equipment_weapon")
	if attachment != null:
		_bow = attachment.get_node_or_null("silverhart_bow") as Node3D
	if _bow == null:
		if not ResourceLoader.exists(BOW_PATH):
			return false
		var hold := BoneAttachment3D.new()
		hold.bone_name = "WeaponR"
		hold.name = "BowRigStandIn"
		skeleton.add_child(hold)
		_bow = (load(BOW_PATH) as PackedScene).instantiate() as Node3D
		hold.add_child(_bow)
		_owns_bow = true
	for marker in ["TipTop", "TipBottom", "TipTopDrawn", "TipBottomDrawn", "ArrowRest"]:
		var node := _bow.find_child(marker, true, false) as Node3D
		if node == null:
			return false
		_markers[marker] = node.position
	_stave = _bow.find_child("Stave", true, false) as MeshInstance3D
	if _stave != null and _stave.mesh != null:
		_draw_shape = _stave.find_blend_shape_by_name("draw")
	_braced_string = _bow.find_child("Bowstring", true, false) as Node3D
	if not ResourceLoader.exists(ARROW_PATH):
		return false
	_arrow = (load(ARROW_PATH) as PackedScene).instantiate() as Node3D
	_arrow.top_level = true
	_arrow.visible = false
	arrow_parent.add_child(_arrow)
	_string_material = StandardMaterial3D.new()
	_string_material.albedo_color = Color(0.62, 0.56, 0.42)
	_string_material.roughness = 0.9
	for i in 2:
		var segment := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = STRING_RADIUS
		mesh.bottom_radius = STRING_RADIUS
		mesh.height = 1.0
		mesh.radial_segments = 5
		mesh.rings = 1
		segment.mesh = mesh
		segment.material_override = _string_material
		segment.top_level = true
		segment.visible = false
		_bow.add_child(segment)
		_segments.append(segment)
	_skeleton.skeleton_updated.connect(_on_skeleton_updated)
	return true


func teardown() -> void:
	finish()
	if is_instance_valid(_skeleton) and _skeleton.skeleton_updated.is_connected(_on_skeleton_updated):
		_skeleton.skeleton_updated.disconnect(_on_skeleton_updated)
	for segment in _segments:
		if is_instance_valid(segment):
			segment.queue_free()
	_segments.clear()
	if is_instance_valid(_arrow):
		_arrow.queue_free()
	if _owns_bow and is_instance_valid(_bow) and is_instance_valid(_bow.get_parent()):
		_bow.get_parent().queue_free()


## Starts driving the bow. `exchange` is a planned BowExchange.
func begin(exchange: RefCounted) -> void:
	_state = {"exchange": exchange, "t": 0.0}
	_released = {}
	_active = true
	if _braced_string != null:
		_braced_string.visible = false


## Called every frame by the player with the exchange clock.
func set_time(t: float) -> void:
	if _active:
		_state["t"] = t


## Puts the bow back to rest: braced string showing, limbs relaxed, arrow gone.
func finish() -> void:
	_active = false
	_state = {}
	for segment in _segments:
		segment.visible = false
	if is_instance_valid(_arrow):
		_arrow.visible = false
	if _braced_string != null:
		_braced_string.visible = true
	_set_draw(0.0)


func _on_skeleton_updated() -> void:
	if _active:
		render()


## Updates the string, limbs and arrow for the current clock. Reads bone poses as they are now.
func render() -> void:
	var ex: RefCounted = _state.get("exchange")
	if ex == null:
		return
	var t: float = _state["t"]
	var plan: Dictionary = ex.arrow
	var bow_world: Transform3D = _skeleton.global_transform * _skeleton.get_bone_global_pose(_weapon_bone)
	var top_b: Vector3 = bow_world * _markers["TipTop"]
	var bottom_b: Vector3 = bow_world * _markers["TipBottom"]
	var mid_b := (top_b + bottom_b) * 0.5
	var back: Vector3 = (-bow_world.basis.z).normalized() ## toward the archer
	var fist: Vector3 = _body.left_fist_world()
	var t_release: float = plan["t_release"]
	var hooked: bool = t >= BowExchange.T_NOCK and t < t_release + 0.04

	# String pull: the hand while hooked, then a damped spring once it lets go.
	var pull := 0.0
	if hooked:
		pull = maxf(0.0, (fist - mid_b).dot(back)) * smoothstep(BowExchange.T_NOCK, BowExchange.T_NOCK + 0.12, t)
		_state["pull"] = pull
	elif t >= t_release + 0.04:
		var since := t - (t_release + 0.04)
		var start: float = _state.get("pull", 0.0)
		pull = start * exp(-since / 0.07) * cos(since * 46.0) * 0.35
	var draw := clampf(pull / (FULL_DRAW_PULL_M * _scale), 0.0, 1.15)
	_set_draw(draw)
	var top := top_b.lerp(bow_world * _markers["TipTopDrawn"], draw)
	var bottom := bottom_b.lerp(bow_world * _markers["TipBottomDrawn"], draw)
	var apex := (top + bottom) * 0.5 + back * pull
	if hooked:
		# The string comes onto the hand over a moment instead of snapping to it.
		apex = apex.lerp(fist, smoothstep(BowExchange.T_NOCK, BowExchange.T_NOCK + 0.12, t))
	_place(_segments[0], top, apex)
	_place(_segments[1], apex, bottom)

	_render_arrow(t, plan, ex, bow_world, fist)


func _render_arrow(t: float, plan: Dictionary, ex: RefCounted, bow_world: Transform3D, fist: Vector3) -> void:
	var t_release: float = plan["t_release"]
	if t < BowExchange.T_NOCK:
		_arrow.visible = false
		return
	var tail: Vector3
	var dir: Vector3
	if t < t_release:
		var rest: Vector3 = bow_world * _markers["ArrowRest"]
		tail = fist
		dir = (rest - fist).normalized()
		_released = {"tail": tail, "dir": dir}
	else:
		var u_max := float(plan.get("land_u", 1.0)) if String(plan["outcome"]) == "miss" else 1.0
		var flown: Dictionary = ex.arrow_at(minf(t, t_release + float(plan["flight_t"]) * u_max))
		tail = flown["pos"]
		dir = flown["dir"]
		var u := minf(float(flown["u"]), u_max)
		# Ease from where the string actually let go onto the planned path.
		if not _released.is_empty():
			var fade := 1.0 - smoothstep(0.0, 0.45, u)
			var planned_start: Dictionary = ex.arrow_at(t_release)
			tail += ((_released["tail"] as Vector3) - (planned_start["pos"] as Vector3)) * fade
			dir = ((_released["dir"] as Vector3).slerp(dir, 1.0 - fade)).normalized()
		if String(plan["outcome"]) == "block" and t > plan["t_contact"]:
			# Stuck in the shield: follows the shield as it takes the blow.
			var then: Dictionary = ex.sample("d", plan["t_contact"])
			var now: Dictionary = ex.sample("d", t)
			tail += (now["fist"] as Vector3) - (then["fist"] as Vector3)
	var grow := smoothstep(BowExchange.T_NOCK, BowExchange.T_NOCK + 0.1, t)
	_arrow.visible = t < float(plan["stuck_until"])
	_arrow.global_transform = Transform3D(_basis_along(dir).scaled(Vector3.ONE * maxf(_scale * grow, 0.001)), tail)


## Basis whose +Y runs along `dir` (the arrow model's long axis).
static func _basis_along(dir: Vector3) -> Basis:
	var y := dir.normalized()
	var x := y.cross(Vector3.UP)
	if x.length_squared() < 1e-6:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	return Basis(x, y, x.cross(y))


func _set_draw(value: float) -> void:
	if _stave != null and _draw_shape >= 0:
		_stave.set_blend_shape_value(_draw_shape, value)


func _place(segment: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var span := b - a
	var length := span.length()
	if length < 1e-5:
		segment.visible = false
		return
	segment.visible = true
	segment.global_transform = Transform3D(_basis_along(span).scaled(Vector3(_scale, length, _scale)), (a + b) * 0.5)
