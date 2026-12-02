# Pose director: how to make a character do things

The goal: describe an animation in plain words ("Wren looks at the door, reaches for it, then lets go"), have a short
script written for it, and see one or more characters do it, with several limbs working together over whatever animation
is already playing.

`PoseDirector` is the one object per character that makes that possible. It owns the posing layers, keeps them in the right
order, stops two of them fighting over a limb, and plays timeline scripts. Characters interact by sharing one
`PoseTargetRegistry` of named places ("wren.head", "stage.door").

## What a character can do today

| Verb | Does | Layer |
|---|---|---|
| `look_at` / `stop_looking` | Chest, neck, head and eyes attend to a target | head look |
| `lean` | Torso lean and twist, in degrees | head look (torso) |
| `reach` / `stop_reach` | One arm reaches a target; the hand glides there and eases in and out | arm reach |
| `grip` / `release_grip` | Close a hand into a fist (amount 0 to 1) | finger grip |
| `relax` | Give everything back to the animation | all |

**Not implemented: legs and feet.** There are no leg verbs; a script that uses one is rejected with that message, and
`capabilities()` reports `legs` and `feet` as false. Also not there: hips, whole-body moves, finger-by-finger poses in a script,
and anything about clothing or body physics.

## A script

A script is plain data (JSON or a Dictionary). `at` is seconds from the start.

```json
{
  "name": "look_and_point",
  "steps": [
    {"at": 0.0, "do": "look_at", "target": "stage.focus"},
    {"at": 0.4, "do": "reach", "side": "right", "target": "stage.focus"},
    {"at": 1.6, "do": "stop_reach", "side": "right"},
    {"at": 2.0, "do": "stop_looking"}
  ]
}
```

This file is `data/posing/scripts/look_and_point.json`. Arguments per verb are listed in `scripts/posing/pose_script.gd`
(`VERBS`). Targets are a registry name, a world point `[x, y, z]`, or (in code only) a `Node3D` or `Callable`.

`PoseScript.validate()` runs before anything plays and says exactly what is wrong: an unknown verb, a typo in an argument,
a missing `side`, a bad time, a leg verb. An unregistered target name is a warning (it may be registered later) and the step
fails at run time with the list of registered names. A script with errors does not start. Steps that fail while running are
logged (`script_log()`), reported on the `step_failed` signal, and the script carries on.

## In code

```gdscript
var registry := PoseTargetRegistry.new()
var wren := PoseDirector.new()
add_child(wren)
var caps := wren.setup(wren_skeleton, {"id": "wren", "registry": registry})   # which limbs this rig supports
wren.look_at("aldric.head")
wren.reach(&"right", "aldric.fingertip_right")      # every action returns {"ok": bool, "reason": String}
wren.play_file("res://data/posing/scripts/look_and_point.json")
```

`setup` registers `<id>.head`, `.chest`, `.hand_right`, `.hand_left`, `.fingertip_right`, `.fingertip_left`.
Add your own with `registry.set_point(name, pos)` or `registry.set_node(name, node, offset)`.
`director.status()` returns everything a debug display needs; it computes nothing itself.

## Limbs and ownership

Two actions on the same limb would silently fight, and the later modifier would win. Instead an action claims what it needs,
and a clash fails with the reason:

| Action | Claims |
|---|---|
| `reach(side)` | `arm_<side>` |
| `grip(side)` | `hand_<side>` |
| `lean(...)` | `torso` |

A refused claim takes nothing (no limb is left half-claimed). Release with the matching `stop_` / `release_` call, or `relax()`.
`look_at` has no claim: only the director drives the head.

## Facts the design rests on

- **Chain order** inside the skeleton's modifiers (a later one wins): torso, look, arm reach, fingers, and last the
  anchor recorder. `ensure_chain()` restores it if something else is added afterwards. An arm reach must run after the torso
  moves the shoulder, or the hand is dragged off its goal.
- **Aiming at another character needs a recorder.** `Skeleton3D.get_bone_global_pose()` read from outside that skeleton's update
  pass returns the pose before its modifiers ran. The first version of the two-character test aimed at the other
  character's hanging, un-reached hand and was 0.4 m out. The director now records final bone poses in a modifier that runs
  last (`pose_anchor_recorder.gd`), and registry names read from it. Consequence: a target is up to one frame old.
- **Continuity lives at the goal and in the planner.** A reach target glides at `goal_speed_m_s` (default 3 m/s) from where the animation's
  fingertip is, instead of snapping. `ArmReachPlanner` tracks swivel, prefers a straight-wrist solution, limits per-frame bone turns,
  and holds/bisects at a reach boundary rather than making a sudden invalid pose. A reach beyond the arm's length is clamped and
  reported (`clamped`, `shortfall_m`). If no valid pose exists (a joint limit or a body collision) the animation is left alone for
  that frame and `result(side)["valid"]` is false.
- `reach` places the fingertip, not the wrist. By default the fingers point along the line from the shoulder to the goal; pass
  `hand_dir` to choose. Pass `touch: ["head"]` when the hand is meant to touch a body part, or the solver treats it as a collision.

## Tests

| Test | Needs `--fixed-fps 60` | Covers |
|---|---|---|
| `test_posing_arm_reach_layer` | yes | reach, both arms, moving target, clamping, glide speed, fade, release, idle |
| `test_posing_arm_reach_planner` | yes | tracked swivel, straight wrist, turn bounds, reach-edge continuation, random-walk benchmark |
| `test_posing_pose_director` | yes | capabilities, chain order, ownership, bad targets, script validation, a script file, failing steps, relax, a moving look target, two characters meeting |

The frame-time tests refuse to run without the flag. Both were mutation-checked: 8 mutations of the reach layer and 16 of
the director, registry, script and recorder code are each caught. The two-character test failed against the mutation that
reads the pre-modifier pose, which is the bug described above.

## What is verified and what is not

**Verified by the patch's tests and synthetic moving-goal benchmark** (Godot 4.7.2, synthetic skeletons, two body proportions): the planner improves goal tracking and bounds per-frame arm turns. This is not a substitute for visual validation on Ara GLBs.

**Not verified:**
- Nothing here has run on the real Ara rig or been seen on screen. `CHATGPT_BRIEF.md` Task 5 asks for the stage scene and a
  capability check on every character GLB.
- Not wired into `AraCharacterActor`. That is a production change and needs the owner's approval.
- A rig without a left arm cannot define a body frame, so the head layer does not set up on it (seen in the tests); right-arm
  reach still works there.
- Two-handed sword support is not implemented. The separate sword research notes describe the outstanding work.
- The reach layer solves each frame from scratch with a swivel hint, the same greedy approach as the sword's. It has not been
  stressed with fast target changes through awkward poses, so expect the same kind of glitch there until the planning
  solver exists (`TWO_HANDED_SWORD.md`, problem 1).

## Adding a new capability

A capability is a layer: a `Node` with `setup(skeleton, overrides) -> bool`, `chain_nodes()` (its modifiers, in run order),
and calls that claim nothing themselves. To add one: write the layer and its test, add it to `PoseDirector.setup`, give it a
place in `ensure_chain()`, add the limbs it uses to the ownership table, and add verbs to `PoseScript.VERBS`.

## Next

1. The stage scene (Task 5) so the work can be seen.
2. Real-Ara validation of the planned arm reach solver, including fast target changes through awkward poses.
3. Legs and feet: foot planting, stepping, hips. The largest missing piece.
4. Richer two-character contact (hand on a shoulder, a handshake with force), built on the same registry and the contact
   resolver.
