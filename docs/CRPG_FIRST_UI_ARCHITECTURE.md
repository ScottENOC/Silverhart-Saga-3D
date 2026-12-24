# CRPG-first UI and shared action interface

**Status:** design contract; implementation is tracked by [issue #1023](https://github.com/ScottENOC/Silverhart-Saga-3D/issues/1023).

## Product identity

Silverhart Saga is primarily a party-based CRPG. The UI should make the game feel like a tabletop RPG session with friends: the player sees who is speaking, what the rules resolved, what choices are available and why an action cannot be taken. Stardew Valley, The Sims and fantasy-novel presentation inform the warmth and legibility of exploration and social play, but they must not displace the CRPG's tactical clarity.

The interface should be authored around semantic actions and events, not around a mouse-only screen layout. PC mouse/keyboard, touch and controller are input methods for the same game.

## 1. Shared campaign log

One persistent campaign log has three filters:

- **Dialogue** — spoken in-game lines, with the speaker before the exact spoken text. Example: `Wren: Hi, I'm Wren`.
- **Rolls & Effects** — actual checks/rolls and consequential mechanical outcomes: attack resolution, hit/miss/dodge/block/parry, damage, healing, conditions, spell effects, resource expenditure and other simulation results.
- **All** — both categories in their original chronological order.

### Ownership and event flow

- The existing `CampaignConversationSession` and `CampaignConversationController` remain authoritative for interactive dialogue. The log observes the prompt/line at the presentation boundary; it does not create a parallel conversation runtime.
- Ambient speech is logged by the canonical ambient dialogue presenter at the point the line is actually shown.
- `WorldSimulation.action_committed` / `SimulationEvent` is the canonical source for committed gameplay outcomes. Event payloads should be adapted into readable log entries by a presentation-side formatter, not by putting UI strings into simulation rules.
- Add a typed/structured event when a mechanic currently has no sufficient result event. Do not infer a dice roll from a result or fabricate a die total. If a rule is deterministic, describe it as deterministic.
- The All tab uses one monotonic presentation sequence/order so dialogue and mechanics interleave correctly. Log entries should carry stable category, speaker/actor, event type, text/structured details and ordering metadata.
- The log is presentation state. It should not become a second save authority or change simulation outcomes. Decide separately whether/how much history is persisted; bounded in-session history is the initial requirement.

The existing combat HUD's short rolling combat log should eventually feed this shared log and be retired, not maintained as a competing history.

## 2. Semantic actions and action slots

The action bar is a presentation of the active character's available actions, not the owner of gameplay rules.

### Action model

Each action needs a stable ID and metadata sufficient for UI presentation and target selection, such as:

- display name/icon/tooltip and action category;
- source (core action, learned ability, prepared spell, item or contextual interaction);
- target kind (none, self, character, world object, ground/hex, or a defined combination);
- whether activation executes immediately or enters target selection;
- the request builder/dispatcher key used to submit the canonical simulation request.

Do not store scene-node paths, display labels or array positions as action identity.

### Slots and discoverability

- Show a traditional grid of slots with clear selected/targeting/disabled states and concise resource/cost cues.
- Include core actions such as Talk, Attack, Stealth and applicable Interact actions, plus unlocked abilities such as prepared spells and non-magical actions (for example Shove) as their gameplay support becomes available.
- Spell creation and preparation remain in the spellbook. Casting a prepared spell is an action-bar action, not a dropdown selection in the spellbook.
- A slot may be cleared without deleting or unlearning the underlying action. The character sheet/action collection remains the place to find and assign every available action.
- Editing uses an explicit edit mode or slot context menu. Do not rely on drag-and-drop as the only way to rearrange slots, and never allow accidental rearrangement during combat.
- Persist slot assignments against stable character/action IDs. Do not make the action bar itself the authoritative ability inventory.

## 3. Target selection and contextual actions

### Primary action (left click / quick press / primary controller action)

When no explicit action is selected:

- In combat, primary-clicking a hostile target attempts the ordinary attack if it is the active character's turn and the shared rules allow it.
- Primary-clicking a friendly or neutral character opens the normal conversation flow.
- A friendly attack requires explicit selection of Attack, then target selection; ask for confirmation when the target is friendly/neutral or the action is otherwise meaningfully destructive.
- Selecting Talk and targeting a hostile currently produces a clear "Name ignores you" response. This is a presentation fallback until in-combat dialogue is implemented; it must not start an ordinary conversation accidentally.
- Clicking a valid walkable ground location retains the existing movement/path intent.

### Explicit action targeting

Selecting Attack, a spell, Shove or another targeted action enters a visible target-selection mode when the action requires a target. Valid target feedback must distinguish eligible, out-of-range, blocked and invalid targets where the rules expose those reasons. Cancel returns to the normal interaction state.

The UI may preview candidate targets, but the simulation must revalidate the exact request at commit time. UI range checks are never authority.

### Secondary action (right click / long press / secondary controller action)

Open a contextual radial or equivalent compact target menu. It lists only actions that are plausibly valid for the selected target and current context, such as Attack or Firebolt on a hostile, or Heal on an injured ally. Candidate filtering should reuse shared action/target validation helpers and must not create a weaker alternate rules path. Revalidate on selection because state may have changed.

A radial menu is one presentation option, not a required control for controller/touch. Controller focus lists and touch-friendly contextual sheets may present the same candidates.

### Nearby obvious interactions

When an in-range world object has an obvious interaction, present a small contextual prompt near the target or in a consistent interaction area (for example, "Pick apples"). Activating it submits the same interaction request as the general action system. Avoid a permanent list of every nearby object competing with the scene.

## 4. One authoritative request and validation path

Every input route — action slot, primary click, radial menu, nearby prompt, keyboard shortcut, touch gesture, controller, and AI — resolves to the same semantic action and typed simulation request.

- The simulation owns turn eligibility, resources, range, line of sight, target validity, learned/prepared ability requirements and effects.
- Presentation may disable obviously unavailable options and explain reasons, but simulation revalidates before paying costs or applying effects.
- Input adapters translate device-specific events into semantic intents; they do not implement gameplay rules.
- Existing `SimulationActionRequest`, `WorldSimulation`, spell/combat rules and domain interaction services should be extended rather than bypassed.
- Do not put action resolution in `CampaignHUD`, `HollowTankard` or another monolithic scene controller. Keep separate presentation, input adaptation, action catalogue/assignment and simulation responsibilities.

## 5. Cross-platform presentation

- Use responsive anchors/containers and safe-area-aware layouts; avoid fixed desktop coordinates as the only layout strategy.
- Touch targets must be comfortably sized, with no hover-only affordances.
- Controller navigation needs explicit focus order, visible focus and a reliable way to enter/cancel target selection and radial/context menus.
- Map left/right click semantics to quick/long press and suitable controller buttons, but keep the mapping configurable and consistent.
- The action bar should support a compact phone layout and a larger multi-row PC/console layout without changing available actions or rules.
- Combat state, active character, current turn, target mode and resource costs must remain legible at a glance.

## 6. Delivery sequence

1. Inventory the current input, dialogue, combat, spell, nearby-interaction and save seams; keep the architecture document aligned with actual code.
2. Implement the shared three-tab log and event formatter. Wire exact dialogue text and canonical simulation outcomes; migrate the existing combat log into it.
3. Add stable action definitions and per-character slot assignments, including save/load.
4. Move prepared-spell casting to action slots with explicit target selection. Keep create/prepare management in the spellbook.
5. Implement primary-click defaults and explicit target-selection/cancel flow for actions.
6. Add contextual target candidates and nearby obvious-interaction prompts.
7. Add deliberate slot editing and character-sheet action discovery.
8. Complete controller/touch mappings and test responsive layouts.

## 7. Acceptance gates

- The Dialogue tab exactly matches spoken lines and identifies the speaker.
- Rolls & Effects contains only real results/events, with enough detail to explain the outcome.
- All interleaves both categories chronologically.
- The action bar is usable without opening the spellbook to cast a prepared spell.
- Clearing a slot does not remove or unlearn the action; it remains discoverable from the character sheet.
- No drag gesture can accidentally rearrange actions during combat.
- Friendly/neutral attack requires explicit intent and confirmation; ordinary hostile combat targeting remains fast.
- Right-click/long-press/controller contextual actions show only currently eligible candidates, and every chosen action is revalidated by simulation.
- Mouse, touch and controller produce the same simulation requests and rule outcomes.
- Existing dialogue, spell, combat, save/load and campaign regressions remain green.
- In-game review confirms readable layout at desktop and phone aspect ratios and with controller focus.
