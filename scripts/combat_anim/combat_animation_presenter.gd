extends Node
## The one entry point from combat to animation. Give it a resolved attack and the actors
## by id; it plays the matching exchange if both characters can take part, and does nothing
## otherwise. It reads the result and never changes it.

signal contact(event: Dictionary)
signal finished

const DuelPlayer := preload("res://scripts/combat_anim/duel_player.gd")
const BOW_ITEMS := ["bow", "nightowl_bow", "hunting_bow"]

var player: Node
var _simulation: Object


func _ready() -> void:
	player = DuelPlayer.new()
	player.name = "DuelPlayer"
	add_child(player)
	player.contact.connect(func(event: Dictionary) -> void: contact.emit(event))
	player.finished.connect(func() -> void: finished.emit())


func _process(_delta: float) -> void:
	# Fighters hold their ready stance until combat is over.
	if player.has_holds() and _simulation != null and not bool(_simulation.get("is_in_combat")):
		player.release_all()


func is_busy() -> bool:
	return player != null and player.is_busy()


## `result` is the dictionary from combat_action_resolved. Returns the animation length in
## seconds, or 0.0 when no animation was played.
func present(result: Dictionary, actor_by_id: Dictionary, simulation: Object) -> float:
	if String(result.get("action_type", result.get("type", ""))) != "attack" or is_busy():
		return 0.0
	var attacker_id := String(result.get("actor_id", ""))
	var target_id := String(result.get("target_id", ""))
	var reactor_id := String(result.get("reactor_id", target_id))
	if reactor_id != target_id:
		return 0.0 # Protector Parry and similar involve a third fighter; not animated yet.
	_simulation = simulation
	var attacker: Node3D = actor_by_id.get(attacker_id)
	var defender: Node3D = actor_by_id.get(target_id)
	if attacker == null or defender == null:
		return 0.0
	var options := {"seed": hash("%s>%s@%d" % [attacker_id, target_id, Time.get_ticks_msec()])}
	var target: Object = simulation.get_character(target_id) if simulation != null else null
	var source: Object = simulation.get_character(attacker_id) if simulation != null else null
	if target != null:
		options["defender_has_shield"] = int(target.get("shield_reduction")) > 0
		if bool(result.get("hit", false)) and not target.can_act():
			result = result.duplicate()
			result["target_defeated"] = true
	if source != null:
		options["attacker_has_shield"] = int(source.get("shield_reduction")) > 0
		if String(source.equipment.get("weapon", "")) in BOW_ITEMS or String(result.get("weapon_id", "")) == "bow":
			options["attacker_weapon"] = "bow"
			options["attacker_has_shield"] = false
	if not player.play(attacker, defender, result, options):
		return 0.0
	return player.duration()
