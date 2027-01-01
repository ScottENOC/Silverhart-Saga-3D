extends SceneTree
## Renders still frames of a bow shot with the real bow and arrow props.
## xvfb-run -a godot --path . --rendering-driver vulkan --script res://tools/anim_lab/render_bow.gd -- out_dir variant kind view "t1,t2,..." [a_yaw d_yaw]
const Actor := preload("res://scripts/presentation/ara_character_actor.gd")
const Body := preload("res://scripts/combat_anim/duel_body.gd")
const Exchange := preload("res://scripts/combat_anim/bow_exchange.gd")
const BowRig := preload("res://scripts/combat_anim/bow_rig.gd")
const StandIns := preload("res://scripts/combat_anim/duel_stand_ins.gd")
const ShieldMount := preload("res://scripts/presentation/shield_mount.gd")
const Hex := preload("res://scripts/core/hex_grid.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0]
	var variant: String = args[1]
	var kind: String = args[2]
	var view: String = args[3]
	var times: PackedStringArray = args[4].split(",")
	var a_yaw := float(args[5]) if args.size() > 5 else 1.0
	var d_yaw := float(args[6]) if args.size() > 6 else 2.0
	root.size = Vector2i(560, 440)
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
	var centres := [Vector3.ZERO, Hex.axial_to_world(Vector2i(1, 0))]
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(14, 14)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.36, 0.42, 0.3)
	ground.material_override = gm
	ground.position = Vector3(0.9, -0.002, 0)
	root.add_child(ground)
	var cam := Camera3D.new()
	cam.fov = 35
	root.add_child(cam)
	var specs := []
	for sex in ["male", "female"]:
		var a = Actor.new()
		root.add_child(a)
		a.configure("res://art/characters/ara_runtime/ara_player_%s_body.glb" % sex)
		for i in 3: await process_frame
		a.animation_player.play("Sword idle (guard)")
		a.animation_player.seek(0.0, true)
		await process_frame
		await process_frame
		var sk: Skeleton3D = a._find_skeleton(a.model_root)
		var body = Body.new()
		body.setup(a, sk)
		a.animation_player.stop(true)
		if a.skeleton_retargeter: a.skeleton_retargeter.active = false
		var spec := {"actor": a, "body": body, "base": body.save_pose(), "skeleton": sk}
		if sex == "male":
			# Equip the bow the way the game does: an Equipment_weapon attachment holding the prop.
			var hold := BoneAttachment3D.new()
			hold.name = "Equipment_weapon"
			hold.bone_name = "WeaponR"
			sk.add_child(hold)
			var prop := (load("res://art/characters/ara_runtime/props/silverhart_bow.glb") as PackedScene).instantiate()
			prop.name = "silverhart_bow"
			hold.add_child(prop)
		else:
			var hold := BoneAttachment3D.new()
			hold.bone_name = "WeaponR"
			sk.add_child(hold)
			hold.add_child((load("res://art/characters/ara_runtime/props/sword.glb") as PackedScene).instantiate())
			var mount: Node3D = ShieldMount.create(sk)
			sk.add_child(mount)
			var board := StandIns.shield()
			board.position = Vector3(0, 0.09, 0.073)
			mount.add_child(board)
			spec["shield"] = mount
		specs.append(spec)
	var ex = Exchange.new()
	ex.plan({"body": specs[0].body, "centre": centres[0], "yaw": a_yaw, "has_shield": false},
		{"body": specs[1].body, "centre": centres[1], "yaw": d_yaw, "has_shield": true},
		{}, {"variant": variant, "kind": kind, "seed": 1})
	var rig = BowRig.new()
	root.add_child(rig)
	rig.setup(specs[0].skeleton, specs[0].body, root)
	rig.begin(ex)
	specs[1].shield.visible = true
	var mid: Vector3 = (centres[0] + centres[1]) * 0.5
	var axis: Vector3 = (centres[1] - centres[0]).normalized()
	var across := axis.cross(Vector3.UP).normalized()
	var index := 0
	for ts in times:
		var when := float(ts)
		var last := {}
		for i in 2:
			var who := "a" if i == 0 else "d"
			var s = specs[i]
			var f: Dictionary = ex.sample(who, when)
			var xf := Transform3D(Basis(Vector3.UP, f.root_yaw), f.root_pos)
			s.actor.global_transform = xf
			s.body.load_pose(s.base)
			last[who] = s.body.solve(f, xf)
		var from: Vector3 = mid + across * 4.6 + Vector3(0, 1.4, 0)
		var aim_at := mid + Vector3(0, 1.0, 0)
		if view == "front":
			from = centres[0] - axis * 3.2 + across * 1.3 + Vector3(0, 1.7, 0)
			aim_at = centres[0] + axis * 0.8 + Vector3(0, 1.3, 0)
		elif view == "close":
			var f: Dictionary = ex.sample("a", when)
			from = centres[0] + Basis(Vector3.UP, f.root_yaw) * Vector3(0.2, 1.6, 2.4)
			aim_at = centres[0] + Basis(Vector3.UP, f.root_yaw) * Vector3(0.3, 1.45, -0.2)
		elif view == "top":
			from = mid + Vector3(0, 5.5, 0.01)
			aim_at = mid
		cam.look_at_from_position(from, aim_at, Vector3.UP)
		rig.set_time(when)
		rig.render()
		await process_frame
		rig.set_time(when)
		rig.render()
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s_%s_%02d.png" % [out_dir, variant, view, index])
		index += 1
	quit()
