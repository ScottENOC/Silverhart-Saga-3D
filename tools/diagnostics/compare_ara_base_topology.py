#!/usr/bin/env python3
"""Compare companion GLB body UV-triangle topology with Ara's MakeHuman base mesh.

This is an investigation only: it does not edit assets or decide nipple locations.
A high UV-triangle match means a reference triangle can potentially be transferred
from the Ara/MakeHuman base mesh to the exported body without a bounding-box guess.
"""
from __future__ import annotations

import collections
import json
import math
import struct
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BASE_OBJ_URL = (
    "https://raw.githubusercontent.com/makehumancommunity/makehuman/"
    "master/makehuman/data/3dobjs/base.obj"
)
COMPANIONS = ("wren", "dagna", "reyna", "mirabel", "aldric")
COMPANION_DIR = ROOT / "art" / "characters" / "companions"
OUT = ROOT / "artifacts" / "ara-topology"
COMPONENTS = {
    5120: ("b", 1), 5121: ("B", 1), 5122: ("h", 2),
    5123: ("H", 2), 5125: ("I", 4), 5126: ("f", 4),
}
TYPE_COUNTS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def load_base_uv_triangles(path: Path):
    uvs = []
    faces = []
    group = ""
    for raw in path.read_text(encoding="utf-8", errors="replace").splitlines():
        p = raw.strip().split()
        if not p:
            continue
        if p[0] == "g":
            group = p[1] if len(p) > 1 else ""
        elif p[0] == "vt":
            uvs.append((float(p[1]), float(p[2])))
        elif p[0] == "f" and group == "body":
            corners = []
            for token in p[1:]:
                bits = token.split("/")
                if len(bits) < 2 or not bits[1]:
                    raise ValueError("MakeHuman body face has no UV index")
                corners.append(int(bits[1]) - 1)
            for i in range(1, len(corners) - 1):
                faces.append((corners[0], corners[i], corners[i + 1]))
    return uvs, faces


def glb_chunks(path: Path):
    data = path.read_bytes()
    if data[:4] != b"glTF":
        raise ValueError(f"{path.name}: not a GLB")
    version, total = struct.unpack_from("<II", data, 4)
    if version != 2 or total != len(data):
        raise ValueError(f"{path.name}: unsupported GLB header")
    offset = 12
    doc = binary = None
    while offset < len(data):
        length, kind = struct.unpack_from("<II", data, offset)
        offset += 8
        chunk = data[offset:offset + length]
        offset += length
        if kind == 0x4E4F534A:
            doc = json.loads(chunk.decode("utf-8").rstrip(" \t\r\n\0"))
        elif kind == 0x004E4942:
            binary = chunk
    if doc is None or binary is None:
        raise ValueError(f"{path.name}: missing JSON or BIN chunk")
    return doc, binary


def accessor_values(doc, binary, accessor_index):
    acc = doc["accessors"][accessor_index]
    view = doc["bufferViews"][acc["bufferView"]]
    fmt, component_size = COMPONENTS[acc["componentType"]]
    count_per = TYPE_COUNTS[acc["type"]]
    stride = view.get("byteStride", component_size * count_per)
    start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    out = []
    for i in range(acc["count"]):
        vals = struct.unpack_from("<" + fmt * count_per, binary, start + i * stride)
        if acc.get("normalized") and acc["componentType"] != 5126:
            if fmt in ("B", "H"):
                maximum = (1 << (component_size * 8)) - 1
                vals = tuple(v / maximum for v in vals)
            elif fmt in ("b", "h"):
                maximum = (1 << (component_size * 8 - 1)) - 1
                vals = tuple(max(v / maximum, -1.0) for v in vals)
        out.append(vals)
    return out


def uv_key(uv, flip_v=False):
    u, v = float(uv[0]), float(uv[1])
    if flip_v:
        v = 1.0 - v
    return (round(u, 5), round(v, 5))


def triangle_counter(uvs, triangles, flip_v=False):
    counter = collections.Counter()
    for tri in triangles:
        key = tuple(sorted(uv_key(uvs[i], flip_v) for i in tri))
        counter[key] += 1
    return counter


def body_mesh_candidates(doc, binary):
    mats = doc.get("materials", [])
    names = []
    for mesh_i, mesh in enumerate(doc.get("meshes", [])):
        primitive_data = []
        triangle_total = 0
        uv_total = 0
        for prim in mesh.get("primitives", []):
            attrs = prim.get("attributes", {})
            if "POSITION" not in attrs or "TEXCOORD_0" not in attrs:
                continue
            positions = accessor_values(doc, binary, attrs["POSITION"])
            uvs = accessor_values(doc, binary, attrs["TEXCOORD_0"])
            if "indices" in prim:
                idx = [int(v[0]) for v in accessor_values(doc, binary, prim["indices"])]
            else:
                idx = list(range(len(positions)))
            if prim.get("mode", 4) != 4:
                continue
            triangles = [tuple(idx[i:i + 3]) for i in range(0, len(idx) - 2, 3)]
            primitive_data.append((uvs, triangles))
            triangle_total += len(triangles)
            uv_total += len(uvs)
        if primitive_data:
            mat_names = []
            for prim in mesh.get("primitives", []):
                mi = prim.get("material")
                if mi is not None and mi < len(mats):
                    mat_names.append(mats[mi].get("name", ""))
            names.append({
                "mesh_index": mesh_i,
                "name": mesh.get("name", f"mesh_{mesh_i}"),
                "material_names": mat_names,
                "triangles": triangle_total,
                "uv_vertices": uv_total,
                "primitives": primitive_data,
            })
    return names


def analyse_glb(path: Path, source_counter):
    doc, binary = glb_chunks(path)
    meshes = body_mesh_candidates(doc, binary)
    if not meshes:
        raise ValueError(f"{path.name}: no indexed triangle mesh with UVs")
    named = [m for m in meshes if any(
        word in (m["name"] + " " + " ".join(m["material_names"])).lower()
        for word in ("body", "skin", "torso")
    )]
    candidates = named or meshes
    chosen = max(candidates, key=lambda m: m["triangles"])
    glb_triangles = []
    for uvs, tris in chosen["primitives"]:
        glb_triangles.extend((uvs, tri) for tri in tris)

    results = {}
    for flip in (False, True):
        actual = collections.Counter()
        for uvs, tri in glb_triangles:
            actual[tuple(sorted(uv_key(uvs[i], flip) for i in tri))] += 1
        matched = sum((actual & source_counter).values())
        total = sum(actual.values())
        source_total = sum(source_counter.values())
        results["v_flipped" if flip else "direct"] = {
            "matched_triangles": matched,
            "glb_triangles": total,
            "source_body_triangles": source_total,
            "precision": round(matched / total, 6) if total else 0.0,
            "source_recall": round(matched / source_total, 6) if source_total else 0.0,
        }
    best_name = max(results, key=lambda k: results[k]["precision"])
    best = results[best_name]
    return {
        "file": path.name,
        "generator": doc.get("asset", {}).get("generator"),
        "glb_vertex_count": sum(m["uv_vertices"] for m in meshes),
        "selected_mesh": {
            "name": chosen["name"],
            "material_names": chosen["material_names"],
            "triangle_count": chosen["triangles"],
            "uv_vertex_count": chosen["uv_vertices"],
        },
        "uv_triangle_comparison": results,
        "best_orientation": best_name,
        "topology_correspondence_candidate": best["precision"] >= 0.98,
        "note": (
            "Strong UV-triangle match: source-to-export triangle mapping is feasible; "
            "still validate geometric/morph correspondence before using landmarks."
            if best["precision"] >= 0.98 else
            "No strong exact UV-triangle match: do not assume direct source topology correspondence."
        ),
    }


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    base_path = OUT / "makehuman_base.obj"
    if not base_path.exists():
        request = urllib.request.Request(BASE_OBJ_URL, headers={"User-Agent": "Silverhart-Saga-topology-audit"})
        with urllib.request.urlopen(request, timeout=90) as response:
            base_path.write_bytes(response.read())
    source_uvs, source_faces = load_base_uv_triangles(base_path)
    source_counter = triangle_counter(source_uvs, source_faces)
    report = {
        "source": {
            "url": BASE_OBJ_URL,
            "uv_coordinate_count": len(source_uvs),
            "body_triangle_count": len(source_faces),
        },
        "companions": [],
    }
    for name in COMPANIONS:
        path = COMPANION_DIR / f"{name}.glb"
        if not path.is_file():
            report["companions"].append({"file": path.name, "error": "accepted GLB missing"})
            continue
        try:
            result = analyse_glb(path, source_counter)
        except Exception as exc:
            result = {"file": path.name, "error": str(exc)}
        report["companions"].append(result)
    (OUT / "topology-report.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, indent=2))
    errors = [c for c in report["companions"] if "error" in c]
    if errors:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
