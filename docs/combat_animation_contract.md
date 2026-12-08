# Combat animation contract

This is the combat-specific profile of the broader [character performance and interaction contract](character_performance_contract.md). The shared actor capabilities, time-based performance timeline, equipment geometry, contact solving, balance, and capture principles apply equally to combat, dialogue, romance, and ordinary world actions. Keep combat rules here; do not create a separate combat-only posing or interaction framework.

This is the shared authoring and runtime contract for combat animation. The Wren/Aldric sword clash is the first reference interaction. New attack, defence, reaction, and weapon-specific animations should follow these rules rather than inventing their own timing or stance conventions.

## 1. Combat action boundaries

- Every ordinary combat action starts from a validated **front-forward fighting stance** and ends in a validated front-forward fighting stance.
- The stance may use either foot forward. The rear foot is turned outward by a modest, natural angle; it is not forced to point straight ahead.
- At the action boundary, the actor's root/pelvis reference is at the centre of its occupied hex, within the configured placement tolerance, and the actor faces one of that hex's six edges (60-degree increments).
- The projected body centre of mass is supported by the feet. Runtime validation should use a stable body-mass approximation (pelvis, torso, head and limb segments), not literal organ weights. A practical first approximation is the projected pelvis/torso mass centre and the midpoint of the planted feet, bounded by the support polygon.
- These boundary requirements do not apply to explicit terminal or incapacitated outcomes: dead, prone, knocked down, airborne, or otherwise unable to stand. Those outcomes must be represented as explicit action results, not accidental bad recovery poses.
- An animation may temporarily pass through other recognised martial-arts stances. Each planned step must name its intended intermediate stance and purpose (advance, retreat, evade, brace, pivot, etc.).

## 2. Default guard and weapon pose

- Each weapon definition supplies a canonical resting/guard transform, hand grip transform, hand IK target, and allowed hand(s). The character's hand is solved to the grip; the weapon is not independently rotated away from the hand.
- One-handed sword guard: hilt below tip (blade points upward); tip farther from the torso than the hilt; blade rolls inward across the wielder's centreline (for a right-hand grip, tip trends toward the left eye). Mirror this definition for a left-hand grip.
- Shield, off-hand weapon, and dual-wield configurations supply their own grip/guard definitions. A missing or incompatible hand is a capability failure, not a reason to silently use a different pose.
- Returning to guard must blend through a valid hand/weapon solution; never snap the prop while leaving the hand behind.

## 3. Attack intent and trajectories

An attack is authored as a trajectory, not just a final sword pose. It declares:
- weapon and grip configuration;
- attack path (start, intermediate samples, and end);
- intended target region (for example head/neck, torso, or limb);
- intent: hit (would intersect the target if undefended) or miss (must not intersect);
- timing window and contact speed/profile;
- required approach stance and recovery stance.

A hit attack must intersect the target's swept volume in the absence of a defence. A miss attack must remain outside it. Validation must test the full swept blade volume, not only the end pose. For a block test, also run the same attack path without the defender's intervention and prove that the head/neck target is threatened.

## 4. Defensive interception

- A defence is a response to a specific incoming trajectory and target region. It must not play merely because an attack animation exists.
- The defender's weapon/shield intercept point is derived from the attack path and the defender's available equipment and reach.
- For the initial sword-versus-sword block, the desired contact is at approximately two-thirds of the usable blade length from each grip. Compute both points from the actual weapon grip transforms and blade axes; solve the defender's hand/weapon IK to meet the incoming blade there.
- Validate that the two blades intersect at the intended points, at the same time, with a non-parallel crossing angle and tolerable penetration. A visually close pair of swords is not a block.
- Later response selection must consider right-hand weapon, left-hand weapon, shield, dual wield, free hands, reach, and stance. Do not hard-code every defender as a right-handed swordswoman.

## 5. Footwork, balance and approach planning

- Plan root travel and foot placements together. A step includes a foot path, support-foot choice, pelvis/torso/head compensation, and a named resulting stance.
- The projected centre of mass must remain plausibly supported throughout the step, with an allowance for controlled dynamic lean during acceleration and deceleration.
- A step may be a short advance, lunge, passing step, retreat, sidestep, or pivot. Select the step based on the required range, facing, target line and recovery stance.
- Calculate the required number of steps from measured grip-to-target distance, weapon reach, and a conservative stride limit. Do not enlarge the sword reach or relax collision tolerances to hide insufficient approach.
- For a sword strike, derive usable reach from the actual equipped weapon's sampled attack trajectory and the intended contact point on the blade. Preserve the sampled shoulder, elbow and wrist pose; do not add maximum arm extension to blade length or treat the blade tip as the contact point. If the action must tolerate a small target retreat, validate that displacement against the target proxy before accepting the approach distance.
- Combat actions that cross hexes must explicitly record their path and occupancy implications. At action boundaries, return to the centre of the actor's occupied hex and a hex-edge facing.

## 6. Coordinating attack and footwork

The swing and approach are one timed action:
- Measure the initial distance and calculate the approach path and expected arrival time.
- Estimate the weapon trajectory's travel time to the target. Start the arm/weapon phase during the approach so the blade reaches the target window as the body arrives in range.
- Do not start the swing so early that it passes the target before the attacker arrives; do not wait until the feet stop before beginning the swing.
- Re-evaluate distance during the approach. If the target moves or the predicted contact window is missed, retime or abort the attack rather than forcing a false contact pose.
- The defender's reaction is synchronised to the incoming blade crossing its reaction threshold, not simply started on the same frame as the attack.

## 7. Validation and reusable content

Every authored combat interaction should provide:
1. valid entry stance for all participants;
2. declared attack intent and target;
3. a no-defence trajectory test proving hit/miss intent;
4. planned steps with intermediate stance and balance checks;
5. timed attack/defence synchronisation;
6. equipment-compatible defensive IK;
7. validated contact or validated miss;
8. valid recovery stance, unless an explicit incapacitated/dead result applies.

Build reusable layers: weapon grip/guard profiles, attack trajectory profiles, step/stance planner, attack timing planner, defence/interception solver, and reaction profiles. Keep character-specific animation clips as motion sources; keep combat rules and validation in shared systems. The Wren/Aldric example must become one data-driven profile, not a one-off special case.
