#!/usr/bin/env python3
"""Build the Silverhart hunting bow and arrow props as standalone GLBs.

    python tools/ara/build_bow_props.py [--output art/characters/ara_runtime/props]

Needs only numpy. Writes silverhart_bow.glb and silverhart_arrow.glb and updates
weapon_manifest.json.

Frames (glTF / Godot metres, +Y up):

Bow  origin = centre of the grip, on the stave (the hand's WeaponR socket).
     +Y  stave axis (top limb), the axis the hand grips across.
     +Z  toward the target (the back of the bow); the string is on the -Z side.
     +X  out of the palm; the arrow rests on this side of the grip.
     Nodes: Stave (mesh, morph target "draw"), Grip, Nocks, Bowstring (braced
     string, hidden at runtime while BowRig draws its own), and empty markers
     TipTop / TipBottom (braced nock points), TipTopDrawn / TipBottomDrawn (the
     same points at full draw) and ArrowRest.
Arrow  origin = nock (tail), +Y toward the point, 0.75 m long.
"""
import argparse
import hashlib
import json
import math
import struct
from pathlib import Path

import numpy as np

# ------------------------------------------------------------------ dimensions
LIMB = 0.66            # half length of the stave along Y
GRIP_HALF = 0.075      # grip wrap runs y = -GRIP_HALF .. +GRIP_HALF
BRACE = 0.20           # how far the limbs sweep back toward the archer (braced)
RECURVE = 0.05         # tips kick forward again by this much
BRACED = dict(sweep=BRACE, limb=LIMB)
DRAWN = dict(sweep=0.335, limb=0.645)   # same stave at full draw
REST = (0.021, 0.060, 0.0)              # arrow rest, bow frame
ARROW_LENGTH = 0.75

WOOD = ("Yew stave", (0.36, 0.20, 0.09, 1.0), 0.0, 0.62)
WRAP = ("Grip leather", (0.10, 0.055, 0.03, 1.0), 0.0, 0.8)
HORN = ("Horn nock", (0.78, 0.72, 0.58, 1.0), 0.0, 0.45)
STRING = ("Waxed string", (0.62, 0.56, 0.42, 1.0), 0.0, 0.9)
SHAFT = ("Ash shaft", (0.55, 0.38, 0.2, 1.0), 0.0, 0.65)
STEEL = ("Arrowhead steel", (0.55, 0.57, 0.6, 1.0), 0.85, 0.3)
FLETCH = ("Goose fletching", (0.88, 0.86, 0.8, 1.0), 0.0, 0.85)
FLETCH_COCK = ("Cock feather", (0.52, 0.12, 0.1, 1.0), 0.0, 0.85)


# ------------------------------------------------------------------ geometry
def _unit(v):
    v = np.asarray(v, dtype=float)
    n = np.linalg.norm(v, axis=-1, keepdims=True)
    return v / np.where(n < 1e-12, 1.0, n)


class Mesh:
    def __init__(self):
        self.p, self.n, self.i = [], [], []

    def add(self, positions, normals, faces):
        base = sum(len(x) for x in self.p)
        self.p.append(np.asarray(positions, dtype=float))
        self.n.append(np.asarray(normals, dtype=float))
        self.i.append(np.asarray(faces, dtype=np.uint32) + base)

    def arrays(self):
        return np.vstack(self.p), np.vstack(self.n), np.vstack(self.i)


def sweep(centres, ref, rx, rz, segments=10, cap_start=True, cap_end=True):
    """Elliptical tube along `centres`. Cross-section axes: `ref` (x) and tangent x ref (z)."""
    centres = np.asarray(centres, dtype=float)
    count = len(centres)
    tangent = np.zeros_like(centres)
    tangent[1:-1] = centres[2:] - centres[:-2]
    tangent[0] = centres[1] - centres[0]
    tangent[-1] = centres[-1] - centres[-2]
    tangent = _unit(tangent)
    ref = _unit(np.broadcast_to(np.asarray(ref, dtype=float), centres.shape))
    other = _unit(np.cross(tangent, ref))
    rx = np.broadcast_to(np.asarray(rx, dtype=float), (count,))
    rz = np.broadcast_to(np.asarray(rz, dtype=float), (count,))
    ang = np.linspace(0, 2 * math.pi, segments, endpoint=False)
    pos, nor = [], []
    for k in range(count):
        for a in ang:
            c, s = math.cos(a), math.sin(a)
            pos.append(centres[k] + ref[k] * rx[k] * c + other[k] * rz[k] * s)
            nor.append(_unit(ref[k] * c / max(rx[k], 1e-6) + other[k] * s / max(rz[k], 1e-6)))
    faces = []
    for k in range(count - 1):
        for j in range(segments):
            a = k * segments + j
            b = k * segments + (j + 1) % segments
            faces.append((a, b, b + segments))
            faces.append((a, b + segments, a + segments))
    pos, nor = list(pos), list(nor)
    for end, flip in ((0, True), (count - 1, False)):
        if (end == 0 and not cap_start) or (end != 0 and not cap_end):
            continue
        centre_index = len(pos)
        pos.append(centres[end])
        nor.append(-tangent[end] if flip else tangent[end])
        ring_base = len(pos)
        for j in range(segments):
            pos.append(pos[end * segments + j])
            nor.append(nor[centre_index])
        for j in range(segments):
            a, b = ring_base + j, ring_base + (j + 1) % segments
            faces.append((centre_index, b, a) if flip else (centre_index, a, b))
    return np.array(pos), np.array(nor), np.array(faces)


def box(centre, size, ref_x=(1, 0, 0)):
    cx, cy, cz = centre
    sx, sy, sz = (s / 2 for s in size)
    pos, nor, faces = [], [], []
    for axis, sign in ((0, 1), (0, -1), (1, 1), (1, -1), (2, 1), (2, -1)):
        n = np.zeros(3)
        n[axis] = sign
        u, v = [a for a in range(3) if a != axis]
        corners = []
        for du, dv in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            q = np.zeros(3)
            q[axis] = sign * (sx, sy, sz)[axis]
            q[u] = du * (sx, sy, sz)[u]
            q[v] = dv * (sx, sy, sz)[v]
            corners.append(q + (cx, cy, cz))
        base = len(pos)
        pos += corners
        nor += [n] * 4
        for tri in ((0, 1, 2), (0, 2, 3)):
            a, b, c = (pos[base + i] for i in tri)
            if np.dot(np.cross(b - a, c - a), n) < 0:
                tri = (tri[0], tri[2], tri[1])
            faces.append(tuple(base + i for i in tri))
    return np.array(pos), np.array(nor), np.array(faces)


def cone(base_centre, tip, radius, segments=10):
    base_centre, tip = np.asarray(base_centre, float), np.asarray(tip, float)
    axis = _unit(tip - base_centre)
    ref = _unit(np.cross(axis, (1, 0, 0) if abs(axis[0]) < 0.9 else (0, 0, 1)))
    other = np.cross(axis, ref)
    pos, nor, faces = [tip], [axis], []
    ring = []
    for j in range(segments):
        a = 2 * math.pi * j / segments
        d = ref * math.cos(a) + other * math.sin(a)
        ring.append(base_centre + d * radius)
        nor.append(_unit(d * 0.8 + axis * 0.4))
    pos += ring
    for j in range(segments):
        faces.append((0, 1 + j, 1 + (j + 1) % segments))
    centre = len(pos)
    pos.append(base_centre)
    nor.append(-axis)
    ring2 = len(pos)
    for j in range(segments):
        pos.append(ring[j])
        nor.append(-axis)
    for j in range(segments):
        faces.append((centre, ring2 + (j + 1) % segments, ring2 + j))
    return np.array(pos), np.array(nor), np.array(faces)


# ------------------------------------------------------------------ bow shape
def limb_curve(sweep_depth, limb, steps=34):
    """Centre line of the stave, one point per step, bottom tip to top tip."""
    ys, zs = [], []
    for sign in (-1, 1):
        for k in range(steps + 1):
            u = k / steps
            y = GRIP_HALF + (limb - GRIP_HALF) * u
            s = u
            z = -sweep_depth * s ** 1.9
            kick = max(0.0, (s - 0.80) / 0.20)
            z += RECURVE * kick ** 2.2
            ys.append(sign * y)
            zs.append(z)
    pts = sorted(zip(ys, zs))
    # drop the duplicate pair at the grip and force a straight grip section.
    out = [(y, z) for y, z in pts]
    return np.array([(0.0, y, z) for y, z in out])


def stave_mesh(shape):
    curve = limb_curve(shape["sweep"], shape["limb"])
    count = len(curve)
    t = np.abs(curve[:, 1]) / shape["limb"]
    rx = 0.0165 * (1 - t) + 0.0075 * t          # limb width
    rz = 0.0135 * (1 - t) + 0.0055 * t          # limb depth
    rx = np.where(np.abs(curve[:, 1]) < GRIP_HALF + 0.01, 0.0165, rx)
    return sweep(curve, (1, 0, 0), rx, rz, segments=10)


def tip_points(shape):
    curve = limb_curve(shape["sweep"], shape["limb"])
    return curve[-1], curve[0]  # top, bottom


def grip_mesh():
    ys = np.linspace(-GRIP_HALF, GRIP_HALF, 9)
    centres = np.array([(0.0, y, 0.0) for y in ys])
    swell = 1.0 + 0.18 * np.cos(ys / GRIP_HALF * math.pi / 2)
    return sweep(centres, (1, 0, 0), 0.0185 * swell, 0.0175 * swell, segments=12)


def nock_meshes():
    out = []
    for top in (True, False):
        tip = tip_points(BRACED)[0 if top else 1]
        d = _unit((tip - (0, np.sign(tip[1]) * (LIMB - 0.05), -BRACE * 0.7)))
        centres = np.array([tip + d * (k * 0.012 - 0.025) for k in range(5)])
        out.append(sweep(centres, (1, 0, 0), np.linspace(0.011, 0.0065, 5), np.linspace(0.0095, 0.0055, 5), segments=8))
    return out


def string_mesh():
    top, bottom = tip_points(BRACED)
    return sweep(np.array([bottom, (bottom + top) / 2, top]), (1, 0, 0), 0.0021, 0.0021, segments=5)


def shelf_mesh():
    # Small leather-covered arrow shelf above the fist, on the +X side of the grip.
    return box((0.0215, 0.055, 0.0), (0.016, 0.018, 0.05))


# ------------------------------------------------------------------ arrow
def arrow_meshes():
    L = ARROW_LENGTH
    shaft = sweep(np.array([(0, 0.0, 0), (0, L - 0.045, 0)]), (1, 0, 0), 0.0036, 0.0036, segments=8)
    nock = sweep(np.array([(0, -0.012, 0), (0, 0.004, 0)]), (1, 0, 0), np.array([0.0052, 0.0044]), np.array([0.0052, 0.0044]), segments=8)
    head = cone((0, L - 0.045, 0), (0, L, 0), 0.0058)
    socket = sweep(np.array([(0, L - 0.07, 0), (0, L - 0.045, 0)]), (1, 0, 0), np.array([0.0042, 0.0056]), np.array([0.0042, 0.0056]), segments=8)
    vanes = []
    for k, material in enumerate((FLETCH_COCK, FLETCH, FLETCH)):
        angle = k * 2 * math.pi / 3
        d = np.array([math.cos(angle), 0.0, math.sin(angle)])
        cross = np.array([-math.sin(angle), 0.0, math.cos(angle)])
        ys = np.linspace(0.03, 0.14, 7)
        pts, nors, faces = [], [], []
        for y in ys:
            h = 0.014 * math.sin(math.pi * min(1.0, (y - 0.03) / 0.11 * 0.9 + 0.05)) + 0.0012
            pts += [np.array([0, y, 0]) + d * 0.0034, np.array([0, y, 0]) + d * (0.0034 + h)]
            nors += [cross, cross]
        for k2 in range(len(ys) - 1):
            a = k2 * 2
            faces += [(a, a + 2, a + 3), (a, a + 3, a + 1)]
        # Back faces so the vane shows from both sides.
        n = len(pts)
        pts += list(pts)
        nors += [-x for x in nors[:n]]
        faces += [(f[0] + n, f[2] + n, f[1] + n) for f in faces[: len(faces)]]
        vanes.append((material, (np.array(pts), np.array(nors), np.array(faces))))
    return shaft, nock, head, socket, vanes


# ------------------------------------------------------------------ glTF writer
class Gltf:
    def __init__(self):
        self.bin = bytearray()
        self.views, self.accessors, self.materials, self.meshes, self.nodes = [], [], [], [], []
        self._mat_index = {}

    def _pad(self):
        while len(self.bin) % 4:
            self.bin.append(0)

    def _view(self, data, target=None):
        self._pad()
        start = len(self.bin)
        self.bin += data
        view = {"buffer": 0, "byteOffset": start, "byteLength": len(data)}
        if target:
            view["target"] = target
        self.views.append(view)
        return len(self.views) - 1

    def accessor(self, array, kind, component, target=None, with_bounds=False):
        data = np.ascontiguousarray(array).tobytes()
        acc = {"bufferView": self._view(data, target), "componentType": component,
               "count": int(len(array)), "type": kind}
        if with_bounds:
            acc["min"] = [float(x) for x in np.min(array, axis=0)]
            acc["max"] = [float(x) for x in np.max(array, axis=0)]
        self.accessors.append(acc)
        return len(self.accessors) - 1

    def material(self, spec):
        name, colour, metal, rough = spec
        if name not in self._mat_index:
            self.materials.append({"name": name, "pbrMetallicRoughness": {
                "baseColorFactor": list(colour), "metallicFactor": metal, "roughnessFactor": rough}})
            self._mat_index[name] = len(self.materials) - 1
        return self._mat_index[name]

    def mesh(self, name, parts, targets=None, target_names=None):
        """parts: list of (material, (positions, normals, faces)). targets: per-part list of position arrays."""
        primitives = []
        for index, (material, (p, n, f)) in enumerate(parts):
            prim = {
                "attributes": {
                    "POSITION": self.accessor(p.astype("<f4"), "VEC3", 5126, 34962, True),
                    "NORMAL": self.accessor(n.astype("<f4"), "VEC3", 5126, 34962),
                },
                "indices": self.accessor(f.astype("<u4").reshape(-1), "SCALAR", 5125, 34963),
                "material": self.material(material),
            }
            if targets:
                prim["targets"] = [{"POSITION": self.accessor((t[index] - p).astype("<f4"), "VEC3", 5126, 34962, True)}
                                   for t in targets]
            primitives.append(prim)
        entry = {"name": name, "primitives": primitives}
        if target_names:
            entry["extras"] = {"targetNames": target_names}
            entry["weights"] = [0.0] * len(target_names)
        self.meshes.append(entry)
        return len(self.meshes) - 1

    def node(self, name, mesh=None, translation=None, children=None):
        entry = {"name": name}
        if mesh is not None:
            entry["mesh"] = mesh
        if translation is not None:
            entry["translation"] = [float(x) for x in translation]
        if children:
            entry["children"] = children
        self.nodes.append(entry)
        return len(self.nodes) - 1

    def write(self, path, root):
        self._pad()
        doc = {
            "asset": {"version": "2.0", "generator": "tools/ara/build_bow_props.py"},
            "scene": 0, "scenes": [{"nodes": [root]}], "nodes": self.nodes,
            "meshes": self.meshes, "materials": self.materials,
            "accessors": self.accessors, "bufferViews": self.views,
            "buffers": [{"byteLength": len(self.bin)}],
        }
        text = json.dumps(doc, separators=(",", ":")).encode()
        text += b" " * (-len(text) % 4)
        total = 12 + 8 + len(text) + 8 + len(self.bin)
        blob = struct.pack("<4sII", b"glTF", 2, total)
        blob += struct.pack("<I4s", len(text), b"JSON") + text
        blob += struct.pack("<I4s", len(self.bin), b"BIN\x00") + bytes(self.bin)
        Path(path).write_bytes(blob)


def build_bow(path):
    g = Gltf()
    braced = stave_mesh(BRACED)
    drawn = stave_mesh(DRAWN)
    assert braced[0].shape == drawn[0].shape
    stave = g.mesh("Stave", [(WOOD, braced)], targets=[[drawn[0]]], target_names=["draw"])
    grip = g.mesh("Grip", [(WRAP, grip_mesh()), (WRAP, shelf_mesh())])
    nocks = g.mesh("Nocks", [(HORN, nock_meshes()[0]), (HORN, nock_meshes()[1])])
    string = g.mesh("Bowstring", [(STRING, string_mesh())])
    top, bottom = tip_points(BRACED)
    top_d, bottom_d = tip_points(DRAWN)
    children = [
        g.node("Stave", stave), g.node("Grip", grip), g.node("Nocks", nocks), g.node("Bowstring", string),
        g.node("TipTop", translation=top), g.node("TipBottom", translation=bottom),
        g.node("TipTopDrawn", translation=top_d), g.node("TipBottomDrawn", translation=bottom_d),
        g.node("ArrowRest", translation=REST),
    ]
    root = g.node("silverhart_bow", children=children)
    g.write(path, root)


def build_arrow(path):
    g = Gltf()
    shaft, nock, head, socket, vanes = arrow_meshes()
    parts = [(SHAFT, shaft), (FLETCH_COCK, nock), (STEEL, head), (STEEL, socket)] + vanes
    mesh = g.mesh("Arrow", parts)
    root = g.node("silverhart_arrow", mesh)
    g.write(path, root)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=Path("art/characters/ara_runtime/props"))
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    build_bow(args.output / "silverhart_bow.glb")
    build_arrow(args.output / "silverhart_arrow.glb")
    manifest_path = args.output / "weapon_manifest.json"
    if manifest_path.exists():
        manifest = json.loads(manifest_path.read_text())
        for name in ("silverhart_bow.glb", "silverhart_arrow.glb"):
            data = (args.output / name).read_bytes()
            manifest.setdefault("assets", {})[name] = {"size_bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}
        manifest["silverhart_bow_builder"] = "tools/ara/build_bow_props.py"
        manifest_path.write_text(json.dumps(manifest, indent=2) + "\n")
    print("wrote", args.output / "silverhart_bow.glb", args.output / "silverhart_arrow.glb")


if __name__ == "__main__":
    main()
