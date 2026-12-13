class_name AraRuntimeMaleSupport
extends RefCounted
## How adult male anatomy sits under fitted underwear.
## Only models built by add_male_anatomy.py carry these blend shapes; other models are untouched.

const META := "ara_male_support"
const ERECT_SHAPE := &"Anatomy_Erect"
const SUPPORT_SHAPE := &"Anatomy_Supported"


static func support_for(worn: bool, fabric_tension: float) -> float:
	return lerpf(0.6, 1.0, clampf(fabric_tension, 0.0, 1.0)) if worn else 0.0


## Call before garments are fitted: the surface extractor reads live blend shapes.
static func apply(model_root: Node, support: float) -> float:
	if model_root == null:
		return -1.0
	var found := false
	for node in model_root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		var erect := mesh_instance.find_blend_shape_by_name(ERECT_SHAPE)
		var supported := mesh_instance.find_blend_shape_by_name(SUPPORT_SHAPE)
		if erect < 0 or supported < 0:
			continue
		found = true
		if support > 0.0:
			mesh_instance.set_blend_shape_value(erect, 0.0)
		mesh_instance.set_blend_shape_value(supported, support)
	var state := support if found else -1.0
	model_root.set_meta(META, state)
	return state
