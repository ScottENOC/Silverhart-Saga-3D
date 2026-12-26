# Unified Action Interface — Cross-Platform Architecture

## Status

Design baseline for the next interaction-system implementation. This document does not claim that the described interface is already implemented.

## Goals

Silverhart must support the same gameplay capabilities across:
- desktop keyboard and mouse;
- phone/tablet touchscreens;
- phone/tablet controllers;
- console controllers (including Nintendo Switch, PlayStation and Xbox class devices).

Do not implement console-specific builds or platform services as part of this work. Establish input- and presentation-independent contracts now so those platforms can be added without rewriting gameplay.

The interface must make frequent, contextually obvious actions quick to perform while keeping unusual but valid actions discoverable. Examples include talking to an enemy, attacking an ally, casting during dialogue, casting without a target, and selecting a ground area.

## Architectural boundaries

1. **WorldSimulation remains authoritative.** It validates and resolves actions, costs, targets, consequences and action timing. UI visibility is never a rules or permission boundary.
2. **Action definitions describe capabilities.** A shared action catalogue/descriptor layer supplies stable action IDs, labels, categories, contextual availability, target requirements, confirmation/risk metadata and execution requests. It must not own game rules.
3. **Input is semantic, not device-specific.** Keyboard, mouse, touch and controller input map to the same semantic intents (confirm, cancel, primary action, open action list, navigate focus, select target, move cursor/reticle, etc.). Gameplay code must not branch on a specific physical device.
4. **Presentation is replaceable.** The same action and targeting data can be presented as a compact touch layout, a mouse-friendly contextual panel, or a controller-focusable menu. Avoid hard-coded assumptions about screen size, pointer availability or a fixed button position.
5. **Dialogue is a context, not a separate action system.** Dialogue can expose contextual actions and request an action through the shared action path. Conversation code decides how a committed action affects the conversation; it does not implement a second spell resolver.
6. **Stable IDs only.** Actions, actors and targets use stable IDs and typed data, not display names, scene-node names or hex-coordinate-derived identity.

## Interaction model

### Contextual action catalogue

The available action set is derived from the active actor, current world/combat state, selected entity or location, and active interaction context.

Each action descriptor should expose, at minimum:
- stable action ID;
- category (combat, social, magic, movement, interaction, item, utility);
- display label and optional concise description;
- availability result and reason when unavailable;
- prominence/grouping hint (primary, secondary, advanced);
- target mode and target constraints;
- risk/confirmation metadata (for example, hostile action against an ally);
- the request payload required by the authoritative simulation.

The catalogue must not hard-code a single list for each scene. It should compose actions from registered providers or similarly modular sources. Avoid a monolithic HUD/controller and avoid special-case settlement or NPC lists.

### Prominence and discoverability

- Put the most likely valid actions in the primary layer.
- Put less common but valid actions under a clearly labelled secondary/advanced layer.
- Never remove a valid action merely because it is unusual.
- Make hostile actions against allies possible, but clearly identify the ally and provide an appropriate confirmation/preview.
- Context may reorder or promote actions; it must not silently change their meaning.
- Unavailable actions may be shown with a concise reason where useful, but should not overwhelm the primary layer.

### Targeting contract

Targeting is described by the action/spell, not implemented separately in each UI. Support these modes as first-class values:
- no target / self;
- one entity;
- multiple entities;
- ground hex or world position (area centre);
- placement (summons or placed effects);
- direction / line / cone;
- contextual target supplied by the current interaction.

Target selection should provide a preview, legal/illegal feedback, range and line-of-sight feedback where relevant, affected-entity highlighting, and explicit cancellation. Area previews must show friendly-fire consequences before confirmation. The simulation revalidates every submitted target and effect.

### World objects and environmental effects

A target is not limited to a character or an empty hex. The targeting contract must distinguish:
- character/entity targets;
- world-object targets with stable object IDs;
- terrain/material targets where the map exposes a meaningful surface or feature;
- ground positions/areas that may contain zero or more objects and entities.

A spell's effect definition describes what it attempts to do (for example, heat, ignite, damage, freeze, push, illuminate or create an area effect). The targeted world object or terrain exposes its material, tags, capabilities and current state, and a shared environmental interaction resolver determines the outcome. The spell UI must not contain object-specific rules.

For example, a fire spell aimed at a wooden door may ignite or damage it; dry vegetation may catch fire; water may quench or transform the effect; a barrel may be damaged and invoke its own contents/reaction behaviour; stone may only be scorched. These are examples of desired systemic behaviour, not claims that these reactions already exist.

Requirements:
- Use stable world-object IDs and typed interaction data; never use node names as identity.
- Resolve effects only against the targeted object, affected area and relevant nearby simulation state. Do not scan or update distant chunks/entities just because a spell was cast.
- Objects opt into supported interaction capabilities/material responses; unknown objects fail safely with a clear no-effect or generic-impact result.
- Resolve chains (fire spread, destruction, secondary reactions) through bounded, deterministic simulation events with explicit range/area limits.
- Keep presentation feedback separate from authoritative state changes.
- Revalidate object existence, reach/range, line of sight and current state at dispatch time.
- The same resolver should be reusable by spells, weapons, environmental hazards and scripted world events where appropriate.

### Dialogue

Dialogue may expose actions such as talk options, trade, threaten, attack, cast spell, or use an item when the relevant rules permit them. Casting or another committed action must be submitted through the shared action execution path. The conversation controller receives the resulting event and decides whether the current conversation continues, changes, or ends. Do not make the dialogue panel own spell rules or simulation consequences.

## Cross-platform input requirements

- Define semantic actions and input contexts independently of physical bindings.
- Support rebinding and multiple bindings per semantic action.
- Provide controller focus order, visible focus, sensible default focus, and no mandatory pointer-only interactions.
- Support touch targets with adequate size and spacing; avoid hover-only information or actions.
- Support controller navigation for menus, lists, targeting and confirmation; allow a reticle/cursor for world and hex targeting.
- Keep cancel/back behaviour consistent, including backing out of nested action menus and cancelling targeting.
- Do not require simultaneous keyboard and mouse input.
- Do not assume a keyboard is present on mobile or that a touchscreen is present on console.
- Keep UI layouts responsive to aspect ratio, safe areas, resolution and input modality.
- Expose glyph/icon substitution through presentation, so a controller prompt can show the active platform's button label without changing action IDs or gameplay logic.
- Preserve an accessible text label alongside icons; support scalable text and readable focus/selection states.

## Current-dev audit snapshot (2026-12-20)

The audit of current `dev` and PR #926 establishes:

- `SpellRules`, `SpellEffectRules`, and `WorldSimulation.submit_action()` / `_submit_spell_cast()` already provide spell construction maths, character/hex target validation, resource handling and authoritative effect dispatch.
- `CharacterPanel` on `dev` has Character, Skills and Inventory tabs; there is no `scripts/ui/spellbook_panel.gd` and no player-facing Magic tab.
- `CampaignWorldObjectState` already stores stable object IDs and supports persistence, containers and basic object damage. It does not yet define a general material/capability reaction contract for fire, water, freezing, ignition, spreading or chained environmental effects.
- `SpellEffectRules` currently centres on character targets and hex positions. It does not resolve spells against persistent world objects as first-class targets.
- `CampaignHUD` and `CampaignDialoguePanel` are presentation/routing seams; neither should become the owner of spell resolution or environmental consequences.

PR #926 is open and draft, based on merge-base `fa9ea2fe8df54dbd47b2bc97d469b6640edba92f`. Compared with current `dev`, its branch is 28 commits ahead and 225 behind, with diverged history. It changes `spell_rules.gd`, `world_simulation.gd` and `character_panel.gd`, adds `spellbook_panel.gd`, and changes spell tests/workflows. Its diff includes substantial rewrites/reformatting in shared files, so it must not be merged wholesale. Reconcile the new learned-spell validation, prepared-slot rules, UI workflow and tests as targeted ports onto current `dev`; preserve current-dev changes and rerun the relevant suites.

Recommended implementation order after this audit:
1. Port/reconcile learned-spell and prepared-variant validation with focused tests, without broad reformatting.
2. Add the spell builder as a modular panel integrated into the current character-panel shell (or another reusable magic surface), not as a second character-sheet implementation.
3. Define a stable world-target contract for objects and terrain, then extend spell validation/effects to use it.
4. Add environmental material/capability responses and bounded local reaction events. Keep distant chunks and entities untouched.
5. Add reusable targeting/presentation for character, object, terrain, area and no-target casts; then expose the same actions during dialogue.
6. Add semantic input adapters and responsive touch/controller presentation.

## Relationship to existing code

The current campaign HUD emits many UI signals and uses fixed-position controls; the dialogue panel renders choices; the world interaction controller routes physical world clicks; and WorldSimulation owns the authoritative simulation. These are useful existing seams, but the new system should not turn CampaignHUD into a god object.

The existing spellbook work in PR #926 is a separate, incomplete draft based on `dev`. Audit and reconcile it before integrating it. Reuse its spell construction and validation work where sound; do not build a second spellbook or assume that a draft PR is present in `dev`.

## Delivery sequence

1. **Inventory and reconcile existing work.** Compare #926 with current `dev`; identify existing action request contracts, dialogue lifecycle, input handling and spell targeting. Avoid overlapping branches and duplicate implementations.
2. **Introduce the semantic action contract.** Add action descriptors/providers and a single validated dispatch boundary, initially adapting existing actions without changing their gameplay rules.
3. **Add contextual presentation.** Introduce a reusable action surface with primary and secondary actions, driven by the active context. Keep existing controls working during migration.
4. **Unify targeting.** Add the reusable targeting session and previews; migrate spell target modes first, then other actions that need targeting.
5. **Integrate dialogue.** Expose permitted contextual actions during dialogue and route their results back to the conversation controller.
6. **Add input adapters and responsive layouts.** Implement keyboard/mouse and touch/controller semantic mappings and focus behaviour. Do not add platform-specific console SDK or store integration in this phase.
7. **Validate across modalities.** Automated tests cover descriptors, availability, dispatch, cancellation and target validation. Manual acceptance covers mouse/keyboard, touch, controller focus and controller world targeting at phone and desktop aspect ratios.

## Acceptance criteria

- A frequent obvious action is available in one straightforward interaction from the relevant context.
- Rare but legal actions remain reachable without crowding the primary interface.
- Talking to an enemy and deliberately attacking an ally are represented as possible actions when rules permit.
- Spells can express entity, area, no-target/self, placement and directional targeting without per-device spell logic.
- Dialogue can request an allowed spell or other action through the shared dispatch boundary.
- Cancelling targeting does not spend resources or commit an action.
- Simulation-side validation rejects forged, stale, out-of-range or otherwise illegal requests.
- The same action descriptors and simulation requests work with mouse, touch and controller presentation.
- Every interactive action is reachable without a mouse; controller focus and touch targets are usable.
- No platform-specific console implementation is required for this architecture phase.
