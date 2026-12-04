#!/usr/bin/env python3
"""Export any accepted Ara-rigged character GLB as an Ara-compatible garment-fitting surface.

The export contains the accepted skin surfaces plus all body-piercing meshes.
Piercings remain independent scene objects in the source/final GLB; their
triangles are additionally included in Ara's fitting/collision surface.
Coordinates are converted from Blender's imported glTF frame to Ara's
(+X lateral, +Y up, +Z front) frame and MakeHuman decimetres.
"""
import argparse
import gzip
import hashlib
import json
import os
import sys

import bpy
from mathutils import Vector
from mathutils.kdtree import KDTree

REGION = {
    "head": 0, "neck": 1, "torso": 2, "hips": 3, "upperarm": 4,
    "lowerarm": 5, "hand": 6, "upperleg": 7, "lowerleg": 8, "foot": 9,
}
def args():
    raw = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--input-glb", required=True)
    p.add_argument("--output", required=True)
    p.add_argument("--report", required=True)
    p.add_argument("--character-name", default="Ara character")
    return p.parse_args(raw)

def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()

def ara_point(p):
    # Blender importer frame: X lateral, Y depth (front is negative), Z up.
    # Ara frame: X lateral, Y up, Z front. Convert metres -> decimetres.
    return [float(p.x) * 10.0, float(p.z) * 10.0, float(-p.y) * 10.0]

def ara_normal(n):
    q = Vector((n.x, n.z, -n.y))
    if q.length:
        q.normalize()
    return [float(q.x), float(q.y), float(q.z)]

def region_for_bone(name):
    n = name.lower().split(":")[-1].replace("_", "")
    # Ara's male anatomy sub-rig is part of the pelvis/trunk for garment fitting.
    if n.startswith("anatomy"): return REGION["hips"]
    if n in ("hips", "pelvis", "root"): return REGION["hips"]
    if n.startswith(("spine", "chest", "breast", "clavicle")): return REGION["torso"]
    if n.startswith("neck"): return REGION["neck"]
    if n.startswith(("head", "jaw", "eye")): return REGION["head"]
    if "forearm" in n: return REGION["lowerarm"]
    if "shoulder" in n or n.endswith("arm"): return REGION["upperarm"]
    if "hand" in n or any(x in n for x in ("thumb", "index", "middle", "ring", "pinky")): return REGION["hand"]
    if "upleg" in n or "thigh" in n: return REGION["upperleg"]
    if n.endswith("leg"): return REGION["lowerleg"]
    if "foot" in n or "toe" in n: return REGION["foot"]
    return 255

def vertex_regions(obj):
    group_names = {g.index: g.name for g in obj.vertex_groups}
    out = []
    for vertex in obj.data.vertices:
        best_weight, best_region = 0.0, 255
        for membership in vertex.groups:
            region = region_for_bone(group_names.get(membership.group, ""))
            if region != 255 and membership.weight > best_weight:
                best_weight, best_region = membership.weight, region
        out.append(best_region)
    return out

def normalized_material_name(material):
    if material is None:
        return ""
    name = material.name.lower().strip()
    # Blender appends numeric suffixes when a GLB contains duplicated material
    # datablocks (for example Skin_Anatomy.001). They are still the same
    # semantic surface and must not disappear from fitting-body extraction.
    parts = name.rsplit(".", 1)
    if len(parts) == 2 and parts[1].isdigit():
        name = parts[0]
    return name

def material_matches(material, wanted):
    name = normalized_material_name(material)
    if name in wanted:
        return True
    # Ara exports may suffix anatomy/detail material variants by source mesh.
    return (
        ("skin_anatomy" in wanted and name.startswith("skin_anatomy"))
        or ("skin details" in wanted and name.startswith("skin details"))
    )

def has_material(obj, wanted):
    return any(material_matches(slot.material, wanted) for slot in obj.material_slots)

def add_mesh(obj, coords, normals, regions, face_sizes, face_verts, forced_region=None, nearest_tree=None, nearest_regions=None, allowed_materials=None):
    mesh = obj.data
    mesh.update()
    polygons = [
        poly for poly in mesh.polygons
        if allowed_materials is None
        or (
            poly.material_index < len(obj.material_slots)
            and obj.material_slots[poly.material_index].material is not None
            and material_matches(obj.material_slots[poly.material_index].material, allowed_materials)
        )
    ]
    if not polygons:
        return
    offset = len(coords) // 3
    local_regions = vertex_regions(obj)
    used_vertices = sorted({int(v) for poly in polygons for v in poly.vertices})
    remap = {}
    for original_index in used_vertices:
        vertex = mesh.vertices[original_index]
        world = obj.matrix_world @ vertex.co
        coords.extend(ara_point(world))
        normal = obj.matrix_world.to_3x3() @ vertex.normal
        normals.extend(ara_normal(normal))
        region = forced_region if forced_region is not None else local_regions[original_index]
        if region == 255 and nearest_tree is not None:
            q = Vector(ara_point(world))
            _co, nearest, _dist = nearest_tree.find(q)
            if nearest is not None:
                region = nearest_regions[nearest]
        remap[original_index] = offset + len(remap)
        regions.append(region)
    for poly in polygons:
        if len(poly.vertices) < 3 or len(poly.vertices) > 255:
            raise RuntimeError("Unsupported polygon size %d in %s" % (len(poly.vertices), obj.name))
        face_sizes.append(len(poly.vertices))
        face_verts.extend(remap[int(v)] for v in poly.vertices)

def bone_world(armature, bone_name, tail=False):
    bone = armature.data.bones.get(bone_name)
    if bone is None:
        raise RuntimeError("Required character rig bone is missing: " + bone_name)
    local = bone.tail_local if tail else bone.head_local
    return ara_point(armature.matrix_world @ local)

def main():
    opt = args()
    source_path = os.path.abspath(opt.input_glb)
    bpy.ops.import_scene.gltf(filepath=source_path)
    objects = list(bpy.context.scene.objects)
    armatures = [o for o in objects if o.type == "ARMATURE"]
    if len(armatures) != 1:
        raise RuntimeError("Expected exactly one character armature, found %d" % len(armatures))
    armature = armatures[0]

    skin_objects = [
        o for o in objects if o.type == "MESH"
        and has_material(o, {"skin_anatomy", "skin", "skin details"})
    ]
    anatomy_objects = [o for o in skin_objects if has_material(o, {"skin_anatomy", "skin"})]
    if not anatomy_objects:
        material_names = sorted({
            normalized_material_name(slot.material)
            for obj in objects if obj.type == "MESH"
            for slot in obj.material_slots if slot.material is not None
        })
        raise RuntimeError(
            "Character GLB has no recognised Skin_Anatomy surface; "
            f"available_materials={material_names}"
        )
    piercing_objects = [
        o for o in objects if o.type == "MESH"
        and (o.name.lower().startswith("piercing")
             or has_material(o, {"ara_piercing_silver", "piercing"}))
    ]
    # Piercings are optional. When present, they are included in the fit/collision surface;
    # characters without them use chest landmarks estimated from their accepted skin geometry.

    coords, normals, regions, face_sizes, face_verts = [], [], [], [], []
    skin_names = []
    for obj in anatomy_objects:
        add_mesh(obj, coords, normals, regions, face_sizes, face_verts,
                 allowed_materials={"skin_anatomy", "skin"})
        skin_names.append(obj.name)
    anatomy_count = len(coords) // 3
    if anatomy_count == 0:
        raise RuntimeError("Accepted character anatomical skin mesh is empty")

    # Use the weighted anatomical skin as the nearest-region reference for
    # detail meshes and accessories which do not carry reliable skin weights.
    tree = KDTree(anatomy_count)
    for i in range(anatomy_count):
        tree.insert(Vector((coords[i * 3], coords[i * 3 + 1], coords[i * 3 + 2])), i)
    tree.balance()
    anatomy_regions = list(regions)
    detail_objects = [o for o in skin_objects if has_material(o, {"skin details"})]
    for obj in detail_objects:
        add_mesh(obj, coords, normals, regions, face_sizes, face_verts,
                 nearest_tree=tree, nearest_regions=anatomy_regions,
                 allowed_materials={"skin details"})
        skin_names.append(obj.name)
    skin_count = len(coords) // 3
    skin_regions = list(regions)

    piercing_names = []
    piercing_face_indices = []
    nipple_left_points = []
    nipple_right_points = []
    for obj in piercing_objects:
        name = obj.name.lower()
        is_nipple = "nipple" in name
        forced = REGION["torso"] if is_nipple else None
        start = len(coords) // 3
        first_face = len(face_sizes)
        add_mesh(obj, coords, normals, regions, face_sizes, face_verts,
                 forced_region=forced, nearest_tree=tree, nearest_regions=skin_regions)
        piercing_face_indices.extend(range(first_face, len(face_sizes)))
        piercing_names.append(obj.name)
        if is_nipple and ("_l_" in name or "left" in name):
            if "bar" in name:
                nipple_left_points.extend(
                    ara_point(obj.matrix_world @ v.co) for v in obj.data.vertices
                )
        if is_nipple and ("_r_" in name or "right" in name):
            if "bar" in name:
                nipple_right_points.extend(
                    ara_point(obj.matrix_world @ v.co) for v in obj.data.vertices
                )
        if len(coords) // 3 <= start:
            raise RuntimeError("Piercing mesh contributed no surface vertices: " + obj.name)

    mean = lambda pts: [sum(p[i] for p in pts) / len(pts) for i in range(3)]
    left_nipple = mean(nipple_left_points) if nipple_left_points else None
    right_nipple = mean(nipple_right_points) if nipple_right_points else None
    landmark_source = "preserved nipple-piercing geometry" if left_nipple or right_nipple else "accepted body chest-surface estimate"
    if left_nipple is None or right_nipple is None:
        # Characters without nipple piercings still need body-derived cup anchors.
        # Estimate the frontmost pectoral/chest point on each side; never morph the accepted body.
        hip_y = (bone_world(armature, "LeftUpLeg")[1] + bone_world(armature, "RightUpLeg")[1]) * 0.5
        neck_y = bone_world(armature, "Neck")[1]
        shoulder_x = (abs(bone_world(armature, "LeftArm")[0]) + abs(bone_world(armature, "RightArm")[0])) * 0.5
        target_y = hip_y + (neck_y - hip_y) * 0.62
        def chest_anchor(side):
            min_lateral = max(0.15, shoulder_x * 0.12)  # at least 1.5 cm from the midline
            candidates = [
                i for i in range(anatomy_count)
                if regions[i] == REGION["torso"]
                and coords[i * 3] * side > min_lateral
                and abs(coords[i * 3]) < shoulder_x * 0.82
                and abs(coords[i * 3 + 1] - target_y) < 0.8
            ]
            if not candidates:
                # Some accepted rigs have sparse torso weights across the upper chest.
                # Fall back to the frontmost torso surface on this side, but never to
                # centreline vertices: those make left/right cup anchors collapse together.
                candidates = [
                    i for i in range(anatomy_count)
                    if regions[i] == REGION["torso"]
                    and coords[i * 3] * side > min_lateral
                    and abs(coords[i * 3]) < shoulder_x * 0.82
                ]
            if not candidates:
                raise RuntimeError("Could not estimate a lateral chest fitting landmark from accepted character skin geometry")
            i = max(candidates, key=lambda v: coords[v * 3 + 2])
            return [coords[i * 3], coords[i * 3 + 1], coords[i * 3 + 2]]
        left_nipple = left_nipple or chest_anchor(1)
        right_nipple = right_nipple or chest_anchor(-1)

    joint_map = {
        "upperleg01.L____head": ("LeftUpLeg", False),
        "upperleg01.R____head": ("RightUpLeg", False),
        "lowerleg01.L____head": ("LeftLeg", False),
        "lowerleg01.R____head": ("RightLeg", False),
        "foot.L____head": ("LeftFoot", False),
        "foot.R____head": ("RightFoot", False),
        "toe3-1.L____head": ("LeftToeBase", False),
        "toe3-1.R____head": ("RightToeBase", False),
        "upperarm01.L____head": ("LeftArm", False),
        "upperarm01.R____head": ("RightArm", False),
        "lowerarm01.L____head": ("LeftForeArm", False),
        "lowerarm01.R____head": ("RightForeArm", False),
        "wrist.L____head": ("LeftHand", False),
        "wrist.R____head": ("RightHand", False),
        "finger3-3.L____head": ("LeftHandMiddle3", False),
        "finger3-3.R____head": ("RightHandMiddle3", False),
        "neck01____head": ("Neck", False),
    }
    joints = {key: bone_world(armature, bone, tail) for key, (bone, tail) in joint_map.items()}
    joints["chest.L____tail"] = left_nipple
    joints["chest.R____tail"] = right_nipple

    unknown = sum(1 for r in regions[:skin_count] if r == 255)
    if unknown / max(1, skin_count) > 0.08:
        raise RuntimeError("Too many accepted character skin vertices lack semantic bone regions: %d/%d" % (unknown, skin_count))

    surface = {
        "schema": 1,
        "character_name": opt.character_name,
        "source_glb": source_path,
        "source_sha256": sha256(source_path),
        "coordinate_system": "Ara XYZ, decimetres",
        "coords": coords,
        "normals": normals,
        "regions": regions,
        "faceSizes": face_sizes,
        "faceVerts": face_verts,
        "jointPositions": joints,
        "skinObjects": skin_names,
        "piercingObjects": piercing_names,
        "piercingFaceIndices": piercing_face_indices,
        "piercingLandmarks": {"leftNipple": mean(nipple_left_points) if nipple_left_points else None, "rightNipple": mean(nipple_right_points) if nipple_right_points else None},
        "fittingLandmarks": {"leftChest": left_nipple, "rightChest": right_nipple, "source": landmark_source},
        "skinVertexCount": skin_count,
        "totalSurfaceVertexCount": len(coords) // 3,
        "faceCount": len(face_sizes),
        "unknownSkinRegionVertexCount": unknown,
    }
    os.makedirs(os.path.dirname(os.path.abspath(opt.output)), exist_ok=True)
    with gzip.open(opt.output, "wt", encoding="utf-8", compresslevel=9) as f:
        json.dump(surface, f, separators=(",", ":"))
    report = {k: v for k, v in surface.items() if k not in ("coords", "normals", "regions", "faceSizes", "faceVerts", "jointPositions")}
    report["jointPositions"] = joints
    report["surface_gzip_bytes"] = os.path.getsize(opt.output)
    os.makedirs(os.path.dirname(os.path.abspath(opt.report)), exist_ok=True)
    with open(opt.report, "w", encoding="utf-8") as f:
        json.dump(report, f, indent=2)
    print("ARA_CHARACTER_BODY_SURFACE_OK", json.dumps({
        "skin_objects": skin_names,
        "piercing_objects": piercing_names,
        "skin_vertices": skin_count,
        "surface_vertices": len(coords) // 3,
        "faces": len(face_sizes),
        "unknown_skin_regions": unknown,
        "fitting_landmarks": {"left": left_nipple, "right": right_nipple, "source": landmark_source},
        "source_sha256": surface["source_sha256"],
        "surface_gzip_bytes": os.path.getsize(opt.output),
    }))

if __name__ == "__main__":
    main()
