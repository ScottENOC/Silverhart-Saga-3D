class_name CampLifecycleController
extends Node

const COMPANION_RELATIONSHIP_MOMENTS = preload("res://scripts/simulation/companion_relationship_moment_service.gd")

var simulation: WorldSimulation
var camp_presentation: CampWorldPresentation
var camp_activity_director: CampPartyActivityDirector
var sleep_button: Button
var status_label: Label
var return_rowan: Callable
var encounter_active: Callable
var sleep_duration_menu: PopupMenu
var morning_report_dialog: AcceptDialog

func configure(
	world_simulation: WorldSimulation,
	presentation: CampWorldPresentation,
	activity_director: CampPartyActivityDirector,
	button: Button,
	label: Label,
	rowan_return_callback: Callable,
	encounter_active_callback: Callable
) -> void:
	simulation = world_simulation
	camp_presentation = presentation
	camp_activity_director = activity_director
	camp_activity_director.camp_presentation = presentation
	sleep_button = button
	status_label = label
	return_rowan = rowan_return_callback
	encounter_active = encounter_active_callback
	sleep_duration_menu = PopupMenu.new()
	sleep_duration_menu.name = "CampSleepDurationMenu"
	for hours in [1, 2, 4, 6, 8, 10, 12, 16]:
		sleep_duration_menu.add_item("%d hour%s" % [hours, "" if hours == 1 else "s"], hours)
	sleep_duration_menu.id_pressed.connect(_on_sleep_duration_selected)
	add_child(sleep_duration_menu)
	morning_report_dialog = AcceptDialog.new()
	morning_report_dialog.name = "CampMorningReport"
	morning_report_dialog.title = "Morning report"
	morning_report_dialog.dialog_text = ""
	add_child(morning_report_dialog)
	if simulation != null and not simulation.camp_simulation.camp_started.is_connected(_on_camp_started):
		simulation.camp_simulation.camp_started.connect(_on_camp_started)


func restore_saved_camp() -> void:
	if simulation == null or simulation.camp_simulation.phase not in ["evening", "night", "interrupted", "morning", "resolved"]:
		return
	camp_presentation.present_camp(simulation.camp_simulation.site, simulation.camp_simulation.sleeping_arrangements, simulation.camp_simulation.environment)
	simulation.set_campfire_hex_blocked(true)
	if simulation.camp_simulation.phase == "evening":
		camp_activity_director.begin_camp(simulation.camp_simulation.site)
	sync_sleep_button_state()


func sync_sleep_button_state() -> void:
	if sleep_button == null or simulation == null:
		return
	var phase := simulation.camp_simulation.phase
	sleep_button.visible = phase in ["evening", "night", "interrupted", "morning", "resolved"]
	sleep_button.disabled = phase == "morning"
	match phase:
		"evening":
			sleep_button.text = "Choose sleep duration…"
		"night":
			sleep_button.text = "Pack camp"
		"interrupted":
			sleep_button.text = "Continue sleeping"
		"morning":
			sleep_button.text = "Wake-up routine…"
		"resolved":
			sleep_button.text = "Pack camp"
		"inactive":
			sleep_button.text = ""


func camp_established() -> void:
	sync_sleep_button_state()


func sleep_or_pack() -> void:
	if simulation == null or simulation.is_in_combat:
		return
	if simulation.camp_simulation.phase == "evening":
		if sleep_duration_menu == null or sleep_button == null:
			return
		sleep_duration_menu.position = Vector2i(
			int(sleep_button.global_position.x),
			int(sleep_button.global_position.y + sleep_button.size.y)
		)
		sleep_duration_menu.popup()
	elif simulation.camp_simulation.phase == "interrupted":
		await _continue_interrupted_sleep()
	elif simulation.camp_simulation.phase == "resolved":
		camp_activity_director.set_party_equipment_stowed(false)
		camp_activity_director.stop()
		simulation.set_campfire_hex_blocked(false)
		camp_presentation.clear_camp()
		status_label.text = "Camp packed. Ready to continue travelling."
		simulation.camp_simulation.phase = "inactive"
	sync_sleep_button_state()


func _on_sleep_duration_selected(hours: int) -> void:
	await _sleep_for_hours(float(hours))


func _sleep_for_hours(hours: float) -> void:
	if simulation == null or simulation.is_in_combat or simulation.camp_simulation.phase != "evening":
		return
	# Do not let choosing a sleep duration bypass the companion's tent-
	# erection chore. The director reveals the tent when that chore completes.
	var tent_ready := await camp_activity_director.wait_for_tent_setup()
	if not tent_ready:
		status_label.text = "The tent is not ready yet. Finish setting up camp before resting."
		sync_sleep_button_state()
		return
	await camp_activity_director.move_party_to_sleeping_positions()
	# Do not skip the world clock until the actual Ara lie-down transition has
	# finished and each actor has entered its looping sleep pose.
	await camp_activity_director.wait_for_sleep_transitions()
	var result := simulation.skip_camp_rest(clampf(hours, 1.0, 16.0))
	if not bool(result.get("ok", false)):
		status_label.text = "Could not begin resting: %s" % String(result.get("reason", "unknown"))
		sync_sleep_button_state()
		return
	var summary: Dictionary = result.get("summary", {})
	if not bool(summary.get("sleep_interrupted", false)):
		await return_rowan.call()
	camp_presentation.present_camp(simulation.camp_simulation.site, simulation.camp_simulation.sleeping_arrangements, simulation.camp_simulation.environment)
	if encounter_active.is_valid() and bool(encounter_active.call()):
		camp_activity_director.play_party_activity("wake")
		status_label.text = "Camp ambush! The party has been roused to defend the camp."
		sync_sleep_button_state()
		return
	camp_activity_director.play_party_activity("wake")
	camp_activity_director.begin_camp(simulation.camp_simulation.site)
	status_label.text = "Rest complete: %.1f hours. Camp comfort: %d/100 · estimated ambush risk: %d%%." % [
		float(summary.get("hours", hours)),
		roundi(float(summary.get("average_comfort", 0.0))),
		roundi(float(summary.get("ambush_chance", 0.0)) * 100.0)
	]
	_show_morning_report(summary)
	sync_sleep_button_state()


func _continue_interrupted_sleep() -> void:
	await camp_activity_director.move_party_to_sleeping_positions()
	await get_tree().create_timer(0.75).timeout
	var resumed := simulation.continue_camp_sleep()
	if not bool(resumed.get("ok", false)):
		status_label.text = "Could not resume rest: %s" % String(resumed.get("reason", "unknown"))
		sync_sleep_button_state()
		return
	var resumed_summary: Dictionary = resumed.get("summary", {})
	await return_rowan.call()
	camp_presentation.present_camp(simulation.camp_simulation.site, simulation.camp_simulation.sleeping_arrangements, simulation.camp_simulation.environment)
	camp_activity_director.play_party_activity("wake")
	camp_activity_director.begin_camp(simulation.camp_simulation.site)
	status_label.text = "Rest resumed: another %.1f hours completed." % float(resumed_summary.get("hours", 0.0))
	if not bool(resumed_summary.get("sleep_interrupted", false)):
		_show_morning_report(resumed_summary)
	sync_sleep_button_state()


func continue_sleep_after_ambush() -> void:
	if simulation == null or simulation.is_in_combat:
		return
	await _continue_interrupted_sleep()


func pack_after_ambush() -> void:
	if simulation == null:
		return
	simulation.finish_interrupted_camp_night()
	await return_rowan.call()
	camp_activity_director.play_party_activity("wake")
	camp_activity_director.begin_camp(simulation.camp_simulation.site)
	status_label.text = "The party stays awake through the remaining planned rest period. Pack camp when ready."
	sync_sleep_button_state()


func _show_morning_report(summary: Dictionary) -> void:
	if morning_report_dialog == null or not is_instance_valid(morning_report_dialog):
		return
	morning_report_dialog.dialog_text = format_morning_report(summary, simulation.camp_simulation.companion_profiles)
	morning_report_dialog.popup_centered(Vector2i(620, 560))


static func format_morning_report(summary: Dictionary, profiles: Dictionary = {}) -> String:
	var lines: PackedStringArray = []
	var hours := float(summary.get("hours", summary.get("elapsed_hours", 0.0)))
	var average := roundi(float(summary.get("average_comfort", 0.0)))
	var risk := roundi(float(summary.get("ambush_chance", 0.0)) * 100.0)
	lines.append("Rest: %.1f hours  ·  Camp comfort: %d/100  ·  Estimated ambush risk: %d%%" % [hours, average, risk])
	lines.append("")
	lines.append("PARTY REST")
	var characters: Dictionary = summary.get("characters", {})
	for character_id_value in characters.keys():
		var character_id := String(character_id_value)
		var row: Dictionary = characters[character_id]
		var display_name := _report_character_name(character_id, profiles)
		var comfort := roundi(float(row.get("comfort", 0.0)))
		var warmth := roundi(float(row.get("warmth", 0.0)))
		var recovery := float(row.get("fatigue_recovered", 0.0))
		var sleep_quality := roundi(float(row.get("sleep_quality", 0.0)))
		lines.append("%s — comfort %d/100 · warmth %d/100 · fatigue recovered %.1f" % [display_name, comfort, warmth, recovery])
		lines.append("  Shelter: %s · surface: %s · sleep quality: %d/100" % [
			String(row.get("shelter_type", "unknown")).replace("_", " ").capitalize(),
			String(row.get("sleeping_surface", "ground")).replace("_", " "),
			sleep_quality
		])
		var causes: PackedStringArray = []
		var watch_hours := float(row.get("watch_hours", 0.0))
		var watch_penalty := float(row.get("watch_duty_penalty", 0.0))
		var weather_penalty := float(row.get("weather_comfort_penalty", 0.0))
		var warmth_penalty := float(row.get("weather_warmth_penalty", 0.0))
		var arrangement_penalty := float(row.get("sleep_arrangement_penalty", 0.0))
		if watch_penalty > 0.1:
			causes.append("watch %.1fh (−%d comfort)" % [watch_hours, roundi(watch_penalty)])
		if weather_penalty > 0.1:
			causes.append("wind/rain exposure (−%d comfort, −%d warmth)" % [roundi(weather_penalty), roundi(warmth_penalty)])
		if arrangement_penalty > 0.1:
			causes.append("sleeping arrangement (−%d sleep quality)" % roundi(arrangement_penalty))
		if float(row.get("nutrition", 100.0)) < 60.0:
			causes.append("insufficient food")
		if float(row.get("hydration", 100.0)) < 60.0:
			causes.append("insufficient water")
		if causes.is_empty():
			lines.append("  No major personal comfort penalties recorded.")
		else:
			lines.append("  Factors: " + "; ".join(causes) + ".")
		var advice: PackedStringArray = []
		if weather_penalty > 0.1 and String(row.get("shelter_type", "open_air")) == "open_air":
			advice.append("pitch a tent or use indoor shelter")
		if watch_penalty > 0.1:
			advice.append("rotate watch shifts")
		if arrangement_penalty > 0.1:
			advice.append("spread sleepers across more space")
		if float(row.get("nutrition", 100.0)) < 60.0:
			advice.append("prepare a meal")
		if float(row.get("hydration", 100.0)) < 60.0:
			advice.append("fetch water")
		if not advice.is_empty():
			lines.append("  Next time: " + "; ".join(advice) + ".")
		lines.append("")
	var guests: Dictionary = summary.get("overnight_guests", {})
	if not guests.is_empty():
		lines.append("OVERNIGHT GUESTS")
		for guest_id_value in guests.keys():
			var guest_id := String(guest_id_value)
			var guest: Dictionary = guests[guest_id]
			lines.append("%s — comfort %d/100 · warmth %d/100 · fatigue recovered %.1f" % [
				_report_character_name(guest_id, profiles),
				roundi(float(guest.get("comfort", 0.0))),
				roundi(float(guest.get("warmth", 0.0))),
				float(guest.get("fatigue_recovered", 0.0))
			])
	return "\n".join(lines)


static func _report_character_name(character_id: String, profiles: Dictionary) -> String:
	var profile: Variant = profiles.get(character_id, {})
	if profile is Dictionary:
		for key in ["display_name", "name", "character_name"]:
			var candidate := String(profile.get(key, "")).strip_edges()
			if not candidate.is_empty():
				return candidate
	return character_id.replace("_", " ").capitalize()


func _on_camp_started(site: Dictionary) -> void:
	if simulation == null:
		return
	var moment := COMPANION_RELATIONSHIP_MOMENTS.camp_start_vignette(simulation, site)
	if bool(moment.get("ok", false)) and status_label != null:
		status_label.text = "%s: %s" % [String(moment.get("companion", "Companion")), String(moment.get("text", ""))]
