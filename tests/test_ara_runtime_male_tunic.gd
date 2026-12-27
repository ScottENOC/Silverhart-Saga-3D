extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const MALE_BODY_PATHS: Array[String] = [
	"res://art/characters/ara_runtime/ara_player_male_body.glb",
	"res://art/characters/hollowmere/brother_alden.glb",
	"res://art/characters/hollowmere/ser_aldric_thorne.glb",
	"res://art/characters/hollowmere/warlord_grukk_ironhide.glb"
]


func _initialize() -> void:
	call_deferred("_run")


func _require(condition: bool, message: String) -> bool:
	if condition:
		return true
	push_error(message)
	quit(1)
	return false


func _run() -> void:
	var actors: Array[AraCharacterActor] = []
	var collision_failures: Array[String] = []
	# Continue through every authored body after a fit failure so one run captures
	# whether the defect is shared or specific to a particular proportion set.
	for index in range(MALE_BODY_PATHS.size()):
		var body_path := MALE_BODY_PATHS[index]
		if not _require(ResourceLoader.exists(body_path), "Missing male body fixture: %s" % body_path):
			return
		var actor := ACTOR_SCRIPT.new() as AraCharacterActor
		root.add_child(actor)
		actor.character_id = "male_tunic_regression_%d" % index
		if not _require(actor.configure(body_path), "Could not configure male body: %s" % body_path):
			return
		actor.body_variant = "male"
		var started_usec := Time.get_ticks_usec()
		print("MALE_TUNIC_START body=%s" % body_path)
		# Isolate the shared torso fitter: authored NPC fixtures request only a
		# generated tunic; the generic player also exercises trousers beneath it.
		var equipment := {"shirt": {"id": "tunic", "garment_visual": "tunic"}}
		var expected_garments: Array[String] = ["tunic"]
		if index == 0:
			# The generic player also proves the ordinary lower-body -> tunic
			# fitting order; authored NPC bodies isolate the shared tunic fitter.
			equipment["pants"] = {"id": "trousers", "garment_visual": "trousers"}
			expected_garments.append("trousers")
		actor.apply_equipment_visuals(equipment)
		await process_frame
		var attachments: Dictionary = actor.get("garment_attachments")
		for garment_id in expected_garments:
			if not _require(attachments.has(garment_id) and not attachments[garment_id].is_empty(), "Male body %d did not generate its equipped %s." % [index, garment_id]):
				return
			for mesh in attachments[garment_id]:
				if not _require(is_instance_valid(mesh) and mesh.visible and mesh.skin != null and not mesh.skeleton.is_empty(), "Male body %d %s is not visibly skinned to its live skeleton." % [index, garment_id]):
					return
		print("MALE_TUNIC_OK body=%s elapsed_ms=%.1f" % [body_path, float(Time.get_ticks_usec() - started_usec) / 1000.0])
		var collision_diagnostics: Dictionary = actor.get_meta("ara_runtime_garment_diagnostics", {})
		var collision_corrections: Array = collision_diagnostics.get("collision_correction", [])
		var tunic_corrections := 0
		for correction in collision_corrections:
			if String(correction.get("garment_id", "")) == "tunic":
				tunic_corrections += 1
				if int(correction.get("unresolved_penetrations", 0)) > 0:
					collision_failures.append("Male body %d (%s) tunic: %d unresolved vertices; max correction %.4f dm; samples=%s" % [index, body_path, int(correction.get("unresolved_penetrations", 0)), float(correction.get("maximum_required_correction_dm", 0.0)), JSON.stringify(correction.get("unresolved_samples", []))])
		if not _require(tunic_corrections > 0, "Male body %d did not report tunic collision diagnostics." % index):
			return
		actors.append(actor)
	for actor in actors:
		actor.queue_free()
	await process_frame
	if not collision_failures.is_empty():
		for failure in collision_failures:
			push_error(failure)
		push_error("ARA_RUNTIME_MALE_TUNIC_TEST: FAIL bodies=%d collision_failures=%d" % [MALE_BODY_PATHS.size(), collision_failures.size()])
		quit(1)
		return
	print("ARA_RUNTIME_MALE_TUNIC_TEST: PASS bodies=%d" % MALE_BODY_PATHS.size())
	quit(0)
