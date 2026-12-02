# Head look-at, torso lean and torso follow

Makes a character's neck, head and eyes follow a target, lets the chest help with far targets, and lets the torso
lean, all layered on top of whatever animation is playing. The look is **configuration of Godot's built-in
`LookAtModifier3D`**, not a new solver. The torso is a small additive modifier (about 100 lines, no IK).

Files: `scripts/posing/head_look_rig_builder.gd`, `head_look_layer.gd`, `torso_lean_modifier.gd`,
`data/posing/head_look_limits.json`; tests `tests/test_posing_head_look_*.gd`, `test_posing_look_idle.gd`,
`test_posing_torso.gd`, `test_posing_torso_arm_order.gd`; real-rig probe `tools/review/ara_head_look_probe/`.

## Use

```gdscript
var layer = preload("res://scripts/posing/head_look_layer.gd").new()
actor.add_child(layer)
layer.setup(body_skeleton)                    # after the retargeter has been added to the skeleton
layer.look_at_node(other_actor_head_marker)   # followed every frame
layer.look_at_position(Vector3(2, 1.6, 4))    # or a fixed world point
layer.set_lean(forward, side, twist)          # degrees; + is forward, to the character's right, turn right
layer.set_weight(0.0)                         # fade everything out, e.g. while sleeping; 1.0 = full
layer.clear_target(); layer.clear_lean()      # ease back to the animation
layer.ensure_last()                           # call if anything else is added to the skeleton afterwards
```

- **Order matters.** The layer adds one `LookAtModifier3D` per bone (neck, head, left eye, right eye) to the
  skeleton **after** the retargeter. A modifier later in the child order wins; an earlier one is overwritten
  (`tools/review/ara_layering_probe`).
- **Axes are derived, not assumed.** `LookAtModifier3D` needs each bone's local "forward" axis and its yaw axis.
  On the Ara rig the head's forward is +Z but the eyes' is +Y, and other rigs differ again. The builder derives
  them per bone from the rest pose and the character's own frame (right = left arm to right arm,
  up = hips to head, forward = up x right). A bone whose axes are more than about 45 degrees from the frame is skipped
  rather than aimed wrongly.
- **The turn is shared.** Each modifier aims fully at the target, so with no share the neck would take the whole
  turn until it hit its limit. The neck's `influence` is set to its `share` (default 0.4), so it takes about that
  fraction and the head finishes the job. Eyes aim last, from the head's final pose.
- **Limits are per side in the config.** Godot's limit angle is the **total** swing (a setting of 60 gave plus or minus
  30). The layer doubles the per-side values in `head_look_limits.json`. Values there are placeholders.
- **Transitions.** `transition_s` (default 0.25) eases both acquiring and releasing a target.

## What was verified

**CI-safe tests (synthetic skeletons, 7 mutation checks all caught):**
- Axis derivation on aligned, rolled and twisted bone rests; skipping ambiguous bones; missing neck, eyes or head.
- Aim within 0.5 degrees (eyes 0.7) inside reach on a skeleton under a 180 degree yawed parent, with aligned and with
  rolled bones; limits hold for an out-of-reach target and it reports the shortfall; neck share; eyes close part of the
  gap; weight 0, 0.5, 1 behave; clearing returns to the animation; following a moving node; `ensure_last` ordering; teardown.

**Real rig (`tools/review/ara_head_look_probe`, run with `--fixed-fps 60`, all expectations held):**
the layer on the real Ara carrier behind the real retargeter: derived axes match what was measured by hand;
aims inside reach with `Idle` paused; stays on target through 1.5 s of `Walk`; neck share and limits hold;
real-time ease-in and ease-out over 0.75 s without overshoot; weight 0 hands the head back to the animation.
On `tavern_patron` it builds neck and head only (no usable eye bones); on `snik_fangtooth` all four bones.

## Not verified, and known limits

- **Gaze direction versus the face.** On Ara the head bone's forward axis is about 3.3 degrees off the body's forward
  (eyes about 2.3), because the rest pose leans slightly. The layer aims the bone axis exactly. Whether the face and
  iris point along that axis or along the body frame was not checked visually. This needs a debug gaze ray in the preview scene.
- **Not wired into the game.** `AraCharacterActor` does not use it yet. Doing so changes production behaviour and needs approval.
- **No choice of what to look at, and no gating.** Nothing decides who to look at, and nothing sets the weight to zero for
  sleeping, lying down or crouching. That policy belongs to the caller.
- **Portraits** use a duplicated model and are not covered.
- **Only yaw and pitch.** No head roll, blinking, saccades or idle eye movement.
- **Other rigs:** only `tavern_patron` and `snik_fangtooth` were checked beyond the carrier; the other 30 character GLBs were not.
- **Helmets and other `BoneAttachment3D` props on the head** should follow the head bone; not tested.
- **Related, not evaluated:** Godot 4.7.2 also ships `TwoBoneIK3D`, `CCDIK3D`, `FABRIK3D` and others. The arm solver in the
  posing slice was written without comparing against them. Its contact, collision and swivel-search logic has no
  obvious built-in equivalent, but that is an expectation, not a finding.

## Suggested integration (needs approval, not done)

1. In `AraCharacterActor.configure`, after the retargeter is added, create the layer and call `setup(body_skeleton)`.
2. Expose `look_at_node`, `clear_look_target` and `set_look_weight` on the actor.
3. Gate the weight by activity: 0 for `Sleep`, `Lie down`, `Crouch idle`; a short ramp otherwise.
4. Use it first for speaker and listener during player dialogue and camp banter.
5. Test: on Wren, Aldric and a Hollowmere NPC, the head reaches the target while `Idle` and `Talk` play and returns to the
   animation after `clear_look_target`.
