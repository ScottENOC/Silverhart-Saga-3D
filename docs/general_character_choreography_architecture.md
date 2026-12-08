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


## Detailed audit findings (verified against `dev`)

This section records the second-pass code and test inventory. It distinguishes implemented behaviour from capabilities that still need an asset-level or in-game proof.

### 1. Existing pose and constraint building blocks

- The posing directory contains a working two-bone arm chain: `ArmRigBuilder`, `ArmPoseSolver`, `ArmReachPlanner`, `ArmReachLayer` and `PoseApplier`. The reach layer rebuilds its arm rig from the current skeleton pose each modifier pass, so it composes with upstream torso/head posing and the current animation.
- Arm reach already has useful general constraint behaviour: animated starting position, moving targets, goal easing, per-frame turn limits, body-proxy clearance, optional touch permissions, reach clamping and a diagnostic result containing validity, clamping and shortfall. This should be reused as a design precedent, not mistaken for a full-body solver.
- `FingerGripLayer` is more capable than a simple fist pose. It can take a hilt description in the hand-bone's local frame (bone name, segment endpoints and radius), curl each finger, stop fingers at the hilt surface and report achieved closure/contact. `tests/test_posing_finger_grip.gd` measures finger-to-hilt clearance independently of the modifier.
- However, the public `PoseDirector.grip(side, amount)` and `PoseScript` grip verb do not currently pass a hilt/prop profile into that layer. The hilt-aware grip capability is therefore a lower-level primitive, not yet an integrated held-object system.
- `PoseAnchorRecorder` captures final post-modifier bone positions, but the current `PoseDirector` registers six named anchors per character: head, chest, left/right hand and left/right fingertip. There are no pelvis, foot, weapon, shield or general prop anchors in that registry contract.
- The posing tests are substantial and deterministic: fixed-FPS tests cover arm reach/planning, rig construction, two-character shared targets, contact, finger wrapping, torso lean, modifier order and pose-director validation/ownership. They are a strong pattern for future solver tests.
- The current posing code has no leg/foot rig builder, leg IK layer, foot placement, stance, pelvis/root trajectory or balance implementation. This is a real missing capability, not merely an unexposed API.

### 2. Ara animation source, clips and motion ownership

- `AraCharacterActor.configure()` loads the visible character's native body GLB and a separate shared source scene at `art/characters/ara_runtime/ara_person_benchmark.glb`. When compatible, the source `AnimationPlayer` animates its source skeleton and `AraSkeletonRetargeter` transfers matching bone pose deltas onto the visible character's native skeleton.
- Retargeting matches bone names and parent-bone names. The actor keeps the native character skeleton and skinned mesh; the benchmark meshes are hidden. The retargeter operates on bone poses, not on the world actor's transform.
- Existing actor animation entry points are `set_moving()`, `play_walk()`, `play_idle()`, `start_interaction_animation()`, `hold_current_animation_at_end()` and `play_camp_activity()`. Clip lookup is token-based, and the interaction helper returns the selected clip and its duration. These are useful playback utilities, but not an action scheduler: they select one clip at a time and do not expose blending of multiple semantic action tracks or completion conditions beyond specific helpers.
- The carrier tests require clip tokens for `walk`/locomotion, `idle`, `pick_up`, `carry_idle`, `use_press`, `talk`, `crouch_idle`, `lie_down` and `sleep`. Camp activity hints also request clips such as `sit`, `jump` and `stretch`. The direct 77-clip inventory confirms the shared-carrier sword subset: `Sword idle (guard)` (3.0 s), `Sword slash` (1.0 s) and `Sword block` (0.8 s). `Sword combo (three cuts)` and `Sword thrust` are not in the shared carrier inventory; the prior investigation found them only in player-body GLBs.
- `tests/test_ara_animation_import.gd` validates the packaged asset manifest and confirms that at least one clip can drive the rig; it selects a walk clip if present, otherwise the first available clip. `tests/test_ara_character_animation_carrier.gd` exercises retargeting on the player bodies and a broad authored character set, and verifies locomotion plus camp clip availability for the player bodies.
- No root-motion extraction or application is exposed by the inspected `AraCharacterActor` playback methods or `AraSkeletonRetargeter`. `set_moving()` switches a locomotion clip; the retargeter transfers bone poses. The direct imported-GLB inventory is now complete for the shared carrier; measured findings and the resulting per-clip root policy are recorded in section 13.

### 3. Equipment and active object handling

- `AraCharacterActor.apply_equipment_visuals()` resolves weapon/offhand/helmet item IDs and creates bone attachments for their visuals. Hand-held weapon/offhand visuals use the `WeaponR`/`WeaponL` socket aliases (with hand-bone fallbacks); the sword stow profile attaches to a hip/pelvis alias with a local offset and rotation.
- `EquipmentStowProfiles` currently contains one explicit profile, `sword`, for carried-but-not-held placement. Its own comments say these are initial placement values, not animation data. There are no equivalent authored stow profiles in that file for shields, bows, staffs or cups.
- `attach_camp_carry_prop()` and `_set_camp_fire_props()` show that props can be parented to hand-bone attachments. Camp fire-starting also uses the existing pose director to reach two hand targets and close the fingers. These are useful precedents, but camp props are attached with hard-coded offsets and the dagger's repeated striking movement is a local tween on its attachment. This is not a reusable object interaction/constraint contract.
- The lower-level finger layer can stop fingers at a supplied hilt segment, but the equipment actor does not currently derive that segment from the equipped item's geometry or feed it into the public pose-director/script API. Nor does the inspected code constrain the prop transform from the solved hand grip during a strike.
- The checked-in Ara runtime tree does not contain `art/characters/ara_runtime/props/`, but this is not an unknown source path: `.github/workflows/ara-medieval-props.yml` generates seven grip-origin weapon GLBs (`sword`, `knife`, `axe`, `spear`, `bow`, `mace`, `club`) from a pinned Ara generator, uploads them as a workflow artifact, and stages them at the runtime `props/` path for a Godot import smoke test. `.github/workflows/ara-medieval-armour-props.yml` separately builds three shield and four helmet blockout GLBs and uploads a second artifact. `tests/test_ara_equipment_assets.gd` and `tests/test_ara_armour_assets.gd` only prove the generated GLBs import and contain meshes; the armour test explicitly says those blockouts are not approved fit assets or attached to characters yet.
- Existing equipment tests validate clothing/garment attachment and appearance. The posing finger-grip tests validate synthetic hilt contact. The inspected tests do not yet establish a complete equipped sword/shield lifecycle (equip, draw, grip, animate, contact, release, stow/drop) or a two-handed/two-character shared-object constraint.

### 4. Presentation versus simulation ownership

- Camp activity presentation calls the actor's clip-selection API, while camp simulation and movement determine where characters go. Camp props and pose helpers are presentation-side additions. This supports the intended separation: choreography may present an action, but world movement, inventory ownership and combat outcomes remain authoritative in their domain/simulation systems.
- The combat encounter controller and other presentation callers should be treated as consumers of the future choreography facade. The choreography runtime must not become the owner of hit resolution, damage, inventory transactions or campaign state.
- The current `AraCharacterActor` has accumulated animation, equipment visual, camp-prop, portrait and appearance responsibilities. The new architecture should avoid expanding it into the choreography scheduler or prop solver. It can remain an actor/presentation adapter that exposes stable skeleton, animation and attachment capabilities.

### 5. Architecture implications and implementation contracts

The audit suggests the following interfaces/ownership boundaries for the first implementation design. These are proposed contracts, not existing APIs:

| Contract | Owns | Must not own |
|---|---|---|
| `CharacterMotionRig` | Skeleton capability map, bone/anchor lookup, root-motion policy, pose modifier ordering | Scene choreography or combat rules |
| `FullBodyMotionSolver` | Root trajectory, pelvis/torso, leg IK, foot targets, stance, weight/balance diagnostics | Actor identity or action meaning |
| `PropInteractionProfile` | Local grip frames, contact points, prop pivot, preferred hands, hand/object relation | Per-scene timing or item inventory |
| `PropConstraintSolver` | Hand-to-grip and prop-to-contact constraints, two-hand coordination, transfer/release state | Item ownership transactions |
| `ChoreographyDefinition` | Stable actor/prop references, action intent, tracks, conditions, sync and interruption policy | Bone names or solver internals |
| `ChoreographyDirector` | Scheduling, actor coordination, lifecycle and diagnostics | Damage, hit adjudication or world simulation |

Additional decisions:
- Extend the shared target/anchor concept to typed actor and prop anchors with explicit coordinate spaces and update phases. A target read must be from the final pose for the current solve, not an earlier pre-modifier skeleton pose.
- Model active holding as a relationship/constraint (actor, hand set, prop, grip profile), distinct from equipment slot state and visual stow attachment. A draw action changes that relationship; it should not be a second visual-only reparent with no state transition.
- Give actions declared resource requirements (e.g. left arm, right hand, both feet, sword prop) so parallel tracks cannot command the same limb or prop inconsistently. Cleanup must release owned constraints on success, failure, interruption and cancellation.
- Treat imported clips as one possible motion source. The solver must be able to blend clip pose with procedural constraints, and diagnostics must distinguish authored clip motion, procedural correction and final achieved pose.
- Make root-motion ownership explicit before implementing locomotion. Either the solver owns world/root trajectory and consumes in-place clips, or an extraction adapter transfers root tracks to the actor trajectory; never let AnimationPlayer and the simulation movement controller both move the actor independently.
- Validate skeleton capabilities per character at setup time. Missing feet, fingers or grip anchors should produce declared capability limitations and a useful failure result, not silent partial choreography.

### 6. Audit completion status

| Audit area | Status | Evidence / remaining work |
|---|---|---|
| Existing posing layers, arm solver, modifier order and tests | **Inspected** | Script inventory and fixed-FPS posing tests; no lower-body equivalent found |
| Ara actor playback and retargeting APIs | **Inspected** | Configure lifecycle, clip selection, hold-at-end and retargeter inspected |
| Camp activity and movement presentation | **Partially inspected** | Actor clip mapping, camp activity director and hex movement tween inspected; trace every movement/animation caller before runtime integration |
| Required clip subset and complete shared-carrier inventory | **Inspected** | 77 exact clip names/durations/loop modes/tracks recorded in the CI artifact |
| Actual GLB root tracks and female target bone coverage | **Inspected** | 69/69 same-name/parent mappings; only top-level bone is Hips; no carrier Node3D transform tracks |
| Male player rig compatibility | **Verification added** | The inventory diagnostic now measures the male player body against the same carrier; this latest run must complete before reporting its exact mapping |
| Equipment stow and hand attachment | **Inspected** | Actor attachment lifecycle and sword stow profile inspected |
| Weapon/shield source asset pipeline and geometry anchors | **Partially inspected** | Generated artifacts and geometry inspected; runtime package installation, approved fit, secondary grip and shield rear-handle/forearm metadata remain unverified |
| Active grip lifecycle and two-hand/shared-object constraints | **Partially inspected** | Hilt-aware finger closure and prior two-handed sword measurements exist; no end-to-end hand-to-prop constraint, draw/transfer/release lifecycle or shared-object test found |
| Foot/leg rig and balance | **Not implemented** | No leg/foot posing layer or rig builder in `scripts/posing` |
| Full contact/reach and collision integration | **Partially inspected** | Arm/body contact primitives exist; weapon geometry and world collision/reach integration remain unverified |
| Visual choreography preview/diagnostics | **Pending** | Existing posing tests are strong; no general multi-actor full-body/prop preview harness yet |

**Gate before full-body solver implementation:** the shared carrier's root-track policy is now evidence-based; the male compatibility check is being added to the same CI inventory. The full-body motion foundation can be designed around the actor-owned world trajectory and explicit per-clip Hips policy. Prop interaction remains a parallel dependency: do not claim sword/shield choreography complete until the generated asset installation path, real grip fit and contact constraints are validated.


### 7. Item-definition contract and prop asset gap

- `data/items/item_definitions.json` contains 89 item definitions. Weapon entries expose gameplay fields such as `hands`, `canOffhand`, `equipment_slot`, range and damage. Shield entries expose a shield visual category and one-hand requirement.
- The inspected item definitions do not expose a model resource path, local grip transform, grip segment, secondary grip point, prop pivot, contact geometry or per-hand interaction profile. The weapon build workflow's manifest describes the weapon origin as the grip centre with zero-offset attachment to `WeaponR`, but does not supply a reusable second-hand grip/contact profile. Those must not be inferred from the gameplay `hands` count or item ID.
- `AraCharacterActor` maps weapon IDs to visual prop IDs (sword, knife, axe, spear, bow, club, mace) and attempts to load `res://art/characters/ara_runtime/props/<prop_id>.glb`. The matching weapon files are generated by the optional CI artifact workflow rather than checked into `dev`. Offhand shield IDs are mapped to `round_shield` / `kite_shield`; the armour-prop workflow generates those shield blockouts (plus `heater_shield`) into the same runtime staging directory. The remaining question is not where the assets originate, but how the generated artifacts are versioned and installed into every game build/runtime package.
- This is now a concrete dependency for prop interaction work: first locate or restore the canonical weapon/shield meshes and define a validated item-to-prop asset manifest. Then author local grip/contact anchors on those meshes. Do not create a second duplicate prop catalogue in GDScript or hardcode guessed geometry.



### 8. Existing sword-specific research and measured constraint

The repository already contains a focused investigation in `docs/posing/FINGERS_AND_TWO_HANDED_SWORD.md` and a reproducible measurement script at `tools/review/ara_sword_reach/measure.gd`. This should be treated as prior evidence for the first prop-interaction proof:

- The finger layer's hilt collision is already implemented and tested. The existing investigation reports a real-Ara-rig probe with a synthetic hilt, but explicitly says that this does not prove a real sword grip until the sword mesh is fitted and inspected.
- The one-handed carrier sword clips place both hands in a tight fist, with the left hand roughly 36 cm from the right. The second hand cannot reliably be made to hold a two-handed grip by simply reaching to the right-hand-driven hilt.
- The documented reach measurement uses the left arm's 97%-of-length comfort limit (about 0.44 m) and a deliberately crude hilt approximation along the right forearm. It reports:
  - `Sword idle (guard)`: shoulder-to-grip 0.46 m; 100% of samples outside comfortable reach; worst 2 cm over.
  - `Sword slash`: 0.33–0.52 m; 51% of samples outside comfortable reach; worst 8 cm over.
  - `Sword block`: 0.46–0.49 m; 100% of samples outside comfortable reach; worst 5 cm over.
- The measurement is an upper bound: it does not include elbow limits, collision or actual sword geometry. Its key conclusion remains useful: for a two-handed swing, define the sword trajectory first, solve both hands to distinct grip points on the rigid prop each frame, couple torso motion to that trajectory, then wrap both hands with the finger layer. Do not drive the sword from the right hand's one-handed slash clip and hope the left arm can follow.
- The proposed trajectory-driven two-hand solution is documented as a plan, not implemented code. The first combat proof should use it as a demanding validation case after the general solver/prop contracts exist.

### 9. Generated prop artifact delivery is not yet closed

The two prop workflows build and smoke-test their own artifacts, but the inspected `.github/workflows/publish-existing-ara-assets.yml` runtime package copies only the five core Ara body/animation GLBs into `ara-runtime-assets.zip`; it does not include either medieval prop artifact. The companion `publish-existing-ara.yml` likewise packages only those core body assets. Therefore, the prop build is present, but a standard game-runtime installation path for those generated assets has not been demonstrated.

The prop workflows are currently manual or push-to-`dev` workflows scoped to their build scripts/workflow files; they are not automatically part of every choreography PR's validation. Their smoke tests validate importability, not hand fit, grip orientation, weapon reach, shield forearm placement or in-game presentation. Before the first real prop choreography can be called complete, we need to:
1. decide whether generated props are included in the canonical Ara runtime package or installed through a separate pinned artifact manifest;
2. ensure the runtime install uses the same asset version as the actor code and item definitions;
3. add validation for each prop's primary and secondary grip frames, object pivot and contact geometry; and
4. add a visual fit/interaction preview on the real character skeletons.


### 10. Direct inspection of the generated prop artifacts

The historical artifact outputs were retrieved and inspected, rather than relying only on workflow source. Both build runs completed successfully on 8 November 2026:
- [Weapon prop build and Godot validation run](https://github.com/ScottENOC/Silverhart-Saga-3D/actions/runs/42535268397): both `build-props` and `validate-in-godot` succeeded; the latter ran `tests/test_ara_equipment_assets.gd`.
- [Shield/helmet blockout build run](https://github.com/ScottENOC/Silverhart-Saga-3D/actions/runs/42535268464): Blender generation, Godot import and `tests/test_ara_armour_assets.gd` succeeded.

The downloaded weapon bundle contains seven static GLBs and a manifest. The manifest says the common origin is the grip centre and the intended attachment is zero-offset on `WeaponR`. Direct GLB inspection confirms:
- `sword.glb` has one identity root and static mesh geometry, with the blade running along local +Y. Its leather grip spans approximately -65 mm to +70 mm on Y (about 135 mm of usable handle); the blade begins around +85 mm and extends to +860 mm. This provides geometry from which a primary and secondary grip frame can be authored, but the GLB contains no named grip anchors or second-hand profile.
- `bow.glb` has a 150 mm central grip region in the generator definition, with the stave running along local Y. It has no arrow/nocking interaction anchor or draw-hand profile.
- The other generated weapons are likewise static meshes with a common grip-centre origin; the workflow manifest does not define per-item hand orientation, secondary grips or contact surfaces.

The downloaded shield/helmet bundle contains three shields and four helmets. It confirms a significant discrepancy that must be resolved before shield animation:
- `build_medieval_armor_props.py` says shield origins are at the left-hand grip, but `build_shield()` constructs only the shield face, front boss and boss ring. It creates no rear handle, arm strap or grip geometry.
- The exported shield mesh is centred around its local origin (the round shield spans about 320 mm across, with only about 35 mm thickness). The root is therefore at the face centre in the generated GLB, not demonstrably at a physical hand-grip point.
- The armour asset test explicitly checks only that the seven blockout GLBs import and contain meshes. It does not validate the claimed pivot, rear grip, forearm fit or character attachment.

This means the sword is a useful first prop candidate for grip-frame authoring; the current shields are visual blockouts and should not yet be treated as correctly rigged hand/forearm props. The generator comment is not sufficient evidence of a grip pivot when the geometry does not contain a grip.

### 11. Automated skeleton and animation inventory (added in this PR)

A read-only Godot diagnostic now inventories the shared carrier against the actual visible Ara female player rig in CI: `tests/test_ara_animation_inventory.gd`. It records every clip's exact name, duration, loop mode and track paths/types/key counts; root/hips/pelvis candidate tracks include all key samples, and carrier-node plus candidate motion-bone transforms are sampled at the first and final clip poses.

The diagnostic now also records the complete source and target skeleton bone lists (index, name, parent and a descriptive role hint), plus the compatible retarget pairs using the same name-and-parent rule as `AraSkeletonRetargeter.configure()`. This makes the report useful for deciding which limbs and anchors can be supported by the shared animation source and which are native-rig-only. Role hints are name-based inventory labels, not proof of anatomical semantics or a solver capability; the exact bone names and parent relationships remain the authoritative data.

The `Character pipeline validation` workflow imports the real GLBs, runs this diagnostic and uploads `build/ara_animation_inventory.json` even when the diagnostic fails. Once the current PR run completes, inspect that artifact before selecting root-motion ownership or deciding which clips can be used as full-body motion inputs. The report is evidence about the packaged female target rig; repeat the compatibility inventory against the male body and representative companion rigs before claiming universal Ara coverage.

**Important limit:** the report identifies root-motion candidates and measured start/end deltas; it does not automatically classify every root track as locomotion or decide whether the actor root should consume it. Root ownership remains an architecture decision. Also, first/last pose deltas do not describe intermediate foot contacts or prove that a clip is safe to blend; a later clip-analysis tool should add sampled trajectories/markers where those matter.

### 12. World movement ownership and choreography hand-off

The existing playable world has a clean simulation/presentation split that the choreography system must preserve:

- `WorldPlayerMovementController` requests legal adjacent-hex movement through `WorldSimulation.try_move_character_step()`. It owns path planning, turn/TP checks and follower decisions; it does not directly animate the visible actor.
- The simulation emits the authorised movement event. `HexActorPresentation.present_move_to()` then owns a 0.40-second linear world-position tween and facing update, while calling the Ara actor's `set_moving()` to select the walk/idle clip. The visual tween is presentation only; the simulation remains authoritative for logical hex, occupancy, movement allowance and combat turns.
- Camp activities use a separate station/routine director for logical destinations and call the same actor clip-selection methods. They currently layer some hard-coded local prop offsets/tweens and pose-director reach over those clips; they do not use a shared choreography scheduler.

This creates a specific integration requirement: choreography cannot simply write the actor's world transform while a normal `HexActorPresentation` tween is still running, nor can it let `AnimationPlayer` root tracks and the world tween both drive the actor. A future motion-control hand-off must acquire/release a per-actor presentation lease (or equivalent explicit ownership token) that suspends ordinary movement tween/locomotion updates while the choreography owns the visual root and pose. Interruption, failure and cancellation must restore the previous owner safely without snapping to a stale waypoint.

Keep two kinds of spatial motion distinct in the contract:

1. **World-authoritative relocation:** crossing logical cells or changing occupancy goes through the simulation's movement API and existing validation. Choreography can request a sequence of legal world steps and choose how those steps are visually performed, but it cannot silently move a character's logical position or bypass movement/combat rules.
2. **Local authored root motion:** stance adjustments, pivots, weight shifts, dance steps and close-range choreography can move within the current logical space using a controlled presentation offset/trajectory. The solver must define bounds and reconciliation at completion; it must not leave the visible actor separated from the simulation's world transform.

For narrative scenes, a staged presentation may temporarily use a dedicated scene-space transform, but entering/exiting that space must be an explicit transition with a saved world transform and a deterministic return/reconciliation policy. It must not become an alternate owner of campaign position.

**Design consequence:** the first full-body motion PR needs to establish root-transform ownership and a composable local-root offset before implementing leg IK. The choreography runtime should call a motion facade; it should not directly tween `AraCharacterActor.global_position`, `HexActorPresentation` internals, or simulation state.



### 13. Results from the real Ara carrier inventory

The inventory artifact from the successful PR run was downloaded and inspected: [Character pipeline validation run](https://github.com/ScottENOC/Silverhart-Saga-3D/actions/runs/48017750937), artifact `ara-animation-inventory-520555d00b0e85247d09a825a425aa73eb18517c`. It contains the complete JSON report, not just the console summary.

Measured facts from that report:

- The shared carrier exposes **77 clips**, each with **90 tracks**.
- The source skeleton and visible female target each have **69 bones**; all 69 map under the retargeter's current same-name-and-parent rule.
- All 77 clips contain a `Hips` position track and a `Hips` rotation track. The other tracks are rotations on the remaining bones and blend-shape tracks; there are no separate animated carrier-node position/rotation/scale tracks.
- The only top-level skeleton bone is `Hips`. There is no separate `Root` bone above it.
- The animation player root is the carrier's parent (`..`). Sampling every clip at its first and last pose found **no carrier Node3D transform deltas**.
- 75 clips have loop mode `none`; `Ride bicycle` and `Ride motorcycle` use `linear`. The imported loop flags are therefore not a sufficient gameplay looping policy; the actor/choreography layer must deliberately choose repeat, hold, transition or one-shot behaviour.

The key distinction is that a `Hips` track is not automatically locomotion root motion. For example:
- `Walk` has only about 55 mm of horizontal Hips-position range over the clip, consistent with an in-place gait cycle rather than a world-space path.
- `Sword idle (guard)` has a static Hips position and rotation.
- `Turn left 90°` and `Turn right 90°` each encode approximately 90° of Hips rotation, while the carrier node itself does not move.
- `Lie down`, falls, get-up and chair transitions contain large Hips translation/rotation changes. Those are essential body-pose trajectories and must not be stripped as though they were ordinary locomotion root travel.

**Architecture decision from this evidence:** the world actor transform remains owned by the motion/choreography facade, not by the imported carrier node. Ordinary walk/run clips are in-place body motion; the facade supplies the world/local trajectory and foot placement. However, the top-level `Hips` bone is also the only root bone and carries intentional turn/transition transforms. The animation adapter must therefore support an explicit per-clip root policy:
- preserve Hips translation/rotation for actions where the whole-body pose trajectory is intentional (fall, lie down, get up, sit/stand, etc.);
- for world-facing turns, coordinate the clip's Hips yaw with the actor's world yaw so it is applied exactly once (either extract/transfer the intended yaw to the actor and neutralise the corresponding skeletal component, or keep the actor fixed and let the skeleton turn within a bounded local pose);
- for in-place locomotion, retain gait/weight-shift motion while keeping the Hips' small cyclic positional drift local; do not integrate that drift into world travel.

This is a policy layer, not a blanket root-motion toggle. It must be represented in clip/action metadata and tested for double-rotation, foot sliding and root displacement before the full-body solver is considered ready.

**Coverage limit:** the artifact compares the shared carrier to the female visible target. The male and individual companion rigs still need compatibility verification before claiming the same 69-bone map for every playable character.


### 14. Lower-body skeleton capability available for the first solver

The female player target inventory confirms that the rig already has usable named leg chains; the missing feature is the solver and control layer, not the bones themselves:

- Left: `Hips -> LeftUpLeg -> LeftLeg -> LeftFoot -> LeftToeBase -> LeftToe_End`
- Right: `Hips -> RightUpLeg -> RightLeg -> RightFoot -> RightToeBase -> RightToe_End`

The inventory labels these as one pelvis/root bone, two leg chains and foot/toe chains. This is enough to begin a generic two-bone leg IK and foot-orientation prototype, provided the implementation discovers chains from the rig at runtime instead of hardcoding only these Ara names. The rig's rest transforms and bone aliases should seed a capability descriptor; the solver should fail clearly on rigs that lack a complete chain.

The first full-body slice should not try to infer balance from foot positions alone. It needs a stable support polygon from planted feet, a pelvis/root target, and a measurable centre-of-mass approximation. Start with deterministic stance/weight-shift constraints and diagnostics; add dynamic balance/physics only if the authored actions require it. This avoids building an unbounded physics simulation before the basic stance-and-step choreography works.


## Initial implementation slice: generic leg-chain discovery

The first full-body implementation slice is deliberately narrow and is stacked on the architecture/audit PR. It adds:

- `LegRig`: a plain-data description of one character leg, including discovered bone indices, hip/knee/ankle/toe positions, measured upper/lower/foot/toe lengths, character frame and preferred knee-bend pole.
- `LegRigBuilder`: generic alias-based discovery of the required `Hips -> UpLeg -> Leg -> Foot -> ToeBase` hierarchy. It accepts common Ara/Mixamo naming variants and namespace prefixes, validates actual parent relationships, measures proportions from the current skeleton pose, and rejects incomplete or incompatible chains rather than fabricating measurements.
- Synthetic fixture support and a dedicated test for left/right chains at two body scales, missing-chain rejection, and namespaced Mixamo-style bones.
- Posing CI now runs the new test.

This is **rig discovery and measurement only**. It does not yet rotate leg bones, plant feet, move the actor root, calculate balance, or claim that the full-body solver exists. It is intentionally the first reusable primitive before adding a leg IK application layer. The existing analytic `TwoBoneIK` is the candidate mathematical primitive for hip-knee-ankle solving; it should be reused and tested against these discovered proportions rather than duplicating another two-bone solver.

The first solver layer must rebuild measurements from the live skeleton pose each modifier pass (as the arm reach layer does), so it sees pelvis/torso motion applied earlier in the modifier chain. The eventual modifier order should be: animation retargeting, torso/pelvis procedural layers, leg IK/foot constraints, arm reach, hand/prop constraints, then final anchor recording. Exact order may be adjusted once root/pelvis ownership and foot contact are implemented and measured.


## Second implementation slice: leg IK and pose application

The follow-on leg motion slice reuses the existing analytic `ik_two_bone.gd` solver rather than introducing a separate leg-only IK implementation:

- `LegPoseSolver` solves a model-space ankle target from the discovered hip, segment lengths and knee pole; it reports unreachable targets instead of claiming success.
- `LegPoseApplier` rotates the upper leg, lower leg and foot to the solved knee/ankle and measured foot-forward direction. It does not translate or scale bones, and refuses invalid solutions.
- `LegRig` now retains the measured rest foot-forward direction.
- A deterministic headless test checks a raised forward step, ankle target accuracy, preserved upper/lower segment lengths, foot direction and out-of-reach rejection.

This is still a low-level pose primitive, not yet a planted-foot/support-polygon system. It does not move the pelvis/root, infer ground contact, blend with locomotion clips, or expose a choreography action. Those responsibilities must be layered on deliberately after this solve is validated.



## Third implementation slice: planted feet through the shared PoseDirector

The planted-foot primitive is now exposed through the same per-character coordinator and data-driven timeline as looking, reaching and gripping. The public actions are deliberately small and reusable:

- `plant_foot(side)` captures the current ankle position and toe-forward direction as a world-space anchor.
- `step_foot(side, target, duration, foot_forward)` moves that anchor to a world-space point, registry target or live node/callable target using eased interpolation.
- `release_foot(side)` fades the constraint back to the current animation pose.
- The `plant_foot`, `step_foot` and `release_foot` verbs are available in ordinary `PoseDirector.play()` timelines. Each foot is independently owned as `foot_left` or `foot_right`, so a conflicting action cannot silently take the same foot.
- `PoseDirector.capabilities()` reports leg/foot support only when the bilateral rig and planted-foot layer initialise successfully. Missing or incompatible chains remain unavailable rather than being assumed.

The foot modifier is ordered after head/torso, arm reach and finger layers, and before the final anchor recorder. It reuses `LegRigBuilder`, `LegPoseSolver` and `LegPoseApplier`; it does not introduce another IK implementation. The timeline still describes intent, while the modifier solves that intent against the current skeleton pose.

**Scope boundary:** this is a local foot-anchor and stepping constraint, not yet a complete stance or locomotion system. It does not move the pelvis or actor root, compute a support polygon or centre of mass, guarantee balance, coordinate both feet with a root trajectory, or take ownership from the ordinary world-movement presentation tween. A step can therefore be correctly solved at the leg level without yet constituting a convincing full-body advance. Those are the next separate motion-facade and pelvis/balance responsibilities; do not claim the Aldric combat approach proof is complete until they exist.

The next integration proof should use the same director timeline for an explicit combat stance, controlled weight shift, foot advance and recovery, with Wren stationary. Once that uses a coordinated root/pelvis solution, the same action primitives can be scheduled for dance, cutscenes and social choreography without adding scene-specific leg systems.

## Fourth implementation slice: exclusive visual-root motion ownership

`HexActorPresentation` now exposes an explicit choreography motion lease for the actor's **visual** world transform:

- `acquire_choreography_motion(owner)` cancels any in-flight ordinary movement and locomotion-stop tween, stops the walk presentation, and returns the starting world transform.
- `set_choreography_root_transform(owner, transform)` applies an authored world-space position and rotation while preserving the actor's presentation scale.
- `release_choreography_motion(owner)` releases ownership without snapping the actor or automatically restarting ordinary locomotion.
- Only the current owner may write or release the lease. Ordinary `present_move_to()` requests are ignored while the lease is held, so path-following tweens cannot fight a choreography trajectory.

This is a presentation-only handoff. It does not update `CharacterState`, `WorldSimulation`, hex occupancy or logical movement; choreography must not silently move the simulated character. The caller must release its lease on completion, cancellation and actor teardown. This slice does **not** yet provide pelvis adjustment, support-polygon/centre-of-mass balance, foot/root coordination, or an Aldric combat proof. The lease only establishes unambiguous ownership of the actor transform so those systems can be built without competing with the existing path tween.


## Next implementation slice: geometric support balance

The next motion-foundation increment introduces a pure support-polygon evaluator before any pelvis or root correction is applied. It accepts explicit world-space support-patch vertices and an explicit projected centre-of-mass point, builds a convex support hull, measures edge clearance, and returns the smallest horizontal correction needed to satisfy a requested margin. Degenerate/collinear support is reported as insufficient rather than treated as balanced.

This is deliberately not a physics simulation and does not infer body mass distribution. The caller must provide the COM estimate and support-patch geometry. The current PR does not apply the correction to the skeleton, pelvis, actor root or logical simulation. A later integration slice must derive a defensible COM estimate from rig/body data, generate support patches from planted-foot state, and coordinate pelvis/root adjustment with both leg reach constraints.
