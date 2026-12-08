class_name CompanionBehaviourOutcomeContent
extends RefCounted
## Source-derived player-choice evidence and cross-companion reactions.
## Source: Hex-crpg partyConversationRollout.js at 5b4659798bbb6b8224c5907c825e2c627b29e64a.

const SOURCE_COMMIT := "5b4659798bbb6b8224c5907c825e2c627b29e64a"

const QUEST_OUTCOMES := {
	"aelwen_living_accord": {
		"marked_buffer": {
			"tags": ["procedural","proportionality","stewardship","accountable_authority"],
			"context": "interstate_border",
			"delegated": false
		},
		"joint_stewardship": {
			"tags": ["collaboration","stewardship","distributed_authority","adaptive_governance"],
			"context": "interstate_border",
			"delegated": false
		},
		"press_silverhart": {
			"tags": ["material_priority","centralising","expedient","stability_first"],
			"context": "interstate_border",
			"delegated": false
		},
	},
	"balrik_last_hold": {
		"seal_below": {
			"tags": ["caution","preservation","risk_averse"],
			"context": "dangerous_legacy",
			"delegated": false
		},
		"survey_only": {
			"tags": ["evidence_first","procedural","controlled_risk","curiosity"],
			"context": "dangerous_legacy",
			"delegated": false
		},
		"bounded_reclamation": {
			"tags": ["pragmatic","stewardship","controlled_risk","proportionality"],
			"context": "dangerous_legacy",
			"delegated": false
		},
	},
	"wizard_vendetta": {
		"queen": {
			"tags": ["institutional_trust","procedural","accountable_authority"],
			"context": "political_evidence",
			"delegated": false
		},
		"wizard": {
			"tags": ["discretion","personal_loyalty","private_solution"],
			"context": "political_evidence",
			"delegated": false
		},
		"noble": {
			"tags": ["factional_alliance","leverage","expedient"],
			"context": "political_evidence",
			"delegated": false
		},
	},
	"wren_price_of_silence": {
		"protect_petra": {
			"tags": ["mercy","discretion","personal_loyalty"],
			"context": "family_justice",
			"delegated": false
		},
		"proof": {
			"tags": ["evidence_first","accountable_authority","procedural"],
			"context": "family_justice",
			"delegated": false
		},
		"vengeance": {
			"tags": ["punitive","direct_action","personal_loyalty"],
			"context": "family_justice",
			"delegated": false
		},
		"leverage": {
			"tags": ["pragmatic","leverage","expedient"],
			"context": "family_justice",
			"delegated": false
		},
		"wren_leads": {
			"tags": ["delegates_judgement","companion_agency","trusts_others"],
			"context": "family_justice",
			"delegated": true
		},
	},
	"wren_crown_quiet_hand": {
		"public_inquiry": {
			"tags": ["transparency","accountable_authority","procedural"],
			"context": "crown_accountability",
			"delegated": false
		},
		"restore_names": {
			"tags": ["restorative_justice","transparency","mercy","dignity"],
			"context": "crown_accountability",
			"delegated": false
		},
		"bury_for_stability": {
			"tags": ["secrecy","stability_first","expedient"],
			"context": "crown_accountability",
			"delegated": false
		},
		"wren_decides": {
			"tags": ["delegates_judgement","companion_agency","trusts_others"],
			"context": "crown_accountability",
			"delegated": true
		},
	},
	"aldric_broken_vigil": {
		"spare_patrol": {
			"tags": ["mercy","proportionality","individual_responsibility"],
			"context": "institutional_failure",
			"delegated": false
		},
		"public_accountability": {
			"tags": ["transparency","accountable_authority","procedural"],
			"context": "institutional_failure",
			"delegated": false
		},
		"private_closure": {
			"tags": ["discretion","restorative_justice","private_solution"],
			"context": "institutional_failure",
			"delegated": false
		},
		"buried_for_money": {
			"tags": ["secrecy","transactional","expedient"],
			"context": "institutional_failure",
			"delegated": false
		},
	},
	"aldric_measure_of_oath": {
		"literal_obedience": {
			"tags": ["duty_first","procedural","hierarchical"],
			"context": "personal_duty",
			"delegated": false
		},
		"release": {
			"tags": ["individual_judgement","autonomy","proportionality"],
			"context": "personal_duty",
			"delegated": false
		},
		"bounded_service": {
			"tags": ["compromise","proportionality","shared_burden"],
			"context": "personal_duty",
			"delegated": false
		},
		"aldric_decides": {
			"tags": ["delegates_judgement","companion_agency","trusts_others"],
			"context": "personal_duty",
			"delegated": true
		},
	},
	"mirabel_unquiet_concordance": {
		"restricted_research": {
			"tags": ["caution","curiosity","procedural","controlled_risk"],
			"context": "dangerous_knowledge",
			"delegated": false
		},
		"experiment": {
			"tags": ["curiosity","controlled_risk","expedient"],
			"context": "dangerous_knowledge",
			"delegated": false
		},
		"open_copy": {
			"tags": ["transparency","curiosity","institutional_sharing"],
			"context": "dangerous_knowledge",
			"delegated": false
		},
		"destroy_appendix": {
			"tags": ["caution","safety_first","irreversible_action"],
			"context": "dangerous_knowledge",
			"delegated": false
		},
	},
	"fenn_living_boundary": {
		"restore_channel": {
			"tags": ["preservation","stewardship","sacrifice_short_term"],
			"context": "land_stewardship",
			"delegated": false
		},
		"split_channel": {
			"tags": ["compromise","stewardship","pragmatic","adaptive_governance"],
			"context": "land_stewardship",
			"delegated": false
		},
		"drain_marsh": {
			"tags": ["material_priority","expedient","environmental_cost"],
			"context": "land_stewardship",
			"delegated": false
		},
	},
	"reyna_empty_blind": {
		"turn_in": {
			"tags": ["institutional_trust","punitive","procedural"],
			"context": "corruption_investigation",
			"delegated": false
		},
		"witness_deal": {
			"tags": ["institutional_trust","proportionality","pragmatic"],
			"context": "corruption_investigation",
			"delegated": false
		},
		"double_agent": {
			"tags": ["deception","security_first","expedient","controlled_risk"],
			"context": "corruption_investigation",
			"delegated": false
		},
		"let_disappear": {
			"tags": ["institutional_distrust","discretion","personal_protection"],
			"context": "corruption_investigation",
			"delegated": false
		},
		"reyna_leads": {
			"tags": ["delegates_judgement","companion_agency","trusts_others"],
			"context": "corruption_investigation",
			"delegated": true
		},
	},
	"alden_uncounted": {
		"restore_names": {
			"tags": ["transparency","dignity","restorative_justice"],
			"context": "institutional_memory",
			"delegated": false
		},
		"close_record": {
			"tags": ["procedural","closure","stability_first"],
			"context": "institutional_memory",
			"delegated": false
		},
		"keep_sealed": {
			"tags": ["secrecy","caution","stability_first"],
			"context": "institutional_memory",
			"delegated": false
		},
		"alden_leads": {
			"tags": ["delegates_judgement","companion_agency","trusts_others"],
			"context": "institutional_memory",
			"delegated": true
		},
	},
	"aldric_weight_of_command": {
		"shared_command": {
			"tags": ["shared_burden","distributed_authority","collaboration"],
			"context": "leadership",
			"delegated": false
		},
		"take_every_burden": {
			"tags": ["duty_first","centralising","self_sacrifice"],
			"context": "leadership",
			"delegated": false
		},
		"refuse_command": {
			"tags": ["autonomy","limits_on_duty","restraint"],
			"context": "leadership",
			"delegated": false
		},
		"companion_decides": {
			"tags": ["delegates_judgement","companion_agency","trusts_others"],
			"context": "leadership",
			"delegated": true
		},
	},
	"mirabel_borrowed_voice": {
		"limited_testimony": {
			"tags": ["caution","proportionality","dignity","controlled_risk"],
			"context": "dangerous_knowledge",
			"delegated": false
		},
		"full_reconstruction": {
			"tags": ["curiosity","evidence_first","controlled_risk"],
			"context": "dangerous_knowledge",
			"delegated": false
		},
		"refuse_method": {
			"tags": ["caution","dignity","safety_first"],
			"context": "dangerous_knowledge",
			"delegated": false
		},
		"companion_decides": {
			"tags": ["delegates_judgement","companion_agency","trusts_others"],
			"context": "dangerous_knowledge",
			"delegated": true
		},
	},
	"mirabel_place_for_dangerous_books": {
		"accept_curatorship": {
			"tags": ["institutional_stewardship","duty_first","rootedness"],
			"context": "dangerous_knowledge",
			"delegated": false
		},
		"shared_archive": {
			"tags": ["distributed_authority","accountable_authority","institutional_sharing"],
			"context": "dangerous_knowledge",
			"delegated": false
		},
		"keep_wandering": {
			"tags": ["autonomy","personal_freedom","institutional_distance"],
			"context": "dangerous_knowledge",
			"delegated": false
		},
		"companion_decides": {
			"tags": ["delegates_judgement","companion_agency","trusts_others"],
			"context": "dangerous_knowledge",
			"delegated": true
		},
	},
	"fenn_fire_in_understory": {
		"mosaic_burn": {
			"tags": ["adaptive_governance","stewardship","controlled_risk"],
			"context": "land_stewardship",
			"delegated": false
		},
		"obey_rule": {
			"tags": ["procedural","preservation","risk_averse"],
			"context": "land_stewardship",
			"delegated": false
		},
		"hand_clear": {
			"tags": ["pragmatic","stewardship","labour_intensive"],
			"context": "land_stewardship",
			"delegated": false
		},
		"companion_decides": {
			"tags": ["delegates_judgement","companion_agency","trusts_others"],
			"context": "land_stewardship",
			"delegated": true
		},
	},
	"fenn_groves_answer": {
		"return_traditional": {
			"tags": ["tradition","duty_first","institutional_loyalty"],
			"context": "community_leadership",
			"delegated": false
		},
		"changed_charter": {
			"tags": ["reform","adaptive_governance","accountable_authority"],
			"context": "community_leadership",
			"delegated": false
		},
		"remain_outside": {
			"tags": ["autonomy","institutional_distance","independence"],
			"context": "community_leadership",
			"delegated": false
		},
		"companion_decides": {
			"tags": ["delegates_judgement","companion_agency","trusts_others"],
			"context": "community_leadership",
			"delegated": true
		},
	},
	"reyna_shared_watch": {
		"joint_watch": {
			"tags": ["collaboration","institutional_trust","distributed_authority"],
			"context": "security_governance",
			"delegated": false
		},
		"reyna_centre": {
			"tags": ["centralising","personal_responsibility","security_first"],
			"context": "security_governance",
			"delegated": false
		},
		"private_network": {
			"tags": ["institutional_distrust","private_solution","pragmatic"],
			"context": "security_governance",
			"delegated": false
		},
		"companion_decides": {
			"tags": ["delegates_judgement","companion_agency","trusts_others"],
			"context": "security_governance",
			"delegated": true
		},
	},
	"reyna_rangers_writ": {
		"take_writ": {
			"tags": ["institutional_trust","duty_first","accountable_authority"],
			"context": "security_governance",
			"delegated": false
		},
		"distributed_charter": {
			"tags": ["distributed_authority","collaboration","institutional_reform"],
			"context": "security_governance",
			"delegated": false
		},
		"reject_writ": {
			"tags": ["autonomy","institutional_distrust","independence"],
			"context": "security_governance",
			"delegated": false
		},
		"companion_decides": {
			"tags": ["delegates_judgement","companion_agency","trusts_others"],
			"context": "security_governance",
			"delegated": true
		},
	},
	"alden_missing_sixth": {
		"return_and_name": {
			"tags": ["dignity","restorative_justice","particularity"],
			"context": "institutional_memory",
			"delegated": false
		},
		"pursue_network": {
			"tags": ["evidence_first","engagement","accountable_authority"],
			"context": "institutional_memory",
			"delegated": false
		},
		"close_record": {
			"tags": ["closure","procedural","stability_first"],
			"context": "institutional_memory",
			"delegated": false
		},
		"companion_decides": {
			"tags": ["delegates_judgement","companion_agency","trusts_others"],
			"context": "institutional_memory",
			"delegated": true
		},
	},
	"alden_rule_for_living": {
		"take_office": {
			"tags": ["duty_first","institutional_stewardship","engagement"],
			"context": "institutional_memory",
			"delegated": false
		},
		"rotating_ministry": {
			"tags": ["distributed_authority","shared_burden","institutional_stewardship"],
			"context": "institutional_memory",
			"delegated": false
		},
		"return_contemplation": {
			"tags": ["personal_freedom","institutional_distance","restraint"],
			"context": "institutional_memory",
			"delegated": false
		},
		"companion_decides": {
			"tags": ["delegates_judgement","companion_agency","trusts_others"],
			"context": "institutional_memory",
			"delegated": true
		},
	},
}

const CROSS_REACTIONS := {
	"aelwen_living_accord:press_silverhart": [
		{
			"companion_id": "fenn_oakheart",
			"companion_name": "Fenn Oakheart",
			"merge_key": "accord:farmland_over_forest",
			"topic": "the Silverhart–elven boundary",
			"urgency": 2,
			"sensitive": true,
			"public_text": "If the boundary only works when the forest loses every close decision, it is not stewardship. It is a fence that keeps moving.",
			"deferred_text": "Fenn says, “A farm can be hungry and still not own every stream and browsing trail around it. I hope we have not called taking land a boundary settlement.”",
		},
	],
	"balrik_last_hold:survey_only": [
		{
			"companion_id": "mirabel_quill",
			"companion_name": "Mirabel Quill",
			"merge_key": "last_hold:survey",
			"topic": "the sealed Deep",
			"urgency": 0,
			"defer": true,
			"deferred_text": "Mirabel says, “Survey first, touch later. I know I am not famous for restraint, so please appreciate how alarming it is that even I think that is sensible.”",
		},
	],
	"wizard_vendetta:wizard": [
		{
			"companion_id": "ser_aldric_thorne",
			"companion_name": "Ser Aldric Thorne",
			"merge_key": "vendetta:private_justice",
			"topic": "the Court Wizard evidence",
			"urgency": 1,
			"sensitive": true,
			"deferred_text": "Aldric says, “Thessaly may handle her own house honestly. I would still rather an accusation against someone powerful leave a record somewhere outside that house.”",
		},
	],
	"wizard_vendetta:noble": [
		{
			"companion_id": "reyna_fletcher",
			"companion_name": "Reyna Fletcher",
			"merge_key": "vendetta:factional_evidence",
			"topic": "the Court Wizard evidence",
			"urgency": 2,
			"sensitive": true,
			"whisper_text": "Evidence stops being evidence very quickly when you hand it to someone who mainly wants ammunition.",
			"deferred_text": "Reyna says, “Maybe the noble does something useful with it. Just remember: we gave a political weapon to somebody who already wanted a target.”",
		},
	],
	"wren_price_of_silence:vengeance": [
		{
			"companion_id": "brother_alden",
			"companion_name": "Brother Alden",
			"merge_key": "wren:vengeance",
			"topic": "what happened over Wren’s parents",
			"urgency": 1,
			"criticism_of_player": true,
			"deferred_text": "Alden says, “Anger can be truthful without being a verdict. I am not sure we left enough space between learning who was responsible and deciding what they deserved.”",
		},
	],
	"wren_price_of_silence:leverage": [
		{
			"companion_id": "reyna_fletcher",
			"companion_name": "Reyna Fletcher",
			"merge_key": "wren:leverage",
			"topic": "using the murder evidence as leverage",
			"urgency": 1,
			"sensitive": true,
			"whisper_text": "Useful leverage. Also the sort of leverage that changes what the evidence is for.",
			"deferred_text": "Reyna says, “It worked. I am only saying that once evidence becomes currency, everyone starts asking its price instead of whether it is true.”",
		},
	],
	"aldric_broken_vigil:buried_for_money": [
		{
			"companion_id": "wren_talbot",
			"companion_name": "Wren Talbot",
			"merge_key": "aldric:paid_silence",
			"topic": "the Broken Vigil evidence",
			"urgency": 3,
			"criticism_of_player": true,
			"public_text": "We found out people were abandoned for money, and the answer is more money for silence? No. I am not pretending that makes sense.",
			"deferred_text": "Wren says, “You can call it settlement if you want. I heard us put a price on keeping quiet.”",
		},
	],
	"reyna_empty_blind:double_agent": [
		{
			"companion_id": "brother_alden",
			"companion_name": "Brother Alden",
			"merge_key": "reyna:double_agent",
			"topic": "the compromised scout",
			"urgency": 1,
			"sensitive": true,
			"deferred_text": "Alden says, “Perhaps using her as a double agent prevents worse harm. I only want us to remember that a frightened person is not merely a useful channel to the enemy.”",
		},
	],
	"alden_uncounted:keep_sealed": [
		{
			"companion_id": "wren_talbot",
			"companion_name": "Wren Talbot",
			"merge_key": "alden:sealed_names",
			"topic": "the sealed burial record",
			"urgency": 2,
			"criticism_of_player": true,
			"deferred_text": "Wren says, “People disappearing into paperwork is still disappearing. Sealing the record does not make the missing less real.”",
		},
	],
	"mirabel_borrowed_voice:full_reconstruction": [
		{
			"companion_id": "brother_alden",
			"companion_name": "Brother Alden",
			"merge_key": "mirabel:borrowed_voice",
			"topic": "reconstructing the dead courier’s voice",
			"urgency": 1,
			"sensitive": true,
			"deferred_text": "Alden says, “I understand why the testimony mattered. I also think there is a line between hearing what the dead left behind and finishing their sentences for them.”",
		},
	],
}

## Source-only choices are retained for audit/count parity, but not exposed as
## runtime outcomes until their corresponding target dialogue option exists.
const SOURCE_ONLY_OUTCOMES := {
	"mirabel_unquiet_concordance": {
		"mirabel_leads": {
			"tags": ["delegates_judgement","companion_agency","trusts_others"],
			"context": "dangerous_knowledge",
			"delegated": true
		}
	},
	"fenn_living_boundary": {
		"fenn_leads": {
			"tags": ["delegates_judgement","companion_agency","trusts_others"],
			"context": "land_stewardship",
			"delegated": true
		}
	}
}

## Target quest implementations sometimes use clearer resolution IDs than the source.
## These aliases are explicit semantic matches; unmatched source-only options stay unmapped.
const TARGET_RESOLUTION_ALIASES := {
	"aldric_measure_of_oath": {
		"literal_return": "literal_obedience",
		"formal_release": "release",
		"walk_away": "target_only:walk_away"
	},
	"mirabel_unquiet_concordance": {
		"preserve_open": "open_copy",
		"preserve_sealed": "restricted_research"
	},
	"fenn_living_boundary": {
		"preserve_marsh": "restore_channel",
		"compensate_preserve": "split_channel",
		"managed_spillway": "target_only:managed_spillway"
	},
	"alden_uncounted": {
		"quiet_memorial": "target_only:quiet_memorial",
		"hunt_missing": "target_only:hunt_missing",
		"rites_over_names": "target_only:rites_over_names"
	}
}

const TARGET_ONLY_OUTCOMES := {
	"aldric_measure_of_oath": {
		"walk_away": {
			"tags": ["autonomy", "limits_on_duty", "restraint"],
			"context": "personal_duty",
			"delegated": false
		}
	},
	"fenn_living_boundary": {
		"managed_spillway": {
			"tags": ["adaptive_governance", "stewardship", "controlled_risk", "compromise"],
			"context": "land_stewardship",
			"delegated": false
		}
	},
	"alden_uncounted": {
		"quiet_memorial": {
			"tags": ["dignity", "restorative_justice", "discretion"],
			"context": "institutional_memory",
			"delegated": false
		},
		"hunt_missing": {
			"tags": ["evidence_first", "engagement", "accountable_authority"],
			"context": "institutional_memory",
			"delegated": false
		},
		"rites_over_names": {
			"tags": ["duty_first", "closure", "restraint"],
			"context": "institutional_memory",
			"delegated": false
		}
	}
}


static func outcome_for(quest_id: String, resolution: String) -> Dictionary:
	## A source outcome is retained for audit/count parity but is not a runtime
	## choice unless the target quest actually offers that resolution.
	var source_only: Dictionary = SOURCE_ONLY_OUTCOMES.get(quest_id, {})
	if source_only.has(resolution):
		return {}
	var alias_value := String(TARGET_RESOLUTION_ALIASES.get(quest_id, {}).get(resolution, resolution))
	if alias_value.begins_with("target_only:"):
		var target_id := alias_value.trim_prefix("target_only:")
		var target_outcomes: Dictionary = TARGET_ONLY_OUTCOMES.get(quest_id, {})
		return target_outcomes.get(target_id, {}).duplicate(true)
	var outcomes: Dictionary = QUEST_OUTCOMES.get(quest_id, {})
	return outcomes.get(alias_value, {}).duplicate(true)

static func reactions_for(quest_id: String, effective_resolution: String) -> Array[Dictionary]:
	var key := quest_id + ":" + effective_resolution
	var reactions: Array = CROSS_REACTIONS.get(key, [])
	var result: Array[Dictionary] = []
	for reaction_value in reactions:
		if reaction_value is Dictionary:
			result.append(reaction_value.duplicate(true))
	return result

static func total_outcome_count() -> int:
	var count := 0
	for outcomes_value in QUEST_OUTCOMES.values():
		if outcomes_value is Dictionary:
			count += outcomes_value.size()
	for outcomes_value in SOURCE_ONLY_OUTCOMES.values():
		if outcomes_value is Dictionary:
			count += outcomes_value.size()
	return count
