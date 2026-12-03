class_name ProceduralNpcIdentityFactory
extends RefCounted
## Creates stable personal identities for generated residents.
## Occupations are returned as titles and are never used as character names.

const NAME_BANKS := {
	"human": {
		"male": ["Alden", "Bram", "Corin", "Darian", "Edric", "Garran", "Harlan", "Jory", "Leoric", "Marek", "Orrin", "Perrin", "Ronan", "Tomas", "Willem", "Yorick"],
		"female": ["Alys", "Brina", "Celia", "Elowen", "Fara", "Helena", "Ilyra", "Jessa", "Liora", "Maren", "Nella", "Orla", "Reva", "Talia", "Vera", "Ysabet"],
		"surnames": ["Ashford", "Briar", "Caldwell", "Dunmere", "Fairchild", "Greymark", "Harrow", "Ironwood", "Kestrel", "Lark", "Marlowe", "Northam", "Redfern", "Thorne", "Venn", "Wells"]
	},
	"dwarf": {
		"male": ["Borin", "Dorrik", "Durin", "Faldric", "Grom", "Haldor", "Keld", "Mardin", "Orsik", "Rurik", "Thrain", "Torven", "Ulfar", "Varric", "Wulfric", "Yorim"],
		"female": ["Brenna", "Dagna", "Edda", "Fenna", "Gilda", "Hilda", "Inga", "Kelda", "Mira", "Orla", "Runa", "Sella", "Thora", "Una", "Vigdis", "Ylva"],
		"surnames": ["Anvilhand", "Barrelborn", "Bronzebeard", "Deepdelve", "Emberforge", "Flintward", "Granitefist", "Ironfoot", "Oakenshield", "Stonebrook", "Stonehelm", "Underbough", "Coppervein", "Hammerfall", "Strongale", "Goldmantle"]
	},
	"elf": {
		"male": ["Aelar", "Cael", "Eryndor", "Faelar", "Ithil", "Laerion", "Maelor", "Nim", "Orophin", "Sael", "Theren", "Vaelis", "Aerendil", "Calad", "Eldrin", "Sylvar"],
		"female": ["Aerin", "Althaea", "Cala", "Elaria", "Faenya", "Illyra", "Lethiel", "Liriel", "Maerwen", "Nimue", "Saelith", "Thalia", "Vaena", "Yavanna", "Aelwen", "Syliel"],
		"surnames": ["Brightleaf", "Dawnwhisper", "Evenstar", "Frostbloom", "Glenwatch", "Greensong", "Lunaris", "Moonbrook", "Silverbranch", "Starweave", "Sunward", "Thornweald", "Willowmere", "Windrunner", "Duskwhisper", "Fernvale"]
	},
	"goblin": {
		"male": ["Bik", "Dreg", "Fik", "Giz", "Krik", "Mog", "Nip", "Ruk", "Snik", "Tik", "Vek", "Zib", "Grik", "Krag", "Mik", "Yip"],
		"female": ["Bix", "Diz", "Fiz", "Grix", "Ixa", "Kixi", "Miz", "Nix", "Pippa", "Rixa", "Sizzi", "Tika", "Vixi", "Zaxa", "Zixi", "Yazza"],
		"surnames": ["Bogwhistle", "Copperscrap", "Dirtgrin", "Fangpick", "Greasepot", "Muckfoot", "Rattlecap", "Rustsnout", "Sootfinger", "Thistlebit", "Tinkertoe", "Wormchewer", "Ashbelly", "Crankshaft", "Mudlark", "Scraptooth"]
	},
	"orc": {
		"male": ["Azog", "Brug", "Drok", "Gor", "Karg", "Morg", "Ragash", "Thok", "Urz", "Varg", "Zor", "Grash", "Kroth", "Muzg", "Rukhan", "Torag"],
		"female": ["Asha", "Borga", "Draka", "Ghara", "Korga", "Morga", "Rasha", "Shura", "Urzha", "Varka", "Zura", "Brakka", "Dura", "Grisha", "Khasha", "Thura"],
		"surnames": ["Blacktusk", "Bloodscar", "Bonebreaker", "Crowbane", "Doomfang", "Grimjaw", "Ironhide", "Redhand", "Skullsplitter", "Stormcaller", "Thornmaw", "Wargrin", "Ashfang", "Boulderfist", "Deepgash", "Wolfscar"]
	},
	"undead": {
		"male": ["Alaric", "Cassian", "Dorian", "Erasmus", "Lucan", "Malrec", "Morian", "Severin", "Silas", "Veyr", "Wystan", "Zorath", "Amon", "Bastian", "Corvus", "Othric"],
		"female": ["Aurelia", "Carmilla", "Eveline", "Isolde", "Lenore", "Mirelle", "Morwen", "Ophelia", "Ravena", "Selene", "Seraphine", "Vesper", "Belladonna", "Elvira", "Lilith", "Thessaly"],
		"surnames": ["Ashenveil", "Blackthorn", "Coldwater", "Dreadmoor", "Gravesend", "Holloway", "Mournfall", "Nightbrook", "Palegrave", "Ravenscar", "Stillwater", "Wraithborne", "Duskmere", "Fallow", "Greywake", "Umber"]
	}
}


static func create_identity(
	settlement_id: String,
	sequence: int,
	race: String,
	gender: String,
	role: String = "",
	existing_ids: Array = [],
	existing_names: Array = []
) -> Dictionary:
	var settlement := settlement_id.strip_edges().to_lower()
	var normalized_race := race.strip_edges().to_lower()
	var normalized_gender := gender.strip_edges().to_lower()
	if settlement.is_empty() or sequence < 1:
		return {"ok": false, "reason": "invalid_settlement_or_sequence"}
	if not NAME_BANKS.has(normalized_race):
		return {"ok": false, "reason": "unsupported_race", "race": normalized_race}
	if normalized_gender not in ["male", "female"]:
		return {"ok": false, "reason": "unsupported_gender", "gender": normalized_gender}

	var character_id := "generated_%s_resident_%06d" % [settlement, sequence]
	if existing_ids.has(character_id):
		return {"ok": false, "reason": "duplicate_character_id", "character_id": character_id}

	var bank: Dictionary = NAME_BANKS[normalized_race]
	var first_names: Array = bank[normalized_gender]
	var surnames: Array = bank["surnames"]
	var combination_count := first_names.size() * surnames.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = abs(hash("%s:%d:%s:%s" % [settlement, sequence, normalized_race, normalized_gender]))
	var first_start := rng.randi_range(0, first_names.size() - 1)
	var surname_start := rng.randi_range(0, surnames.size() - 1)
	var occupied: Dictionary = {}
	for existing_name in existing_names:
		occupied[_normalise_name(String(existing_name))] = true

	for attempt in range(combination_count):
		var first_index := (first_start + attempt) % first_names.size()
		var surname_index := (surname_start + int(attempt / first_names.size())) % surnames.size()
		var personal_name := "%s %s" % [first_names[first_index], surnames[surname_index]]
		if occupied.has(_normalise_name(personal_name)):
			continue
		return {
			"ok": true,
			"id": character_id,
			"name": personal_name,
			"title": role.strip_edges(),
			"race": normalized_race,
			"gender": normalized_gender,
			"identity_seed": int(hash(character_id)),
			"source": "procedural"
		}
	return {"ok": false, "reason": "name_bank_exhausted", "race": normalized_race}


static func _normalise_name(value: String) -> String:
	var result := value.to_lower().strip_edges()
	for character in [" ", "-", "'", ".", ","]:
		result = result.replace(character, "")
	return result
