# Silverhart Saga 3D — Agent Instructions

These instructions apply to AI coding agents and automated assistants working in this repository. Follow them alongside the user's explicit instructions and any more-specific instructions in subdirectories.

## Mandatory coordination hub

**Before starting any substantive Silverhart task, read GitHub issue [#1036 — Project coordination hub](https://github.com/ScottENOC/Silverhart-Saga-3D/issues/1036).**

Read the issue description and the latest relevant comments. Check for:
- the current PR register and lifecycle statuses;
- recent integration decisions and merge order;
- dependencies, blockers and cross-workstream requests;
- ownership boundaries that affect the requested change.

If issue #1036 is unavailable, do not silently proceed as if coordination was checked. Tell the user and ask whether to continue, unless the task is an urgent, explicitly authorised fix.

**At the end of every substantive task, post a concise update to issue #1036.** Include what changed, relevant PRs/branches/commits, validation and CI results, unresolved risks, cross-workstream effects, and the next action/owner. If no code changed, report the review or decision and its outcome. If you do not have permission or a tool to post to GitHub, give the user a ready-to-post update and explicitly say it was not posted. Do not claim an update was posted unless GitHub confirms it.

If a new dependency, ownership conflict, blocking regression or integration decision appears during work, record it in #1036 promptly rather than waiting until the end.

## Project coordination rules

1. **One owner per system.** Do not create competing implementations in another workstream's area without coordinating with its owner.
2. **One authoritative PR per piece of work.** Before creating a PR, search the open PRs and #1036 for existing or overlapping work. Reconcile or explicitly document dependencies instead of duplicating implementations.
3. **Canonical integration branch is `dev`.** Start new implementation and reconciliation branches from the latest `dev`, unless a documented dependency requires another base. Verify actual branch ancestry and merge base; do not trust a PR description alone.
4. **Do not use `dev_2`.** It is not the canonical integration branch.
5. **`main` is the safety/stable branch for user-uploaded assets.** Do not treat it as the normal integration target; follow the user's explicit branch instructions for asset handling.
6. **Cross-workstream changes require coordination.** Identify the owning workstream, explain the interface/contract being changed, and record the request or agreement in #1036 before making a consequential change.
7. **Do not merge or close PRs without the user's authorisation.** Similar titles are not proof of duplication. Inspect unique commits, changed files, behaviour, tests and dependencies; preserve unique work and record why a PR is superseded before closure.
8. **Keep ownership boundaries clean.** Prefer shared systems and stable IDs over special-case lists, scene-name coupling, location-specific hacks or monolithic scripts. Do not move UI into gameplay systems or gameplay rules into presentation-only components.
9. **Verify proportionately.** Run focused tests and relevant validators for changed systems. Inspect current `dev` CI so pre-existing failures are distinguished from regressions introduced by the change. Report exact failing/pending checks; do not claim a green build from partial checks.
10. **Keep the register honest.** Every PR discussed should have one lifecycle status: Active development, Awaiting CI, Awaiting visual inspection, Awaiting your approval, Ready to merge, Blocked by another PR, Superseded, or Merged.

## Seven workstream ownership areas

1. **World simulation, population & housing** — continuous world, streaming, character registration, settlements, residents, buildings, doors, housing and world map.
2. **Characters, garments & appearance** — character identity/catalogue, body assets, garments, underwear, armour, materials, prebakes and NPC outfits.
3. **Combat, progression & creatures** — combat lifecycle and rules, progression, skills, health, creature mechanics and encounter mechanics.
4. **Player interface, controls & action bars** — player-facing UI, HUDs, campaign-log presentation, controls, spellbook and action bars.
5. **Saving, loading & campaign state** — save schema, persistence, migrations, validation, restoration and campaign-state consistency.
6. **Quests, dialogue & companions** — narrative content, dialogue, quest actors, recruitment, relationships, companion decisions and campaign events.
7. **Project coordination, CI & integration** — master PR register, branch ancestry, dependencies, CI, cross-workstream conflicts and merge sequencing.

When a task spans multiple areas, name the owners and coordinate the boundary; do not assume that touching a file transfers ownership of the system.

## Required completion report

Post a concise comment to #1036 using this structure where applicable:

### [Workstream] — [date]
- **Task/outcome:** what was completed or decided.
- **PRs/branches/commits:** identifiers and links.
- **Ownership/dependencies:** affected workstreams and agreements or outstanding requests.
- **Branch ancestry:** base branch and whether the branch is current with `dev`.
- **Validation/CI:** exact checks run and their results; distinguish pre-existing failures.
- **Risks/blockers:** anything unresolved.
- **Next action/owner:** one concrete follow-up, or “none”.

Do not post secrets, credentials, private user data or unnecessary personal information to GitHub.
