"""Detach Wren's baked piercing nodes while preserving all GLB geometry bytes."""
import argparse
import copy
import json
import os
import struct

GLB_MAGIC = b"glTF"
JSON_CHUNK = 0x4E4F534A


def parse_args():
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", required=True)
    parser.add_argument("--output", required=True)
    return parser.parse_args()


def read_glb(path):
    data = open(path, "rb").read()
    if len(data) < 20 or data[:4] != GLB_MAGIC:
        raise RuntimeError(f"Not a GLB file: {path}")
    version, declared_length = struct.unpack_from("<II", data, 4)
    if declared_length != len(data):
        raise RuntimeError("GLB header length does not match file length")
    chunks = []
    offset = 12
    while offset < declared_length:
        chunk_length, chunk_type = struct.unpack_from("<II", data, offset)
        start = offset + 8
        end = start + chunk_length
        if end > declared_length:
            raise RuntimeError("GLB chunk extends beyond file length")
        chunks.append((chunk_type, data[start:end]))
        offset = end
    if offset != declared_length:
        raise RuntimeError("GLB chunk alignment is invalid")
    json_chunks = [chunk for chunk in chunks if chunk[0] == JSON_CHUNK]
    if len(json_chunks) != 1:
        raise RuntimeError("Expected exactly one GLB JSON chunk")
    document = json.loads(json_chunks[0][1].decode("utf-8").rstrip(" \t\r\n\0"))
    return version, chunks, document


def pack_glb(version, chunks):
    payload = bytearray()
    for chunk_type, chunk_data in chunks:
        padding = (-len(chunk_data)) % 4
        if padding:
            chunk_data += (b" " if chunk_type == JSON_CHUNK else b"\0") * padding
        payload.extend(struct.pack("<II", len(chunk_data), chunk_type))
        payload.extend(chunk_data)
    total_length = 12 + len(payload)
    return GLB_MAGIC + struct.pack("<II", version, total_length) + bytes(payload)


def main():
    args = parse_args()
    version, chunks, document = read_glb(args.input)
    original = copy.deepcopy(document)
    nodes = document.get("nodes", [])
    removed = []
    for index, node in enumerate(nodes):
        extras = node.get("extras", {}) if isinstance(node.get("extras", {}), dict) else {}
        name = str(node.get("name", ""))
        if name.startswith("Piercing_") or extras.get("character_detail_type") == "piercing":
            removed.append((index, name or f"node_{index}"))
    if len(removed) < 3:
        raise RuntimeError(
            "Expected Wren's baked left nipple barbell (shaft + two beads); "
            f"found only {len(removed)} piercing nodes"
        )

    removed_indices = {index for index, _ in removed}
    for parent in nodes:
        if "children" in parent:
            parent["children"] = [child for child in parent["children"] if child not in removed_indices]
    for scene in document.get("scenes", []):
        if "nodes" in scene:
            scene["nodes"] = [node for node in scene["nodes"] if node not in removed_indices]
    for index, name in removed:
        nodes[index] = {
            "name": "RemovedPiercing_" + name,
            "extras": {"removed_runtime_accessory": True},
        }

    remaining = [
        node.get("name", "")
        for node in nodes
        if str(node.get("name", "")).startswith("Piercing_")
    ]
    if remaining:
        raise RuntimeError(f"Piercing nodes remain attached: {remaining}")

    # Prove that every body/rig resource and the binary geometry payload are
    # byte-identical. Only node links and the removed accessory node records change.
    for key in ("meshes", "skins", "animations", "accessors", "bufferViews", "buffers"):
        if original.get(key) != document.get(key):
            raise RuntimeError(f"Unexpected GLB body resource mutation: {key}")
    original_bin = [chunk for chunk in chunks if chunk[0] != JSON_CHUNK]
    json_bytes = json.dumps(document, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    json_bytes += b" " * ((-len(json_bytes)) % 4)
    output_chunks = []
    for chunk_type, chunk_data in chunks:
        output_chunks.append((chunk_type, json_bytes if chunk_type == JSON_CHUNK else chunk_data))
    output = pack_glb(version, output_chunks)
    os.makedirs(os.path.dirname(os.path.abspath(args.output)), exist_ok=True)
    with open(args.output, "wb") as handle:
        handle.write(output)

    _, verify_chunks, verify_document = read_glb(args.output)
    verify_bin = [chunk for chunk in verify_chunks if chunk[0] != JSON_CHUNK]
    if original_bin != verify_bin:
        raise RuntimeError("GLB binary geometry chunks changed during piercing removal")
    if any(str(node.get("name", "")).startswith("Piercing_") for node in verify_document.get("nodes", [])):
        raise RuntimeError("Baked piercing nodes remain in the output GLB")
    print(
        "WREN_RUNTIME_PIERCING_STRIP_PASS "
        f"removed_nodes={len(removed)} binary_bytes_preserved={sum(len(chunk) for _, chunk in verify_bin)} "
        f"meshes={len(document.get('meshes', []))} nodes={len(document.get('nodes', []))}"
    )


if __name__ == "__main__":
    main()
