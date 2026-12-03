#!/usr/bin/env python3
"""Expose Ara's exact breast joint-group averages as named game-rig socket bones."""
from __future__ import annotations
import sys
from pathlib import Path

MARKER = "// SILVERHART_ARa_NIPPLE_JOINT_SOCKETS"
TARGET = Path("src/core/human.ts")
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
        rot: [-1, 0, 0, 0, 0, 1, 0, -1, 0],
      });
    }
"""

def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: patch_nipple_socket_export.py PATH_TO_PINNED_ARA_REPO")
    target = Path(sys.argv[1]) / TARGET
    source = target.read_text(encoding="utf-8")
    if MARKER in source:
        print("Ara nipple joint socket export patch already applied")
        return
    if source.count(BONES_NEEDLE) != 1 or source.count(POSE_NEEDLE) != 1 or source.count(SOCKET_NEEDLE) != 1:
        raise SystemExit(f"Expected unique Ara rig insertion points in {target}; refusing an uncertain patch")
    source = source.replace(BONES_NEEDLE, JOINT_INSERT + BONES_NEEDLE)
    source = source.replace(POSE_NEEDLE, POSE_REPLACEMENT)
    source = source.replace(SOCKET_NEEDLE, SOCKET_INSERT + SOCKET_NEEDLE)
    target.write_text(source, encoding="utf-8")
    print("Patched Ara game rig to export AraNipple_L/R from breast joint-group averages")

if __name__ == "__main__":
    main()
