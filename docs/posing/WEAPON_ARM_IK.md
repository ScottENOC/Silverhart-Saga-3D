# Weapon arm IK

## Scope

A weapon grip is a three-joint pose problem, not a three-bone deformable chain:

1. Shoulder positions and orients the upper arm.
2. Elbow bends the forearm to reach the grip.
3. Wrist aims and rolls the hand, carrying the rigid weapon with it.

The sword is not an articulated segment and is never independently rotated to fake contact.

## Solver contract

`scripts/posing/weapon_arm_pose_solver.gd` composes the existing analytic two-bone arm solver with the equipment grip solver.

Inputs are all measured in the same rig space:

- authored weapon grip origin;
- wrist-to-grip offset measured from the actual hand/attachment;
- desired wrist-to-grip hand axis;
- current hand axis and current blade axis from the live attachment;
- desired blade axis;
- optional collision exclusions and previous elbow swivel.

The solver first aims the hand axis toward the grip direction. It transports the current blade axis through that same hand rotation, then solves the remaining wrist roll around the hand axis. If the desired blade axis has a different component along the hand axis, wrist roll cannot reach it; the solver rejects the pose rather than silently changing the weapon angle.

For the arm solve, the solver copies the measured arm rig and substitutes the measured wrist-to-grip distance for the fingertip length. The source rig is not mutated. Shoulder/elbow/wrist positions, bone lengths, joint limits and collision proxies remain governed by the existing arm solver.

The result includes:

- ordinary arm reachability and joint diagnostics;
- `weapon_valid`;
- `hand_roll_rad` for the hand bone;
- solved blade axis and angular error;
- the exact grip target and measured wrist-to-grip offset.

`scripts/posing/weapon_pose_applier.gd` applies the arm pose and wrist roll to the hand bone. Any weapon attached to that hand follows the resulting skeleton transform. It does not modify the weapon node or attachment transform.

## Important constraints

- The caller must supply the live attachment's measured grip offset and axes. Do not substitute a generic hand length or a guessed sword axis.
- The desired blade axis must be compatible with wrist roll around the hand axis. A different blade pitch requires a different hand direction / arm target, not more roll.
- The solver reports unreachable grips and invalid wrist orientations; it does not stretch bones or move the sword independently.
- This first increment solves one hand and one rigid weapon. Two-handed grips, shield-plus-weapon coordination, full torso balance and animation blending remain separate extensions.

## Validation

`tests/test_posing_weapon_arm_solver.gd` covers adult and smaller proportions, both arms, preserved upper-arm and forearm lengths, grip-origin accuracy, wrist blade alignment, unreachable targets, incompatible blade pitch, and application of wrist roll to the actual hand bone on a synthetic skeleton.

The test uses synthetic rigs. A real Ara GLB capture is still required before treating the solver as visually validated on production characters.
