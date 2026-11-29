#!/usr/bin/env python3
"""Export Ara bikini top/bottom as standalone, skinned runtime GLBs for Wren.

The OBJ is fitted in accepted Wren's bind-pose coordinates. Vertex-group
weights are transferred from Wren's skin by nearest-face interpolation, and
the exact accepted armature is included in each export. Wren's source GLB is
read-only.
"""
import argparse
import hashlib
import json
import os
import sys
from pathlib import Path
import bpy
from mathutils import Matrix


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def clear_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)


def read_mtl(path):
    result, current = {}, None
    for raw in Path(path).read_text(encoding="utf-8").splitlines():
        fields = raw.strip().split()
        if not fields or fields[0].startswith("#"):
            continue
        key, values = fields[0], fields[1:]
        if key == "newmtl":
            current = {"name": " ".join(values), "colour": (1, 1, 1), "roughness": 0.4, "metallic": 0.5, "opacity": 1.0}
            result[current["name"]] = current
        elif current is not None and key == "Kd":
            current["colour"] = tuple(map(float, values[:3]))
        elif current is not None and key == "Pr":
            current["roughness"] = float(values[0])
        elif current is not None and key == "Pm":
            current["metallic"] = float(values[0])
        elif current is not None and key == "d":
            current["opacity"] = float(values[0])
        elif current is not None and key == "map_Kd":
            current["texture"] = " ".join(values)
    return result


def make_material(spec, folder):
    # The top and bottom are exported sequentially in one Blender scene.
    # Reuse the already-created material datablocks so Blender does not
    # suffix duplicate names (e.g. Bikini_bottom_3.001), which would break
    # the OBJ material-name lookup on the second garment.
    existing = bpy.data.materials.get(spec["name"])
    if existing is not None:
        return existing
    mat = bpy.data.materials.new(spec["name"])
    mat.diffuse_color = (*spec["colour"], spec["opacity"])
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*spec["colour"], spec["opacity"])
    bsdf.inputs["Roughness"].default_value = spec["roughness"]
    bsdf.inputs["Metallic"].default_value = spec["metallic"]
    if spec.get("texture"):
        path = os.path.join(folder, spec["texture"])
        if os.path.isfile(path):
            image = bpy.data.images.load(path, check_existing=True)
            tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
            tex.image = image
            mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        else:
            # The fit artifact intentionally carries the OBJ/MTL but not Ara's
            # generated texture PNGs. Recover the selected jersey colour from
            # the deterministic texture basename (e.g. jersey_#09090B_#17171C)
            # instead of failing or silently exporting white fabric.
            import re
            colours = re.findall(r"#[0-9A-Fa-f]{6}", os.path.basename(spec["texture"]))
            if not colours:
                raise FileNotFoundError(path)
            rgb = tuple(int(colours[0][i:i + 2], 16) / 255.0 for i in (1, 3, 5))
            mat.diffuse_color = (*rgb, spec["opacity"])
            bsdf.inputs["Base Color"].default_value = (*rgb, spec["opacity"])
    if spec["opacity"] < 1:
        mat.surface_render_method = "DITHERED"
        bsdf.inputs["Alpha"].default_value = spec["opacity"]
    return mat


def parse_obj(path):
    verts, uvs, groups = [], [], {}
    current_obj, current_mat = "", None
    for raw in Path(path).read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        f = line.split()
        if f[0] == "v":
            x, y, z = map(float, f[1:4])
            verts.append((x, -z, y))
        elif f[0] == "vt":
            uvs.append(tuple(map(float, f[1:3])))
        elif f[0] == "o":
            current_obj = " ".join(f[1:])
            groups.setdefault(current_obj, [])
        elif f[0] == "usemtl":
            current_mat = " ".join(f[1:])
        elif f[0] == "f":
            if not current_obj:
                raise RuntimeError("OBJ face occurs before an object declaration")
            face = []
            for token in f[1:]:
                bits = token.split("/")
                face.append((int(bits[0]) - 1, int(bits[1]) - 1 if len(bits) > 1 and bits[1] else -1))
            groups[current_obj].append((face, current_mat))
    return verts, uvs, groups


def build_part(name, faces, verts, uvs, materials, folder):
    used = sorted({v for face, _ in faces for v, _ in face})
    remap = {old: new for new, old in enumerate(used)}
    mesh = bpy.data.meshes.new(name + "_Mesh")
    mesh.from_pydata([verts[i] for i in used], [], [[remap[v] for v, _ in face] for face, _ in faces])
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    for mat_name, spec in materials.items():
        mesh.materials.append(make_material(spec, folder))
    mat_index = {m.name: i for i, m in enumerate(mesh.materials)}
    uv = mesh.uv_layers.new(name="AraUV")
    for poly, (face, mat_name) in zip(mesh.polygons, faces):
        if mat_name not in mat_index:
            raise RuntimeError("Missing material " + str(mat_name))
        poly.material_index = mat_index[mat_name]
        for loop_index, (_, uv_index) in zip(poly.loop_indices, face):
            if uv_index >= 0:
                uv.data[loop_index].uv = uvs[uv_index]
        poly.use_smooth = True
    return obj


def transfer_weights(source, target):
    """Interpolate accepted Wren skin weights from the nearest source triangle."""
    from mathutils.bvhtree import BVHTree

    source.data.calc_loop_triangles()
    source_to_world = source.matrix_world
    target_to_world = target.matrix_world
    source_vertices = [source_to_world @ vertex.co for vertex in source.data.vertices]
    triangles = [tuple(tri.vertices) for tri in source.data.loop_triangles]
    if not triangles:
        raise RuntimeError("Accepted Wren skin has no triangles for weight transfer")
    tree = BVHTree.FromPolygons(source_vertices, triangles, all_triangles=True)

    source_groups = list(source.vertex_groups)
    source_group_by_index = {group.index: group for group in source_groups}
    vertex_weights = []
    for source_vertex in source.data.vertices:
        vertex_weights.append({membership.group: membership.weight for membership in source_vertex.groups})
    target_groups = {
        group.name: target.vertex_groups.get(group.name) or target.vertex_groups.new(name=group.name)
        for group in source_groups
    }

    def barycentric(point, a, b, c):
        v0, v1, v2 = b - a, c - a, point - a
        d00, d01, d11 = v0.dot(v0), v0.dot(v1), v1.dot(v1)
        d20, d21 = v2.dot(v0), v2.dot(v1)
        denom = d00 * d11 - d01 * d01
        if abs(denom) < 1e-12:
            return (1.0, 0.0, 0.0)
        v = (d11 * d20 - d01 * d21) / denom
        w = (d00 * d21 - d01 * d20) / denom
        u = 1.0 - v - w
        return (u, v, w)

    max_distance = 0.10
    max_seen = 0.0
    for vertex_index, vertex in enumerate(target.data.vertices):
        world_position = target_to_world @ vertex.co
        nearest = tree.find_nearest(world_position)
        if nearest is None or nearest[2] < 0 or nearest[3] is None:
            raise RuntimeError("Could not find Wren skin triangle for garment vertex %d" % vertex_index)
        nearest_point, _normal, triangle_index, distance = nearest
        max_seen = max(max_seen, distance)
        if distance > max_distance:
            raise RuntimeError(
                "Garment vertex %d is %.4fm from Wren skin (limit %.4fm)"
                % (vertex_index, distance, max_distance)
            )
        triangle = triangles[triangle_index]
        a, b, c = (source_vertices[index] for index in triangle)
        bary = barycentric(nearest_point, a, b, c)
        for group_index, source_group in source_group_by_index.items():
            value = sum(
                vertex_weights[source_vertex_index].get(group_index, 0.0) * factor
                for source_vertex_index, factor in zip(triangle, bary)
            )
            if value > 1e-6:
                target_groups[source_group.name].add([vertex_index], value, "REPLACE")

    target["wren_weight_transfer_max_distance_m"] = max_seen


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--accepted-wren-glb", required=True)
    p.add_argument("--garment-obj", required=True)
    p.add_argument("--generation-report", required=True)
    p.add_argument("--output-dir", required=True)
    p.add_argument("--report", required=True)
    opt = p.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    body_path, obj_path = map(os.path.abspath, (opt.accepted_wren_glb, opt.garment_obj))
    generation = json.loads(Path(opt.generation_report).read_text(encoding="utf-8"))
    if generation.get("bodySource") != "accepted Wren GLB geometry":
        raise RuntimeError("Garment was not fitted against accepted Wren")
    if generation.get("bodySurfaceSha256") != sha256(body_path):
        raise RuntimeError("Fit report does not match the exact accepted Wren GLB")
    clear_scene()
    bpy.ops.import_scene.gltf(filepath=body_path)
    armatures = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
    skins = [o for o in bpy.context.scene.objects if o.type == "MESH" and any(m.type == "ARMATURE" for m in o.modifiers)]
    if len(armatures) != 1 or not skins:
        raise RuntimeError("Expected one accepted Wren armature and at least one armature-skinned body mesh")
    armature = armatures[0]
    source = max(skins, key=lambda o: len(o.data.vertices))
    if not source.vertex_groups:
        raise RuntimeError("Accepted Wren skin has no vertex groups to transfer")
    verts, uvs, groups = parse_obj(obj_path)
    materials = read_mtl(os.path.splitext(obj_path)[0] + ".mtl")
    required = {"bikini_top", "bikini_bottom"}
    by_kind = {kind: [] for kind in required}
    for object_name, faces in groups.items():
        kind = "bikini_top" if "bikini_top" in object_name else ("bikini_bottom" if "bikini_bottom" in object_name else "")
        if kind:
            by_kind[kind].extend(faces)
    if any(not by_kind[k] for k in required):
        raise RuntimeError("OBJ must contain separate bikini_top and bikini_bottom objects")
    os.makedirs(opt.output_dir, exist_ok=True)
    outputs = {}
    for kind in ("bikini_top", "bikini_bottom"):
        garment = build_part(kind, by_kind[kind], verts, uvs, materials, os.path.dirname(obj_path))
        transfer_weights(source, garment)
        arm_mod = garment.modifiers.new("Wren_Armature", "ARMATURE")
        arm_mod.object = armature
        arm_mod.use_vertex_groups = True
        # Validate transferred weights before export.
        weighted = sum(1 for v in garment.data.vertices if any(g.weight > 0 for g in v.groups))
        if weighted != len(garment.data.vertices):
            raise RuntimeError("%s: only %d/%d vertices received skin weights" % (kind, weighted, len(garment.data.vertices)))
        out = os.path.join(opt.output_dir, "female_" + kind + ".glb")
        bpy.ops.object.select_all(action="DESELECT")
        armature.select_set(True)
        garment.select_set(True)
        bpy.context.view_layer.objects.active = garment
        bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_animations=False)
        if not os.path.isfile(out) or os.path.getsize(out) < 1000:
            raise RuntimeError("Failed to export " + out)
        outputs[kind] = {"path": out, "bytes": os.path.getsize(out), "vertices": len(garment.data.vertices), "weighted_vertices": weighted}
    report = {
        "accepted_wren_sha256": sha256(body_path),
        "generation_report": os.path.abspath(opt.generation_report),
        "outputs": outputs,
        "standalone_skinned_garments": True,
        "accepted_armature_reused": True,
        "weight_source": source.name,
        "weight_transfer": "nearest polygon barycentric interpolation",
        "body_asset_modified": False,
    }
    Path(opt.report).parent.mkdir(parents=True, exist_ok=True)
    Path(opt.report).write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print("WREN_RUNTIME_GARMENTS_SKINNED_OK", json.dumps(report))


if __name__ == "__main__":
    main()
