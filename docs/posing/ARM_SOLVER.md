# Arm solver: how a reaching arm is chosen

`ArmPoseSolver` (analytic two-bone IK, joint limits, body collision capsules) answers "is this pose valid". Choosing WHICH
pose, frame after frame, as a goal moves, is `ArmReachPlanner` (`scripts/posing/arm_reach_planner.gd`). `ArmReachLayer` uses it for
every reach. This document is what was measured, what the planner does, what went wrong on the way, and what is still wrong.

Reproduce every number here: `godot --headless --path . --script res://tools/review/arm_solver_bench.gd -- oracle`
(synthetic skeletons, two body proportions). `tests/test_posing_arm_reach_planner.gd` asserts the main ones.

## What was wrong

The old reach held the hand along the line from the shoulder to the goal and took the first valid elbow swivel it found.
Measured on moving goals:

1. **The hand direction was thrown away.** A reach cares where the fingertip ends up, not where the hand points, but a hand
   along the line forces a bent wrist whenever the elbow is bent. An overhead loop failed on 40 of 150 frames (adult), a
   cross-body sweep on 125 of 150, and in a random walk of the goal the arm was on the goal on only 61 per cent of frames
   (adult) and 77 (small), although a brute-force search showed valid poses existed.
2. **The elbow sat on the edge.** "First valid swivel" is the edge of the valid range: the elbow or hand passed 0 to 6 mm from the
   torso on several paths.
3. **The swivel itself never jumped** (this was the first guess; it was wrong). The failures were all validity.

## What the planner does

- **Straight wrist, exactly.** If the forearm and hand are one straight rod of length `fore_len + hand_len` from the elbow to the
  fingertip, the arm is the ordinary two-bone IK with a longer second bone. No iteration. What is left free is one angle (the
  "straight swivel"), so continuity is a one-dimensional problem. The test checks the elbow against that IK and the swivel
  mapping back to `ArmPoseSolver`'s convention.
- **Tracking.** Each frame starts from last frame's straight swivel, and only looks a few degrees either side (`track_deg`) for
  something with more room (`margin_m`, 15 mm) or that is the only valid choice. Nothing can pop because nothing far is tried.
- **Bent wrist, only when a straight one is not valid.** Starting from last frame's hand direction; if that has no valid swivel it
  tries hand directions in rings of 4, 8 and 12 degrees around it and takes the smallest ring that works, so the hand slides
  along a joint limit instead of freezing on it.
- **Waiting at the edge.** If the goal cannot be followed in that branch, the fingertip moves to the farthest feasible point
  on the way (bisection) or holds exactly where it was, and the result says `clamped`. It never searches the whole swivel
  circle unless the held pose itself has become invalid.
- **A bound on bone turn.** If the pose found would turn an arm bone more than `max_bone_turn_deg` (20) in one frame, the
  fingertip moves only as far as that allows (first guess: the fraction `limit / turn`, then halving). Near a folded arm a 2 cm
  fingertip move can otherwise swing a bone 40 to 76 degrees.
- **A bound on fingertip speed** (`max_step_m`, which the layer sets to its goal speed times the frame time) and on hand
  direction change (15 degrees).
- `fixed_dir` keeps the caller's hand direction and only chooses the swivel (with the same margin preference).

## Results (synthetic skeletons)

Fixed paths, right arm, 150 frames at 60 fps. "On goal" = valid and the fingertip within 5 mm. Plain = the old behaviour.

| Path (body) | On goal: plain → planner | Min clearance m: plain → planner |
|---|---|---|
| circle (adult / small) | 150 → 150 / 150 → 150 | 0.006 → 0.015 / 0.007 → 0.015 |
| figure8 (adult / small) | 150 → 150 / 150 → 150 | 0.012 → 0.018 / 0.013 → 0.018 |
| overhead_loop (adult) | 110 → 150 | 0.037 → 0.039 |
| cross_body (adult / small) | 25 → 81 / 39 → 85 | 0.000 → 0.000 (both) |
| vertical (adult / small) | 133 → 138 / 140 → 140 | 0.017 → 0.017 / 0.016 → 0.017 |

The rest of cross_body and vertical is out of reach: for cross_body a brute-force search over 300 hand directions and 36 swivels finds
no valid pose from frame 81 on, and the vertical path leaves the arm's reach (the layer clamps those goals). Largest bone turn on
any of these paths: 8.7 degrees.

Random walk of the goal (6 seeds x 600 frames, up to 1.5 m/s, mostly within reach):

| | Plain, adult | Planner, adult | Plain, small | Planner, small |
|---|---|---|---|---|
| On goal | 61.3% | 93.0% | 76.8% | 96.4% |
| Invalid frames | 1392 | 0 | 835 | 0 |
| Largest bone turn in a frame | 17.2 | 19.5 | 13.6 | 14.4 |
| Longest stretch off the goal | 124 frames | 128 | 83 | 37 |
| Cost per frame, average / worst | 311 / 2753 us | 79 / 3016 us | 213 / 1205 us | 92 / 3469 us |

(The planner is cheaper on average because the plain solver spends its time on failing swivel searches.) Holding frames cost about
0.7 ms on average and up to about 4 ms per arm.

## What went wrong on the way (each found by measuring)

1. **Re-aiming the hand along the forearm until the wrist is straight** converged slowly and oscillated: at one frame the bend went
   86, 62, 36, 26, 17, 14, 14, 19, 27 degrees. Replaced by the exact solution above.
2. **A cost for changing the hand direction** only delays a jump until the saving outweighs it. The hand direction stuck for 15
   frames with the wrist bending to 60 degrees, then jumped 64 degrees in one frame. Continuity needs a rule (a gate and a
   rate limit), not a weight.
3. **Searching the whole swivel circle when the tracked range closed** made the planner valid on every frame and produced
   jumps: upper arm 169 degrees, hand direction 103 degrees, swivel 180 degrees, in a few frames of 3600. Replaced by waiting.
4. **Bone turn near a folded arm.** All the remaining big turns were at a fingertip 0.19 to 0.25 m from the shoulder with the elbow
   at 147 to 150 degrees. Hence the turn bound.
5. **A bent wrist that could not change its hand direction stuck at the elbow limit** (flexion exactly 150.0) and stayed there
   up to 258 frames, although a brute-force search found a valid pose 4 degrees of hand rotation away, and the straight
   path to the goal was feasible in every sampled stuck frame. Hence the rings.
6. **A turn limit that did not guarantee progress** (it tried only 50% and 25% of the step and then froze) was found by the test. Hence the
   proportional first guess.

## Still wrong, or not measured

- **Some stuck frames remain.** The brute-force oracle found that in the small body 7 of 21 sampled lagging frames (adult: 2 of 41)
  have a valid pose along the whole path to the goal that the planner does not take: it is still in a branch that does not
  connect. The hand catches up when the goal comes back, but it can wait for a while (longest 128 frames adult, 37 small).
  A real fix is planning ahead over the swivel circle (dynamic programming) for goals whose path is known, such as a script.
- **The walk keeps the body still.** If the torso moves under a held pose, the held pose can become invalid and the planner then
  searches everywhere, which can jump. Not measured.
- Hand roll and forearm twist are not planned; the body is a set of capsules, not a mesh with clothes; and none of this has run on the
  real Ara rig. The numbers are for the synthetic skeletons.
- The 20 degree per frame bound is 1200 degrees a second at 60 fps: a hard cap against pops, not a statement that motion is natural.

## Bringing this to the two-handed sword

`TwoHandGripSolver` has the same disease with more freedom: sign, roll about the hilt and swivel are chosen greedily, with
a wide search when the nearby range closes, and `TwoHandSwordLayer` hides the jumps with a chase filter and a speed cap
(`TWO_HANDED_SWORD.md`, problem 1; the cap clips a real discontinuity in the nominal swing). The same method applies:

1. Track the previous (sign, roll, swivel) in a small window; never search the whole range except to start.
2. When stuck at a limit, slide roll (rings of a few degrees) before giving up, as hand direction does here.
3. Bound the bone turn per frame and hold or creep when the goal cannot be followed, replacing the chase filter and the cap.
4. Measure with the same kind of brute-force oracle over roll, swivel and sign, and use the numbers in
   `test_posing_swing_continuity` (cap engagements and jump flags of 0, abrupt stops under the bound) as the acceptance test.
