# Campaign save system

## Current implementation

The campaign save service is an autoload (SaveManager) and writes to user://saves/.
It uses Godot's binary FileAccess.store_var() / get_var() format with object decoding
disabled. Each save is a versioned data envelope containing metadata and a plain-data
snapshot. Save writes go to a temporary file first; the previous file is retained as a
.bak while the replacement is committed.

Available slots:
- Eight named manual slots (slot_01 through slot_08); the player enters a display filename when saving.
- One quick-save slot (quicksave).
- Three rotating autosave slots (autosave_01 through autosave_03).

F5 writes the quick save. F9 immediately loads it. The in-game Menu exposes Save game
and Load game slot pickers. Manual slots require a filename and confirmation before replacement. The load picker offers deletion of manual saves, quick saves and autosaves; deletion removes the primary file, recovery backup and temporary file.
Autosaves are attempted every five minutes of real play while outside combat and
dialogue. A starting autosave is created when a new campaign first enters the tavern.

Saves are currently blocked during combat and unresolved reactions. This avoids
pretending that the combat scheduler and in-flight action contexts are fully serialised.

## Ironman mode\n\nCharacter creation can enable Ironman for a new campaign. Ironman forces all manual and quick-save requests into one dedicated `ironman_run` slot, disables rotating autosaves, prevents deletion of the active run, and returns to the main menu after a successful save. True death of the main character ends the run, removes its save and writes a persistent ended-run marker so it cannot be resumed. Starting a fresh Ironman campaign clears the previous ended-run marker. Arena entry forces Ironman rules regardless of the requested toggle.\n\nThe main-menu load picker can display an existing Ironman run; the saved player profile restores the mode when that run is loaded. Companions dying does not end the run. Ordinary unconsciousness does not end the run; the existing CharacterState true-death transition is authoritative.\n\n## Snapshot contract

The version-2 campaign snapshot has one enforced contract across the Hollow Tankard world adapter and `CampaignSimulationSnapshotBuilder`. Required data is type-checked before writing and before restoration. It includes:
- The complete player character-creator profile (the recipe, not a baked mesh).
- CharacterState changes keyed by stable character ID.
- Full records for characters created after the initial baseline.
- NPC appearance parameter overrides relative to their authored params profile.
- Party membership and active party member.
- World clock and campaign journal state.
- Persistent non-companion NPC relationship state (approval, familiarity, trust, friendship, authored romance/attraction where permitted, keyed conversation/event memory and bounded history), synchronised with campaign NPC standing.
- All nine adapter-owned Hollowmere world flags, including opening-quest, farm-wolf, wilderness-spawn and Rowan roaming state.
- Camera zoom and rotation.
- Cumulative real-world campaign playtime across loaded sessions.

Static world geometry, NPC definitions, authored loadouts and base appearance profiles
remain in the shipped game data. CharacterState diffs are merged over those definitions
when loading. The player's appearance is regenerated from the saved profile by the
existing Ara character pipeline; generated meshes are not embedded in the save.


## Restoration ownership

Save storage and campaign-state restoration are deliberately separate responsibilities:
- `SaveManager` validates slots, writes/reads versioned envelopes, manages backups and rotates autosaves.
- `CampaignSimulationSnapshotRestorer` applies the plain-data campaign snapshot to the authoritative `WorldSimulation` (characters, party, clock, journal, relationships, camp, dwellings, buildings, resources, mutable world objects and multi-story state).
- The world adapter retains presentation and scene work: actor recreation and appearance, world flags, camera state, UI refresh and camp/world presentation synchronisation.

This boundary keeps save-file mechanics out of campaign rules and prevents the world scene from becoming the owner of simulation persistence semantics.

## Current limitations / next integration work

This is an actively enforced persistence contract, but it is not yet proof that every mutable value in every campaign service has been inventoried. In particular:
- Door state (open/closed/locked/broken, health and access rules) is captured by
  `BuildingRegistry`; ground-loot item instances, quantities, positions and expiry are
  captured by `WorldLootSystem`. Both are restored into the authoritative simulation.
- Searchable containers and durable physical objects now have a shared stable-ID state contract in `CampaignWorldObjectState`. Authored multi-story storage chests register their initial item instances; open state, remaining contents, health and destruction are serialised with the campaign snapshot. The state API supports item transfer into character inventory and damage tracking. The player-facing container interaction/loot UI and physical destruction presentation are not yet wired to this API.
- Arbitrary mutable map-cell changes are still not part of a shared persistence contract.
- Gatherable resource depletion/regrowth state is captured through the resource system's changed-node dictionary.
- Dynamic actors created after world startup are recorded as character data, but their
  presentation actors are not yet generically respawned on load.
- NPC appearance override storage is wired, but there is not yet a general gameplay
  appearance-editing API that writes those overrides.
- The current campaign has no full combat save/restore; saving is deliberately blocked
  during combat and pending reactions.
- Autosaves are time-based for now; additional quest/area transition checkpoints should
  be added as those systems stabilise.
- Format version 2 requires the complete campaign and adapter schema, including typed world flags, camera state, player profile, location, playtime and canonical party metadata. Format-version-1 saves are intentionally rejected while the save system is being rebuilt; no compatibility migration is maintained.
- Restoration preflights character records, party references, weather, loot, camp, dwellings, bonds, world objects, multi-story record shapes, persistent NPC relationships and companion runtime on detached candidate state before applying the live campaign. Character/party and known subsystem parse failures therefore fail before those changes are committed. This is not yet a universal rollback transaction for unexpected failures during the final application phase.

## Validation checklist

Run the project with Godot 4.7.2 and verify:
1. F5 creates or replaces the quick save and F9 restores it.\n9. Named manual saves retain their entered display name and can be deleted from the load picker.\n10. Ironman exposes exactly one save, disables autosaves and deletion, returns to the main menu after saving, and cannot load after main-character true death.\n11. Arena mode always forces Ironman rules.
2. Manual slots save, list, load and protect against accidental overwrite.
3. Autosaves rotate and appear in the load list.
12. Open a source-authored storage chest, transfer an item, save/reload, and confirm the item remains removed; damage a durable object and confirm its health/destruction state remains changed after reload.
4. Character position, health, attributes, skills, inventory, equipment and party
   membership survive a reload.
5. Quest decisions/objectives, reputation and world time survive a reload.
6. Player appearance reconstructs identically from the saved creator profile.
7. Incomplete, malformed, corrupt and unsupported-version saves fail cleanly without destroying another slot; a failed campaign restore blocks entry into the partially restored session.
8. Saves are unavailable during combat and pending reactions.