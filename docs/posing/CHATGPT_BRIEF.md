# Brief for ChatGPT (posing slice)

Repo: ScottENOC/Silverhart-Saga-3D. Engine: Godot 4.7.2, GDScript, tabs for indentation.
Read `docs/posing/POSING_CONTRACT.md` first. Do not redesign anything described there.

## Rules

1. **You may not change** `scripts/posing/*.gd` logic, `data/posing/*.json` values, or any `tests/*posing*`
   file, except to fix a typo or a bug a test proves. If you think a test or design is wrong, stop and write
   the question into the PR description. Do not edit the test to make it pass.
2. Use tabs. No `class_name` in `scripts/posing/`. Use `preload` constants.
3. Run tests through `bash tools/ci/run_godot_checked.sh godot --headless --path . --script res://tests/<name>.gd`
   and paste the full output into the PR. `SCRIPT ERROR` anywhere means failure even if exit code is 0.
4. One branch and one PR per task. Branch from `dev` unless told otherwise. Never force-push.
   Do not touch other features' files.
5. Say plainly what you did not verify.

## Task 0: land the slice

Apply `posing-slice.patch` (`git am posing-slice.patch`) on a new branch `feat/posing-core` from `dev`.
Confirm all five posing tests pass in CI via `.github/workflows/posing-validation.yml`. Open a PR to `dev`.
Do not merge until the owner approves.

## Task 1: real Ara validation

Goal: find out whether the builder and applier work on the real character skeletons.

- Write `tools/review/posing_ara_check.gd` (a `SceneTree` script). For each canonical Ara body (female and male
  GLBs in `art/characters/ara_runtime/`, if present in the checkout or the CI artifact), instantiate it, find
  the `Skeleton3D`, call `ArmRigBuilder.from_skeleton` for both sides, and print: bone names matched, shoulder
  position, segment lengths, hand length, frame vectors, and whether each frame vector is plausible (right near
  the model's lateral axis, up near +Y).
- Then solve a nose poke with `ArmPoseSolver` using a target you derive from the head bone (document how) and
  apply it with `PoseApplier`. Print whether the solved elbow, wrist and fingertip bones landed within 2 mm.
- If bone names do not match, fix **only** the alias lists in `scripts/posing/arm_rig_builder.gd` and add a
  test case to `tests/test_posing_arm_rig_builder.gd` with a skeleton using the real names.
- Report: which Ara variants worked, which did not, and exact errors. Do not guess at fixes outside aliases.

## Task 2: preview scene

Build `scenes/dev/posing_preview.tscn` plus `scripts/dev/posing_preview.gd`. No new physics logic.

- Shows one character (synthetic fixture skeleton if no Ara is available).
- Controls: body (adult/small), helmet on/off, peak force slider (0-20 N), play/pause, scrub time.
- Draws the capsule proxies (wireframe) and the target point. Shows text: phase, pose valid/invalid with
  reasons, elbow flexion, wrist deviation, min clearance, pad compression, target compression.
- All numbers come straight from the module outputs.
- Capture a screenshot per case (bare, helmeted) using the existing review-capture pattern in `tools/review/`.

## Not your job

Procedural deformation, garments, landmarks, IK for legs or fingers, tuning materials or limits. Those are
designed separately.

## Task 3: head look, torso lean and follow checks (stacked on the posing PR)

The head-look layer, torso lean/follow modifier, idle regression guard and real-rig probe are integrated. Remaining work in this task is the real-Ara validation and preview evidence below.

1. Run `tools/review/ara_head_look_probe/probe.gd` with `--fixed-fps 60` against **every** character GLB under
   `art/characters/` (pass the paths after `--`). It builds the layer on each native skeleton and checks the head and
   eyes hit a target. Report which characters get which roles and any FAIL.
2. Extend the probe so that for every character with an animation source (everything retargets onto the carrier) it also
   runs the R9 idle check (an idle layer leaves a playing `Walk` untouched) and R12 (look and release cycles return to the
   animation). Report numbers. Do not change `scripts/posing/` to make a character pass; report it.
3. In the preview scene from Task 2, draw a debug gaze ray from each eye and the head along the axis the layer chose
   (`layer.rig["bones"][role]["forward_axis"]`), and add controls for lean (forward, side, twist), weight, and a look target
   you can drag. Capture screenshots: neutral, lean 20, look 130 degrees to one side (the chest should follow), and the
   nose-poke reach while the torso leans. We need to see whether the iris and face point along the ray (on Ara the bone axis is
   about 3.3 degrees off the body forward), and that the hand holds its goal when the torso moves.
4. Do not wire the layer into `AraCharacterActor`. That needs the owner's approval.

## Task 4: finger grip and face touch (code integrated; Ara validation remains; sword remains research only)

The finger-grip layer, extracted Ara grip data, face-touch integration test and grip probe are integrated. Read `docs/posing/FINGERS_AND_TWO_HANDED_SWORD.md` for the measured hand pose and the explicit limits of the sword research.

1. Run `tools/review/ara_grip_probe/probe.gd` (`--fixed-fps 60`) and report. Then extend it to every character GLB: build the layer,
   check `has_hand` for both hands and that G1 (the extracted fist reproduces the sword clip's) holds. Report which characters
   lack finger bones or differ. Do not change `scripts/posing/` or the grip data to make a character pass; report it.
2. In the preview scene, add controls: grip amount per hand, per-finger sliders, and a hilt capsule you can place on the hand with
   a visible capsule. Capture screenshots: free fist, partial grip, and a hilt capsule in one hand with the contact stop. Two-handed sword support is not implemented.
3. The face-touch check on real Ara used a nose point estimated from the eye bones. Capture screenshots of look down 35 degrees and
   touch the nose with `Idle` and `Walk`, with the estimated point drawn. We need to see whether the fingertip meets the nose.
4. Do not invent a sword model. Report that `art/characters/ara_runtime/props/` does not exist.

## Task 5: PoseDirector and arm reach coordination (code integrated; validation remains)

The independent posing stack now includes `PoseDirector`, `PoseTargetRegistry`, `PoseScript`, `PoseAnchorRecorder`, and the production `ArmReachLayer`. Patch 7 adds `ArmReachPlanner` and routes the reach layer through it. The planner tracks elbow swivel, prefers a straight wrist, bounds per-frame bone turns, and holds at the reach boundary when the target cannot be followed.

- The director coordinates head look, torso lean, arm reach and finger grip; it owns limb claims and reports conflicts.
- Pose scripts are validated before playback. Named registry targets can refer to another character's recorded final pose.
- Two-handed sword support is deliberately excluded. The sword notes are research only; no sword solver, sword actions, or sword-specific runtime tests are included.
- Run `test_posing_arm_reach_layer.gd`, `test_posing_arm_reach_planner.gd`, and `test_posing_pose_director.gd` with `--fixed-fps 60`.
- The real-Ara stage scene, GLB-by-GLB capability audit, and visual screenshots are still outstanding.
- Do not wire PoseDirector into `AraCharacterActor`; that requires the owner's approval.
