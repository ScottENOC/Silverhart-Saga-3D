# Companion evergreen dialogue source inventory

## Source snapshot

Audited against `ScottENOC/Hex-crpg` `main`:

- `wrenAldricEvergreenDialogue.js` — blob `e36b7076a6368cc368664b80fc326de717e93193`
- `otherCompanionEvergreenDialogue.js` — blob `b245ffaeaf24eadfad56e85366b45e1ff1d78788`

These files are conversation-memory topic registries, not ordinary click-to-talk trees and not quest dialogue services. They register authored topics with the shared memory API and install an entry in the NPC dialogue tree. The selector chooses among authored material; it does not generate dialogue.

## Companion coverage

| Companion | Authored topic families |
|---|---|
| Wren Talbot | Crown aftermath; injury check; relationship check-in; Hollowmere; road smalltalk; Aldric; Mirabel/magic; old Hollowmere stories; lich tension |
| Ser Aldric Thorne | Measure of the Oath aftermath; Broken Vigil; injury watch; relationship check-in; road discipline; Wren; Alden/faith; Silver Vigil stories; shared burden; lich response |
| Mirabel Quill | Concordance aftermath; relationship check-in; road smalltalk; Thessaly; Wren; old stories; lich response |
| Fenn Oakheart | Living Boundary aftermath; relationship check-in; injury check; Nessa |
| Reyna Fletcher | Empty Blind aftermath; relationship check-in; injury check; Northwatch; Wren; hunting stories; institutions |
| Brother Alden | Uncounted aftermath; relationship check-in; injury check; Aldric; silence; monastery stories; death and necromancy; lich response |

The source contains three broad kinds of topic:

1. **Milestone follow-ups** — gated on completed quest outcomes and often vary based on the selected resolution and the companion's character-arc state.
2. **Reactive topics** — injuries, lich transformation and other current campaign conditions.
3. **Evergreen topics** — road life, personal history, companion opinions and relationship check-ins, with familiarity thresholds, use limits or long cooldowns.

## Important source behaviour to preserve

- Topic eligibility, priority, cooldown, maximum uses and variant index are separate fields. Do not flatten them into a simple list of permanently available dialogue.
- Milestone topics use the Campaign Journal's recorded quest status and resolution. The selected resolution must remain the source of truth.
- Relationship check-ins distinguish friendship, romance and early familiarity. They must read the existing relationship axes and character-arc state; they must not infer attraction from friendship.
- Companion-opinion topics require the other companion to be present. They should not appear for absent companions.
- Personal-history topics use familiarity gates and finite use limits where authored.
- Injury and lich topics are reactive and should be eligible because the corresponding runtime state is true, not because a user manually selects a debug flag.
- The source's cooldowns are in in-game days. Use campaign world time, not wall-clock time.
- Topic history and cooldowns must survive save/load. A save/load must not reset finite anecdotes or replay a one-time milestone follow-up.
- These topics should be surfaced through Silverhart's existing companion conversation UI and runtime store. Do not introduce another dialogue framework.

## Existing Silverhart coverage and next port boundary

Silverhart already has companion quest dialogue services and Wren's character-arc service. Those are not equivalent to this conversation-memory registry. The source inventory should therefore be ported as a separate content registry and selector, but integrated into the existing `CompanionCampaignDialogueService`, `CompanionCampaignRuntimeStore`, relationship state and dialogue panel.

Recommended implementation order:

1. Wren and Aldric from `wrenAldricEvergreenDialogue.js`, preserving their milestone, reactive and evergreen conditions.
2. Mirabel, Fenn, Reyna and Alden from `otherCompanionEvergreenDialogue.js` as a whole shared source file, rather than extracting individual companion fragments.
3. Add regression coverage for every topic's eligibility, priority, variant progression, cooldown, exhaustion, companion-presence gate and save/load behaviour.
4. Verify that quest milestones do not duplicate the parallel quest-port dialogue. Where a quest service already owns the actual quest conversation, the evergreen topic should remain a later reflection, not replay the quest scene.

## Explicit non-goals

- Do not move quest acceptance, investigation, consultation or resolution logic into the evergreen dialogue selector.
- Do not replace the existing relationship model or create a second affinity meter.
- Do not treat a generic injury reaction as a substitute for companion-specific quest reactivity.
- Do not port the source's browser globals or install-time DOM hooks into Godot.
