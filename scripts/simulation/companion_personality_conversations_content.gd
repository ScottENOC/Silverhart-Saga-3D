class_name CompanionPersonalityConversationsContent
extends RefCounted
## Authored conversations that teach the player how companions tend to judge
## future choices. No approval score or preferred decision is exposed.

const KNOWLEDGE = preload("res://scripts/simulation/companion_personality_knowledge_state.gd")
const HISTORY_FLAG := "companion_personality_conversation_history"
const DAY := 86400.0

const COMPANION_IDS := {
	"wren_talbot":"Wren Talbot",
	"aldric_thorne":"Ser Aldric Thorne",
	"ser_aldric_thorne":"Ser Aldric Thorne",
	"mirabel_quill":"Mirabel Quill",
	"fenn_oakheart":"Fenn Oakheart",
	"reyna_fletcher":"Reyna Fletcher",
	"brother_alden":"Brother Alden"
}

const TOPICS := {
	"Wren Talbot":[
		{"id":"values_mercy_truth","label":"What makes you decide somebody deserves another chance?","priority":46,"cooldown_days":6,"max_uses":3,"traits":["mercy"],"lines":[
			"Wren thinks for a moment. “Depends what they do once they’re caught. Somebody scared, cornered, trying to get out? I can forgive a lot. Somebody hurting people because it’s convenient and then calling it necessity? Much harder.”",
			"“Mercy isn’t pretending nothing happened,” Wren says. “If someone owns it, repairs what they can, and stops doing it, give them room. If they just want the consequences gone, that’s not the same thing.”",
			"Wren shrugs. “I’m softer on people who were trapped than people who did the trapping. Probably not a perfect philosophy, but there it is.”"
		]},
		{"id":"values_loyalty_independence","label":"What does loyalty actually mean to you?","priority":43,"cooldown_days":7,"max_uses":3,"traits":["attachment"],"lines":[
			"“Staying because you choose to,” Wren says. “Not because somebody made leaving impossible. If I have to cage you to keep you loyal, you aren’t loyal. You’re stuck.”",
			"Wren rubs her thumb over a knuckle. “I notice when people come back. Sounds small. Isn’t, to me. Promises matter, but choosing somebody again when you could walk away matters more.”",
			"“Don’t agree with me just because you think I want it,” Wren says. “I’d rather have an argument with somebody who respects me than obedience from somebody trying to manage my mood.”"
		]}
	],
	"Ser Aldric Thorne":[
		{"id":"values_duty_mercy","label":"When should duty bend?","priority":46,"cooldown_days":6,"max_uses":3,"traits":["duty"],"lines":[
			"Aldric considers the question carefully. “A duty should survive examination of what it was meant to protect. Keeping the words while betraying the purpose is not honour. Nor is discarding a promise merely because keeping it has become costly.”",
			"“I respect sacrifice,” Aldric says, “but I am learning to distrust needless sacrifice. If five people can carry a burden safely, insisting one person must break beneath it is vanity, not virtue.”",
			"“There are times an order is wrong,” Aldric says. “But disobedience should come with responsibility. I have little patience for people who invoke conscience only when conscience is convenient.”"
		]},
		{"id":"values_justice","label":"What do you think justice owes an enemy?","priority":42,"cooldown_days":7,"max_uses":3,"traits":["justice"],"lines":[
			"“Restraint once they are no longer a threat,” Aldric says. “A sword drawn in defence is one thing. Punishment delivered in anger after the danger has passed is another.”",
			"Aldric’s expression hardens. “Mercy does not require gullibility. Protect others first. But if surrender can safely be accepted, I would rather answer for sparing a prisoner than for killing one because it was simpler.”",
			"“Institutions matter when they make justice less dependent on whoever happens to be holding the sword,” Aldric says. “They cease to deserve deference when they exist chiefly to excuse the powerful.”"
		]}
	],
	"Mirabel Quill":[
		{"id":"values_knowledge","label":"Is there knowledge you think people shouldn’t pursue?","priority":46,"cooldown_days":6,"max_uses":3,"traits":["curiosity","responsibility"],"lines":[
			"Mirabel tilts her head. “Shouldn’t pursue? Rarely. Shouldn’t use carelessly? Constantly. Ignorance is a poor safety mechanism; context, scrutiny and knowing when not to act are much better ones.”",
			"“I dislike destroying knowledge because somebody might misuse it,” Mirabel says. “I also dislike pretending curiosity absolves the curious. If your experiment can hurt people, their risk belongs in your calculation whether or not they understand the theory.”",
			"Mirabel smiles faintly. “A locked door makes me want to know what is behind it. Maturity, apparently, is learning that opening it and walking through it are separate decisions.”"
		]},
		{"id":"values_freedom","label":"What makes a commitment worth keeping?","priority":42,"cooldown_days":7,"max_uses":3,"traits":["roots"],"lines":[
			"“Choice,” Mirabel says immediately. “A commitment renewed because you still want it means something. Staying because leaving has been made shameful or impossible is merely captivity with nicer stationery.”",
			"“I distrust permanent answers reached under pressure,” Mirabel says. “Give me an honest temporary promise over a grand eternal one somebody was cornered into making.”",
			"Mirabel glances at you. “Freedom includes the freedom to stay. Took me an embarrassingly long time to notice that.”"
		]}
	],
	"Fenn Oakheart":[
		{"id":"values_stewardship","label":"When should people interfere with nature?","priority":46,"cooldown_days":6,"max_uses":3,"traits":["stewardship"],"lines":[
			"Fenn looks toward the nearest patch of green. “People are nature too. The question isn’t whether we touch a place. We always do. It’s whether we understand enough to take responsibility for what our touch changes.”",
			"“Leaving something alone can be wise,” Fenn says. “It can also be an excuse to ignore suffering we could prevent. I care more about whether a place can keep living than whether it looks untouched.”",
			"Fenn smiles. “I like answers where farms, woods and rivers all get to keep functioning. Not because compromise is automatically good. Because systems that only work by ruining their neighbour tend not to work for long.”"
		]},
		{"id":"values_authority","label":"How much do you trust tradition?","priority":42,"cooldown_days":7,"max_uses":3,"traits":["independence"],"lines":[
			"“Tradition is stored experience,” Fenn says. “Worth listening to. But if nobody remembers why a rule exists, I’d rather examine it than worship the shape it left behind.”",
			"“Nessa taught me nearly everything I know,” Fenn says. “That doesn’t mean the respectful answer is always to copy her. Good teachers are supposed to leave you able to disagree intelligently.”",
			"Fenn scratches his jaw. “I trust people more when they can explain what they’re protecting. ‘Because we have always done it’ tells me history, not purpose.”"
		]}
	],
	"Reyna Fletcher":[
		{"id":"values_trust","label":"What does someone have to do before you trust them?","priority":46,"cooldown_days":6,"max_uses":3,"traits":["trust"],"lines":[
			"Reyna answers without hesitation. “Be useful when it’s inconvenient. Tell me bad news before I discover it myself. And don’t make promises you need applause for keeping.”",
			"“Trust isn’t believing somebody won’t fail,” Reyna says. “It’s knowing what they do after they fail. Hide it, blame someone else, disappear? I remember. Come back and help fix it? I remember that too.”",
			"Reyna checks the fletching on an arrow. “I’m learning that doing everything yourself is not the same as being safe. But I still prefer people who prove reliability in small things before asking for a large gamble.”"
		]},
		{"id":"values_institutions","label":"Can an institution ever earn your trust?","priority":42,"cooldown_days":7,"max_uses":3,"traits":["justice"],"lines":[
			"“Maybe,” Reyna says. “If it admits mistakes before someone forces it to, protects people who bring bad news, and punishes its own when they abuse the badge. Otherwise it’s just a larger target that writes paperwork.”",
			"“A good system lets ordinary people do the right thing without needing a hero in the room,” Reyna says. “I’ll respect that. I won’t respect a crest because the crest says I should.”",
			"Reyna shrugs. “I don’t need institutions to be perfect. I need them to be correctable. If every failure gets buried to protect confidence, eventually there’s nothing underneath the confidence.”"
		]}
	],
	"Brother Alden":[
		{"id":"values_compassion","label":"Does compassion ever require taking sides?","priority":46,"cooldown_days":6,"max_uses":3,"traits":["engagement"],"lines":[
			"Alden folds his hands. “Detachment is useful if it frees us from pride and anger. It becomes cowardice if we use it to remain serene while somebody else is being harmed.”",
			"“To see every person as equally human does not mean every action is equally harmless,” Alden says. “Sometimes compassion for the vulnerable requires opposing the person hurting them.”",
			"Alden smiles slightly. “I once thought avoiding attachment made judgement purer. Now I wonder whether knowing particular people is one of the ways abstractions become morally real.”"
		]},
		{"id":"values_names","label":"Why do names matter so much to you now?","priority":43,"cooldown_days":7,"max_uses":3,"traits":["dignity"],"quest":"alden_uncounted","lines":[
			"“Because ‘six dead’ is true and still incomplete,” Alden says. “A number tells us the scale of loss. A name reminds us that nobody experienced themselves as one-sixth of a tragedy.”",
			"“Universal compassion should not erase particulars,” Alden says. “If a policy saves a thousand people by quietly sacrificing ten, I want to know the ten had names before deciding the arithmetic settles everything.”",
			"Alden looks thoughtful. “I am more suspicious now of tidy solutions that require us not to look closely at who pays for them.”"
		]}
	]
}


static func _companion_name(simulation: WorldSimulation, companion_id: String) -> String:
	var canonical := companion_id.trim_prefix("companion_")
	if COMPANION_IDS.has(canonical):
		return String(COMPANION_IDS[canonical])
	var member := simulation.get_character(canonical)
	return member.display_name if member != null else ""


static func _is_in_party(simulation: WorldSimulation, companion_name: String) -> bool:
	for party_id in simulation.get_party_member_ids():
		if _companion_name(simulation, String(party_id)) == companion_name:
			return true
	return false


static func _history(journal: CampaignJournal) -> Dictionary:
	var history: Dictionary = journal.world_flags.get(HISTORY_FLAG, {})
	return history


static func dialogue_for_companion(simulation: WorldSimulation, companion_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if simulation == null or simulation.campaign_journal == null:
		return result
	var companion_name := _companion_name(simulation, companion_id)
	if companion_name.is_empty() or not TOPICS.has(companion_name) or not _is_in_party(simulation, companion_name):
		return result
	var history := _history(simulation.campaign_journal)
	var companion_history: Dictionary = history.get(companion_name, {})
	var now := simulation.clock.world_seconds
	var topics: Array = TOPICS[companion_name]
	var eligible: Array[Dictionary] = []
	for topic_value in topics:
		var topic: Dictionary = topic_value
		var topic_id := String(topic.id)
		var state: Dictionary = companion_history.get(topic_id, {})
		var uses := int(state.get("uses", 0))
		var last_at := float(state.get("last_at", -1.0))
		if int(topic.get("max_uses", 0)) > 0 and uses >= int(topic.max_uses):
			continue
		if last_at >= 0.0 and now - last_at < float(topic.get("cooldown_days", 0.0)) * DAY:
			continue
		if not String(topic.get("quest", "")).is_empty():
			if simulation.campaign_journal.quest_state(String(topic.quest)).is_empty():
				continue
		eligible.append({"id":topic_id,"label":String(topic.label),"priority":int(topic.get("priority",0))})
	eligible.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.priority) > int(b.priority))
	for item in eligible:
		result.append({"id":"companion_personality:" + String(item.id),"label":String(item.label)})
	return result


static func resolve_choice(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	var choice_id := String(choice.get("id", ""))
	if not choice_id.begins_with("companion_personality:"):
		return {"handled":false,"ok":false,"reason":"unknown_choice"}
	if simulation == null or simulation.campaign_journal == null:
		return {"handled":true,"ok":false,"reason":"missing_campaign"}
	var topic_id := choice_id.trim_prefix("companion_personality:")
	var companion_id := String(choice.get("companion_id", ""))
	var companion_name := _companion_name(simulation, companion_id)
	if companion_name.is_empty():
		for candidate in TOPICS:
			for topic_value in TOPICS[candidate]:
				if String(topic_value.id) == topic_id:
					companion_name = String(candidate)
					break
			if not companion_name.is_empty():
				break
	if not TOPICS.has(companion_name):
		return {"handled":true,"ok":false,"reason":"unknown_companion"}
	var topic: Dictionary = {}
	for topic_value in TOPICS[companion_name]:
		if String(topic_value.id) == topic_id:
			topic = topic_value
			break
	if topic.is_empty():
		return {"handled":true,"ok":false,"reason":"unknown_topic"}
	var companion_in_party := false
	for party_id in simulation.get_party_member_ids():
		if _companion_name(simulation, String(party_id)) == companion_name:
			companion_in_party = true
			break
	if not companion_in_party:
		return {"handled":true,"ok":false,"reason":"companion_not_in_party"}
	if not String(topic.get("quest", "")).is_empty() and simulation.campaign_journal.quest_state(String(topic.quest)).is_empty():
		return {"handled":true,"ok":false,"reason":"topic_prerequisite_missing"}
	var history := _history(simulation.campaign_journal)
	var companion_history: Dictionary = history.get(companion_name, {})
	var topic_state: Dictionary = companion_history.get(topic_id, {})
	var uses := int(topic_state.get("uses", 0))
	var last_at := float(topic_state.get("last_at", -1.0))
	if int(topic.get("max_uses",0)) > 0 and uses >= int(topic.max_uses):
		return {"handled":true,"ok":false,"reason":"topic_exhausted"}
	if last_at >= 0.0 and simulation.clock.world_seconds - last_at < float(topic.get("cooldown_days",0.0)) * DAY:
		return {"handled":true,"ok":false,"reason":"topic_cooldown"}
	var line_index := uses % topic.lines.size()
	var body := String(topic.lines[line_index])
	var traits: Array = topic.get("traits", [])
	for trait_id in traits:
		KNOWLEDGE.learn(simulation.campaign_journal, companion_name, String(trait_id), 1, topic_id, simulation.clock.world_seconds)
	topic_state["uses"] = uses + 1
	topic_state["last_at"] = simulation.clock.world_seconds
	companion_history[topic_id] = topic_state
	history[companion_name] = companion_history
	simulation.campaign_journal.world_flags[HISTORY_FLAG] = history
	return {
		"handled":true,
		"ok":true,
		"dialogue":{"speaker":companion_name,"text":body,"choices":[{"id":"conversation_end","label":"Continue."}]},
		"learned_traits":traits,
		"status_message":"You learned a little more about how %s approaches difficult choices." % companion_name
	}
