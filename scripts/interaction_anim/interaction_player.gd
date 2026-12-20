extends Node
## World-owned player for paired interactions. Visual root motion is leased and never
## changes simulation coordinates; every exit path restores transforms and equipment.
signal finished(completed: bool)
const EmbraceBody := preload("res://scripts/interaction_anim/embrace_body.gd")
const Modifier := preload("res://scripts/combat_anim/duel_modifier.gd")
const INTERACTIONS := {"kiss": preload("res://scripts/interaction_anim/kiss_interaction.gd")}
const OWNER := &"paired_interaction"
var planner: Variant
var elapsed := 0.0
var playing := false
var _sides: Dictionary = {}

func _ready() -> void:
	set_process(false)

func is_busy() -> bool:
	return playing

func play(kind: String, initiator: Node3D, partner: Node3D) -> bool:
	if playing or not INTERACTIONS.has(kind) or initiator == null or partner == null or initiator == partner:
		return false
	var specs := {}
	for pair in [["a", initiator], ["b", partner]]:
		var spec := _prepare(pair[1])
		if spec.is_empty():
			return false
		specs[pair[0]] = spec
	var acquired: Array = []
	for who in ["a", "b"]:
		var actor: Node3D = specs[who].node
		var lease: Dictionary = actor.call("acquire_choreography_motion", OWNER)
		if not bool(lease.get("ok", false)):
			for held in acquired:
				specs[held].node.release_choreography_motion(OWNER)
			_cleanup_prepared(specs)
			return false
		acquired.append(who)
	_sides = specs
	var inputs := {}
	for who in ["a", "b"]:
		var spec: Dictionary = _sides[who]
		var actor: Node3D = spec.node
		var idle_tokens: Array[String] = ["idle"]
		spec.ara.start_interaction_animation(idle_tokens, 0.15)
		spec.home = actor.global_transform
		spec.stowed = _stow_held_items(spec.body.skeleton)
		var forward := -actor.global_transform.basis.orthonormalized().z
		inputs[who] = {"body": spec.body, "centre": actor.global_position, "yaw": atan2(-forward.x, -forward.z)}
		spec.modifier.active = true
	planner = INTERACTIONS[kind].new()
	planner.plan(inputs.a, inputs.b)
	elapsed = 0.0
	playing = true
	set_process(true)
	return true

func _prepare(actor: Node3D) -> Dictionary:
	var ara := actor.get_node_or_null("CharacterModel")
	if ara == null or not actor.has_method("acquire_choreography_motion") or ara.get("model_root") == null:
		return {}
	var skeletons: Array = (ara.get("model_root") as Node).find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return {}
	var body: Variant = EmbraceBody.new()
	if not body.setup_embrace(actor, skeletons[0]):
		return {}
	var modifier: Variant = skeletons[0].get_node_or_null("InteractionModifier")
	if modifier == null:
		modifier = Modifier.new()
		modifier.name = "InteractionModifier"
		skeletons[0].add_child(modifier)
	modifier.body = body
	modifier.frame = {}
	modifier.active = false
	return {"node": actor, "ara": ara, "body": body, "modifier": modifier}

func _cleanup_prepared(specs: Dictionary) -> void:
	for who in specs:
		var modifier: Variant = specs[who].modifier
		if is_instance_valid(modifier):
			modifier.frame = {}
			modifier.active = false

func _process(delta: float) -> void:
	if not playing:
		return
	for who in _sides:
		if not is_instance_valid(_sides[who].node):
			cancel()
			return
	elapsed += delta
	apply(minf(elapsed, planner.duration))
	if elapsed >= planner.duration:
		_end(true)

func _stow_held_items(skeleton: Skeleton3D) -> Array:
	var hidden := []
	for child in skeleton.get_children():
		var mount := child as BoneAttachment3D
		if mount == null or not mount.visible:
			continue
		if mount.bone_name.contains("Hand") or mount.bone_name.contains("ForeArm") or mount.bone_name.begins_with("Weapon"):
			mount.visible = false
			hidden.append(mount)
	return hidden

func apply(time: float) -> void:
	var frames := {}
	for who in ["a", "b"]:
		var frame: Dictionary = planner.sample(who, time)
		var actor: Node3D = _sides[who].node
		var scale := actor.global_transform.basis.get_scale()
		actor.call("set_choreography_root_transform", OWNER, Transform3D(Basis(Vector3.UP, frame.root_yaw).scaled(scale), frame.root_pos))
		frames[who] = frame
	var anchors := {}
	for who in ["a", "b"]:
		anchors[who] = _sides[who].body.anchors_for(frames[who], _sides[who].node.global_transform)
	for who in ["a", "b"]:
		var other := "b" if who == "a" else "a"
		planner.add_hands(who, frames[who], anchors[other])
		_sides[who].modifier.actor_xform = _sides[who].node.global_transform
		_sides[who].modifier.frame = frames[who]

func cancel() -> void:
	if playing:
		_end(false)

func _end(completed: bool) -> void:
	playing = false
	set_process(false)
	for who in _sides:
		var spec: Dictionary = _sides[who]
		for item in spec.stowed:
			if is_instance_valid(item):
				item.visible = true
		if is_instance_valid(spec.modifier):
			spec.modifier.frame = {}
			spec.modifier.active = false
		if is_instance_valid(spec.node):
			spec.node.set_choreography_root_transform(OWNER, spec.home)
			spec.node.release_choreography_motion(OWNER)
			if is_instance_valid(spec.ara):
				spec.ara.play_idle()
	_sides.clear()
	finished.emit(completed)
