extends SceneTree
## Production-body visual harness for the native Ara garment builders.
## It deliberately renders generated geometry on the imported Ara wearer mesh.
## Skin deformation remains a separate integration gate until garment skin transfer is wired.

const MODEL_PATH := "res://art/characters/ara_runtime/ara_player_female_body.glb"
const OUTPUT_DIR := "res://build/ara-native-garment-preview"
const VIEW_SIZE := Vector2i(900, 1100)
const UNITS_PER_METRE := 10.0

const EXTRACTOR = preload("res://scripts/garments/ara_runtime_garment_surface_extractor.gd")
const SURFACE_ASSEMBLER = preload("res://scripts/garments/ara_runtime_body_surface_assembler.gd")
const BODY = preload("res://scripts/garments/ara_runtime_body.gd")
const TOP = preload("res://scripts/garments/ara_runtime_bikini_top_geometry.gd")
const BOTTOM = preload("res://scripts/garments/ara_runtime_bikini_bottom_geometry.gd")
const SKIRT = preload("res://scripts/garments/ara_runtime_skirt_geometry.gd")

var camera: Camera3D
var garment_nodes: Dictionary = {}
var report: Dictionary = {"model": MODEL_PATH, "generated": {}, "renders": []}

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    root.size = VIEW_SIZE
    var packed := load(MODEL_PATH) as PackedScene
    if packed == null:
        _fail("Could not load production Ara player body: " + MODEL_PATH)
        return
    var wearer := packed.instantiate() as Node3D
    if wearer == null:
        _fail("Production Ara player GLB did not instantiate as Node3D.")
        return

    var stage := Node3D.new()
    stage.name = "AraNativeGarmentPreview"
    root.add_child(stage)
    stage.add_child(wearer)

    var extracted: Dictionary = EXTRACTOR.new().extract(wearer, "female")
    if not extracted.get("ok", false):
        _fail("Live wearer extraction failed: " + String(extracted.get("error", "unknown error")))
        return
    var assembled: Dictionary = SURFACE_ASSEMBLER.assemble(extracted)
    if not assembled.get("ok", false):
        _fail("Live wearer surface assembly failed: " + String(assembled.get("error", "unknown error")))
        return
    var body_result: Dictionary = BODY.create(assembled.surface)
    if not body_result.get("ok", false):
        _fail("Ara body coordinate model failed: " + String(body_result.get("error", "unknown error")))
        return
    var body = body_result.body
    report["anatomy_vertices"] = body.coords.size() / 3
    report["fitting_vertices"] = body.info.size()
    report["piercing_faces"] = int(assembled.get("piercing_face_count", 0))
    report["landmark_source"] = String(assembled.get("landmark_source", "unknown"))

    var top_result: Dictionary = TOP.build(body, "female")
    if not top_result.get("ok", false):
        _fail("Native bikini top failed on production player body: " + String(top_result.get("error", "unknown error")))
        return
    _add_mesh_group(extracted, "bikini_top", [
        {"mesh": top_result.cups[0], "color": Color("#b94c78")},
        {"mesh": top_result.cups[1], "color": Color("#b94c78")}
    ])
    for mesh in top_result.piping:
        _add_mesh_group(extracted, "bikini_top", [{"mesh": mesh, "color": Color("#f0b5c8")}])
    for mesh in top_result.strings:
        _add_mesh_group(extracted, "bikini_top", [{"mesh": mesh, "color": Color("#f0b5c8")}])
    report["generated"]["bikini_top"] = {
        "cups": top_result.cups.size(),
        "piping": top_result.piping.size(),
        "strings": top_result.strings.size(),
        "diagnostics": top_result.diagnostics
    }

    var bottom_result: Dictionary = BOTTOM.build(body)
    if not bottom_result.get("ok", false):
        _fail("Native bikini bottom failed on production player body: " + String(bottom_result.get("error", "unknown error")))
        return
    _add_mesh_group(extracted, "bikini_bottom", [
        {"mesh": bottom_result.front, "color": Color("#477ca8")},
        {"mesh": bottom_result.back, "color": Color("#477ca8")},
        {"mesh": bottom_result.gusset, "color": Color("#477ca8")}
    ])
    for mesh in bottom_result.front_trims + bottom_result.back_trims + bottom_result.side_seams:
        _add_mesh_group(extracted, "bikini_bottom", [{"mesh": mesh, "color": Color("#a9d5ed")}])
    report["generated"]["bikini_bottom"] = {
        "front": _mesh_vertex_count(bottom_result.front),
        "back": _mesh_vertex_count(bottom_result.back),
        "gusset": _mesh_vertex_count(bottom_result.gusset),
        "front_trims": bottom_result.front_trims.size(),
        "back_trims": bottom_result.back_trims.size(),
        "side_seams": bottom_result.side_seams.size(),
        "diagnostics": bottom_result.diagnostics
    }

    var skirt_result: Dictionary = SKIRT.build(body, 45.0)
    if not skirt_result.get("ok", false):
        _fail("Native skirt failed on production player body: " + String(skirt_result.get("error", "unknown error")))
        return
    _add_mesh_group(extracted, "skirt", [
        {"mesh": skirt_result.mesh, "color": Color("#647b55")},
        {"mesh": skirt_result.waistband, "color": Color("#9eaa75")}
    ])
    report["generated"]["skirt"] = {
        "surface_vertices": _mesh_vertex_count(skirt_result.mesh),
        "waistband_vertices": _mesh_vertex_count(skirt_result.waistband),
        "skin_follow_coordinates": skirt_result.skin_at.size()
    }

    _create_lighting(stage)
    _create_camera(stage, wearer)
    var output_absolute := ProjectSettings.globalize_path(OUTPUT_DIR)
    DirAccess.make_dir_recursive_absolute(output_absolute)

    for group_name in ["all", "bikini_top", "bikini_bottom", "skirt"]:
        for key in garment_nodes:
            for node in garment_nodes[key]:
                node.visible = group_name == "all" or key == group_name
        for view in ["front", "back", "left", "right"]:
            _position_camera(view)
            await process_frame
            await process_frame
            await process_frame
            var image := root.get_texture().get_image()
            if image == null or image.is_empty():
                _fail("Godot returned an empty viewport image for %s-%s." % [group_name, view])
                return
            var path := output_absolute.path_join("%s-%s.png" % [group_name, view])
            var save_error := image.save_png(path)
            if save_error != OK:
                _fail("Could not save visual preview %s (error %d)." % [path, save_error])
                return
            report["renders"].append(path.get_file())
            print("ARA_NATIVE_GARMENT_RENDER_OK group=%s view=%s path=%s" % [group_name, view, path])

    report["status"] = "production_body_geometry_rendered"
    report["note"] = "Static fit preview on the imported production wearer mesh. Live garment skin transfer/deformation is not yet asserted."
    var report_path := output_absolute.path_join("preview-report.json")
    var file := FileAccess.open(report_path, FileAccess.WRITE)
    if file == null:
        _fail("Could not write preview report.")
        return
    file.store_string(JSON.stringify(report, "\t"))
    file.close()
    print("ARA_NATIVE_GARMENT_PREVIEW_OK renders=%d" % report["renders"].size())
    quit(0)

func _add_mesh_group(extracted: Dictionary, group_name: String, parts: Array) -> void:
    var parent := extracted.get("targetParent") as Node3D
    if parent == null:
        _fail("Extracted wearer has no valid anatomy mesh parent.")
        return
    var target_transform: Transform3D = extracted.get("targetTransform", Transform3D.IDENTITY)
    if not garment_nodes.has(group_name):
        garment_nodes[group_name] = []
    for part in parts:
        var mesh_data: Dictionary = part.get("mesh", {})
        var mesh := _poly_mesh_to_array_mesh(mesh_data, part.get("color", Color.WHITE))
        if mesh == null:
            _fail("Could not convert generated %s polygon mesh to an ArrayMesh." % group_name)
            return
        var instance := MeshInstance3D.new()
        instance.name = "Preview_%s_%d" % [group_name, garment_nodes[group_name].size()]
        instance.mesh = mesh
        instance.transform = target_transform
        instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        parent.add_child(instance)
        garment_nodes[group_name].append(instance)

func _poly_mesh_to_array_mesh(data: Dictionary, color: Color) -> ArrayMesh:
    var positions: PackedFloat32Array = data.get("positions", PackedFloat32Array())
    var face_sizes: PackedByteArray = data.get("face_sizes", PackedByteArray())
    var face_verts: PackedInt32Array = data.get("face_verts", PackedInt32Array())
    var face_uvs: PackedInt32Array = data.get("face_uvs", PackedInt32Array())
    var uvs: PackedFloat32Array = data.get("uvs", PackedFloat32Array())
    if positions.is_empty() or positions.size() % 3 != 0 or face_verts.size() != _sum(face_sizes):
        return null
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var cursor := 0
    for face_size in face_sizes:
        for corner in range(1, int(face_size) - 1):
            for local_corner in [0, corner, corner + 1]:
                var vertex_index := int(face_verts[cursor + local_corner])
                if vertex_index < 0 or vertex_index >= positions.size() / 3:
                    return null
                var offset := vertex_index * 3
                st.set_uv(_uv_for_corner(face_uvs, uvs, cursor + local_corner, vertex_index))
                st.add_vertex(Vector3(positions[offset], positions[offset + 1], positions[offset + 2]) / UNITS_PER_METRE)
        cursor += int(face_size)
    st.generate_normals()
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = 0.72
    material.cull_mode = BaseMaterial3D.CULL_DISABLED
    st.set_material(material)
    return st.commit()

func _uv_for_corner(face_uvs: PackedInt32Array, uvs: PackedFloat32Array, face_corner: int, vertex_index: int) -> Vector2:
    if face_uvs.size() == 0 or uvs.size() % 2 != 0:
        return Vector2.ZERO
    var uv_index := face_uvs[face_corner] if face_corner < face_uvs.size() else vertex_index
    if uv_index < 0 or uv_index * 2 + 1 >= uvs.size():
        return Vector2.ZERO
    return Vector2(uvs[uv_index * 2], 1.0 - uvs[uv_index * 2 + 1])

func _mesh_vertex_count(data: Dictionary) -> int:
    var positions: PackedFloat32Array = data.get("positions", PackedFloat32Array())
    return positions.size() / 3

func _create_lighting(stage: Node3D) -> void:
    var environment := Environment.new()
    environment.background_mode = Environment.BG_COLOR
    environment.background_color = Color("#252a30")
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = Color("#b8c0c9")
    environment.ambient_light_energy = 0.38
    environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    var world := WorldEnvironment.new()
    world.environment = environment
    stage.add_child(world)
    var light := DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-24.0, -28.0, 0.0)
    light.light_energy = 1.1
    light.shadow_enabled = false
    stage.add_child(light)

func _create_camera(stage: Node3D, wearer: Node3D) -> void:
    camera = Camera3D.new()
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.size = 2.15
    camera.current = true
    stage.add_child(camera)
    var bounds := _world_bounds(wearer)
    report["wearer_bounds"] = {"position": bounds.position, "size": bounds.size}
    var centre := bounds.get_center()
    camera.set_meta("centre", centre)
    camera.size = maxf(bounds.size.y * 1.12, 1.5)
    camera.set_meta("distance", maxf(maxf(bounds.size.y, bounds.size.x), bounds.size.z) * 2.4)

func _position_camera(view: String) -> void:
    var centre: Vector3 = camera.get_meta("centre")
    var distance: float = camera.get_meta("distance")
    match view:
        "front": camera.position = centre + Vector3(0.0, 0.0, distance)
        "back": camera.position = centre + Vector3(0.0, 0.0, -distance)
        "left": camera.position = centre + Vector3(-distance, 0.0, 0.0)
        "right": camera.position = centre + Vector3(distance, 0.0, 0.0)
    camera.look_at(centre, Vector3.UP)

func _world_bounds(node: Node3D) -> AABB:
    var result := AABB()
    var found := false
    var meshes: Array[MeshInstance3D] = []
    _collect_meshes(node, meshes)
    for instance in meshes:
        if instance.mesh == null:
            continue
        var box := instance.mesh.get_aabb()
        box = instance.global_transform * box
        result = box if not found else result.merge(box)
        found = true
    return result if found else AABB(Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 2.0, 1.0))

func _collect_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
    if node is MeshInstance3D and node.mesh != null:
        output.append(node as MeshInstance3D)
    for child in node.get_children():
        _collect_meshes(child, output)

func _sum(values: PackedByteArray) -> int:
    var total := 0
    for value in values:
        total += int(value)
    return total

func _fail(message: String) -> void:
    push_error(message)
    report["status"] = "failed"
    report["error"] = message
    var output_absolute := ProjectSettings.globalize_path(OUTPUT_DIR)
    DirAccess.make_dir_recursive_absolute(output_absolute)
    var file := FileAccess.open(output_absolute.path_join("preview-report.json"), FileAccess.WRITE)
    if file != null:
        file.store_string(JSON.stringify(report, "\t"))
        file.close()
    quit(1)
