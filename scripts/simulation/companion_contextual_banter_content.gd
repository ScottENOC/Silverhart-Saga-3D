class_name CompanionContextualBanterContent
extends RefCounted
## Full companionContextualBanter.js authored content, shared by all six source companions.

const DISPLAY_TO_ID := {
  "Wren Talbot": "wren_talbot",
  "Ser Aldric Thorne": "ser_aldric_thorne",
  "Mirabel Quill": "mirabel_quill",
  "Fenn Oakheart": "fenn_oakheart",
  "Reyna Fletcher": "reyna_fletcher",
  "Brother Alden": "brother_alden"
}
const ID_TO_DISPLAY := {
	"wren_talbot": "Wren Talbot",
	"ser_aldric_thorne": "Ser Aldric Thorne",
	"mirabel_quill": "Mirabel Quill",
	"fenn_oakheart": "Fenn Oakheart",
	"reyna_fletcher": "Reyna Fletcher",
	"brother_alden": "Brother Alden"
}
const CORE_IDS: Array[String] = [
	"wren_talbot", "ser_aldric_thorne", "mirabel_quill",
	"fenn_oakheart", "reyna_fletcher", "brother_alden"
]
const BASE_WARMTH: Dictionary = {
  "Brother Alden|Fenn Oakheart": 18,
  "Brother Alden|Mirabel Quill": 10,
  "Brother Alden|Reyna Fletcher": 9,
  "Brother Alden|Ser Aldric Thorne": 16,
  "Brother Alden|Wren Talbot": 11,
  "Fenn Oakheart|Mirabel Quill": 12,
  "Fenn Oakheart|Reyna Fletcher": 11,
  "Fenn Oakheart|Ser Aldric Thorne": 4,
  "Fenn Oakheart|Wren Talbot": 15,
  "Mirabel Quill|Reyna Fletcher": 8,
  "Mirabel Quill|Ser Aldric Thorne": -2,
  "Mirabel Quill|Wren Talbot": 13,
  "Reyna Fletcher|Ser Aldric Thorne": 17,
  "Reyna Fletcher|Wren Talbot": 18,
  "Ser Aldric Thorne|Wren Talbot": 7
}
const BANTER: Dictionary = {
  "Ser Aldric Thorne|Wren Talbot": [
    [
      "Wren Talbot",
      "“Do you rehearse looking disapproving, or does it happen naturally?”",
      "Ser Aldric Thorne",
      "“Years of disciplined practice.”"
    ],
    [
      "Ser Aldric Thorne",
      "“There is a difference between confidence and recklessness.”",
      "Wren Talbot",
      "“Yes. Confidence works more often.”"
    ],
    [
      "Wren Talbot",
      "“If you check the perimeter again, I’m naming the next tree after you.”",
      "Ser Aldric Thorne",
      "“Then choose a defensible one.”"
    ]
  ],
  "Mirabel Quill|Wren Talbot": [
    [
      "Mirabel Quill",
      "“I have a hypothesis about why you distrust scholars.”",
      "Wren Talbot",
      "“Is it because they say things like that?”"
    ],
    [
      "Wren Talbot",
      "“Does every book need notes in the margins?”",
      "Mirabel Quill",
      "“No. Some need arguments.”"
    ],
    [
      "Mirabel Quill",
      "“You know, curiosity is not a character flaw.”",
      "Wren Talbot",
      "“Depends what you’re curious about and whether it explodes.”"
    ]
  ],
  "Fenn Oakheart|Wren Talbot": [
    [
      "Fenn Oakheart",
      "“You walk differently once we leave a city.”",
      "Wren Talbot",
      "“I stop expecting someone to charge me for standing still.”"
    ],
    [
      "Wren Talbot",
      "“You really can tell those two birds apart?”",
      "Fenn Oakheart",
      "“Yes.”",
      "Wren Talbot",
      "“Show-off.”"
    ],
    [
      "Fenn Oakheart",
      "“You do not have to fill every silence.”",
      "Wren Talbot",
      "“I know. Some silences are clearly your responsibility.”"
    ]
  ],
  "Reyna Fletcher|Wren Talbot": [
    [
      "Reyna Fletcher",
      "“You missed a footprint.”",
      "Wren Talbot",
      "“I left it for you. Morale.”"
    ],
    [
      "Wren Talbot",
      "“Do you ever stop counting exits?”",
      "Reyna Fletcher",
      "“Do you ever stop noticing who is in charge?”",
      "Wren Talbot",
      "“Fair.”"
    ],
    [
      "Reyna Fletcher",
      "“You’re getting quieter when you move.”",
      "Wren Talbot",
      "“That sounded dangerously like praise.”"
    ]
  ],
  "Brother Alden|Wren Talbot": [
    [
      "Wren Talbot",
      "“If you tell me anger is a passing cloud, I may become weather.”",
      "Brother Alden",
      "“I was going to ask whether you wanted tea.”"
    ],
    [
      "Brother Alden",
      "“You are allowed to rest before you have earned it.”",
      "Wren Talbot",
      "“That sounds suspiciously radical for a monk.”"
    ],
    [
      "Wren Talbot",
      "“You know your calm is occasionally infuriating?”",
      "Brother Alden",
      "“Yes. I try not to become proud of it.”"
    ]
  ],
  "Mirabel Quill|Ser Aldric Thorne": [
    [
      "Mirabel Quill",
      "“Rules are fascinating. Mostly because people reveal themselves by which ones they break.”",
      "Ser Aldric Thorne",
      "“Some of us also reveal ourselves by keeping them.”"
    ],
    [
      "Ser Aldric Thorne",
      "“Must the experiment be conducted here?”",
      "Mirabel Quill",
      "“No. Here is simply where all the equipment is.”"
    ],
    [
      "Mirabel Quill",
      "“You know, caution can become superstition wearing armour.”",
      "Ser Aldric Thorne",
      "“And curiosity can become a casualty report wearing spectacles.”"
    ]
  ],
  "Fenn Oakheart|Ser Aldric Thorne": [
    [
      "Ser Aldric Thorne",
      "“A road would make this journey considerably safer.”",
      "Fenn Oakheart",
      "“For us, perhaps. The forest may disagree.”"
    ],
    [
      "Fenn Oakheart",
      "“You keep asking what a place is for.”",
      "Ser Aldric Thorne",
      "“And you think that is the wrong question?”",
      "Fenn Oakheart",
      "“Incomplete.”"
    ],
    [
      "Ser Aldric Thorne",
      "“I admit the view is worth the climb.”",
      "Fenn Oakheart",
      "“Careful. That sounded almost inefficient.”"
    ]
  ],
  "Reyna Fletcher|Ser Aldric Thorne": [
    [
      "Reyna Fletcher",
      "“Your shield discipline is good.”",
      "Ser Aldric Thorne",
      "“Your praise is alarmingly concise.”"
    ],
    [
      "Ser Aldric Thorne",
      "“You could have signalled before moving.”",
      "Reyna Fletcher",
      "“You saw me move.”",
      "Ser Aldric Thorne",
      "“That is not the same thing.”"
    ],
    [
      "Reyna Fletcher",
      "“You take first watch like it’s a moral obligation.”",
      "Ser Aldric Thorne",
      "“And you take it like you distrust everyone else.”",
      "Reyna Fletcher",
      "“Also correct.”"
    ]
  ],
  "Brother Alden|Ser Aldric Thorne": [
    [
      "Brother Alden",
      "“Duty can be chosen without becoming identity.”",
      "Ser Aldric Thorne",
      "“I am still determining where one ends and the other begins.”"
    ],
    [
      "Ser Aldric Thorne",
      "“You make forgiveness sound deceptively simple.”",
      "Brother Alden",
      "“No. I make resentment sound expensive.”"
    ],
    [
      "Brother Alden",
      "“You may sit down, Aldric.”",
      "Ser Aldric Thorne",
      "“I am sitting.”",
      "Brother Alden",
      "“Internally, then.”"
    ]
  ],
  "Fenn Oakheart|Mirabel Quill": [
    [
      "Mirabel Quill",
      "“If you wrote more of this down, fewer discoveries would die with their discoverers.”",
      "Fenn Oakheart",
      "“If you listened more, fewer things would need writing down.”"
    ],
    [
      "Fenn Oakheart",
      "“You named that mushroom incorrectly.”",
      "Mirabel Quill",
      "“I named it efficiently.”"
    ],
    [
      "Mirabel Quill",
      "“Nature is full of terrible experimental controls.”",
      "Fenn Oakheart",
      "“Nature did not realise it was applying for your approval.”"
    ]
  ],
  "Mirabel Quill|Reyna Fletcher": [
    [
      "Mirabel Quill",
      "“You always sit with your back protected.”",
      "Reyna Fletcher",
      "“And you always sit where the light hits the page. We all have priorities.”"
    ],
    [
      "Reyna Fletcher",
      "“If it glows, don’t touch it.”",
      "Mirabel Quill",
      "“That rule would eliminate most of my profession.”"
    ],
    [
      "Mirabel Quill",
      "“I could enchant your arrows.”",
      "Reyna Fletcher",
      "“Could you enchant them to remain inexpensive?”"
    ]
  ],
  "Brother Alden|Mirabel Quill": [
    [
      "Mirabel Quill",
      "“You have an answer for everything.”",
      "Brother Alden",
      "“Usually I have a question phrased slowly.”"
    ],
    [
      "Brother Alden",
      "“Must knowledge always be useful?”",
      "Mirabel Quill",
      "“Certainly not. Some of the best knowledge is gloriously inconvenient.”"
    ],
    [
      "Mirabel Quill",
      "“You know, for someone devoted to impermanence, you keep excellent notes.”",
      "Brother Alden",
      "“Impermanence is not an argument for poor filing.”"
    ]
  ],
  "Fenn Oakheart|Reyna Fletcher": [
    [
      "Reyna Fletcher",
      "“That trail is faster.”",
      "Fenn Oakheart",
      "“And this one disturbs fewer nests.”",
      "Reyna Fletcher",
      "“Fine. Yours.”"
    ],
    [
      "Fenn Oakheart",
      "“You heard the deer before I did.”",
      "Reyna Fletcher",
      "“I’m going to treasure this confession.”"
    ],
    [
      "Reyna Fletcher",
      "“You dislike traps.”",
      "Fenn Oakheart",
      "“I dislike traps that catch whatever happens to walk there.”"
    ]
  ],
  "Brother Alden|Fenn Oakheart": [
    [
      "Fenn Oakheart",
      "“You call it impermanence. I call it seasons.”",
      "Brother Alden",
      "“I suspect we are arguing over vocabulary rather than truth.”"
    ],
    [
      "Brother Alden",
      "“You are very patient with trees.”",
      "Fenn Oakheart",
      "“They rarely interrupt.”"
    ],
    [
      "Fenn Oakheart",
      "“Do monasteries teach people to sit that still?”",
      "Brother Alden",
      "“No. Benches do.”"
    ]
  ],
  "Brother Alden|Reyna Fletcher": [
    [
      "Reyna Fletcher",
      "“You trust people quickly.”",
      "Brother Alden",
      "“No. I try to meet them without punishing them for people I met before.”"
    ],
    [
      "Brother Alden",
      "“You can rest. I am awake.”",
      "Reyna Fletcher",
      "“That sentence is more convincing from you than most people.”"
    ],
    [
      "Reyna Fletcher",
      "“If I ask what you’re thinking, will I get a sermon?”",
      "Brother Alden",
      "“Only if you are particularly unlucky.”"
    ]
  ]
}
const OPINIONS: Dictionary = {
  "wren_talbot": {
    "ser_aldric_thorne": "“Aldric can be exhausting, but he means what he says. I trust that more than I trust charm.”",
    "mirabel_quill": "“Mirabel is dangerous in the way an unlocked door is dangerous to a curious child. I like her. That may be part of the problem.”",
    "fenn_oakheart": "“Fenn notices things the rest of us trample past. I’m trying to do less trampling.”",
    "reyna_fletcher": "“Reyna watches everything. Oddly, once you get used to it, that makes her easier to relax around.”",
    "brother_alden": "“Alden never seems to need me to perform being all right. I appreciate that more than I tell him.”"
  },
  "ser_aldric_thorne": {
    "wren_talbot": "“Wren challenges authority instinctively. At times that is maddening. At times it is precisely what authority requires.”",
    "mirabel_quill": "“Mirabel treats caution as an opening bid. I respect her mind. I would prefer it came with better brakes.”",
    "fenn_oakheart": "“Fenn reminds me that protecting people and controlling their surroundings are not always the same task.”",
    "reyna_fletcher": "“Reyna is dependable under pressure. She dislikes ceremony, which may be one reason I believe her when she gives her word.”",
    "brother_alden": "“Alden has an irritating habit of asking the question beneath the one I thought I was answering.”"
  },
  "mirabel_quill": {
    "wren_talbot": "“Wren is much more intellectually curious than she wants scholars to know. Please do not tell her I said intellectually.”",
    "ser_aldric_thorne": "“Aldric is a magnificent control group for the proposition that rules can become a personality. I am fond of him despite this.”",
    "fenn_oakheart": "“Fenn knows things no library catalogues properly. I have stopped trying to decide whether that delights or infuriates me.”",
    "reyna_fletcher": "“Reyna pretends observation is purely tactical. It is not. She understands people frighteningly well.”",
    "brother_alden": "“Alden is infuriatingly difficult to shock. Naturally I regard this as a challenge.”"
  },
  "fenn_oakheart": {
    "wren_talbot": "“Wren cares quickly and defends herself by pretending she decided not to. It is not very convincing.”",
    "ser_aldric_thorne": "“Aldric wants to make safe paths through everything. I am trying to teach him that not everything wants to become a path.”",
    "mirabel_quill": "“Mirabel listens to the world like it is about to reveal a secret. She simply needs reminding that secrets are not always invitations.”",
    "reyna_fletcher": "“Reyna knows how to move through a place without demanding it accommodate her. I respect that.”",
    "brother_alden": "“Alden and I disagree about words more often than we disagree about things.”"
  },
  "reyna_fletcher": {
    "wren_talbot": "“Wren spots power games before most people realise a game started. Useful. Also exhausting at dinner.”",
    "ser_aldric_thorne": "“Aldric is predictable in the best sense. When things go bad, you know exactly where he’ll stand.”",
    "mirabel_quill": "“Mirabel sees five possibilities where I see one problem. Sometimes that saves us. Sometimes it creates six problems.”",
    "fenn_oakheart": "“Fenn reads terrain better than most scouts. He just calls half the useful information ‘being polite to the land’.”",
    "brother_alden": "“Alden is calmer than I am and somehow not smug about it. Suspicious, but useful.”"
  },
  "brother_alden": {
    "wren_talbot": "“Wren’s anger is often a form of care that arrived before she had time to make it gentle.”",
    "ser_aldric_thorne": "“Aldric gives duty enormous moral weight. I think he is learning that he himself also has weight.”",
    "mirabel_quill": "“Mirabel’s curiosity is not frivolous. It is one of the ways she loves the world. That does not make every locked door wise to open.”",
    "fenn_oakheart": "“Fenn has little interest in abstraction when a living thing is directly in front of him. This corrects me usefully.”",
    "reyna_fletcher": "“Reyna’s vigilance is care wearing armour. I hope one day she needs the armour less often.”"
  }
}
const CONTEXT: Dictionary = {
  "wren_talbot": {
    "hard_fight": [
      "“That was too close,” Wren says. “I know this is what we do. I’m still allowed to hate how nearly it stopped.”",
      "Wren exhales hard. “Right. Everyone still breathing? Good. I can be angry about the rest later.”"
    ],
    "player_badly_hurt": [
      "Wren’s voice goes flat with worry. “Do not do that to me again.” She grimaces. “Unfair request. I know. I’m keeping it.”",
      "Wren checks your injuries twice. “I had several clever things to say. Apparently fear has stolen all of them.”"
    ],
    "companion_badly_hurt": [
      "Wren watches the injured companion longer than she means to. “I know they’re all right. I’d still like the world to stop proving it can take people.”"
    ],
    "camp_ambush": [
      "Wren sits awake after the camp is secure again. “I object to enemies interrupting sleep. It feels personally rude.”"
    ],
    "first_shared_tent": [
      "Wren looks at the shared shelter, then at you. “We’re treating this as practical unless either of us says otherwise. Agreed?”"
    ],
    "return_home": [
      "Wren grows quieter as the familiar place comes into view. “Funny. You leave somewhere and it keeps existing without asking permission.”"
    ],
    "first_shared_watch": [
      "Wren settles beside you on watch. “All right. You watch the darkness; I’ll watch you pretending not to be tired.”"
    ],
    "rainy_camp": [
      "Wren stares at the rain running off the shelter. “Romantic weather, if your idea of romance is damp socks and smoke in your eyes.”"
    ],
    "relationship_strain": [
      "Wren folds her arms. “I’m not asking you to fix this in one conversation. I am asking you not to make me guess whether you think it matters.”"
    ],
    "reconciliation": [
      "Wren’s smile is cautious but real. “This feels better. Not erased. Better. I think I trust better more than pretending nothing happened.”"
    ]
  },
  "ser_aldric_thorne": {
    "hard_fight": [
      "Aldric checks everyone before himself. “We prevailed. That is not the same as saying we paid nothing for it.”"
    ],
    "player_badly_hurt": [
      "Aldric’s composure is too deliberate. “You frightened me.” After a pause: “I would rather state that plainly than disguise it as tactical criticism.”"
    ],
    "companion_badly_hurt": [
      "Aldric remains near the injured companion. “No one under my protection is a resource to be spent casually. I include our own party in that.”"
    ],
    "camp_ambush": [
      "Aldric resets the perimeter in grim silence. “We will sleep again. But not before I understand how they reached us.”"
    ],
    "first_shared_tent": [
      "Aldric gestures to the shelter. “We can share without making assumptions. Comfort should not require ambiguity.”"
    ],
    "return_home": [
      "Aldric’s posture changes almost imperceptibly. “I had forgotten how quickly old duties return to the body.”"
    ],
    "first_shared_watch": [
      "Aldric takes the shared watch seriously for almost five minutes before admitting, “Company improves it.”"
    ],
    "rainy_camp": [
      "Aldric looks at the rain, then the fire, then the rain again. “I have fought battles with clearer tactical advantages than keeping that flame alive.”"
    ],
    "relationship_strain": [
      "Aldric’s voice is steady. “Commitment does not oblige either of us to call injury harmless. We should name what happened accurately.”"
    ],
    "reconciliation": [
      "Aldric exhales as if setting down weight. “Trust restored is not trust unchanged. Perhaps that makes it more deliberate.”"
    ]
  },
  "mirabel_quill": {
    "hard_fight": [
      "Mirabel stares at her shaking hand as though it belongs to someone else. “Fascinating. Adrenaline remains much less interesting from inside it.”"
    ],
    "player_badly_hurt": [
      "Mirabel’s voice is sharper than usual. “You are not permitted to become a case study in survivable trauma merely because I know healing magic exists.”"
    ],
    "companion_badly_hurt": [
      "Mirabel hovers near the injured companion with badly concealed worry. “I know what the prognosis is. Knowledge is being remarkably unhelpful.”"
    ],
    "camp_ambush": [
      "Mirabel looks offended. “Ambushing a camp is tactically sensible and socially unforgivable.”"
    ],
    "first_shared_tent": [
      "Mirabel peers into the shared shelter. “Good. We can test whether proximity increases snoring, philosophical disclosure, or homicide.”"
    ],
    "return_home": [
      "Mirabel slows, taking the place in. “I remember leaving with a theory about who I was. How inconvenient that evidence accumulated.”"
    ],
    "first_shared_watch": [
      "Mirabel arrives for watch with a notebook. “I have been informed that recording nocturnal phenomena is not the same thing as watching for danger. I can multitask.”"
    ],
    "rainy_camp": [
      "Mirabel holds out a hand to the rain. “Excellent. The universe has invented a way to make every page curl simultaneously.”"
    ],
    "relationship_strain": [
      "Mirabel looks unusually uncertain. “I can analyse this forever if you let me. Unfortunately, understanding the mechanism is not the same as repairing the damage.”"
    ],
    "reconciliation": [
      "Mirabel’s expression softens. “I kept waiting for the moment we would declare the problem solved. This is better. We simply started being honest again.”"
    ]
  },
  "fenn_oakheart": {
    "hard_fight": [
      "Fenn wipes blood from his hands and looks around at the disturbed ground. “Surviving is good. We should still notice what survival cost.”"
    ],
    "player_badly_hurt": [
      "Fenn stays close until your breathing steadies. “I know you can endure pain. That does not make watching it easier.”"
    ],
    "companion_badly_hurt": [
      "Fenn tends the injured companion without fuss. “Living things mend better when someone remains nearby. People pretend they are exceptions.”"
    ],
    "camp_ambush": [
      "Fenn walks the edge of camp, reading the ground. “They came through here. Tomorrow we choose a place that tells us sooner.”"
    ],
    "first_shared_tent": [
      "Fenn makes room without ceremony. “Warmth is warmth. If either of us wants distance, we say so.”"
    ],
    "return_home": [
      "Fenn breathes more deeply as the familiar landscape returns. “Places remember differently from people. Sometimes that is kinder.”"
    ],
    "first_shared_watch": [
      "Fenn sits beside you on watch, listening to the dark. “Most of the night is telling us nothing is wrong. You learn to appreciate that message.”"
    ],
    "rainy_camp": [
      "Fenn seems less offended by the rain than everyone else. “The ground needed it.” He glances at the soaked bedrolls. “We did not.”"
    ],
    "relationship_strain": [
      "Fenn is quiet for a while. “Something damaged does not become healthy because we refuse to touch the wound.”"
    ],
    "reconciliation": [
      "Fenn smiles faintly. “You can tell when a thing starts growing again. Not because the scar disappears. Because something new forms around it.”"
    ]
  },
  "reyna_fletcher": {
    "hard_fight": [
      "Reyna counts heads, arrows and wounds. Only when the numbers settle does she breathe. “Fine. I’m fine. That was still too close.”"
    ],
    "player_badly_hurt": [
      "Reyna crouches beside you. “I saw the hit and had exactly one useful thought: get to you. I dislike having only one useful thought.”"
    ],
    "companion_badly_hurt": [
      "Reyna keeps finding practical reasons to check on the injured companion. “They’re fine. I know. I’m verifying.”"
    ],
    "camp_ambush": [
      "Reyna is already redesigning the watch. “Nobody failed. The plan did. Plans are easier to fix.”"
    ],
    "first_shared_tent": [
      "Reyna eyes the shared shelter. “Clear expectations, adequate blankets, weapons within reach. Romance optional. Survival mandatory.”"
    ],
    "return_home": [
      "Reyna’s eyes move automatically to old sight lines. “I remember every place I once thought I might have to run from.”"
    ],
    "first_shared_watch": [
      "Reyna settles into the shared watch. “If we both hear something, point first and philosophise later.”"
    ],
    "rainy_camp": [
      "Reyna wrings water from a sleeve. “Tracking is easier in rain, they said. Nobody mentioned the tracker also becomes a pond.”"
    ],
    "relationship_strain": [
      "Reyna’s tone is controlled. “I can work with bad news. What I cannot work with is uncertainty about whether you’ll tell me the next piece.”"
    ],
    "reconciliation": [
      "Reyna gives a small nod. “I believe you. That is not the same as forgetting. It is me choosing what to do with what happened.”"
    ]
  },
  "brother_alden": {
    "hard_fight": [
      "Alden sits with the silence after the fight. “Relief deserves attention too. We spend so much time preparing for loss that we forget to notice survival.”"
    ],
    "player_badly_hurt": [
      "Alden takes your hand if you allow it. “I am very glad you are still here. I see no wisdom in pretending I was serene about the alternative.”"
    ],
    "companion_badly_hurt": [
      "Alden remains with the injured companion. “Pain makes time narrow. Company can widen it again.”"
    ],
    "camp_ambush": [
      "Alden helps settle the camp again. “Fear has passed through us. That does not mean we must carry all of it into sleep.”"
    ],
    "first_shared_tent": [
      "Alden smiles. “Shared shelter is allowed to mean only shared shelter. That simplicity is worth protecting.”"
    ],
    "return_home": [
      "Alden looks around with quiet recognition. “Returning is useful. It shows us which parts of the place changed, and which parts of us did.”"
    ],
    "first_shared_watch": [
      "Alden shares the watch in easy silence. Eventually he says, “Wakefulness is less lonely when nobody is trying to fill it.”"
    ],
    "rainy_camp": [
      "Alden listens to rain on the shelter. “This would be meditative if the water were not finding the exact centre of my blanket.”"
    ],
    "relationship_strain": [
      "Alden’s voice is gentle but firm. “Compassion does not require me to deny that I was hurt. I think honesty is kinder than pretending.”"
    ],
    "reconciliation": [
      "Alden smiles. “Forgiveness is often described as release. I think, sometimes, it is simply the decision to be present together again.”"
    ]
  }
}
const ROLLOUT_HOME_KEYWORDS := {
	"wren_talbot": ["hollowmere", "millbrook"],
	"ser_aldric_thorne": ["silverhart", "vigil"],
	"mirabel_quill": ["archive", "library", "academy", "silverhart"],
	"fenn_oakheart": ["grove", "forest", "greenwood", "wildwood"],
	"reyna_fletcher": ["northwatch", "watchpost", "ranger"],
	"brother_alden": ["temple", "monastery", "abbey", "sanctuary"]
}
