extends SceneTree

const COMPANION_CONTENT := preload("res://scripts/simulation/companion_campaign_content.gd")
const LOCAL_DIALOGUE := preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const COMPANION_DIALOGUE := preload("res://scripts/simulation/companion_campaign_dialogue_service.gd")


func _initialize() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	player.side = "player"
	simulation.register_character(player)

	var troll := CharacterState.new("orc_stronghold_denning_troll", "Denning Troll", Vector2i(2, 0))
	troll.tags.append("orc_stronghold_denning_troll")
	simulation.register_character(troll)
	troll.lifecycle_changed.emit(troll.id, "died")

	_check(
		bool(simulation.campaign_journal.world_flag("orc_stronghold_denning_troll_defeated", false)),
		"The persistent troll death must be recorded even when the quest has not started."
	)
	_check(
		String(simulation.campaign_journal.quest_state("orc_stronghold_trust").get("status", "")).is_empty(),
		"Killing the troll before meeting Grukk must not silently create or complete the quest."
	)

	var first_contact := COMPANION_DIALOGUE.conversation_for_companion(simulation, "warlord_grukk_ironhide")
	_check(
		String(first_contact.get("text", "")).contains("The denning troll stops taking our scouts"),
		"Grukk must acknowledge the troll's death on first contact."
	)
	_check(
		_has_choice(first_contact, "orc_stronghold_troll_claim_reward"),
		"Grukk must offer the reward route when the troll was killed before quest acceptance."
	)

	var claimed := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"orc_stronghold_troll_claim_reward"})
	_check(bool(claimed.get("ok", false)), "The pre-killed troll reward must be claimable through Grukk.")
	_check(player.gold == 40, "Grukk must award exactly 40 gold.")
	_check(player.experience == 150, "Grukk must award exactly 150 experience.")
	_check(
		is_equal_approx(simulation.campaign_journal.faction_standing("orc_raiders"), 25.0),
		"Grukk must award 25 orc reputation from a fresh standing."
	)
	_check(
		String(simulation.campaign_journal.quest_state("orc_stronghold_trust").get("status", "")) == "completed",
		"Claiming the reward must complete Prove Your Strength."
	)

	var duplicate_claim := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"orc_stronghold_troll_claim_reward"})
	_check(not bool(duplicate_claim.get("ok", false)), "The Grukk reward must not be claimable twice.")
	_check(player.gold == 40 and player.experience == 150, "A duplicate claim must not duplicate gold or experience.")

	var saved_journal := simulation.campaign_journal.to_dict()
	var restored_journal := CampaignJournal.new()
	COMPANION_CONTENT.register_quest_definitions(restored_journal)
	restored_journal.load_dict(saved_journal)
	_check(
		bool(restored_journal.world_flag("orc_stronghold_denning_troll_defeated", false))
		and bool(restored_journal.world_flag("orc_stronghold_trust_reward_claimed", false)),
		"Troll defeat and reward-claimed flags must survive campaign save/load."
	)

	if _failures > 0:
		push_error("%d Grukk trust dialogue assertion(s) failed." % _failures)
		quit(1)
		return
	print("Grukk trust dialogue tests passed.")
	quit(0)


var _failures: int = 0


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _has_choice(dialogue: Dictionary, choice_id: String) -> bool:
	for choice_value in dialogue.get("choices", []):
		if choice_value is Dictionary and String(choice_value.get("id", "")) == choice_id:
			return true
	return false
