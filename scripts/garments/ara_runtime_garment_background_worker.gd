class_name AraRuntimeGarmentBackgroundWorker
extends RefCounted
## Data-only half of runtime garment fitting.
## Called on a WorkerThreadPool/Thread worker: no Nodes, SceneTree, Mesh or
## Resource instances may be accessed here. The caller creates the body surface
## and live Skin binding on the main thread, then attaches returned mesh data.

func prepare(
	body: AraRuntimeBody,
	body_variant: String,
	garment_id: String,
	appearance: Dictionary,
	skin_source: Dictionary,
	spatial_cache: Dictionary = {}
) -> Dictionary:
	var total_started := Time.get_ticks_usec()
	var geometry_started := total_started
	var raw_parts: Array[Dictionary] = []
	var built := AraRuntimeGarmentGenerator.build_garment_parts(
		body, body_variant, garment_id, appearance, raw_parts
	)
	var geometry_ms := float(Time.get_ticks_usec() - geometry_started) / 1000.0
	if not built.get("ok", false) or raw_parts.is_empty():
		return {
			"ok": false,
			"error": String(built.get("error", "Background garment geometry produced no parts.")),
			"timings_ms": {"geometry_build": geometry_ms, "total": float(Time.get_ticks_usec() - total_started) / 1000.0}
		}

	var skin_started := Time.get_ticks_usec()
	var transferred := AraRuntimeSkinning.transfer_runtime_skin_weights(raw_parts, skin_source, spatial_cache)
	var skin_ms := float(Time.get_ticks_usec() - skin_started) / 1000.0
	if not transferred.get("ok", false):
		return {
			"ok": false,
			"error": String(transferred.get("error", "Background skin transfer failed.")),
			"timings_ms": {"geometry_build": geometry_ms, "skin_transfer": skin_ms, "total": float(Time.get_ticks_usec() - total_started) / 1000.0}
		}

	var assembly_started := Time.get_ticks_usec()
	var final_parts: Array[Dictionary] = []
	for raw_value in raw_parts:
		var raw_part: Dictionary = raw_value
		var mesh: Dictionary = raw_part.get("mesh", {}).duplicate(true)
		mesh["skin"] = {
			"j": mesh.get("joints", PackedInt32Array()),
			"w": mesh.get("weights", PackedFloat32Array())
		}
		raw_part["mesh"] = mesh
		var converted := AraRuntimeMeshAssembler.build_part(raw_part)
		if not converted.get("ok", false):
			return {
				"ok": false,
				"error": String(converted.get("error", "Background mesh assembly failed.")),
				"timings_ms": {"geometry_build": geometry_ms, "skin_transfer": skin_ms, "mesh_assembly": float(Time.get_ticks_usec() - assembly_started) / 1000.0, "total": float(Time.get_ticks_usec() - total_started) / 1000.0}
			}
		var final_part: Dictionary = converted.duplicate(true)
		final_part["region"] = String(raw_part.get("region", "body"))
		final_part["sourceGarment"] = garment_id
		final_parts.append(final_part)

	var assembly_ms := float(Time.get_ticks_usec() - assembly_started) / 1000.0
	return {
		"ok": not final_parts.is_empty(),
		"parts": final_parts,
		"spatial_cache": spatial_cache,
		"skin_transfer": transferred,
		"timings_ms": {
			"geometry_build": geometry_ms,
			"skin_transfer": skin_ms,
			"mesh_assembly": assembly_ms,
			"total": float(Time.get_ticks_usec() - total_started) / 1000.0
		}
	}


## Prepare the wearer's reusable BVH without generating a garment.
func prepare_spatial_cache(skin_source: Dictionary, spatial_cache: Dictionary = {}) -> Dictionary:
	return AraRuntimeSkinning.prepare_spatial_cache(skin_source, spatial_cache)
