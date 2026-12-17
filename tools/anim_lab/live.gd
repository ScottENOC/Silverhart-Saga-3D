extends SceneTree
## Renders the live pipeline (clip + retarget + DuelModifier) at chosen times.
const Actor := preload("res://scripts/presentation/ara_character_actor.gd")
const Presenter := preload("res://scripts/combat_anim/combat_animation_presenter.gd")
const StandIns := preload("res://scripts/combat_anim/duel_stand_ins.gd")
const ShieldMount := preload("res://scripts/presentation/shield_mount.gd")
const Hex := preload("res://scripts/core/hex_grid.gd")

func _initialize() -> void:
	_run.call_deferred()

func _node(id: String, sex: String, at: Vector3, yaw: float) -> Node3D:
	var node := HexActorPresentation.new()
	root.add_child(node)
	node.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	var model := Actor.new()
	model.name = "CharacterModel"
	node.add_child(model)
	model.configure("res://art/characters/ara_runtime/ara_player_%s_body.glb" % sex)
	return node

func _run() -> void:
	root.size = Vector2i(480, 420)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.6, 0.66)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.72)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.6, 0)
	root.add_child(sun)
	var c := [Vector3.ZERO, Hex.axial_to_world(Vector2i(1, 0))]
	var a := _node("a", "male", c[0], float(OS.get_environment("AYAW")) if OS.get_environment("AYAW") != "" else -1.0)
	var d := _node("d", "female", c[1], float(OS.get_environment("DYAW")) if OS.get_environment("DYAW") != "" else 2.2)
	for i in 4: await process_frame
	for n in [a, d]:
		var sk = n.get_node("CharacterModel")._find_skeleton(n.get_node("CharacterModel").model_root)
		var hold := BoneAttachment3D.new()
		hold.bone_name = "WeaponR"
		sk.add_child(hold)
		var blade: Node3D = (load("res://art/characters/ara_runtime/props/sword.glb") as PackedScene).instantiate()
		hold.add_child(blade)
		n.set_meta("sword", blade)
		var mount: Node3D = ShieldMount.create(sk)
		sk.add_child(mount)
		var board := StandIns.shield()
		board.position = Vector3(0, 0.09, 0.073)
		mount.add_child(board)
		n.set_meta("board", board)
	var rec := {}
	for pair in [["a", a], ["d", d]]:
		var skx: Skeleton3D = pair[1].get_node("CharacterModel")._find_skeleton(pair[1].get_node("CharacterModel").model_root)
		skx.skeleton_updated.connect(func() -> void:
			var h: Vector3 = skx.get_bone_global_pose(skx.find_bone("RightHand")).origin
			var tip: Vector3 = skx.get_bone_global_pose(skx.find_bone("RightHandIndex4")).origin
			var hl: Vector3 = skx.get_bone_global_pose(skx.find_bone("LeftHand")).origin
			var tl: Vector3 = skx.get_bone_global_pose(skx.find_bone("LeftHandIndex4")).origin
			rec[pair[0]] = [h.distance_to(tip), hl.distance_to(tl)]
		)
	for pair in [["RightHand", Color.RED], ["RightHandIndex4", Color.GREEN], ["RightHandThumb4", Color.YELLOW], ["LeftHand", Color.BLUE]]:
		var skm: Skeleton3D = a.get_node("CharacterModel")._find_skeleton(a.get_node("CharacterModel").model_root)
		var at := BoneAttachment3D.new()
		at.bone_name = pair[0]
		skm.add_child(at)
		var dot := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.008
		sph.height = 0.016
		dot.mesh = sph
		var mat := StandardMaterial3D.new()
		mat.albedo_color = pair[1]
		mat.no_depth_test = true
		dot.material_override = mat
		at.add_child(dot)
	var cam := Camera3D.new()
	cam.fov = 35
	root.add_child(cam)
	var mid: Vector3 = (c[0] + c[1]) * 0.5
	var across: Vector3 = ((c[1] - c[0]) as Vector3).normalized().cross(Vector3.UP).normalized()
	cam.look_at_from_position(mid + across * (float(OS.get_environment("CAMD")) if OS.get_environment("CAMD") != "" else 3.6) + Vector3(0, 1.3, 0), mid + Vector3(0, 0.95, 0))
	var presenter := Presenter.new()
	root.add_child(presenter)
	await process_frame
	var args := OS.get_cmdline_user_args()
	var result: Dictionary = JSON.parse_string(args[1])
	result["action_type"] = "attack"
	result["actor_id"] = "a"
	result["target_id"] = "d"
	if result.has("skip"):
		var tok: Array[String] = ["Sword idle (guard)"]
		print(a.get_node("CharacterModel").start_interaction_animation(tok, 0.0))
	elif result.has("direct"):
		presenter.player.play(a, d, result, {"variant": result["variant"], "kind": result["kind"], "defender_has_shield": true, "attacker_has_shield": true, "seed": 1})
	elif result.has("block"):
		presenter.player.play(a, d, result, {"variant": "block", "kind": result["block"], "defender_has_shield": true, "attacker_has_shield": true, "seed": 1})
	else:
		presenter.present(result, {"a": a, "d": d}, null)
	if OS.get_environment("NOMOD") != "":
		for n2 in [a, d]:
			var sk2: Skeleton3D = n2.get_node("CharacterModel")._find_skeleton(n2.get_node("CharacterModel").model_root)
			sk2.get_node("DuelModifier").active = false
			if OS.get_environment("NOMOD") == "all":
				for ch in sk2.get_children():
					if ch is SkeletonModifier3D: ch.active = false
	presenter.player.set_process(false)
	var times: Array = JSON.parse_string(args[2])
	var now := 0.0
	var index := 0
	for t in times:
		while now < float(t) - 0.001:
			presenter.player._process(1.0 / 30.0)
			now += 1.0 / 30.0
			await process_frame
		await process_frame
		print("t=%.2f fingertip-to-wrist  a: R %.3f L %.3f   d: R %.3f L %.3f" % [now, rec.get("a", [0, 0])[0], rec.get("a", [0, 0])[1], rec.get("d", [0, 0])[0], rec.get("d", [0, 0])[1]])
		var ex = presenter.player.exchange
		if ex != null and presenter.player.playing:
			var f: Dictionary = ex.sample("a", now)
			var sword: Node3D = a.get_meta("sword")
			var at := sword.global_transform.origin
			var dir := sword.global_transform.basis.y.normalized()
			var db: Node3D = d.get_meta("board")
			var face: Vector3 = db.global_transform.origin + db.global_transform.basis.z.normalized() * 0.0125
			var point: Vector3 = f.grip + f.blade * 0.62
			if now > 1.09 and now < 1.25:
				var dsk: Skeleton3D = d.get_node("CharacterModel")._find_skeleton(d.get_node("CharacterModel").model_root)
				var res: Dictionary = dsk.get_node("DuelModifier").last_result
				var mount: Node3D = db.get_parent()
				var df: Dictionary = ex.sample("d", now)
				print("MOUNT fist err %.3f  board face vs predicted %.3f  normal off %.1f deg  target fist vs frame %.3f" % [mount.global_transform.origin.distance_to(res.fist), face.distance_to(res.shield), rad_to_deg(mount.global_transform.basis.z.normalized().angle_to(df.normal)), (res.fist as Vector3).distance_to(df.fist)])
				var ct: Dictionary = ex.contacts[0]
				print("BLOCKCHECK blade point (planned reach %.2f) to real shield face centre %.3f m; planned target to face %.3f m" % [ct.s, (f.grip + f.blade * float(ct.s)).distance_to(face), (ct.target as Vector3).distance_to(face)])
			print("t=%.2f sword grip off %.3f m, blade off %.1f deg" % [now, at.distance_to(f.grip), rad_to_deg(dir.angle_to(f.blade))])
		if args.size() > 5 and args[5] == "nomod":
			for n2 in [a, d]:
				var sk2 = n2.get_node("CharacterModel")._find_skeleton(n2.get_node("CharacterModel").model_root)
				sk2.get_node("DuelModifier").active = false
		if args.size() > 4:
			var sw: Node3D = a.get_meta("sword")
			cam.fov = 28
			d.visible = false
			var look := sw.global_transform.origin
			var views := {"side": across * 0.55, "top": Vector3(0.0, 0.55, 0.12), "front": ((c[1] - c[0]) as Vector3).normalized() * 0.55 + Vector3(0, 0.08, 0)}
			cam.near = 0.02
			var offset: Vector3 = views[args[4]]
			cam.look_at_from_position(look + offset, look, Vector3.UP if args[4] != "top" else across)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s_%02d.png" % [args[0], args[3], index])
		index += 1
	quit()
