#!/usr/bin/env python3
"""Patch the pinned Ara generator to export its own breast joint landmarks as bones.

Ara's bikini generator resolves breast.L/R____tail from MakeHuman's named joint
vertex groups. This patch exposes those same morphed coordinates in the game
rig, which otherwise folds the breast weights into Spine2 and discards the
landmark bones. It does not estimate nipple positions from the chest surface.
"""
from __future__ import annotations

import sys
from pathlib import Path

MARKER = "// SILVERHART_ARa_NIPPLE_JOINT_SOCKETS"
NEEDLE = '    const sizeK = ((maxBodyY - minY) * DM) / 1.8;'

INSERT = """    // SILVERHART_ARa_NIPPLE_JOINT_SOCKETS
    // Reuse the exact MakeHuman joint-group averages used by Ara's bikini cups.
    // The game rig has no breast bones, so expose the points as dedicated
    // socket bones parented to Spine2 instead of trying to recover them later.
    let nippleHeads: Vec3[] = (['L', 'R'] as const).map((side) => joint(`breast.${side}____tail`));
    const nippleParent = bones.findIndex((bone) => bone.name === 'Spine2');
    if (nippleParent < 0) throw new Error('Ara game rig has no Spine2 parent for nipple landmarks');
    if (p.restPose === 'T') {
      const posed = applyTPose(bones, out.map(([m]) => m));
      bones = posed.bones;
      hand = Object.fromEntries(Object.entries(hand).map(([k, v]) => [k, posed.move(handIdx, v)])) as unknown as HandJoints;
      nippleHeads = nippleHeads.map((point) => posed.move(nippleParent, point));
    }
    for (const [index, side] of (['L', 'R'] as const).entries()) {
      const head = nippleHeads[index];
      const tail: Vec3 = [head[0], head[1], head[2] + 0.03];
      bones.push({
        name: `AraNipple_${side}`, parent: nippleParent, head, tail,
        // The Blender anatomy pass replaces this locator orientation with the
        // measured body-surface normal when it creates SOCKET_Nipple_L/R.
        rot: [-1, 0, 0, 0, 0, 1, 0, -1, 0],
      });
    }
"""
def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: patch_nipple_socket_export.py PATH_TO_PINNED_ARA_REPO")
    target = Path(sys.argv[1]) / "src/core/human.ts"
    source = target.read_text(encoding="utf-8")
    if MARKER in source:
        print("Ara nipple joint socket export patch already applied")
        return
    if source.count(NEEDLE) != 1:
        raise SystemExit(f"Expected exactly one Ara rig insertion point in {target}; refusing an uncertain patch")
    target.write_text(source.replace(NEEDLE, INSERT + NEEDLE), encoding="utf-8")
    print("Patched Ara game rig to export AraNipple_L/R from breast joint-group averages")

if __name__ == "__main__":
    main()
