# CI and workflow strategy

Last reviewed: 2026-12-14
Baseline: `dev` at `3a600c313eccbedcd388985db272c68774a8fd46`
Workflow inventory: 55 files under `.github/workflows/`.

## Purpose

Silverhart's automation performs four different kinds of work. They should remain distinguishable in the Actions UI:

1. **Code validation** — fast checks and automated tests.
2. **Asset generation** — Blender/Ara/GLB generation and prebaking.
3. **Asset validation and capture** — import checks, previews, measurements and diagnostic renders.
4. **Packaging and publishing** — browser exports and installation of generated artifacts.

A green asset build does not prove the whole game works. A failed Git operation does not prove an asset or gameplay regression. Workflow names and job names should make that distinction clear.

## Intended testing levels

| Level | When | Expected scope |
|---|---|---|
| Fast static checks | Every relevant PR and push | Changed-file indentation, JSON validity, workflow syntax and lightweight static checks |
| Affected-system tests | Every relevant PR | Tests selected from changed paths, plus directly related integration tests |
| Asset pipeline validation | When its inputs or outputs change | Build/import/structural validation for the affected asset family; preserve diagnostic output on failure |
| Full regression | Nightly and manually before significant milestones | Broad game-wide regression, not a duplicate of every fast check |
| In-game playtest | Manual | Visual and behavioural checks that headless tests cannot establish |

The nightly suite remains valuable. Do not remove meaningful tests merely to reduce Actions volume.

## Workflow ownership and inventory

The 55 existing workflows are grouped below by their apparent primary responsibility. This is a navigation inventory, not a claim that every workflow has had every step and trigger fully re-engineered.

### Core code and gameplay validation

- `gdscript-indentation.yml` — canonical changed-GDScript indentation check.
- `pr-focused-validation.yml` — PR static checks and selected campaign/persistence regression jobs.
- `godot-validation.yml` — scheduled/manual broad Godot regression.
- `character-validation.yml` — character pipeline Python and Ara animation inventory validation.
- `posing-validation.yml` — posing and choreography regression.
- `camp-simulation-validation.yml` — camp simulation regression.
- `audio-mode-validation.yml` — audio mode validation.
- `entry-return-contract-validation.yml` — entry/return contract checks.
- `world-vegetation-validation.yml` — vegetation/world validation.
- `campaign2-authored-hex-audit.yml` — authored Campaign 2 hex audit.
- `campaign2-npc-housing-audit.yml` — authored NPC housing audit.

### Character, garment and equipment generation

- `build-player-ara-bodies.yml`
- `build-aldric-native-ara.yml`
- `build-dagna-native-ara.yml`
- `build-mirabel-native-ara.yml`
- `build-reyna-native-ara.yml`
- `build-wren-native-ara.yml`
- `build-denning-troll-ara.yml`
- `build-ara-body-morphs.yml`
- `build-ara-female-anatomy.yml`
- `build-ara-female-equipment.yml`
- `build-ara-layered-tunic.yml`
- `ara-hair-variants.yml`
- `female-anatomy-surface-v2.yml`
- `native-ara-garment-generator.yml`
- `prebake-hollowmere-starting-garments.yml`
- `bake-wren-standard-bra.yml`
- `strip-wren-baked-piercing.yml`
- `recover-wren.yml`
- `export-wren-glb.yml`

### Character and world asset installation / publishing

- `hollowmere-npcs.yml`
- `generate-tavern-npcs.yml`
- `import-accepted-companions.yml`
- `install-reyna-mirabel-companions.yml`
- `publish-existing-ara-assets.yml`
- `publish-existing-ara.yml`
- `ara-medieval-props.yml`
- `ara-medieval-armour-props.yml`
- `import-camp-backpack.yml`
- `import-camp-tent.yml`
- `godot-web-export.yml`

### Previews, comparisons and performance experiments

- `ara-runtime-bra-performance.yml`
- `ara-runtime-bra-styles-preview.yml`
- `camp-lie-down-preview.yml`
- `character-garment-fitting.yml`
- `character-preview.yml`
- `combat-initiative-preview.yml`
- `compare-reyna-ara-body-sliders.yml`
- `compare-wren-startup.yml`
- `male-briefs-support-preview.yml`
- `native-ara-garment-preview.yml`
- `preview-ara-body-morphs.yml`
- `probe-reyna-body-modifiers.yml`
- `wren-clothing-change-preview.yml`
- `wren-workshop.yml`

## Confirmed duplication and changes made in this consolidation

### GDScript indentation was being checked in three places

- `gdscript-indentation.yml` already checks changed GDScript files on relevant PRs and pushes.
- `pr-focused-validation.yml` repeated the same changed-file check on PRs.
- `godot-validation.yml` repeated it again at the start of the nightly/manual broad regression.

The dedicated indentation workflow is now the single owner. The duplicate steps were removed from the PR-focused and full-regression workflows. JSON validation remains in the PR static-check job.

### Player Ara asset publishing could rebase a dirty worktree

The player-body workflow runs Godot's import process before committing generated body files. Godot can modify tracked import sidecars and other tracked resources. The previous publish step switched branches and then tried to rebase without first restoring a clean worktree; recent failures reported:

```
error: cannot rebase: You have unstaged changes.
error: Please commit or stash them.
```

The workflow now preserves the four intended generated outputs in `/tmp`, checks out the latest target branch, hard-resets the disposable runner worktree to that branch tip, then reapplies and commits only the intended player body assets and manifest. This avoids accidentally publishing unrelated import churn and gives the retry rebase a clean starting point.

## Known design issues to address in follow-up work

1. **PR test selection is uneven.** `pr-focused-validation.yml` contains a changed-system test job that currently runs only for push events on `world/**`, while its PR campaign-regression job runs a large fixed suite for every PR that matches the workflow's broad path filter. Move toward one changed-path classifier and a clear mapping from changed areas to tests, retaining essential integration coverage.
2. **The Web export has multiple legitimate triggers.** It runs on game-source pushes and after selected asset workflows complete. This supports asset freshness, but a source push and subsequent asset completion can each request an export of the same `dev` state. Measure actual duplicate exports before changing this: asset-completion exports are useful and should not be removed blindly.
3. **Asset generation workflows should share plumbing, not become one monolith.** Standardise checkout, caching, import validation, artifact naming, diagnostics and safe publication. Keep distinct character/garment/prop build entry points where their inputs and failure modes differ.
4. **Previews should be manual or narrowly path-triggered.** They are useful development tools, but should not routinely run as required PR checks unless they validate a shipping asset or protect a known regression.
5. **Workflow linting should be authoritative.** The character workflow currently runs actionlint with `continue-on-error: true` and `fail_level: none`; that is advisory, not enforcement. Introduce a dedicated fast workflow-lint check before making it blocking, and validate all 55 workflow definitions.
6. **Failure reporting should identify the failure class.** Distinguish code/test failure, asset-generation failure, import/packaging failure, publishing/rebase failure, and diagnostic-capture failure. Keep renders/reports as artifacts even when the validation step fails.

## Safety rules for future CI changes

- Do not remove a regression test solely because another workflow has a similarly named job; compare the actual test commands and assertions first.
- Do not make a broad full-suite test required for unrelated changes when an affected-system equivalent exists and has proven coverage.
- Do not silently skip missing required assets. Optional assets may skip with an explicit warning; required runtime assets must fail clearly.
- Preserve visual evidence and logs on both successful and failed asset builds.
- Keep generated asset publication narrowly scoped. Never commit all worktree changes from a Godot/Blender runner.
- Avoid `cancel-in-progress: true` for workflows that publish shared branch assets unless the build is safely restartable and its outputs are isolated.
- Do not merge a CI refactor with unexplained red checks. Validate the new trigger matrix and compare the test coverage before merging.

## Validation checklist for this PR

- [ ] Dedicated indentation workflow still runs on changed GDScript PRs and pushes.
- [ ] PR-focused static checks still validate changed JSON.
- [ ] Nightly/manual full regression still runs the gameplay and asset regression tests.
- [ ] Player Ara asset build can publish with a clean worktree and safely retry a non-fast-forward push.
- [ ] No meaningful test commands were removed.
- [ ] Follow-up path-based PR test selection is handled separately, with a test-coverage comparison.
