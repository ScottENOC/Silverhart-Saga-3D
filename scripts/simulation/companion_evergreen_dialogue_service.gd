class_name CompanionEvergreenDialogueService
extends RefCounted
## Source-authored conversation-memory topics. Eligibility and use history are
## campaign-time based; quest services remain authoritative for outcomes.

const STATE_META_KEY := "companion_evergreen_dialogue_state"
const RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const PERSONALITY_KNOWLEDGE := preload("res://scripts/simulation/companion_personality_knowledge_service.gd")
const WREN := "wren_talbot"
const ALDRIC := "ser_aldric_thorne"
const DAY := 86400.0

const TOPICS := {
	"wren_talbot": [
		{"id":"crown_aftermath","label":"How are you feeling about your parents now?","priority":95,"cooldown_days":4,"max_uses":2,"quest":"wren_crown_quiet_hand","resolution_lines":{"public_truth":"Wren rubs at the edge of her journal. “I thought hearing the Crown admit it would feel bigger. Trumpets, maybe. Mostly I feel tired. But Mum and Dad are names again, not a line somebody hid in a transport account. I’ll take that.”","sworn_truth":"“Vane said it out loud,” Wren says. “No clever code. No ‘witness settlement’. Mum and Dad. Murdered, then hidden because admitting it was inconvenient.” She exhales. “That matters more than I expected.”","wren_chose":"Wren gives you a crooked look. “You know the bit I keep coming back to? You could have told me what justice was supposed to look like. You didn’t. You made me choose what happened to my own dead.”","buried_for_stability":"Wren is quiet for long enough that the silence becomes uncomfortable. “I understand the argument. Grain moved. People ate. And apparently that was enough to make Mum and Dad administratively inconvenient.”"},"followup_arc":{"trait":"security","threshold":30,"high":"“I used to think losing somebody meant they’d left you,” Wren says. “Stupid when you say it plainly. Mum and Dad didn’t leave. They were taken. I’m trying to stop treating every goodbye like proof I wasn’t worth staying for.”","low":"Wren stares ahead. “Knowing they didn’t leave should make this easier. It does, a bit. My head knows the difference. The rest of me is taking longer to catch up.”"},"lines":["Wren looks down at her hands. “At least we know the whole shape of it now. Venn killed them. Other people decided the truth was too expensive.”"]},
		{"id":"injury_check","label":"You keep looking everyone over. What is it?","priority":75,"cooldown_days":1,"reactive":"injury","lines":["“Counting,” Wren says. “Who’s limping, who’s pretending not to limp, who needs a potion and who needs five minutes without somebody shouting ‘we should press on’.”","Wren points at the worst-looking member of the party. “That. That is why I’m staring. Heroes are apparently allergic to admitting they’re bleeding.”","“Nobody gets to die because stopping for an hour felt inefficient,” Wren says. “I’ve had enough stupid losses for one lifetime.”"]},
		{"id":"relationship_checkin","label":"How are we doing?","priority":55,"cooldown_days":7,"familiarity":50,"friendship_fallback":50,"relationship_variants":{"early":["Wren shrugs. “We’re alright, aren’t we? Still learning which bits of you are habits and which bits are warning signs.”","“You’re less mysterious than when we started,” Wren says. “Not necessarily better. Just less mysterious.”"],"friend":["“You’re annoyingly easy to have around,” Wren says. “That is friendship, apparently. Nobody warned me.”","Wren grins. “At some point you stopped being the person I was travelling with and became the person I save stories for. Horrifying.”","“If we survive all this, you’re still buying the first round,” Wren says. “Friendship has rules.”"],"romantic_secure":["Wren smiles without looking at you. “You know what’s new? Missing you when you walk ten paces away without immediately inventing a tragedy to explain it. Very mature of me.”","“I’m getting better at wanting you here without needing you here,” Wren says. “That sounded less romantic out loud. I mean it as a good thing.”","Wren nudges your shoulder. “Still choosing me?” She catches herself and snorts. “No, don’t answer that like it’s a test. Old habit.”"],"romantic_insecure":["“Sometimes I still check whether you’re angry before I’ve even worked out if anything happened,” Wren admits. “I know that’s mine to unlearn. Just… be patient when you can.”","Wren twists a loose thread around one finger. “I’m trying very hard not to turn loving somebody into a full-time attempt to stop them leaving.”","“If I get clingy, tell me,” Wren says. “Not cruelly. I will absolutely be unbearable about it. But tell me.”"]},"lines":["Wren shrugs. “We’re alright, aren’t we? Still learning which bits of you are habits and which bits are warning signs.”"]},
		{"id":"hollowmere","label":"Do you miss Hollowmere?","priority":35,"cooldown_days":5,"source_any":{"quests":["hollowmere_ironbond_shakedown","goblin_threat","goblin_problem"],"world_flags":["hollowmere_event_fired"]},"lines":["“Course I do,” Wren says. “Not every minute. Sometimes I miss Garrick’s stew and then remember Garrick’s stew.”","“I miss knowing which floorboard creaks outside the Tankard kitchen,” Wren says. “Tiny useless things. That’s mostly what home is, I think.”","Wren smiles. “I miss Hollowmere most when somewhere else starts feeling familiar. Like my brain thinks there’s only supposed to be room for one place.”","“I’ll go back,” Wren says. “That’s different from saying I have to stay there forever for it to still be home.”"]},
		{"id":"road_smalltalk","label":"How are you finding the road?","priority":18,"cooldown_days":2,"lines":["“Feet hurt. Pack’s too heavy. Saw a bird earlier that looked personally offended by Aldric.” Wren grins. “Good day, really.”","“I’ve learned three things travelling,” Wren says. “Dry socks matter, every inn lies about its beds, and nobody ever packs enough cheese.”","Wren stretches. “I used to think adventurers were constantly doing heroic things. Turns out most of it is walking toward the next heroic thing.”","“Road’s fine,” Wren says. “Ask me again after it rains. I reserve the right to become philosophically opposed to mud.”","“I like waking up somewhere new more than I expected,” Wren says. “Don’t tell anyone. I have a reputation for complaining.”"]},
		{"id":"aldric","label":"What do you make of Aldric?","priority":32,"cooldown_days":6,"requires_companion":"ser_aldric_thorne","quest_variant":{"quest":"aldric_measure_of_oath","lines":["“He’s better since that business with the Vigil,” Wren says. “Still heroic enough to be exhausting, but at least now he knows sharing a burden isn’t the same as dropping it.”","Wren lowers her voice. “Aldric could turn fetching water into a sacred obligation. I think he’s learning he’s allowed to ask somebody else to carry the second bucket.”","“I trust him,” Wren says. “Which is annoying, because he makes being decent look like a full-time administrative position.”"]},"lines":["“He’s solid,” Wren says. “Possibly literally. Have you seen the amount of armour?”","“Aldric worries me when he starts talking about what he owes,” Wren says. “People like him can make a prison out of being good.”","Wren shrugs. “If Aldric says he’ll hold a door, that door is held. Useful quality. Slightly terrifying person to make a promise to.”"]},
		{"id":"mirabel","label":"You and Mirabel still disagree about magic, don’t you?","priority":28,"cooldown_days":6,"max_uses":4,"requires_companion":"mirabel_quill","lines":["“I don’t dislike magic,” Wren says. “I dislike things exploding because somebody said ‘this is probably safe’ with too much enthusiasm. Mirabel understands the distinction. Mostly.”","Wren glances toward Mirabel. “She’s clever enough to make dangerous ideas sound reasonable. I think that’s why I listen when she says something is actually dangerous.”","“We disagree less than we used to,” Wren says. “Apparently ‘magic is terrifying’ and ‘magic is fascinating’ can both be true. Awful compromise.”","Wren grins. “If Mirabel ever says ‘interesting’ in that particular voice, start walking away before you ask what she found.”"]},
		{"id":"old_hollowmere_stories","label":"Tell me something I don’t know about you.","priority":25,"cooldown_days":4,"max_uses":4,"familiarity":40,"lines":["Wren groans. “Fine. I once spent two weeks telling everyone in Hollowmere I could talk to crows. I could not. One crow happened to steal Oskar’s breakfast immediately after I insulted him, and the lie got out of hand.”","“When I was twelve I tried to sleep on the Tankard roof because I’d decided being indoors was childish,” Wren says. “It rained. Garrick left me up there until morning on principle.”","Wren looks embarrassed. “I used to practise heroic speeches behind the mill. Full sword-pointed-at-the-horizon nonsense. If you ever repeat that, I’ll deny everything.”","“Mum taught me cards,” Wren says. “Dad taught me cheating at cards. They disagreed quite strongly about which lesson was more useful.”"]},
		{"id":"lich_tension","label":"You’ve been watching me since the lich ritual.","priority":110,"cooldown_days":3,"reactive":"lich","lines":["“Yes,” Wren says flatly. “Because you changed something enormous about yourself and I’m still working out what parts of you came back with us.”","Wren folds her arms. “I can care about you and still hate what you chose. Apparently I get to contain more than one thought at a time.”","“I’m not going to ask every morning whether you’re still you,” Wren says. “But I am going to notice what you do with forever.”"]}
	],
	"ser_aldric_thorne": [
		{"id":"measure_aftermath","label":"How do you feel about the Vigil’s summons now?","priority":95,"cooldown_days":5,"max_uses":2,"quest":"aldric_measure_of_oath","resolution_lines":{"literal_return":"Aldric rests a hand on the Silver Vigil seal. “I chose the promise as I originally spoke it. I do not regret taking vows seriously. I am less certain that seriousness always requires the narrowest possible reading.”","bounded_service":"“The hospice will have service, and then people trained to continue it,” Aldric says. “A year ago I might have called that compromise. Now I think a promise that only works while one person destroys himself keeping it was badly designed.”","formal_release":"Aldric is quiet before answering. “I asked to be released, and the Order released me. I expected relief to feel like guilt. Mostly it feels like discovering that an honest promise can end honestly.”","aldric_decides":"“You made me choose,” Aldric says. “I resented that for perhaps half a minute.” A small smile. “Then I realised that was the point. It is difficult to call something my vow while demanding someone else decide what it means.”","walk_away":"Aldric’s jaw tightens. “I still think there was an honest way through that did not require pretending the promise meant nothing. I would rather be released from a duty than train myself to stop noticing duties when they become inconvenient.”"},"followup_world_flag_trait":{"flag":"aldric_character_arc","trait":"shared_burden","threshold":15,"high":"“I used to admire the person who could carry the whole burden alone,” Aldric says. “Now I suspect that is sometimes merely pride wearing armour. A duty that survives us needs more than one pair of shoulders.”","low":"“I still have to remind myself that asking for help is not the first step toward abandoning the task,” Aldric says. “Old instincts do not vanish because one conversation was persuasive.”"},"lines":["“I am still thinking about what the Vigil asked of me,” Aldric says. “The answer mattered less than learning to ask what the promise was actually for.”"]},
		{"id":"broken_vigil","label":"Do you still think about the west road?","priority":42,"cooldown_days":7,"max_uses":4,"quest":"aldric_broken_vigil","lines":["“Less often,” Aldric says. “For years I replayed the moment the line failed and supplied six cowards where I lacked six explanations. Knowing the order changed the memory.”","“I was proud of keeping my vow,” Aldric says. “Too proud, perhaps. It made it easy to think anyone who left must be weaker than I was.”","Aldric exhales. “The worst part was not that Ironbond broke faith. It was how eagerly I let anger simplify people I had never bothered to understand.”","“I would still hold the road,” Aldric says. “I would simply ask harder questions about who else promised to hold it with me.”"]},
		{"id":"injury_watch","label":"You’re checking everyone’s wounds again.","priority":72,"cooldown_days":1,"reactive":"injury","lines":["“Yes,” Aldric says. “People become remarkably philosophical about injuries when the alternative is admitting they need bandages.”","Aldric gestures for the worst-injured party member to sit. “Courage is not measured by how efficiently you convert blood into distance travelled.”","“We stop,” Aldric says. “Whatever is chasing us can enjoy the tactical advantage of facing people who are not dying of preventable stupidity.”"]},
		{"id":"relationship_checkin","label":"How are we doing?","priority":52,"cooldown_days":7,"familiarity":45,"friendship_fallback":45,"relationship_variants":{"early":["“We are learning one another,” Aldric says. “I prefer that to assuming familiarity before it is earned.”","Aldric nods once. “No complaint. No grand declaration either. Those tend to be worth more after time has tested them.”"],"friend":["“I trust you,” Aldric says simply. “That sentence has acquired more weight for me than it once had.”","Aldric considers. “We disagree often enough that I am reasonably confident the friendship is real.”","“You are one of the people I would ask to tell me when I am being a fool,” Aldric says. “That is not permission to enjoy it excessively.”"],"romantic":["Aldric meets your eyes. “We are well. And if we are not, I would rather hear an uncomfortable truth from you than preserve harmony by guessing.”","“I do not need reassurance every day,” Aldric says. “I do need honesty when something changes. Those are different things.”","Aldric smiles faintly. “I have discovered that commitment is less like swearing one great vow and more like keeping a hundred small appointments with the same person.”"]},"lines":["“We are learning one another,” Aldric says. “I prefer that to assuming familiarity before it is earned.”"]},
		{"id":"road_discipline","label":"Do you ever actually relax on the road?","priority":18,"cooldown_days":2,"lines":["Aldric looks genuinely puzzled. “I am relaxed.” He is, at that moment, sharpening a sword while checking the camp perimeter.","“Routine is restful,” Aldric says. “Weapon cleaned, watch arranged, pack dry. Chaos requires much more energy.”","Aldric smiles. “I can relax perfectly well. I simply prefer to do it after ensuring none of us will wake to discover the horses gone.”","“I once tried travelling without a morning routine,” Aldric says. “I disliked it so much that I became more disciplined out of spite.”","Aldric considers the question. “Perhaps I should learn a hobby that cannot be described as maintenance.”"]},
		{"id":"wren","label":"What do you make of Wren?","priority":31,"cooldown_days":6,"requires_companion":"wren_talbot","quest_variant":{"quest":"wren_crown_quiet_hand","lines":["“She is stronger now,” Aldric says, then shakes his head. “No. That is unfair. She was strong before. She is less frightened that strength requires holding everything tightly enough that nothing can leave.”","Aldric smiles. “Wren makes irreverence look like a survival skill. I am beginning to suspect it is one.”","“She has a good instinct for the moment principle starts becoming an excuse,” Aldric says. “Usually expressed with significantly more swearing than the Vigil used in its manuals.”"]},"lines":["“Quick mind. Quicker mouth,” Aldric says. “And more loyalty than she knows what to do with.”","Aldric glances toward Wren. “She jokes when something matters too much. I pray when something matters too much. I am not convinced mine is inherently more sophisticated.”","“I trust her in a fight,” Aldric says. “Outside one, I trust her to tell me exactly what she thinks of my decisions. Repeatedly.”"]},
		{"id":"alden","label":"You and Alden have very different kinds of faith.","priority":28,"cooldown_days":7,"max_uses":4,"requires_companion":"brother_alden","lines":["“Alden begins where I usually end,” Aldric says. “He asks what attachment itself is doing to the mind. I usually ask what the attached person is owed. Both questions are useful.”","Aldric smiles. “He can sit silently for an hour without appearing uncomfortable. I can stand guard silently for an hour. We each suspect the other is somehow doing the easier version.”","“Detachment can prevent selfishness,” Aldric says. “So can commitment. Either can also become a respectable word for fear if you are not careful.”","“Alden reminds me that devotion does not have to sound like an oath,” Aldric says. “I suspect I remind him that sometimes a promise benefits from being said aloud.”"]},
		{"id":"vigil_stories","label":"Tell me something about the Silver Vigil that isn’t about vows.","priority":24,"cooldown_days":4,"max_uses":4,"familiarity":35,"lines":["Aldric thinks. “My first winter patrol, I spent three hours tracking what I was certain was a wounded traveller. It was a goat with a blanket caught on its horns. The goat was not grateful for rescue.”","“The Vigil has a hymn for dawn departures,” Aldric says. “Forty-seven verses. Nobody has sung all forty-seven since a prior threatened to assign latrine duty to the next person who tried.”","Aldric’s mouth twitches. “I once lost a formal theological debate to a nine-year-old girl at Saint Orra’s because she asked why an omniscient god needed us to report anything in prayer. I still do not have a better answer than I did then.”","“My shield was stolen during initiation,” Aldric says. “Traditional prank. I found it hanging over the refectory door with flowers painted around the Vigil sun. They made me keep the flowers for a month.”"]},
		{"id":"shared_burden","label":"Are you getting any better at letting other people help?","priority":36,"cooldown_days":6,"requires_world_flag_dictionary":"aldric_character_arc","arc_variants":{"trait":"shared_burden","threshold":15,"high":["Aldric nods. “Yes. I still notice the impulse to take the heaviest part automatically. Now I sometimes ask whether doing so actually helps, or merely lets me feel indispensable.”","“Delegation,” Aldric says solemnly. “A miraculous discipline in which other competent people perform tasks and the world inexplicably continues.”","“Better,” Aldric says. “Not perfect. I have begun to understand that being needed and being useful are not identical.”"],"low":["Aldric grimaces. “Intellectually? Yes. In practice I still discover I have volunteered for three watches and the heaviest pack before anyone notices.”","“Ask me after I manage to watch somebody else carry a responsibility badly without immediately taking it away from them,” Aldric says.","“I am trying,” Aldric says. “Unfortunately, knowing one has a martyrdom problem does not immediately make martyrdom less efficient.”"]}},
		{"id":"lich_response","label":"What do you think I’ve become?","priority":110,"cooldown_days":3,"reactive":"lich","lines":["Aldric takes his time. “Someone I care about who chose a form of undeath I was taught to oppose. Neither half of that sentence cancels the other.”","“I will judge what you do,” Aldric says. “I will also not pretend the method by which you gained this power is morally irrelevant simply because I know your name.”","Aldric meets your eyes. “Immortality does not reduce your obligations. If anything, it removes one of the excuses mortals use for postponing them.”"]}
	],

	"mirabel_quill": [
		{"id":"concordance_aftermath","label":"Are you satisfied with what we did with the Concordance?","priority":95,"cooldown_days":5,"max_uses":2,"quest":"mirabel_unquiet_concordance","resolution_lines":{"preserve_open":"Mirabel taps two fingers against her pack. “Satisfied is too neat a word. I still think knowledge survives scrutiny better than prohibition. I also hear Thessaly’s voice every time I imagine some idiot copying the dangerous pages without the warnings.”","preserve_sealed":"“More satisfied than I expected,” Mirabel admits. “The knowledge exists, the warnings exist, and access requires somebody to stop and ask why the restriction is there. I used to think every locked archive was merely a challenge issued by an unimaginative librarian.”","destroy_appendix":"Mirabel grimaces. “I still hate that we destroyed knowledge. I also know exactly why we did it. Apparently adulthood is accumulating decisions you can defend without ever learning to enjoy them.”","experiment":"Mirabel’s expression turns intent. “The troublesome part is that it worked. Failure would have made restraint easy. Successful dangerous knowledge is much better at flattering the person holding it.”"},"followup_arc":{"trait":"restraint","threshold":15,"high":"“I have become annoyingly fond of context,” Mirabel says. “Not secrecy for its own sake. Just the idea that knowing how to do something and having a reason to do it are separate achievements.”","low":"Mirabel smiles. “I remain suspicious of people who solve dangerous knowledge by making sure only they are allowed to know it. That is not restraint. That is a monopoly with moral vocabulary.”"},"lines":["“I still think about the Concordance,” Mirabel says. “Mostly because there was no answer that let us remain innocent and informed at the same time.”"]},
		{"id":"relationship_checkin","label":"And us? Still enjoying the experiment?","friendship_fallback":45,"priority":52,"cooldown_days":7,"familiarity":42,"relationship_variants":{"early":["“Functional,” Mirabel says. “You have not stolen my books, censored my notes or become unbearably earnest about destiny. Strong start.”","Mirabel considers you. “I know enough to be curious about the rest. Do not look smug; curiosity is not yet a character reference.”"],"friend":["“You have become one of the people I can hand an unfinished thought to,” Mirabel says. “That is either friendship or catastrophic loss of scholarly standards.”","Mirabel grins. “Still friends. Despite your persistent habit of having opinions about my research. Very resilient relationship.”","“I have stopped mentally calculating how quickly I could leave the party if everyone became tedious,” Mirabel says. “Mostly.”"],"romantic":["Mirabel smiles. “Alarmingly well. I keep making plans three days ahead and discovering you have somehow appeared in them without being formally invited.”","“I still reserve the right to leave places,” Mirabel says. “The novelty is that I no longer assume leaving people is the same kind of freedom.”","Mirabel leans against you. “I like that nobody had to promise forever before tomorrow became worth choosing.”"]},"lines":["“Functional,” Mirabel says. “You have not stolen my books, censored my notes or become unbearably earnest about destiny. Strong start.”","Mirabel grins. “Still friends. Despite your persistent habit of having opinions about my research. Very resilient relationship.”","“You have become one of the people I can hand an unfinished thought to,” Mirabel says. “That is either friendship or catastrophic loss of scholarly standards.”","Mirabel smiles. “Alarmingly well. I keep making plans three days ahead and discovering you have somehow appeared in them without being formally invited.”"]},
		{"id":"road_smalltalk","label":"You’re unusually quiet. What are you thinking about?","priority":18,"cooldown_days":2,"lines":["“Whether carrying six books counts as travelling light if four of them are small,” Mirabel says. “I have decided yes.”","Mirabel squints at the horizon. “Every road promises novelty and then spends six hours being mostly road. There is a lesson in there somewhere.”","“I like camps,” Mirabel says. “Nobody owns the room, everyone knows they are leaving, and yet people still bother making tea. Very civilised.”","Mirabel holds up a page covered in notes. “I have improved travelling enormously by doing research during the boring parts. The horse disagrees.”","“I used to measure a good journey by how much distance I put behind me,” Mirabel says. “I am beginning to suspect that was a suspiciously convenient metric.”"]},
		{"id":"thessaly","label":"What do you really think of Thessaly?","priority":30,"cooldown_days":7,"max_uses":4,"source_any":{"completed_quests":["mirabel_unquiet_concordance"],"world_flags":["campaign2_court_wizard_present"]},"lines":["“Thessaly is what happens when a very clever person survives long enough to acquire filing procedures,” Mirabel says. “I mean that with considerably more respect than she would believe.”","“She irritates me because her restrictions are sometimes defensible,” Mirabel says. “It is much easier to rebel against a fool.”","Mirabel smiles thinly. “Thessaly thinks I confuse access with wisdom. I think she occasionally confuses responsibility with control. Unfortunately, we are both right often enough to keep talking.”","“If Thessaly ever gives me unrestricted archive access, check her for enchantment,” Mirabel says. “Or me. One of us will clearly have suffered a personality-altering event.”"]},
		{"id":"wren","label":"Wren makes you laugh more than you admit.","priority":27,"cooldown_days":6,"requires_companion":"wren_talbot","lines":["Mirabel looks offended. “I admit it perfectly freely. I merely object to rewarding her every time.”","“Wren’s scepticism is useful,” Mirabel says. “If I cannot explain an idea without making it sound like I plan to explode the campsite, perhaps the explanation requires work.”","Mirabel glances toward Wren. “She thinks I am too comfortable with dangerous things. I think she is too comfortable pretending fear is merely common sense. We improve each other’s arguments.”","“She once asked whether a magical echo could complain about being studied,” Mirabel says. “Annoyingly, that became a much better ethical question than the one I had been asking.”"]},
		{"id":"old_stories","label":"Tell me about one of the places you left.","priority":24,"cooldown_days":4,"max_uses":4,"familiarity":35,"lines":["“A river academy south of here,” Mirabel says. “Excellent library, terrible wine, headmaster convinced all useful magic had already been categorised. I left after proving him wrong in three separate and admittedly petty ways.”","“I spent one winter cataloguing a dead hedge-wizard’s house,” Mirabel says. “Ninety percent rubbish, nine percent recipes, one percent genuinely dangerous mirror. Best odds I had encountered all year.”","Mirabel smiles. “There was a village where everyone thought I was a famous elven scholar with the same surname. I corrected them twice. On the third free dinner I decided accuracy had reasonable limits.”","“Once I stayed somewhere six months,” Mirabel says. “I told myself it was because the archive was exceptional. The archive was exceptional. So were the people. Guess which part I refused to write in my notes.”"]},
		{"id":"lich_response","label":"You’ve been taking notes about me.","priority":110,"cooldown_days":3,"reactive":"lich","lines":["“Of course I am,” Mirabel says. “You have become an unprecedented source of first-hand data and a person I care about. Those facts are having a vicious argument in my head.”","Mirabel closes her notebook. “I refuse to turn you into a specimen. I also refuse to pretend what happened is not fascinating. You may need to help me keep those promises compatible.”","“The frightening thing is not that lichdom works,” Mirabel says. “Lots of terrible ideas work. The frightening thing is how quickly success starts trying to make its own justification.”"]},
	],
	"fenn_oakheart": [
		{"id":"boundary_aftermath","label":"Do you still think we chose correctly at the marsh?","priority":95,"cooldown_days":5,"max_uses":2,"quest":"fenn_living_boundary","resolution_lines":{"preserve_marsh":"Fenn nods slowly. “I still think the marsh deserved to live. I also think it was too easy to say that while Mac carried most of the cost. Those two thoughts do not cancel each other.”","drain_marsh":"“I still miss what the marsh was becoming,” Fenn says. “But making a decision I regret parts of is different from pretending there was a painless one available.”","managed_spillway":"Fenn smiles. “The spillway still feels right. Not because compromise is automatically wise. Because we understood what the water was doing and accepted responsibility for continuing to manage what we changed.”","compensate_preserve":"“Keeping the marsh while helping Mac absorb the loss was expensive,” Fenn says. “That may be why I trust the answer. Principles are suspiciously easy when someone else receives the invoice.”"},"followup_arc":{"trait":"stewardship","threshold":10,"high":"“I used to think intervention was evidence we had already failed,” Fenn says. “Now I think sometimes refusing to intervene is simply another intervention with cleaner hands.”","low":"“I am still wary of fixing every living system that makes us uncomfortable,” Fenn says. “Knowing we can manage something does not mean it belongs under management.”"},"lines":["“The marsh taught me there is no untouched choice once people and land are already changing each other,” Fenn says."]},
		{"id":"relationship_checkin","label":"How are we doing?","friendship_fallback":45,"priority":50,"cooldown_days":7,"familiarity":42,"relationship_variants":{"early":["“Promising,” Fenn says. “You listen more often than most people who carry weapons for a living.”","Fenn shrugs. “We are still learning where the other person bends and where they break. That takes time.”"],"friend":["“Easy,” Fenn says. “Not shallow. Just easy. There are not many people I can be quiet beside without wondering if I should fill it.”","Fenn grins. “Friends. Which means I am morally entitled to point out when you are being ridiculous.”","“You’ve become part of how I think through things,” Fenn says. “Nessa would probably call that community. I am trying not to make it sound alarming.”"],"romantic":["Fenn smiles. “Good. Close without making a cage of it. I was hoping love could feel like that.”","“I like that choosing you today does not require pretending tomorrow belongs to either of us,” Fenn says. “Makes today feel more honest.”","Fenn brushes his hand against yours. “Still here because I want to be. I hope that answer keeps being enough.”"]},"lines":["“Promising,” Fenn says. “You listen more often than most people who carry weapons for a living.”","“Easy,” Fenn says. “Not shallow. Just easy. There are not many people I can be quiet beside without wondering if I should fill it.”","Fenn grins. “Friends. Which means I am morally entitled to point out when you are being ridiculous.”","Fenn smiles. “Good. Close without making a cage of it. I was hoping love could feel like that.”"]},
		{"id":"injury_check","label":"You’re hovering. Who are you worried about?","priority":70,"cooldown_days":1,"reactive":"injury","lines":["“All of you,” Fenn says. “Some injuries heal better if the injured person stops insisting walking is medicinal.”","Fenn points toward the nearest patch of shade. “Sit. Eat. Drink. The forest has survived several hours without your supervision and will probably manage another.”","“Pain is information,” Fenn says. “So is exhaustion. You lot are remarkably committed to treating both as unsolicited advice.”"]},
		{"id":"nessa","label":"Do you still hear Nessa in your head when you make a decision?","priority":32,"cooldown_days":7,"quest_present":"fenn_living_boundary","followup_arc":{"trait":"independence","threshold":10,"high":["Fenn laughs. “Constantly. The difference is I no longer mistake hearing her voice for owing it the final word.”","“I argue with imaginary Nessa much more efficiently than real Nessa,” Fenn says. “Real Nessa asks follow-up questions.”","Fenn smiles. “She taught me how to look. She did not ask me to spend my life seeing exactly what she sees.”"],"low":["Fenn glances away. “More than I would like. She was right about enough things that disagreeing still feels suspiciously like making an error.”","“Sometimes I make a choice and immediately wonder how Nessa would have made it better,” Fenn admits. “I am working on asking what I think before I ask what she would think.”","“The grove gave me a language for the world,” Fenn says. “Finding my own voice in it is slower than learning the words.”"]},"lines":["Fenn laughs. “Constantly. The difference is I no longer mistake hearing her voice for owing it the final word.”","“I argue with imaginary Nessa much more efficiently than real Nessa,” Fenn says. “Real Nessa asks follow-up questions.”","Fenn smiles. “She taught me how to look. She did not ask me to spend my life seeing exactly what she sees.”"]},
		{"id":"road_nature","label":"What have you noticed today?","priority":18,"cooldown_days":2,"lines":["Fenn thinks for a moment. “Three kinds of bird arguing over the same hedge, fox tracks from before dawn, and somebody in this party stepped on wild mint without noticing.”","“The road is drier than the ground beside it by half a day,” Fenn says. “Useful if it rains tonight. Also there is a beetle on your pack.”","Fenn smiles. “You learn a place faster by asking what eats here than by asking who rules it.”","“Wind shifted an hour ago,” Fenn says. “No revelation. I just like that the world is always doing things whether or not they become quests.”","“There are mushrooms under that fallen log,” Fenn says. “Edible ones. Before you ask, yes, I am certain. Mostly.”"]},
		{"id":"grove_stories","label":"Tell me something embarrassing about growing up in the grove.","priority":24,"cooldown_days":4,"max_uses":4,"familiarity":35,"lines":["Fenn groans. “I once spent an afternoon protecting a rare ground nest from everyone in the grove. It was Nessa’s abandoned lunch wrapped in leaves.”","“At thirteen I decided shoes were an artificial separation from the earth,” Fenn says. “Three days later I discovered thistles and revised my theology.”","Fenn smiles sheepishly. “I tried to befriend every fox near the grove by leaving food out. I successfully befriended several rats and one extremely confident badger.”","“Nessa once asked me to prune a sick branch,” Fenn says. “I gave her a twenty-minute argument about respecting natural decline. The branch fell on my shelter that night.”"]},
		{"id":"aelwen_accord","label":"What did you make of Aelwen’s forest dispute?","priority":34,"cooldown_days":7,"max_uses":3,"quest":"aelwen_living_accord","lines":["“I liked that nobody pretended roots moving across a boundary stone meant the treaty moved with them,” Fenn says. “Living borders still need honest agreements between people.”","Fenn scratches his chin. “Aelwen and Seraphine were arguing about trees, but mostly they were arguing about whether need creates permission. It does not. It can create a reason to ask again.”","“The interesting part is maintenance,” Fenn says. “A good accord is not the piece of paper. It is the people still checking the markers after everyone who signed it is tired of the subject.”"]}
	],
	"reyna_fletcher": [
		{"id":"empty_blind_aftermath","label":"Do you still think about Tamsin and the trackers?","priority":95,"cooldown_days":5,"max_uses":2,"quest":"reyna_empty_blind","resolution_lines":{"turn_in":"Reyna nods. “Yes. Mostly because I still do not know whether bringing them in was mercy or simply the least dishonest option. Coercion explained what they did. It did not make the leaked patrols unhappen.”","witness_deal":"“Tamsin is alive, talking, and useful,” Reyna says. “And the Watch had to accept that a witness can be compromised without becoming worthless. I will take that result.”","double_agent":"Reyna grimaces. “I still think the double-agent plan could work. I also know exactly how much of it depends on three frightened people staying brave while everyone else gets plausible deniability.”","disappear":"“I helped people I cared about vanish instead of making the system prove it could treat them fairly,” Reyna says. “I can defend that. I am less sure I should feel proud of needing to.”"},"followup_arc":{"trait":"interdependence","threshold":10,"high":"“I am getting better at telling the difference between being capable alone and needing to be alone,” Reyna says. “The first is useful. The second can turn into vanity surprisingly fast.”","low":"Reyna shrugs. “I still trust myself first. Maybe that is habit. Maybe experience. The trick is not pretending the distinction never matters.”"},"lines":["“I still think about the trackers,” Reyna says. “Mostly because there was no clean category for what they became.”"]},
		{"id":"relationship_checkin","label":"How are we doing?","friendship_fallback":45,"priority":51,"cooldown_days":7,"familiarity":42,"relationship_variants":{"early":["“Fine,” Reyna says. “You do your job, I do mine, and neither of us has made the other regret the arrangement.”","Reyna studies you. “Ask me after we have both had a reason to disappoint each other and chose not to.”"],"friend":["“You are on the short list of people I trust to cover an angle I cannot see,” Reyna says. “That is practically poetry from me.”","Reyna grins. “Friends. Which means if your plan is stupid I am obligated to tell you before helping anyway.”","“I like having someone I do not need to impress,” Reyna says. “Turns out competence is less tiring when it is not a performance.”"],"romantic":["Reyna smiles. “Good. Serious where it matters, free where it does not. I never wanted love to become another word for surveillance.”","“I choose you,” Reyna says. “That is a statement about me, not a deed to your person.”","Reyna nudges you. “Still us. Still honest. Those are the two parts I actually care about.”"]},"lines":["“Fine,” Reyna says. “You do your job, I do mine, and neither of us has made the other regret the arrangement.”","“You are on the short list of people I trust to cover an angle I cannot see,” Reyna says. “That is practically poetry from me.”","Reyna grins. “Friends. Which means if your plan is stupid I am obligated to tell you before helping anyway.”","Reyna smiles. “Good. Serious where it matters, free where it does not. I never wanted love to become another word for surveillance.”"]},
		{"id":"injury_check","label":"You’re counting arrows and bandages at the same time.","priority":72,"cooldown_days":1,"reactive":"injury","lines":["“Because both run out,” Reyna says. “Sit down before I add patience to the list.”","Reyna looks over the party. “Half of you are hurt and the other half are about to become hurt carrying the first half. We stop.”","“A clean retreat is a skill,” Reyna says. “So is resting before retreat becomes the only skill still available.”"]},
		{"id":"northwatch","label":"Do you miss working the border alone?","priority":28,"cooldown_days":6,"source_any":{"quests":["eyes_on_border","reyna_empty_blind"],"world_flags":["campaign2_northwatch_center_unlocked"]},"followup_arc":{"trait":"interdependence","threshold":10,"high":["“Parts of it,” Reyna says. “Mostly the silence. Not the part where every mistake became mine because I refused to let anybody stand close enough to share it.”","Reyna shrugs. “Solo tracking is clean. Real problems rarely are. I am making peace with the inconvenience of other competent people.”","“I still like a lone blind,” Reyna says. “I just no longer confuse preferring solitude with proving I need nobody.”"],"low":["“Yes,” Reyna says immediately. “One set of tracks, one judgement, nobody whispering at the wrong moment.” She pauses. “There were disadvantages too.”","“Working alone means never wondering whether someone else will fail you,” Reyna says. “It also means nobody is there when you fail yourself. I am aware of the arithmetic.”","Reyna looks north. “Sometimes I miss knowing exactly whose mistake every mistake would be.”"]},"lines":["“Parts of it,” Reyna says. “Mostly the silence. Not the part where every mistake became mine because I refused to let anybody stand close enough to share it.”","Reyna shrugs. “Solo tracking is clean. Real problems rarely are. I am making peace with the inconvenience of other competent people.”","“I still like a lone blind,” Reyna says. “I just no longer confuse preferring solitude with proving I need nobody.”"]},
		{"id":"wren","label":"You and Wren seem to understand each other.","priority":27,"cooldown_days":6,"requires_companion":"wren_talbot","lines":["Reyna smirks. “We both notice exits. She does it because she worries people will leave. I do it because I prefer knowing how I would.”","“Wren talks more than I do,” Reyna says. “Fortunately, some of it is useful.”","Reyna glances toward Wren. “She is loyal enough to make herself miserable if she is not careful. I recognise the shape of a useful habit turning into a bad one.”","“She is good company,” Reyna says. “Do not tell her I said that without charging for the information.”"]},
		{"id":"hunting_stories","label":"Tell me about a hunt that went wrong.","priority":24,"cooldown_days":4,"max_uses":4,"familiarity":35,"lines":["“Boar hunt,” Reyna says. “I had the wind, the trail and a perfect ridge. Then my boot split. The boar escaped. I walked twelve miles with one foot wrapped in my shirt.”","“Tamsin and I once tracked a supposed wolf for two days,” Reyna says. “Turned out to be three different farm dogs with overlapping bad habits.”","Reyna sighs. “I spent a freezing night in a tree because I misjudged a bear’s patience. The bear was much more committed to the argument than I was.”","“Worst miss of my life?” Reyna thinks. “Rabbit at twenty paces. Clean air, stationary target. Arrow went somewhere I still cannot explain. Tamsin mentioned it for six years.”"]},
		{"id":"institutions","label":"Do you trust the Watch any more than you used to?","priority":34,"cooldown_days":7,"quest_present":"reyna_empty_blind","followup_arc":{"trait":"institutionalTrust","threshold":10,"high":["“Ilsa, sometimes,” Reyna says. “The Watch as an idea? Conditionally. Institutions are people plus procedures. Either part can ruin the other.”","“More than before,” Reyna admits. “Mostly because I have seen one accept information that made its own job messier instead of punishing the messenger for convenience.”","“Trust with records,” Reyna says. “Trust with witnesses. Trust with oversight. Not trust because somebody put on the right badge.”"],"low":["“No,” Reyna says. “I trust particular people inside it. That is not the same thing, and I am not ready to pretend it is.”","“A uniform can coordinate decent people,” Reyna says. “It can also help cowards distribute responsibility until nobody feels responsible.”","Reyna shrugs. “If the Watch wants trust, it can keep behaving in ways that earn it. I am not philosophically opposed to being persuaded.”"]},"lines":["“No,” Reyna says. “I trust particular people inside it. That is not the same thing, and I am not ready to pretend it is.”","“A uniform can coordinate decent people,” Reyna says. “It can also help cowards distribute responsibility until nobody feels responsible.”","Reyna shrugs. “If the Watch wants trust, it can keep behaving in ways that earn it. I am not philosophically opposed to being persuaded.”"]},
	],
	"brother_alden": [
		{"id":"uncounted_aftermath","label":"Do you still think about the Northwatch dead?","priority":95,"cooldown_days":5,"max_uses":2,"quest":"alden_uncounted","resolution_lines":{"restore_names":"Alden nods. “Yes. I used to think insisting on individual names risked mistaking labels for people. I had not considered how easily institutions use the opposite argument to make people disappear.”","quiet_memorial":"“Quiet remembrance still changes the person remembering,” Alden says. “Perhaps that is enough more often than I once believed.”","hunt_missing":"“The missing body demanded urgency,” Alden says. “The other five demanded that urgency not become an excuse to forget them once the danger had a more dramatic shape.”","rites_over_names":"Alden folds his hands. “I still believe the rites mattered more than the inscription. I am less certain that belief excused us from doing both when both were possible.”"},"followup_arc":{"trait":"particularity","threshold":10,"high":"“Universal compassion is a beautiful idea,” Alden says. “I no longer think it is complete if it cannot be interrupted by one particular person needing you to remember their name.”","low":"“I still distrust the ego’s desire to make every bond unique and permanent,” Alden says. “But I am learning that detachment can become abstraction long before it becomes wisdom.”"},"lines":["“I still think about them,” Alden says. “Especially the ease with which a number replaced a set of lives.”"]},
		{"id":"relationship_checkin","label":"What are we to each other, these days?","friendship_fallback":45,"priority":53,"cooldown_days":7,"familiarity":42,"relationship_variants":{"early":["“Companions for now,” Alden says. “There is no need to rush every relationship into a final definition.”","Alden inclines his head. “We are becoming less hypothetical to one another. That seems sufficient progress.”"],"friend":["“Friendship,” Alden says. “The word is ordinary enough that people forget how strange it is to choose responsibility for another person’s wellbeing without law or blood requiring it.”","Alden smiles. “You are one of the people whose absence changes the texture of a room. I think that qualifies as closeness.”","“I trust our silences,” Alden says. “That is rarer than trusting conversation.”"],"romantic":["Alden smiles softly. “People ask whether love without desire feels incomplete. It does not. What I want from you is presence, honesty and the freedom to keep choosing one another.”","“I find myself arranging imagined futures with you still in them,” Alden says. “That remains the clearest description of romance I have found for myself.”","Alden considers. “Close. Committed. Not possessed. I am content with all three statements.”"]},"lines":["“Companions for now,” Alden says. “There is no need to rush every relationship into a final definition.”","“Friendship,” Alden says. “The word is ordinary enough that people forget how strange it is to choose responsibility for another person’s wellbeing without law or blood requiring it.”","Alden smiles. “You are one of the people whose absence changes the texture of a room. I think that qualifies as closeness.”","Alden smiles softly. “People ask whether love without desire feels incomplete. It does not. What I want from you is presence, honesty and the freedom to keep choosing one another.”"]},
		{"id":"injury_check","label":"You’ve gone quiet since the fight.","priority":70,"cooldown_days":1,"reactive":"injury","lines":["“Pain narrows attention,” Alden says. “Sometimes useful. At present I would prefer everyone broaden theirs enough to eat, drink and rest.”","Alden sits beside the most injured party member. “There is no virtue in suffering an injury twice: once from the blow and once from refusing care.”","“Mortality is not improved by pretending not to have a body,” Alden says. “Sit.”"]},
		{"id":"aldric","label":"You and Aldric talk about duty very differently.","priority":29,"cooldown_days":7,"requires_companion":"ser_aldric_thorne","lines":["“Aldric begins with the promise,” Alden says. “I begin with the attachment beneath it. We often arrive at similar duties by opposite roads.”","Alden smiles. “He worries detachment can become an excuse not to care. I worry devotion can become an excuse not to let go. Both accusations have occasionally been deserved.”","“Aldric’s vows give his care a shape,” Alden says. “My discipline tries to stop care becoming possession. I do not think either method has exclusive rights to wisdom.”","Alden glances toward Aldric. “He is very good at carrying burdens. His next lesson may be discovering which burdens become lighter when handed to someone else without becoming less sacred.”"]},
		{"id":"silence","label":"What do you think about when you’re sitting there silently?","priority":18,"cooldown_days":2,"lines":["“Often? Nothing especially profound,” Alden says. “The breath. A sound. An itch I am attempting not to dignify with action.”","“People imagine meditation is an absence of thought,” Alden says. “Mostly it is discovering how many thoughts arrive when nobody has invited them.”","Alden smiles. “Today I was wondering whether Wren has ever completed a meal without telling a story halfway through it.”","“Sometimes I rehearse arguments,” Alden admits. “Contemplative traditions contain rather more imaginary debates than the paintings suggest.”","“Silence is useful because it does not automatically agree with you,” Alden says. “Conversation has people polite enough to make that mistake.”"]},
		{"id":"monastery_stories","label":"Tell me something about the monastery that wasn’t solemn.","priority":24,"cooldown_days":4,"max_uses":4,"familiarity":35,"lines":["Alden smiles. “Brother Caldus once maintained a vow of silence for six months and then broke it by shouting at a goose. Nobody considered the vow spiritually diminished.”","“We had a novice who hid sweetcakes in the meditation hall because he believed nobody would search somewhere dedicated to renunciation,” Alden says. “His reasoning was excellent. His wrapping was noisy.”","“I learned open-palm forms beside a courtyard plum tree,” Alden says. “For three years I blamed my poor balance on the roots. When they paved the courtyard, my balance remained poor.”","Alden’s eyes brighten. “Once a travelling actor convinced half the novices that the abbot had secretly written a romantic play in his youth. The abbot refused to deny it, which made the rumour immortal.”"]},
		{"id":"death_and_necromancy","label":"Has everything with Ashgrave changed how you think about death?","priority":38,"cooldown_days":7,"source_any":{"quests":["necromancer_hunt","necromancer_lichdom"],"world_flags":["lich_phylactery_state"]},"lines":["“It has made me less comfortable with easy slogans,” Alden says. “Accepting death is not the same as refusing medicine. Preserving memory is not preserving a soul. The distinctions matter most where fear wants to erase them.”","“Ashgrave treated impermanence as an engineering defect,” Alden says. “That is a powerful temptation: if loss hurts, perhaps the universe is wrong. I do not think pain grants us that conclusion.”","Alden folds his hands. “The dead are not raw material for the living. Nor are they merely lessons. Sometimes the respectful response to a death is simply to let the fact remain difficult.”"]},
		{"id":"lich_response","label":"Does my becoming a lich change what I am to you?","priority":110,"cooldown_days":3,"reactive":"lich","lines":["Alden is quiet for a long moment. “It changes facts about you. I am unwilling to decide in advance that those facts erase the person with whom I have shared all these days.”","“Impermanence is not merely a sentence imposed on us,” Alden says. “It shapes how we value time and release. You have stepped outside part of that condition. I do not yet know what it will ask of you.”","Alden meets your eyes. “If you become cruel, I will call it cruelty. If you remain compassionate, I will not call compassion false merely because your heart no longer beats. The harder judgement is the one made deed by deed.”"]}
	]

}

static func topics_for_companion(simulation: WorldSimulation, companion_id: String) -> Array[Dictionary]:
	return _topics_for_character(simulation, companion_id, false)


static func topics_for_character(simulation: WorldSimulation, character_id: String) -> Array[Dictionary]:
	return _topics_for_character(simulation, character_id, true)


## Mirrors Hex-crpg's availableTopics default limit and salience ordering while
## leaving topics_for_* as the complete eligible inventory for validation/tools.
static func suggested_topics_for_companion(simulation: WorldSimulation, companion_id: String, limit: int = 4) -> Array[Dictionary]:
	return _suggested_topics_for_character(simulation, companion_id, false, limit)


static func suggested_topics_for_character(simulation: WorldSimulation, character_id: String, limit: int = 4) -> Array[Dictionary]:
	return _suggested_topics_for_character(simulation, character_id, true, limit)


static func _suggested_topics_for_character(simulation: WorldSimulation, character_id: String, allow_world_npc: bool, limit: int) -> Array[Dictionary]:
	var topics := _topics_for_character(simulation, character_id, allow_world_npc)
	var id := _canonical_id(character_id)
	var history := _state_for(simulation)
	var companion_history: Dictionary = history.get(id, {})
	for topic in topics:
		var topic_id := String(topic.get("topic_id", ""))
		var topic_state: Dictionary = companion_history.get(topic_id, {})
		var uses := int(topic_state.get("uses", 0))
		var salience := float(topic.get("priority", 20))
		if uses == 0:
			salience += 15.0
		salience -= minf(18.0, float(uses) * 3.0)
		if bool(topic.get("reactive", false)):
			salience += 10.0
		if bool(topic.get("milestone", false)):
			salience += 18.0
		topic["uses"] = uses
		topic["salience"] = salience
	topics.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_score := float(a.get("salience", 0.0))
		var b_score := float(b.get("salience", 0.0))
		if not is_equal_approx(a_score, b_score):
			return a_score > b_score
		return String(a.get("topic_id", "")) < String(b.get("topic_id", ""))
	)
	return topics.slice(0, mini(maxi(limit, 1), topics.size()))


static func memory_for_companion(simulation: WorldSimulation, companion_id: String) -> Dictionary:
	if simulation == null:
		return {}
	var memory_by_companion: Dictionary = _state_for(simulation).get("_memory", {})
	return memory_by_companion.get(_canonical_id(companion_id), {}).duplicate(true)


static func use_count_for_companion(simulation: WorldSimulation, companion_id: String, topic_id: String) -> int:
	if simulation == null:
		return 0
	var companion_history: Dictionary = _state_for(simulation).get(_canonical_id(companion_id), {})
	var topic_state: Dictionary = companion_history.get(topic_id, {})
	return int(topic_state.get("uses", 0))


static func _record_conversation_memory(simulation: WorldSimulation, companion_id: String, topic_id: String, topic: Dictionary, variant_index: int, use_count: int) -> void:
	var state := _state_for(simulation)
	var memory_by_companion: Dictionary = state.get("_memory", {})
	var memory: Dictionary = memory_by_companion.get(companion_id, {"history": [], "last_meaningful": {}})
	var history: Array = memory.get("history", [])
	var entry := {
		"topic_id": topic_id,
		"subject": String(topic.get("subject", topic.get("label", topic_id))),
		"at": simulation.clock.world_seconds,
		"use": use_count,
		"variant_index": variant_index
	}
	history.append(entry)
	if history.size() > 40:
		history = history.slice(history.size() - 40)
	memory["history"] = history
	memory["last_meaningful"] = entry.duplicate(true)
	memory_by_companion[companion_id] = memory
	state["_memory"] = memory_by_companion
	simulation.set_meta(STATE_META_KEY, state)


static func _topics_for_character(simulation: WorldSimulation, character_id: String, allow_world_npc: bool) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if simulation == null or simulation.campaign_journal == null:
		return result
	var id := _canonical_id(character_id)
	var pool: Array = TOPICS.get(id, [])
	if pool.is_empty() or not _is_available_character(simulation, id, allow_world_npc):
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
		var required_familiarity := float(topic.get("familiarity", 0.0))
		var friendship_fallback := float(topic.get("friendship_fallback", 0.0))
		if float(relationship.get("familiarity", 0.0)) < required_familiarity and float(relationship.get("friendship", 0.0)) < friendship_fallback:
			continue
		if not String(topic.get("requires_companion", "")).is_empty() and not _is_in_party(simulation, String(topic.requires_companion)):
			continue
		if not String(topic.get("quest", "")).is_empty():
			var quest_state := simulation.campaign_journal.quest_state(String(topic.quest))
			if String(quest_state.get("status", "")) != "completed":
				continue
		if not String(topic.get("quest_present", "")).is_empty():
			var present_state := simulation.campaign_journal.quest_state(String(topic.quest_present))
			if present_state.is_empty():
				continue
		var present_any: Array = topic.get("quest_present_any", [])
		if not present_any.is_empty():
			var found_quest := false
			for quest_id_value in present_any:
				if not simulation.campaign_journal.quest_state(String(quest_id_value)).is_empty():
					found_quest = true
					break
			if not found_quest:
				continue
		var source_any: Dictionary = topic.get("source_any", {})
		if not source_any.is_empty():
			var found_source := false
			for quest_id_value in source_any.get("completed_quests", []):
				var completed_state := simulation.campaign_journal.quest_state(String(quest_id_value))
				if String(completed_state.get("status", "")) == "completed":
					found_source = true
					break
			if not found_source:
				for quest_id_value in source_any.get("quests", []):
					if not simulation.campaign_journal.quest_state(String(quest_id_value)).is_empty():
						found_source = true
						break
			if not found_source:
				for world_flag_value in source_any.get("world_flags", []):
					if _world_flag_is_set(simulation.campaign_journal.world_flags.get(String(world_flag_value), false)):
						found_source = true
						break
			if not found_source:
				continue
		if String(topic.get("reactive", "")) == "injury" and not _party_has_injury(simulation):
			continue
		if String(topic.get("reactive", "")) == "lich" and not _player_is_lich(simulation):
			continue
		var required_flag_dictionary := String(topic.get("requires_world_flag_dictionary", ""))
		if not required_flag_dictionary.is_empty():
			var required_value: Variant = simulation.campaign_journal.world_flags.get(required_flag_dictionary, {})
			if not required_value is Dictionary or required_value.is_empty():
				continue
		var label := String(topic.label)
		if uses > 0:
			match topic_id:
				"crown_aftermath":
					label = "Does knowing the truth feel different now?"
				"measure_aftermath":
					label = "Has your idea of duty changed?"
				"concordance_aftermath":
					label = "Do you still think about the Concordance?"
				"boundary_aftermath":
					label = "Has the marsh changed how you think about stewardship?"
				"empty_blind_aftermath":
					label = "Has Tamsin changed how you think about relying on people?"
				"uncounted_aftermath":
					label = "Has “The Uncounted” changed how you think about attachment?"
		var is_milestone := bool(topic.get("milestone", not String(topic.get("quest", "")).is_empty() and not topic.get("resolution_lines", {}).is_empty()))
		result.append({"id":"companion_evergreen:%s:%s" % [id, topic_id], "label":label, "priority":int(topic.priority), "topic_id":topic_id, "companion_id":id, "reactive":not String(topic.get("reactive", "")).is_empty(), "milestone":is_milestone})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.priority) > int(b.priority))
	return result


static func resolve_topic(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	if simulation == null:
		return {"ok":false,"reason":"missing_simulation"}
	var id := _canonical_id(String(choice.get("companion_id", "")))
	var topic_id := String(choice.get("topic_id", ""))
	if not TOPICS.has(id) or not _is_available_character(simulation, id, true):
		return {"ok":false,"reason":"companion_unavailable"}
	var topic: Dictionary = {}
	for item in TOPICS[id]:
		if String(item.id) == topic_id:
			topic = item
			break
	if topic.is_empty():
		return {"ok":false,"reason":"unknown_topic"}
	var eligible := _topics_for_character(simulation, id, true)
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
	var arc_variants: Dictionary = topic.get("arc_variants", {})
	var lines: Array = topic.get("lines", [])
	# Some source-authored topics are entirely trait-driven and intentionally
	# have no neutral line pool. Select their applicable branch before applying
	# the normal use-index logic instead of rejecting the valid topic.
	if lines.is_empty() and not arc_variants.is_empty():
		var initial_arc_value := _arc_trait_value(simulation, id, String(arc_variants.get("trait", "")))
		var initial_arc_variant := "high" if initial_arc_value >= float(arc_variants.get("threshold", 0.0)) else "low"
		lines = arc_variants.get(initial_arc_variant, [])
	if lines.is_empty():
		return {"ok":false,"reason":"missing_authored_lines"}
	var relationship := relationship_for(simulation, id)
	var line_index := _line_index_for(id, topic_id, relationship, uses, lines.size())
	var selected_variant_index := line_index
	var text := String(lines[line_index])
	var relationship_variants: Dictionary = topic.get("relationship_variants", {})
	if topic_id == "relationship_checkin" and not relationship_variants.is_empty():
		var relationship_group := "early"
		var relationship_mode := String(relationship.get("mode", ""))
		var is_romantic := relationship_mode in ["romantic", "asexual_romance", "love_desire_conflict"] or float(relationship.get("romantic_bond", 0.0)) >= 50.0
		if is_romantic:
			relationship_group = "romantic"
			if id == WREN:
				var wren_arc := RUNTIME_STORE.wren_arc_state_for(simulation)
				var security := float(wren_arc.wren.get("security", 0.0)) if wren_arc != null else 0.0
				relationship_group = "romantic_secure" if security >= 30.0 else "romantic_insecure"
		elif float(relationship.get("friendship", 0.0)) >= 55.0:
			relationship_group = "friend"
		var selected_variants: Array = relationship_variants.get(relationship_group, [])
		if not selected_variants.is_empty():
			selected_variant_index = uses % selected_variants.size()
			text = String(selected_variants[selected_variant_index])
	var resolution_lines: Dictionary = topic.get("resolution_lines", {})
	if uses == 0 and not resolution_lines.is_empty() and not String(topic.get("quest", "")).is_empty():
		var quest_state := simulation.campaign_journal.quest_state(String(topic.quest))
		var decisions: Dictionary = quest_state.get("decisions", {})
		var resolution := String(quest_state.get("resolution", decisions.get("resolution", "")))
		if resolution_lines.has(resolution):
			selected_variant_index = -1
			text = String(resolution_lines[resolution])
	var followup_arc: Dictionary = topic.get("followup_arc", {})
	if uses > 0 and not followup_arc.is_empty():
		var trait_value := _arc_trait_value(simulation, id, String(followup_arc.get("trait", "")))
		var variant_key := "high" if trait_value >= float(followup_arc.get("threshold", 0.0)) else "low"
		var selected_followup: Variant = followup_arc.get(variant_key, text)
		if selected_followup is Array and not selected_followup.is_empty():
			selected_variant_index = uses % selected_followup.size()
			text = String(selected_followup[selected_variant_index])
		else:
			selected_variant_index = -1
			text = String(selected_followup)
	var followup_world_flag_trait: Dictionary = topic.get("followup_world_flag_trait", {})
	var followup_flag_id := String(followup_world_flag_trait.get("flag", ""))
	# A missing progression flag means no follow-up branch has been authored yet;
	# do not silently treat it as a zero-valued low-trait outcome and overwrite
	# a resolution-specific first reflection.
	if not followup_world_flag_trait.is_empty() and simulation.campaign_journal.world_flags.has(followup_flag_id):
		var flag_arc: Variant = simulation.campaign_journal.world_flags.get(followup_flag_id, {})
		var flag_trait_id := String(followup_world_flag_trait.get("trait", ""))
		if flag_arc is Dictionary and flag_arc.has(flag_trait_id):
			var flag_trait_value := float(flag_arc.get(flag_trait_id, 0.0))
			var flag_variant := "high" if flag_trait_value >= float(followup_world_flag_trait.get("threshold", 0.0)) else "low"
			selected_variant_index = -1
			text = String(followup_world_flag_trait.get(flag_variant, text))
	if not arc_variants.is_empty():
		var arc_value := _arc_trait_value(simulation, id, String(arc_variants.get("trait", "")))
		var arc_variant := "high" if arc_value >= float(arc_variants.get("threshold", 0.0)) else "low"
		var arc_lines: Array = arc_variants.get(arc_variant, [])
		if not arc_lines.is_empty():
			selected_variant_index = uses % arc_lines.size()
			text = String(arc_lines[selected_variant_index])
	var quest_variant: Dictionary = topic.get("quest_variant", {})
	if not quest_variant.is_empty():
		var variant_quest := simulation.campaign_journal.quest_state(String(quest_variant.get("quest", "")))
		if String(variant_quest.get("status", "")) == "completed":
			var quest_lines: Array = quest_variant.get("lines", [])
			if not quest_lines.is_empty():
				selected_variant_index = uses % quest_lines.size()
				text = String(quest_lines[selected_variant_index])
	topic_history["uses"] = uses + 1
	topic_history["last_at"] = simulation.clock.world_seconds
	topic_history["last_variant"] = selected_variant_index
	companion_history[topic_id] = topic_history
	state[id] = companion_history
	simulation.set_meta(STATE_META_KEY, state)
	_record_conversation_memory(simulation, id, topic_id, topic, selected_variant_index, uses + 1)
	PERSONALITY_KNOWLEDGE.record_evergreen_topic(simulation, id, topic_id, selected_variant_index, uses + 1)
	return {"ok":true,"speaker":_display_name(id),"text":text,"topic_id":topic_id,"character_id":id,"companion_id":id,"uses":uses + 1,"variant_index":selected_variant_index}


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


static func _is_available_character(simulation: WorldSimulation, id: String, allow_world_npc: bool) -> bool:
	if allow_world_npc and id in ["fenn_oakheart", "brother_alden"]:
		var character := simulation.get_character(id)
		return character != null and character.health > 0
	return _is_in_party(simulation, id)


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


static func _arc_trait_value(simulation: WorldSimulation, companion_id: String, trait_id: String) -> float:
	if simulation == null or trait_id.is_empty():
		return 0.0
	if companion_id == WREN:
		var wren_arc := RUNTIME_STORE.wren_arc_state_for(simulation)
		return float(wren_arc.wren.get(trait_id, 0.0)) if wren_arc != null else 0.0
	if companion_id == ALDRIC:
		var aldric_arc: Variant = simulation.campaign_journal.world_flags.get("aldric_character_arc", {})
		return float(aldric_arc.get(trait_id, 0.0)) if aldric_arc is Dictionary else 0.0
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var arc_state: Dictionary = chain.arc_states.get(companion_id, {}) if chain != null else {}
	return float(arc_state.get(trait_id, 0.0))


static func relationship_for(simulation: WorldSimulation, id: String) -> Dictionary:
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	return relationships.interpret_relationship(id) if relationships != null else {}


static func _line_index_for(id: String, topic_id: String, relationship: Dictionary, uses: int, line_count: int) -> int:
	if topic_id == "relationship_checkin" and line_count >= 3:
		if String(relationship.get("mode", "")) in ["romantic", "asexual_romance"] or float(relationship.get("romantic_bond", 0.0)) >= 50.0:
			return line_count - 1
		var early_count := 2 if line_count >= 5 else 1
		if float(relationship.get("friendship", 0.0)) >= 55.0:
			var friend_count := maxi(1, line_count - early_count - 1)
			return early_count + (uses % friend_count)
		return uses % early_count
	return uses % line_count


static func _player_is_lich(simulation: WorldSimulation) -> bool:
	if simulation == null:
		return false
	if simulation.campaign_journal != null and _world_flag_is_set(simulation.campaign_journal.world_flag("player_is_lich", false)):
		return true
	if _world_flag_is_set(simulation.get_meta("player_is_lich", false)):
		return true
	var player := simulation.get_character("player")
	return player != null and (player.tags.has("lich") or player.tags.has("undead_lich"))


static func _world_flag_is_set(value: Variant) -> bool:
	if value is bool:
		return value
	if value is String:
		var normalized := String(value).strip_edges().to_lower()
		return not normalized in ["", "false", "0", "intact", "none", "null"]
	if value is int or value is float:
		return not is_zero_approx(float(value))
	if value is Dictionary or value is Array:
		return not value.is_empty()
	return value != null


static func _display_name(id: String) -> String:
	match id:
		WREN:
			return "Wren Talbot"
		ALDRIC:
			return "Ser Aldric Thorne"
		"mirabel_quill":
			return "Mirabel Quill"
		"fenn_oakheart":
			return "Fenn Oakheart"
		"reyna_fletcher":
			return "Reyna Fletcher"
		"brother_alden":
			return "Brother Alden"
	return "Companion"
