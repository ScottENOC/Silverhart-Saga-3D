#!/usr/bin/env python3
"""Wren garment fitting stress test and surface-derived briefs prototype.

Research only: never modifies the accepted Wren GLB or runtime clothing assets.
"""
import argparse
import json
import math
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
    p.add_argument("--skip-previews", action="store_true")
    return p.parse_args(raw)


def clear():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)


def choose_body():
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        raise RuntimeError("No meshes in accepted Wren GLB")
    return max(meshes, key=lambda o: len(o.data.polygons))


def make_material(name, color):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*color, 1.0)
    return m


def mesh_world_data(body):
    mesh = body.data
    matrix = body.matrix_world
    verts = [matrix @ v.co for v in mesh.vertices]
    faces = [tuple(p.vertices) for p in mesh.polygons]
    return verts, faces


def valid_triangles(verts, faces):
    candidates = []
    for face in faces:
        for k in range(1, len(face)-1):
            tri = (face[0], face[k], face[k+1])
            a, b, c = (verts[i] for i in tri)
            if (b-a).cross(c-a).length_squared > 1e-16:
                candidates.append(tri)
    return candidates


def vertex_normals(verts, tris):
    accum = [Vector((0, 0, 0)) for _ in verts]
    for tri in tris:
        a, b, c = (verts[i] for i in tri)
        n = (b-a).cross(c-a)
        if n.length_squared <= 1e-20:
            continue
        for i in tri:
            accum[i] += n
    for i, n in enumerate(accum):
        if n.length_squared <= 1e-20:
            accum[i] = Vector((0, 0, 1))
        else:
            accum[i].normalize()
    return accum


def gaussian(value, centre, width):
    return math.exp(-0.5 * ((value-centre)/width)**2)


def morph_vertices(base, zmin, zmax, width, scenario):
    """Controlled geometric shape deltas, in world space, for repeatable stress tests."""
    height = max(zmax-zmin, 1e-6)
    out = []
    for p in base:
        zn = (p.z-zmin)/height
        scale = 1.0
        if scenario in ("waist_plus_8", "combined"):
            scale *= 1.0 - 0.08*gaussian(zn, 0.595, 0.075)
        if scenario in ("hips_plus_10", "combined"):
            scale *= 1.0 + 0.10*gaussian(zn, 0.485, 0.075)
        if scenario in ("thighs_plus_12", "combined"):
            scale *= 1.0 + 0.12*gaussian(zn, 0.385, 0.060)
        out.append(Vector((p.x*scale, p.y, p.z)))
    return out


def pattern_triangles(verts, faces):
    """Select a briefs silhouette with a raised waistband and curved leg openings.

    This is a surface-derived prototype pattern, not a sewn/fabric simulation.
    The z/x envelope is deliberately explicit so its coverage can be audited.
    """
    zs = [p.z for p in verts]
    zmin, zmax = min(zs), max(zs)
    width = max(abs(p.x) for p in verts)
    height = zmax-zmin
    selected = []
    for face in faces:
        c = sum((verts[i] for i in face), Vector((0.0, 0.0, 0.0))) / len(face)
        xn = abs(c.x)/max(width, 1e-6)
        zn = (c.z-zmin)/max(height, 1e-6)
        # Waist edge dips slightly at centre; leg openings rise toward the outer hip.
        waist = 0.645 - 0.018*(1.0-min(xn/0.30, 1.0))
        leg = 0.365 + 0.115*min(xn/0.34, 1.0)**1.7
        side_limit = 0.335
        if leg <= zn <= waist and xn <= side_limit:
            selected.append(tuple(face))
    if len(selected) < 100:
        raise RuntimeError(f"Briefs pattern too small ({len(selected)} faces); inspect Wren bounds")
    return selected, zmin, zmax, width


def build_binding(verts, body_tris, used, offset):
    normals = vertex_normals(verts, body_tris)
    bvh = BVHTree.FromPolygons(verts, body_tris, all_triangles=True)
    bound, rows = [], []
    max_round_trip = 0.0
    for source_index in used:
        p = verts[source_index] + normals[source_index]*offset
        loc, nrm, face_index, distance = bvh.find_nearest(p)
        if loc is None or face_index is None:
            raise RuntimeError("Could not bind patch vertex to a body triangle")
        tri = body_tris[face_index]
        a, b, c = (verts[i] for i in tri)
        v0, v1, v2 = b-a, c-a, loc-a
        d00, d01, d11 = v0.dot(v0), v0.dot(v1), v1.dot(v1)
        d20, d21 = v2.dot(v0), v2.dot(v1)
        denom = d00*d11-d01*d01
        if abs(denom) < 1e-20:
            raise RuntimeError("Numerically degenerate triangle returned by BVH")
        w1 = (d11*d20-d01*d21)/denom
        w2 = (d00*d21-d01*d20)/denom
        w0 = 1.0-w1-w2
        ns = normals[tri[0]]*w0 + normals[tri[1]]*w1 + normals[tri[2]]*w2
        if ns.length_squared < 1e-16:
            ns = (b-a).cross(c-a)
        ns.normalize()
        reconstructed = a*w0+b*w1+c*w2+ns*offset
        max_round_trip = max(max_round_trip, (reconstructed-(loc+ns*offset)).length)
        bound.append(reconstructed)
        rows.append({"triangle":list(tri),"weights":[w0,w1,w2],"normal":[ns.x,ns.y,ns.z],"normal_offset_m":offset})
    return bound, rows, max_round_trip


def create_mesh_object(name, verts, faces, collection, material):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.update()
    obj = bpy.data.objects.new(name, me)
    collection.objects.link(obj)
    obj.data.materials.append(material)
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def add_seam_curves(obj, name, collection, material, radius=0.00085):
    edge_use = {}
    for poly in obj.data.polygons:
        ids = list(poly.vertices)
        for i in range(len(ids)):
            edge = tuple(sorted((ids[i], ids[(i+1) % len(ids)])))
            edge_use[edge] = edge_use.get(edge, 0)+1
    boundary = {edge for edge, count in edge_use.items() if count == 1}
    adjacency = {}
    for a, b in boundary:
        adjacency.setdefault(a, set()).add(b)
        adjacency.setdefault(b, set()).add(a)
    remaining = set(boundary)
    paths = []
    while remaining:
        first_edge = min(remaining)
        start_vertex = first_edge[0]
        path = [start_vertex]
        current = start_vertex
        while True:
            candidates = sorted(
                neighbour for neighbour in adjacency.get(current, ())
                if tuple(sorted((current, neighbour))) in remaining
            )
            if not candidates:
                break
            nxt = candidates[0]
            remaining.remove(tuple(sorted((current, nxt))))
            path.append(nxt)
            current = nxt
            if current == start_vertex:
                break
        if len(path) >= 2:
            paths.append(path)

    curve = bpy.data.curves.new(name, type="CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth = radius
    curve.bevel_resolution = 3
    for path in paths:
        spline = curve.splines.new("POLY")
        spline.points.add(len(path)-1)
        for index, vertex_index in enumerate(path):
            co = obj.data.vertices[vertex_index].co
            spline.points[index].co = (co.x, co.y, co.z, 1.0)
        spline.use_cyclic_u = len(path) > 2 and path[0] == path[-1]
    seam = bpy.data.objects.new(name, curve)
    collection.objects.link(seam)
    seam.data.materials.append(material)
    return len(boundary), len(paths), seam

def add_garment_finish(obj):
    solid = obj.modifiers.new("Fabric thickness (prototype)", "SOLIDIFY")
    solid.thickness = 0.0012
    solid.offset = -0.15
    bevel = obj.modifiers.new("Soft cut edges (prototype)", "BEVEL")
    bevel.width = 0.0005
    bevel.segments = 2


def export_objects(objects, path):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True)



def render_previews(body, variants, output_dir, patch_vertices):
    scene = bpy.context.scene
    try:
        scene.render.engine = "BLENDER_EEVEE_NEXT"
    except TypeError:
        scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 900
    scene.render.resolution_y = 900
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.film_transparent = False
    scene.world.color = (0.8, 0.8, 0.8)

    xs = [v.x for v in patch_vertices]
    ys = [v.y for v in patch_vertices]
    zs = [v.z for v in patch_vertices]
    target = Vector(((min(xs)+max(xs))*0.5,
                     (min(ys)+max(ys))*0.5,
                     (min(zs)+max(zs))*0.5))
    width = max(max(xs)-min(xs), 0.05)
    depth = max(max(ys)-min(ys), 0.05)
    height = max(max(zs)-min(zs), 0.05)
    body.hide_render = False
    body.hide_viewport = False

    cam_data = bpy.data.cameras.new("WrenBriefsPreviewCamera")
    cam = bpy.data.objects.new("WrenBriefsPreviewCamera", cam_data)
    scene.collection.objects.link(cam)
    cam_data.type = "ORTHO"
    scene.camera = cam

    lights = []
    for index, (position, energy, size) in enumerate((
        ((2.0, -2.5, 2.5), 650.0, 2.5),
        ((-2.0, 1.5, 1.5), 420.0, 2.0),
        ((0.0, 0.0, 3.5), 300.0, 1.8),
    )):
        data = bpy.data.lights.new("WrenPreviewLight"+str(index), type="AREA")
        data.energy = energy
        data.shape = "DISK"
        data.size = size
        light = bpy.data.objects.new("WrenPreviewLight"+str(index), data)
        scene.collection.objects.link(light)
        lights.append(light)

    views = (
        ("front", Vector((0.0, -1.0, 0.0)), max(width*1.45, height*1.35)),
        ("side", Vector((1.0, 0.0, 0.0)), max(depth*1.45, height*1.35)),
        ("back", Vector((0.0, 1.0, 0.0)), max(width*1.45, height*1.35)),
    )
    for prefix, garment, seam in variants:
        garment.hide_render = False
        seam.hide_render = False
        for other_prefix, other_garment, other_seam in variants:
            if other_garment != garment:
                other_garment.hide_render = True
                other_seam.hide_render = True
        for view_name, direction, scale in views:
            distance = max(width, depth, height)*4.0
            cam.location = target + direction*distance
            cam.rotation_euler = (target-cam.location).to_track_quat("-Z", "Y").to_euler()
            cam_data.ortho_scale = scale
            for light in lights:
                light.location = target + Vector((direction.x*1.8+0.7,
                                                   direction.y*1.8-0.6,
                                                   2.0))
                light.rotation_euler = (target-light.location).to_track_quat("-Z", "Y").to_euler()
            scene.render.filepath = os.path.join(output_dir, prefix+"_"+view_name+".png")
            bpy.ops.render.render(write_still=True)
        garment.hide_render = True
        seam.hide_render = True
    bpy.data.objects.remove(cam, do_unlink=True)
    for light in lights:
        bpy.data.objects.remove(light, do_unlink=True)


def evaluate_clearance(garment_verts, body_verts, body_tris, reference_normals=None):
    bvh = BVHTree.FromPolygons(body_verts, body_tris, all_triangles=True)
    distances = []
    signed = []
    for index, p in enumerate(garment_verts):
        loc, normal, face_index, distance = bvh.find_nearest(p)
        if loc is not None:
            delta = p-loc
            distances.append(delta.length)
            reference = reference_normals[index] if reference_normals is not None else normal
            if reference is not None and reference.length_squared > 1e-16:
                signed.append(delta.dot(reference.normalized()))
    if not distances:
        raise RuntimeError("No garment vertices could be measured against deformed body")
    return {
        "min_surface_distance_mm": min(distances)*1000.0,
        "mean_surface_distance_mm": sum(distances)/len(distances)*1000.0,
        "max_surface_distance_mm": max(distances)*1000.0,
        "min_signed_clearance_mm": min(signed)*1000.0 if signed else None,
        "negative_normal_samples": sum(1 for value in signed if value < -1e-6),
        "sample_count": len(distances),
    }


def main():
    opt = options()
    os.makedirs(opt.output_dir, exist_ok=True)
    clear()
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(opt.input_glb))
    body = choose_body()
    base, source_faces = mesh_world_data(body)
    zs = [p.z for p in base]
    zmin, zmax = min(zs), max(zs)
    width = max(abs(p.x) for p in base)
    offset = opt.offset_mm/1000.0

    pattern_faces, pmin, pmax, pwidth = pattern_triangles(base, source_faces)
    pattern_tris = valid_triangles(base, pattern_faces)
    body_tris = valid_triangles(base, source_faces)
    rejected = sum(max(0, len(face)-2) for face in pattern_faces)-len(pattern_tris)
    if len(pattern_tris) < 80 or len(body_tris) < 1000:
        raise RuntimeError("Too few valid pattern/body triangles")
    used = sorted({i for tri in pattern_tris for i in tri})
    remap = {old:new for new,old in enumerate(used)}
    local_faces = [tuple(remap[i] for i in tri) for tri in pattern_tris]
    base_normals = vertex_normals(base, body_tris)
    extracted = [base[i]+base_normals[i]*offset for i in used]
    bound, binding_rows, bind_error = build_binding(base, body_tris, used, offset)
    bound_normals = [Vector(row["normal"]) for row in binding_rows]

    collection = bpy.data.collections.new("Wren briefs fitting research")
    bpy.context.scene.collection.children.link(collection)
    cloth = make_material("Briefs fabric prototype", (0.18,0.24,0.34))
    seam_mat = make_material("Briefs seam piping", (0.72,0.68,0.58))
    a = create_mesh_object("SurfaceDerivedBriefs", extracted, local_faces, collection, cloth)
    b = create_mesh_object("BarycentricBriefs", bound, local_faces, collection, cloth)
    add_garment_finish(a)
    add_garment_finish(b)
    edge_count_a, path_count_a, seam_a = add_seam_curves(a, "SurfaceDerivedBriefs_CutEdgePiping", collection, seam_mat)
    edge_count_b, path_count_b, seam_b = add_seam_curves(b, "BarycentricBriefs_CutEdgePiping", collection, seam_mat)
    body.hide_render = True
    body.hide_viewport = True
    export_objects([a,seam_a], os.path.join(opt.output_dir,"surface_derived_briefs.glb"))
    export_objects([b,seam_b], os.path.join(opt.output_dir,"barycentric_briefs.glb"))
    if not opt.skip_previews:
        render_previews(body, (
        ("surface_derived", a, seam_a),
        ("barycentric", b, seam_b),
    ), opt.output_dir, extracted)

    scenarios = {}
    for scenario in ("waist_plus_8","hips_plus_10","thighs_plus_12","combined"):
        deformed = morph_vertices(base, zmin, zmax, width, scenario)
        deformed_normals = vertex_normals(deformed, body_tris)
        surface_patch = [deformed[i]+deformed_normals[i]*offset for i in used]
        bound_patch = []
        bound_patch_normals = []
        for row in binding_rows:
            i0,i1,i2 = row["triangle"]
            w0,w1,w2 = row["weights"]
            p0,p1,p2 = deformed[i0],deformed[i1],deformed[i2]
            n = deformed_normals[i0]*w0+deformed_normals[i1]*w1+deformed_normals[i2]*w2
            if n.length_squared < 1e-16:
                n = (p1-p0).cross(p2-p0)
            n.normalize()
            bound_patch.append(p0*w0+p1*w1+p2*w2+n*offset)
            bound_patch_normals.append(n.copy())
        scenarios[scenario] = {
            "surface_extraction": evaluate_clearance(surface_patch,deformed,body_tris,[deformed_normals[i] for i in used]),
            "barycentric_binding": evaluate_clearance(bound_patch,deformed,body_tris,bound_patch_normals),
            "surface_patch_vertices": len(surface_patch),
            "barycentric_patch_vertices": len(bound_patch),
        }

    report = {
        "input": os.path.basename(opt.input_glb),
        "body_mesh": body.name,
        "source_body_vertices": len(base),
        "source_body_faces": len(source_faces),
        "briefs_pattern": {
            "triangles":len(local_faces),
            "vertices":len(used),
            "boundary_edges":edge_count_a,
            "boundary_paths":path_count_a,
            "degenerate_triangles_rejected":rejected,
            "design":"surface-derived briefs envelope with explicit waistband/leg-opening silhouette; edge piping and prototype thickness",
            "limitations":"not yet a sewn fabric pattern, cloth simulation, skin-hide mask, or animation test"
        },
        "neutral_pose": {
            "normal_offset_mm":opt.offset_mm,
            "barycentric_binding_records":len(binding_rows),
            "max_barycentric_round_trip_error_mm":bind_error*1000.0,
            "all_weights_finite":all(all(math.isfinite(x) for x in row["weights"]) for row in binding_rows),
            "surface_extraction_clearance":evaluate_clearance(extracted,base,body_tris,[base_normals[i] for i in used]),
            "barycentric_clearance":evaluate_clearance(bound,base,body_tris,bound_normals)
        },
        "controlled_body_shape_tests":scenarios,
        "morph_method":"repeatable geometric waist/hip/thigh shape deltas applied to the actual accepted Wren mesh; these are stress-test morphs, not authored Ara morph presets",
        "scope":"research prototype only; no runtime or accepted companion asset modified"
    }
    with open(os.path.join(opt.output_dir,"comparison.json"),"w") as f:
        json.dump(report,f,indent=2)
    print("WREN_GARMENT_MORPH_COMPARISON_OK",json.dumps(report))


if __name__ == "__main__":
    main()
