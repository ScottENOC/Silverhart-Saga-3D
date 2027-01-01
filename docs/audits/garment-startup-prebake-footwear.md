# Garment startup, prebake correctness, and procedural footwear

## Purpose

Track the startup issues exposed by the pre-#1085 garment startup profile. This work is separate from the #1085 garment-layer interaction foundation. It must not resume broad performance optimisation until the generated armour has been visually reviewed in-game.

## Evidence from the captured startup run

- The player starting-outfit prebake is rejected because the body asset hash does not match the bake. Four garments are generated at runtime; the reported geometry-generation stage is about 83.9 seconds.
- Wren loads four base layers from its starting-outfit prebake, then generates leather armour at runtime. The armour batch reports about 126.4 seconds; total garment startup is about 132.2 seconds.
- Tomlin loads three base layers from prebake, then generates leather armour at runtime. The armour batch reports about 139.6 seconds.
- Hask also reports a leather-armour starting-outfit fallback, but the captured excerpt does not include its completed runtime timing.
- Garrick, Oskar, and Wick resolve sandals through legacy male_sandals.glb. Dray and Tomlin resolve combat boots through legacy male_combat_boots.glb.
- The shown collision-correction diagnostics report no unresolved penetrations and successful skin transfer. These are technical checks, not proof of acceptable visual fit.

## Workstream A — prebake correctness

1. Trace why the player's body asset hash differs from the starting-outfit bake. Identify the exact inputs contributing to the bake key and runtime key; do not weaken cache validation to force a hit.
2. Reconcile starting-outfit prebake manifests with actual starting equipment for Wren, Tomlin, and Hask, including leather armour where it is genuinely part of the starting loadout.
3. Verify that a prebake contains the exact garments and body-shape signature requested at runtime.
4. Add regression coverage for cache-key mismatch diagnosis and manifest/equipment parity.
5. Keep legitimate runtime fallback behaviour for changed body shapes or equipment, but make the reason explicit.

## Workstream B — legacy footwear boundary

1. Trace the character-data and fitting path that resolves sandals and combat_boots to male_sandals.glb and male_combat_boots.glb.
2. Do not treat those GLBs as procedural garment success or add them to the procedural prebake manifest.
3. Until procedural footwear exists, represent unsupported footwear explicitly in diagnostics and tests rather than silently reporting a successful procedural garment fit.
4. Preserve character intent/garment identity where appropriate; do not invent procedural boot or sandal geometry in this work unless a separate, properly scoped implementation is justified.
5. Add tests proving that unsupported footwear cannot silently pass as generated procedural clothing.

## Workstream C — visual gate before optimisation

- Review the current layered leather armour in-game, especially the large geometric corrections reported for cuirass and armour components.
- Record visual acceptance/rejection and concrete defects before changing fitting behaviour.
- Do not undertake broad garment-generation performance optimisation in this PR. Optimisation is deferred until the appearance is accepted.

## Acceptance criteria

- Player cache miss has a traced, evidence-backed cause and a regression test; no cache-key validation is bypassed.
- Starting-outfit manifests and actual starting equipment agree for the audited characters, or any intentional runtime-only item is documented and tested.
- Legacy GLB footwear is clearly classified as legacy/unsupported rather than procedural output.
- Tests distinguish prebaked, runtime-generated, and legacy-fallback garment paths.
- Visual review is recorded; no performance optimisation is bundled ahead of that review.

## Baseline and scope notes

- Base branch: dev, after merge of #1085.
- The captured startup log predates #1085 and is evidence for the startup/prebake/legacy-path investigation, not a regression test of #1085.
- The reported timings are observations from that run, not performance targets.
- Procedural footwear is not assumed to exist. This PR must not claim that boots or sandals are procedurally generated until that category is implemented and validated.

## Investigation update

### Player body-hash mismatch

The player prebake manifest currently records `art/characters/hollowmere/player_avatar.glb`. The general player actor factory also has female/male runtime fallback assets under `art/characters/ara_runtime/ara_player_*_body.glb`; the actual runtime body path must be captured before deciding whether the mismatch is an expected custom-player-body rejection or a stale bake. The cache must continue rejecting a non-identical body. The loader now reports manifest body path, runtime body path, expected SHA-256, and actual SHA-256 so the next startup run can settle this directly.

### Footwear boundary implementation

The actor's runtime-generated garment allowlist does not include shoes, but the visibility path previously fell through to `_load_garment_attachment()`, which can resolve wearer-specific legacy fitted GLBs. `combat_boots` and `sandals` are now explicitly blocked before that loader is reached and produce a one-time unsupported-procedural-footwear warning. Their catalogue identities remain intact; no GLB has been added to procedural generation or prebakes.

### Manifest reconciliation caution

The committed Wren prebake contains bra, briefs, fatigue shirt, and trousers. Tomlin and Hask manifests contain briefs, trousers, and uniform shirt. The startup capture reports leather armour being equipped later and generated at runtime. Do not simply append armour IDs to these manifests: the bake must use the exact live starting equipment state and armour geometry signature, otherwise a superficially complete manifest would be stale or invalid. Trace the equipment-state timing and rerun the canonical bake for only the affected characters after that source is established.

### Tests

Added `tests/test_ara_legacy_footwear_boundary.gd` and a dedicated PR-focused validation job. CI results are pending; this update does not claim a passing test.
