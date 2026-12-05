#!/usr/bin/env python3
"""Compare companion GLB body UV-triangle topology with Ara's MakeHuman base mesh.

This is an investigation only: it does not edit assets or decide nipple locations.
A high UV-triangle match means a reference triangle can potentially be transferred
from the Ara/MakeHuman base mesh to the exported body without a bounding-box guess.
"""
from __future__ import annotations

import collections
import hashlib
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
# Pixel centres measured from each accepted GLB's own embedded Skin texture.
# These are UV landmarks, not 3D-space search windows.
TEXTURE_NIPPLE_CENTRES = {
    "wren": {"image_left": (665, 613), "image_right": (895, 613)},
    "dagna": {"image_left": (666, 616), "image_right": (893, 616)},
    "reyna": {"image_left": (666, 616), "image_right": (890, 616)},
    "mirabel": {"image_left": (666, 616), "image_right": (893, 616)},
    "aldric": {"image_left": (663, 621), "image_right": (895, 618)},
}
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


def uv_barycentric(p, a, b, c, epsilon=1e-5):
    v0 = (b[0] - a[0], b[1] - a[1])
    v1 = (c[0] - a[0], c[1] - a[1])
    v2 = (p[0] - a[0], p[1] - a[1])
    den = v0[0] * v1[1] - v1[0] * v0[1]
    if abs(den) < 1e-12:
        return None
    v = (v2[0] * v1[1] - v1[0] * v2[1]) / den
    w = (v0[0] * v2[1] - v2[0] * v0[1]) / den
    u = 1.0 - v - w
    if min(u, v, w) >= -epsilon and max(u, v, w) <= 1.0 + epsilon:
        return (u, v, w)
    return None


def build_uv_grid(uvs, triangles, flip_v=False, cells=256):
    indexed = []
    grid = collections.defaultdict(list)
    for tri in triangles:
        coords = [uv_key(uvs[i], flip_v) for i in tri]
        index = len(indexed)
        indexed.append(coords)
        lo_u = math.floor(min(p[0] for p in coords) * cells)
        hi_u = math.floor(max(p[0] for p in coords) * cells)
        lo_v = math.floor(min(p[1] for p in coords) * cells)
        hi_v = math.floor(max(p[1] for p in coords) * cells)
        if (hi_u - lo_u + 1) * (hi_v - lo_v + 1) > cells * 8:
            continue
        for x in range(lo_u, hi_u + 1):
            for y in range(lo_v, hi_v + 1):
                grid[(x, y)].append(index)
    return indexed, grid


def map_uv_points_to_base(glb_uvs, source_uvs, source_faces, flip_v=False):
    # Keep the source UV atlas fixed; test flipping only the exported GLB UVs.
    source_tris, grid = build_uv_grid(source_uvs, source_faces, False)
    covered = 0
    ambiguous = 0
    flags = []
    for raw in glb_uvs:
        p = uv_key(raw, flip_v)
        cell = (math.floor(p[0] * 256), math.floor(p[1] * 256))
        matches = []
        for tri_index in grid.get(cell, []):
            tri = source_tris[tri_index]
            bary = uv_barycentric(p, tri[0], tri[1], tri[2])
            if bary is not None:
                matches.append((tri_index, bary))
        flags.append(bool(matches))
        if matches:
            covered += 1
            if len(matches) > 1:
                ambiguous += 1
    return {
        "covered_vertices": covered,
        "glb_uv_vertices": len(glb_uvs),
        "coverage": round(covered / len(glb_uvs), 6) if glb_uvs else 0.0,
        "ambiguous_vertices": ambiguous,
        "ambiguity_rate": round(ambiguous / covered, 6) if covered else 0.0,
        "mapped_flags": flags,
    }


def project_uv_anchor(uvs, positions, triangles, anchor, flip_v=False, joint_values=None, weight_values=None, bone_names=None):
    # The body UVs are the coordinate system used by the embedded image.
    # Flip only the image-derived anchor when testing the alternate convention.
    indexed, grid = build_uv_grid(uvs, triangles, False)
    p = uv_key(anchor, flip_v)
    cell = (math.floor(p[0] * 256), math.floor(p[1] * 256))
    hits = []
    for tri_index in grid.get(cell, []):
        tri_uv = indexed[tri_index]
        bary = uv_barycentric(p, tri_uv[0], tri_uv[1], tri_uv[2])
        if bary is None:
            continue
        tri = triangles[tri_index]
        a, b, c = (positions[i] for i in tri)
        pos = tuple(bary[0] * a[k] + bary[1] * b[k] + bary[2] * c[k] for k in range(3))
        ab = tuple(b[k] - a[k] for k in range(3))
        ac = tuple(c[k] - a[k] for k in range(3))
        normal = (
            ab[1] * ac[2] - ab[2] * ac[1],
            ab[2] * ac[0] - ab[0] * ac[2],
            ab[0] * ac[1] - ab[1] * ac[0],
        )
        length = math.sqrt(sum(v * v for v in normal)) or 1.0
        normal = tuple(v / length for v in normal)
        hit = {"triangle_index": tri_index, "barycentric": [round(v, 6) for v in bary],
               "position": [round(v, 6) for v in pos], "normal": [round(v, 6) for v in normal]}
        if joint_values is not None and weight_values is not None and bone_names:
            combined = collections.defaultdict(float)
            for corner, vertex_index in enumerate(tri):
                for slot, bone_index in enumerate(joint_values[vertex_index]):
                    combined[int(bone_index)] += bary[corner] * float(weight_values[vertex_index][slot])
            hit["dominant_bones"] = [
                {"bone": bone_names[index] if index < len(bone_names) else str(index), "weight": round(value, 6)}
                for index, value in sorted(combined.items(), key=lambda item: item[1], reverse=True)[:4]
            ]
        hits.append(hit)
    return hits


def image_dimensions(data, mime):
    if mime == "image/png" and data[:8] == b"\x89PNG\r\n\x1a\n":
        return struct.unpack(">II", data[16:24])
    if mime in ("image/jpeg", "image/jpg"):
        i = 2
        while i + 9 < len(data):
            if data[i] != 0xFF:
                i += 1
                continue
            marker = data[i + 1]
            i += 2
            if marker in (0xD8, 0xD9) or 0xD0 <= marker <= 0xD7:
                continue
            length = struct.unpack_from(">H", data, i)[0]
            if marker in (0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF):
                height, width = struct.unpack_from(">HH", data, i + 3)
                return width, height
            i += length
    return None


def analyse_glb(path: Path, source_uvs, source_faces, source_counter):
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

    materials = doc.get("materials", [])
    body_uvs = []
    body_positions = []
    body_joint_values = []
    body_weight_values = []
    body_triangles = []
    body_primitive_materials = []
    body_material_indices = []
    exact = collections.Counter()
    for prim in doc["meshes"][chosen["mesh_index"]].get("primitives", []):
        attrs = prim.get("attributes", {})
        if "POSITION" not in attrs or "TEXCOORD_0" not in attrs or prim.get("mode", 4) != 4:
            continue
        material_index = prim.get("material")
        material_name = materials[material_index].get("name", "") if material_index is not None and material_index < len(materials) else ""
        lower_material = material_name.lower()
        if not ("skin_anatomy" in lower_material or lower_material == "skin"):
            continue
        uvs = accessor_values(doc, binary, attrs["TEXCOORD_0"])
        positions = accessor_values(doc, binary, attrs["POSITION"])
        if len(positions) != len(uvs):
            raise ValueError(f"{path.name}: POSITION/TEXCOORD_0 vertex count mismatch")
        body_positions.extend(positions)
        if "JOINTS_0" in attrs and "WEIGHTS_0" in attrs:
            body_joint_values.extend(accessor_values(doc, binary, attrs["JOINTS_0"]))
            body_weight_values.extend(accessor_values(doc, binary, attrs["WEIGHTS_0"]))
        else:
            body_joint_values.extend([(0, 0, 0, 0)] * len(uvs))
            body_weight_values.extend([(1.0, 0.0, 0.0, 0.0)] * len(uvs))
        if "indices" in prim:
            indices = [int(v[0]) for v in accessor_values(doc, binary, prim["indices"])]
        else:
            indices = list(range(len(uvs)))
        offset = len(body_uvs)
        body_uvs.extend(uvs)
        tris = [tuple(indices[i:i + 3]) for i in range(0, len(indices) - 2, 3)]
        body_triangles.extend(tuple(offset + v for v in tri) for tri in tris)
        body_primitive_materials.append({"material": material_name, "triangles": len(tris), "uv_vertices": len(uvs)})
        if material_index is not None:
            body_material_indices.append(material_index)
        exact.update(triangle_counter(uvs, tris))

    if not body_uvs:
        raise ValueError(f"{path.name}: no Skin_Anatomy/Skin body primitive found in {chosen['name']}")

    skin_texture_info = {"status": "not_embedded"}
    if body_material_indices:
        skin_material = materials[body_material_indices[0]]
        pbr = skin_material.get("pbrMetallicRoughness", {})
        texture_index = pbr.get("baseColorTexture", {}).get("index")
        textures = doc.get("textures", [])
        images = doc.get("images", [])
        if texture_index is not None and texture_index < len(textures):
            image_index = textures[texture_index].get("source")
            if image_index is not None and image_index < len(images):
                image_entry = images[image_index]
                if "bufferView" in image_entry:
                    view = doc["bufferViews"][image_entry["bufferView"]]
                    image_bytes = binary[view.get("byteOffset", 0):view.get("byteOffset", 0) + view["byteLength"]]
                    mime = image_entry.get("mimeType", "image/png")
                    extension = "jpg" if "jpeg" in mime or "jpg" in mime else "png"
                    digest = hashlib.sha256(image_bytes).hexdigest()[:12]
                    texture_path = OUT / f"skin_texture_{path.stem}_{digest}.{extension}"
                    texture_path.write_bytes(image_bytes)
                    dimensions = image_dimensions(image_bytes, mime)
                    skin_texture_info = {
                        "status": "extracted",
                        "material": skin_material.get("name", ""),
                        "mime_type": mime,
                        "dimensions": list(dimensions) if dimensions else None,
                        "bytes": len(image_bytes),
                        "sha256": hashlib.sha256(image_bytes).hexdigest(),
                        "artifact_file": texture_path.name,
                    }
                else:
                    skin_texture_info = {
                        "status": "external_uri",
                        "material": skin_material.get("name", ""),
                        "uri": image_entry.get("uri", ""),
                    }

    comparisons = {}
    for flip in (False, True):
        mapped = map_uv_points_to_base(body_uvs, source_uvs, source_faces, flip)
        comparisons["v_flipped" if flip else "direct"] = mapped
    best_name = max(comparisons, key=lambda k: comparisons[k]["coverage"])
    best = comparisons[best_name]
    y_values = [float(p[1]) for p in body_positions]
    min_y, max_y = min(y_values), max(y_values)
    height_bands = {}
    flags = best["mapped_flags"]
    for band_index in range(10):
        lower, upper = band_index / 10.0, (band_index + 1) / 10.0
        selected = [
            flags[i] for i, y in enumerate(y_values)
            if (y - min_y) / max(max_y - min_y, 1e-9) >= lower
            and ((y - min_y) / max(max_y - min_y, 1e-9) < upper or band_index == 9)
        ]
        height_bands[f"{lower:.1f}-{upper:.1f}"] = {
            "vertices": len(selected),
            "coverage": round(sum(selected) / len(selected), 6) if selected else 0.0,
        }
    best = {key: value for key, value in best.items() if key != "mapped_flags"}
    comparison_summary = {
        name: {key: value for key, value in mapped.items() if key != "mapped_flags"}
        for name, mapped in comparisons.items()
    }
    exact_matches = sum((exact & source_counter).values())

    # Project texture landmarks onto the actual exported body triangles. Try
    # both UV vertical conventions and let the resulting 3D chest position
    # distinguish them; no world-space breast rectangle is involved.
    texture_anchors = {}
    dimensions = skin_texture_info.get("dimensions")
    skin_index = None
    for node in doc.get("nodes", []):
        if node.get("mesh") == chosen["mesh_index"] and "skin" in node:
            skin_index = node["skin"]
            break
    skins = doc.get("skins", [])
    if skin_index is None and skins:
        skin_index = 0
    bone_names = []
    if skin_index is not None and skin_index < len(skins):
        nodes = doc.get("nodes", [])
        bone_names = [nodes[index].get("name", str(index)) for index in skins[skin_index].get("joints", [])]
    if dimensions:
        width, height = dimensions
        for label, (px, py) in TEXTURE_NIPPLE_CENTRES.get(path.stem, {}).items():
            uv_anchor = (px / width, py / height)
            texture_anchors[label] = {
                "pixel": [px, py],
                "uv": [round(uv_anchor[0], 7), round(uv_anchor[1], 7)],
                "direct": project_uv_anchor(body_uvs, body_positions, body_triangles, uv_anchor, False, body_joint_values, body_weight_values, bone_names),
                "v_flipped": project_uv_anchor(body_uvs, body_positions, body_triangles, uv_anchor, True, body_joint_values, body_weight_values, bone_names),
            }
    profile_path = path.with_name(path.stem + "_runtime_piercing.json")
    profile = json.loads(profile_path.read_text()) if profile_path.exists() else {}
    expected_texture_hash = profile.get("skin_texture_sha256", "")
    actual_texture_hash = skin_texture_info.get("sha256", "")
    profile_texture_hash_match = bool(expected_texture_hash and actual_texture_hash == expected_texture_hash)
    profile_anchor_matches = {}
    for label, (px, py) in TEXTURE_NIPPLE_CENTRES.get(path.stem, {}).items():
        profile_key = "nipple_right" if label == "image_left" else "nipple_left"
        configured = profile.get("piercing_uv_anchors", {}).get(profile_key)
        if configured is None:
            continue
        actual_uv = [px / dimensions[0], py / dimensions[1]] if dimensions else []
        profile_anchor_matches[profile_key] = bool(
            dimensions and len(actual_uv) >= 2 and len(configured) >= 2
            and abs(float(configured[0]) - actual_uv[0]) < 0.000001
            and abs(float(configured[1]) - actual_uv[1]) < 0.000001
        )
    if not profile_texture_hash_match:
        raise ValueError(f"{path.name}: runtime piercing profile skin texture hash does not match the accepted GLB")
    if not all(profile_anchor_matches.values()):
        raise ValueError(f"{path.name}: runtime piercing profile UV anchors do not match the reviewed texture landmarks")

    return {
        "file": path.name,
        "generator": doc.get("asset", {}).get("generator"),
        "skin_base_colour_texture": skin_texture_info,
        "skin_bone_names": bone_names,
        "texture_nipple_landmark_projection": texture_anchors,
        "profile_texture_hash_match": profile_texture_hash_match,
        "profile_anchor_matches": profile_anchor_matches,
        "selected_mesh": {
            "name": chosen["name"],
            "triangle_count_all_materials": chosen["triangles"],
            "body_primitives": body_primitive_materials,
            "body_uv_vertex_count": len(body_uvs),
            "body_triangle_count": len(body_triangles),
        },
        "exact_uv_triangle_match": {
            "matched": exact_matches,
            "body_triangles": len(body_triangles),
            "precision": round(exact_matches / len(body_triangles), 6) if body_triangles else 0.0,
        },
        "uv_point_coverage_by_base_triangles": comparison_summary,
        "uv_coverage_by_normalized_body_height": height_bands,
        "body_height_bounds_m": [min_y, max_y],
        "best_orientation": best_name,
        "uv_correspondence_candidate": best["coverage"] >= 0.98 and best["ambiguity_rate"] <= 0.02,
        "note": (
            "Most exported body UV vertices map uniquely into the original MakeHuman body UV triangles. "
            "This supports transferring landmarks in UV space, but does not by itself prove the GLB's "
            "morphed 3D positions match the source mesh."
            if best["coverage"] >= 0.98 and best["ambiguity_rate"] <= 0.02 else
            "UV mapping is incomplete or ambiguous; do not assume a reliable source-to-export landmark transfer."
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
            result = analyse_glb(path, source_uvs, source_faces, source_counter)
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
