#!/usr/bin/env python3
"""Run a focused Godot test set based on the files changed in a pull request."""
from __future__ import annotations

import argparse
import os
import subprocess
import sys
from pathlib import Path, PurePosixPath

GROUPS = {
    "world": [
        "test_hex_grid.gd",
        "test_world_movement.gd",
        "test_world_player_movement_controller.gd",
        "test_building_framework.gd",
        "test_world_building_factory.gd",
        "test_campaign2_continuous_interior_integrator.gd",
        "test_campaign2_interior_exterior_links.gd",
        "test_campaign2_multistory_location_runtime.gd",
        "test_campaign2_world_cell_loader.gd",
        "test_world_cave_entrance_presentation.gd",
    ],
    "campaign": [
        "test_campaign_ui.gd",
        "test_campaign_content.gd",
        "test_campaign_quest_service.gd",
        "test_campaign_npc_interaction_service.gd",
        "test_persistent_character_dialogue_content.gd",
        "test_companion_relationship_state.gd",
        "test_campaign_simulation_snapshot_builder.gd",
        "test_campaign_simulation_snapshot_restorer.gd",
        "test_camp_companion_dialogue.gd",
    ],
    "characters": [
        "test_character_systems.gd",
        "test_character_appearance.gd",
        "test_equipment_appearance.gd",
        "test_campaign_character_asset_resolution.gd",
        "test_npc_pass_through.gd",
        "test_items_and_equipment.gd",
        "test_wren_runtime_piercing.gd",
    ],
    "combat": [
        "test_combat_encounter_service.gd",
        "test_combat_and_reactions.gd",
        "test_combat_encounter_controller.gd",
        "test_spell_rules.gd",
        "test_spell_casting.gd",
        "test_all_spell_effects.gd",
    ],
    "presentation": [
        "test_hex_actor_presentation.gd",
        "test_character_appearance.gd",
    ],
    "shared": [
        "test_character_systems.gd",
        "test_campaign_world_services.gd",
        "test_world_movement.gd",
        "test_combat_encounter_service.gd",
        "test_items_and_equipment.gd",
        "test_campaign_ui.gd",
    ],
}


def changed_files() -> list[str]:
    base = os.environ.get("BASE_SHA", "")
    head = os.environ.get("CHECK_SHA", "HEAD")
    if not base or base == "0000000000000000000000000000000000000000":
        base = subprocess.check_output(["git", "rev-parse", "HEAD^"], text=True).strip()
    output = subprocess.check_output(
        ["git", "diff", "--name-only", base, head], text=True
    )
    return [line.strip() for line in output.splitlines() if line.strip()]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--only", nargs="+", metavar="TEST",
        help="Run only these test_*.gd files (bypasses changed-file selection).",
    )
    parser.add_argument(
        "--exclude", nargs="*", default=[], metavar="TEST",
        help="Exclude these test_*.gd files from the selected subsystem suite.",
    )
    args = parser.parse_args()

    changed = changed_files()
    groups: set[str] = set()
    explicit_tests: set[str] = set()
    for name in changed:
        path = PurePosixPath(name)
        parts = set(path.parts)
        if "tests" in parts and path.name.startswith("test_") and path.suffix == ".gd":
            explicit_tests.add(path.name)
        if "project.godot" in path.name or "autoload" in path.name:
            groups.add("shared")
        if "world" in parts or name.startswith("data/world/"):
            groups.add("world")
        if name == "data/characters/campaign2_named_npc_profiles.json":
            # These profiles are consumed by streamed world actors. The
            # registry/runtime regression tests cover this path directly;
            # do not fan out into unrelated campaign dialogue/quest suites.
            groups.add("world")
        elif parts.intersection({"campaign", "quests", "simulation", "save"}) or name.startswith("data/characters/"):
            groups.add("campaign")
        if (("characters" in parts and name != "data/characters/campaign2_named_npc_profiles.json")
                or name.startswith("art/characters/")):
            groups.add("characters")
        if "combat" in parts or "spells" in parts:
            groups.add("combat")
        if parts.intersection({"ui", "presentation"}) or name.startswith("art/ui/"):
            groups.add("presentation")
        if "core" in parts:
            groups.add("shared")

    selected = set(args.only) if args.only else set(explicit_tests)
    if not args.only:
        for group in groups:
            selected.update(GROUPS[group])
    selected.difference_update(args.exclude)
    invalid = sorted(name for name in selected if not name.startswith("test_") or not name.endswith(".gd"))
    missing = sorted(name for name in selected if not (Path("tests") / name).is_file())
    if invalid or missing:
        print(f"Invalid test names: {invalid}; missing test files: {missing}", file=sys.stderr)
        return 2

    if not selected:
        print("No subsystem-specific tests selected; import and startup smoke checks still run.")
        return 0

    print("Changed files:")
    for name in changed:
        print(f"  {name}")
    # Run the directly affected runtime regression first. Broad subsystem suites
    # may contain unrelated pre-existing failures; they must not prevent this
    # change-specific test from executing and reporting its own result.
    ordered_tests = sorted(
        selected,
        key=lambda name: (name != "test_wren_runtime_piercing.gd", name),
    )

    print("Selected focused tests:")
    for name in ordered_tests:
        print(f"  {name}")

    for name in ordered_tests:
        path = f"res://tests/{name}"
        command = [
            "bash", "tools/ci/run_godot_checked.sh",
            "godot", "--headless", "--path", ".", "--script", path,
        ]
        print(f"::group::{name}", flush=True)
        try:
            result = subprocess.run(command, check=False, timeout=300)
        except subprocess.TimeoutExpired:
            print(f"Focused test timed out after 300 seconds: {name}", file=sys.stderr, flush=True)
            print("::endgroup::", flush=True)
            return 124
        print("::endgroup::", flush=True)
        if result.returncode:
            print(f"Focused test failed: {name}", file=sys.stderr)
            return result.returncode
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
