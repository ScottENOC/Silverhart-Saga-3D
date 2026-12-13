extends SceneTree
## Applies the accepted Wren runtime nipple barbell to the other authored companions.
## Source GLBs are copied unchanged into an isolated preview project; outputs are separate candidates.

const COMPANIONS := {
	"Reyna": "res://companions/reyna.glb",
	"Mirabel": "res://companions/mirabel.glb",
	"Aldric": "res://companions/aldric.glb",
	"Dagna": "res://companions/dagna.glb"
}
const DETAILS := preload("res://scripts/presentation/ara_character_details.gd")
const OUTPUT_DIR := "res://results"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	var report := {"method": "AraCharacterDetails + AccessoryAttachment; same left nipple barbell as Wren; diagnostic best effort enabled", "companions": {}}
	for companion_name in COMPANIONS:
		var source_path: String = COMPANIONS[companion_name]
		var packed := load(source_path) as PackedScene
		if packed == null:
			report.companions[companion_name] = {"status": "LOAD_FAILED", "source": source_path}
			continue
		var character := packed.instantiate() as Node3D
		if character == null:
			report.companions[companion_name] = {"status": "INSTANTIATE_FAILED", "source": source_path}
			continue
		character.name = companion_name
		root.add_child(character)
		var details := DETAILS.new() as Node3D
		details.name = "AppearanceDetails"
		character.add_child(details)
		details.configure(character, {
			"piercings": ["nipple_left"],
			"tattoos": [],
			"diagnostic_best_effort_piercing_fit": true
		})
		await process_frame
		var assembly := character.find_child("Accessory_nipple_piercing_left", true, false) as Node3D
		if assembly == null:
			report.companions[companion_name] = {
				"status": "NO_PIERcing_ASSEMBLY",
				"source": source_path,
				"socket_found": character.find_child("SOCKET_Nipple_L", true, false) != null
			}
			character.queue_free()
			await process_frame
			continue
		var shaft := assembly.find_child("BarbellShaft", true, false)
		var bead_count := 0
		for child in assembly.get_children():
			if child is MeshInstance3D and child.name == "BarbellEnd":
				bead_count += 1
		var fit := {
			"status": str(assembly.get_meta("shaft_fit_status", "UNKNOWN")),
			"mode": str(assembly.get_meta("piercing_fit_mode", "")),
			"buried_fraction": float(assembly.get_meta("shaft_buried_fraction", 0.0)),
			"embed_depth_m": float(assembly.get_meta("shaft_embed_depth", 0.0)),
			"shaft_radius_m": float(assembly.get_meta("shaft_radius", 0.0)),
			"measurement": str(assembly.get_meta("shaft_embed_measurement", "")),
			"diagnostic": assembly.get_meta("shaft_fit_diagnostic", {}),
			"bead_clearance_balance": assembly.get_meta("bead_clearance_balance", {}),
			"landmark_method": str(assembly.get_meta("piercing_landmark_method", "")),
			"shaft_present": shaft != null,
			"end_bead_count": bead_count
		}
		var out_path := OUTPUT_DIR.path_join(companion_name.to_lower() + "_with_piercing.glb")
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_scene(character, state)
		if err == OK:
			err = doc.write_to_filesystem(state, ProjectSettings.globalize_path(out_path))
		fit["export_status"] = "EXPORTED" if err == OK and FileAccess.file_exists(out_path) else "EXPORT_FAILED_%d" % err
		fit["export_file"] = out_path
		fit["status"] = "EXPORTED_DIAGNOSTIC" if fit["export_status"] == "EXPORTED" else fit["export_status"]
		report.companions[companion_name] = fit
		character.queue_free()
		await process_frame
	var file := FileAccess.open(OUTPUT_DIR.path_join("companion-piercing-report.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "\t") + "\n")
		file.close()
	print("COMPANION_PIERCING_REVIEW " + JSON.stringify(report))
	quit(0)
