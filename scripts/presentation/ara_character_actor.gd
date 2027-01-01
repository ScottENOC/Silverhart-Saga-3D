class_name AraCharacterActor
extends Node3D

const ARA_CHARACTER_DETAILS = preload("res://scripts/presentation/ara_character_details.gd")
const ARA_ANIMATION_CARRIER_PATH := "res://art/characters/ara_runtime/ara_person_benchmark.glb"
const ARA_SKELETON_RETARGETER = preload("res://scripts/presentation/ara_skeleton_retargeter.gd")
const ARM_RIG_BUILDER = preload("res://scripts/posing/arm_rig_builder.gd")
const POSE_DIRECTOR_SCRIPT = preload("res://scripts/posing/pose_director.gd")
const LEG_RIG_BUILDER = preload("res://scripts/posing/leg_rig_builder.gd")
const EQUIPMENT_STOW_PROFILES = preload("res://scripts/presentation/equipment_stow_profiles.gd")
const ARA_RUNTIME_GARMENT_GENERATOR = preload("res://scripts/garments/ara_runtime_garment_generator.gd")
const ARA_RUNTIME_TOP_PARAMS = preload("res://scripts/garments/ara_runtime_top_params.gd")
const ARA_PREBAKED_STARTING_OUTFIT = preload("res://scripts/garments/ara_prebaked_starting_outfit.gd")
const DEV_MODE_ACCESS = preload("res://scripts/autoload/dev_mode_access.gd")
## Ara GLB exports face +Z; the world actor convention faces -Z at zero yaw.
const MODEL_FORWARD_YAW_OFFSET: float = PI
## Runtime wrapper for generated Ara GLBs. The selected body asset is supplied
## by the player profile so Workshop exports can be replaced without code edits.

var model_root: Node3D
var animation_source_root: Node3D
var skeleton_retargeter: SkeletonModifier3D
var animation_player: AnimationPlayer
var portrait_renderer: CharacterPortraitRenderer
var loaded_asset_path: String = ""
var hair_instances: Array[MeshInstance3D] = []
var garment_attachments: Dictionary = {}
var garment_attachment_signatures: Dictionary = {}
var body_shape_signature: String = ""
var _last_equipped_item_data: Dictionary = {}
var helmet_hides_hair: bool = false
var helmet_visible: bool = true
const RUNTIME_GENERATED_GARMENTS := ["corset", "bra", "bikini_top", "briefs", "lace_briefs", "fishnet_briefs", "skirt", "pants", "trousers", "shorts", "shirt", "tunic", "long_tunic", "uniform_shirt", "fatigue_shirt", "tattered_shirt", "dress", "leather_armor", "leather_cap"]
const UNSUPPORTED_PROCEDURAL_GARMENTS := ["combat_boots", "sandals"]
var equipment_attachments: Dictionary = {}
var equipment_prop_ids: Dictionary = {}
var equipment_socket_names: Dictionary = {}
var equipment_stowed: Dictionary = {}
var _equipment_transfer_tweens: Dictionary = {}
var _weapon_combat_drawn: bool = false
var body_variant: String = "female"
## Stable simulation identity for diagnostics and appearance allocation; native garments fit the live body GLB.
var character_id: String = ""
var appearance_details: AraCharacterDetails
const GARMENT_ASSET_ROOT := "res://art/characters/ara_runtime/garments/"
const SHIELD_MOUNT := preload("res://scripts/presentation/shield_mount.gd")
const EQUIPMENT_PROP_ROOT := "res://art/characters/ara_runtime/props/"
const GARMENT_VISUALS := ["corset", "bra", "briefs", "bikini_top", "lace_briefs", "fishnet_briefs", "halter_bra_lace", "halter_bra_fishnet", "long_tunic", "trousers", "tunic", "wrapper_long", "uniform_shirt", "wrapper_knee", "tattered_shirt", "fatigue_shirt", "sandals", "combat_boots", "leather armor", "leather_armor", "leather_cap", "jacket", "coat", "robe", "dress", "skirt", "shorts", "hat", "hood", "cloak", "shirt", "pants", "shoes"]
var current_hair_colour: Color = Color("#49372a")
var _camp_sleep_transition_pending: bool = false
var _camp_fire_prop_attachments: Array[BoneAttachment3D] = []
var _camp_fire_strike_tween: Tween
var _camp_fire_pose_director: Node
var _sitting_pose_director: Node
var _camp_fire_left_target: Node3D
var _camp_fire_right_target: Node3D
var _camp_carry_attachments: Array[BoneAttachment3D] = []


func _exit_tree() -> void:
	for slot in _equipment_transfer_tweens:
		var transfer_tween: Tween = _equipment_transfer_tweens[slot]
		if is_instance_valid(transfer_tween) and transfer_tween.is_running():
			transfer_tween.kill()
	_equipment_transfer_tweens.clear()
	clear_sitting_surface_pose()


func _ready() -> void:
	add_to_group("ara_equipment_actor")
	var settings := DEV_MODE_ACCESS.settings_node()
	if settings == null:
		return
	for signal_name in ["enabled_changed", "npc_garment_visibility_changed"]:
		var callback := Callable(self, "_on_dev_garment_visibility_changed")
		if settings.has_signal(signal_name) and not settings.is_connected(signal_name, callback):
			settings.connect(signal_name, callback)


func _on_dev_garment_visibility_changed(_first: Variant = null, _second: Variant = null) -> void:
	if not _last_equipped_item_data.is_empty():
		apply_equipment_visuals(_last_equipped_item_data.duplicate(true))


func _is_npc_for_dev_garment_controls() -> bool:
	# Every non-player Ara actor is an NPC for these presentation-only tools,
	# including named companions; player aliases are normalised to "player".
	return not character_id.is_empty() and character_id != "player"


static func is_dev_hidden_npc_equipment_slot(
	actor_id: String,
	slot: String,
	hide_outer_clothing: bool,
	hide_underwear: bool
) -> bool:
	if actor_id.is_empty() or actor_id == "player":
		return false
	return (hide_outer_clothing and slot in ["shirt", "pants", "skirt", "dress", "corset", "cloak"]) or (hide_underwear and slot in ["underTop", "underBottom"])


func configure(glb_path: String) -> bool:
	if has_meta("ara_runtime_garment_fitting_cache"):
		remove_meta("ara_runtime_garment_fitting_cache")
	_clear_camp_fire_props()
	_clear_camp_carry_props()
	if model_root != null and is_instance_valid(model_root):
		remove_child(model_root)
		model_root.queue_free()
	if animation_source_root != null and is_instance_valid(animation_source_root):
		remove_child(animation_source_root)
		animation_source_root.queue_free()
	model_root = null
	body_shape_signature = ""
	animation_source_root = null
	skeleton_retargeter = null
	animation_player = null
	hair_instances.clear()
	_clear_garment_attachments()
	loaded_asset_path = ""
	if not ResourceLoader.exists(glb_path):
		push_warning("Ara character asset is not installed: " + glb_path)
		return false
	var body_packed := load(glb_path) as PackedScene
	if body_packed == null:
		push_warning("Ara character GLB could not be loaded: " + glb_path)
		return false
	var body_root := body_packed.instantiate() as Node3D
	if body_root == null:
		push_warning("Ara character root is not Node3D: " + glb_path)
		return false

	# Keep each imported character's own Skeleton3D and skin binding. The
	# benchmark is an animation source only; its pose deltas are retargeted
	# onto the character's native bone rests by AraSkeletonRetargeter.
	var carrier_root: Node3D
	if ResourceLoader.exists(ARA_ANIMATION_CARRIER_PATH):
		var carrier_packed := load(ARA_ANIMATION_CARRIER_PATH) as PackedScene
		if carrier_packed != null:
			carrier_root = carrier_packed.instantiate() as Node3D

	var body_skeleton := _find_skeleton(body_root)
	var carrier_skeleton := _find_skeleton(carrier_root) if carrier_root != null else null
	var carrier_animation_player := _find_animation_player(carrier_root) if carrier_root != null else null
	var retargeted := false
	if body_skeleton != null and carrier_skeleton != null and carrier_animation_player != null:
		# Keep the source skeleton and AnimationPlayer alive, but hide its
		# benchmark meshes. No character mesh is reparented or rebound.
		var carrier_meshes: Array[MeshInstance3D] = []
		_collect_meshes(carrier_root, carrier_meshes)
		for mesh in carrier_meshes:
			mesh.visible = false
		skeleton_retargeter = ARA_SKELETON_RETARGETER.new() as SkeletonModifier3D
		skeleton_retargeter.name = "AraAnimationRetargeter"
		var mapped_bones: int = skeleton_retargeter.configure(carrier_skeleton, body_skeleton)
		if mapped_bones >= 20:
			animation_source_root = carrier_root
			animation_source_root.name = "AraAnimationSource"
			add_child(animation_source_root)
			model_root = body_root
			model_root.name = "AraModel"
			add_child(model_root)
			body_skeleton.add_child(skeleton_retargeter)
			animation_player = carrier_animation_player
			retargeted = true
		else:
			push_warning("Ara character '%s' only maps %d animation bones; leaving its native rig unmodified." % [glb_path, mapped_bones])
			skeleton_retargeter.free()
			skeleton_retargeter = null
	if not retargeted:
		if carrier_root != null and is_instance_valid(carrier_root) and carrier_root.get_parent() == null:
			carrier_root.free()
		model_root = body_root
		model_root.name = "AraModel"
		add_child(model_root)
		animation_player = _find_animation_player(model_root)
		if body_skeleton != null and ResourceLoader.exists(ARA_ANIMATION_CARRIER_PATH):
			push_warning("Ara animation retargeting unavailable; retaining native character rig: " + glb_path)

	model_root.name = "AraModel"
	model_root.rotation.y += MODEL_FORWARD_YAW_OFFSET
	loaded_asset_path = glb_path
	if portrait_renderer == null:
		portrait_renderer = CharacterPortraitRenderer.new()
		portrait_renderer.name = "PortraitRenderer"
		add_child(portrait_renderer)
	portrait_renderer.configure(model_root)
	if animation_player == null:
		animation_player = _find_animation_player(model_root)
	if animation_player != null and not animation_player.animation_finished.is_connected(_on_camp_animation_finished):
		animation_player.animation_finished.connect(_on_camp_animation_finished)
	_camp_sleep_transition_pending = false
	call_deferred("_play_idle_if_available")
	return true
func _character_garment_asset_path(garment_id: String) -> String:
	if loaded_asset_path.is_empty() or character_id.is_empty():
		return ""
	# Legacy fitted assets for clothing categories not yet ported to native
	# generation remain keyed by canonical wearer identity. Bikini top, briefs
	# and skirt bypass this path and are generated from the live wearer GLB.
	var character_key := character_id.to_lower().replace("-", "_")
	var candidate := GARMENT_ASSET_ROOT + "characters/" + character_key + "/" + garment_id + ".glb"
	return candidate if ResourceLoader.exists(candidate) else ""


## A fitted runtime mesh is deployable only when its colocated manifest records
## a successful build and the installed GLB matches that exact output hash.
func _is_verified_fitted_garment(path: String, garment_id: String) -> bool:
	if path.is_empty() or not FileAccess.file_exists(path):
		return false
	var manifest_path := path.get_base_dir().path_join("fit-manifest.json")
	if not FileAccess.file_exists(manifest_path):
		return false
	var manifest_file := FileAccess.open(manifest_path, FileAccess.READ)
	if manifest_file == null:
		return false
	var manifest_value: Variant = JSON.parse_string(manifest_file.get_as_text())
	manifest_file.close()
	if not manifest_value is Dictionary:
		return false
	var garments: Variant = manifest_value.get("garments", {})
	if not garments is Dictionary:
		return false
	var entry: Variant = garments.get(garment_id, {})
	if not entry is Dictionary or String(entry.get("status", "")) != "built":
		return false
	var expected_hash := String(entry.get("output_sha256", ""))
	if expected_hash.is_empty():
		return false
	return FileAccess.get_sha256(path).to_lower() == expected_hash.to_lower()


func _clear_garment_attachments() -> void:
	for garment_id in garment_attachments:
		for instance in garment_attachments[garment_id]:
			if is_instance_valid(instance):
				instance.queue_free()
	garment_attachments.clear()
	garment_attachment_signatures.clear()


static func is_unsupported_procedural_garment(garment_id: String) -> bool:
	return UNSUPPORTED_PROCEDURAL_GARMENTS.has(garment_id)


func _set_garment_attachment_visible(garment_id: String, visible: bool, appearance: Dictionary = {}, render_priority: int = -1) -> void:
	if garment_id.is_empty() or body_variant not in ["female", "male"]:
		return
	# Footwear is catalogued as equipment intent, but has no native procedural
	# geometry yet. Never route it through the legacy fitted-GLB loader.
	if visible and is_unsupported_procedural_garment(garment_id):
		if not has_meta("ara_unsupported_footwear_reported_" + garment_id):
			set_meta("ara_unsupported_footwear_reported_" + garment_id, true)
			push_warning("[Ara procedural garment unsupported] character=%s garment=%s reason=procedural footwear geometry is not implemented; legacy GLB fallback disabled" % [character_id, garment_id])
		return
	if not visible:
		for instance in garment_attachments.get(garment_id, []):
			if is_instance_valid(instance):
				instance.visible = false
		return
	if RUNTIME_GENERATED_GARMENTS.has(garment_id):
		if not garment_attachments.has(garment_id):
			return
	elif not garment_attachments.has(garment_id) and not _load_garment_attachment(garment_id):
		return
	# Render priority orders transparent layers; mesh depth still determines opaque overlap.
	var layer_priority := render_priority if render_priority >= 0 else GarmentCatalog.get_render_priority_for_visual(garment_id)
	for instance in garment_attachments.get(garment_id, []):
		if is_instance_valid(instance):
			instance.visible = true
			for surface in range(instance.mesh.get_surface_count() if instance.mesh != null else 0):
				var source_material: Material = instance.get_active_material(surface)
				if source_material == null:
					continue
				var layered_material := source_material.duplicate() as Material
				if layered_material == null:
					continue
				layered_material.render_priority = layer_priority
				instance.set_surface_override_material(surface, layered_material)


## Add exact lower-layer geometry to every outer garment's signature. This
## makes replacement/removal of an underlayer rebuild only the garments that
## depend on it, without special-casing a particular character or armour grade.
func _has_valid_garment_attachment(garment_id: String) -> bool:
	for instance_value in garment_attachments.get(garment_id, []):
		var instance := instance_value as MeshInstance3D
		if is_instance_valid(instance) and instance.mesh != null and instance.skin != null:
			return true
	return false


func _prepare_equipment_layer_signatures(
	visible_garments: Array[String],
	garment_appearances: Dictionary,
	garment_render_priorities: Dictionary
) -> void:
	for outer_value in visible_garments:
		var outer_id := String(outer_value)
		if not RUNTIME_GENERATED_GARMENTS.has(outer_id):
			continue
		var outer_priority := int(garment_render_priorities.get(outer_id, GarmentCatalog.get_render_priority_for_visual(outer_id)))
		var fitting_layers: Dictionary = {}
		for inner_value in visible_garments:
			var inner_id := String(inner_value)
			if inner_id == outer_id or not RUNTIME_GENERATED_GARMENTS.has(inner_id):
				continue
			var inner_priority := int(garment_render_priorities.get(inner_id, GarmentCatalog.get_render_priority_for_visual(inner_id)))
			if inner_priority >= outer_priority:
				continue
			fitting_layers[inner_id] = _runtime_garment_geometry_signature(
				inner_id, garment_appearances.get(inner_id, {})
			)
		var outer_appearance: Dictionary = garment_appearances.get(outer_id, {}).duplicate(true)
		if fitting_layers.is_empty():
			outer_appearance.erase("fitting_layers")
		else:
			outer_appearance["fitting_layers"] = fitting_layers
		garment_appearances[outer_id] = outer_appearance


func _collect_existing_fitting_layers(
	visible_garments: Array[String],
	runtime_requests: Dictionary,
	garment_render_priorities: Dictionary
) -> Dictionary:
	var fitting_ids: Array[String] = []
	var fitting_signatures: Dictionary = {}
	for inner_value in visible_garments:
		var inner_id := String(inner_value)
		if not RUNTIME_GENERATED_GARMENTS.has(inner_id) or runtime_requests.has(inner_id):
			continue
		if not _has_valid_garment_attachment(inner_id):
			continue
		var inner_priority := int(garment_render_priorities.get(inner_id, GarmentCatalog.get_render_priority_for_visual(inner_id)))
		var supports_a_requested_outer_layer := false
		for requested_value in runtime_requests.keys():
			var requested_id := String(requested_value)
			var requested_priority := int(garment_render_priorities.get(requested_id, GarmentCatalog.get_render_priority_for_visual(requested_id)))
			if requested_priority > inner_priority:
				supports_a_requested_outer_layer = true
				break
		if not supports_a_requested_outer_layer:
			continue
		var attached_parts: Array = garment_attachments.get(inner_id, [])
		if attached_parts.is_empty():
			continue
		fitting_ids.append(inner_id)
		fitting_signatures[inner_id] = String(garment_attachment_signatures.get(inner_id, ""))
	fitting_ids.sort()
	return {"ids": fitting_ids, "signatures": fitting_signatures}


func _runtime_garment_prebake_signature(garment_id: String, appearance: Dictionary) -> String:
	# Universal starting-outfit scenes are baked as a complete ordered outfit.
	# Their per-garment signatures predate dependency signatures, so compare the
	# base garment geometry when attaching the complete initial outfit only.
	var base_appearance := appearance.duplicate(true)
	base_appearance.erase("fitting_layers")
	return _runtime_garment_geometry_signature(garment_id, base_appearance)


func _runtime_garment_geometry_signature(garment_id: String, appearance: Dictionary) -> String:
	var geometry := {"garment": garment_id}
	match garment_id:
		"leather_armor", "leather_cap":
			geometry["fit_sliders"] = appearance.get("fit_sliders", {})
			geometry["armour_params"] = appearance.get("armour_params", {})
			geometry["helmet_params"] = appearance.get("helmet_params", {})
		"corset":
			geometry["fit_sliders"] = appearance.get("fit_sliders", {})
		"bra":
			geometry["fit_sliders"] = appearance.get("fit_sliders", {})
			for key in ["coverage", "cup_thickness_cm", "back_strap_cm", "shoulder_strap_cm", "support", "compression", "strapless"]:
				if appearance.has(key):
					geometry[key] = appearance[key]
		"pants", "trousers", "shorts":
			geometry["fit_sliders"] = appearance.get("fit_sliders", { "length": 0.3 if garment_id == "shorts" else 1.0 })
			for key in ["under_skirt", "under_skirt_top", "under_skirt_length_ratio", "under_skirt_length_cm", "under_skirt_cover_hem", "back_ruching", "elasticity", "fabric_tension"]:
				if appearance.has(key):
					geometry[key] = appearance[key]
		"briefs", "lace_briefs", "fishnet_briefs":
			geometry["fit_sliders"] = appearance.get("fit_sliders", {})
			geometry["fabric_tension"] = appearance.get("fabric_tension", 0.6)
			geometry["bottom_cut"] = appearance.get("bottom_cut", "string")
		"shirt", "tunic", "long_tunic", "uniform_shirt", "fatigue_shirt", "tattered_shirt", "dress":
			var partial_value: Variant = appearance.get("top_params", appearance)
			var partial: Dictionary = partial_value.duplicate(true) if partial_value is Dictionary else {}
			geometry["top_params"] = ARA_RUNTIME_TOP_PARAMS.for_garment(garment_id, partial)
		"skirt":
			# These are the exact keys consumed by AraRuntimeParametricSkirtGeometry.
			# Include every geometry-affecting parameter so changing any tailor
			# control requests a rebuild rather than reusing stale mesh geometry.
			for key in [
				"skirt_top", "skirt_length_ratio", "skirt_length_cm",
				"skirt_hem_width_ratio", "skirt_hem_depth_ratio",
				"skirt_flare_start", "skirt_flare_curve", "skirt_looseness",
				"skirt_ease_ratio", "skirt_top_ease_ratio", "skirt_profile",
				"skirt_slits", "top", "length_ratio", "hem_width_ratio",
				"hem_depth_ratio", "flare_start", "flare_curve", "looseness",
				"ease_ratio", "top_ease_ratio", "profile", "slits"
			]:
				if appearance.has(key):
					geometry[key] = appearance[key]
			# Preserve generator defaults when a setting is absent, but make
			# the default values explicit in the signature for deterministic rebuilds.
			geometry["skirt_top"] = appearance.get("skirt_top", 0.5)
			geometry["skirt_length_ratio"] = appearance.get("skirt_length_ratio", 0.46)
			geometry["skirt_hem_width_ratio"] = appearance.get("skirt_hem_width_ratio", 1.75)
			geometry["skirt_hem_depth_ratio"] = appearance.get("skirt_hem_depth_ratio", 0.9)
			geometry["skirt_flare_start"] = appearance.get("skirt_flare_start", 0.25)
			geometry["skirt_flare_curve"] = appearance.get("skirt_flare_curve", 1.2)
			geometry["skirt_looseness"] = appearance.get("skirt_looseness", 0.7)
			geometry["skirt_ease_ratio"] = appearance.get("skirt_ease_ratio", 0.012)
			geometry["skirt_top_ease_ratio"] = appearance.get("skirt_top_ease_ratio", 0.006)
			geometry["skirt_profile"] = appearance.get("skirt_profile", [])
			geometry["skirt_slits"] = appearance.get("skirt_slits", [])
	var shape_signature := body_shape_signature
	if garment_id == "bra" and model_root != null:
		shape_signature = String(model_root.get_meta("ara_body_shape_signature_by_garment", {}).get("bra", shape_signature))
	if appearance.has("fitting_layers"):
		geometry["fitting_layers"] = appearance["fitting_layers"]
	geometry["body_shape_signature"] = shape_signature
	return JSON.stringify(geometry)


func _load_garment_attachment(garment_id: String) -> bool:
	if model_root == null:
		return false
	var requires_fitted_asset := character_id in [
		"player",
		"companion_wren_talbot",
		"companion_dagna",
		"companion_reyna_fletcher",
		"companion_mirabel_quill"
	]
	var path := _character_garment_asset_path(garment_id)
	# Never silently substitute an old body-filename alias or generic Ara
	# garment for the player/authored companions. A missing canonical output is
	# a build/deployment error, not permission to show an abandoned prototype.
	if path.is_empty() and not requires_fitted_asset:
		path = GarmentCatalog.get_asset_path(garment_id, body_variant)
	if path.is_empty() and not requires_fitted_asset:
		path = GARMENT_ASSET_ROOT + body_variant + "_" + garment_id + ".glb"
	if path.is_empty():
		push_error("Missing wearer-fitted Ara garment: character=%s garment=%s body=%s; generic fallback disabled" % [character_id, garment_id, loaded_asset_path])
		return false
	if requires_fitted_asset and not _is_verified_fitted_garment(path, garment_id):
		push_error("Rejected unverified fitted Ara garment: character=%s garment=%s path=%s; fit manifest/status/output hash must match" % [character_id, garment_id, path])
		return false
	print("[Ara fitted garment] character=%s garment=%s path=%s" % [character_id, garment_id, path])
	if not ResourceLoader.exists(path) and garment_id == "long_tunic" and body_variant == "male":
		path = GarmentCatalog.get_asset_path("tunic", "male")
	if not ResourceLoader.exists(path):
		push_warning("Ara garment '%s' is not installed at %s" % [garment_id, path])
		return false
	var target_skeleton := _find_skeleton(model_root)
	if target_skeleton == null:
		push_warning("Cannot attach Ara garment '%s': target body has no Skeleton3D" % garment_id)
		return false
	var packed := load(path) as PackedScene
	if packed == null:
		push_warning("Ara garment '%s' could not be loaded as a PackedScene" % path)
		return false
	var source_root := packed.instantiate()
	var source_skeleton := _find_skeleton(source_root)
	if source_skeleton == null or not _same_skeleton(source_skeleton, target_skeleton):
		source_root.free()
		push_warning("Cannot attach Ara garment '%s': garment skeleton does not match actor skeleton" % garment_id)
		return false
	var source_meshes: Array[MeshInstance3D] = []
	_collect_skinned_meshes(source_root, source_meshes)
	if source_meshes.is_empty():
		source_root.free()
		push_warning("Ara garment '%s' contains no skinned meshes" % garment_id)
		return false
	var attached: Array[MeshInstance3D] = []
	for source_mesh in source_meshes:
		var instance := source_mesh.duplicate() as MeshInstance3D
		if instance == null:
			continue
		instance.name = "Garment_%s_%s" % [garment_id, source_mesh.name]
		instance.set_meta("ara_external_garment", true)
		# Garment GLBs may nest skinned meshes beneath transformed scene nodes.
		# Reparenting the mesh directly under model_root without carrying that
		# accumulated transform moves the garment away from its bind pose (in
		# practice, underwear can appear at the head or far from the body).
		instance.transform = _transform_from_scene_root(source_mesh, source_root)
		model_root.add_child(instance)
		instance.skeleton = instance.get_path_to(target_skeleton)
		instance.visible = false
		attached.append(instance)
	source_root.free()
	if attached.is_empty():
		return false
	garment_attachments[garment_id] = attached
	var current_body_parameters: Dictionary = get_meta("body_parameters", {})
	if not current_body_parameters.is_empty():
		apply_body_parameters(current_body_parameters)
	return true


## Return a Node3D's accumulated local transform in its imported scene-root
## coordinate frame. This is required when flattening imported GLB hierarchies.
func _transform_from_scene_root(node: Node3D, scene_root: Node3D) -> Transform3D:
	var chain: Array[Transform3D] = []
	var cursor: Node = node
	while cursor != null and cursor != scene_root:
		if cursor is Node3D:
			chain.push_front((cursor as Node3D).transform)
		cursor = cursor.get_parent()
	if cursor != scene_root:
		push_warning("Ara attachment mesh is not a descendant of its imported scene root")
		return Transform3D.IDENTITY
	var result := scene_root.transform
	for local_transform in chain:
		result = result * local_transform
	return result


func _mesh_surface_name(mesh: Mesh, surface: int) -> String:
	# PrimitiveMesh resources (including SphereMesh used by piercing details)
	# do not implement ArrayMesh's surface label accessor.
	if mesh is ArrayMesh:
		return String((mesh as ArrayMesh).surface_get_name(surface))
	return ""


func _surface_label(mesh_instance: MeshInstance3D, surface: int) -> String:
	var material := mesh_instance.mesh.surface_get_material(surface)
	var material_name := material.resource_name.to_lower() if material != null else ""
	return material_name + " " + _mesh_surface_name(mesh_instance.mesh, surface).to_lower()


func _set_modular_surface_visible(mesh_instance: MeshInstance3D, surface: int, visible: bool) -> void:
	var key := "ara_modular_original_%d_%d" % [mesh_instance.get_instance_id(), surface]
	if not mesh_instance.has_meta(key):
		mesh_instance.set_meta(key, mesh_instance.get_active_material(surface))
	var original := mesh_instance.get_meta(key) as Material
	if visible:
		mesh_instance.set_surface_override_material(surface, original)
		return
	var hidden := original.duplicate() as StandardMaterial3D if original is StandardMaterial3D else StandardMaterial3D.new()
	hidden.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hidden.albedo_color.a = 0.0
	hidden.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mesh_instance.set_surface_override_material(surface, hidden)


## Render the actual equipped item instances from CharacterState.
func apply_equipment_visuals(equipped_item_data: Dictionary) -> void:
	var profile_garment_startup := not has_meta("ara_startup_garment_profile_emitted")
	var garment_profile_started_usec := Time.get_ticks_usec()
	var garment_profile_stage_started_usec := garment_profile_started_usec
	_last_equipped_item_data = equipped_item_data.duplicate(true)
	var hide_npc_outer := false
	var hide_npc_underwear := false
	if _is_npc_for_dev_garment_controls() and DEV_MODE_ACCESS.is_enabled():
		var dev_settings := DEV_MODE_ACCESS.settings_node()
		if dev_settings != null:
			hide_npc_outer = bool(dev_settings.get("hide_npc_outer_clothing"))
			hide_npc_underwear = bool(dev_settings.get("hide_npc_underwear"))
	var visible_garments: Array[String] = []
	var garment_appearances: Dictionary = {}
	var garment_render_priorities: Dictionary = {}
	var has_under_bottom := false
	var under_bottom_appearance: Dictionary = {}
	var weapon_id := ""
	var offhand_id := ""
	var helmet_id := ""
	for slot_variant in equipped_item_data:
		var slot := _safe_text(slot_variant)
		if is_dev_hidden_npc_equipment_slot(character_id, slot, hide_npc_outer, hide_npc_underwear):
			continue
		var item: Variant = equipped_item_data[slot_variant]
		if not item is Dictionary:
			continue
		var item_id := _safe_text(item.get("id", ""))
		if slot == "underBottom":
			has_under_bottom = true
			var under_bottom_value: Variant = item.get("garment_appearance", {})
			under_bottom_appearance = under_bottom_value.duplicate(true) if under_bottom_value is Dictionary else {}
		var garment_visual := _safe_text(item.get("garment_visual", ""))
		if not garment_visual.is_empty():
			var garment_id := _garment_asset_id(garment_visual)
			if not visible_garments.has(garment_id):
				visible_garments.append(garment_id)
			var appearance_value: Variant = item.get("garment_appearance", {})
			var appearance: Dictionary = appearance_value.duplicate(true) if appearance_value is Dictionary else {}
			if garment_id == "bra":
				appearance["garment_style_id"] = _safe_text(item.get("garment_style_id", item_id))
			garment_appearances[garment_id] = appearance
			garment_render_priorities[garment_id] = GarmentCatalog.get_layer_order_for_item(item)
		match slot:
			"weapon":
				weapon_id = item_id
			"offhand":
				offhand_id = item_id
			"helmet":
				helmet_id = item_id
				if item_id == "leather_cap" and not visible_garments.has("leather_cap"):
					visible_garments.append("leather_cap")
					garment_appearances["leather_cap"] = {}
					garment_render_priorities["leather_cap"] = 60
					if not garment_appearances.has("leather_cap") or garment_appearances["leather_cap"].is_empty():
						garment_appearances["leather_cap"] = _default_leather_appearance("leather_cap")

	helmet_hides_hair = helmet_id == "leather_cap" and helmet_visible
	# Recompute the body from the currently equipped shaping garments before
	# generating clothing. Refresh restores pristine meshes before applying a new
	# shape, so equipment changes never accumulate deformation.
	var previous_body_shape_signature := body_shape_signature
	if model_root != null and is_instance_valid(model_root):
		var body_morph_required := AraRuntimeBodyShaping._has_active_body_morph(body_variant, garment_appearances)
		body_shape_signature = AraRuntimeBodyShaping.refresh_model(model_root, body_variant, garment_appearances)
		if body_shape_signature.is_empty() and not body_morph_required:
			body_shape_signature = ARA_PREBAKED_STARTING_OUTFIT.base_body_shape_signature(body_variant)
		if body_variant == "male" and model_root != null and is_instance_valid(model_root):
			# Male anatomy support is a single body-shape adjustment shared by all
			# lower-body layers. Briefs take precedence when present; otherwise use
			# the outer trousers/shorts fabric setting. Wearing both never applies
			# the blend shape twice.
			# The equipment slot, not a particular visual ID, defines briefs.
			# This covers classic, lace, fishnet and future underBottom variants.
			var has_briefs := has_under_bottom
			var has_pants := false
			var pants_appearance: Dictionary = {}
			for pants_id in ["pants", "trousers", "shorts"]:
				if visible_garments.has(pants_id):
					has_pants = true
					var candidate: Variant = garment_appearances.get(pants_id, {})
					if candidate is Dictionary and not candidate.is_empty():
						pants_appearance = candidate
						break
			var briefs: Dictionary = under_bottom_appearance
			var briefs_fit: Dictionary = briefs.get("fit_sliders", {})
			var pants_fit: Dictionary = pants_appearance.get("fit_sliders", {})
			var tension := 0.6
			if has_briefs:
				tension = float(briefs_fit.get("fabric_tension", briefs.get("fabric_tension", 0.6)))
			elif has_pants:
				tension = float(pants_fit.get("fabric_tension", pants_appearance.get("fabric_tension", pants_appearance.get("elasticity", 0.6))))
			var previous_male_support := float(model_root.get_meta(AraRuntimeMaleSupport.META, -1.0))
			var current_male_support := AraRuntimeMaleSupport.apply(model_root, AraRuntimeMaleSupport.support_for(has_briefs or has_pants, tension))
			if not is_equal_approx(previous_male_support, current_male_support):
				# Support changes alter the extracted body surface, so every garment
				# fitted to that surface must be regenerated, not just the briefs.
				if has_meta("ara_runtime_garment_fitting_cache"):
					remove_meta("ara_runtime_garment_fitting_cache")
				garment_attachment_signatures.clear()
			var sizes: Dictionary = get_meta("male_anatomy_size_scales", {})
			if not sizes.is_empty():
				apply_male_anatomy_size(float(sizes.get("length", 1.0)), float(sizes.get("girth", 1.0)))
		else:
			# A body-variant swap must not leave a stale male-support flag on the new model.
			AraRuntimeMaleSupport.apply(model_root, 0.0)
	else:
		body_shape_signature = ""
	if previous_body_shape_signature != body_shape_signature and has_meta("ara_runtime_garment_fitting_cache"):
		remove_meta("ara_runtime_garment_fitting_cache")
	if profile_garment_startup:
		print("[GarmentStartupProfile] character=%s stage=body_shaping ms=%.2f" % [character_id, float(Time.get_ticks_usec() - garment_profile_stage_started_usec) / 1000.0])
	garment_profile_stage_started_usec = Time.get_ticks_usec()

	# Reset previous attachments first. A failed/missing replacement must never
	# hide the source garment and leave a character naked.
	for garment_id in garment_attachments.keys():
		_set_garment_attachment_visible(_safe_text(garment_id), false)
	_prepare_equipment_layer_signatures(visible_garments, garment_appearances, garment_render_priorities)
	var runtime_requests: Dictionary = {}
	for garment_id in visible_garments:
		if not RUNTIME_GENERATED_GARMENTS.has(garment_id):
			continue
		var requested_appearance: Variant = garment_appearances.get(garment_id, {})
		var appearance_data: Dictionary = requested_appearance if requested_appearance is Dictionary else {}
		var requested_signature := _runtime_garment_geometry_signature(garment_id, appearance_data)
		if not _has_valid_garment_attachment(garment_id) or String(garment_attachment_signatures.get(garment_id, "")) != requested_signature:
			runtime_requests[garment_id] = appearance_data
	# Authored character starting outfits, including the authored player avatar,
	# are baked against their exact body GLB, body shape and per-garment signatures.
	# Any unmatched or subsequently changed garments retain the runtime fallback.
	# Attach a universal starting-outfit prebake only before this actor has any
	# fitted attachments. Later wardrobe changes must use dependency-aware
	# runtime generation so an old prebake cannot reintroduce stale outer layers.
	if not runtime_requests.is_empty() and garment_attachments.is_empty():
		var starting_geometry_signatures: Dictionary = {}
		for garment_variant in runtime_requests.keys():
			var garment_id := String(garment_variant)
			starting_geometry_signatures[garment_id] = _runtime_garment_prebake_signature(garment_id, runtime_requests[garment_id])
		var starting_outfit := ARA_PREBAKED_STARTING_OUTFIT.attach(
			model_root,
			loaded_asset_path,
			character_id,
			body_shape_signature,
			starting_geometry_signatures
		)
		var prebaked_attachments: Dictionary = starting_outfit.get("attachments", {})
		for garment_variant in prebaked_attachments.keys():
			var garment_id := String(garment_variant)
			for old_instance in garment_attachments.get(garment_id, []):
				if is_instance_valid(old_instance):
					old_instance.queue_free()
			garment_attachments[garment_id] = prebaked_attachments[garment_id]
			garment_attachment_signatures[garment_id] = _runtime_garment_geometry_signature(
				garment_id, garment_appearances.get(garment_id, {})
			)
			runtime_requests.erase(garment_id)
		if not prebaked_attachments.is_empty():
			print("[Ara prebaked starting outfit] character=%s garments=%s source=%s" % [character_id, str(prebaked_attachments.keys()), String(starting_outfit.get("source", ""))])
		elif not starting_outfit.get("ok", false):
			print("[Ara starting outfit cache miss] character=%s reason=%s" % [character_id, String(starting_outfit.get("error", "no matching prebake"))])
		var prebake_missing: Array = starting_outfit.get("missing", [])
		if not prebake_missing.is_empty():
			print("[Ara starting outfit fallback] character=%s runtime_garments=%s" % [character_id, str(prebake_missing)])

	# Existing fitted inner garments are inserted into the same cumulative
	# fitting surface as newly generated layers. Only layers below at least one
	# requested garment are needed; the generator merges both sets by priority.
	var fitting_layers: Dictionary = _collect_existing_fitting_layers(visible_garments, runtime_requests, garment_render_priorities)
	var existing_fitting_ids: Array[String] = fitting_layers.get("ids", [])
	var existing_fitting_signatures: Dictionary = fitting_layers.get("signatures", {})
	# If a newly requested outer garment has interaction metadata, rebuild
	# eligible attached inner layers through the same procedural path. This
	# makes a universal prebake an input/cache hit, not a separate clothing
	# implementation, and lets the interaction stage update its fabric geometry.
	for outer_value in runtime_requests.keys().duplicate():
		var outer_id := String(outer_value)
		var outer_appearance: Dictionary = garment_appearances.get(outer_id, {})
		var outer_profile := ARA_RUNTIME_GARMENT_GENERATOR.interaction_profile_for_garment(outer_id, outer_appearance)
		if outer_profile.is_empty():
			continue
		var outer_priority := int(garment_render_priorities.get(outer_id, GarmentCatalog.get_render_priority_for_visual(outer_id)))
		for inner_id in existing_fitting_ids:
			if runtime_requests.has(inner_id):
				continue
			var inner_priority := int(garment_render_priorities.get(inner_id, GarmentCatalog.get_render_priority_for_visual(inner_id)))
			if inner_priority >= outer_priority:
				continue
			var inner_appearance: Dictionary = garment_appearances.get(inner_id, {})
			var inner_profile := ARA_RUNTIME_GARMENT_GENERATOR.interaction_profile_for_garment(inner_id, inner_appearance)
			if inner_profile.is_empty():
				continue
			runtime_requests[inner_id] = inner_appearance.duplicate(true)
	var failed_runtime_garments: Dictionary = {}
	# Scene-level persistence tests can opt out of expensive live mesh fitting.
	# They validate restored simulation and actor identity, not garment geometry;
	# dedicated garment tests exercise the runtime generator separately.
	var skip_runtime_garment_fitting := OS.get_environment("SILVERHART_SKIP_RUNTIME_GARMENT_FITTING") == "1"
	if not runtime_requests.is_empty() and not skip_runtime_garment_fitting:
		var fitting_cache: Dictionary = get_meta("ara_runtime_garment_fitting_cache", {})
		var generated_batch: Dictionary = ARA_RUNTIME_GARMENT_GENERATOR.attach_equipped_garments(
			model_root,
			body_variant,
			runtime_requests,
			fitting_cache,
			existing_fitting_ids,
			garment_render_priorities,
			existing_fitting_signatures
		)
		set_meta("ara_runtime_garment_fitting_cache", fitting_cache)
		var new_attachments: Dictionary = generated_batch.get("attachments", {})
		for garment_variant in runtime_requests.keys():
			var garment_id := String(garment_variant)
			if not new_attachments.has(garment_id):
				failed_runtime_garments[garment_id] = true
				push_warning("Could not regenerate equipped %s for %s: %s" % [garment_id, character_id, String(generated_batch.get("errors", {}).get(garment_id, generated_batch.get("error", "unknown runtime garment error")))])
				continue
			for old_instance in garment_attachments.get(garment_id, []):
				if is_instance_valid(old_instance):
					old_instance.queue_free()
			garment_attachments[garment_id] = new_attachments[garment_id]
			garment_attachment_signatures[garment_id] = _runtime_garment_geometry_signature(garment_id, runtime_requests[garment_id])
		if generated_batch.has("diagnostics"):
			set_meta("ara_runtime_garment_diagnostics", generated_batch.diagnostics)
			print("[Ara runtime garment batch] character=%s diagnostics=%s" % [character_id, JSON.stringify(generated_batch.diagnostics)])

	if profile_garment_startup:
		print("[GarmentStartupProfile] character=%s stage=geometry_generation ms=%.2f runtime_requests=%d" % [character_id, float(Time.get_ticks_usec() - garment_profile_stage_started_usec) / 1000.0, runtime_requests.size()])
	garment_profile_stage_started_usec = Time.get_ticks_usec()
	var active_replacements: Array[String] = []
	for garment_id in visible_garments:
		if failed_runtime_garments.has(garment_id):
			# Never reveal stale geometry after a failed replacement/refit.
			continue
		var appearance: Variant = garment_appearances.get(garment_id, {})
		var should_show_garment := garment_id != "leather_cap" or helmet_visible
		var had_attachment := garment_attachments.has(garment_id)
		if had_attachment and appearance is Dictionary and not appearance.is_empty():
			var generated_at_runtime := RUNTIME_GENERATED_GARMENTS.has(garment_id)
			GarmentAppearance.apply_to(garment_attachments[garment_id], appearance, not generated_at_runtime)
		_set_garment_attachment_visible(
			garment_id,
			should_show_garment,
			appearance if appearance is Dictionary else {},
			int(garment_render_priorities.get(garment_id, -1))
		)
		# Legacy, non-generated attachments may be loaded by the visibility call
		# above; apply their appearance and priority after that one-time load.
		if not had_attachment and garment_attachments.has(garment_id) and appearance is Dictionary and not appearance.is_empty():
			GarmentAppearance.apply_to(garment_attachments[garment_id], appearance, true)
			_set_garment_attachment_visible(garment_id, should_show_garment, appearance, int(garment_render_priorities.get(garment_id, -1)))
		if garment_attachments.has(garment_id):
			active_replacements.append(garment_id)

	# Render clothing only through fitted, skinned attachments created from the
	# equipped item map. This applies equally to generic Ara bodies and authored
	# companion/NPC GLBs; unequipped baked garment surfaces are hidden.
	if model_root != null:
		var character_meshes: Array[MeshInstance3D] = []
		_collect_meshes(model_root, character_meshes)
		for mesh_instance in character_meshes:
			if not is_instance_valid(mesh_instance) or mesh_instance.mesh == null:
				continue
			if hair_instances.has(mesh_instance) or bool(mesh_instance.get_meta("ara_external_garment", false)):
				continue
			for surface in range(mesh_instance.mesh.get_surface_count()):
				var hidden_key := "ara_equipped_surface_hidden_%d_%d" % [mesh_instance.get_instance_id(), surface]
				if mesh_instance.has_meta(hidden_key):
					_set_modular_surface_visible(mesh_instance, surface, true)
					mesh_instance.remove_meta(hidden_key)
				var label := _surface_label(mesh_instance, surface) + " " + mesh_instance.name
				# All baked clothing surfaces are hidden by default. A visible
				# garment must come from an equipped item and its separate fitted
				# runtime mesh; unequipping therefore cannot leave baked clothing
				# behind on companion or generated NPC GLBs.
				var hide_source_garment := _is_known_garment_surface(label)
				# A fitted attachment replaces its matching baked surface only after
				# the attachment has loaded successfully. If one wearer's generated
				# GLB is missing or invalid, keep that equipped source surface visible
				# rather than leaving a hole in the outfit. Unequipped baked layers
				# remain hidden.
				for garment_id in visible_garments:
					if _garment_label_matches(label, garment_id):
						hide_source_garment = active_replacements.has(garment_id)
						break
				if hide_source_garment:
					_set_modular_surface_visible(mesh_instance, surface, false)
					mesh_instance.set_meta(hidden_key, true)

	if profile_garment_startup:
		print("[GarmentStartupProfile] character=%s stage=attachment_materials_and_source_visibility ms=%.2f" % [character_id, float(Time.get_ticks_usec() - garment_profile_stage_started_usec) / 1000.0])
	equipment_prop_ids = {
		"weapon": _weapon_prop_id(weapon_id),
		"offhand": "round_shield" if offhand_id == "wooden_shield" else ("kite_shield" if offhand_id == "bulwark_shield" else ""),
		"helmet": _helmet_prop_id(helmet_id)
	}
	equipment_socket_names = {"weapon": "WeaponR", "offhand": "WeaponL", "helmet": "Head"}
	_apply_helmet_hair_visibility()
	equipment_stowed.clear()
	for slot in equipment_prop_ids:
		_set_equipment_prop(_safe_text(slot), _safe_text(equipment_prop_ids[slot]), _safe_text(equipment_socket_names[slot]))
	# Weapons are carried stowed outside combat. Rebuilds preserve combat mode.
	if not _weapon_combat_drawn and not String(equipment_prop_ids.get("weapon", "")).is_empty():
		set_equipment_stowed("weapon", true, 0.0)
	refresh_portrait()
	if profile_garment_startup:
		print("[GarmentStartupProfile] character=%s stage=total ms=%.2f garments=%d" % [character_id, float(Time.get_ticks_usec() - garment_profile_started_usec) / 1000.0, visible_garments.size()])
		set_meta("ara_startup_garment_profile_emitted", true)


static func _default_leather_appearance(visual_id: String) -> Dictionary:
	var base_colour := "#80502F"
	var trim_colour := "#59351F"
	var regions: Dictionary = {}
	if visual_id == "leather_cap":
		regions = {
			"cap_crown": {"material_id": "leather", "colour": base_colour, "opacity": 1.0},
			"cap_brow_band": {"material_id": "leather", "colour": trim_colour, "opacity": 1.0},
			"cap_cheek_flaps": {"material_id": "leather", "colour": base_colour, "opacity": 1.0},
			"body": {"material_id": "leather", "colour": base_colour, "opacity": 1.0}
		}
	else:
		regions = {
			"cuirass": {"material_id": "leather", "colour": base_colour, "opacity": 1.0},
			"shoulder_straps": {"material_id": "leather", "colour": trim_colour, "opacity": 1.0},
			"fauld": {"material_id": "leather", "colour": "#895735", "opacity": 1.0},
			"tassets": {"material_id": "leather", "colour": base_colour, "opacity": 1.0},
			"spaulders": {"material_id": "leather", "colour": base_colour, "opacity": 1.0},
			"bracers": {"material_id": "leather", "colour": base_colour, "opacity": 1.0},
			"greaves": {"material_id": "leather", "colour": base_colour, "opacity": 1.0},
			"boots": {"material_id": "leather", "colour": trim_colour, "opacity": 1.0},
			"body": {"material_id": "leather", "colour": base_colour, "opacity": 1.0}
		}
	return {"material_id": "leather", "colour": base_colour, "opacity": 1.0, "regions": regions}

static func _safe_text(value: Variant, fallback: String = "") -> String:
	if value == null:
		return fallback
	if value is String or value is StringName:
		return String(value)
	return str(value)


## Move an already-equipped visual to its item's stow profile (or back to its
## normal hand/head socket). This is a presentation-only attachment change:
## inventory and equipped-item state are untouched.
func set_equipment_stowed(slot: String, stowed: bool, duration: float = 0.25) -> bool:
	if not equipment_prop_ids.has(slot) or not equipment_socket_names.has(slot) or not equipment_attachments.has(slot):
		return false
	var prop_id := String(equipment_prop_ids[slot])
	if prop_id.is_empty() or not is_finite(duration) or duration < 0.0:
		return false
	var stow_profile: Dictionary = EQUIPMENT_STOW_PROFILES.get_profile_for_item(prop_id) if stowed else {}
	if stowed and stow_profile.is_empty():
		return false
	var skeleton := _find_skeleton(model_root) if model_root != null else null
	if skeleton == null:
		return false
	var candidates: Array = stow_profile.get("bone_aliases", [])
	if candidates.is_empty():
		match String(equipment_socket_names[slot]):
			"WeaponR":
				candidates = ["WeaponR", "Hand.R", "hand_r", "mixamorig:RightHand", "RightHand"]
			"WeaponL":
				candidates = ["WeaponL", "Hand.L", "hand_l", "mixamorig:LeftHand", "LeftHand"]
			_:
				candidates = ["Head", "head", "mixamorig:Head"]
	var bone_index := ARM_RIG_BUILDER.find_bone(skeleton, candidates)
	if bone_index < 0:
		return false
	var destination := BoneAttachment3D.new()
	destination.name = "Equipment_%s_TransferTarget" % slot
	destination.bone_name = String(skeleton.get_bone_name(bone_index))
	skeleton.add_child(destination)
	var target_transform := Transform3D.IDENTITY
	if not stow_profile.is_empty():
		var local_position: Vector3 = stow_profile.get("position", Vector3.ZERO)
		var local_rotation_degrees: Vector3 = stow_profile.get("rotation_degrees", Vector3.ZERO)
		target_transform = Transform3D(
			Basis.from_euler(Vector3(
				deg_to_rad(local_rotation_degrees.x),
				deg_to_rad(local_rotation_degrees.y),
				deg_to_rad(local_rotation_degrees.z)
			)),
			local_position
		)
	var transfer: Dictionary = transfer_equipment_visual(slot, destination, target_transform, duration)
	if not bool(transfer.get("ok", false)):
		destination.queue_free()
		return false
	equipment_stowed[slot] = stowed
	return true


## Switch the weapon presentation between its carry profile and right-hand grip.
## This never changes CharacterState or inventory; callers drive it from the encounter lifecycle.
func set_weapon_combat_ready(ready_for_combat: bool, duration: float = 0.35) -> bool:
	_weapon_combat_drawn = ready_for_combat
	if not equipment_prop_ids.has("weapon") or String(equipment_prop_ids.get("weapon", "")).is_empty():
		return true
	if bool(equipment_stowed.get("weapon", false)) == (not ready_for_combat):
		return true
	return set_equipment_stowed("weapon", not ready_for_combat, duration)


## Transfer the existing visual prop between already-created attachment sockets.
## Reparenting preserves the same prop instance and its world transform; only its
## local transform is animated toward the destination grip/stow transform.
## The caller owns creation and placement of the destination attachment.
func transfer_equipment_visual(
	slot: String,
	target_attachment: Node3D,
	target_transform: Transform3D,
	duration: float = 0.25
) -> Dictionary:
	if not equipment_attachments.has(slot):
		return {"ok": false, "reason": "equipment slot is not attached"}
	if target_attachment == null or not is_instance_valid(target_attachment) or not target_attachment.is_inside_tree():
		return {"ok": false, "reason": "destination attachment must be inside the scene tree"}
	if not is_finite(duration) or duration < 0.0:
		return {"ok": false, "reason": "transfer duration must be finite and non-negative"}
	var source_attachment: Node = equipment_attachments[slot]
	if not is_instance_valid(source_attachment):
		return {"ok": false, "reason": "source attachment is unavailable"}
	var prop: Node3D = null
	for child in source_attachment.get_children():
		if child is Node3D:
			prop = child as Node3D
			break
	if prop == null:
		return {"ok": false, "reason": "source attachment has no visual prop"}
	if _equipment_transfer_tweens.has(slot):
		var previous_tween: Tween = _equipment_transfer_tweens[slot]
		if is_instance_valid(previous_tween) and previous_tween.is_running():
			previous_tween.kill()
		_equipment_transfer_tweens.erase(slot)
	# Keep the exact prop node and its current world-space pose at the hand-off.
	prop.reparent(target_attachment, true)
	equipment_attachments[slot] = target_attachment
	if is_instance_valid(source_attachment) and source_attachment != target_attachment:
		source_attachment.queue_free()
	if duration <= 0.0:
		prop.transform = target_transform
		return {"ok": true, "reason": "", "prop": prop}
	var transfer_tween := create_tween()
	_equipment_transfer_tweens[slot] = transfer_tween
	transfer_tween.tween_property(prop, "transform", target_transform, duration)
	transfer_tween.finished.connect(func() -> void:
		if _equipment_transfer_tweens.get(slot) == transfer_tween:
			_equipment_transfer_tweens.erase(slot)
	)
	return {"ok": true, "reason": "", "prop": prop, "tween": transfer_tween}


func _garment_asset_id(value: String) -> String:
	var normalized := value.to_lower().strip_edges().replace("-", "_").replace(" ", "_")
	if normalized == "briefs":
		return "briefs"
	if normalized in ["halter_bra_lace", "halter_bra_fishnet"]:
		return "bra"
	return normalized

func _is_known_garment_surface(label: String) -> bool:
	for garment_id in GARMENT_VISUALS:
		if _garment_label_matches(label, garment_id):
			return true
	return false


func _garment_label_matches(label: String, garment_id: String) -> bool:
	# Match complete name tokens, not arbitrary substrings. The old substring
	# test could classify body/skin surfaces as clothing (for example "braid"
	# as "bra") and could confuse "tunic" with "long_tunic".
	var separator_pattern := RegEx.new()
	separator_pattern.compile("[^a-z0-9]+")
	var label_tokens := separator_pattern.sub(label.to_lower(), " ", true).strip_edges().split(" ", false)
	var garment_tokens := separator_pattern.sub(garment_id.to_lower(), " ", true).strip_edges().split(" ", false)
	if garment_tokens.is_empty() or label_tokens.size() < garment_tokens.size():
		return false
	for start in range(label_tokens.size() - garment_tokens.size() + 1):
		# A short tunic must not match the "tunic" component of "long_tunic".
		if garment_tokens.size() == 1 and garment_tokens[0] == "tunic" and start > 0 and label_tokens[start - 1] == "long":
			continue
		var matches := true
		for offset in range(garment_tokens.size()):
			var label_token: String = label_tokens[start + offset]
			var garment_token: String = garment_tokens[offset]
			# Permit numbered exports such as "trousers01", but not unrelated
			# words that merely begin with the garment name.
			if label_token != garment_token:
				if not label_token.begins_with(garment_token):
					matches = false
					break
				var suffix := label_token.trim_prefix(garment_token)
				if not suffix.is_valid_int():
					matches = false
					break
		if matches:
			return true
	return false


func _weapon_prop_id(item_id: String) -> String:
	match item_id:
		"sword", "sword_arrow_deflection", "starforged_blade": return "sword"
		"dagger", "featherweight_dagger": return "knife"
		"axe", "hatchet": return "axe"
		"spear", "stormcaller_spear": return "spear"
		"bow", "nightowl_bow", "hunting_bow": return "silverhart_bow"
		"club", "ashenwood_club": return "club"
		"mace": return "mace"
		_: return ""


func _helmet_prop_id(item_id: String) -> String:
	match item_id:
		"nasal_helm", "huntsman_helm": return "nasal_helm"
		_: return ""


func _set_equipment_prop(slot: String, prop_id: String, socket_name: String, stowed: bool = false) -> void:
	if equipment_attachments.has(slot):
		var previous: Node = equipment_attachments[slot]
		if is_instance_valid(previous):
			previous.queue_free()
		equipment_attachments.erase(slot)
	if prop_id.is_empty():
		return
	var prop_path := EQUIPMENT_PROP_ROOT + prop_id + ".glb"
	if not ResourceLoader.exists(prop_path):
		push_warning("Equipped %s visual '%s' is not installed at %s" % [slot, prop_id, prop_path])
		return
	var skeleton := _find_skeleton(model_root) if model_root != null else null
	if skeleton == null:
		return
	var stow_profile: Dictionary = EQUIPMENT_STOW_PROFILES.get_profile_for_item(prop_id) if stowed else {}
	var candidates: Array = stow_profile.get("bone_aliases", [])
	if candidates.is_empty():
		match socket_name:
			"WeaponR":
				candidates = ["WeaponR", "Hand.R", "hand_r", "mixamorig:RightHand", "RightHand"]
			"WeaponL":
				candidates = ["WeaponL", "Hand.L", "hand_l", "mixamorig:LeftHand", "LeftHand"]
			_:
				candidates = ["Head", "head", "mixamorig:Head"]
	var bone_index := ARM_RIG_BUILDER.find_bone(skeleton, candidates)
	if bone_index < 0:
		push_warning("Cannot attach equipped %s: no compatible bone for socket %s" % [prop_id, socket_name])
		return
	var bone_name := String(skeleton.get_bone_name(bone_index))
	var packed := load(prop_path) as PackedScene
	if packed == null:
		return
	# A held shield is aligned from the left hand joints and forearm, rather
	# than hanging from the wrist bone like an ordinary hand prop.
	var attachment: Node3D = null
	if stow_profile.is_empty() and prop_id.ends_with("_shield"):
		attachment = SHIELD_MOUNT.create(skeleton)
	if attachment == null:
		var bone_attachment := BoneAttachment3D.new()
		bone_attachment.bone_name = bone_name
		attachment = bone_attachment
	attachment.name = "Equipment_" + slot
	skeleton.add_child(attachment)
	# Stowed items use item-specific attachment transforms. Hand-held items
	# retain their authored hand socket transform until the draw/stow animation
	# system transfers them between sockets.
	if not stow_profile.is_empty():
		var local_position: Vector3 = stow_profile.get("position", Vector3.ZERO)
		var local_rotation_degrees: Vector3 = stow_profile.get("rotation_degrees", Vector3.ZERO)
		attachment.transform = Transform3D(
			Basis.from_euler(Vector3(
				deg_to_rad(local_rotation_degrees.x),
				deg_to_rad(local_rotation_degrees.y),
				deg_to_rad(local_rotation_degrees.z)
			)),
			local_position
		)
	var prop := packed.instantiate()
	prop.name = prop_id
	attachment.add_child(prop)
	equipment_attachments[slot] = attachment


func apply_player_profile(profile: Dictionary) -> void:
	if model_root == null:
		return
	var skin := Color.from_string(str(profile.get("skin_colour", "#b9825f")), Color(0.72, 0.57, 0.43))
	var eye_colours := {
		"Brown": Color("#49301f"), "Light brown": Color("#795334"),
		"Dark brown": Color("#24170f"), "Green": Color("#55744b"),
		"Blue": Color("#426f9a"), "Grey": Color("#777d83"),
		"Ice blue": Color("#9bc8df"), "Blue green": Color("#4f8173"),
		"Hazel": Color("#78633c")
	}
	var hair_colours := {
		"Black": Color("#171513"), "Dark brown": Color("#49372a"),
		"Chestnut": Color("#75452d"), "Blonde": Color("#c6a45e"),
		"Red": Color("#9a422e"), "Silver": Color("#aaa9a3"),
		"White": Color("#e4dfd2"), "Blue": Color("#354d91"),
		"Green": Color("#426b49")
	}
	var skin_surfaces_tinted := tint_materials("skin", skin)
	var eye_surfaces_tinted := tint_materials("eye", eye_colours.get(str(profile.get("eye_colour", "Brown")), Color("#49301f")))
	set_meta("skin_surfaces_tinted", skin_surfaces_tinted)
	set_meta("eye_surfaces_tinted", eye_surfaces_tinted)
	print("[Ara appearance] asset=%s skin=%s surfaces=%d eyes=%s surfaces=%d" % [
		loaded_asset_path, skin.to_html(false), skin_surfaces_tinted,
		str(profile.get("eye_colour", "Brown")), eye_surfaces_tinted
	])
	var hair_colour_value := str(profile.get("hair_colour", "Dark brown"))
	current_hair_colour = Color.from_string(
		hair_colour_value,
		hair_colours.get(hair_colour_value, Color("#49372a"))
	)
	tint_materials("hair", current_hair_colour)
	_tint_attached_hair(current_hair_colour)

	apply_body_parameters(profile)
	var next_body_variant := str(profile.get("body_variant", "female"))
	if next_body_variant != body_variant:
		_clear_garment_attachments()
	body_variant = next_body_variant
	set_meta("body_variant", body_variant)
	set_meta("gender_presentation", str(profile.get("gender_presentation", "Feminine")))
	set_meta("pronouns", str(profile.get("pronouns", "they/them")))
	_apply_appearance_details(profile)
	if body_variant == "male":
		apply_male_anatomy_size(
			float(profile.get("male_anatomy_length_scale", 1.0)),
			float(profile.get("male_anatomy_girth_scale", 1.0))
		)
	refresh_portrait()

## Apply independent, measured-range size multipliers to the dedicated anatomy rig.
## AnatomyRoot is the parent of the shaft chain, so one local scale affects both
## flaccid and erect morph states without changing the rest of the body.
func apply_male_anatomy_size(length_scale: float, girth_scale: float) -> bool:
	if model_root == null or body_variant != "male":
		return false
	var skeleton := _find_skeleton(model_root)
	if skeleton == null:
		return false
	var root_bone := skeleton.find_bone("AnatomyRoot")
	if root_bone < 0:
		push_warning("Male anatomy size controls unavailable: AnatomyRoot is missing from %s" % loaded_asset_path)
		return false
	var base_scale: Vector3
	if has_meta("male_anatomy_base_pose_scale"):
		base_scale = get_meta("male_anatomy_base_pose_scale")
	else:
		base_scale = skeleton.get_bone_pose_scale(root_bone)
		set_meta("male_anatomy_base_pose_scale", base_scale)
	var safe_length := clampf(length_scale, 0.70, 1.30)
	var safe_girth := clampf(girth_scale, 0.70, 1.30)
	skeleton.set_bone_pose_scale(root_bone, base_scale * Vector3(safe_girth, safe_length, safe_girth))
	set_meta("male_anatomy_size_scales", {"length": safe_length, "girth": safe_girth})
	return true

## Attach a standalone Ara hair GLB to this character's existing skeleton.
## Both exports must use the same pinned Ara rig and bone ordering.
func set_hairstyle(glb_path: String) -> bool:
	if model_root == null:
		return false
	if not ResourceLoader.exists(glb_path):
		clear_hairstyle()
		return false
	var target_skeleton := _find_skeleton(model_root)
	if target_skeleton == null:
		push_warning("Cannot attach Ara hair: character has no Skeleton3D")
		return false
	var packed := load(glb_path) as PackedScene
	if packed == null:
		return false
	var source_root := packed.instantiate()
	var source_skeleton := _find_skeleton(source_root)
	if source_skeleton == null:
		source_root.free()
		push_warning("Cannot attach Ara hair: exported GLB has no Skeleton3D")
		return false
	var source_meshes: Array[MeshInstance3D] = []
	_collect_skinned_meshes(source_root, source_meshes)
	if source_meshes.is_empty():
		source_root.free()
		push_warning("Cannot attach Ara hair: GLB contains no skinned MeshInstance3D")
		return false

	clear_hairstyle()
	_set_embedded_hair_visible(false)
	for source_mesh in source_meshes:
		var instance := source_mesh.duplicate() as MeshInstance3D
		if instance == null:
			continue
		if not _remap_hair_skin_to_skeleton(instance, source_skeleton, target_skeleton):
			instance.free()
			source_root.free()
			clear_hairstyle()
			push_warning("Cannot attach Ara hair: its skin references bones absent from the character skeleton")
			return false
		instance.name = "Swappable_" + source_mesh.name
		instance.transform = _transform_from_scene_root(source_mesh, source_root)
		model_root.add_child(instance)
		instance.skeleton = instance.get_path_to(target_skeleton)
		hair_instances.append(instance)
	source_root.free()
	if hair_instances.is_empty():
		_set_embedded_hair_visible(not helmet_hides_hair)
		return false
	_tint_attached_hair(current_hair_colour)
	_apply_helmet_hair_visibility()
	refresh_portrait()
	return true

func clear_hairstyle() -> void:
	for instance in hair_instances:
		if is_instance_valid(instance):
			instance.queue_free()
	hair_instances.clear()
	_set_embedded_hair_visible(not helmet_hides_hair)
	refresh_portrait()

func _remap_hair_skin_to_skeleton(mesh_instance: MeshInstance3D, source_skeleton: Skeleton3D, target_skeleton: Skeleton3D) -> bool:
	if mesh_instance == null or mesh_instance.skin == null:
		push_warning("Ara hair remap: mesh has no Skin resource")
		return false
	var remapped_skin := mesh_instance.skin.duplicate() as Skin
	if remapped_skin == null:
		return false

	# Some exported Ara hairstyles retain auxiliary scalp/physics bones that
	# are not present in the lean runtime body rig. Preserve exact matches;
	# bind only unmatched hair influences to the target Head bone so the
	# hairstyle remains attached and follows head animation rather than being
	# discarded altogether.
	var head_bone := _find_bone_case_insensitive(target_skeleton, "head")
	if head_bone < 0:
		push_warning("Ara hair remap: target skeleton has no Head bone")
		return false
	var remapped_count := 0
	var fallback_count := 0
	for bind_index in range(remapped_skin.get_bind_count()):
		var source_bone_index := remapped_skin.get_bind_bone(bind_index)
		var source_bone_name := ""
		if source_bone_index >= 0 and source_bone_index < source_skeleton.get_bone_count():
			source_bone_name = source_skeleton.get_bone_name(source_bone_index)
		if source_bone_name.is_empty():
			source_bone_name = str(remapped_skin.get_bind_name(bind_index))
		var target_bone_index := target_skeleton.find_bone(source_bone_name)
		if target_bone_index < 0:
			target_bone_index = _find_bone_case_insensitive(target_skeleton, source_bone_name)
		if target_bone_index < 0:
			target_bone_index = head_bone
			fallback_count += 1
		else:
			remapped_count += 1
		remapped_skin.set_bind_bone(bind_index, target_bone_index)
		# Convert the original bind pose from the source rig into the target
		# rig's rest space. Replacing it with only target_rest.affine_inverse()
		# loses any mesh-space offset encoded by the source GLB's inverse bind
		# matrix; that can make an otherwise valid hairstyle float above the
		# scalp. At rest, target_rest * converted_bind must equal the original
		# source_rest * source_bind transform.
		var source_rest := target_skeleton.get_bone_global_rest(target_bone_index)
		if source_bone_index >= 0 and source_bone_index < source_skeleton.get_bone_count():
			source_rest = source_skeleton.get_bone_global_rest(source_bone_index)
		var source_bind := remapped_skin.get_bind_pose(bind_index)
		var target_rest := target_skeleton.get_bone_global_rest(target_bone_index)
		var converted_bind := target_rest.affine_inverse() * source_rest * source_bind
		remapped_skin.set_bind_pose(bind_index, converted_bind)

	mesh_instance.skin = remapped_skin
	if fallback_count > 0:
		print("[Ara hair remap] %s: %d named binds, %d auxiliary binds attached to Head" % [
			mesh_instance.name, remapped_count, fallback_count
		])
	return true


func _find_bone_case_insensitive(skeleton: Skeleton3D, requested_name: String) -> int:
	var wanted := requested_name.to_lower().replace("_", "").replace("-", "").replace(" ", "")
	if wanted.is_empty():
		return -1
	for bone_index in range(skeleton.get_bone_count()):
		var candidate := skeleton.get_bone_name(bone_index).to_lower().replace("_", "").replace("-", "").replace(" ", "")
		if candidate == wanted or candidate.ends_with(wanted) or wanted.ends_with(candidate):
			return bone_index
	return -1

## Extend the shared animation rig with source-only character bones.
## Male body exports append anatomy bones for independently controlled poses;
## ordinary clips leave these bones alone unless they contain explicit tracks.
## Keeping the shared prefix unchanged preserves the Skin's original bone indices.
func _same_skeleton(a: Skeleton3D, b: Skeleton3D) -> bool:
	if a.get_bone_count() != b.get_bone_count():
		return false
	for index in range(a.get_bone_count()):
		if a.get_bone_name(index) != b.get_bone_name(index):
			return false
	return true

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _collect_skinned_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.skin != null and mesh_instance.mesh != null:
			output.append(mesh_instance)
	for child in node.get_children():
		_collect_skinned_meshes(child, output)

func set_helmet_visible(visible: bool) -> void:
	helmet_visible = visible
	var helmet_value: Variant = _last_equipped_item_data.get("helmet", {})
	var helmet_item: Dictionary = helmet_value if helmet_value is Dictionary else {}
	var cap_equipped := String(helmet_item.get("id", "")) == "leather_cap"
	helmet_hides_hair = visible and cap_equipped
	_set_garment_attachment_visible("leather_cap", visible and cap_equipped)
	_apply_helmet_hair_visibility()
	refresh_portrait()


func _apply_helmet_hair_visibility() -> void:
	for instance in hair_instances:
		if is_instance_valid(instance):
			instance.visible = not helmet_hides_hair
	_set_embedded_hair_visible(not helmet_hides_hair)


func _set_embedded_hair_visible(visible: bool) -> void:
	if model_root == null:
		return
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model_root, meshes)
	for mesh_instance in meshes:
		if hair_instances.has(mesh_instance) or mesh_instance.mesh == null or not (mesh_instance.mesh is ArrayMesh):
			continue
		for surface in range(mesh_instance.mesh.get_surface_count()):
			var source := mesh_instance.get_active_material(surface)
			var material_name := source.resource_name.to_lower() if source != null else ""
			var mesh_name := mesh_instance.name.to_lower()
			var surface_name: String = String(mesh_instance.mesh.surface_get_name(surface)).to_lower()
			# Ara exports do not always preserve a useful material resource name.
			# Inspect the mesh and surface labels as well, otherwise the embedded
			# default hairstyle can remain visible under the selected replacement.
			var hair_identity: String = material_name + " " + mesh_name + " " + surface_name
			if not _is_hair_material(hair_identity):
				continue
			var meta_key := "ara_embedded_hair_material_%d_%d" % [mesh_instance.get_instance_id(), surface]
			if not mesh_instance.has_meta(meta_key):
				mesh_instance.set_meta(meta_key, source)
			var original := mesh_instance.get_meta(meta_key) as Material
			if visible:
				mesh_instance.set_surface_override_material(surface, original)
			else:
				var hidden := original.duplicate() as StandardMaterial3D if original is StandardMaterial3D else StandardMaterial3D.new()
				hidden.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				hidden.albedo_color.a = 0.0
				hidden.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
				mesh_instance.set_surface_override_material(surface, hidden)

func _is_hair_material(material_name: String) -> bool:
	return material_name.contains("hair") or material_name.contains("braid") or material_name.contains("buzz") or material_name.contains("spike")

func _tint_attached_hair(colour: Color) -> void:
	for mesh_instance in hair_instances:
		if not is_instance_valid(mesh_instance) or mesh_instance.mesh == null:
			continue
		for surface in range(mesh_instance.mesh.get_surface_count()):
			var source := mesh_instance.get_active_material(surface)
			var material := source.duplicate() as StandardMaterial3D if source is StandardMaterial3D else StandardMaterial3D.new()
			material.albedo_color = Color(colour.r, colour.g, colour.b, material.albedo_color.a)
			mesh_instance.set_surface_override_material(surface, material)


func get_portrait_texture() -> Texture2D:
	return portrait_renderer.get_texture() if portrait_renderer != null else null


func set_portrait_live(enabled: bool) -> void:
	if portrait_renderer != null:
		portrait_renderer.set_live(enabled)


func set_portrait_expression(expression: String) -> void:
	if portrait_renderer != null:
		portrait_renderer.set_expression(expression)


func refresh_portrait() -> void:
	if portrait_renderer != null and model_root != null and is_instance_valid(model_root):
		portrait_renderer.refresh_source(model_root)


func _clear_camp_fire_props() -> void:
	if _camp_fire_pose_director != null and is_instance_valid(_camp_fire_pose_director):
		_camp_fire_pose_director.call("relax")
		_camp_fire_pose_director.call("teardown")
		_camp_fire_pose_director.queue_free()
	_camp_fire_pose_director = null
	for target in [_camp_fire_left_target, _camp_fire_right_target]:
		if target != null and is_instance_valid(target):
			target.queue_free()
	_camp_fire_left_target = null
	_camp_fire_right_target = null
	if _camp_fire_strike_tween != null and _camp_fire_strike_tween.is_running():
		_camp_fire_strike_tween.kill()
	_camp_fire_strike_tween = null
	for attachment in _camp_fire_prop_attachments:
		if is_instance_valid(attachment):
			attachment.queue_free()
	_camp_fire_prop_attachments.clear()


## Attach a visible camp prop to a real hand bone so it follows the
## character through normal world locomotion rather than floating at the camp.
func attach_camp_carry_prop(prop: Node3D, hand_side: String = "right") -> bool:
	if prop == null or model_root == null or not is_instance_valid(model_root):
		return false
	var skeleton := _find_skeleton(model_root)
	if skeleton == null:
		return false
	var aliases := ["WeaponR", "Hand.R", "hand_r", "mixamorig:RightHand", "RightHand"]
	if hand_side.to_lower() == "left":
		aliases = ["WeaponL", "Hand.L", "hand_l", "mixamorig:LeftHand", "LeftHand"]
	var bone_index := ARM_RIG_BUILDER.find_bone(skeleton, aliases)
	if bone_index < 0:
		push_warning("Ara actor has no compatible %s hand bone for camp props: %s" % [hand_side, loaded_asset_path])
		return false
	var attachment := BoneAttachment3D.new()
	attachment.name = "CampCarry_%s_%d" % [hand_side.capitalize(), _camp_carry_attachments.size()]
	attachment.bone_name = String(skeleton.get_bone_name(bone_index))
	skeleton.add_child(attachment)
	prop.reparent(attachment, true)
	_camp_carry_attachments.append(attachment)
	var target_position := Vector3(0.025, -0.015, 0.075)
	if hand_side.to_lower() == "left":
		target_position = Vector3(-0.025, -0.015, 0.075)
	var tween := create_tween()
	tween.tween_property(prop, "position", target_position, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	return true


## Release carried props into a presentation-owned parent while preserving
## their world transforms. The caller can then animate them onto the hearth.
func release_camp_carry_props(target_parent: Node3D) -> Array[Node3D]:
	var released: Array[Node3D] = []
	if target_parent == null or not is_instance_valid(target_parent):
		return released
	for attachment in _camp_carry_attachments:
		if not is_instance_valid(attachment):
			continue
		for child in attachment.get_children():
			if child is Node3D:
				var prop := child as Node3D
				prop.reparent(target_parent, true)
				released.append(prop)
		attachment.queue_free()
	_camp_carry_attachments.clear()
	return released


func _clear_camp_carry_props() -> void:
	for attachment in _camp_carry_attachments:
		if is_instance_valid(attachment):
			attachment.queue_free()
	_camp_carry_attachments.clear()


func _set_camp_fire_props() -> void:
	if not _camp_fire_prop_attachments.is_empty():
		return
	var skeleton := _find_skeleton(model_root) if model_root != null else null
	if skeleton == null:
		return
	var left_bone := ARM_RIG_BUILDER.find_bone(skeleton, ["WeaponL", "Hand.L", "hand_l", "mixamorig:LeftHand", "LeftHand"])
	var right_bone := ARM_RIG_BUILDER.find_bone(skeleton, ["WeaponR", "Hand.R", "hand_r", "mixamorig:RightHand", "RightHand"])
	if left_bone < 0 or right_bone < 0:
		push_warning("Ara actor has no compatible hand bones for fire-starting props: " + loaded_asset_path)
		return
	var striker_attachment := BoneAttachment3D.new()
	striker_attachment.name = "CampFireSteelAttachment"
	striker_attachment.bone_name = String(skeleton.get_bone_name(left_bone))
	skeleton.add_child(striker_attachment)
	striker_attachment.position = Vector3(0.015, 0.0, 0.055)
	var steel := MeshInstance3D.new()
	steel.name = "FireSteel"
	var steel_mesh := BoxMesh.new()
	steel_mesh.size = Vector3(0.12, 0.025, 0.07)
	steel.mesh = steel_mesh
	var steel_material := StandardMaterial3D.new()
	steel_material.albedo_color = Color("#777d80")
	steel_material.metallic = 0.8
	steel_material.roughness = 0.32
	steel.material_override = steel_material
	striker_attachment.add_child(steel)
	var dagger_attachment := BoneAttachment3D.new()
	dagger_attachment.name = "CampFireDaggerAttachment"
	dagger_attachment.bone_name = String(skeleton.get_bone_name(right_bone))
	skeleton.add_child(dagger_attachment)
	dagger_attachment.position = Vector3(0.0, 0.0, 0.065)
	dagger_attachment.rotation.y = deg_to_rad(-90.0)
	var handle := MeshInstance3D.new()
	handle.name = "DaggerHandle"
	var handle_mesh := BoxMesh.new()
	handle_mesh.size = Vector3(0.035, 0.035, 0.12)
	handle.mesh = handle_mesh
	var leather := StandardMaterial3D.new()
	leather.albedo_color = Color("#59402b")
	handle.material_override = leather
	handle.position = Vector3(0.0, 0.0, -0.055)
	dagger_attachment.add_child(handle)
	var blade := MeshInstance3D.new()
	blade.name = "DaggerBlade"
	var blade_mesh := BoxMesh.new()
	blade_mesh.size = Vector3(0.035, 0.018, 0.20)
	blade.mesh = blade_mesh
	blade.position = Vector3(0.0, 0.0, 0.10)
	blade.material_override = steel_material
	dagger_attachment.add_child(blade)
	_camp_fire_prop_attachments = [striker_attachment, dagger_attachment]
	# Use the shared runtime pose system to bring both hands together in front
	# of the crouched character, then close the fingers around the props.
	_camp_fire_pose_director = POSE_DIRECTOR_SCRIPT.new() as Node
	_camp_fire_pose_director.name = "CampFirePoseDirector"
	add_child(_camp_fire_pose_director)
	var pose_setup: Dictionary = _camp_fire_pose_director.call("setup", skeleton, {"id": "camp_fire_" + str(get_instance_id())})
	if bool(pose_setup.get("ok", false)):
		_camp_fire_left_target = Node3D.new()
		_camp_fire_left_target.name = "CampFireLeftHandTarget"
		_camp_fire_left_target.position = Vector3(-0.08, 0.72, -0.34)
		add_child(_camp_fire_left_target)
		_camp_fire_right_target = Node3D.new()
		_camp_fire_right_target.name = "CampFireRightHandTarget"
		_camp_fire_right_target.position = Vector3(0.08, 0.72, -0.34)
		add_child(_camp_fire_right_target)
		_camp_fire_pose_director.call("reach", &"left", _camp_fire_left_target)
		_camp_fire_pose_director.call("reach", &"right", _camp_fire_right_target)
		_camp_fire_pose_director.call("grip", &"left", 0.9)
		_camp_fire_pose_director.call("grip", &"right", 1.0)
	else:
		push_warning("Camp fire pose setup failed; retaining authored arm pose: " + str(pose_setup.get("errors", [])))
	# The crouch pose supplies body posture; this repeated tap animates the
	# dagger relative to its hand bone for the visible striking motion.
	var base_position := dagger_attachment.position
	_camp_fire_strike_tween = create_tween().set_loops()
	_camp_fire_strike_tween.tween_property(dagger_attachment, "position", base_position + Vector3(0.0, -0.025, -0.025), 0.16)
	_camp_fire_strike_tween.tween_property(dagger_attachment, "position", base_position, 0.18)


## Play the closest shipped Ara clip for a camp job. Looping clips stay active;
## one-shot interactions are replayed after they finish by the camp director.
static func camp_activity_animation_hints(activity: String) -> PackedStringArray:
	match activity:
		"gather_wood":
			return PackedStringArray(["pick_up", "carry_idle"])
		"set_up_tents":
			return PackedStringArray(["pick_up", "use_press"])
		"fetch_water", "care_horse_water":
			return PackedStringArray(["pick_up", "carry_idle"])
		"care_horse_feed", "care_horse_groom", "care_horse_tether":
			return PackedStringArray(["use_press"])
		"start_fire":
			return PackedStringArray(["crouch_idle", "pick_up"])
		"cook":
			return PackedStringArray(["use_press"])
		"serve_meal":
			return PackedStringArray(["pick_up", "use_press"])
		"eat_meal":
			return PackedStringArray(["sit", "use_press", "idle"])
		"repair_gear":
			return PackedStringArray(["use_press"])
		"study_map":
			return PackedStringArray(["use_press"])
		# The current Ara package has no dedicated squat/push-up, talk-gesture
		# or lookout clips. Use its real crouch, Talk and Idle clips instead.
		"train":
			return PackedStringArray(["crouch_idle", "jump"])
		"socialise":
			return PackedStringArray(["talk", "idle"])
		"watch":
			return PackedStringArray(["idle"])
		"sleep":
			return PackedStringArray(["sleep", "lie_down"])
		"wake":
			return PackedStringArray(["stretch", "idle"])
		"dress":
			return PackedStringArray(["use_press", "pick_up"])
		"breakfast":
			return PackedStringArray(["use_press", "sit", "idle"])
		"extinguish_fire":
			return PackedStringArray(["crouch_idle", "pick_up", "use_press"])
		"pack_camp":
			return PackedStringArray(["pick_up", "carry_idle"])
		"depart":
			return PackedStringArray(["idle"])
		_:
			return PackedStringArray(["idle"])

func play_camp_activity(activity: String) -> bool:
	if animation_player == null or not is_instance_valid(animation_player):
		return false
	if activity == "start_fire":
		_set_camp_fire_props()
	else:
		_clear_camp_fire_props()
	var current := String(animation_player.current_animation).to_lower()
	var current_playing := animation_player.is_playing()
	var preferred: Array[String] = []
	for hint in camp_activity_animation_hints(activity):
		preferred.append(String(hint))
	var clip := ""
	if activity == "gather_wood" or activity == "set_up_tents" or activity == "fetch_water" or activity == "pack_camp":
		var pickup := _find_animation_clip(["pick_up"])
		var follow_up := _find_animation_clip(["carry_idle"] if activity != "set_up_tents" else ["use_press"])
		if pickup.is_empty():
			clip = follow_up
		elif current == pickup.to_lower() and current_playing:
			return true
		elif current == follow_up.to_lower() and current_playing:
			return true
		elif current == pickup.to_lower() and not current_playing and not follow_up.is_empty():
			clip = follow_up
		else:
			clip = pickup
	elif activity == "serve_meal":
		var pickup := _find_animation_clip(["pick_up"])
		var serving := _find_animation_clip(["use_press"])
		if pickup.is_empty():
			clip = serving
		elif current == pickup.to_lower() and current_playing:
			return true
		elif current == serving.to_lower() and current_playing:
			return true
		else:
			clip = serving if current == pickup.to_lower() else pickup
	elif activity == "eat_meal":
		var sit := _find_animation_clip(["sit"])
		var eating := _find_animation_clip(["use_press"])
		if sit.is_empty():
			clip = eating
		elif current == sit.to_lower() and current_playing:
			return true
		elif current == eating.to_lower() and current_playing:
			return true
		else:
			clip = eating if current == sit.to_lower() else sit
	elif activity == "start_fire" or activity == "extinguish_fire":
		var crouch := _find_animation_clip(["crouch_idle"])
		if not crouch.is_empty() and current == crouch.to_lower() and current_playing:
			return true
		clip = crouch if not crouch.is_empty() else _find_animation_clip(preferred)
	elif activity == "sleep":
		var lie_down := _find_animation_clip(["lie_down", "lying_down", "lay_down"])
		var sleep := _find_animation_clip(["sleep"])
		if lie_down.is_empty():
			_camp_sleep_transition_pending = false
			push_warning("Ara actor '%s' has no lie-down animation. Available clips: %s" % [loaded_asset_path, ", ".join(animation_player.get_animation_list())])
			return false
		if sleep.is_empty():
			push_warning("Ara actor '%s' has no looping sleep animation. Available clips: %s" % [loaded_asset_path, ", ".join(animation_player.get_animation_list())])
			return false
		if current == sleep.to_lower() and current_playing:
			return true
		if current == lie_down.to_lower() and current_playing:
			return true
		# Lie-down must be a one-shot so animation_finished reliably advances
		# the actor into the looping sleep pose.
		var lie_down_animation := animation_player.get_animation(StringName(lie_down))
		if lie_down_animation != null:
			lie_down_animation.loop_mode = Animation.LOOP_NONE
		_camp_sleep_transition_pending = true
		clip = lie_down
	else:
		clip = _find_animation_clip(preferred)
	if clip.is_empty():
		return false
	if animation_player.current_animation == StringName(clip) and animation_player.is_playing():
		return true
	animation_player.play(clip, 0.18)
	return true


## Align the actor's forward axis with the long axis of the assigned bedroll.
## Ara's model-root forward correction is already applied in configure(), so this
## rotates the world actor, not the imported mesh independently.
func set_camp_sleep_orientation(bedroll_yaw: float) -> void:
	global_rotation.y = bedroll_yaw


func is_camp_sleep_transition_pending() -> bool:
	return _camp_sleep_transition_pending


func set_moving(is_moving: bool) -> bool:
	if animation_player == null or not is_instance_valid(animation_player):
		return false
	var clip := _find_animation_clip(["walk", "locomotion", "run"]) if is_moving else _find_animation_clip(["idle", "stand"])
	if clip.is_empty():
		return false
	if animation_player.current_animation == clip and animation_player.is_playing():
		return true
	animation_player.play(clip, 0.12)
	return true

func play_walk() -> bool:
	return set_moving(true)

func play_idle() -> bool:
	return set_moving(false)


## Start a named Ara interaction clip and return its duration for coordinated staging.
## The caller may hold the final frame for a seated pose or wait before combat.
func start_interaction_animation(preferred_tokens: Array[String], fade: float = 0.12) -> Dictionary:
	if animation_player == null or not is_instance_valid(animation_player):
		return {"ok": false, "reason": "missing_animation_player"}
	var clip := _find_animation_clip(preferred_tokens)
	if clip.is_empty():
		return {"ok": false, "reason": "missing_animation_clip", "available": animation_player.get_animation_list()}
	var animation := animation_player.get_animation(StringName(clip))
	if animation == null:
		return {"ok": false, "reason": "missing_animation_resource", "clip": clip}
	animation_player.play(clip, fade)
	return {"ok": true, "clip": clip, "duration": animation.length}


## Preserve the last frame of the current interaction clip. Useful for Ara's
## sit transition: it reaches the authored seated pose and stays there through dialogue.
func hold_current_animation_at_end(clip_name: String = "") -> bool:
	if animation_player == null or not is_instance_valid(animation_player):
		return false
	var clip := clip_name if not clip_name.is_empty() else String(animation_player.current_animation)
	if clip.is_empty():
		return false
	var animation := animation_player.get_animation(StringName(clip))
	if animation == null:
		return false
	# Re-select the named clip before seeking so this also works if
	# AnimationPlayer has already cleared current_animation on completion.
	animation_player.play(clip)
	animation_player.seek(maxf(0.0, animation.length - 0.001), true)
	animation_player.pause()
	return true

## Measure stature from the rig's authored rest pose and current appearance settings.
## The reference height is the same rig at its neutral stature, so height sliders
## work even when they are implemented as mesh blend shapes rather than bone scaling.
func _sitting_stature_measurements() -> Dictionary:
	var skeleton := _find_skeleton(model_root) if model_root != null else null
	if skeleton == null:
		return {"actual_height_m": 1.8, "reference_height_m": 1.8}
	var head_bone := LEG_RIG_BUILDER.find_bone(skeleton, ["Head"])
	var left_leg := LEG_RIG_BUILDER.leg_bones(skeleton, &"left")
	var right_leg := LEG_RIG_BUILDER.leg_bones(skeleton, &"right")
	if head_bone < 0 or left_leg.is_empty() or right_leg.is_empty():
		return {"actual_height_m": 1.8, "reference_height_m": 1.8}
	var head_y := skeleton.get_bone_global_rest(head_bone).origin.y
	var left_toe_y := skeleton.get_bone_global_rest(int(left_leg["toe"])).origin.y
	var right_toe_y := skeleton.get_bone_global_rest(int(right_leg["toe"])).origin.y
	var rig_height := maxf(0.5, head_y - minf(left_toe_y, right_toe_y))
	var world_scale := skeleton.global_transform.basis.y.length()
	var local_model_scale_y := maxf(0.0001, absf(model_root.scale.y))
	var parent_scale_y := world_scale / local_model_scale_y
	var base_scale: Vector3 = get_meta("ara_base_model_scale", model_root.scale)
	var reference_height := maxf(0.5, rig_height * parent_scale_y * absf(base_scale.y))
	var body_parameters: Dictionary = get_meta("body_parameters", {})
	var applied_parameters: Dictionary = get_meta("body_morph_parameters_applied", {})
	var actual_height: float
	if bool(applied_parameters.get("height", false)):
		var height_value := clampf(float(body_parameters.get("height", 0.5)), 0.0, 1.0)
		actual_height = reference_height * lerpf(0.90, 1.10, height_value)
	else:
		actual_height = rig_height * world_scale
	return {"actual_height_m": maxf(0.5, actual_height), "reference_height_m": reference_height}


func get_character_height_m() -> float:
	return float(_sitting_stature_measurements().get("actual_height_m", 1.8))


func get_reference_character_height_m() -> float:
	return float(_sitting_stature_measurements().get("reference_height_m", 1.8))



## Clamp the requested forward foot clearance to the shared reachable envelope
## of both legs. The parameter remains in world metres, including scaled rigs.
func _sitting_reachable_forward_offset(
	skeleton: Skeleton3D,
	floor_world_y: float,
	requested_offset_m: float,
	ankle_height_m: float,
	facing_world: Vector3
) -> float:
	var offset := maxf(0.0, requested_offset_m)
	var world_to_model := skeleton.global_transform.affine_inverse()
	var direction_model: Vector3 = world_to_model.basis * facing_world
	var a := direction_model.length_squared()
	if a <= 1e-10:
		return 0.0
	for side in [&"left", &"right"]:
		var rig: RefCounted = LEG_RIG_BUILDER.from_skeleton(skeleton, side)
		var bones: Dictionary = LEG_RIG_BUILDER.leg_bones(skeleton, side)
		if rig == null or bones.is_empty():
			return 0.0
		var ankle_model: Vector3 = skeleton.get_bone_global_pose(int(bones["foot"])).origin
		var ankle_world: Vector3 = skeleton.global_transform * ankle_model
		var base_target_world := Vector3(ankle_world.x, floor_world_y + ankle_height_m, ankle_world.z)
		var delta_model: Vector3 = world_to_model * base_target_world - rig.hip
		var max_reach: float = maxf(0.0, rig.upper_len + rig.lower_len - 0.002)
		var b := 2.0 * delta_model.dot(direction_model)
		var c := delta_model.length_squared() - max_reach * max_reach
		var discriminant := b * b - 4.0 * a * c
		if discriminant < 0.0:
			return 0.0
		var furthest_reachable_offset := (-b + sqrt(discriminant)) / (2.0 * a)
		offset = minf(offset, maxf(0.0, furthest_reachable_offset))
	return offset


## Keep the feet clear of the floor while the seated animation is held.
## The shared leg IK layer adjusts the actual leg chain; it does not translate
## the whole character or alter bone lengths.
func apply_sitting_foot_clearance(floor_world_y: float, forward_offset_m: float, ankle_height_m: float = 0.075) -> Dictionary:
	clear_sitting_surface_pose()
	var skeleton := _find_skeleton(model_root) if model_root != null else null
	if skeleton == null or not skeleton.is_inside_tree():
		return {"ok": false, "reason": "missing_live_skeleton"}
	var director := POSE_DIRECTOR_SCRIPT.new() as Node
	director.name = "SittingSurfacePoseDirector"
	add_child(director)
	var setup: Dictionary = director.call("setup", skeleton, {"id": "sitting_" + character_id})
	if not bool(setup.get("legs", false)):
		director.call("teardown")
		director.queue_free()
		return {"ok": false, "reason": "character_has_no_usable_leg_ik"}
	var facing := (model_root.global_transform.basis * Vector3(0.0, 0.0, 1.0)).normalized()
	# Stature-based clearance is a preference, not permission to overextend a
	# leg. Reduce the forward reach to the largest value both actual leg chains
	# can solve, retaining a small margin for floating-point and rig variation.
	var effective_forward_offset := _sitting_reachable_forward_offset(
		skeleton, floor_world_y, forward_offset_m, ankle_height_m, facing
	)
	var applied := 0
	for side in [&"left", &"right"]:
		var bones: Dictionary = LEG_RIG_BUILDER.leg_bones(skeleton, side)
		if bones.is_empty():
			continue
		var ankle_model: Vector3 = skeleton.get_bone_global_pose(int(bones["foot"])).origin
		var toe_model: Vector3 = skeleton.get_bone_global_pose(int(bones["toe"])).origin
		var ankle_world := skeleton.global_transform * ankle_model
		var toe_forward := (skeleton.global_transform.basis * (toe_model - ankle_model)).normalized()
		var target := Vector3(ankle_world.x, floor_world_y + ankle_height_m, ankle_world.z) + facing * effective_forward_offset
		var result: Dictionary = director.call("step_foot", side, target, 0.0, toe_forward)
		if bool(result.get("ok", false)):
			applied += 1
	if applied != 2:
		director.call("teardown")
		director.queue_free()
		return {"ok": false, "reason": "could_not_place_both_feet", "feet_applied": applied}
	# Let the SkeletonModifier3D evaluate the two targets, then reject an
	# unreachable pose rather than claiming that the feet were corrected.
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree() or not is_instance_valid(director):
		return {"ok": false, "reason": "character_left_scene_during_sitting_alignment"}
	var director_status: Dictionary = director.call("status")
	var foot_results: Dictionary = director_status.get("feet", {})
	for side in [&"left", &"right"]:
		var solved: Dictionary = foot_results.get(String(side), {})
		if not bool(solved.get("valid", false)):
			director.call("teardown")
			director.queue_free()
			return {"ok": false, "reason": "foot_target_unreachable", "side": String(side), "detail": solved}
	_sitting_pose_director = director
	return {"ok": true, "feet_applied": applied, "forward_offset_m": maxf(0.0, forward_offset_m)}


## Release sitting IK before the stand animation or any other locomotion pose.
func clear_sitting_surface_pose() -> void:
	if _sitting_pose_director == null or not is_instance_valid(_sitting_pose_director):
		_sitting_pose_director = null
		return
	_sitting_pose_director.call("relax")
	_sitting_pose_director.call("teardown")
	_sitting_pose_director.queue_free()
	_sitting_pose_director = null


func _find_animation_clip(preferred_tokens: Array) -> String:
	if animation_player == null:
		return ""
	var available := animation_player.get_animation_list()
	for token_value in preferred_tokens:
		var token := _normalise_animation_token(String(token_value))
		if token.is_empty():
			continue
		for animation_name in available:
			if _normalise_animation_token(String(animation_name)) == token:
				return String(animation_name)
		# `stand` is a valid exact clip name, but must not fuzzy-match a
		# `Standing Idle` loop when a stand-up transition is requested.
		if token == "stand":
			continue
		for animation_name in available:
			if _normalise_animation_token(String(animation_name)).contains(token):
				return String(animation_name)
	return ""


## Ara exports may use CamelCase or spaced clip labels while gameplay uses
## snake_case semantic hints. Compare names independently of separators.
func _normalise_animation_token(value: String) -> String:
	var normalized := value.to_lower()
	for separator in ["_", "-", " ", ".", ":"]:
		normalized = normalized.replace(separator, "")
	return normalized

func _play_idle_if_available() -> void:
	if animation_player == null or not is_instance_valid(animation_player):
		push_warning("Ara character has no AnimationPlayer; it will remain in its exported rest pose.")
		return
	if not play_idle():
		push_warning("Ara character has no idle animation. Available clips: %s" % [", ".join(animation_player.get_animation_list())])
func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null

func _collect_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		output.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, output)

func tint_materials(name_fragment: String, colour: Color) -> int:
	if model_root == null:
		return 0
	var changed := 0
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model_root, meshes)
	for mesh_instance in meshes:
		if mesh_instance.mesh == null:
			continue
		for surface in range(mesh_instance.mesh.get_surface_count()):
			var source := mesh_instance.get_active_material(surface)
			var material_name := source.resource_name.to_lower() if source != null else ""
			if not material_name.contains(name_fragment.to_lower()) and not mesh_instance.name.to_lower().contains(name_fragment.to_lower()):
				continue
			var original_key := "ara_original_tint_material_%d" % surface
			if not mesh_instance.has_meta(original_key):
				mesh_instance.set_meta(original_key, source)
			var original := mesh_instance.get_meta(original_key) as Material
			var material := original.duplicate() as StandardMaterial3D if original is StandardMaterial3D else StandardMaterial3D.new()
			material.albedo_color = Color(colour.r, colour.g, colour.b, material.albedo_color.a)
			mesh_instance.set_surface_override_material(surface, material)
			changed += 1
	return changed


func _on_body_parameters_tree_entered() -> void:
	call_deferred("_apply_pending_body_parameters")


func _apply_pending_body_parameters() -> void:
	if not has_meta("ara_pending_body_parameters"):
		return
	var pending: Dictionary = get_meta("ara_pending_body_parameters")
	remove_meta("ara_pending_body_parameters")
	apply_body_parameters(pending)


func apply_body_parameters(profile: Dictionary) -> void:
	# Body morphs alter the fitting surface; cached extraction and BVH data
	# must never survive a body-shape change.
	if has_meta("ara_runtime_garment_fitting_cache"):
		remove_meta("ara_runtime_garment_fitting_cache")
	if model_root == null:
		return
	if not is_inside_tree():
		# The factory applies profiles before parenting the actor. Defer blend
		# shape writes until the MeshInstance3D nodes have entered the scene tree.
		set_meta("ara_pending_body_parameters", profile.duplicate(true))
		if not tree_entered.is_connected(_on_body_parameters_tree_entered):
			tree_entered.connect(_on_body_parameters_tree_entered, CONNECT_ONE_SHOT)
		return
	var aliases := {
		"muscle": ["muscle", "muscularity", "musclemass", "bodymuscle"],
		"weight": ["weight", "bodyweight", "fat", "bodyfat", "adiposity"],
		"height": ["height", "bodyheight", "stature"],
		"proportions": ["proportion", "proportions", "bodyproportion"],
		"breasts": ["breast", "breasts", "breastsize", "bust", "bustsize", "chestsize"],
		"legs": ["legs", "legsize", "thigh", "thighsize", "calf", "calfsize"]
	}
	var values := {
		"muscle": clampf(float(profile.get("muscle", 0.5)), 0.0, 1.0),
		"weight": clampf(float(profile.get("weight", 0.5)), 0.0, 1.0),
		"height": clampf(float(profile.get("height", 0.5)), 0.0, 1.0),
		"proportions": clampf(float(profile.get("proportions", 0.5)), 0.0, 1.0),
		"breasts": clampf(float(profile.get("breasts", 0.5)), 0.0, 1.0),
		"legs": clampf(float(profile.get("legs", 0.5)), 0.0, 1.0)
	}
	var applied := 0
	var applied_parameters: Dictionary = {}
	var height_morph_applied := false
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model_root, meshes)
	for mesh_instance in meshes:
		if mesh_instance.mesh == null or not (mesh_instance.mesh is ArrayMesh):
			continue
		for shape_index in range(mesh_instance.mesh.get_blend_shape_count()):
			var shape_name: String = String(mesh_instance.mesh.get_blend_shape_name(shape_index)).to_lower().replace("_", "").replace("-", "").replace(" ", "")
			for parameter in aliases.keys():
				for alias in aliases[parameter]:
					if shape_name == alias or shape_name.ends_with(alias):
						# Body shape keys are authored around the neutral
						# midpoint (0.5); Godot's relative blend-shape values
						# therefore run from -0.5 to +0.5.
						var shape_value: float = float(values[parameter]) - 0.5 if shape_name.begins_with("body") else float(values[parameter])
						mesh_instance.set_blend_shape_value(shape_index, shape_value)
						applied += 1
						applied_parameters[parameter] = true
						if parameter == "height":
							height_morph_applied = true
						break
	# Some Ara exports do not expose a stature blend shape. Preserve the
	# requested height variation with a modest vertical scale in that case.
	var base_scale: Vector3 = get_meta("ara_base_model_scale", model_root.scale)
	if not has_meta("ara_base_model_scale"):
		set_meta("ara_base_model_scale", model_root.scale)
		base_scale = model_root.scale
	model_root.scale = base_scale if height_morph_applied else Vector3(
		base_scale.x,
		base_scale.y * lerpf(0.90, 1.10, values["height"]),
		base_scale.z
	)
	set_meta("body_parameters", values)
	set_meta("body_morph_targets_applied", applied)
	set_meta("body_morph_parameters_applied", applied_parameters)


func apply_character_details(details: Dictionary) -> void:
	_apply_appearance_details(details)


func _apply_appearance_details(profile: Dictionary) -> void:
	if appearance_details != null and is_instance_valid(appearance_details):
		appearance_details.free()
	appearance_details = null
	var detail_profile: Dictionary = profile.get("character_details", profile)
	var piercings: Array = detail_profile.get("piercings", [])
	var tattoos: Array = detail_profile.get("tattoos", [])
	if model_root == null or (piercings.is_empty() and tattoos.is_empty()):
		return
	appearance_details = ARA_CHARACTER_DETAILS.new() as AraCharacterDetails
	appearance_details.name = "CharacterAppearanceDetails"
	add_child(appearance_details)
	appearance_details.configure(model_root, {
		"piercings": piercings,
		"tattoos": tattoos,
		"shaft_embed_percent": float(detail_profile.get("shaft_embed_percent", 80.0)),
		"tattoo_ink": str(detail_profile.get("tattoo_ink", "#28252d"))
	})

func apply_npc_parameters(params: Dictionary) -> void:
	if model_root == null:
		return
	var gender := int(params.get("gender", 0))
	# Blend the Ara complexion sliders instead of collapsing them into three
	# hard thresholds. An explicit skinTint can refine an individual character.
	var african := maxf(0.0, float(params.get("african", 0.0)))
	var asian := maxf(0.0, float(params.get("asian", 0.0)))
	var caucasian := maxf(0.0, float(params.get("caucasian", 0.0)))
	var complexion_total := african + asian + caucasian
	if complexion_total <= 0.001:
		complexion_total = 1.0
		caucasian = 1.0
	var skin := (
		Color("#70452f") * african
		+ Color("#b58a68") * asian
		+ Color("#d6a47e") * caucasian
	) / complexion_total
	if params.has("skinTint"):
		skin = Color.from_string(str(params.get("skinTint")), skin)
	var eye_id := str(params.get("eyes", "brown")).to_lower()
	var eye_map := {
		"brown": "Brown", "brownlight": "Light brown", "darkbrown": "Dark brown",
		"green": "Green", "blue": "Blue", "grey": "Grey",
		"bluegreen": "Blue green", "hazel": "Hazel", "iceblue": "Ice blue"
	}
	var hair_tint := Color.from_string(str(params.get("hairTint", params.get("hairColor", "#49372a"))), Color("#49372a"))
	var profile := {
		"skin_colour": skin.to_html(false),
		"eye_colour": eye_map.get(eye_id, "Brown"),
		"hair_colour": "Dark brown",
		"height": float(params.get("height", 0.5)),
		"muscle": float(params.get("muscle", 0.5)),
		"weight": float(params.get("weight", 0.5)),
		"proportions": float(params.get("proportions", 0.5)),
		"breasts": float(params.get("breasts", 0.5)),
		"legs": float(params.get("legs", 0.5)),
		"body_variant": "male" if gender == 1 else "female",
		"gender_presentation": "Masculine" if gender == 1 else "Feminine",
		"pronouns": "they/them"
	}
	apply_player_profile(profile)
	var hair_surfaces_tinted := tint_materials("hair", hair_tint)
	current_hair_colour = hair_tint
	print("[Ara appearance] NPC hair tint=%s base_surfaces=%d style=%s" % [
		hair_tint.to_html(false), hair_surfaces_tinted, str(params.get("hair", "short02"))
	])
	_apply_appearance_details(params)
	refresh_portrait()



func _on_camp_animation_finished(animation_name: StringName) -> void:
	if not _camp_sleep_transition_pending or animation_player == null:
		return
	var lie_down := _find_animation_clip(["lie_down", "lying_down", "lay_down"])
	if String(animation_name).to_lower() != lie_down.to_lower():
		return
	_camp_sleep_transition_pending = false
	var sleep_clip := _find_animation_clip(["sleep"])
	if sleep_clip.is_empty():
		return
	var sleep_animation := animation_player.get_animation(StringName(sleep_clip))
	if sleep_animation != null:
		sleep_animation.loop_mode = Animation.LOOP_LINEAR
	animation_player.play(sleep_clip, 0.2)
