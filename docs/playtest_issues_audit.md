# Playtest Issues Audit

**Status:** Active audit — issues are being investigated in separate workstreams  
**Last updated:** 2026-12-14  
**Purpose:** Record observed in-game issues and requested improvements so they can be investigated and resolved individually. This document is an issue list, not a claim that any suspected cause has been confirmed.

## 1. Yvette Marlow — missing lower-body clothing

**Observed**
- Yvette Marlow has no visible pants, shorts, or skirt.

**Investigate**
- Check her authored outfit/equipment allocation and garment-slot assignments.
- Check whether a lower-body garment is expected to be generated or assigned by the default outfit path.
- Check garment generation, fitting, cache lookup, and visibility for this character.
- Determine whether this is Yvette-specific or affects other NPCs with the same outfit/allocation path.

**Acceptance**
- Yvette has the intended lower-body garment(s), correctly fitted and visible in-game.
- No unintended fallback or duplicate garment is introduced.

## 2. Yvette Marlow and Hendra Wells — bra cup fitting/rendering

**Observed**
- Yvette Marlow's right bra cup does not properly appear.
- Hendra Wells exhibits the same or a very similar issue.

**Investigate**
- Compare left/right cup geometry generation and garment-region assignment.
- Check mirroring, side-specific body-region resolution, skinning/weights, clipping, and garment visibility.
- Compare generated geometry and fitted output for both characters; establish whether the shared failure points to a common garment path.

**Acceptance**
- Both cups are present, correctly positioned, fitted, and visible on both characters.
- Left/right geometry is symmetrical where the garment design calls for symmetry.

## 3. Yvette Marlow and Hendra Wells — missing rear briefs panel

**Observed**
- The rear panel of the briefs is not visible on either character.

**Investigate**
- Check whether the rear panel is generated and included in the final garment mesh.
- Check rear-region mapping, panel joins, mesh winding/normals, skinning, clipping, and material/visibility assignments.
- Determine whether this is related to the same garment allocation/fitting path as the bra issues or is a separate briefs-specific fault.

**Acceptance**
- The briefs have a continuous, correctly fitted rear panel on both characters, with no missing geometry or unintended gaps.

## 4. Tomlin Brask and Hask Greel — black/red body patches

**Observed**
- Both characters show unusual black and red patches on their bodies.
- The patches appear to remain visible even when garments are hidden.

**Current suspicion (unconfirmed)**
- The patches may be part of the characters' armour rather than their clothing or underlying body materials.
- The playtest report raises a question about armour display timing and PR #912. Do not assume the PR is the cause or that armour could not be displayed before it; verify the actual merged code and runtime behaviour.

**Investigate**
- Toggle garments and armour independently, where possible, to isolate the source.
- Inspect the characters with all equipment/garment slots hidden and compare against the naked/base body.
- Identify the mesh/material responsible for each patch and establish whether it belongs to armour, body materials, or another equipment layer.
- Check the current armour rendering implementation and the scope/status of PR #912.

**Acceptance**
- The source of the patches is identified.
- Characters display only the intended body and equipment surfaces in each visibility state; no unexplained patches remain.

## 5. Dev mode — hide NPC armour and helmet slots

**Requested improvement**
- Add a dev-mode option to hide NPC armour slots.
- Add a dev-mode option to hide NPC helmet slots.

**Implementation considerations**
- Treat armour and helmet visibility as separate controls so each can be inspected independently.
- Scope the controls to NPCs; do not unintentionally hide player equipment.
- Make the controls reversible and ensure they affect visual presentation only, not equipment data, stats, or gameplay state.
- Confirm whether the existing dev-mode equipment visibility controls can be extended rather than creating a competing mechanism.

**Acceptance**
- A developer can independently toggle NPC armour and NPC helmets on/off during play.
- Toggling visibility does not unequip items or change gameplay values.

## 6. Garrick Holt — bar-cleaning animation is frantic and flickers

**Observed**
- Garrick Holt's bar-cleaning animation appears frantic and flickery.

**Required animation audit**
Measure and record the following from the actual animation resource/runtime playback:

1. **Total duration:** animation length in seconds, playback speed, and effective loop period.
2. **Frame-to-frame movement:** maximum positional displacement between consecutive sampled frames for the animated body/limbs (identify the affected bones/parts and report units). Also inspect rotational changes, not just translation.
3. **Neutral pose to first frame:** quantify and visually inspect the transition when entering the animation from the neutral/idle pose.
4. **Last frame to neutral/first frame:** inspect the loop boundary and determine whether playback returns to neutral before restarting or loops directly to the first frame. Measure any discontinuity at that boundary.
5. **Flicker diagnosis:** check abrupt pose changes, animation track/keyframe discontinuities, interpolation, frame sampling, and competing animation/state changes.

Capture diagnostic renders or a GIF showing the full loop, including the neutral-to-animation and loop-boundary transitions.

**Do not guess thresholds or declare the animation fixed based only on its duration.** Record measured values and identify the largest discontinuity before choosing corrective work.

**Acceptance**
- The animation plays at a deliberate, readable cleaning pace.
- Motion is continuous at entry and at the loop boundary, with no unexplained pose snaps or flicker.
- Measured duration and maximum frame-to-frame movement are recorded alongside the before/after capture.

## 7. Tomlin Brask — shirt colour

**Observed / requested**
- Tomlin Brask should wear a green shirt matching Hask Greel's green shirt.

**Investigate**
- Identify the authored garment/material assignment for Hask's shirt and the corresponding assignment for Tomlin.
- Reuse the intended green shirt material/colour rather than approximating it with an unrelated tint.
- Ensure the change affects Tomlin's shirt only and does not alter armour or other outfit layers.

**Acceptance**
- Tomlin's shirt is visibly the intended green and matches Hask's shirt in-game.

## 8. Spell creation and casting — player-facing UI and gameplay flow

**Requested feature**
- Provide a UI for creating spells from a base spell and modifiers the character has learned.
- Provide a way to select and cast created/known spells during gameplay.

**Scope to investigate**
1. **Spell creation:** allow the player to choose an eligible base spell, apply modifiers the character has learned, see the resulting spell, and save it to the character's available spells.
2. **Spellcasting:** provide an in-game way to browse/select available spells and cast one in an appropriate gameplay context.
3. **Rules and feedback:** show relevant costs, targeting requirements, range/valid-target restrictions, and why a cast succeeds or fails.
4. **Progression integration:** ensure only learned/available bases and modifiers can be selected, and that the created spell is persisted with the character/save data.

**Acceptance**
- A player can construct a spell using a base spell and learned modifiers, save it, find it in their spell list, and cast it in-game.
- Invalid combinations and unavailable modifiers are clearly prevented or explained.
- Casting applies the correct gameplay effects and communicates costs, targeting, and outcomes.

---

## Suggested investigation order

This is a provisional order for diagnosis, not a commitment to implementation order. Reassess after inspecting the current code and reproducing the issues:

1. **Equipment visibility and black/red patches** — establish what is actually rendering on Tomlin and Hask; this may also clarify the dev-mode visibility request.
2. **Garment allocation and fitting** — investigate Yvette's missing lower-body garment, then the shared bra and briefs failures on Yvette and Hendra. These may share a garment-generation or fitting cause.
3. **Garrick's animation** — capture and measure the full animation loop before changing its timing or keys.
4. **Tomlin's shirt colour** — likely a contained authored appearance correction once the correct garment/material assignment is identified.
5. **Spell creation and casting** — treat as a feature workstream requiring a short design/architecture pass before implementation, rather than a quick playtest bug fix.



## Current workstream status

The following records where work has started. A draft PR or diagnostic capture is not considered a fix; acceptance criteria remain open until checks pass and the result is reviewed in-game.

| Issue | Current action | Status |
|---|---|---|
| 1 — Yvette lower-body clothing | PR #920 adds runtime support for the missing female garment wrappers. | Draft; CI and visual verification pending. |
| 2 — Bra cups | PR #920 adds front, side and rear captures of Yvette and Hendra wearing their actual starting underwear, plus attachment diagnostics. | Diagnosis pending capture review. |
| 3 — Rear briefs panel | Included in the same Yvette/Hendra underwear capture so the rear geometry can be inspected directly. | Diagnosis pending capture review. |
| 4 — Tomlin/Hask black-red patches | Being handled separately in the PR #912 workstream. | Deferred to the armour investigation. |
| 5 — Dev-mode armour/helmet visibility | Being handled separately in the PR #912 workstream. | Deferred to the armour investigation. |
| 6 — Garrick bar-cleaning animation | PR #922 removes the first-frame target jump, changes the loop to a 6.4-second out-and-back motion, and adds live-rig pose metrics plus a GIF capture. | Draft; CI measurements and GIF review pending. |
| 7 — Tomlin green shirt | Tomlin and Hask already have the same authored shirt colour value (`#394b38`). No data-only colour edit is planned; check the live appearance after the armour/rendering work. | Authored data matches; visual verification deferred. |
| 8 — Spell creation and casting | PR #926 adds a Magic tab with learned-base selection, learned modifiers, prepared slots, target selection and casting through the shared simulation action. | Draft; CI pending. |

**Important:** None of these workstreams is marked complete yet. Keep the original acceptance criteria above open until the relevant CI checks and in-game results have been reviewed.

## Tracking

- [ ] Issue 1 — Yvette lower-body clothing
- [ ] Issue 2 — Bra cups: Yvette and Hendra
- [ ] Issue 3 — Rear briefs panel: Yvette and Hendra
- [ ] Issue 4 — Black/red patches: Tomlin and Hask
- [ ] Issue 5 — Dev-mode NPC armour/helmet visibility controls
- [ ] Issue 6 — Garrick bar-cleaning animation audit
- [ ] Issue 7 — Tomlin green shirt
- [ ] Issue 8 — Spell creation and casting UI/flow

Update this document as investigations establish root causes, evidence, fixes, and verification results. Keep observations separate from hypotheses until confirmed.
