class_name CompanionEvergreenDialogueService
extends RefCounted
## Source-authored conversation-memory topics. Eligibility and use history are
## campaign-time based; quest services remain authoritative for outcomes.

const STATE_META_KEY := "companion_evergreen_dialogue_state"
const RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const WREN := "wren_talbot"
const ALDRIC := "ser_aldric_thorne"
const DAY := 86400.0

const TOPICS := {
	"wren_talbot": [
		{"id":"crown_aftermath","label":"How are you feeling about your parents now?","priority":95,"cooldown_days":4,"max_uses":2,"quest":"wren_crown_quiet_hand","lines":["Wren rubs at the edge of her journal. “I thought hearing the Crown admit it would feel bigger. Trumpets, maybe. Mostly I feel tired. But Mum and Dad are names again, not a line somebody hid in a transport account. I’ll take that.”","“I used to think losing somebody meant they’d left you,” Wren says. “Stupid when you say it plainly. Mum and Dad didn’t leave. They were taken. I’m trying to stop treating every goodbye like proof I wasn’t worth staying for.”"]},
		{"id":"injury_check","label":"You keep looking everyone over. What is it?","priority":75,"cooldown_days":1,"reactive":"injury","lines":["“Counting,” Wren says. “Who’s limping, who’s pretending not to limp, who needs a potion and who needs five minutes without somebody shouting ‘we should press on’.”","Wren points at the worst-looking member of the party. “That. That is why I’m staring. Heroes are apparently allergic to admitting they’re bleeding.”","“Nobody gets to die because stopping for an hour felt inefficient,” Wren says. “I’ve had enough stupid losses for one lifetime.”"]},
		{"id":"relationship_checkin","label":"How are we doing?","priority":55,"cooldown_days":7,"familiarity":50,"lines":["Wren shrugs. “We’re alright, aren’t we? Still learning which bits of you are habits and which bits are warning signs.”","“You’re less mysterious than when we started,” Wren says. “Not necessarily better. Just less mysterious.”","“You’re annoyingly easy to have around,” Wren says. “That is friendship, apparently. Nobody warned me.”","Wren grins. “At some point you stopped being the person I was travelling with and became the person I save stories for. Horrifying.”","Wren smiles without looking at you. “You know what’s new? Missing you when you walk ten paces away without immediately inventing a tragedy to explain it. Very mature of me.”"]},
		{"id":"hollowmere","label":"Do you miss Hollowmere?","priority":35,"cooldown_days":5,"lines":["“Course I do,” Wren says. “Not every minute. Sometimes I miss Garrick’s stew and then remember Garrick’s stew.”","“I miss knowing which floorboard creaks outside the Tankard kitchen,” Wren says. “Tiny useless things. That’s mostly what home is, I think.”","Wren smiles. “I miss Hollowmere most when somewhere else starts feeling familiar. Like my brain thinks there’s only supposed to be room for one place.”","“I’ll go back,” Wren says. “That’s different from saying I have to stay there forever for it to still be home.”"]},
		{"id":"road_smalltalk","label":"How are you finding the road?","priority":18,"cooldown_days":2,"lines":["“Feet hurt. Pack’s too heavy. Saw a bird earlier that looked personally offended by Aldric.” Wren grins. “Good day, really.”","“I’ve learned three things travelling,” Wren says. “Dry socks matter, every inn lies about its beds, and nobody ever packs enough cheese.”","Wren stretches. “I used to think adventurers were constantly doing heroic things. Turns out most of it is walking toward the next heroic thing.”","“Road’s fine,” Wren says. “Ask me again after it rains. I reserve the right to become philosophically opposed to mud.”","“I like waking up somewhere new more than I expected,” Wren says. “Don’t tell anyone. I have a reputation for complaining.”"]},
		{"id":"aldric","label":"What do you make of Aldric?","priority":32,"cooldown_days":6,"requires_companion":"ser_aldric_thorne","lines":["“He’s solid,” Wren says. “Possibly literally. Have you seen the amount of armour?”","“Aldric worries me when he starts talking about what he owes,” Wren says. “People like him can make a prison out of being good.”","Wren shrugs. “If Aldric says he’ll hold a door, that door is held. Useful quality. Slightly terrifying person to make a promise to.”"]},
		{"id":"mirabel","label":"You and Mirabel still disagree about magic, don’t you?","priority":28,"cooldown_days":6,"max_uses":4,"requires_companion":"mirabel_quill","lines":["“I don’t dislike magic,” Wren says. “I dislike things exploding because somebody said ‘this is probably safe’ with too much enthusiasm. Mirabel understands the distinction. Mostly.”","Wren glances toward Mirabel. “She’s clever enough to make dangerous ideas sound reasonable. I think that’s why I listen when she says something is actually dangerous.”","“We disagree less than we used to,” Wren says. “Apparently ‘magic is terrifying’ and ‘magic is fascinating’ can both be true. Awful compromise.”","Wren grins. “If Mirabel ever says ‘interesting’ in that particular voice, start walking away before you ask what she found.”"]},
		{"id":"old_hollowmere_stories","label":"Tell me something I don’t know about you.","priority":25,"cooldown_days":4,"max_uses":4,"familiarity":40,"lines":["Wren groans. “Fine. I once spent two weeks telling everyone in Hollowmere I could talk to crows. I could not. One crow happened to steal Oskar’s breakfast immediately after I insulted him, and the lie got out of hand.”","“When I was twelve I tried to sleep on the Tankard roof because I’d decided being indoors was childish,” Wren says. “It rained. Garrick left me up there until morning on principle.”","Wren looks embarrassed. “I used to practise heroic speeches behind the mill. Full sword-pointed-at-the-horizon nonsense. If you ever repeat that, I’ll deny everything.”","“Mum taught me cards,” Wren says. “Dad taught me cheating at cards. They disagreed quite strongly about which lesson was more useful.”"]},
		{"id":"lich_tension","label":"You’ve been watching me since the lich ritual.","priority":110,"cooldown_days":3,"reactive":"lich","lines":["“Yes,” Wren says flatly. “Because you changed something enormous about yourself and I’m still working out what parts of you came back with us.”","Wren folds her arms. “I can care about you and still hate what you chose. Apparently I get to contain more than one thought at a time.”","“I’m not going to ask every morning whether you’re still you,” Wren says. “But I am going to notice what you do with forever.”"]}
	],
	"ser_aldric_thorne": [
		{"id":"measure_aftermath","label":"How do you feel about the Vigil’s summons now?","priority":95,"cooldown_days":5,"max_uses":2,"quest":"aldric_measure_of_oath","lines":["Aldric rests a hand on the Silver Vigil seal. “I chose the promise as I originally spoke it. I do not regret taking vows seriously. I am less certain that seriousness always requires the narrowest possible reading.”","“I used to admire the person who could carry the whole burden alone,” Aldric says. “Now I suspect that is sometimes merely pride wearing armour. A duty that survives us needs more than one pair of shoulders.”"]},
		{"id":"broken_vigil","label":"Do you still think about the west road?","priority":42,"cooldown_days":7,"max_uses":4,"quest":"aldric_broken_vigil","lines":["“Less often,” Aldric says. “For years I replayed the moment the line failed and supplied six cowards where I lacked six explanations. Knowing the order changed the memory.”","“I was proud of keeping my vow,” Aldric says. “Too proud, perhaps. It made it easy to think anyone who left must be weaker than I was.”","Aldric exhales. “The worst part was not that Ironbond broke faith. It was how eagerly I let anger simplify people I had never bothered to understand.”","“I would still hold the road,” Aldric says. “I would simply ask harder questions about who else promised to hold it with me.”"]},
		{"id":"injury_watch","label":"You’re checking everyone’s wounds again.","priority":72,"cooldown_days":1,"reactive":"injury","lines":["“Yes,” Aldric says. “People become remarkably philosophical about injuries when the alternative is admitting they need bandages.”","Aldric gestures for the worst-injured party member to sit. “Courage is not measured by how efficiently you convert blood into distance travelled.”","“We stop,” Aldric says. “Whatever is chasing us can enjoy the tactical advantage of facing people who are not dying of preventable stupidity.”"]},
		{"id":"relationship_checkin","label":"How are we doing?","priority":52,"cooldown_days":7,"familiarity":45,"lines":["“We are learning one another,” Aldric says. “I prefer that to assuming familiarity before it is earned.”","Aldric nods once. “No complaint. No grand declaration either. Those tend to be worth more after time has tested them.”","“I trust you,” Aldric says simply. “That sentence has acquired more weight for me than it once had.”","Aldric considers. “We disagree often enough that I am reasonably confident the friendship is real.”","Aldric meets your eyes. “We are well. And if we are not, I would rather hear an uncomfortable truth from you than preserve harmony by guessing.”"]},
		{"id":"road_discipline","label":"Do you ever actually relax on the road?","priority":18,"cooldown_days":2,"lines":["Aldric looks genuinely puzzled. “I am relaxed.” He is, at that moment, sharpening a sword while checking the camp perimeter.","“Routine is restful,” Aldric says. “Weapon cleaned, watch arranged, pack dry. Chaos requires much more energy.”","Aldric smiles. “I can relax perfectly well. I simply prefer to do it after ensuring none of us will wake to discover the horses gone.”","“I once tried travelling without a morning routine,” Aldric says. “I disliked it so much that I became more disciplined out of spite.”","Aldric considers the question. “Perhaps I should learn a hobby that cannot be described as maintenance.”"]},
		{"id":"wren","label":"What do you make of Wren?","priority":31,"cooldown_days":6,"requires_companion":"wren_talbot","lines":["“Quick mind. Quicker mouth,” Aldric says. “And more loyalty than she knows what to do with.”","Aldric glances toward Wren. “She jokes when something matters too much. I pray when something matters too much. I am not convinced mine is inherently more sophisticated.”","“I trust her in a fight,” Aldric says. “Outside one, I trust her to tell me exactly what she thinks of my decisions. Repeatedly.”"]},
		{"id":"alden","label":"You and Alden have very different kinds of faith.","priority":28,"cooldown_days":7,"max_uses":4,"requires_companion":"brother_alden","lines":["“Alden begins where I usually end,” Aldric says. “He asks what attachment itself is doing to the mind. I usually ask what the attached person is owed. Both questions are useful.”","Aldric smiles. “He can sit silently for an hour without appearing uncomfortable. I can stand guard silently for an hour. We each suspect the other is somehow doing the easier version.”","“Detachment can prevent selfishness,” Aldric says. “So can commitment. Either can also become a respectable word for fear if you are not careful.”","“Alden reminds me that devotion does not have to sound like an oath,” Aldric says. “I suspect I remind him that sometimes a promise benefits from being said aloud.”"]},
		{"id":"vigil_stories","label":"Tell me something about the Silver Vigil that isn’t about vows.","priority":24,"cooldown_days":4,"max_uses":4,"familiarity":35,"lines":["Aldric thinks. “My first winter patrol, I spent three hours tracking what I was certain was a wounded traveller. It was a goat with a blanket caught on its horns. The goat was not grateful for rescue.”","“The Vigil has a hymn for dawn departures,” Aldric says. “Forty-seven verses. Nobody has sung all forty-seven since a prior threatened to assign latrine duty to the next person who tried.”","Aldric’s mouth twitches. “I once lost a formal theological debate to a nine-year-old girl at Saint Orra’s because she asked why an omniscient god needed us to report anything in prayer. I still do not have a better answer than I did then.”","“My shield was stolen during initiation,” Aldric says. “Traditional prank. I found it hanging over the refectory door with flowers painted around the Vigil sun. They made me keep the flowers for a month.”"]},
		{"id":"shared_burden","label":"Are you getting any better at letting other people help?","priority":36,"cooldown_days":6,"requires_arc":"aldric","lines":["Aldric grimaces. “Intellectually? Yes. In practice I still discover I have volunteered for three watches and the heaviest pack before anyone notices.”","“Ask me after I manage to watch somebody else carry a responsibility badly without immediately taking it away from them,” Aldric says.","“I am trying,” Aldric says. “Unfortunately, knowing one has a martyrdom problem does not immediately make martyrdom less efficient.”"]},
		{"id":"lich_response","label":"What do you think I’ve become?","priority":110,"cooldown_days":3,"reactive":"lich","lines":["Aldric takes his time. “Someone I care about who chose a form of undeath I was taught to oppose. Neither half of that sentence cancels the other.”","“I will judge what you do,” Aldric says. “I will also not pretend the method by which you gained this power is morally irrelevant simply because I know your name.”","Aldric meets your eyes. “Immortality does not reduce your obligations. If anything, it removes one of the excuses mortals use for postponing them.”"]}
	]
}

static func topics_for_companion(simulation: WorldSimulation, companion_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if simulation == null or simulation.campaign_journal == null:
		return result
	var id := _canonical_id(companion_id)
	var pool: Array = TOPICS.get(id, [])
	if pool.is_empty() or not _is_in_party(simulation, id):
		return result
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	var relationship := relationships.snapshot(id) if relationships != null else {}
	var now := simulation.clock.world_seconds
	var history := _state_for(simulation)
	var companion_history: Dictionary = history.get(id, {})
	for topic_value in pool:
		var topic: Dictionary = topic_value
		var topic_id := String(topic.id)
		var uses := int(companion_history.get(topic_id, {}).get("uses", 0))
		var last_at := float(companion_history.get(topic_id, {}).get("last_at", -1.0))
		if int(topic.get("max_uses", 0)) > 0 and uses >= int(topic.max_uses):
			continue
		if last_at >= 0.0 and now - last_at < float(topic.get("cooldown_days", 0.0)) * DAY:
			continue
		if float(topic.get("familiarity", 0.0)) > float(relationship.get("familiarity", 0.0)):
			continue
		if not String(topic.get("requires_companion", "")).is_empty() and not _is_in_party(simulation, String(topic.requires_companion)):
			continue
		if not String(topic.get("quest", "")).is_empty():
			var quest_state := simulation.campaign_journal.quest_state(String(topic.quest))
			if String(quest_state.get("status", "")) != "completed":
				continue
		if String(topic.get("reactive", "")) == "injury" and not _party_has_injury(simulation):
			continue
		if String(topic.get("reactive", "")) == "lich" and not _player_is_lich(simulation):
			continue
		if String(topic.get("requires_arc", "")) == "aldric":
			var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
			if chain == null or not chain.arc_states.has(ALDRIC):
				continue
		var label := String(topic.label)
		if uses > 0 and topic_id in ["crown_aftermath", "measure_aftermath"]:
			label = "Does knowing the truth feel different now?" if id == WREN else "Has your idea of duty changed?"
		result.append({"id":"companion_evergreen:%s:%s" % [id, topic_id], "label":label, "priority":int(topic.priority), "topic_id":topic_id, "companion_id":id})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.priority) > int(b.priority))
	return result


static func resolve_topic(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	if simulation == null:
		return {"ok":false,"reason":"missing_simulation"}
	var id := _canonical_id(String(choice.get("companion_id", "")))
	var topic_id := String(choice.get("topic_id", ""))
	if not TOPICS.has(id) or not _is_in_party(simulation, id):
		return {"ok":false,"reason":"companion_unavailable"}
	var topic: Dictionary = {}
	for item in TOPICS[id]:
		if String(item.id) == topic_id:
			topic = item
			break
	if topic.is_empty():
		return {"ok":false,"reason":"unknown_topic"}
	var eligible := topics_for_companion(simulation, id)
	var is_eligible := false
	for item in eligible:
		if String(item.topic_id) == topic_id:
			is_eligible = true
			break
	if not is_eligible:
		return {"ok":false,"reason":"topic_not_eligible"}
	var state := _state_for(simulation)
	var companion_history: Dictionary = state.get(id, {})
	var topic_history: Dictionary = companion_history.get(topic_id, {"uses":0,"last_at":-1.0})
	var uses := int(topic_history.get("uses", 0))
	var lines: Array = topic.get("lines", [])
	if lines.is_empty():
		return {"ok":false,"reason":"missing_authored_lines"}
	var line_index := _line_index_for(id, topic_id, relationship_for(simulation, id), uses, lines.size())
	var text := String(lines[line_index])
	topic_history["uses"] = uses + 1
	topic_history["last_at"] = simulation.clock.world_seconds
	companion_history[topic_id] = topic_history
	state[id] = companion_history
	simulation.set_meta(STATE_META_KEY, state)
	return {"ok":true,"speaker":_display_name(id),"text":text,"topic_id":topic_id,"uses":uses + 1}


static func to_dict(simulation: WorldSimulation) -> Dictionary:
	return _state_for(simulation).duplicate(true)


static func restore(simulation: WorldSimulation, saved: Dictionary) -> void:
	if simulation != null:
		simulation.set_meta(STATE_META_KEY, saved.duplicate(true))


static func _state_for(simulation: WorldSimulation) -> Dictionary:
	if simulation == null:
		return {}
	if not simulation.has_meta(STATE_META_KEY):
		simulation.set_meta(STATE_META_KEY, {})
	var value: Variant = simulation.get_meta(STATE_META_KEY)
	return value if value is Dictionary else {}


static func _canonical_id(value: String) -> String:
	var id := value.trim_prefix("companion_")
	if id == "aldric" or id == "ser_aldric":
		return ALDRIC
	return id


static func _is_in_party(simulation: WorldSimulation, id: String) -> bool:
	for value in simulation.get_party_member_ids():
		if _canonical_id(String(value)) == id:
			return true
	return false


static func _party_has_injury(simulation: WorldSimulation) -> bool:
	for value in simulation.get_party_member_ids():
		var character := simulation.get_character(String(value))
		if character != null and character.max_health > 0 and float(character.health) / float(character.max_health) < 0.45:
			return true
	return false


static func relationship_for(simulation: WorldSimulation, id: String) -> Dictionary:
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	return relationships.snapshot(id) if relationships != null else {}


static func _line_index_for(id: String, topic_id: String, relationship: Dictionary, uses: int, line_count: int) -> int:
	if topic_id == "relationship_checkin" and line_count >= 5:
		if float(relationship.get("romantic_bond", 0.0)) >= 50.0:
			return 4
		if float(relationship.get("friendship", 0.0)) >= 55.0:
			return 2 + (uses % 2)
		return uses % 2
	return mini(uses, line_count - 1)


static func _player_is_lich(simulation: WorldSimulation) -> bool:
	if bool(simulation.get_meta("player_is_lich", false)):
		return true
	var player := simulation.get_character("player")
	return player != null and (player.tags.has("lich") or player.tags.has("undead_lich"))


static func _display_name(id: String) -> String:
	return "Wren Talbot" if id == WREN else "Ser Aldric Thorne"
