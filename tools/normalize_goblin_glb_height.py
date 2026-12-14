#!/usr/bin/env python3
"""Normalise a generated Ara GLB to a measured standing height in metres.

The wrapper transform scales the complete rig and all skinned meshes together,
then offsets the lowest mesh point back to ground level. It does not alter
individual body proportions or animation data.
"""
from __future__ import annotations

import argparse
import json
import math
import struct
from pathlib import Path
from typing import Any

GLB_MAGIC = 0x46546C67
JSON_CHUNK = 0x4E4F534A


def mat_mul(a: list[float], b: list[float]) -> list[float]:
    out = [0.0] * 16
    for col in range(4):
        for row in range(4):
            out[col * 4 + row] = sum(a[k * 4 + row] * b[col * 4 + k] for k in range(4))
    return out


def node_matrix(node: dict[str, Any]) -> list[float]:
    if "matrix" in node:
        return [float(v) for v in node["matrix"]]
    sx, sy, sz = node.get("scale", [1, 1, 1])
    x, y, z, w = node.get("rotation", [0, 0, 0, 1])
    tx, ty, tz = node.get("translation", [0, 0, 0])
    return [
        (1 - 2*y*y - 2*z*z) * sx, (2*x*y + 2*w*z) * sx, (2*x*z - 2*w*y) * sx, 0,
        (2*x*y - 2*w*z) * sy, (1 - 2*x*x - 2*z*z) * sy, (2*y*z + 2*w*x) * sy, 0,
        (2*x*z + 2*w*y) * sz, (2*y*z - 2*w*x) * sz, (1 - 2*x*x - 2*y*y) * sz, 0,
        tx, ty, tz, 1,
    ]


def transform_point(m: list[float], p: tuple[float, float, float]) -> tuple[float, float, float]:
    x, y, z = p
    return (
        m[0]*x + m[4]*y + m[8]*z + m[12],
        m[1]*x + m[5]*y + m[9]*z + m[13],
        m[2]*x + m[6]*y + m[10]*z + m[14],
    )


def read_glb(path: Path) -> tuple[dict[str, Any], list[tuple[int, bytes]]]:
    data = path.read_bytes()
    if len(data) < 20:
        raise ValueError("GLB is too short")
    magic, version, total = struct.unpack_from("<III", data, 0)
    if magic != GLB_MAGIC or version != 2 or total != len(data):
        raise ValueError("Invalid GLB 2.0 header")
    chunks: list[tuple[int, bytes]] = []
    offset = 12
    document = None
    while offset < len(data):
        length, kind = struct.unpack_from("<II", data, offset)
        offset += 8
        payload = data[offset:offset+length]
        if len(payload) != length:
            raise ValueError("Truncated GLB chunk")
        offset += length
        chunks.append((kind, payload))
        if kind == JSON_CHUNK:
            document = json.loads(payload.decode("utf-8").rstrip(" \0"))
    if document is None:
        raise ValueError("GLB has no JSON chunk")
    return document, chunks


def model_bounds(document: dict[str, Any]) -> tuple[float, float]:
    nodes = document.get("nodes", [])
    meshes = document.get("meshes", [])
    accessors = document.get("accessors", [])
    scenes = document.get("scenes", [])
    if not scenes:
        raise ValueError("GLB has no scene")
    scene_index = int(document.get("scene", 0))
    roots = scenes[scene_index].get("nodes", [])
    ys: list[float] = []
    visited: set[int] = set()

    def visit(index: int, parent: list[float]) -> None:
        if index in visited:
            raise ValueError("GLB node graph contains a cycle or shared node")
        visited.add(index)
        node = nodes[index]
        world = mat_mul(parent, node_matrix(node))
        if "mesh" in node:
            mesh = meshes[int(node["mesh"])]
            for primitive in mesh.get("primitives", []):
                accessor_index = primitive.get("attributes", {}).get("POSITION")
                if accessor_index is None:
                    continue
                accessor = accessors[int(accessor_index)]
                if "min" not in accessor or "max" not in accessor:
                    raise ValueError("POSITION accessor is missing min/max bounds")
                lo, hi = accessor["min"], accessor["max"]
                for x in (lo[0], hi[0]):
                    for y in (lo[1], hi[1]):
                        for z in (lo[2], hi[2]):
                            ys.append(transform_point(world, (x, y, z))[1])
        for child in node.get("children", []):
            visit(int(child), world)

    identity = [1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1]
    for root in roots:
        visit(int(root), identity)
    if not ys:
        raise ValueError("GLB has no measurable mesh positions")
    return min(ys), max(ys)


def write_glb(path: Path, document: dict[str, Any], chunks: list[tuple[int, bytes]]) -> None:
    json_bytes = json.dumps(document, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    json_bytes += b" " * ((-len(json_bytes)) % 4)
    output = bytearray()
    output.extend(struct.pack("<III", GLB_MAGIC, 2, 0))
    for kind, payload in chunks:
        if kind == JSON_CHUNK:
            payload = json_bytes
        output.extend(struct.pack("<II", len(payload), kind))
        output.extend(payload)
    struct.pack_into("<I", output, 8, len(output))
    path.write_bytes(output)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("glb", type=Path)
    parser.add_argument("--target-height", type=float, default=1.05)
    args = parser.parse_args()
    if not math.isfinite(args.target_height) or args.target_height < 1.0:
        raise SystemExit("--target-height must be at least 1.0 metre")
    document, chunks = read_glb(args.glb)
    bottom, top = model_bounds(document)
    current_height = top - bottom
    if current_height <= 0:
        raise SystemExit(f"Invalid measured GLB height: {current_height}")
    factor = args.target_height / current_height
    scenes = document["scenes"]
    scene_index = int(document.get("scene", 0))
    roots = list(scenes[scene_index].get("nodes", []))
    if not roots:
        raise SystemExit("Active GLB scene has no root nodes")
    wrapper_index = len(document.setdefault("nodes", []))
    document["nodes"].append({
        "name": "SilverhartGoblinWorldScale",
        "translation": [0.0, -bottom * factor, 0.0],
        "scale": [factor, factor, factor],
        "children": roots,
        "extras": {
            "silverhart_measured_source_height_m": current_height,
            "silverhart_target_height_m": args.target_height,
        },
    })
    scenes[scene_index]["nodes"] = [wrapper_index]
    write_glb(args.glb, document, chunks)
    final_bottom, final_top = model_bounds(document)
    final_height = final_top - final_bottom
    if abs(final_height - args.target_height) > 0.005 or abs(final_bottom) > 0.005:
        raise SystemExit(
            f"Height normalisation failed: height={final_height:.4f}m, floor={final_bottom:.4f}m"
        )
    print(json.dumps({
        "source_height_m": round(current_height, 4),
        "target_height_m": args.target_height,
        "final_height_m": round(final_height, 4),
        "floor_y_m": round(final_bottom, 4),
        "scale_factor": round(factor, 6),
    }, sort_keys=True))


if __name__ == "__main__":
    main()
