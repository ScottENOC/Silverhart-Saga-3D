#!/usr/bin/env python3
"""Expose Ara's exact breast joint-group averages as named game-rig socket bones."""
from __future__ import annotations
import sys
from pathlib import Path

MARKER = "// SILVERHART_ARa_NIPPLE_JOINT_SOCKETS"
TARGET = Path("src/core/human.ts")

EXPORT_TARGET = Path("scripts/export-cli.ts")
EXPORT_MARKER = "// SILVERHART_PROFILE_WRAPPER_SUPPORT"
EXPORT_NEEDLE = "} else if (opt('params')) {\n  jobs.push({ ...DEFAULT_PARAMS, ...JSON.parse(readFileSync(opt('params')!, 'utf8')), ...overrides });\n} else if (opt('random')) {"
EXPORT_REPLACEMENT = "} else if (opt('params')) {\n  // SILVERHART_PROFILE_WRAPPER_SUPPORT\n  const raw = JSON.parse(readFileSync(opt('params')!, 'utf8')) as Record<string, unknown>;\n  if (raw.kind === 'silverhart-ara-export') {\n    const preset = typeof raw.preset === 'string' ? PRESETS[raw.preset] : undefined;\n    if (raw.preset && !preset) throw new Error(`Unknown Ara preset \"${String(raw.preset)}\"`);\n    if (!raw.params || typeof raw.params !== 'object' || Array.isArray(raw.params))\n      throw new Error('Silverhart Ara profile has no params object');\n    jobs.push({ ...DEFAULT_PARAMS, ...(preset ?? {}), ...(raw.params as Partial<HumanParams>), ...overrides });\n  } else {\n    jobs.push({ ...DEFAULT_PARAMS, ...(raw as Partial<HumanParams>), ...overrides });\n  }\n} else if (opt('random')) {"
JOINT_INSERT = "    let nippleHeads: Vec3[] = (['L', 'R'] as const).map((side) => joint(`breast.${side}____tail`));\n"
BONES_NEEDLE = "    let bones = placeBones(defs, joint);\n"
POSE_NEEDLE = """      bones = posed.bones;
      hand = Object.fromEntries(Object.entries(hand).map(([k, v]) => [k, posed.move(handIdx, v)])) as unknown as HandJoints;"""
POSE_REPLACEMENT = """      bones = posed.bones;
      nippleHeads = nippleHeads.map((point) => posed.move(bones.findIndex((bone) => bone.name === 'Spine2'), point));
      hand = Object.fromEntries(Object.entries(hand).map(([k, v]) => [k, posed.move(handIdx, v)])) as unknown as HandJoints;"""
SOCKET_NEEDLE = "    const sizeK = ((maxBodyY - minY) * DM) / 1.8;"
SOCKET_INSERT = """    // SILVERHART_ARa_NIPPLE_JOINT_SOCKETS
    // These are the same morphed MakeHuman joint-group averages used by Ara's bikini generator.
    // Expose them on the game rig, which otherwise absorbs breast weights into Spine2.
    const nippleParent = bones.findIndex((bone) => bone.name === 'Spine2');
    if (nippleParent < 0) throw new Error('Ara game rig has no Spine2 parent for nipple landmarks');
    for (const [index, side] of (['L', 'R'] as const).entries()) {
      const head = nippleHeads[index];
      const tail: Vec3 = [head[0], head[1], head[2] + 0.03];
      bones.push({
        name: `AraNipple_${side}`, parent: nippleParent, head, tail,
        // The Blender anatomy pass sets the final socket orientation from the measured skin normal.
        rot: [-1, 0, 0, 0, 0, 1, 0, 1, 0],
      });
    }
"""

def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: patch_nipple_socket_export.py PATH_TO_PINNED_ARA_REPO")
    root = Path(sys.argv[1])
    target = root / TARGET
    source = target.read_text(encoding="utf-8")
    if MARKER not in source:
        if source.count(BONES_NEEDLE) != 1 or source.count(POSE_NEEDLE) != 1 or source.count(SOCKET_NEEDLE) != 1:
            raise SystemExit(f"Expected unique Ara rig insertion points in {target}; refusing an uncertain patch")
        source = source.replace(BONES_NEEDLE, JOINT_INSERT + BONES_NEEDLE)
        source = source.replace(POSE_NEEDLE, POSE_REPLACEMENT)
        source = source.replace(SOCKET_NEEDLE, SOCKET_INSERT + SOCKET_NEEDLE)
        target.write_text(source, encoding="utf-8")
    export_target = root / EXPORT_TARGET
    export_source = export_target.read_text(encoding="utf-8")
    if EXPORT_MARKER not in export_source:
        if export_source.count(EXPORT_NEEDLE) != 1:
            raise SystemExit(f"Expected unique Ara params parser insertion point in {export_target}; refusing an uncertain patch")
        export_target.write_text(export_source.replace(EXPORT_NEEDLE, EXPORT_REPLACEMENT), encoding="utf-8")
    print("Ara source ready: nipple joint landmarks and Silverhart profile-wrapper import")

if __name__ == "__main__":
    main()

# CI trigger: rebuild all five native companion profiles when Ara export tooling changes.
