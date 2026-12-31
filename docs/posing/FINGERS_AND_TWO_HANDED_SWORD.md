# Finger control, and the road to a two-handed sword swing

## Short answers

**Does look, torso and arm reach work together ("look down and touch your nose")?** Yes, tested.
`tests/test_posing_look_and_touch.gd` (synthetic skeletons, aligned and rolled bones): the nose moves with the head as it
looks down 35 degrees or aside with the torso leaning; the fingertip stays on its contact target within 3 mm, the arm stays
out of the body, and the finger approach is re-planned only when blocked. On the **real Ara skeleton behind the real
retargeter**, with `Idle` and with `Walk` playing, looking down 35 degrees and then leaning: valid reach, fingertip on target,
at least 3 mm clear of the body, no re-plan needed, elbow flexion 113 to 142 degrees (limit 150). **The nose position there is
an estimate** from the eye bones (4.5 cm below and 3 cm in front of their midpoint), and nothing was seen on screen.
It exposed a real bug in the first posing patch: the default torso collision capsule's rounded cap rose a radius above the
shoulder line and swallowed the chin and nose when the head tipped down. Fixed in `arm_rig_builder.gd`.

**How much finger control was there?** None procedurally. The rig has 20 finger bones per hand (five fingers, four bones each,
three of them posed). Ara's clips pose them but never change them within a clip, and the arm solver treated the hand as one
straight rigid piece. **Now there is a finger layer** (below).

**Does Ara have a one-handed sword animation?** Yes, but only three clips are in the carrier, the one the game can play:
`Sword idle (guard)` (3.0 s), `Sword slash` (1.0 s), `Sword block` (0.8 s). `Sword combo (three cuts)` and
`Sword thrust` exist only in the player-body GLBs and are unreachable. All three carrier clips hold **both hands in a
tight fist** (finger flexion about 175 degrees), with the left hand about 36 cm from the right: a one-handed sword with the
off hand raised. **The repo contains no sword model at all.** `ara_character_actor.gd` loads `props/sword.glb`, but that folder
does not exist; the game currently logs "visual not installed".

## The finger layer

Files: `scripts/posing/finger_grip_layer.gd`, `finger_grip_modifier.gd`, `data/posing/ara_grip_pose.json`,
`tools/review/extract_ara_grip_pose.gd`, tests `tests/test_posing_finger_grip.gd`, probe `tools/review/ara_grip_probe/`.

```gdscript
var fingers = preload("res://scripts/posing/finger_grip_layer.gd").new()
actor.add_child(fingers)
fingers.setup(body_skeleton)
fingers.grip(&"right", 1.0)                                   # a free fist
fingers.grip(&"right", 1.0, {"bone": "RightHand", "a": Vector3(...), "b": Vector3(...), "radius": 0.016})   # around a hilt
fingers.set_finger_amount(&"right", "Index", 0.0)             # hold one finger straight
fingers.release(&"right"); fingers.set_weight(0.5); fingers.result(&"right", "Index")
```

- **One number per finger.** Each finger's three joints move together from the pose the animation gave them toward a grip
  pose: 0 leaves the animation alone, 1 is the full grip.
- **The grip pose is Ara's own fist, as data.** It is extracted from `Sword idle (guard)` as rotation deltas in each bone's local
  frame, so the target is `rest * delta` and applies on any rig with the same bone names whatever its rest orientation
  (tested with tilted finger rests; a mutation that ignored the rest pose was caught). Left and right are stored separately
  because the bones' local frames are mirrored.
- **Contact.** With a hilt, each finger closes as far as it can without its segments entering the hilt capsule (bisection on
  forward kinematics read inside the update pass). A finger already overlapping the hilt is left exactly as the animation had it.
- **Runs last.** Chain: torso, look, arm reaches, fingers. The hilt rides on a bone, so it must be positioned from the final hand.
- **Idle is invisible.** With no grip requested the layer writes nothing; tested against a changing animation, like the look layer.

**Verified (synthetic, mutation-checked: five mutations caught):** full, half and zero closure; weight; one finger held open; the
rule that no finger enters the hilt and any finger that stops short is touching it, measured independently from recorded joint
positions; unreachable hilt (closes fully); blocked finger; hands independent; missing finger bones skip that hand.
**Verified on the real Ara carrier behind the real retargeter** (`tools/review/ara_grip_probe`): the extracted fist reproduces
the sword clip's own fist (0.00 degrees); a relaxed `Idle` hand closes progressively (middle finger 42, 109, 176 degrees); against
a synthetic hilt inside the hand all five fingers stop at its surface with 0.0 to 0.1 mm gaps and none enters it; an idle layer
leaves a playing `Walk` unchanged (0.056 degrees).

**Not verified, and limits:**
- The real-rig hilt is a **synthetic capsule** sized from the closed hand. It proves the contact logic on real finger bones. A sword mesh is now generated by the optional CI prop workflow, but it still needs to be installed and visually fitted to the real Ara hand before we can claim the grip looks right.
- **Ara's fist is very tight** (the free cavity is about 8 mm in radius). A real sword hilt is roughly 15 to 18 mm, so fingers will
  stop at partial closure around a real hilt, which is what the contact logic is for. Nothing here shapes the thumb's wrap
  (it uses the same single-parameter closure as the fingers) or the palm.
- No hand orientation relative to the hilt: the hand must already be placed by the animation or the arm solver.
- Closure speed is a parameter (`close_speed`) but is not tuned; the default is instant.
- Not wired into the game; the other 32 character GLBs were not checked.

## Two-handed sword: what the measurements say

The obvious plan is "play Ara's slash for the right hand, and make the left hand follow the hilt with the arm solver". **It does
not work.** Measured on the real carrier (`tools/review/ara_sword_reach/measure.gd`, crude: the hilt axis is taken as the right forearm's direction, left arm
reach 0.454 m, 3% margin kept so the elbow is not locked):

| Clip | Left shoulder to a grip 10 cm below the right wrist | Frames out of comfortable reach | Worst |
|---|---|---|---|
| Sword idle (guard) | 0.46 m, constant | 100% | 2 cm over |
| Sword slash | 0.33 to 0.52 m | 51% | 8 cm over |
| Sword block | 0.46 to 0.49 m | 100% | 5 cm over |

Moving the grip closer to the right hand (0 to 15 cm) does not fix it. And the torso layer cannot help either: both shoulders and
the arm-driven wrists all move with the torso, so the left shoulder to right wrist distance is unchanged by a lean or twist
(reasoned from the geometry, not measured).

So a two-handed swing has to be built the other way round:

1. **Define a sword trajectory in the character's frame** (a parametric arc: guard, raise, cut, recover) rather than borrowing the
   right hand's path from a one-handed clip.
2. **Solve both arms to the hilt each frame** (right hand at the primary grip, left hand at the secondary grip, 10 to 15 cm apart),
   with the **torso lean and twist driving the swing**, which now genuinely helps because both arms reach from the moved
   shoulders. Ara's slash can still supply timing, legs and body weight.
3. **Fingers wrap the hilt** with the layer above, one grip per hand.
4. **A sword prop** with two grip points and a hilt capsule, attached to the right hand and driven by the trajectory.

### Proposed sequence (each a small PR with a measurable test)
1. A sword prop contract and a placeholder dev model (needs an owner decision: the real sword asset does not exist).
2. A two-arm hilt solver: both hands reach grip points on a rigid sword, over a trajectory, with limits and collision; test: both
   hands hold their grip points within 3 mm through the swing, no body penetration, on two proportions.
3. The swing generator and torso coupling; test: hands stay on the hilt while the chest twists, and the swing reaches a target arc.
4. Fingers on both hands around the hilt; test: no penetration, fingers touching.
5. Blend in and out of Ara's `Sword idle (guard)` and out to `Idle`, with weights; test: no pops.
6. Real-rig probe and screenshots (the brief covers the preview scene).
