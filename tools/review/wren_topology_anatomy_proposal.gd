extends SceneTree
## Topology-aware, review-only proposal generator for Wren's first garment regions.
## Re-run trigger: extend finger channels along their mesh paths and tighten nipple islands.
##
## Spatial seed volumes are hypotheses only. Candidate weights are propagated over
## the source triangle-edge graph, not through Euclidean space. This avoids selecting
## a nearby but disconnected skin surface (for example, front-to-back torso leakage).
## It does not create production masks or modify the anatomy manifest.

const MODEL_PATH := "res://build/wren-native/Wren.glb"
const OUTPUT_PATH := "res://build/wren-anatomy-topology-proposal"
const MASK_SCRIPT := preload("res://scripts/characters/character_surface_region_mask.gd")
const SIZE := Vector2i(1200, 1000)
const MAX_GRAPH_HOPS := 5
const HOP_FALLOFF := 0.68
const PAIRED_REGION_MIDLINE_GAP := 0.008
const REGIONS := {
    "breast_left": [Vector3(-0.115, 1.190, 0.145), Vector3(0.070, 0.105, 0.065), Color("#ef476f")],
    "breast_right": [Vector3(0.115, 1.190, 0.145), Vector3(0.070, 0.105, 0.065), Color("#f78c6b")],
    "nipple_left": [Vector3(-0.115, 1.190, 0.198), Vector3(0.008, 0.008, 0.005), Color("#ff4d6d")],
    "nipple_right": [Vector3(0.115, 1.190, 0.198), Vector3(0.008, 0.008, 0.005), Color("#c9184a")],
    "chest_front_left": [Vector3(-0.090, 1.255, 0.145), Vector3(0.070, 0.060, 0.055), Color("#ffd166")],
    "chest_front_right": [Vector3(0.090, 1.255, 0.145), Vector3(0.070, 0.060, 0.055), Color("#06d6a0")],
    "pectoral_left": [Vector3(-0.125, 1.290, 0.055), Vector3(0.065, 0.055, 0.065), Color("#118ab2")],
    "pectoral_right": [Vector3(0.125, 1.290, 0.055), Vector3(0.065, 0.055, 0.065), Color("#9b5de5")],
    "sternum": [Vector3(0.0, 1.285, 0.155), Vector3(0.065, 0.175, 0.070), Color("#f4a261")],
    "underbust": [Vector3(0.0, 1.085, 0.115), Vector3(0.220, 0.030, 0.060), Color("#e9c46a")],
    "ribcage_left": [Vector3(-0.145, 1.105, 0.045), Vector3(0.100, 0.120, 0.090), Color("#2a9d8f")],
    "ribcage_right": [Vector3(0.145, 1.105, 0.045), Vector3(0.100, 0.120, 0.090), Color("#457b9d")],
    "clavicle_left": [Vector3(-0.105, 1.405, 0.025), Vector3(0.090, 0.035, 0.060), Color("#a8dadc")],
    "clavicle_right": [Vector3(0.105, 1.405, 0.025), Vector3(0.090, 0.035, 0.060), Color("#ffafcc")],
    "shoulder_left": [Vector3(-0.205, 1.365, 0.015), Vector3(0.070, 0.075, 0.075), Color("#f4a261")],
    "shoulder_right": [Vector3(0.205, 1.365, 0.015), Vector3(0.070, 0.075, 0.075), Color("#e76f51")],
    "upper_arm_left": [Vector3(-0.275, 1.225, 0.000), Vector3(0.060, 0.145, 0.060), Color("#2a9d8f")],
    "upper_arm_right": [Vector3(0.275, 1.225, 0.000), Vector3(0.060, 0.145, 0.060), Color("#457b9d")],
    "bicep_left": [Vector3(-0.285, 1.245, 0.045), Vector3(0.043, 0.095, 0.043), Color("#e9c46a")],
    "bicep_right": [Vector3(0.285, 1.245, 0.045), Vector3(0.043, 0.095, 0.043), Color("#f4a261")],
    "tricep_left": [Vector3(-0.285, 1.245, -0.045), Vector3(0.043, 0.095, 0.043), Color("#90be6d")],
    "tricep_right": [Vector3(0.285, 1.245, -0.045), Vector3(0.043, 0.095, 0.043), Color("#43aa8b")],
    "elbow_left": [Vector3(-0.325, 1.075, 0.000), Vector3(0.050, 0.055, 0.055), Color("#577590")],
    "elbow_right": [Vector3(0.325, 1.075, 0.000), Vector3(0.050, 0.055, 0.055), Color("#277da1")],
    "forearm_left": [Vector3(-0.405, 1.075, 0.090), Vector3(0.035, 0.085, 0.065), Color("#f94144")],
    "forearm_right": [Vector3(0.405, 1.075, 0.090), Vector3(0.035, 0.085, 0.065), Color("#f3722c")],
    "wrist_left": [Vector3(-0.460, 1.005, 0.190), Vector3(0.025, 0.025, 0.040), Color("#f8961e")],
    "wrist_right": [Vector3(0.460, 1.005, 0.190), Vector3(0.025, 0.025, 0.040), Color("#f9c74f")],
    "palm_left": [Vector3(-0.490, 0.960, 0.245), Vector3(0.025, 0.035, 0.045), Color("#90be6d")],
    "palm_right": [Vector3(0.490, 0.960, 0.245), Vector3(0.025, 0.035, 0.045), Color("#43aa8b")],
    "hand_back_left": [Vector3(-0.470, 0.960, 0.245), Vector3(0.012, 0.035, 0.035), Color("#4d908e")],
    "hand_back_right": [Vector3(0.470, 0.960, 0.245), Vector3(0.012, 0.035, 0.035), Color("#577590")],
    "thumb_left": [Vector3(-0.485, 0.985, 0.175), Vector3(0.035, 0.020, 0.014), Color("#f94144")],
    "thumb_right": [Vector3(0.485, 0.985, 0.175), Vector3(0.035, 0.020, 0.014), Color("#f3722c")],
    "index_finger_left": [Vector3(-0.535, 0.930, 0.215), Vector3(0.085, 0.016, 0.008), Color("#f8961e")],
    "index_finger_right": [Vector3(0.535, 0.930, 0.215), Vector3(0.085, 0.016, 0.008), Color("#f9c74f")],
    "middle_finger_left": [Vector3(-0.540, 0.930, 0.240), Vector3(0.090, 0.016, 0.008), Color("#90be6d")],
    "middle_finger_right": [Vector3(0.540, 0.930, 0.240), Vector3(0.090, 0.016, 0.008), Color("#43aa8b")],
    "ring_finger_left": [Vector3(-0.535, 0.930, 0.265), Vector3(0.085, 0.016, 0.008), Color("#4d908e")],
    "ring_finger_right": [Vector3(0.535, 0.930, 0.265), Vector3(0.085, 0.016, 0.008), Color("#577590")],
    "little_finger_left": [Vector3(-0.525, 0.930, 0.290), Vector3(0.075, 0.016, 0.008), Color("#277da1")],
    "little_finger_right": [Vector3(0.525, 0.930, 0.290), Vector3(0.075, 0.016, 0.008), Color("#7209b7")],
    "head": [Vector3(0.0, 1.585, 0.085), Vector3(0.095, 0.105, 0.090), Color("#f94144")],
    "face_front": [Vector3(0.0, 1.565, 0.145), Vector3(0.070, 0.070, 0.040), Color("#f3722c")],
    "ear_left": [Vector3(-0.090, 1.575, 0.075), Vector3(0.020, 0.035, 0.035), Color("#f8961e")],
    "ear_right": [Vector3(0.090, 1.575, 0.075), Vector3(0.020, 0.035, 0.035), Color("#f9c74f")],
    "neck_front": [Vector3(0.0, 1.445, 0.065), Vector3(0.045, 0.060, 0.035), Color("#90be6d")],
    "neck_back": [Vector3(0.0, 1.445, -0.045), Vector3(0.050, 0.065, 0.035), Color("#43aa8b")],
    "abdomen_front": [Vector3(0.0, 0.985, 0.105), Vector3(0.105, 0.090, 0.040), Color("#4d908e")],
    "flank_left": [Vector3(-0.125, 1.005, 0.005), Vector3(0.055, 0.125, 0.085), Color("#577590")],
    "flank_right": [Vector3(0.125, 1.005, 0.005), Vector3(0.055, 0.125, 0.085), Color("#277da1")],
    "upper_back_left": [Vector3(-0.090, 1.285, -0.065), Vector3(0.085, 0.115, 0.040), Color("#7209b7")],
    "upper_back_right": [Vector3(0.090, 1.285, -0.065), Vector3(0.085, 0.115, 0.040), Color("#b5179e")],
    "lower_back_left": [Vector3(-0.075, 1.035, -0.070), Vector3(0.080, 0.105, 0.040), Color("#f72585")],
    "lower_back_right": [Vector3(0.075, 1.035, -0.070), Vector3(0.080, 0.105, 0.040), Color("#4361ee")],
    "hip_left": [Vector3(-0.155, 0.865, 0.005), Vector3(0.070, 0.105, 0.095), Color("#4895ef")],
    "hip_right": [Vector3(0.155, 0.865, 0.005), Vector3(0.070, 0.105, 0.095), Color("#4cc9f0")],
    "glute_left": [Vector3(-0.095, 0.865, -0.075), Vector3(0.090, 0.085, 0.045), Color("#80ed99")],
    "glute_right": [Vector3(0.095, 0.865, -0.075), Vector3(0.090, 0.085, 0.045), Color("#b8f2e6")],
    "pubic_region": [Vector3(0.0, 0.815, 0.090), Vector3(0.075, 0.050, 0.035), Color("#ffd6a5")],
    "vulva_external": [Vector3(0.0, 0.835, 0.105), Vector3(0.070, 0.105, 0.065), Color("#f15bb5")],
    "pelvic_mons_pubis": [Vector3(0.0, 0.850, 0.120), Vector3(0.045, 0.025, 0.025), Color("#f4a261")],
    "pelvic_labia_majora_left": [Vector3(-0.030, 0.795, 0.105), Vector3(0.020, 0.030, 0.018), Color("#e76f51")],
    "pelvic_labia_majora_right": [Vector3(0.030, 0.795, 0.105), Vector3(0.020, 0.030, 0.018), Color("#2a9d8f")],
    "pelvic_clitoral_contact_proxy": [Vector3(0.0, 0.824, 0.108), Vector3(0.012, 0.012, 0.012), Color("#e63946")],
    "pelvic_perineal_surface": [Vector3(0.0, 0.765, 0.080), Vector3(0.040, 0.020, 0.030), Color("#9b5de5")],
    "pelvic_inguinal_fold_left": [Vector3(-0.105, 0.805, 0.115), Vector3(0.025, 0.045, 0.025), Color("#457b9d")],
    "pelvic_inguinal_fold_right": [Vector3(0.105, 0.805, 0.115), Vector3(0.025, 0.045, 0.025), Color("#06d6a0")],
    "inner_thigh_left": [Vector3(-0.075, 0.690, 0.025), Vector3(0.050, 0.145, 0.060), Color("#fdffb6")],
    "inner_thigh_right": [Vector3(0.075, 0.690, 0.025), Vector3(0.050, 0.145, 0.060), Color("#caffbf")],
    "thigh_left": [Vector3(-0.115, 0.690, 0.000), Vector3(0.075, 0.165, 0.080), Color("#9bf6ff")],
    "thigh_right": [Vector3(0.115, 0.690, 0.000), Vector3(0.075, 0.165, 0.080), Color("#a0c4ff")],
    "knee_left": [Vector3(-0.115, 0.445, 0.015), Vector3(0.055, 0.065, 0.065), Color("#bdb2ff")],
    "knee_right": [Vector3(0.115, 0.445, 0.015), Vector3(0.055, 0.065, 0.065), Color("#ffc6ff")],
    "calf_left": [Vector3(-0.115, 0.270, -0.005), Vector3(0.055, 0.125, 0.065), Color("#fffffc")],
    "calf_right": [Vector3(0.115, 0.270, -0.005), Vector3(0.055, 0.125, 0.065), Color("#e7c6ff")],
    "ankle_left": [Vector3(-0.115, 0.095, 0.005), Vector3(0.040, 0.055, 0.050), Color("#c8b6ff")],
    "ankle_right": [Vector3(0.115, 0.095, 0.005), Vector3(0.040, 0.055, 0.050), Color("#b8c0ff")],
    "foot_left": [Vector3(-0.115, 0.045, 0.105), Vector3(0.060, 0.040, 0.105), Color("#bbd0ff")],
    "foot_right": [Vector3(0.115, 0.045, 0.105), Vector3(0.060, 0.040, 0.105), Color("#caffbf")],
    "toes_left": [Vector3(-0.115, 0.035, 0.185), Vector3(0.055, 0.025, 0.045), Color("#ffd6a5")],
    "toes_right": [Vector3(0.115, 0.035, 0.185), Vector3(0.055, 0.025, 0.045), Color("#ffadad")]
}

var stage: Node3D
var camera: Camera3D
var mask_import_validation: Dictionary = {}


func _initialize() -> void:
    call_deferred("_run")


func _run() -> void:
    root.size = SIZE
    stage = Node3D.new()
    root.add_child(stage)
    _build_lighting()
    camera = Camera3D.new()
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.current = true
    stage.add_child(camera)

    var packed := load(MODEL_PATH) as PackedScene
    if packed == null:
        push_error("Missing native Wren build")
        quit(1)
        return
    var body := packed.instantiate() as Node3D
    stage.add_child(body)
    await process_frame

    # Ara uses MakeHuman breast.L____tail / breast.R____tail joint vertex groups
    # as the nipple references in its swimwear generator. The exported GLB may
    # retain these as breast bone rest tails; inspect and render them separately
    # from the existing guessed surface-projection markers.
    var ara_breast_joint_diagnostics := _find_ara_breast_joint_landmarks(body)
    _add_ara_breast_joint_markers(ara_breast_joint_diagnostics)

    var skin_surfaces: Array[Dictionary] = []
    var surface_inventory: Array[Dictionary] = []
    _collect_skin_surfaces(body, skin_surfaces, surface_inventory)
    print("GODOT_IMPORTED_SURFACE_INVENTORY=", JSON.stringify(surface_inventory))
    if skin_surfaces.is_empty():
        push_error("Skin_Anatomy surface not found")
        quit(1)
        return
    # Keep the first surface as the geometric-proposal reference. The authored
    # Ara mask is validated across every Skin_Anatomy surface below.
    var mesh_instance: MeshInstance3D = skin_surfaces[0]["mesh_instance"]
    var surface_index: int = skin_surfaces[0]["surface_index"]
    var arrays: Array = skin_surfaces[0]["arrays"]
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
    var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
    if vertices.is_empty() or indices.is_empty():
        push_error("Source surface has no indexed geometry")
        quit(1)
        return

    var adjacency := _build_adjacency(vertices.size(), indices)
    var candidate_weights: Dictionary = {}
    var counts: Dictionary = {}
    var seeds: Dictionary = {}
    for region_id in REGIONS:
        if region_id == "vulva_external":
            if uv2.size() != vertices.size():
                push_error(
                    "Ara vulva/mons mask TEXCOORD_1.y missing or mismatched: "
                    + str(uv2.size()) + " UV2 values for " + str(vertices.size()) + " vertices"
                )
                quit(1)
                return
            var mask_report_file := FileAccess.open("res://vulva-mons-mask-report.json", FileAccess.READ)
            if mask_report_file == null:
                push_error("Painter mask report missing; cannot validate imported TEXCOORD_1")
                quit(1)
                return
            var mask_report: Dictionary = JSON.parse_string(mask_report_file.get_as_text())
            mask_report_file.close()
            var expected_ids := int(mask_report.get("source_correspondence_vertex_count", 0))
            var expected_weighted := int(mask_report.get("weighted_vertices_at_0_15", -1))
            if expected_ids <= 0 or expected_weighted < 0:
                push_error("Painter mask report has invalid correspondence or weight counts")
                quit(1)
                return
            var id_weights: Dictionary = {}
            var ara_weights := PackedFloat32Array()
            var nonzero_count := 0
            var weighted_count := 0
            var min_id := expected_ids
            var max_id := -1
            var min_weight := INF
            var max_weight := -INF
            var imported_vertex_count := 0
            var imported_surface_count := 0
            # Correspondence IDs cover the complete Ara mesh, which Godot imports
            # as multiple material surfaces (skin, mouth, eyes, teeth, etc.).
            # Validate channel coverage across every surface on the same MeshInstance,
            # while keeping the visual mask overlay restricted to Skin_Anatomy.
            for index in mesh_instance.mesh.get_surface_count():
                var surface_arrays: Array = mesh_instance.mesh.surface_get_arrays(index)
                var surface_uv2_value: Variant = surface_arrays[Mesh.ARRAY_TEX_UV2]
                if not (surface_uv2_value is PackedVector2Array):
                    continue
                var surface_uv2: PackedVector2Array = surface_uv2_value
                var surface_vertices: PackedVector3Array = surface_arrays[Mesh.ARRAY_VERTEX]
                if surface_uv2.is_empty():
                    continue
                if surface_uv2.size() != surface_vertices.size():
                    push_error("Ara TEXCOORD_1 missing/mismatched on mesh surface " + str(index))
                    quit(1)
                    return
                imported_surface_count += 1
                imported_vertex_count += surface_vertices.size()
                for uv in surface_uv2:
                    # TEXCOORD_1.x encodes (source vertex ID + 0.5) / source count.
                    var decoded_id := int(round(uv.x * expected_ids - 0.5))
                    if decoded_id < 0 or decoded_id >= expected_ids:
                        push_error("Godot UV2.x is not the Ara CorrespondenceID channel on surface " + str(index))
                        quit(1)
                        return
                    var weight := clampf(uv.y, 0.0, 1.0)
                    if id_weights.has(decoded_id) and absf(float(id_weights[decoded_id]) - weight) > 0.00001:
                        push_error("Godot import has inconsistent mask values for a split correspondence vertex")
                        quit(1)
                        return
                    id_weights[decoded_id] = weight
                    min_id = mini(min_id, decoded_id)
                    max_id = maxi(max_id, decoded_id)
                    min_weight = minf(min_weight, weight)
                    max_weight = maxf(max_weight, weight)
                    if weight > 0.0:
                        nonzero_count += 1
                    if weight >= 0.15:
                        weighted_count += 1
            # Keep first-surface weights for the existing geometric overlay path;
            # the dedicated mask overlay below draws all imported skin surfaces.
            for uv in uv2:
                ara_weights.append(clampf(uv.y, 0.0, 1.0))
            var unique_weighted := 0
            var unique_nonzero := 0
            for weight in id_weights.values():
                if float(weight) >= 0.15:
                    unique_weighted += 1
                if float(weight) > 0.0:
                    unique_nonzero += 1
            if id_weights.size() != expected_ids:
                push_error("Godot imported %d correspondence IDs; expected %d" % [id_weights.size(), expected_ids])
                quit(1)
                return
            if unique_weighted != expected_weighted:
                push_error("Godot imported %d weighted IDs; painter reported %d" % [unique_weighted, expected_weighted])
                quit(1)
                return
            seeds[region_id] = unique_nonzero
            counts[region_id] = unique_weighted
            candidate_weights[region_id] = ara_weights
            mask_import_validation = {
                "status": "PASS",
                "imported_skin_surface_count": imported_surface_count,
                "imported_skin_vertex_count_including_splits": imported_vertex_count,
                "unique_correspondence_ids": id_weights.size(),
                "weighted_unique_ids_at_0_15": unique_weighted,
                "expected_weighted_unique_ids_at_0_15": expected_weighted,
                "min_decoded_id": min_id,
                "max_decoded_id": max_id,
                "min_uv2_y": min_weight,
                "max_uv2_y": max_weight
            }
            continue
        var definition: Array = REGIONS[region_id]
        var seed_vertices := _find_seed_vertices(vertices, normals, definition[0], definition[1], region_id)
        seed_vertices = _filter_region_side(vertices, seed_vertices, region_id)
        seeds[region_id] = seed_vertices.size()
        var weights := _propagate_over_surface(adjacency, vertices, normals, seed_vertices, region_id)
        candidate_weights[region_id] = weights
        var count := 0
        for weight in weights:
            if weight >= 0.15:
                count += 1
        counts[region_id] = count

    # Nipple seed ellipsoids are too small to reliably intersect this mesh's
    # vertex spacing. Keep the seed counts honest, but add one review-only
    # projected surface landmark per side so the close-ups can be inspected.
    var projected_left := _find_nipple_surface_candidate(
        vertices, normals, candidate_weights["breast_left"], -0.120
    )
    var projected_right := _find_nipple_surface_candidate(
        vertices, normals, candidate_weights["breast_right"], 0.120
    )
    var texture_landmarks := _find_nipple_texture_centres(
        mesh_instance, surface_index, arrays, vertices, normals, indices, adjacency,
        candidate_weights["breast_left"], candidate_weights["breast_right"],
        projected_left, projected_right
    )
    var texture_left: Dictionary = texture_landmarks.get("left", {})
    var texture_right: Dictionary = texture_landmarks.get("right", {})
    if texture_left.get("status", "") == "FOUND_TEXTURE_REFINED_CENTRE":
        projected_left = texture_left
    if texture_right.get("status", "") == "FOUND_TEXTURE_REFINED_CENTRE":
        projected_right = texture_right
    candidate_weights["nipple_left"] = _single_vertex_review_weight(vertices.size(), projected_left)
    candidate_weights["nipple_right"] = _single_vertex_review_weight(vertices.size(), projected_right)
    counts["nipple_left"] = 1 if int(projected_left.get("vertex_index", -1)) >= 0 else 0
    counts["nipple_right"] = 1 if int(projected_right.get("vertex_index", -1)) >= 0 else 0

    var overlay := _build_overlay(mesh_instance, vertices, candidate_weights)
    stage.add_child(overlay)
    _add_nipple_texture_centre_markers(mesh_instance, vertices, texture_landmarks)
    var piercing_review := _add_nipple_piercing_prototypes(
        mesh_instance, vertices, normals, texture_landmarks, projected_left, projected_right
    )
    var vulva_mask_overlay := _build_vulva_mask_overlay(skin_surfaces)
    stage.add_child(vulva_mask_overlay)
    await process_frame

    var output_directory := ProjectSettings.globalize_path(OUTPUT_PATH)
    DirAccess.make_dir_recursive_absolute(output_directory)
    var views := {
        "front": [Vector3(0.0, 1.23, 4.2), Vector3(0.0, 1.23, 0.0), 0.78],
        "side": [Vector3(4.2, 1.23, 0.0), Vector3(0.0, 1.23, 0.0), 0.78],
        "rear": [Vector3(0.0, 1.23, -4.2), Vector3(0.0, 1.23, 0.0), 0.78],
        "arms_front": [Vector3(0.0, 1.08, 4.2), Vector3(0.0, 1.08, 0.0), 1.30],
        "arms_side": [Vector3(4.2, 1.08, 0.0), Vector3(0.0, 1.08, 0.0), 1.30]
    }
    for side_key in ["left", "right"]:
        var landmark: Dictionary = projected_left if side_key == "left" else projected_right
        var point_value: Variant = landmark.get("position_local", landmark.get("candidate_position_local", []))
        if point_value is Array and point_value.size() == 3:
            var target := Vector3(float(point_value[0]), float(point_value[1]), float(point_value[2]))
            views["piercing_" + side_key + "_front"] = [target + Vector3(0.0, 0.0, 0.42), target, 0.085]
            views["piercing_" + side_key + "_oblique"] = [target + Vector3(0.28, 0.12, 0.32), target, 0.085]
            views["piercing_" + side_key + "_side"] = [target + Vector3(0.48, 0.0, 0.0), target, 0.085]
    for view_name in views:
        var view: Array = views[view_name]
        camera.position = view[0]
        camera.look_at(view[1], Vector3.UP)
        camera.size = view[2]
        await process_frame
        await process_frame
        await RenderingServer.frame_post_draw
        var image := root.get_texture().get_image()
        if image.save_png(output_directory.path_join(view_name + "-topology-candidate.png")) != OK:
            push_error("Failed to save " + view_name + " proposal render")
            quit(1)
            return

    stage.remove_child(overlay)
    overlay.queue_free()
    stage.remove_child(vulva_mask_overlay)
    vulva_mask_overlay.queue_free()
    await process_frame

    # Export each overlapping channel separately as well as the combined context
    # views above. This makes boundaries reviewable without colour blending.
    var isolated_root := output_directory.path_join("regions")
    DirAccess.make_dir_recursive_absolute(isolated_root)
    var filled_surface_triangle_counts: Dictionary = {}
    for region_id in REGIONS:
        var region_directory := isolated_root.path_join(region_id)
        DirAccess.make_dir_recursive_absolute(region_directory)
        var region_overlay := _build_vulva_mask_overlay(skin_surfaces) if region_id == "vulva_external" else _build_overlay(mesh_instance, vertices, candidate_weights, region_id)
        stage.add_child(region_overlay)
        # For breast proposals, keep the vertex dots but also bridge them into
        # actual source-topology triangles. This is a review overlay only: it
        # does not write or register a production anatomy mask.
        var region_patch: MeshInstance3D = null
        if region_id == "breast_left" or region_id == "breast_right":
            var region_weights: PackedFloat32Array = candidate_weights[region_id]
            region_patch = _build_region_triangle_patch(mesh_instance, vertices, indices, region_weights, region_id)
            if region_patch != null:
                # _build_region_triangle_patch parents this in mesh-local space;
                # do not reparent it to stage or it will lose the source transform.
                filled_surface_triangle_counts[region_id] = int(region_patch.get_meta("triangle_count", 0))
            else:
                filled_surface_triangle_counts[region_id] = 0
        var region_views: Dictionary = views.duplicate()
        if region_id.begins_with("thumb_") or region_id.ends_with("_finger_left") or region_id.ends_with("_finger_right") or region_id.begins_with("palm_") or region_id.begins_with("hand_back_"):
            var hand_x := -0.490 if region_id.ends_with("_left") else 0.490
            region_views["hand_detail_front"] = [Vector3(0.0, 0.955, 2.0), Vector3(hand_x, 0.955, 0.0), 0.30]
            region_views["hand_detail_side"] = [Vector3(hand_x + (1.8 if hand_x > 0.0 else -1.8), 0.955, 0.25), Vector3(hand_x, 0.955, 0.25), 0.30]
        if region_id == "head" or region_id == "face_front" or region_id.begins_with("ear_") or region_id.begins_with("neck_"):
            region_views["head_detail_front"] = [Vector3(0.0, 1.585, 1.15), Vector3(0.0, 1.585, 0.0), 0.27]
            region_views["head_detail_side"] = [Vector3(1.15, 1.585, 0.0), Vector3(0.0, 1.585, 0.0), 0.27]
        if region_id in ["abdomen_front", "flank_left", "flank_right", "upper_back_left", "upper_back_right", "lower_back_left", "lower_back_right", "sternum", "underbust", "ribcage_left", "ribcage_right", "chest_front_left", "chest_front_right", "pectoral_left", "pectoral_right", "breast_left", "breast_right"]:
            region_views["torso_detail_front"] = [Vector3(0.0, 1.105, 1.35), Vector3(0.0, 1.105, 0.0), 0.52]
            region_views["torso_detail_rear"] = [Vector3(0.0, 1.105, -1.35), Vector3(0.0, 1.105, 0.0), 0.52]
        if region_id in ["hip_left", "hip_right", "glute_left", "glute_right", "pubic_region", "inner_thigh_left", "inner_thigh_right"]:
            region_views["pelvis_detail_front"] = [Vector3(0.0, 0.835, 1.15), Vector3(0.0, 0.835, 0.0), 0.38]
            region_views["pelvis_detail_rear"] = [Vector3(0.0, 0.835, -1.15), Vector3(0.0, 0.835, 0.0), 0.38]
        if region_id == "vulva_external":
            region_views["vulva_detail_front"] = [Vector3(0.0, 0.835, 1.05), Vector3(0.0, 0.835, 0.0), 0.24]
            region_views["vulva_detail_oblique"] = [Vector3(0.90, 0.835, 0.90), Vector3(0.0, 0.820, 0.0), 0.24]
            region_views["vulva_detail_side"] = [Vector3(1.05, 0.835, 0.0), Vector3(0.0, 0.835, 0.0), 0.24]
        if region_id.begins_with("thigh_") or region_id.begins_with("knee_") or region_id.begins_with("calf_") or region_id.begins_with("ankle_"):
            region_views["leg_detail_front"] = [Vector3(0.0, 0.45, 1.6), Vector3(0.0, 0.45, 0.0), 0.72]
            region_views["leg_detail_side"] = [Vector3(1.6, 0.45, 0.0), Vector3(0.0, 0.45, 0.0), 0.72]
        if region_id.begins_with("foot_") or region_id.begins_with("toes_"):
            region_views["foot_detail_front"] = [Vector3(0.0, 0.28, 1.2), Vector3(0.0, 0.045, 0.10), 0.34]
            region_views["foot_detail_side"] = [Vector3(1.2, 0.28, 0.10), Vector3(0.0, 0.045, 0.10), 0.34]
        if region_id.begins_with("nipple_"):
            var side_key := "left" if region_id == "nipple_left" else "right"
            var joint_info: Dictionary = ara_breast_joint_diagnostics.get(side_key, {})
            if joint_info.get("status", "") == "FOUND_BREAST_BONE_REST_TAIL":
                var joint_world := Vector3(joint_info["tail_world_array"][0], joint_info["tail_world_array"][1], joint_info["tail_world_array"][2])
                var side_sign := -1.0 if side_key == "left" else 1.0
                region_views["nipple_detail_front"] = [joint_world + Vector3(0.0, 0.0, 1.8), joint_world, 0.24]
                region_views["nipple_detail_side"] = [joint_world + Vector3(side_sign * 1.25, 0.0, 1.25), joint_world, 0.24]
            else:
                var nipple_x := -0.115 if region_id == "nipple_left" else 0.115
                region_views["nipple_detail_front"] = [Vector3(nipple_x, 1.190, 1.8), Vector3(nipple_x, 1.190, 0.0), 0.24]
                var side_sign := -1.0 if region_id == "nipple_left" else 1.0
                region_views["nipple_detail_side"] = [Vector3(nipple_x + side_sign * 1.25, 1.190, 1.25), Vector3(nipple_x, 1.190, 0.145), 0.24]
        for view_name in region_views:
            var view: Array = region_views[view_name]
            camera.position = view[0]
            camera.look_at(view[1], Vector3.UP)
            camera.size = view[2]
            await process_frame
            await process_frame
            await RenderingServer.frame_post_draw
            var region_image := root.get_texture().get_image()
            if region_image.save_png(region_directory.path_join(view_name + ".png")) != OK:
                push_error("Failed to save isolated " + region_id + " " + view_name + " render")
                quit(1)
                return
        if region_patch != null:
            mesh_instance.remove_child(region_patch)
            region_patch.queue_free()
        stage.remove_child(region_overlay)
        region_overlay.queue_free()
        await process_frame

    # Export the breast/nipple topology proposal into the canonical mask resource
    # format, but keep it inside this review artifact (never the production manifest).
    var mask_export := MASK_SCRIPT.new() as CharacterSurfaceRegionMask
    mask_export.body_asset_path = MODEL_PATH
    mask_export.mesh_node_path = body.get_path_to(mesh_instance)
    mask_export.surface_index = surface_index
    mask_export.surface_name = mesh_instance.mesh.surface_get_name(surface_index)
    mask_export.vertex_count = vertices.size()
    mask_export.surface_signature = MASK_SCRIPT.build_surface_signature(mesh_instance.mesh, surface_index)
    # Nipple markers are single-vertex review candidates, not valid surface
    # regions. Only the filled breast patches are exported to the review resource.
    var export_region_ids := ["breast_left", "breast_right"]
    var exported_region_counts: Dictionary = {}
    for export_region_id in export_region_ids:
        var export_weights: PackedFloat32Array = candidate_weights[export_region_id]
        var weighted_vertices := 0
        for export_weight in export_weights:
            if export_weight >= 0.15:
                weighted_vertices += 1
        exported_region_counts[export_region_id] = weighted_vertices
        # Do not save empty nipple channels as if they were valid anatomical data.
        if weighted_vertices > 0:
            mask_export.region_weights[export_region_id] = export_weights
    var mask_export_path := output_directory.path_join("wren_breast_surface_regions.tres")
    var mask_export_status := "NOT_EXPORTED_EMPTY_BREAST_REGIONS"
    if mask_export.region_weights.has("breast_left") and mask_export.region_weights.has("breast_right"):
        var save_error := ResourceSaver.save(mask_export, mask_export_path)
        if save_error == OK:
            mask_export_status = "REVIEW_ARTIFACT_EXPORTED_NOT_PRODUCTION_REGISTERED"
        else:
            push_error("Failed to export review CharacterSurfaceRegionMask: " + error_string(save_error))
            quit(1)
            return
    var nipple_landmark_diagnostics := _build_nipple_landmark_diagnostics(
        vertices, normals, indices,
        candidate_weights.get("breast_left", PackedFloat32Array()),
        candidate_weights.get("breast_right", PackedFloat32Array()),
        projected_left, projected_right
    )

    var report := {
        "status": "DRAFT_TOPOLOGY_PROPOSAL_NOT_APPROVED",
        "character": "Wren",
        "model": MODEL_PATH,
        "surface_name": mesh_instance.mesh.surface_get_name(surface_index),
        "surface_index": surface_index,
        "skin_surface_count": skin_surfaces.size(),
        "vertex_count": vertices.size(),
        "triangle_count": indices.size() / 3,
        "surface_signature": MASK_SCRIPT.build_surface_signature(mesh_instance.mesh, surface_index),
        "max_graph_hops": MAX_GRAPH_HOPS,
        "region_specific_graph_hops": {"nipple_left": 0, "nipple_right": 0, "individual_fingers": 18},
        "hop_falloff": HOP_FALLOFF,
        "paired_region_midline_exclusion_m": PAIRED_REGION_MIDLINE_GAP,
        "candidate_weight_threshold": 0.15,
        "region_seed_vertex_counts": seeds,
        "animation_contact_anchor_review": {
            "coordinate_space": "Wren Skin_Anatomy local mesh space",
            "anchors": _build_contact_anchor_report(vertices, normals),
            "production_requirements": [
                "Replace nearest-vertex review anchors with barycentric triangle anchors bound to the validated surface signature.",
                "Store contact frames in participant-local rig space and solve hand placement with IK.",
                "Retarget interaction paths against actual arm length, shoulder width, torso depth, hip width and participant height.",
                "Use collision and contact constraints to prevent hand-through-body intersections."
            ],
            "warning": "The current contact proxy is not a validated anatomical landmark and must not drive a shipped intimate animation."
        },
        "anatomical_detail_assessment": {
            "surface_proxy_channels": ["vulva_external"],
            "combined_region_includes": ["external_vulva", "mons_pubis"],
            "source": "Ara add_female_anatomy_surface.py surface-following midline coordinates",
            "mask_storage": "TEXCOORD_1.y / Godot ARRAY_TEX_UV2.y; CorrespondenceID remains in TEXCOORD_1.x",
            "subregions_deferred": ["clitoral_hood", "clitoral_glans", "labia_majora_left", "labia_majora_right", "labia_minora_left", "labia_minora_right", "urethral_meatus", "vaginal_introitus", "mons_pubis"],
            "note": "Ara already sculpts these external structures into the continuous skin surface. The first semantic mask intentionally groups the external vulva and mons pubis as one region; later subregions can be authored from the same surface-coordinate frame without changing the mask resource model."
        },
        "surface_region_resource_export": {
            "status": mask_export_status,
            "path": "wren_breast_surface_regions.tres",
            "resource_type": "CharacterSurfaceRegionMask",
            "region_vertex_counts_at_weight_0_15": exported_region_counts,
            "production_manifest_modified": false,
            "nipple_channels_included_only_when_nonempty": true
        },
        "nipple_landmark_diagnostics": nipple_landmark_diagnostics,
        "nipple_texture_landmarks": texture_landmarks,
        "nipple_piercing_prototypes": piercing_review,
        "ara_breast_joint_landmarks": ara_breast_joint_diagnostics,
        "candidate_vertex_counts_at_weight_0_15": counts,
        "filled_surface_triangle_counts_at_weight_0_15": filled_surface_triangle_counts,
        "filled_surface_method": "Existing indexed Skin_Anatomy triangles are selected when the mean of their three candidate vertex weights is at least the configured threshold; vertices remain on the original Wren surface topology.",
        "ara_mask_import_validation": mask_import_validation,
        "candidate_to_seed_vertex_ratios": _build_candidate_seed_ratios(seeds, counts),
        "method": "Review-only Ara-authored vulva_external weights are read directly from TEXCOORD_1.y and include the mons pubis; remaining geometric hypotheses expand through adjacent source-mesh vertices with decaying weights.",
        "limitations": [
            "Seed centres and radii remain geometric hypotheses, not anatomically authored boundaries.",
            "Graph propagation is constrained to a modest expanded seed volume to reduce spread into adjacent anatomical areas; the seed remains a hypothesis, not an authored boundary.",
            "Nipple channels are seed-only (zero graph hops); all other hop limits are review heuristics and local mesh density affects physical reach.",
            "The combined vulva_external mask is authored from Ara surface-following coordinates and includes the mons pubis; finer subregions are intentionally deferred until the basic body-region workflow is reviewed.",
            "Finger candidates use longer local-X seed corridors and up to 18 topology hops, constrained to a narrow per-digit depth corridor; the close-up renders must confirm continuous lengthwise coverage and separation.",
            "The tiny geometric nipple seed ellipsoids remain diagnostic only; one projected front-surface vertex is overlaid per side when a bounded breast-patch search finds a candidate. This is not an authored nipple region.",
            "Candidate weights are preview-only; no Resource or production manifest is written.",
            "This review includes provisional whole-body coverage: head/face/ears/neck, chest/abdomen/flanks/back, pelvis/glutes/pubic region, both legs and feet, and shoulder-to-individual-finger arm channels. The vulva_external region is the exception: its weights are derived from the Ara anatomy surface-coordinate method, with the mons pubis included."
        ]
    }
    var report_file := FileAccess.open(output_directory.path_join("proposal.json"), FileAccess.WRITE)
    report_file.store_string(JSON.stringify(report, "\t"))
    report_file.close()
    print("WREN_TOPOLOGY_PROPOSAL_OK vertices=%d regions=%d" % [vertices.size(), REGIONS.size()])
    quit(0)


func _build_nipple_landmark_diagnostics(
    vertices: PackedVector3Array,
    normals: PackedVector3Array,
    indices: PackedInt32Array,
    left_breast_weights: PackedFloat32Array,
    right_breast_weights: PackedFloat32Array,
    left_candidate: Dictionary,
    right_candidate: Dictionary
) -> Dictionary:
    return {
        "nipple_centre_method": "Review-only surface projection: select the most anterior front-facing vertex within a bounded local XY window of the breast patch. This is a candidate landmark, not an anatomically approved centre.",
        "breast_centre_method": "Triangle-area-weighted centroid of the selected breast surface patch, so irregular mesh vertex density does not bias the centre.",
        "coordinate_space": "Skin_Anatomy local mesh space; +Y is up and +Z is anterior in the current Wren review build.",
        "left": _build_piercing_axis_diagnostic(vertices, indices, left_breast_weights, left_candidate),
        "right": _build_piercing_axis_diagnostic(vertices, indices, right_breast_weights, right_candidate),
        "placement_next_step": "Visually approve the projected landmark first. Then construct a horizontal bar axis perpendicular to the nipple-to-breast-centre line, and sweep its centre along that line while measuring actual mesh-volume intersection. Target 0.80 buried length; do not infer burial from a fixed offset.",
        "warning": "The projected candidate is derived from a constrained breast-surface search, not a hand-authored nipple landmark. It must be visually checked against both close-up views before any piercing geometry is generated."
    }


func _single_vertex_review_weight(vertex_count: int, candidate: Dictionary) -> PackedFloat32Array:
    var weights := PackedFloat32Array()
    weights.resize(vertex_count)
    var vertex_index := int(candidate.get("vertex_index", -1))
    if vertex_index >= 0 and vertex_index < vertex_count:
        weights[vertex_index] = 1.0
    return weights


func _find_nipple_surface_candidate(
    vertices: PackedVector3Array,
    normals: PackedVector3Array,
    breast_weights: PackedFloat32Array,
    target_x: float
) -> Dictionary:
    var candidate_indices: Array[int] = []
    var nearest_index := -1
    var nearest_xy_distance := INF
    for index in mini(vertices.size(), breast_weights.size()):
        if breast_weights[index] < 0.15 or index >= normals.size():
            continue
        var point := vertices[index]
        if (target_x < 0.0 and point.x >= -PAIRED_REGION_MIDLINE_GAP) or (target_x > 0.0 and point.x <= PAIRED_REGION_MIDLINE_GAP):
            continue
        var xy_distance := Vector2(point.x - target_x, point.y - 1.196).length()
        if xy_distance < nearest_xy_distance:
            nearest_xy_distance = xy_distance
            nearest_index = index
        # Keep the existing bounded search and front-surface test. The density
        # filter below only operates on these nipple-local breast-patch candidates.
        if absf(point.x - target_x) > 0.045 or absf(point.y - 1.196) > 0.055:
            continue
        if normals[index].dot(Vector3(0.0, 0.0, 1.0)) < 0.25:
            continue
        candidate_indices.append(index)

    if candidate_indices.is_empty():
        return {
            "status": "NO_FRONT_BREAST_VERTEX_IN_SEARCH_WINDOW",
            "vertex_index": -1,
            "nearest_breast_vertex_index": nearest_index,
            "nearest_breast_vertex_xy_distance_m": nearest_xy_distance,
            "candidate_count": 0,
            "retained_candidate_count": 0,
            "rejected_outlier_vertex_indices": []
        }

    # Robust local-density filter: for each candidate, average its three nearest
    # same-side candidate distances. Reject only isolated points whose 3-NN
    # spacing is a strong outlier relative to this nipple-local cluster.
    var local_spacing: Array[float] = []
    var spacing_by_vertex: Dictionary = {}
    for candidate_index in candidate_indices:
        var distances: Array[float] = []
        for other_index in candidate_indices:
            if other_index == candidate_index:
                continue
            distances.append(vertices[candidate_index].distance_to(vertices[other_index]))
        distances.sort()
        var neighbour_count := mini(3, distances.size())
        var spacing := 0.0
        for neighbour_offset in neighbour_count:
            spacing += distances[neighbour_offset]
        if neighbour_count > 0:
            spacing /= float(neighbour_count)
        local_spacing.append(spacing)
        spacing_by_vertex[candidate_index] = spacing

    var sorted_spacing := local_spacing.duplicate()
    sorted_spacing.sort()
    var median_spacing := _median_float(sorted_spacing)
    var deviations: Array[float] = []
    for spacing_value in local_spacing:
        deviations.append(absf(spacing_value - median_spacing))
    deviations.sort()
    var median_absolute_deviation := _median_float(deviations)
    var outlier_threshold := median_spacing + maxf(
        median_spacing * 1.5,
        median_absolute_deviation * 3.0
    )

    var retained_indices: Array[int] = []
    var rejected_indices: Array[int] = []
    var best_index := -1
    var best_z := -INF
    for candidate_index in candidate_indices:
        if float(spacing_by_vertex[candidate_index]) > outlier_threshold:
            rejected_indices.append(candidate_index)
            continue
        retained_indices.append(candidate_index)
        if vertices[candidate_index].z > best_z:
            best_z = vertices[candidate_index].z
            best_index = candidate_index

    # Fail closed if the filter would leave too few points to establish a cluster.
    if retained_indices.size() < mini(3, candidate_indices.size()):
        retained_indices = candidate_indices.duplicate()
        rejected_indices.clear()
        best_index = -1
        best_z = -INF
        for candidate_index in retained_indices:
            if vertices[candidate_index].z > best_z:
                best_z = vertices[candidate_index].z
                best_index = candidate_index

    if best_index < 0:
        return {
            "status": "NO_RETAINED_NIPPLE_CANDIDATES",
            "vertex_index": -1,
            "candidate_count": candidate_indices.size(),
            "retained_candidate_count": retained_indices.size(),
            "rejected_outlier_vertex_indices": rejected_indices
        }

    var point := vertices[best_index]
    var normal := normals[best_index]
    return {
        "status": "PROVISIONAL_SURFACE_PROJECTION_REQUIRES_VISUAL_REVIEW",
        "vertex_index": best_index,
        "candidate_count": candidate_indices.size(),
        "retained_candidate_count": retained_indices.size(),
        "rejected_outlier_count": rejected_indices.size(),
        "rejected_outlier_vertex_indices": rejected_indices,
        "local_spacing_median_m": median_spacing,
        "local_spacing_mad_m": median_absolute_deviation,
        "local_spacing_outlier_threshold_m": outlier_threshold,
        "selected_candidate_mean_3nn_spacing_m": float(spacing_by_vertex[best_index]),
        "search_window_half_extent_m": [0.045, 0.055],
        "requested_target_xy_local": [target_x, 1.196],
        "adjustment_from_previous_target_m": [0.005, 0.006],
        "distance_from_requested_xy_m": nearest_xy_distance,
        "candidate_position_local": [point.x, point.y, point.z],
        "candidate_normal_local": [normal.x, normal.y, normal.z],
        "candidate_selection": "maximum anterior Z among density-filtered front-facing breast-patch vertices; isolated 3-nearest-neighbour spacing outliers excluded"
    }


func _median_float(sorted_values: Array[float]) -> float:
    if sorted_values.is_empty():
        return 0.0
    var middle := int(sorted_values.size() / 2)
    if sorted_values.size() % 2 == 1:
        return sorted_values[middle]
    return (sorted_values[middle - 1] + sorted_values[middle]) * 0.5

func _build_piercing_axis_diagnostic(
    vertices: PackedVector3Array,
    indices: PackedInt32Array,
    breast_weights: PackedFloat32Array,
    nipple_candidate: Dictionary
) -> Dictionary:
    var breast_centre := _area_weighted_triangle_centroid(vertices, indices, breast_weights)
    if not breast_centre.get("valid", false) or nipple_candidate.get("status", "") != "PROVISIONAL_SURFACE_PROJECTION_REQUIRES_VISUAL_REVIEW":
        return {"status": "WAITING_FOR_VALID_BREAST_AND_NIPPLE_LANDMARKS", "breast_centre": breast_centre, "nipple_candidate": nipple_candidate}
    var point_values: Array = nipple_candidate["candidate_position_local"]
    var nipple_position := Vector3(float(point_values[0]), float(point_values[1]), float(point_values[2]))
    var breast_position: Vector3 = breast_centre["position_local"]
    var line := (breast_position - nipple_position).normalized()
    var bar_axis := Vector3.UP.cross(line)
    if bar_axis.length_squared() < 0.000001:
        bar_axis = Vector3.RIGHT
    else:
        bar_axis = bar_axis.normalized()
    return {
        "status": "PROVISIONAL_AXIS_ONLY_NO_PIERCING_PLACED",
        "breast_centre": breast_centre,
        "nipple_candidate": nipple_candidate,
        "nipple_to_breast_centre_direction": [line.x, line.y, line.z],
        "horizontal_bar_axis": [bar_axis.x, bar_axis.y, bar_axis.z],
        "bar_axis_dot_line": bar_axis.dot(line),
        "target_buried_bar_fraction": 0.80,
        "burial_measurement": "NOT_YET_IMPLEMENTED"
    }

func _area_weighted_triangle_centroid(
    vertices: PackedVector3Array,
    indices: PackedInt32Array,
    weights: PackedFloat32Array
) -> Dictionary:
    var weighted_position := Vector3.ZERO
    var total_area := 0.0
    var selected_triangles := 0
    for offset in range(0, indices.size() - 2, 3):
        var a := indices[offset]
        var b := indices[offset + 1]
        var c := indices[offset + 2]
        if a >= vertices.size() or b >= vertices.size() or c >= vertices.size():
            continue
        if a >= weights.size() or b >= weights.size() or c >= weights.size():
            continue
        var mean_weight := (weights[a] + weights[b] + weights[c]) / 3.0
        if mean_weight < 0.15:
            continue
        var va := vertices[a]
        var vb := vertices[b]
        var vc := vertices[c]
        var area := (vb - va).cross(vc - va).length() * 0.5
        if area <= 0.000000001:
            continue
        weighted_position += ((va + vb + vc) / 3.0) * area
        total_area += area
        selected_triangles += 1
    if total_area <= 0.0:
        return {
            "valid": false,
            "status": "NO_SELECTED_NONZERO_AREA_TRIANGLES",
            "triangle_count": selected_triangles,
            "surface_area_m2": total_area
        }
    var centre := weighted_position / total_area
    return {
        "valid": true,
        "status": "AREA_WEIGHTED_TRIANGLE_CENTROID",
        "position_local": centre,
        "triangle_count": selected_triangles,
        "surface_area_m2": total_area
    }


func _build_contact_anchor_report(
    vertices: PackedVector3Array,
    normals: PackedVector3Array
) -> Dictionary:
    var requested_targets := {
        "pelvic_clitoral_contact_proxy": Vector3(0.0, 0.824, 0.108)
    }
    var result: Dictionary = {}
    for target_id in requested_targets:
        var requested: Vector3 = requested_targets[target_id]
        var nearest_index := -1
        var nearest_distance_squared := INF
        for vertex_index in vertices.size():
            var distance_squared := vertices[vertex_index].distance_squared_to(requested)
            if distance_squared < nearest_distance_squared:
                nearest_distance_squared = distance_squared
                nearest_index = vertex_index
        if nearest_index < 0:
            result[target_id] = {"status": "UNAVAILABLE"}
            continue
        var normal := normals[nearest_index] if nearest_index < normals.size() else Vector3.ZERO
        result[target_id] = {
            "status": "PROVISIONAL_SURFACE_PROXY_NOT_ANATOMICAL_LANDMARK",
            "anchor_type": "nearest_vertex_review_only",
            "vertex_index": nearest_index,
            "position_local": [vertices[nearest_index].x, vertices[nearest_index].y, vertices[nearest_index].z],
            "normal_local": [normal.x, normal.y, normal.z],
            "distance_from_requested_point_m": sqrt(nearest_distance_squared)
        }
    return result


func _build_candidate_seed_ratios(seed_counts: Dictionary, candidate_counts: Dictionary) -> Dictionary:
    var ratios: Dictionary = {}
    for region_id in REGIONS:
        var seed_count: int = seed_counts.get(region_id, 0)
        var candidate_count: int = candidate_counts.get(region_id, 0)
        ratios[region_id] = snappedf(float(candidate_count) / maxf(float(seed_count), 1.0), 0.01)
    return ratios


func _collect_skin_surfaces(
    node: Node,
    result: Array[Dictionary],
    inventory: Array[Dictionary]
) -> void:
    if node is MeshInstance3D and node.mesh != null:
        var mesh_instance := node as MeshInstance3D
        for index in mesh_instance.mesh.get_surface_count():
            var surface_name: String = mesh_instance.mesh.surface_get_name(index)
            var material := mesh_instance.mesh.surface_get_material(index)
            var material_name := material.resource_name if material != null else ""
            var surface_arrays := mesh_instance.mesh.surface_get_arrays(index)
            var surface_vertices: PackedVector3Array = surface_arrays[Mesh.ARRAY_VERTEX]
            var surface_uv2_value: Variant = surface_arrays[Mesh.ARRAY_TEX_UV2]
            var surface_uv2 := PackedVector2Array()
            if surface_uv2_value is PackedVector2Array:
                surface_uv2 = surface_uv2_value
            var entry := {
                "node_name": str(mesh_instance.name),
                "mesh_resource_name": mesh_instance.mesh.resource_name,
                "surface_index": index,
                "surface_name": surface_name,
                "material_name": material_name,
                "vertex_count": surface_vertices.size(),
                "texcoord_1_count": surface_uv2.size()
            }
            inventory.append(entry)
            var identity: String = (
                str(mesh_instance.name) + " " +
                mesh_instance.mesh.resource_name + " " +
                surface_name + " " + material_name
            ).to_lower()
            if surface_name == "Skin_Anatomy" or material_name == "Skin_Anatomy":
                result.append({
                    "mesh_instance": mesh_instance,
                    "surface_index": index,
                    "arrays": surface_arrays
                })
    for child in node.get_children():
        _collect_skin_surfaces(child, result, inventory)


func _build_vulva_mask_overlay(skin_surfaces: Array[Dictionary]) -> MultiMeshInstance3D:
    var marker := SphereMesh.new()
    marker.radius = 0.0032
    marker.height = 0.0064
    marker.radial_segments = 5
    marker.rings = 3
    var material := StandardMaterial3D.new()
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.vertex_color_use_as_albedo = true
    marker.material = material
    var transforms: Array[Transform3D] = []
    var colours: Array[Color] = []
    var mask_colour: Color = REGIONS["vulva_external"][2]
    for skin_surface in skin_surfaces:
        var mesh_instance: MeshInstance3D = skin_surface["mesh_instance"]
        var surface_vertices: PackedVector3Array = skin_surface["arrays"][Mesh.ARRAY_VERTEX]
        var surface_uv2: PackedVector2Array = skin_surface["arrays"][Mesh.ARRAY_TEX_UV2]
        for vertex_index in mini(surface_vertices.size(), surface_uv2.size()):
            var weight := clampf(surface_uv2[vertex_index].y, 0.0, 1.0)
            if weight < 0.15:
                continue
            transforms.append(mesh_instance.global_transform * Transform3D(Basis.IDENTITY, surface_vertices[vertex_index]))
            var colour := mask_colour
            colour.a = clampf(weight, 0.35, 1.0)
            colours.append(colour)
    var multi := MultiMesh.new()
    multi.transform_format = MultiMesh.TRANSFORM_3D
    multi.use_colors = true
    multi.mesh = marker
    multi.instance_count = transforms.size()
    for index in transforms.size():
        multi.set_instance_transform(index, transforms[index])
        multi.set_instance_color(index, colours[index])
    var result := MultiMeshInstance3D.new()
    result.name = "AraVulvaMonsMaskAllSkinSurfaces"
    result.multimesh = multi
    return result


func _find_skin_mesh(node: Node) -> MeshInstance3D:
    if node is MeshInstance3D and node.mesh != null and _find_skin_surface(node.mesh) >= 0:
        return node
    for child in node.get_children():
        var found := _find_skin_mesh(child)
        if found != null:
            return found
    return null


func _find_skin_surface(mesh: Mesh) -> int:
    if mesh == null:
        return -1
    for surface_index in mesh.get_surface_count():
        if mesh.surface_get_name(surface_index) == "Skin_Anatomy":
            return surface_index
    return -1


func _build_adjacency(vertex_count: int, indices: PackedInt32Array) -> Array[PackedInt32Array]:
    var adjacency: Array[PackedInt32Array] = []
    adjacency.resize(vertex_count)
    for vertex_index in vertex_count:
        adjacency[vertex_index] = PackedInt32Array()
    for offset in range(0, indices.size(), 3):
        var a := indices[offset]
        var b := indices[offset + 1]
        var c := indices[offset + 2]
        _add_edge(adjacency, a, b)
        _add_edge(adjacency, b, a)
        _add_edge(adjacency, b, c)
        _add_edge(adjacency, c, b)
        _add_edge(adjacency, c, a)
        _add_edge(adjacency, a, c)
    return adjacency


func _add_edge(adjacency: Array[PackedInt32Array], from_vertex: int, to_vertex: int) -> void:
    if not adjacency[from_vertex].has(to_vertex):
        adjacency[from_vertex].append(to_vertex)


func _requires_front_surface_normal(region_id: String) -> bool:
    return region_id == "pubic_region" or region_id.begins_with("pelvic_")


func _find_seed_vertices(
    vertices: PackedVector3Array,
    normals: PackedVector3Array,
    centre: Vector3,
    radii: Vector3,
    region_id: String
) -> PackedInt32Array:
    var result := PackedInt32Array()
    for vertex_index in vertices.size():
        var normalized := (vertices[vertex_index] - centre) / radii
        if normalized.length() > 1.0:
            continue
        if _requires_front_surface_normal(region_id):
            if vertex_index >= normals.size() or normals[vertex_index].dot(Vector3(0.0, 0.0, 1.0)) < 0.25:
                continue
        result.append(vertex_index)
    return result


func _filter_region_side(
    vertices: PackedVector3Array,
    seed_vertices: PackedInt32Array,
    region_id: String
) -> PackedInt32Array:
    var filtered := PackedInt32Array()
    for vertex_index in seed_vertices:
        if _matches_region_side(region_id, vertices[vertex_index]):
            filtered.append(vertex_index)
    return filtered


func _matches_region_side(region_id: String, vertex: Vector3) -> bool:
    if region_id.ends_with("_left"):
        return vertex.x <= -PAIRED_REGION_MIDLINE_GAP
    if region_id.ends_with("_right"):
        return vertex.x >= PAIRED_REGION_MIDLINE_GAP
    return true


func _within_region_extent(region_id: String, vertex: Vector3) -> bool:
    var definition: Array = REGIONS[region_id]
    var centre: Vector3 = definition[0]
    var radii: Vector3 = definition[1]
    var normalized := (vertex - centre) / (radii * 1.25)
    return normalized.length() <= 1.0


func _max_graph_hops_for_region(region_id: String) -> int:
    if region_id.begins_with("nipple_"):
        return 0
    if region_id.ends_with("_finger_left") or region_id.ends_with("_finger_right"):
        return 18
    return MAX_GRAPH_HOPS


func _propagate_over_surface(
    adjacency: Array[PackedInt32Array],
    vertices: PackedVector3Array,
    normals: PackedVector3Array,
    seed_vertices: PackedInt32Array,
    region_id: String
) -> PackedFloat32Array:
    var weights := PackedFloat32Array()
    weights.resize(adjacency.size())
    if seed_vertices.is_empty():
        return weights

    var hop_distance := PackedInt32Array()
    hop_distance.resize(adjacency.size())
    hop_distance.fill(-1)
    var queue := PackedInt32Array()
    for seed_vertex in seed_vertices:
        hop_distance[seed_vertex] = 0
        weights[seed_vertex] = 1.0
        queue.append(seed_vertex)

    var queue_index := 0
    while queue_index < queue.size():
        var current := queue[queue_index]
        queue_index += 1
        var next_hop := hop_distance[current] + 1
        if next_hop > _max_graph_hops_for_region(region_id):
            continue
        for neighbour in adjacency[current]:
            if not _matches_region_side(region_id, vertices[neighbour]):
                continue
            if not _within_region_extent(region_id, vertices[neighbour]):
                continue
            if _requires_front_surface_normal(region_id):
                if neighbour >= normals.size() or normals[neighbour].dot(Vector3(0.0, 0.0, 1.0)) < 0.25:
                    continue
            if hop_distance[neighbour] >= 0:
                continue
            hop_distance[neighbour] = next_hop
            weights[neighbour] = pow(HOP_FALLOFF, next_hop)
            queue.append(neighbour)
    return weights


func _build_overlay(
    mesh_instance: MeshInstance3D,
    vertices: PackedVector3Array,
    candidate_weights: Dictionary,
    only_region: String = ""
) -> MultiMeshInstance3D:
    var marker := SphereMesh.new()
    marker.radius = 0.0032
    marker.height = 0.0064
    marker.radial_segments = 5
    marker.rings = 3
    var material := StandardMaterial3D.new()
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.vertex_color_use_as_albedo = true
    material.no_depth_test = false
    marker.material = material

    var transforms: Array[Transform3D] = []
    var colours: Array[Color] = []
    for vertex_index in vertices.size():
        var accumulated := Color(0.0, 0.0, 0.0, 0.0)
        var strongest := 0.0
        for region_id in REGIONS:
            if not only_region.is_empty() and region_id != only_region:
                continue
            if region_id == "vulva_external":
                continue
            var weights: PackedFloat32Array = candidate_weights[region_id]
            if vertex_index >= weights.size():
                continue
            var weight := weights[vertex_index]
            if weight < 0.15:
                continue
            var region_colour: Color = REGIONS[region_id][2]
            accumulated += region_colour * weight
            strongest = maxf(strongest, weight)
        if strongest <= 0.0:
            continue
        var colour := accumulated / maxf(accumulated.r + accumulated.g + accumulated.b, 0.001)
        colour.a = clampf(strongest, 0.35, 1.0)
        transforms.append(mesh_instance.global_transform * Transform3D(Basis.IDENTITY, vertices[vertex_index]))
        colours.append(colour)

    var multi := MultiMesh.new()
    multi.transform_format = MultiMesh.TRANSFORM_3D
    multi.use_colors = true
    multi.mesh = marker
    multi.instance_count = transforms.size()
    for index in transforms.size():
        multi.set_instance_transform(index, transforms[index])
        multi.set_instance_color(index, colours[index])
    var overlay := MultiMeshInstance3D.new()
    overlay.name = "TopologyAwareCandidateWeights"
    overlay.multimesh = multi
    return overlay


func _build_region_triangle_patch(
    mesh_instance: MeshInstance3D,
    vertices: PackedVector3Array,
    triangle_indices: PackedInt32Array,
    region_weights: PackedFloat32Array,
    region_id: String
) -> MeshInstance3D:
    var patch_vertices := PackedVector3Array()
    var patch_indices := PackedInt32Array()
    var threshold := 0.15
    for offset in range(0, triangle_indices.size(), 3):
        var a := triangle_indices[offset]
        var b := triangle_indices[offset + 1]
        var c := triangle_indices[offset + 2]
        if a >= region_weights.size() or b >= region_weights.size() or c >= region_weights.size():
            continue
        var mean_weight := (region_weights[a] + region_weights[b] + region_weights[c]) / 3.0
        if mean_weight < threshold:
            continue
        var face_normal := (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a]).normalized()
        if face_normal.length_squared() < 0.5:
            continue
        var base := patch_vertices.size()
        # Offset by a tiny amount along the actual triangle normal to avoid
        # z-fighting while preserving the source mesh's surface shape.
        patch_vertices.append(vertices[a] + face_normal * 0.00035)
        patch_vertices.append(vertices[b] + face_normal * 0.00035)
        patch_vertices.append(vertices[c] + face_normal * 0.00035)
        patch_indices.append_array(PackedInt32Array([base, base + 1, base + 2]))
    if patch_indices.is_empty():
        push_warning("No source-topology triangles passed the fill threshold for " + region_id)
        return null
    var arrays: Array = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = patch_vertices
    arrays[Mesh.ARRAY_INDEX] = patch_indices
    var patch_mesh := ArrayMesh.new()
    patch_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    var patch := MeshInstance3D.new()
    patch.name = "FilledSurfaceProposal_" + region_id
    patch.mesh = patch_mesh
    patch.set_meta("triangle_count", patch_indices.size() / 3)
    var material := StandardMaterial3D.new()
    var patch_colour: Color = REGIONS[region_id][2]
    patch_colour.a = 0.72
    material.albedo_color = patch_colour
    material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.cull_mode = BaseMaterial3D.CULL_DISABLED
    # This is a review overlay sitting directly on the source skin. Disable
    # depth testing so the coplanar source surface cannot hide the fill.
    material.no_depth_test = true
    material.render_priority = 3
    patch.material_override = material
    # Keep the patch in the exact same local space and transform hierarchy as
    # the source mesh; it therefore remains conformal to the authored vertices.
    mesh_instance.add_child(patch)
    return patch



func _find_ara_breast_joint_landmarks(node: Node) -> Dictionary:
    var result := {"left": {"status": "BREAST_BONE_NOT_FOUND"}, "right": {"status": "BREAST_BONE_NOT_FOUND"}}
    if node is Skeleton3D:
        var skeleton := node as Skeleton3D
        for side_key in ["left", "right"]:
            var bone_name := "breast.L" if side_key == "left" else "breast.R"
            var bone_index := skeleton.find_bone(bone_name)
            if bone_index < 0:
                continue
            var rest := skeleton.get_bone_global_rest(bone_index)
            var bone_length: float = float(skeleton.get_bone_length(bone_index))
            # MakeHuman breast bones run from the breast root toward their tail.
            # This is a diagnostic approximation of Ara's tail joint group;
            # compare it visually before treating it as the nipple centre.
            var tail_local := rest * Vector3(0.0, bone_length, 0.0)
            var head_world := skeleton.to_global(rest.origin)
            var tail_world := skeleton.to_global(tail_local)
            result[side_key] = {
                "status": "FOUND_BREAST_BONE_REST_TAIL",
                "bone_name": bone_name,
                "bone_index": bone_index,
                "bone_length_m": bone_length,
                "head_world": [head_world.x, head_world.y, head_world.z],
                "tail_world_array": [tail_world.x, tail_world.y, tail_world.z],
                "source_equivalence": "Approximation from exported GLB breast bone rest tail; Ara source computes breast.L/R____tail by averaging the corresponding MakeHuman joint vertex group."
            }
    for child in node.get_children():
        var child_result := _find_ara_breast_joint_landmarks(child)
        for side_key in ["left", "right"]:
            if result[side_key].get("status", "") != "FOUND_BREAST_BONE_REST_TAIL" and child_result[side_key].get("status", "") == "FOUND_BREAST_BONE_REST_TAIL":
                result[side_key] = child_result[side_key]
    return result


func _add_ara_breast_joint_markers(landmarks: Dictionary) -> void:
    for side_key in ["left", "right"]:
        var info: Dictionary = landmarks.get(side_key, {})
        if info.get("status", "") != "FOUND_BREAST_BONE_REST_TAIL":
            continue
        var marker_mesh := SphereMesh.new()
        marker_mesh.radius = 0.006
        marker_mesh.height = 0.012
        marker_mesh.radial_segments = 12
        marker_mesh.rings = 6
        var material := StandardMaterial3D.new()
        material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        material.albedo_color = Color("#00e5ff") if side_key == "left" else Color("#ffb703")
        material.emission_enabled = true
        material.emission = material.albedo_color
        marker_mesh.material = material
        var marker := MeshInstance3D.new()
        marker.name = "AraBreastBoneTail_" + side_key
        marker.mesh = marker_mesh
        marker.global_position = Vector3(info["tail_world_array"][0], info["tail_world_array"][1], info["tail_world_array"][2])
        stage.add_child(marker)

func _find_nipple_texture_centres(
    mesh_instance: MeshInstance3D,
    surface_index: int,
    arrays: Array,
    vertices: PackedVector3Array,
    normals: PackedVector3Array,
    indices: PackedInt32Array,
    adjacency: Array[PackedInt32Array],
    left_breast_weights: PackedFloat32Array,
    right_breast_weights: PackedFloat32Array,
    left_anchor: Dictionary,
    right_anchor: Dictionary
) -> Dictionary:
    # Refine, never replace, the geometric estimate. The texel beneath the
    # anchor is treated as the candidate areola colour; no fixed pink/red
    # assumption is made, so the same logic works across skin tones.
    var result := {"left": {"status": "GEOMETRIC_ANCHOR_RETAINED"}, "right": {"status": "GEOMETRIC_ANCHOR_RETAINED"}}
    var uv_value: Variant = arrays[Mesh.ARRAY_TEX_UV]
    if not (uv_value is PackedVector2Array) or uv_value.size() != vertices.size():
        result["left"]["status"] = "FALLBACK_UV1_MISSING_OR_MISMATCHED"
        result["right"]["status"] = "FALLBACK_UV1_MISSING_OR_MISMATCHED"
        return result
    var material := mesh_instance.mesh.surface_get_material(surface_index) as StandardMaterial3D
    if material == null or material.albedo_texture == null:
        result["left"]["status"] = "FALLBACK_ALBEDO_TEXTURE_NOT_FOUND"
        result["right"]["status"] = "FALLBACK_ALBEDO_TEXTURE_NOT_FOUND"
        return result
    var texture_image := material.albedo_texture.get_image()
    if texture_image == null or texture_image.is_empty():
        result["left"]["status"] = "FALLBACK_TEXTURE_IMAGE_UNAVAILABLE"
        result["right"]["status"] = "FALLBACK_TEXTURE_IMAGE_UNAVAILABLE"
        return result

    var uvs: PackedVector2Array = uv_value
    for side_key in ["left", "right"]:
        var anchor: Dictionary = left_anchor if side_key == "left" else right_anchor
        var breast_weights: PackedFloat32Array = left_breast_weights if side_key == "left" else right_breast_weights
        var anchor_index := int(anchor.get("vertex_index", -1))
        if anchor_index < 0 or anchor_index >= vertices.size() or anchor_index >= uvs.size():
            result[side_key] = {"status": "FALLBACK_NO_GEOMETRIC_ANCHOR"}
            continue

        var anchor_uv := uvs[anchor_index]
        var anchor_px := clampi(int(round(anchor_uv.x * float(texture_image.get_width() - 1))), 0, texture_image.get_width() - 1)
        var anchor_py := clampi(int(round((1.0 - anchor_uv.y) * float(texture_image.get_height() - 1))), 0, texture_image.get_height() - 1)
        var anchor_colour := texture_image.get_pixel(anchor_px, anchor_py)
        var anchor_rgb := Vector3(anchor_colour.r, anchor_colour.g, anchor_colour.b)

        # Compare the anchor texel with a surrounding annulus. A usable patch
        # must be measurably distinct from its local skin, not merely colourful.
        var ring_distances: Array[float] = []
        var ring_colours: Array[Color] = []
        for vertex_index in vertices.size():
            if vertex_index >= breast_weights.size() or breast_weights[vertex_index] < 0.15 or vertex_index >= uvs.size():
                continue
            if vertex_index >= normals.size() or normals[vertex_index].dot(Vector3(0.0, 0.0, 1.0)) < 0.25:
                continue
            var distance := vertices[vertex_index].distance_to(vertices[anchor_index])
            if distance < 0.022 or distance > 0.050:
                continue
            var uv := uvs[vertex_index]
            var px := clampi(int(round(uv.x * float(texture_image.get_width() - 1))), 0, texture_image.get_width() - 1)
            var py := clampi(int(round((1.0 - uv.y) * float(texture_image.get_height() - 1))), 0, texture_image.get_height() - 1)
            var colour := texture_image.get_pixel(px, py)
            ring_colours.append(colour)
            ring_distances.append(Vector3(colour.r, colour.g, colour.b).distance_to(anchor_rgb))
        if ring_distances.size() < 6:
            result[side_key] = {"status": "FALLBACK_INSUFFICIENT_LOCAL_TEXTURE_SAMPLES", "anchor_vertex_index": anchor_index, "ring_sample_count": ring_distances.size()}
            continue
        ring_distances.sort()
        var ring_median := ring_distances[int(ring_distances.size() / 2)]
        if ring_median < 0.055:
            result[side_key] = {
                "status": "FALLBACK_NO_CLEAR_LOCAL_COLOUR_BOUNDARY",
                "anchor_vertex_index": anchor_index,
                "anchor_colour_rgb": [anchor_rgb.x, anchor_rgb.y, anchor_rgb.z],
                "ring_median_colour_distance": ring_median,
                "ring_sample_count": ring_distances.size()
            }
            continue

        # The threshold scales with the observed local contrast. This is a
        # relative colour test, not a hard-coded hue or skin-colour classifier.
        var colour_threshold := clampf(ring_median * 0.42, 0.045, 0.115)
        var eligible := PackedByteArray()
        eligible.resize(vertices.size())
        var eligible_count := 0
        for vertex_index in vertices.size():
            if vertex_index >= breast_weights.size() or breast_weights[vertex_index] < 0.15 or vertex_index >= uvs.size():
                continue
            if vertex_index >= normals.size() or normals[vertex_index].dot(Vector3(0.0, 0.0, 1.0)) < 0.25:
                continue
            if vertices[vertex_index].distance_to(vertices[anchor_index]) > 0.050:
                continue
            var uv := uvs[vertex_index]
            var px := clampi(int(round(uv.x * float(texture_image.get_width() - 1))), 0, texture_image.get_width() - 1)
            var py := clampi(int(round((1.0 - uv.y) * float(texture_image.get_height() - 1))), 0, texture_image.get_height() - 1)
            var colour := texture_image.get_pixel(px, py)
            var rgb := Vector3(colour.r, colour.g, colour.b)
            if rgb.distance_to(anchor_rgb) <= colour_threshold:
                eligible[vertex_index] = 1
                eligible_count += 1

        if eligible[anchor_index] == 0:
            result[side_key] = {"status": "FALLBACK_ANCHOR_TEXEL_NOT_IN_PATCH", "anchor_vertex_index": anchor_index, "ring_median_colour_distance": ring_median}
            continue

        # Keep only the connected, anchor-containing patch on the source mesh.
        var component := PackedInt32Array()
        var visited := PackedByteArray()
        visited.resize(vertices.size())
        var queue := PackedInt32Array([anchor_index])
        visited[anchor_index] = 1
        var queue_pos := 0
        while queue_pos < queue.size():
            var current := queue[queue_pos]
            queue_pos += 1
            component.append(current)
            for neighbour in adjacency[current]:
                if eligible[neighbour] != 0 and visited[neighbour] == 0:
                    visited[neighbour] = 1
                    queue.append(neighbour)
        if component.size() < 3:
            result[side_key] = {"status": "FALLBACK_PATCH_TOO_SMALL", "anchor_vertex_index": anchor_index, "eligible_vertex_count": eligible_count, "component_vertex_count": component.size()}
            continue

        var selected := {}
        for vertex_index in component:
            selected[vertex_index] = true
        var weighted_centre := Vector3.ZERO
        var total_area := 0.0
        for offset in range(0, indices.size(), 3):
            var a := indices[offset]
            var b := indices[offset + 1]
            var c := indices[offset + 2]
            if selected.has(a) and selected.has(b) and selected.has(c):
                var area := (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a]).length() * 0.5
                if area <= 0.000000001:
                    continue
                weighted_centre += ((vertices[a] + vertices[b] + vertices[c]) / 3.0) * area
                total_area += area
        if total_area <= 0.0:
            result[side_key] = {"status": "FALLBACK_PATCH_HAS_NO_COMPLETE_TRIANGLES", "anchor_vertex_index": anchor_index, "component_vertex_count": component.size()}
            continue

        weighted_centre /= total_area
        var adjustment := weighted_centre.distance_to(vertices[anchor_index])
        if adjustment > 0.025:
            result[side_key] = {
                "status": "FALLBACK_CENTRE_TOO_FAR_FROM_ANCHOR",
                "anchor_vertex_index": anchor_index,
                "proposed_centre_local": [weighted_centre.x, weighted_centre.y, weighted_centre.z],
                "adjustment_distance_m": adjustment,
                "component_vertex_count": component.size()
            }
            continue
        var nearest_index := anchor_index
        var nearest_distance := INF
        for vertex_index in component:
            var distance := vertices[vertex_index].distance_squared_to(weighted_centre)
            if distance < nearest_distance:
                nearest_distance = distance
                nearest_index = vertex_index
        result[side_key] = {
            "status": "FOUND_TEXTURE_REFINED_CENTRE",
            "method": "Local RGB similarity to the geometric anchor texel, gated by measurable contrast against the surrounding local skin annulus; centroid of the connected anchor-containing mesh patch.",
            "texture_size": [texture_image.get_width(), texture_image.get_height()],
            "anchor_vertex_index": anchor_index,
            "anchor_colour_rgb": [anchor_rgb.x, anchor_rgb.y, anchor_rgb.z],
            "ring_median_colour_distance": ring_median,
            "colour_threshold": colour_threshold,
            "ring_sample_count": ring_distances.size(),
            "eligible_vertex_count": eligible_count,
            "component_vertex_count": component.size(),
            "vertex_index": nearest_index,
            "position_local": [weighted_centre.x, weighted_centre.y, weighted_centre.z],
            "adjustment_distance_m": adjustment,
            "nearest_mesh_vertex_distance_m": sqrt(nearest_distance)
        }
    return result


func _add_nipple_texture_centre_markers(
    mesh_instance: MeshInstance3D,
    vertices: PackedVector3Array,
    landmarks: Dictionary
) -> void:
    for side_key in ["left", "right"]:
        var info: Dictionary = landmarks.get(side_key, {})
        if info.get("status", "") != "FOUND_TEXTURE_REFINED_CENTRE":
            continue
        var point_array: Array = info.get("position_local", [])
        if point_array.size() != 3:
            continue
        var marker_mesh := SphereMesh.new()
        marker_mesh.radius = 0.008
        marker_mesh.height = 0.016
        marker_mesh.radial_segments = 12
        marker_mesh.rings = 6
        var marker_material := StandardMaterial3D.new()
        marker_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        marker_material.albedo_color = Color("#ffffff")
        marker_material.emission_enabled = true
        marker_material.emission = Color("#ffffff")
        marker_mesh.material = marker_material
        var marker := MeshInstance3D.new()
        marker.name = "NippleTextureCentre_" + side_key
        marker.mesh = marker_mesh
        marker.position = Vector3(point_array[0], point_array[1], point_array[2])
        mesh_instance.add_child(marker)


func _add_nipple_piercing_prototypes(
    mesh_instance: MeshInstance3D,
    vertices: PackedVector3Array,
    normals: PackedVector3Array,
    texture_landmarks: Dictionary,
    left_landmark: Dictionary,
    right_landmark: Dictionary
) -> Dictionary:
    # Review-only barbell prototypes. The rod follows the local tangent plane,
    # perpendicular to the breast-centre radial direction. Its centreline is
    # shifted inward in a small depth sweep; end beads remain externally visible.
    var report := {"status": "REVIEW_ONLY_GEOMETRY", "sides": {}}
    var depths := [0.0005, 0.0015, 0.0025]
    for side_key in ["left", "right"]:
        var landmark: Dictionary = left_landmark if side_key == "left" else right_landmark
        var vertex_index := int(landmark.get("vertex_index", -1))
        var point_value: Variant = landmark.get("position_local", [])
        if vertex_index < 0 or vertex_index >= vertices.size() or vertex_index >= normals.size() or not (point_value is Array) or point_value.size() != 3:
            report["sides"][side_key] = {"status": "SKIPPED_NO_VALID_NIPPLE_LANDMARK"}
            continue
        var centre := Vector3(float(point_value[0]), float(point_value[1]), float(point_value[2]))
        var surface_normal := normals[vertex_index].normalized()
        if surface_normal.length_squared() < 0.5:
            report["sides"][side_key] = {"status": "SKIPPED_INVALID_SURFACE_NORMAL"}
            continue
        # +Y is body-up. Project it into the local tangent plane to get a
        # horizontal piercing axis that is perpendicular to the radial direction.
        var axis := Vector3.UP.cross(surface_normal).normalized()
        if axis.length_squared() < 0.5:
            report["sides"][side_key] = {"status": "SKIPPED_DEGENERATE_TANGENT"}
            continue
        var bead_colour := Color("#d8dce2")
        var side_report := {"status": "PROTOTYPES_ADDED", "vertex_index": vertex_index, "centre_local": [centre.x, centre.y, centre.z], "surface_normal_local": [surface_normal.x, surface_normal.y, surface_normal.z], "bar_axis_local": [axis.x, axis.y, axis.z], "depth_sweep_m": depths, "rod_length_m": 0.036, "rod_radius_m": 0.0016, "end_bead_radius_m": 0.004}
        for depth_index in depths.size():
            var depth: float = depths[depth_index]
            var assembly := Node3D.new()
            assembly.name = "NipplePiercing_" + side_key + "_depth_" + str(depth_index)
            mesh_instance.add_child(assembly)
            var rod_mesh := CylinderMesh.new()
            rod_mesh.top_radius = 0.0016
            rod_mesh.bottom_radius = 0.0016
            rod_mesh.height = 0.036
            rod_mesh.radial_segments = 12
            var metal := StandardMaterial3D.new()
            metal.metallic = 0.88
            metal.roughness = 0.22
            metal.albedo_color = bead_colour
            rod_mesh.material = metal
            var rod := MeshInstance3D.new()
            rod.name = "EmbeddedBar"
            rod.mesh = rod_mesh
            var x_axis := axis.cross(surface_normal).normalized()
            rod.transform = Transform3D(Basis(x_axis, axis, surface_normal), centre - surface_normal * depth)
            assembly.add_child(rod)
            for end_sign in [-1.0, 1.0]:
                var bead_mesh := SphereMesh.new()
                bead_mesh.radius = 0.004
                bead_mesh.height = 0.008
                bead_mesh.radial_segments = 12
                bead_mesh.rings = 6
                bead_mesh.material = metal
                var bead := MeshInstance3D.new()
                bead.name = "VisibleEndBead"
                bead.mesh = bead_mesh
                bead.position = centre + axis * (0.018 * end_sign) + surface_normal * 0.0006
                assembly.add_child(bead)
        report["sides"][side_key] = side_report
    return report


func _build_lighting() -> void:
    var environment := Environment.new()
    environment.background_mode = Environment.BG_COLOR
    environment.background_color = Color("#252a30")
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = Color("#c5cbd2")
    environment.ambient_light_energy = 0.7
    var world := WorldEnvironment.new()
    world.environment = environment
    stage.add_child(world)
    var light := DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-25.0, -25.0, 0.0)
    light.light_energy = 1.3
    stage.add_child(light)
