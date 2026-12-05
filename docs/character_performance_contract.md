# Character performance and interaction contract

## Purpose

Combat is one use of the character posing and animation system, not a separate animation technology. The same character rigs, motion sources, pose layers, contact solving, timing and presentation capture must support:

- combat: attacks, parries, shield blocks, dodges, reactions and recovery;
- dialogue: listening, speaking, turn-taking, gestures, eye contact and expression;
- romance and other close interactions: approach, touch, embrace, kiss, recoil, hesitation and consent-dependent variants;
- ordinary world actions: sitting, standing, eating, drinking, crafting, carrying, opening doors and using objects;
- authored stills: dialogue portraits, conversation beats, relationship moments, journal/quest illustrations and reproducible screenshots.

Do not build a combat-only animation framework and later duplicate it for dialogue or romance.

## 1. Separate intent, performance, and presentation

A character performance has three layers:

1. **Intent** — what the action means: attack the head, intercept with shield, listen to a speaker, reach for a hand, embrace, turn away.
2. **Performance plan** — participants, targets, contact surfaces, equipment, entry/exit conditions, timing, root/foot paths, pose constraints and reactions.
3. **Presentation** — source animation clips, procedural pose layers, facial expression, camera, lighting, framing and capture.

Intent and constraints must not be encoded as scene-specific animation names. Clips are motion sources and stylistic references; they are not the authority for whether a hit, block or touch actually occurred.

## 2. Shared actor capability profile

Resolve capabilities from the actual actor at runtime:

- skeleton and bone mapping;
- measured body proportions and collision/contact proxies;
- available animation clips and facial blend shapes;
- left/right hand and foot capabilities;
- equipment attachments and their authored grip/contact frames;
- current equipment, including weapon, shield, armour and carried objects;
- available pose layers and joint limits.

A plan must query capabilities before it starts. Missing equipment, bones, clips or unreachable targets produce an explicit unsupported/alternate result. Never silently substitute a sword block for a shield block or a hand reach for a missing arm.

## 3. Common performance timeline

Represent an action as a time-based sequence of named phases and constraints, not a hard-coded frame count. Each phase can declare:

- participant and target;
- start/end conditions and optional event triggers;
- root path and facing;
- planted/support feet and foot trajectories;
- body balance and torso/head targets;
- left/right hand goals and orientation;
- equipment contact goals;
- facial expression, gaze and gesture;
- timing windows, easing and contact/reaction events.

Use a fixed simulation timestep for evaluation and a fixed capture FPS for output. Duration is the result of the plan and its constraints. Frame count is diagnostic, never an acceptance criterion.

The timeline must support synchronised multi-actor events. A defender reacts to the incoming object crossing a meaningful distance/time threshold; a conversation partner responds to a speech/gesture cue; a close interaction synchronises both participants around the same contact event.

## 4. General interaction and contact model

Contacts are typed and equipment-independent:

- point/point: fingertip, lips, hand-to-hand;
- surface/surface: shield-to-blade, palm-to-cheek, hand-to-shoulder;
- swept volume: moving blade, arm, body or carried object;
- support: foot-to-ground, seated body-to-chair;
- proximity without contact: eye contact, near embrace, threatened target.

Each contact declares the participating body/equipment surfaces, target region, allowed penetration/tolerance, approach direction, contact timing and whether the contact is intended, forbidden or merely proximate.

The solver returns both a geometric solution and reachability/validity information. It must not fake contact by moving a prop independently of its grip or by stretching a limb past its limits.

## 5. Equipment as interaction geometry

Every usable equipment definition should eventually expose:

- attachment/socket and grip transform;
- local contact geometry or collision proxy;
- usable regions and contact points;
- allowed hands and grip constraints;
- resting/guard/stowed transforms;
- tags describing defensive/offensive/support roles.

A sword attack uses the blade's swept volume. A sword parry solves a blade-to-blade contact. A shield block solves shield-surface-to-incoming-weapon contact and may distribute force through the arm and torso. These are different contact profiles using the same interaction pipeline.

Do not derive a shield block by reusing sword-blade assumptions. The shield's actual surface, grip, forearm attachment, orientation and available support determine the solution.

## 6. Balance, locomotion and action boundaries

Root movement, foot placement and body balance are one coordinated plan. A footstep includes support-foot choice, planted-foot constraints, pelvis/torso compensation and an intended intermediate stance. Character scale and measured rig proportions determine stride and reach.

For combat, retain the combat contract's hex-centred entry/exit stance rules. Dialogue and close interactions can use different stable postures (standing, seated, leaning, kneeling), but each must declare its support conditions and recovery pose.

## 7. Dialogue, romance and authored stills

Dialogue and romance use the same performance timeline and contact system, but a different set of intent profiles:

- listener/speaker roles, gaze targets and turn-taking;
- expression and speech/viseme cues;
- gestures and hand targets;
- relative actor placement and camera blocking;
- optional touch/proximity events;
- explicit start, hold and exit poses.

Romance scenes should be authored as paired performances, not two independent looping clips. Contact (for example a hand on a cheek or an embrace) must be solved against both actors' actual proportions and pose constraints.

A still image is a captured state of a performance, not a separate hand-authored character pose. It must be reproducible from a saved performance profile, actor/equipment state, timeline time, camera, lighting and expression. The existing portrait renderer is useful for head-and-shoulders dialogue portraits; full-scene conversation and romance stills need a multi-actor stage/camera capture path.

## 8. Validation

Validation is intent-specific but uses shared measurements:

- target/contact geometry and swept-volume intersection;
- limb reach, joint limits and body/equipment collision;
- foot support and centre-of-mass stability;
- synchronisation and phase ordering;
- correct equipment and attachment ownership;
- valid entry and exit poses;
- reproducible capture at fixed timestep/FPS.

Examples:

- sword attack: without defence, the blade must hit the declared target;
- sword parry: with defence, blade contact must occur at the declared points and angle; without defence, the original attack must still threaten the target;
- shield block: shield surface must intercept the attack's swept volume while the arm and body remain reachable and supported;
- dialogue: speaker/listener gaze, expression and turn-taking cues must occur in the intended phases;
- romance: paired contact and body support must be valid for both actors;
- still capture: the saved profile must reproduce the same actor state and framing.

A complete render can still be uploaded when validation fails, but it must be labelled diagnostic and accompanied by the specific failed constraints.

## 9. Implementation sequence

1. Establish measured actor and equipment geometry from the accepted runtime assets.
2. Replace the sword-clash test's approximate blade length/axis with actual equipped weapon geometry and swept-volume checks.
3. Implement generic target-to-effector and surface-to-surface contact solving; use it for sword parry, then shield block.
4. Make the stance/step/balance planner a shared actor movement layer.
5. Define data-driven performance profiles and a synchronised timeline runner.
6. Add paired dialogue/romance performance profiles and multi-actor still capture, reusing the same pose/contact/timeline primitives.
7. Keep portrait rendering as a focused head-and-shoulders presentation path, not as the full-scene performance system.

The sword-versus-sword clash is the first acceptance example, not the architecture. The next shield-block variant must be expressible as a different equipment/contact profile without rewriting the choreography system.
