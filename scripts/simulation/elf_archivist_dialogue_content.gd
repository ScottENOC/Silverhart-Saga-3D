class_name ElfArchivistDialogueContent
extends RefCounted
## Source-faithful, state-free dialogue for Loremaster Faelan.
## The map stream owns the actor's Sil'thandriel placement; this module only
## supplies the conversation once the stable character ID is interactable.

const NPC_ID := "loremaster_faelan_elf_male"
const DIALOGUE_ID := "elf_archivist"

const OPENING_TEXT := "The Silverleaf Archive holds what the Court remembers and the rest of the world forgot — the old wars with the Deepholds, the long peace after, and why the woodcutters at Silverhart's border still test the Queen's patience. Ask, if you like; I've time enough."
const DEEPHOLDS_TEXT := "Old rivals turned older friends. The mountain and the wood share more border than either likes to admit — but the King and the Queen have kept peace longer than either of their thrones stood alone."


static func dialogue_for_npc(npc_id: String) -> Dictionary:
	if npc_id not in [NPC_ID, DIALOGUE_ID, "loremaster_faelan"]:
		return {}
	return {
		"speaker": "Loremaster Faelan",
		"text": OPENING_TEXT,
		"choices": [
			{"id": "elf_archivist_deepholds", "label": "Tell me of the Deepholds.", "text": ""},
			{"id": "elf_archivist_leave", "label": "I should go.", "text": "", "kind": "leave"}
		]
	}


static func resolve_choice(choice_id: String) -> Dictionary:
	match choice_id:
		"elf_archivist_deepholds":
			return {
				"handled": true,
				"ok": true,
				"dialogue": {
					"speaker": "Loremaster Faelan",
					"text": DEEPHOLDS_TEXT,
					"choices": [{"id": "elf_archivist_thanks", "label": "Good to know.", "text": "", "kind": "leave"}]
				}
			}
		"elf_archivist_leave", "elf_archivist_thanks":
			return {"handled": true, "ok": true, "dialogue": {}}
		_:
			return {"handled": false, "ok": false, "reason": "unknown_choice"}
