# General-purpose character choreography: architecture and audit

**Status:** Architecture proposal; implementation intentionally deferred.  
**Base branch:** `dev`  
**Scope:** A reusable system for authored full-body actions and multi-character scenes, including combat, dance, social interaction, romance, and cutscenes.

## Decision

Build this as a new, general-purpose choreography capability on `dev`, not as an extension of the failed PR #693 foot-placement experiment.

The authoring model must express *intent and timing*. Runtime systems must resolve that intent into coherent character motion, body poses, object handling, and spatial relationships. Combat is one consumer of the system, not its organising abstraction.

The first implementation PR should not attempt to solve every animation problem. It should establish the interfaces and prove one complete, measurable vertical slice before broadening the action library.

## Existing foundation (verified on `dev`)

### Pose direction and authored pose timelines

- `scripts/posing/pose_director.gd` is already a per-character coordinator for head look, torso lean, arm reach, finger grip, pose-layer ordering, shared target registration, limb ownership, and script playback.
- Its own capability report explicitly sets `legs` and `feet` to false. Its modifier chain currently orders torso/look, arm reach, fingers, then the pose-anchor recorder.
- `scripts/posing/pose_script.gd` provides validated, time-stamped data steps, but its verb set is limited to `look_at`, `stop_looking`, `lean`, `reach`, `stop_reach`, `grip`, `release_grip`, and `relax`. It explicitly reports leg/foot requests as unsupported.
- `scripts/posing/pose_applier.gd` applies a solved arm pose by rotating the upper arm, forearm and hand chain. It does not provide a full-body locomotion or balance solver.
- `scripts/posing/goal_sequence.gd` is a useful small timed interaction primitive (reach, press, hold, release) using a contact resolver. It is not a general scene/choreography timeline.
- `PoseTargetRegistry` provides named cross-character spatial targets. This is a useful basis for actor-to-actor references, but the documented anchor set is primarily head, chest and hand/fingertip points.

### Animation playback and retargeting

- `scripts/presentation/ara_character_actor.gd` loads a character's native body GLB and, when available, a shared Ara animation-carrier GLB with its own `AnimationPlayer`.
- The carrier's animations are retargeted onto the character's native skeleton by `scripts/presentation/ara_skeleton_retargeter.gd`; matching bone names and parent relationships are used, and pose deltas are transferred relative to each rig's rest pose.
- This provides an existing clip playback/retargeting foundation. The audit must still establish which clips exist, how they are named and blended, whether root motion is present or extracted, how playback is controlled, and which bones are covered by the imported animation set. Do not assume root-motion support from the presence of an AnimationPlayer.

### Equipment and attachments

- `scripts/presentation/equipment_stow_profiles.gd` explicitly describes carried-but-not-held placement, currently with a sword profile on the hips. Its comments say these are initial placement values, not animation data.
- `scripts/characters/accessory_attachment.gd` attaches accessory scenes to named GLB sockets. This is attachment, not a hand-grip or dynamic manipulation constraint.
- `scripts/characters/equipment_appearance.gd` handles per-instance material appearance, not interaction mechanics.
- `AraCharacterActor` owns equipment attachment state and prop IDs/sockets/stowed flags. Its equipment lifecycle and attachment implementation need a deeper pass before defining the hand-off contract.

**Important distinction:** an item being visually equipped or stowed is not the same as a character actively holding it. A sword grip must constrain the hand to the hilt while the sword follows the hand; a shield needs its grip/forearm relationship; a bow needs coordinated grips, draw-hand motion and arrow alignment. These are first-class interaction constraints, not more stow offsets.

### Failed prototype: PR #693

PR #693's `feat/posing-leg-steps` approach is explicitly not the foundation for this work. Its bespoke combat approach logic manually placed a rear foot and moved the actor root separately. Its reported diagnostic outcome included an out-of-reach contact result and no claimed hit. Green workflow results did not establish a reusable full-body motion system.

Retain only independently useful test/measurement concepts after review. Do not carry forward its bespoke approach implementation or treat its manual foot placement as the architecture.

## Target architecture

Four cooperating runtime layers, with explicit ownership:

1. **Action definitions / action library**
   - Reusable semantic building blocks: assume/change stance, shift weight, step, pivot, turn, reach, strike, recover, gesture, dance step, grip, draw, stow, hand over, release.
   - Actions declare required capabilities, actor/body-part resources, target/prop requirements, duration or completion conditions, and interruption behaviour.
   - Actions describe intent and constraints; they do not contain bespoke scene-specific bone manipulation.

2. **Choreography definition and scheduler**
   - Data-authored timelines for one or more actors.
   - Sequential and parallel tracks, explicit start conditions, duration/completion dependencies, sync points, loops, branches/conditions, transitions, cancellation and interruption.
   - Stable actor IDs and named spatial/prop targets; no scene-node-name or hex-coordinate coupling.
   - Validation before execution: missing actors/targets, unsupported capabilities, conflicting limb/prop ownership, impossible timing, and unreachable/contact-invalid goals should be reported rather than silently approximated.

3. **Motion, pose and interaction solving**
   - Combines imported animation clips with procedural pose layers and constraints.
   - Full-body responsibilities: root trajectory, stance, pelvis/torso orientation, foot placement, weight transfer, balance, arm/hand posing and transitions.
   - Contact responsibilities: target reach, weapon/hand contact, body-to-body spacing, support surfaces, and collision/reach feasibility.
   - Prop responsibilities: grip anchors, hand/object transforms, object orientation and trajectories, two-hand coordination, release/transfer, and multi-actor shared-object constraints.
   - Solver must report achieved state and constraint errors. A pose that looks like a strike but is out of reach must not be reported as a successful hit.

4. **Choreography runtime director**
   - Coordinates actors, clocks, action lifecycles, sync, pause/resume, interruption/cancellation, failure propagation and completion events.
   - Delegates pose/locomotion to character motion systems and prop manipulation to interaction constraints; it should not become a monolithic animation script.

### Character and prop responsibilities

Keep these concerns explicit even if the first implementation uses a single facade:

- **Character pose/motion director:** body, head, torso, arms, legs, feet and root movement.
- **Prop interaction director/constraints:** held object identity, hand(s), grip profile, local grip anchor, object pivot/orientation, attachment/held/stowed/dropped/released state, contact points and transfer.
- **Shared target/contact registry:** actor and prop anchors with well-defined update timing and coordinate spaces.
- **Choreography director:** the authored intent and coordination across tracks.

A prop interaction profile should be reusable across items of a type and describe local grip points, preferred hand(s), orientation, contact points and constraints. Initial profiles should cover a one-handed sword, shield, bow, staff and cup. Item-specific geometry may supply anchors, but the action logic must not be hardcoded per asset.

## Authoring model requirements

The data format must support:
- one or more actor tracks, with sequential and parallel actions;
- relative actor/prop/world targets and spatial relationships (for example, close to a target until weapon reach is achieved);
- duration-based actions and condition/completion-based actions;
- sync barriers and shared beats;
- transitions, loops and conditional branches;
- action interruption policies and cleanup/release guarantees;
- declared resources (body parts, hands, props) to prevent conflicting actions;
- validation and runtime diagnostics.

Illustrative intent only (not a committed schema):

```gdscript
{
  "id": "aldric_advance_and_strike",
  "actors": ["aldric", "wren"],
  "tracks": {
    "aldric": [
      {"action": "assume_guard", "stance": "longsword_guard"},
      {"action": "change_stance", "stance": "forward_guard", "duration": 0.8},
      {"action": "advance_in_stance", "towards": "wren", "until": "weapon_reach"},
      {"action": "settle_into_attack_stance"},
      {"action": "weapon_strike", "target": "wren"},
      {"action": "recover_to_guard"}
    ],
    "wren": [
      {"action": "hold_position", "until": "aldric_strike_complete"}
    ]
  }
}
```

This is a requirements example, not an API decision. The final schema should be chosen after the remaining audit and a small runtime prototype.

## Required remaining audit before solver implementation

The current pass has verified the files above. Before committing to interfaces, inspect and document:

1. All posing layers, rig builders, bone naming/retarget maps, modifier order, arm IK/reach solver and tests.
2. Ara actor animation APIs: animation discovery/names, idle/walk/action playback, blend controls, playback ownership, root-motion availability, actor transform updates and lifecycle.
3. Imported GLB animation assets and import settings: clip inventory, skeleton coverage, root bone conventions, locomotion cycles, action clips and whether the shared carrier contains root translation.
4. Equipment lifecycle end-to-end: equip, draw, stow, detach, drop, attach, socket aliases, prop transforms and ownership; current item data and any grip/anchor metadata.
5. Skeleton hand/finger/arm/leg/foot bones and whether reliable hand, foot, weapon and shield anchors can be exposed.
6. Existing contact, reach, collision and spatial-query systems, including whether weapon reach can be measured from the actual prop geometry and grip.
7. Existing camp activity and combat presentation paths to identify what should become choreography consumers versus what remains simulation/gameplay authority.
8. Automated tests and visual diagnostic harnesses; identify a repeatable in-game preview path for full-body and prop validation.

## Implementation sequence after the audit

1. **Architecture/audit PR (this PR):** complete the inventory, define boundaries and interfaces, record risks and staged acceptance criteria. No bespoke combat workaround.
2. **Full-body motion foundation:** establish root/pose ownership, leg and foot controls, stance, foot placement, weight transfer and balance; define how clips and procedural layers compose.
3. **Choreography scheduler/runtime:** implement data definitions, tracks, parallelism, sync, conditions, transitions, cancellation, validation and diagnostics.
4. **Prop interaction constraints:** integrate active grips, object transforms, two-hand coordination, contact and release. Can be developed alongside the motion foundation once interfaces are established.
5. **Combat vertical slice:** Aldric deliberately changes stance, advances with purposeful footwork to measured sword reach, strikes and recovers; Wren remains stationary. Success is tied to actual reachable contact, not an animation event alone.
6. **Dance vertical slice:** author a distinct full-body sequence using the same scheduler and motion system, without combat-specific code.
7. **Social/cutscene expansion:** use parallel actor tracks, gestures, props, timing and transitions for authored scenes, including romance scenes where appropriate.

## Acceptance criteria for the first implementation slice

- Aldric visibly adopts a fighting stance rather than using a casual walk cycle as the entire approach.
- Footfalls, pelvis/root motion, torso and weapon remain coordinated; feet do not slide materially during planted phases.
- The approach stops at a measured reachable distance for the actual sword grip and blade geometry.
- Strike/recovery are distinct authored actions and the weapon follows the hand through the motion.
- Wren remains in place for the initial proof.
- Runtime reports success only when the required spatial/contact constraints are satisfied.
- A preview/diagnostic captures actor root paths, stance/foot targets, prop grip transforms, contact/reach error and final rendered frames.
- The same action/timeline machinery can run a simple dance sequence without introducing a second animation framework.

## Non-goals for this architecture PR

- No new leg IK or foot-placement solver.
- No hardcoded Aldric combat approach.
- No changes to combat damage/hit rules.
- No new bespoke dance/romance/cutscene framework.
- No merge of PR #693.
