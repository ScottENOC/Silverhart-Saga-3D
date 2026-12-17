extends SceneTree
## Renders still frames of exchanges: godot --path . --script res://tools/anim_lab/render.gd -- out variant kind a_yaw d_yaw [view] [times]
const Actor := preload("res://scripts/presentation/ara_character_actor.gd")
const Body := preload("res://scripts/combat_anim/duel_body.gd")
const Exchange := preload("res://scripts/combat_anim/duel_exchange.gd")
const StandIns := preload("res://scripts/combat_anim/duel_stand_ins.gd")
const ShieldMount := preload("res://scripts/presentation/shield_mount.gd")
const Hex := preload("res://scripts/core/hex_grid.gd")

func _initialize() -> void:
	_run.call_deferred()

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
	var centres := [Vector3.ZERO, Hex.axial_to_world(Vector2i(1, 0))]
	for c in centres:
		var ring := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.radial_segments = 6
		mesh.top_radius = 1.22
		mesh.bottom_radius = 1.22
		mesh.height = 0.02
		ring.mesh = mesh
		ring.rotation.y = PI / 2
		ring.position = c + Vector3(0, -0.011, 0)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.36, 0.42, 0.3)
		ring.material_override = m
		root.add_child(ring)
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
		var base_pose := []
		var body = Body.new()
		body.setup(a, sk)
		a.animation_player.stop(true)
		if a.skeleton_retargeter: a.skeleton_retargeter.active = false
		var hold := BoneAttachment3D.new()
		hold.bone_name = "WeaponR"
		sk.add_child(hold)
		hold.add_child((load("res://art/characters/ara_runtime/props/sword.glb") as PackedScene).instantiate())
		var mount: Node3D = ShieldMount.create(sk)
		sk.add_child(mount)
		var board := StandIns.shield()
		board.position = Vector3(0, 0.09, 0.073) # board centre in the shield asset frame
		board.rotation = Vector3.ZERO
		mount.add_child(board)
		var shield := mount
		specs.append({"actor": a, "body": body, "base": body.save_pose(), "shield": shield})
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0]
	var jobs: Array = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	for job in jobs:
		var ex = Exchange.new()
		var has_shield: bool = job.get("shield", true)
		ex.plan({"body": specs[0].body, "centre": centres[0], "yaw": float(job.ay), "has_shield": has_shield},
			{"body": specs[1].body, "centre": centres[1], "yaw": float(job.dy), "has_shield": has_shield},
			job.get("result", {}), {"variant": job.variant, "kind": job.kind, "seed": 1})
		var mid: Vector3 = (centres[0] + centres[1]) * 0.5
		var axis: Vector3 = (centres[1] - centres[0]).normalized()
		var across := axis.cross(Vector3.UP).normalized()
		var view: String = job.get("view", "side")
		var from: Vector3 = mid + across * 5.0 + Vector3(0, 1.5, 0)
		if view == "quarter": from = mid + (across * 0.8 - axis * 0.6).normalized() * 4.8 + Vector3(0, 2.4, 0)
		if view == "other": from = mid + (-across * 0.8 + axis * 0.6).normalized() * 4.8 + Vector3(0, 2.2, 0)
		var up_axis := Vector3.UP
		var aim_at := mid + Vector3(0, 0.95, 0)
		if view == "top":
			from = mid + Vector3(0, 5.0, 0)
			up_axis = across
			aim_at = mid
		elif view == "near": from = mid + across * 3.6 + Vector3(0, 1.3, 0)
		elif view == "farside": from = mid - across * 3.6 + Vector3(0, 1.3, 0)
		cam.look_at_from_position(from, aim_at, up_axis)
		var index := 0
		for t in job.times:
			var when := float(t)
			var i := 0
			var last := {}
			for who in ["a", "d"]:
				var s = specs[i]
				var f: Dictionary = ex.sample(who, when)
				var xf := Transform3D(Basis(Vector3.UP, f.root_yaw), f.root_pos)
				s.actor.global_transform = xf
				s.body.load_pose(s.base)
				var out: Dictionary = s.body.solve(f, xf)
				s.shield.visible = has_shield
				last[who] = out
				i += 1
			await process_frame
			await process_frame
			if job.has("focus"):
				var who: String = job.focus
				var at: Vector3 = last[who].grip if job.get("part", "grip") == "grip" else last[who].fist
				cam.fov = 28
				cam.look_at_from_position(at + across * 0.85 + Vector3(0, 0.12, 0) + axis * float(job.get("shift", 0.0)), at)
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s_%02d.png" % [out_dir, job.name, index])
			index += 1
	quit()
