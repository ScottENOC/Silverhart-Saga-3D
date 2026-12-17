extends SceneTree
## Plays real exchanges through the presenter on actor presentations with Ara bodies.
const Actor := preload("res://scripts/presentation/ara_character_actor.gd")
const Presenter := preload("res://scripts/combat_anim/combat_animation_presenter.gd")
const Hex := preload("res://scripts/core/hex_grid.gd")

var failures := 0
var fake_simulation: RefCounted


func _initialize() -> void:
	var script := GDScript.new()
	script.source_code = "extends RefCounted\nvar is_in_combat := true\nfunc get_character(_id):\n\treturn null\n"
	script.reload()
	fake_simulation = script.new()
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", what)


func _make(id: String, sex: String, at: Vector3, yaw: float) -> Node3D:
	var node := HexActorPresentation.new()
	node.name = id
	root.add_child(node)
	node.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	var model := Actor.new()
	model.name = "CharacterModel"
	node.add_child(model)
	model.configure("res://art/characters/ara_runtime/ara_player_%s_body.glb" % sex)
	return node


func _yaw(node: Node3D) -> float:
	var f := -node.global_transform.basis.orthonormalized().z
	return atan2(-f.x, -f.z)


func _play(result: Dictionary, a_yaw: float, d_yaw: float) -> Dictionary:
	var centres := [Vector3.ZERO, Hex.axial_to_world(Vector2i(1, 0))]
	var attacker := _make("att", "male", centres[0], a_yaw)
	var defender := _make("def", "female", centres[1], d_yaw)
	for i in 4:
		await process_frame
	var presenter := Presenter.new()
	root.add_child(presenter)
	await process_frame
	var contacts := []
	presenter.contact.connect(func(e: Dictionary) -> void: contacts.append(e))
	var length: float = presenter.present(result, {"att": attacker, "def": defender}, fake_simulation)
	_check(length > 1.5, "presenter reported a duration")
	_check(presenter.is_busy(), "busy while playing")
	var guard := 0
	while presenter.is_busy() and guard < 400:
		await process_frame
		guard += 1
	_check(not presenter.is_busy(), "finished")
	_check(attacker.choreography_motion_owner() == &"" and defender.choreography_motion_owner() == &"", "root leases released")
	_check(attacker.global_transform.origin.distance_to(centres[0]) < 0.002, "attacker back at hex centre")
	fake_simulation.is_in_combat = true
	_check(defender.global_transform.origin.distance_to(centres[1]) < 0.002, "defender back at hex centre")
	var to_defender := atan2(-(centres[1].x - centres[0].x), -(centres[1].z - centres[0].z))
	_check(absf(wrapf(_yaw(attacker) - to_defender, -PI, PI)) < 0.01, "attacker faces defender")
	_check(presenter.player.has_holds(), "both fighters stay in the ready stance afterwards")
	# Moving a held fighter ends its stance; the end of combat ends the rest.
	attacker.global_transform = Transform3D(attacker.global_transform.basis, attacker.global_transform.origin + Vector3(0.5, 0, 0))
	await process_frame
	await process_frame
	_check(presenter.player.has_holds(), "the other fighter is still held after one moves")
	fake_simulation.is_in_combat = false
	await process_frame
	await process_frame
	_check(not presenter.player.has_holds(), "stances release when combat ends")
	var out := {"contacts": contacts, "defender_yaw": _yaw(defender), "to_attacker": to_defender + PI}
	attacker.queue_free()
	defender.queue_free()
	presenter.queue_free()
	await process_frame
	return out


func _run() -> void:
	var hit := await _play({"action_type": "attack", "actor_id": "att", "target_id": "def", "hit": true, "damage": 3}, 1.0, 2.0)
	_check(hit.contacts.size() == 1 and hit.contacts[0].outcome == "hit", "hit plays one contact")
	_check(absf(wrapf(hit.defender_yaw - 2.0, -PI, PI)) < 0.01, "a defender who is only hit keeps their facing")
	var parry := await _play({"action_type": "attack", "actor_id": "att", "target_id": "def", "hit": false, "parried": true}, 1.0, 2.0)
	_check(parry.contacts[0].outcome == "parry", "parry plays a parry")
	_check(absf(wrapf(parry.defender_yaw - parry.to_attacker, -PI, PI)) < 0.01, "a defender who parries ends facing the attacker")
	var miss := await _play({"action_type": "attack", "actor_id": "att", "target_id": "def", "hit": false}, 1.0, 2.0)
	_check(miss.contacts[0].outcome in ["miss", "dodge"], "no-shield miss is a miss or dodge")
	var protector_result := {"action_type": "attack", "actor_id": "att", "target_id": "def", "reactor_id": "ally", "parried": true}
	var presenter := Presenter.new()
	root.add_child(presenter)
	await process_frame
	_check(presenter.present(protector_result, {}, null) == 0.0, "a third-party parry is skipped")
	print("failures: ", failures)
	quit(1 if failures > 0 else 0)
