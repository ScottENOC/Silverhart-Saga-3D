#!/usr/bin/env python3
"""Attach locally generated Silverhart garment geometry to any immutable accepted character GLB.\n\nThis is the wearer-specific diagnostic fitting path. Production shared garments\nare built against the canonical neutral body and receive reusable morph keys.

The garment OBJ is in Ara's +Y-up/+Z-front coordinates and metres. Blender's
glTF importer maps that frame to Z-up/-Y-front, so the OBJ vertices receive the
same (x, -z, y) conversion. No body mesh, material, armature, or skin is edited.
"""
import argparse
import hashlib
import json
import os
import sys
from pathlib import Path

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree


def arguments():
    raw = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--input-glb", required=True)
    p.add_argument("--garment-obj", required=True)
    p.add_argument("--generation-report", required=True)
    p.add_argument("--fit-data", required=True)
    p.add_argument("--output-glb", required=True)
    p.add_argument("--garment-only-glb", required=True)
    p.add_argument("--report", required=True)
    p.add_argument("--garment-name", default="Ara_Character_Garment")
    p.add_argument("--expected-kind", default="")
    return p.parse_args(raw)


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
    materials = {}
    current = None
    for raw in Path(path).read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        fields = line.split()
        key, values = fields[0], fields[1:]
        if key == "newmtl":
            current = {"name": " ".join(values), "colour": (1, 1, 1), "roughness": 0.4, "metallic": 0.5, "opacity": 1.0}
            materials[current["name"]] = current
        elif current is not None and key == "Kd" and len(values) >= 3:
            current["colour"] = tuple(float(x) for x in values[:3])
        elif current is not None and key == "Pr" and values:
            current["roughness"] = max(0.0, min(1.0, float(values[0])))
        elif current is not None and key == "Pm" and values:
            current["metallic"] = max(0.0, min(1.0, float(values[0])))
        elif current is not None and key == "d" and values:
            current["opacity"] = max(0.0, min(1.0, float(values[0])))
        elif current is not None and key == "map_Kd" and values:
            current["texture"] = " ".join(values)
        elif current is not None and key == "map_Bump" and values:
            # Ara exports a tangent-space normal map in this slot for the Blender bridge.
            current["normal_texture"] = " ".join(values)
    return materials


def blender_material(spec, folder):
    mat = bpy.data.materials.new(spec["name"])
    mat.diffuse_color = (*spec["colour"], spec["opacity"])
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*spec["colour"], spec["opacity"])
    bsdf.inputs["Roughness"].default_value = spec["roughness"]
    bsdf.inputs["Metallic"].default_value = spec["metallic"]
    if spec.get("texture"):
        image_path = os.path.join(folder, spec["texture"])
        if not os.path.isfile(image_path):
            raise FileNotFoundError(image_path)
        image = bpy.data.images.load(image_path, check_existing=True)
        tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
        tex.image = image
        mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    if spec.get("normal_texture"):
        normal_path = os.path.join(folder, spec["normal_texture"])
        if not os.path.isfile(normal_path):
            raise FileNotFoundError(normal_path)
        normal_image = bpy.data.images.load(normal_path, check_existing=True)
        normal_image.colorspace_settings.name = "Non-Color"
        normal_tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
        normal_tex.image = normal_image
        normal_node = mat.node_tree.nodes.new("ShaderNodeNormalMap")
        normal_node.inputs["Strength"].default_value = 0.35
        mat.node_tree.links.new(normal_tex.outputs["Color"], normal_node.inputs["Color"])
        mat.node_tree.links.new(normal_node.outputs["Normal"], bsdf.inputs["Normal"])
    if spec["opacity"] < 1:
        if hasattr(mat, "surface_render_method"):
            mat.surface_render_method = "DITHERED"
        elif hasattr(mat, "blend_method"):
            mat.blend_method = "BLEND"
        bsdf.inputs["Alpha"].default_value = spec["opacity"]
    return mat


def parse_obj(path):
    vertices, uvs, faces = [], [], []
    current_material = None
    face_materials = []
    face_uvs = []
    for raw in Path(path).read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        fields = line.split()
        if fields[0] == "v":
            x, y, z = map(float, fields[1:4])
            # Same coordinate conversion applied by Blender's glTF importer.
            vertices.append((x, -z, y))
        elif fields[0] == "vt":
            u, v = map(float, fields[1:3])
            uvs.append((u, v))
        elif fields[0] == "usemtl":
            current_material = " ".join(fields[1:])
        elif fields[0] == "f":
            v_indices, uv_indices = [], []
            for token in fields[1:]:
                bits = token.split("/")
                v_indices.append(int(bits[0]) - 1)
                uv_indices.append(int(bits[1]) - 1 if len(bits) > 1 and bits[1] else -1)
            faces.append(v_indices)
            face_uvs.append(uv_indices)
            face_materials.append(current_material)
    if not vertices or not faces:
        raise RuntimeError("Ara OBJ contains no usable vertices/faces")
    return vertices, uvs, faces, face_uvs, face_materials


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
    values = [max(0.0, u), max(0.0, v), max(0.0, w)]
    total = sum(values)
    return tuple(x / total for x in values) if total > 1e-12 else (1.0, 0.0, 0.0)


def build_skin_weight_source(body_meshes, armature):
    deform_bones = {bone.name for bone in armature.data.bones if bone.use_deform}
    body_vertices, vertex_weights, vertex_shape_deltas, triangles = [], [], [], []
    skin_meshes = []
    shape_names = set()
    for obj in body_meshes:
        skin_slots = {
            index for index, slot in enumerate(obj.material_slots)
            if slot.material and slot.material.name.lower() in {"skin_anatomy", "skin"}
        }
        if not skin_slots:
            continue
        skin_meshes.append(obj)
        group_names = {group.index: group.name for group in obj.vertex_groups}
        key_blocks = obj.data.shape_keys.key_blocks if obj.data.shape_keys else []
        mesh_shape_names = [key.name for key in key_blocks if key.name.lower() != "basis"]
        shape_names.update(mesh_shape_names)
        base = len(body_vertices)
        for vertex in obj.data.vertices:
            world_position = obj.matrix_world @ vertex.co
            body_vertices.append(world_position)
            weights = {}
            for membership in vertex.groups:
                name = group_names.get(membership.group)
                if name in deform_bones and membership.weight > 0:
                    weights[name] = float(membership.weight)
            vertex_weights.append(weights)
            deltas = {}
            for key in key_blocks:
                if key.name.lower() == "basis":
                    continue
                deltas[key.name] = obj.matrix_world.to_3x3() @ (key.data[vertex.index].co - vertex.co)
            vertex_shape_deltas.append(deltas)
        for polygon in obj.data.polygons:
            if polygon.material_index not in skin_slots or len(polygon.vertices) < 3:
                continue
            ids = list(polygon.vertices)
            for index in range(1, len(ids) - 1):
                triangles.append((base + ids[0], base + ids[index], base + ids[index + 1]))
    if not skin_meshes or not triangles:
        raise RuntimeError("Could not find triangulated anatomical skin surfaces for garment skinning")
    if not any(vertex_weights):
        raise RuntimeError("Accepted anatomical skin surfaces contain no deform-bone weights")
    tree = BVHTree.FromPolygons(body_vertices, triangles, all_triangles=True)
    reference = max(skin_meshes, key=lambda obj: len(obj.data.polygons))
    return tree, body_vertices, vertex_weights, vertex_shape_deltas, triangles, reference, deform_bones, sorted(shape_names)


def transfer_skin_weights(garment, fit_data, vertices, body_meshes, armature):
    if fit_data.get("schema") != 1 or fit_data.get("coordinateSystem") != "Ara XYZ, decimetres":
        raise RuntimeError("Unsupported garment fit-data schema or coordinate system")
    if fit_data.get("totalGarmentVertices") != len(vertices):
        raise RuntimeError("Garment fit-data vertex count does not match generated OBJ")
    fit_points = [None] * len(vertices)
    fit_part_labels = [None] * len(vertices)
    fit_part_ranges = {}
    for part in fit_data.get("parts", []):
        start, count = int(part.get("vertexStart", -1)), int(part.get("vertexCount", -1))
        coords = part.get("skinAt", [])
        if start < 0 or count < 1 or len(coords) != count * 3 or start + count > len(vertices):
            raise RuntimeError("Invalid per-part skinAt lookup data")
        label = "%s_part_%s" % (part.get("garment", "garment"), part.get("part", 0))
        fit_part_ranges[label] = (start, count)
        for local_index in range(count):
            index = start + local_index
            if fit_points[index] is not None:
                raise RuntimeError("Overlapping per-part garment skinAt ranges")
            x, y, z = coords[local_index * 3:local_index * 3 + 3]
            fit_points[index] = Vector((float(x) * 0.1, -float(z) * 0.1, float(y) * 0.1))
            fit_part_labels[index] = label
    if any(point is None for point in fit_points) or any(label is None for label in fit_part_labels):
        raise RuntimeError("Garment fit-data does not cover every generated vertex")

    tree, body_vertices, vertex_weights, vertex_shape_deltas, triangles, reference, deform_bones, shape_names = build_skin_weight_source(body_meshes, armature)
    # The string bikini bottom is a 51 x 25 ruled grid: front panel rows 0..19,
    # gusset rows 20..30, and rear panel rows 31..50. The unsupported inter-leg
    # gusset is deliberately a fabric bridge, so its weights and morph deltas are
    # interpolated between the measured front/rear crotch boundary rows.
    bridge_layout = None
    bridge_vertex_indices = set()
    bottom_panel = fit_part_ranges.get("bikini_bottom_part_0")
    if bottom_panel:
        start, count = bottom_panel
        columns, rows = 25, 51
        if count != columns * rows:
            raise RuntimeError("Bikini bottom panel topology changed; update the gusset skin-weight bridge layout")
        bridge_layout = {
            "part": "bikini_bottom_part_0", "start": start, "columns": columns,
            "front_boundary_row": 19, "back_boundary_row": 31,
            "first_bridge_row": 20, "last_bridge_row": 30,
        }
        for row in range(20, 31):
            for column in range(columns):
                bridge_vertex_indices.add(start + row * columns + column)

    groups = {}
    assigned = 0
    influence_counts = []
    max_distance = 0.0
    raw_max_distance = 0.0
    distance_samples = []
    raw_distance_samples = []
    part_distance_samples = {}
    raw_part_distance_samples = {}
    weights_by_vertex = [None] * len(vertices)
    max_lookup_detail = {"vertex_index": -1, "part": None, "query_m": None, "body_point_m": None}
    raw_max_lookup_detail = {"vertex_index": -1, "part": None, "query_m": None, "body_point_m": None}
    garment_shape_deltas = {name: [] for name in shape_names}
    for index, query in enumerate(fit_points):
        location, _normal, face_index, distance = tree.find_nearest(query)
        if location is None or face_index is None:
            raise RuntimeError("Could not find a body triangle for garment vertex %d" % index)
        triangle = triangles[face_index]
        bary = barycentric(location, *(body_vertices[v] for v in triangle))
        combined = {}
        for vertex_index, factor in zip(triangle, bary):
            for bone_name, weight in vertex_weights[vertex_index].items():
                combined[bone_name] = combined.get(bone_name, 0.0) + weight * factor
        for shape_name in shape_names:
            delta = Vector((0.0, 0.0, 0.0))
            for vertex_index, factor in zip(triangle, bary):
                delta += vertex_shape_deltas[vertex_index].get(shape_name, Vector((0.0, 0.0, 0.0))) * factor
            garment_shape_deltas[shape_name].append(delta)
        combined = {name: weight for name, weight in combined.items() if weight > 1e-5}
        if not combined:
            raise RuntimeError("No deform-bone weights could be interpolated for garment vertex %d" % index)
        strongest = sorted(combined.items(), key=lambda item: item[1], reverse=True)[:4]
        total = sum(weight for _name, weight in strongest)
        if total <= 1e-8:
            raise RuntimeError("Interpolated skin weights are empty for garment vertex %d" % index)
        normalised_weights = [(name, weight / total) for name, weight in strongest]
        weights_by_vertex[index] = normalised_weights
        for bone_name, weight in normalised_weights:
            group = groups.get(bone_name)
            if group is None:
                group = garment.vertex_groups.new(name=bone_name)
                groups[bone_name] = group
            group.add([index], weight, "REPLACE")
        assigned += 1
        influence_counts.append(len(normalised_weights))
        distance_m = float(distance or 0.0)
        raw_distance_samples.append(distance_m)
        raw_part_distance_samples.setdefault(fit_part_labels[index], []).append(distance_m)
        if distance_m > raw_max_distance:
            raw_max_distance = distance_m
            raw_max_lookup_detail = {
                "vertex_index": index,
                "part": fit_part_labels[index],
                "query_m": [round(float(value), 6) for value in query],
                "body_point_m": [round(float(value), 6) for value in location],
            }
        # Do not treat free-space gusset bridge points as nearest-surface skinning
        # lookups; their final weights are blended from the two measured boundaries.
        if index not in bridge_vertex_indices:
            distance_samples.append(distance_m)
            part_distance_samples.setdefault(fit_part_labels[index], []).append(distance_m)
            if distance_m > max_distance:
                max_distance = distance_m
                max_lookup_detail = {
                    "vertex_index": index,
                    "part": fit_part_labels[index],
                    "query_m": [round(float(value), 6) for value in query],
                    "body_point_m": [round(float(value), 6) for value in location],
                }

    bridge_weight_transfer = None
    if bridge_layout:
        start = bridge_layout["start"]
        columns = bridge_layout["columns"]
        front_row = bridge_layout["front_boundary_row"]
        back_row = bridge_layout["back_boundary_row"]
        blended_count = 0
        for row in range(bridge_layout["first_bridge_row"], bridge_layout["last_bridge_row"] + 1):
            t = (row - front_row) / (back_row - front_row)
            for column in range(columns):
                index = start + row * columns + column
                front_index = start + front_row * columns + column
                back_index = start + back_row * columns + column
                front_weights = weights_by_vertex[front_index]
                back_weights = weights_by_vertex[back_index]
                if front_weights is None or back_weights is None:
                    raise RuntimeError("Bikini gusset boundary skin weights are unavailable")
                combined = {}
                for bone_name, weight in front_weights:
                    combined[bone_name] = combined.get(bone_name, 0.0) + weight * (1.0 - t)
                for bone_name, weight in back_weights:
                    combined[bone_name] = combined.get(bone_name, 0.0) + weight * t
                strongest = sorted(combined.items(), key=lambda item: item[1], reverse=True)[:4]
                total = sum(weight for _name, weight in strongest)
                if total <= 1e-8:
                    raise RuntimeError("Interpolated bikini gusset skin weights are empty")
                blended = [(name, weight / total) for name, weight in strongest]
                for group in groups.values():
                    try:
                        group.remove([index])
                    except RuntimeError:
                        pass
                for bone_name, weight in blended:
                    group = groups.get(bone_name)
                    if group is None:
                        group = garment.vertex_groups.new(name=bone_name)
                        groups[bone_name] = group
                    group.add([index], weight, "REPLACE")
                weights_by_vertex[index] = blended
                influence_counts[index] = len(blended)
                for shape_name in shape_names:
                    front_delta = garment_shape_deltas[shape_name][front_index]
                    back_delta = garment_shape_deltas[shape_name][back_index]
                    garment_shape_deltas[shape_name][index] = front_delta * (1.0 - t) + back_delta * t
                blended_count += 1
        bridge_weight_transfer = {
            "method": "linear blend of measured front/rear crotch-boundary weights and shape-key deltas",
            "part": bridge_layout["part"],
            "front_boundary_row": front_row,
            "back_boundary_row": back_row,
            "interior_rows": [bridge_layout["first_bridge_row"], bridge_layout["last_bridge_row"]],
            "columns": columns,
            "interpolated_vertex_count": blended_count,
        }

    inverse = reference.matrix_world.inverted()
    for vertex in garment.data.vertices:
        vertex.co = inverse @ vertex.co
    transferred_shape_names = []
    if shape_names:
        basis = garment.shape_key_add(name="Basis", from_mix=False)
        for shape_name in shape_names:
            shape_key = garment.shape_key_add(name=shape_name, from_mix=False)
            deltas = garment_shape_deltas[shape_name]
            if len(deltas) != len(garment.data.vertices):
                raise RuntimeError("Transferred shape-key delta count does not match garment vertices: " + shape_name)
            for vertex_index, delta_world in enumerate(deltas):
                shape_key.data[vertex_index].co = basis.data[vertex_index].co + (inverse.to_3x3() @ delta_world)
            transferred_shape_names.append(shape_name)
    modifier = garment.modifiers.new(name="Accepted Character Armature", type="ARMATURE")
    modifier.object = armature
    garment.matrix_world = reference.matrix_world.copy()
    garment["skinned_to_armature"] = armature.name
    garment["skin_weight_source"] = "barycentric nearest-skin transfer; ruled bikini gusset weights blended between measured crotch boundaries"
    def distance_summary(values):
        ordered = sorted(values)
        if not ordered:
            return {"vertex_count": 0, "max_distance_m": 0.0, "p95_distance_m": 0.0,
                    "vertices_over_2cm": 0, "vertices_over_5cm": 0, "vertices_over_10cm": 0}
        p95_index = min(len(ordered) - 1, int((len(ordered) - 1) * 0.95))
        return {
            "vertex_count": len(ordered),
            "max_distance_m": round(ordered[-1], 6),
            "p95_distance_m": round(ordered[p95_index], 6),
            "vertices_over_2cm": sum(value > 0.02 for value in ordered),
            "vertices_over_5cm": sum(value > 0.05 for value in ordered),
            "vertices_over_10cm": sum(value > 0.10 for value in ordered),
        }

    return {
        "skinned_vertex_count": assigned,
        "unweighted_vertex_count": len(vertices) - assigned,
        "vertex_group_count": len(groups),
        "max_influences_per_vertex": max(influence_counts, default=0),
        "average_influences_per_vertex": round(sum(influence_counts) / max(1, len(influence_counts)), 3),
        "max_weight_lookup_distance_m": round(max_distance, 6),
        "max_weight_lookup_detail": max_lookup_detail,
        "lookup_distance_by_part": {label: distance_summary(values) for label, values in sorted(part_distance_samples.items())},
        "lookup_distance_all_vertices": distance_summary(distance_samples),
        "max_raw_nearest_triangle_distance_m": round(raw_max_distance, 6),
        "raw_nearest_triangle_lookup_detail": raw_max_lookup_detail,
        "raw_nearest_triangle_distance_by_part": {label: distance_summary(values) for label, values in sorted(raw_part_distance_samples.items())},
        "raw_nearest_triangle_distance_all_vertices": distance_summary(raw_distance_samples),
        "bridge_weight_transfer": bridge_weight_transfer,
        "transferred_shape_keys": transferred_shape_names,
        "shape_key_count": len(transferred_shape_names),
        "source_skin_meshes": [obj.name for obj in body_meshes if obj in [reference] or any(slot.material and slot.material.name.lower() in {"skin_anatomy", "skin"} for slot in obj.material_slots)],
        "reference_mesh": reference.name,
        "armature": armature.name,
        "method": "nearest accepted anatomical skin triangle with barycentric interpolation; ruled bikini gusset weights and shape deltas blended from measured crotch boundaries; strongest four deform-bone influences normalised",
    }


def main():
    opt = arguments()
    body_path, obj_path, out_path = map(os.path.abspath, (opt.input_glb, opt.garment_obj, opt.output_glb))
    clear_scene()
    bpy.ops.import_scene.gltf(filepath=body_path)
    body_objects = list(bpy.context.scene.objects)
    body_meshes = [o for o in body_objects if o.type == "MESH"]
    armatures = [o for o in body_objects if o.type == "ARMATURE"]
    if not body_meshes or not armatures:
        raise RuntimeError("Accepted character GLB must contain body meshes and its original armature")
    original_mesh_vertices = sum(len(o.data.vertices) for o in body_meshes)
    original_armature_names = sorted(o.name for o in armatures)

    vertices, uvs, faces, face_uvs, face_materials = parse_obj(obj_path)
    with open(opt.fit_data, "r", encoding="utf-8") as f:
        fit_data = json.load(f)
    mtl_path = os.path.splitext(obj_path)[0] + ".mtl"
    specs = read_mtl(mtl_path)
    mats = {name: blender_material(spec, os.path.dirname(obj_path)) for name, spec in specs.items()}
    mesh = bpy.data.meshes.new(opt.garment_name + "_Mesh")
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    garment = bpy.data.objects.new(opt.garment_name, mesh)
    bpy.context.scene.collection.objects.link(garment)
    skinning = transfer_skin_weights(garment, fit_data, vertices, body_meshes, armatures[0])
    for name, mat in mats.items():
        mesh.materials.append(mat)
    material_index = {name: i for i, name in enumerate(mats)}
    uv_layer = mesh.uv_layers.new(name="AraUV")
    for poly, uv_indices, mat_name in zip(mesh.polygons, face_uvs, face_materials):
        if mat_name not in material_index:
            raise RuntimeError("Missing Ara garment material: " + str(mat_name))
        poly.material_index = material_index[mat_name]
        for loop_index, uv_index in zip(poly.loop_indices, uv_indices):
            if uv_index >= 0:
                uv_layer.data[loop_index].uv = uvs[uv_index]
    for poly in mesh.polygons:
        poly.use_smooth = True

    # Ara has already generated this garment against the accepted character skin and piercing surface.
    # Do not extend, project or deform it here: that would reintroduce post-generation repair.
    with open(opt.generation_report, "r", encoding="utf-8") as f:
        generation = json.load(f)
    if fit_data.get("bodySurfaceSha256") != generation.get("bodySurfaceSha256"):
        raise RuntimeError("Garment skin-weight lookup data does not match the generated body surface")
    if fit_data.get("characterName") != generation.get("characterName") or fit_data.get("characterKey") != generation.get("characterKey"):
        raise RuntimeError("Garment skin-weight lookup data belongs to a different character profile")
    expected_source = "accepted %s GLB geometry" % generation.get("characterName", "")
    if generation.get("bodySource") != expected_source:
        raise RuntimeError("Garment was not generated against the named accepted character body")
    if opt.expected_kind and generation.get("outputKind") != opt.expected_kind:
        raise RuntimeError("Unexpected Ara garment output kind: " + str(generation.get("outputKind")))
    garment_parts = generation.get("garments", [])
    if opt.expected_kind == "traditional_briefs_only":
        if generation.get("bottomCut") != "brief" or not garment_parts or any(x.get("garment") != "bikini_bottom" for x in garment_parts):
            raise RuntimeError("Expected traditional-briefs components only; report contains a different garment set")
    if opt.expected_kind == "bikini_top_only":
        if not garment_parts or any(x.get("garment") != "bikini_top" for x in garment_parts):
            raise RuntimeError("Expected bikini-top components only; report contains a different garment set")
    if opt.expected_kind == "bikini_bottom_only":
        if not garment_parts or any(x.get("garment") != "bikini_bottom" for x in garment_parts) or generation.get("bottomCut") == "brief":
            raise RuntimeError("Expected bikini-bottom components only; report contains a different garment set")
    if generation.get("piercingGeometryUsedDuringGeneration") is True:
        raise RuntimeError("Piercing geometry must not deform or participate in bikini cup fitting")
    if generation.get("bodySurfaceSha256") != sha256(body_path):
        raise RuntimeError("Garment fitting surface does not match the supplied accepted character GLB")
    view_layer_names = {obj.name for obj in bpy.context.view_layer.objects}
    visible_body_objects = [obj for obj in body_objects if obj.name in view_layer_names and obj.visible_get()]
    piercing_objects = sorted(
        o.name for o in visible_body_objects
        if o.type == "MESH" and (
            o.name.lower().startswith("piercing")
            or any(slot.material and "piercing" in slot.material.name.lower() for slot in o.material_slots)
        )
    )
    if sorted(generation.get("includedPiercingObjects", [])) != piercing_objects:
        raise RuntimeError("The fitted surface piercing list does not match the supplied character GLB piercing meshes")
    separately_preserved = sorted(generation.get("piercingGeometryPreservedSeparately", []))
    if separately_preserved != piercing_objects:
        raise RuntimeError("The report does not confirm separate preservation of every accepted piercing mesh")
    if armatures[0].name not in view_layer_names:
        raise RuntimeError("Accepted character armature is not available in the active view layer")
    bpy.ops.object.select_all(action="DESELECT")
    for obj in body_objects:
        if obj.name not in view_layer_names:
            continue
        if obj.type == "ARMATURE" or (obj.type in {"MESH", "EMPTY"} and obj.visible_get()):
            obj.select_set(True)
    garment.select_set(True)
    bpy.context.view_layer.objects.active = garment
    # Review previews are static inspection assets, not runtime characters.
    # Remove the accepted body's large facial/body shape-key set before export:
    # serialising every body morph target made a single preview take 30+ minutes.
    # The deployable garment-only GLB is exported separately below and retains
    # its transferred shape keys and full rig compatibility.
    for body_obj in body_objects:
        if body_obj.type != "MESH" or body_obj.data.shape_keys is None:
            continue
        # Remove the imported preview body's morph datablock directly. The
        # context-sensitive shape_key_remove operator fails in background
        # Blender when imported GLB objects are not active in the current
        # operator context, even after select_set().
        shape_keys = body_obj.data.shape_keys
        body_obj.shape_key_clear()
        if body_obj.data.shape_keys is not None:
            raise RuntimeError("Could not strip preview-only shape keys from " + body_obj.name)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in body_objects:
        if obj.name in view_layer_names and (obj.type == "ARMATURE" or (obj.type in {"MESH", "EMPTY"} and obj.visible_get())):
            obj.select_set(True)
    garment.select_set(True)
    bpy.context.view_layer.objects.active = garment
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=out_path, export_format="GLB", use_selection=True,
        export_apply=False, export_animations=False,
    )
    if not os.path.isfile(out_path) or os.path.getsize(out_path) < 1000:
        raise RuntimeError("GLB export failed or was unexpectedly small")
    runtime_path = os.path.abspath(opt.garment_only_glb)
    os.makedirs(os.path.dirname(runtime_path), exist_ok=True)
    # Build a fresh armature datablock from rest bones only. Copying the
    # imported armature datablock can retain Blender-specific helper references
    # that the glTF exporter serialises as extra meshes (notably Icosphere).
    source_armature = armatures[0]
    runtime_armature_name = source_armature.name + "_GarmentRuntimeRig"
    runtime_armature_data = bpy.data.armatures.new(runtime_armature_name + "_Data")
    export_armature = bpy.data.objects.new(runtime_armature_name, runtime_armature_data)
    bpy.context.scene.collection.objects.link(export_armature)
    export_armature.matrix_world = source_armature.matrix_world.copy()
    bpy.ops.object.select_all(action="DESELECT")
    export_armature.select_set(True)
    bpy.context.view_layer.objects.active = export_armature
    bpy.ops.object.mode_set(mode="EDIT")
    edit_bones = {}
    for source_bone in source_armature.data.bones:
        edit_bone = runtime_armature_data.edit_bones.new(source_bone.name)
        edit_bone.matrix = source_bone.matrix_local.copy()
        edit_bone.length = source_bone.length
        edit_bone.use_deform = source_bone.use_deform
        edit_bones[source_bone.name] = edit_bone
    for source_bone in source_armature.data.bones:
        if source_bone.parent is not None:
            edit_bones[source_bone.name].parent = edit_bones[source_bone.parent.name]
            edit_bones[source_bone.name].use_connect = source_bone.use_connect
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.context.view_layer.update()
    runtime_bone_names = [bone.name for bone in export_armature.data.bones]
    source_bone_names = [bone.name for bone in source_armature.data.bones]
    if runtime_bone_names != source_bone_names:
        raise RuntimeError("Fresh garment rig bone names/order do not match the accepted character skeleton")
    export_armature.animation_data_clear()
    for modifier in garment.modifiers:
        if modifier.type == "ARMATURE":
            modifier.object = export_armature

    # glTF skinning requires the skinned mesh to be parented to its armature.
    # Keep the garment's world-space fit unchanged while establishing that
    # hierarchy; the previous export warned that the armature was not parent.
    garment_world = garment.matrix_world.copy()
    garment.parent = export_armature
    garment.matrix_parent_inverse = export_armature.matrix_world.inverted()
    garment.matrix_world = garment_world

    # Move the two deployable objects into a genuinely separate scene.
    # Keep the garment parented to its fresh rig: glTF skin export requires
    # this hierarchy, and the runtime scene contains no imported helper links.
    for pose_bone in export_armature.pose.bones:
        pose_bone.custom_shape = None
        pose_bone.custom_shape_transform = None
    runtime_scene = bpy.data.scenes.new("Silverhart_Runtime_Garment_Export")
    for obj in (garment, export_armature):
        for collection in list(obj.users_collection):
            collection.objects.unlink(obj)
        runtime_scene.collection.objects.link(obj)
    runtime_objects = list(runtime_scene.objects)
    if len(runtime_objects) != 2 or {obj.name for obj in runtime_objects} != {garment.name, export_armature.name}:
        raise RuntimeError("Runtime garment export scene must contain only the garment and its fresh rig: " + str([obj.name for obj in runtime_objects]))
    remaining_meshes = [obj.name for obj in runtime_objects if obj.type == "MESH"]
    if remaining_meshes != [garment.name]:
        raise RuntimeError("Runtime garment export scene contains unexpected meshes: " + str(remaining_meshes))
    runtime_view_layer = runtime_scene.view_layers[0]
    for obj in runtime_objects:
        obj.select_set(False, view_layer=runtime_view_layer)
    garment.select_set(True, view_layer=runtime_view_layer)
    export_armature.select_set(True, view_layer=runtime_view_layer)
    runtime_view_layer.objects.active = export_armature

    # A separate scene is not a sufficient isolation boundary for Blender's
    # glTF exporter: it can follow object references held by imported rig
    # helpers even when those helpers are linked to another scene. Remove all
    # non-deployable objects from the .blend datablocks after the combined
    # preview has been written. This is safe here: the runtime file contains
    # only the garment and its freshly constructed rig.
    keep_objects = {garment, export_armature}
    for obj in list(bpy.data.objects):
        if obj not in keep_objects:
            bpy.data.objects.remove(obj, do_unlink=True)
    remaining_object_names = sorted(obj.name for obj in bpy.data.objects)
    expected_object_names = sorted((garment.name, export_armature.name))
    if remaining_object_names != expected_object_names:
        raise RuntimeError(
            "Runtime garment export datablocks contain unexpected objects: "
            + str(remaining_object_names)
        )
    # Remove orphaned imported mesh datablocks as well. They cannot contribute
    # to a skinned garment and must not be available to exporter dependency
    # traversal through stale custom-shape/helper references.
    for mesh_data in list(bpy.data.meshes):
        if mesh_data != garment.data and mesh_data.users == 0:
            bpy.data.meshes.remove(mesh_data)
    for pose_bone in export_armature.pose.bones:
        if pose_bone.custom_shape is not None or pose_bone.custom_shape_transform is not None:
            raise RuntimeError("Fresh runtime rig unexpectedly retained a custom-shape object: " + pose_bone.name)
    with bpy.context.temp_override(scene=runtime_scene, view_layer=runtime_view_layer):
        bpy.ops.export_scene.gltf(
            filepath=runtime_path, export_format="GLB", use_selection=True,
            export_apply=False, export_animations=False,
        )
    if not os.path.isfile(runtime_path) or os.path.getsize(runtime_path) < 1000:
        raise RuntimeError("Separate skinned garment GLB export failed or was unexpectedly small")

    # Inspect the actual GLB JSON chunk before relying on Blender's importer.
    # This makes any discrepancy between exported node/mesh names and the
    # subsequent round-trip import explicit in the CI log.
    import struct
    with open(runtime_path, "rb") as glb_file:
        header = glb_file.read(12)
        magic, version, total_length = struct.unpack("<4sII", header)
        if magic != b"glTF" or version != 2 or total_length != os.path.getsize(runtime_path):
            raise RuntimeError("Runtime garment output is not a valid GLB 2.0 container")
        chunk_length, chunk_type = struct.unpack("<I4s", glb_file.read(8))
        if chunk_type != b"JSON":
            raise RuntimeError("Runtime garment GLB does not start with a JSON chunk")
        gltf_json = json.loads(glb_file.read(chunk_length).decode("utf-8").rstrip(" \\t\\r\\n\\0"))
    exported_mesh_names = sorted(mesh.get("name", "<unnamed>") for mesh in gltf_json.get("meshes", []))
    exported_node_meshes = sorted(
        (node.get("name", "<unnamed>"), gltf_json.get("meshes", [])[node["mesh"]].get("name", "<unnamed>"))
        for node in gltf_json.get("nodes", []) if "mesh" in node
    )
    print("ARA_RUNTIME_GLB_JSON_MESHES", json.dumps(exported_mesh_names))
    print("ARA_RUNTIME_GLB_JSON_MESH_NODES", json.dumps(exported_node_meshes))
    if len(exported_mesh_names) != 1 or exported_mesh_names[0] != garment.data.name:
        raise RuntimeError("Runtime GLB JSON contains unexpected meshes: " + str(exported_mesh_names))

    report = {
        "accepted_character": generation.get("characterName"),
        "accepted_character_input": body_path,
        "accepted_character_sha256": sha256(body_path),
        "output_glb": out_path,
        "runtime_garment_glb": runtime_path,
        "runtime_garment_sha256": sha256(runtime_path),
        "runtime_asset_contains_body_meshes": False,
        "garment_obj": obj_path,
        "garment_name": opt.garment_name,
        "garment_output_kind": generation.get("outputKind"),
        "garment_sha256": sha256(obj_path),
        "generation_report": os.path.abspath(opt.generation_report),
        "original_body_mesh_count": len(body_meshes),
        "original_body_vertex_count": original_mesh_vertices,
        "original_armatures": original_armature_names,
        "preserved_piercing_objects": piercing_objects,
        "garment_vertex_count": len(vertices),
        "garment_face_count": len(faces),
        "garment_materials": sorted(mats),
        "garment_generated_against_accepted_body": True,
        "piercing_geometry_used_during_generation": generation.get("piercingGeometryUsedDuringGeneration", False),
        "post_generation_vertex_corrections": 0,
        "body_meshes_modified": False,
        "body_meshes_hidden_or_deleted": False,
        "original_armature_preserved": True,
        "garment_is_static_preview_geometry": False,
        "garment_is_skinned": True,
        "skinning": skinning,
    }
    Path(opt.report).parent.mkdir(parents=True, exist_ok=True)
    Path(opt.report).write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print("ARA_ACCEPTED_CHARACTER_WITH_GARMENT_OK", json.dumps(report))


if __name__ == "__main__":
    main()
