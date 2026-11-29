#!/usr/bin/env python3
"""Compare two body-conforming garment fitting strategies on accepted Wren.

This is an isolated research harness. It does not modify the accepted character,
runtime garment catalog, Ara source, or existing briefs generator.

Outputs:
  - body_surface_patch.glb: copied body patch with a normal offset
  - barycentric_bound_patch.glb: same patch reconstructed from body-triangle
    indices + barycentric coordinates + normal offset
  - comparison.json: topology and numerical fit diagnostics
"""
import argparse
import json
import os
import sys

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree


def options():
    raw = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--input-glb", required=True)
    p.add_argument("--output-dir", required=True)
    p.add_argument("--offset-mm", type=float, default=2.5)
    return p.parse_args(raw)


def clear():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)


def choose_body():
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        raise RuntimeError("No meshes in accepted Wren GLB")
    # Prefer the main skin surface by polygon count, excluding tiny piercing meshes.
    return max(meshes, key=lambda o: len(o.data.polygons))


def make_material(name, color):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*color, 1.0)
    return m


def build_patch(body, offset):
    mesh = body.data
    world = [body.matrix_world @ v.co for v in mesh.vertices]
    normals = [(body.matrix_world.to_3x3() @ v.normal).normalized() for v in mesh.vertices]
    zs = [p.z for p in world]
    xs = [abs(p.x) for p in world]
    zmin, zmax = min(zs), max(zs)
    width = max(abs(p.x) for p in world)
    # Broad lower-torso/proximal-thigh research window. This deliberately
    # samples a generous connected body region; it is not a finished garment cut.
    low, high = zmin + (zmax-zmin)*0.39, zmin + (zmax-zmin)*0.64
    selected = []
    for poly in mesh.polygons:
        c = body.matrix_world @ poly.center
        if low <= c.z <= high and abs(c.x) <= width*0.32:
            selected.append(tuple(poly.vertices))
    if len(selected) < 80:
        raise RuntimeError(f"Pelvic patch too small ({len(selected)} faces); review region bounds")
    # Keep triangles explicit so both paths use precisely the same source topology.
    tris = []
    for face in selected:
        for k in range(1, len(face)-1):
            tris.append((face[0], face[k], face[k+1]))
    # Path A: directly copy the body's source vertices/faces and lift along
    # vertex normals. This is the surface-extraction baseline.
    used = sorted({i for tri in tris for i in tri})
    remap = {old: new for new, old in enumerate(used)}
    faces = [tuple(remap[i] for i in tri) for tri in tris]
    extracted = [world[i] + normals[i]*offset for i in used]

    # Path B: bind each extracted point to a body triangle using closest-point
    # barycentric coordinates, then reconstruct from the binding. This is
    # intentionally independent of source vertex identity, like an MHCLO proxy.
    bvh = BVHTree.FromPolygons(world, tris, all_triangles=True)
    bound = []
    binding_rows = []
    max_bind_error = 0.0
    for p in extracted:
        loc, nrm, face_index, distance = bvh.find_nearest(p)
        if loc is None or face_index is None:
            raise RuntimeError("Could not bind patch vertex to a body triangle")
        tri = tris[face_index]
        a, b, c = (world[i] for i in tri)
        v0, v1, v2 = b-a, c-a, loc-a
        d00, d01, d11 = v0.dot(v0), v0.dot(v1), v1.dot(v1)
        d20, d21 = v2.dot(v0), v2.dot(v1)
        denom = d00*d11-d01*d01
        if abs(denom) < 1e-12:
            raise RuntimeError("Degenerate body triangle in binding")
        v = (d11*d20-d01*d21)/denom
        w = (d00*d21-d01*d20)/denom
        u = 1.0-v-w
        # Interpolate body vertex normals, matching the common proxy approach.
        nn = (normals[tri[0]]*u + normals[tri[1]]*v + normals[tri[2]]*w).normalized()
        reconstructed = a*u+b*v+c*w+nn*offset
        err = (reconstructed-(loc+nn*offset)).length
        max_bind_error = max(max_bind_error, err)
        bound.append(reconstructed)
        binding_rows.append({"triangle":list(tri),"weights":[u,v,w],"normal_offset_m":offset})
    return faces, extracted, bound, binding_rows, max_bind_error, len(tris)


def create_obj(name, verts, faces, material, collection):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.update()
    obj = bpy.data.objects.new(name, me)
    collection.objects.link(obj)
    obj.data.materials.append(material)
    for p in obj.data.polygons:
        p.use_smooth = True
    return obj


def export_obj(obj, path):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True)


def main():
    opt = options()
    os.makedirs(opt.output_dir, exist_ok=True)
    clear()
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(opt.input_glb))
    body = choose_body()
    faces, extracted, bound, bindings, max_error, triangle_count = build_patch(body, opt.offset_mm/1000.0)
    collection = bpy.data.collections.new("Garment fitting comparison")
    bpy.context.scene.collection.children.link(collection)
    a = create_obj("BodySurfaceExtraction", extracted, faces, make_material("Extracted surface", (0.16,0.42,0.72)), collection)
    b = create_obj("BarycentricBoundSurface", bound, faces, make_material("Barycentric bound", (0.72,0.28,0.16)), collection)

    # Export each candidate separately with the original Wren source body omitted:
    # review images can be rendered with the body included in a later step.
    body.hide_render = True
    body.hide_viewport = True
    for obj, filename in ((a,"body_surface_patch.glb"),(b,"barycentric_bound_patch.glb")):
        export_obj(obj, os.path.join(opt.output_dir, filename))
    report = {
        "input": os.path.basename(opt.input_glb),
        "body_mesh": body.name,
        "source_body_vertices": len(body.data.vertices),
        "source_body_faces": len(body.data.polygons),
        "patch_faces_after_triangulation": len(faces),
        "body_triangles_in_binding_surface": triangle_count,
        "patch_vertices": len(extracted),
        "normal_offset_mm": opt.offset_mm,
        "barycentric_binding": {
            "records": len(bindings),
            "max_reconstruction_error_mm": max_error*1000.0,
            "mean_reconstruction_error_mm": sum(
                (Vector(extracted[i])-Vector(bound[i])).length for i in range(len(bound))
            )/len(bound)*1000.0,
            "all_weights_finite": all(all(abs(x) < 1e6 for x in row["weights"]) for row in bindings),
        },
        "scope": "neutral-pose topology/binding prototype; not yet morph- or animation-validated",
    }
    with open(os.path.join(opt.output_dir,"comparison.json"),"w") as f:
        json.dump(report,f,indent=2)
    print("WREN_FITTING_COMPARISON_OK",json.dumps(report))


if __name__ == "__main__":
    main()
