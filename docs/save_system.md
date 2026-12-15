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
and Load game slot pickers. Manual slots require a filename and confirmation before
replacement. The load picker offers deletion of manual saves, quick saves and autosaves;
deletion removes the primary file, recovery backup and temporary file.
Autosaves are attempted every five minutes of real play while outside combat and
dialogue. A starting autosave is created when a new campaign first enters the tavern.

Saves are currently blocked during combat and unresolved reactions. This avoids
pretending that the combat scheduler and in-flight action contexts are fully serialised.

## Ironman mode

Character creation can enable Ironman for a new campaign. Ironman forces all manual
and quick-save requests into one dedicated `ironman_run` slot, disables rotating
autosaves, prevents deletion of the active run, and returns to the main menu after a
successful save. True death of the main character ends the run, removes its save and
writes a persistent ended-run marker so it cannot be resumed. Starting a fresh
Ironman campaign clears the previous ended-run marker. Arena entry forces Ironman
rules regardless of the requested toggle.

The main-menu load picker can display an existing Ironman run; the saved player
profile restores the mode when that run is loaded. Companions dying does not end the
run. Ordinary unconsciousness does not end the run; the existing CharacterState
true-death transition is authoritative.

## Snapshot contract

The version-2 campaign snapshot enforces a shared typed contract across the Hollow
Tankard adapter and `CampaignSimulationSnapshotBuilder`. It stores:
- The complete player character-creator profile (the recipe, not a baked mesh).
- CharacterState changes keyed by stable character ID.
- Full records for characters created after the initial baseline.
- Complete inventory and equipped-item records, including stable item instance IDs,
  catalogue style/visual IDs, garment fit sliders, fabric/material and colour
  selections, opacity and per-region appearance recipes.
- NPC appearance parameter overrides relative to their authored params profile.
- Party membership and active party member.
- World clock and campaign journal state.
- Persistent non-companion NPC relationship state (approval, familiarity, trust,
  friendship, authored romance/attraction where permitted, keyed conversation/event
  memory and bounded history), synchronised with campaign NPC standing.
- Household ownership, furniture, resident assignments, resident roles/duties and
  preferred activities, plus the steward meal preparation limits and ready-meal count.
  Resident routines are derived from the saved world clock and these authored inputs.
- Explicit mutable gameplay map-cell overrides, keyed by active floor and axial
  coordinate. Deterministic/authored terrain is regenerated and only changed cell
  properties are reapplied.
- All nine adapter-owned Hollowmere flags, including opening-quest, farm-wolf,
  wilderness-spawn and Rowan roaming state.
- Camera zoom and rotation.
- Cumulative real-world campaign playtime across loaded sessions.

Static world geometry, NPC definitions, authored loadouts and base appearance profiles
remain in the shipped game data. CharacterState diffs are merged over those definitions
when loading. Equipped garments are also plain item data: fitted appearance parameters
are restored with the CharacterState, then the presentation layer reconstructs the
garment. Runtime-generated meshes and prebaked skinned mesh instances are deliberately
not embedded in saves. Wren's standard bra uses its body-hash/fit-signature-validated
prebake; other fitted garments regenerate through the live Ara generator when no
matching prebake exists. Ironman uses the same item-state and reconstruction path.

## Restoration ownership

Save storage and campaign-state restoration are deliberately separate responsibilities:
- `SaveManager` validates slots, writes/reads versioned envelopes, manages backups
  and rotates autosaves.
- `CampaignSimulationSnapshotRestorer` applies the plain-data campaign snapshot to
  the authoritative `WorldSimulation` (characters, party, clock, journal,
  relationships, camp, dwellings, buildings, resources, mutable world objects and
  multi-story state).
- The world adapter retains presentation and scene work: actor recreation and
  appearance, world flags, camera state, UI refresh and camp/world presentation
  synchronisation.

This boundary keeps save-file mechanics out of campaign rules and prevents the world
scene from becoming the owner of simulation persistence semantics.

## Current limitations / next integration work

This is an actively enforced persistence contract, but it is not proof that every
mutable value in every campaign service has been inventoried. In particular:
- Door state (open/closed/locked/broken, health and access rules) is captured by
  `BuildingRegistry`; ground-loot item instances, quantities, positions and expiry are
  captured by `WorldLootSystem`. Both are restored into the authoritative simulation.
- Searchable containers and durable physical objects now have a shared stable-ID state
  contract in `CampaignWorldObjectState`. Authored multi-story storage chests register
  their initial item instances; open state, remaining contents, health and destruction
  are serialised with the campaign snapshot. The state API supports item transfer into
  character inventory and damage tracking. The player-facing container interaction/
  loot UI and physical destruction presentation are not yet wired to this API.
- Mutable map-cell overrides now have a shared persistence contract through
  `HexMapData.set_persistent_cell_state()`. Only explicit changed properties are saved;
  the deterministic terrain grid is not copied into the save. Overrides are reapplied
  to already-loaded cells and future chunks. Existing transient mutations such as the
  campfire blocker and door passability continue to be owned by their camp/door systems
  rather than duplicated as generic cell overrides.
- Gatherable resource depletion/regrowth state is captured through the resource system's
  changed-node dictionary.
- Saved campaign-created NPC and registered creature presentation actors are recreated
  after load. Unregistered ambient wildlife nodes and unsupported modded creature models
  remain outside this generic restoration slice.
- NPC appearance override storage is wired, but there is not yet a general gameplay
  appearance-editing API that writes those overrides.
- The current campaign has no full combat save/restore; saving is deliberately blocked
  during combat and pending reactions.
- Autosaves are time-based for now; additional quest/area transition checkpoints should
  be added as those systems stabilise.
- Format version 2 requires the complete campaign snapshot, typed Hollowmere flags,
  player profile, location, camera, playtime and canonical party metadata. Format-version-1
  saves are deliberately rejected while the save system is being rebuilt; no compatibility
  migration is maintained.
- Save writes reject incomplete snapshots before replacing an existing slot. Loads
  validate the snapshot before handing it to the world, and the world adapter blocks
  entry into a partially restored campaign when restoration fails. Preflight reduces
  partial application risk but is not a universal rollback transaction for unexpected
  failures during final application.

## Validation checklist

Run the project with Godot 4.7.2 and verify:
1. F5 creates or replaces the quick save and F9 restores it.
2. Manual slots save, list, load and protect against accidental overwrite.
3. Autosaves rotate and appear in the load list.
4. Character position, health, attributes, skills, inventory, equipment and party
   membership survive a reload. Wren's standard bra retains its item identity, fit,
   fabric, colour and regional appearance, and reattaches from its prebake;
   runtime-generated garments regenerate from their restored item data.
5. Quest decisions/objectives, reputation and world time survive a reload; unknown
   quest IDs fail closed.
6. Player appearance reconstructs identically from the saved creator profile.
7. Corrupt, missing and newer-version saves fail cleanly without destroying another slot.
8. Saves are unavailable during combat and pending reactions.
9. Named manual saves retain their entered display name and can be deleted from the
   load picker.
10. Ironman exposes exactly one save, disables autosaves and deletion, returns to the
    main menu after saving, and cannot load after main-character true death.
11. Arena mode always forces Ironman rules.
12. Open a source-authored storage chest, transfer an item, save/reload, and confirm the
    item remains removed; damage a durable object and confirm its health/destruction
    state remains changed after reload.
13. A persistent map-cell override survives reload and is applied again when its terrain
    chunk is loaded later.
14. Household resident assignments and their daytime/overnight schedule selection
    survive reload.

## Persistence ownership register

See [Save-state ownership register](save_state_ownership_register.md). It is the living
inventory of mutable campaign state, save/restore ownership, classification, known gaps
and required validation. The initial code-backed audit identified warning-and-reset
restore paths that must be closed before the system can honestly claim complete
persistence. Update the register in the same pull request as any new persistent state
owner or serialised field.
