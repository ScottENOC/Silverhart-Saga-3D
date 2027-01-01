extends Node
## Plays one planned exchange on two Ara characters. It borrows each actor's visual root,
## drives it frame by frame, then hands both back at their own hex centres. The characters'
## logical hex positions are never touched.

signal contact(event: Dictionary)
signal finished

const DuelBody := preload("res://scripts/combat_anim/duel_body.gd")
const DuelExchange := preload("res://scripts/combat_anim/duel_exchange.gd")
const BowExchange := preload("res://scripts/combat_anim/bow_exchange.gd")
const BowRig := preload("res://scripts/combat_anim/bow_rig.gd")
const DuelModifier := preload("res://scripts/combat_anim/duel_modifier.gd")
const OWNER := &"combat_exchange"
const GUARD_CLIP := "Sword idle (guard)"

var exchange: RefCounted
var elapsed := 0.0
var playing := false
var _sides := {}
var _fired := {}
var _rig: Node ## BowRig for the current archer, if any
var _rig_owner := 0 ## instance id of the archer the rig belongs to
var _held := {} ## actors still standing in the ready stance: instance id -> {spec, origin, yaw}


func _ready() -> void:
	set_process(false)


func is_busy() -> bool:
	return playing


func has_holds() -> bool:
	return not _held.is_empty()


func duration() -> float:
	return exchange.duration if exchange != null else 0.0


## attacker / defender: the HexActorPresentation nodes. Returns false (and plays nothing)
## when either cannot take part, so callers can carry on without an animation.
func play(attacker: Node3D, defender: Node3D, result: Dictionary, options: Dictionary = {}) -> bool:
	if playing or attacker == null or defender == null:
		return false
	var specs := {}
	for pair in [["a", attacker], ["d", defender]]:
		var spec := _prepare(pair[1])
		if spec.is_empty():
			return false
		specs[pair[0]] = spec
	for who in specs:
		var lease: Dictionary = specs[who].node.acquire_choreography_motion(OWNER)
		if not bool(lease.get("ok", false)):
			if who == "d":
				specs["a"].node.release_choreography_motion(OWNER)
			return false
	_sides = specs
	for who in _sides:
		var guard: Array[String] = [GUARD_CLIP]
		_sides[who].ara.start_interaction_animation(guard, 0.12)

	var centres := {}
	for who in _sides:
		var node: Node3D = _sides[who].node
		centres[who] = node.global_transform.origin
	var is_bow := String(options.get("attacker_weapon", "sword")) == "bow"
	exchange = BowExchange.new() if is_bow else DuelExchange.new()
	exchange.plan(
		{"body": _sides.a.body, "centre": centres.a, "yaw": _yaw(_sides.a.node), "has_shield": bool(options.get("attacker_has_shield", false))},
		{"body": _sides.d.body, "centre": centres.d, "yaw": _yaw(_sides.d.node), "has_shield": bool(options.get("defender_has_shield", false))},
		result, options)
	_set_up_bow(is_bow)
	elapsed = 0.0
	_fired.clear()
	playing = true
	set_process(true)
	return true


func _prepare(node: Node3D) -> Dictionary:
	var ara := node.get_node_or_null("CharacterModel")
	if ara == null or not ara.has_method("start_interaction_animation") or ara.get("model_root") == null:
		return {}
	var skeleton := _find_skeleton(ara.get("model_root"))
	if skeleton == null:
		return {}
	var key := node.get_instance_id()
	if _held.has(key):
		var held_spec: Dictionary = _held[key].spec
		held_spec["held"] = true
		_held.erase(key)
		return held_spec
	var body: RefCounted = DuelBody.new()
	if not body.setup(node, skeleton):
		return {}
	var modifier: SkeletonModifier3D = skeleton.get_node_or_null("DuelModifier")
	if modifier == null:
		modifier = DuelModifier.new()
		modifier.name = "DuelModifier"
		skeleton.add_child(modifier)
	modifier.body = body
	modifier.frame = {}
	modifier.active = true
	return {"node": node, "ara": ara, "body": body, "modifier": modifier, "held": false}


func _process(delta: float) -> void:
	_watch_holds()
	if not playing:
		set_process(has_holds())
		return
	elapsed += delta
	var t := minf(elapsed, exchange.duration)
	for who in _sides:
		var spec: Dictionary = _sides[who]
		var frame: Dictionary = exchange.sample(who, t)
		if not spec.held:
			# Settling into the ready stance from ordinary idle.
			frame["weight"] = minf(float(frame["weight"]), smoothstep(0.0, 0.3, elapsed))
		var node: Node3D = spec.node
		var xf := Transform3D(Basis(Vector3.UP, frame.root_yaw).scaled(node.global_transform.basis.get_scale()), frame.root_pos)
		node.set_choreography_root_transform(OWNER, xf)
		spec.modifier.actor_xform = node.global_transform
		spec.modifier.frame = frame
	if _rig != null:
		_rig.set_time(t)
	for i in exchange.events.size():
		var event: Dictionary = exchange.events[i]
		if t >= float(event.t) and not _fired.has(i):
			_fired[i] = true
			_on_event(event)
	if elapsed >= exchange.duration:
		_finish()


func _on_event(event: Dictionary) -> void:
	if event.type == "fall":
		var clip: Array[String] = [String(event.clip)]
		_sides[event.who].ara.start_interaction_animation(clip, 0.1)
		return
	if event.type == "contact":
		contact.emit(event)
	# "nock" and "release" belong to the bow rig, which reads the clock itself.


## Gives the attacker a BowRig for a bow shot, and drops a leftover rig when they are not shooting.
func _set_up_bow(is_bow: bool) -> void:
	var attacker: Dictionary = _sides.get("a", {})
	if _rig != null and (not is_bow or _rig_owner != attacker.get("node").get_instance_id()):
		_drop_rig()
	if not is_bow or attacker.is_empty():
		return
	if _rig == null:
		var rig: Node = BowRig.new()
		var skeleton: Skeleton3D = attacker.body.skeleton
		if not rig.setup(skeleton, attacker.body, self):
			rig.free()
			return
		add_child(rig)
		_rig = rig
		_rig_owner = attacker.node.get_instance_id()
	_rig.begin(exchange)


func _drop_rig() -> void:
	if _rig != null:
		_rig.teardown()
		_rig.queue_free()
	_rig = null
	_rig_owner = 0


func _finish() -> void:
	if _rig != null:
		_rig.finish()
	playing = false
	var fallen := {}
	for event in exchange.events:
		if event.type == "fall":
			fallen[event.who] = true
	for who in _sides:
		var spec: Dictionary = _sides[who]
		var home: Dictionary = exchange.sample(who, exchange.duration)
		var node: Node3D = spec.node
		node.set_choreography_root_transform(OWNER, Transform3D(Basis(Vector3.UP, home.root_yaw), home.root_pos))
		node.release_choreography_motion(OWNER)
		if fallen.has(who):
			spec.modifier.frame = {}
			spec.modifier.active = false
			continue
		# Stay in the ready stance, planted, until the character moves or combat ends.
		home["weight"] = 1.0
		spec.modifier.actor_xform = node.global_transform
		spec.modifier.frame = home
		spec.held = true
		_held[node.get_instance_id()] = {"spec": spec, "origin": node.global_transform.origin, "yaw": _yaw(node)}
	_sides.clear()
	set_process(has_holds())
	finished.emit()


func release_all() -> void:
	for key in _held.keys():
		_release(key)
	_drop_rig()


func _release(key: int) -> void:
	var held: Dictionary = _held.get(key, {})
	_held.erase(key)
	if held.is_empty():
		return
	var spec: Dictionary = held.spec
	if is_instance_valid(spec.modifier):
		spec.modifier.frame = {}
		spec.modifier.active = false
	if is_instance_valid(spec.ara):
		spec.ara.call("play_idle")


func _watch_holds() -> void:
	for key in _held.keys():
		var held: Dictionary = _held[key]
		var node: Node3D = held.spec.node if is_instance_valid(held.spec.node) else null
		if node == null:
			_held.erase(key)
		elif node.global_transform.origin.distance_to(held.origin) > 0.03 or absf(wrapf(_yaw(node) - float(held.yaw), -PI, PI)) > 0.05:
			_release(key) # it was moved or turned by ordinary play
		elif node.choreography_motion_owner() != &"" and not playing:
			_release(key)


static func _yaw(node: Node3D) -> float:
	var forward := -node.global_transform.basis.orthonormalized().z
	return atan2(-forward.x, -forward.z)


static func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null
