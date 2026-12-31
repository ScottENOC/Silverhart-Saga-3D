# Combat exchange animation

One attack between two fighters in adjacent hexes, played as a single timed exchange.
Animation only presents a combat result; it never changes a roll, damage or position.

## Pieces (`scripts/combat_anim/`)

| File | Job |
|---|---|
| `duel_body.gd` | One character's body. Measures proportions from the rig and turns a world-space frame (root, pelvis, torso, feet, sword grip + blade direction, off hand, gaze) into bone rotations. Feet stay planted, the pelvis drops when legs run out of reach, the blade gives way when the wrist would fold past 80 degrees. |
| `duel_exchange.gd` | Plans an exchange from `(attacker, defender, result)` and samples it at any time. Pure maths, no scene. |
| `duel_modifier.gd` | `SkeletonModifier3D` that applies the current frame after the retargeter. `weight` fades back to the clip (falls). |
| `duel_player.gd` | Borrows both actors' roots, plays the exchange, hands them back at their hex centres and holds the ready stance. |
| `combat_animation_presenter.gd` | Entry point: `present(result, actor_by_id, simulation)` returns seconds played, or 0.0 if skipped. |

`WorldRoot` owns `CombatAnimationWorldService`, which subscribes directly to `WorldSimulation.combat_action_resolved`. It obtains current actor presentations through the location's registry adapter and asks the shared `CombatEncounterController` to preserve the next-action pause. `HollowTankard` does not create or own the combat controller or animation presenter.

## One idea

Every outcome is the same swing aimed at a different point. The planner works out where the
attacker must stand and how to hold the sword so the blade lands exactly on it:

| Result | Aim point |
|---|---|
| hit | a body target (shoulder, chest or hip, by strike) |
| parry | a point on the defender's blade |
| block | the shield face (needs a shield). The shield sits exactly where `shield_mount.gd` puts it: 9 cm along the forearm from the fist, face 8.4 cm out, with the forearm in the shield's plane. Block poses keep the forearm upright so the face points at the attacker. |
| miss | a body target, with the whole swing stepping short |
| dodge | a body target the defender then steps and leans away from |

Hit, parry and riposte come from combat. Miss, dodge and block are chosen here with a separate
random generator (block only when the defender has a shield).

## Rules the code keeps

- Both fighters start and end at their own hex centre and never leave their own hex.
- The attacker ends facing the defender.
- A defender who parries, blocks or dodges turns to face the attacker and stays facing them. A defender who is only hit, or whose attacker simply misses, keeps their original facing.
- Heights and leg or arm lengths are measured per character. A much shorter attacker uses low or side cuts; a much taller one does not chop overhead.
- Contact is exact (blade point on target to well under 1 cm in the tests).
- After the exchange, living fighters stay in the ready stance until they are moved or combat ends.

## Hands

- **Sword:** the prop's origin is the grip centre and its blade runs along the knuckle line, within 3 mm of the fist centre on both Ara bodies. The solver keeps that hand-local relationship, so the sword stays in the clip's fist and the blade lands where planned (0.000 m / 0.0 degrees against the prop in the live pipeline). Finger shaping is the clip's fist; `FingerGripLayer` was tried and changed nothing measurable.
- **Shield:** `ShieldMount` follows the posed hand and forearm without changes; its board face matches the predicted block point to about 2 mm.
- **Not fitted:** thumb wrap and fist tightness around a 27 mm hilt are the clip's own (see `FINGERS_AND_TWO_HANDED_SWORD.md`). Worth a look on screen.

## Tuning

Constants at the top of `duel_exchange.gd` (`CONTACT_T`, `BLADE_CUT_M`, `BLADE_BIND_M`,
`MAX_ADVANCE_M`, `MAX_DEFENDER_ADVANCE_M`), the `_guard_*` and `_wind_pose` / `_follow_pose`
tables for stance and swing shapes, and `MAX_WRIST_BEND_DEG` in `duel_body.gd`.

## Tests and tools

- `tests/test_posing_combat_exchange.gd`: about 430 exchanges across four body sizes, every starting facing, every outcome and strike, riposte, defeat and a height step. Checks contact, parry gap, miss clearance, planted feet, hex bounds, continuity, end position and facing.
- `tests/test_posing_combat_animation_player.gd`: the live path through the presenter, including stance hold and release.
- `tools/anim_lab/render.gd` and `live.gd`: still frames of exchanges for review (need a display; see the header comments).

## Not done yet

- Protector Parry and Shield Other (a third fighter): the presenter skips these.
- Feints, mounted fighters, creatures, weapons other than the sword and the bow (see `BOW_EXCHANGE.md`).
- `state.facing_direction` is not updated by the animation. The visual facing is the truth for now.
