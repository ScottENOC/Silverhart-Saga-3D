#!/usr/bin/env python3
"""Run the upstream Clothing Design for Blender workflow on Wren.

Research-only: imports the pinned third-party add-on, measures the accepted Wren
body, drafts a skirt using its own parametric block, sews/drapes it with its
Blender cloth solver, finalises it, and produces visual review renders + GLB.
No game assets are overwritten.
"""
import argparse
import json
import math
import os
import sys
import time

import bpy
from mathutils import Vector


def options():
    raw = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--input-glb", required=True)
    p.add_argument("--addon-root", required=True)
    p.add_argument("--output-dir", required=True)
    p.add_argument("--preset", default="SKIRT", choices=["SKIRT", "TANK", "TSHIRT"])
    return p.parse_args(raw)


def require_finished(result, label):
    if "FINISHED" not in result:
        raise RuntimeError("%s did not finish: %s" % (label, result))


def mesh_bounds(obj):
    pts = [obj.matrix_world @ v.co for v in obj.data.vertices]
    return {
        "min": [min(p[i] for p in pts) for i in range(3)],
        "max": [max(p[i] for p in pts) for i in range(3)],
    }


def make_camera(scene, name, yaw_deg, center, distance, ortho_scale):
    data = bpy.data.cameras.new(name)
    data.type = "ORTHO"
    data.ortho_scale = ortho_scale
    cam = bpy.data.objects.new(name, data)
    scene.collection.objects.link(cam)
    yaw = math.radians(yaw_deg)
    cam.location = center + Vector((math.sin(yaw), -math.cos(yaw), 0.0)) * distance
    cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    return cam


def setup_render(scene, output_dir, body, garment):
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 900
    scene.render.resolution_y = 1200
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.film_transparent = False
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "AgX"
    world = bpy.data.worlds.new("Wren Review World")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.055, 0.065, 0.085, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.8
    scene.world = world

    for name, location, energy, size in [
        ("Key", ( -3.5, -4.0, 3.2), 850, 4.0),
        ("Fill", (  3.0, -2.0, 2.0), 500, 3.0),
        ("Rim",  (  0.0,  3.0, 2.8), 950, 3.0),
    ]:
        light_data = bpy.data.lights.new(name, "AREA")
        light_data.energy = energy
        light_data.shape = "DISK"
        light_data.size = size
        light = bpy.data.objects.new(name, light_data)
        scene.collection.objects.link(light)
        light.location = location
        light.rotation_euler = (Vector((0, 0, 0.9)) - light.location).to_track_quat("-Z", "Y").to_euler()

    # Use the add-on's own garment material; make it legible without changing geometry.
    for obj in (body, garment):
        if obj and obj.type == "MESH":
            for mat in obj.data.materials:
                if mat and mat.use_nodes:
                    for node in mat.node_tree.nodes:
                        if node.type == "BSDF_PRINCIPLED":
                            node.inputs["Roughness"].default_value = 0.78

    b = mesh_bounds(body)
    z0, z1 = b["min"][2], b["max"][2]
    center = Vector(((b["min"][0]+b["max"][0])*0.5,
                     (b["min"][1]+b["max"][1])*0.5,
                     (z0+z1)*0.5))
    height = z1-z0
    for name, yaw in [("front", 0), ("three_quarter", 35), ("side", 90), ("back", 180)]:
        # Remove previous camera so scene.camera is unambiguous.
        for old in [o for o in scene.objects if o.type == "CAMERA"]:
            bpy.data.objects.remove(old, do_unlink=True)
        cam = make_camera(scene, "ReviewCamera", yaw, center, max(3.5, height*2.5), height*1.12)
        scene.render.filepath = os.path.join(output_dir, "wren_" + name + ".png")
        bpy.ops.render.render(write_still=True)
        # Keep the datablock reference before removing the object; accessing
        # cam.data afterwards raises ReferenceError because cam is invalidated.
        camera_data = cam.data
        bpy.data.objects.remove(cam, do_unlink=True)
        bpy.data.cameras.remove(camera_data)


def main():
    opt = options()
    os.makedirs(opt.output_dir, exist_ok=True)
    addon_parent = os.path.abspath(opt.addon_root)
    sys.path.insert(0, addon_parent)

    bpy.ops.wm.read_homefile(use_empty=True)
    bpy.ops.preferences.addon_enable(module="clothing_design")
    from clothing_design import avatar, build, sim

    bpy.ops.import_scene.gltf(filepath=os.path.abspath(opt.input_glb))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH" and len(o.data.vertices) > 1000]
    if not meshes:
        raise RuntimeError("Wren GLB contains no substantial body mesh")
    body = max(meshes, key=lambda o: len(o.data.polygons))
    scene = bpy.context.scene
    scene.cd.avatar = body
    try:
        scene.cd.facing = avatar.auto_facing(bpy.context, body)
    except Exception as exc:
        print("AUTO_FACING_WARNING", repr(exc))
        scene.cd.facing = "-Y"
    scene.cd.figure = "WOMAN"
    scene.cd.fabric = "SOFT"
    scene.cd.quality = 16
    scene.cd.coll_distance = 0.002
    scene.cd.stitch_frames = 35
    scene.cd.settle_frames = 70
    scene.cd.keep_off_body = True

    measured = avatar.measure(bpy.context, body, force=True)
    if not measured:
        raise RuntimeError("Upstream avatar.measure() could not measure Wren")
    landmarks = {
        key: round(avatar.z_of(measured, key), 5)
        for key in ("crotch", "hip", "waist", "chest", "shoulder")
    }
    girths = {
        key: round(avatar.girth_at(measured, avatar.z_of(measured, key)), 5)
        for key in ("hip", "waist", "chest")
    }
    print("WREN_MEASUREMENTS", json.dumps({
        "height_m": measured["height"],
        "figure_auto": measured.get("figure_auto"),
        "landmarks_m": landmarks,
        "girths_m": girths,
        "facing": scene.cd.facing,
    }))

    require_finished(
        bpy.ops.cd.add_garment(preset=opt.preset, fit=0.10, name="WrenResearch" + opt.preset.title()),
        "add garment",
    )
    garment = build.garment_object(bpy.context, create=False)
    if garment is None or not garment.data or len(garment.data.vertices) == 0:
        raise RuntimeError("Upstream pattern block did not create a garment mesh")

    started = time.time()
    require_finished(bpy.ops.cd.sew(), "sew and drape")
    # The add-on's own test suite calls close_seams after sew to weld any remaining
    # paired vertices before assessing the resulting surface.
    late_welds, _ = sim.close_seams(bpy.context, garment)
    require_finished(bpy.ops.cd.finalize(), "finalize garment")
    garment = build.garment_object(bpy.context, create=False) or garment
    elapsed = time.time() - started

    # Re-evaluate the finalized mesh against the same body BVH and report signed penetration.
    bvh = avatar.body_bvh(bpy.context)
    dg = bpy.context.evaluated_depsgraph_get()
    evaluated = garment.evaluated_get(dg)
    coords = [evaluated.matrix_world @ v.co for v in evaluated.data.vertices]
    penetrating = 0
    max_penetration = 0.0
    for point in coords:
        loc, normal, _, _ = bvh.find_nearest(point)
        if loc is not None:
            signed = (point - loc).dot(normal)
            if signed < -0.004:
                penetrating += 1
                max_penetration = max(max_penetration, -signed)

    # Render actual output from the same upstream-generated and simulated garment.
    setup_render(scene, opt.output_dir, body, garment)

    # Export only the finalized garment, never the avatar or production files.
    bpy.ops.object.select_all(action="DESELECT")
    garment.select_set(True)
    bpy.context.view_layer.objects.active = garment
    glb = os.path.join(opt.output_dir, "wren_upstream_" + opt.preset.lower() + "_prototype.glb")
    bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", use_selection=True)

    report = {
        "method": "Clothing Design for Blender (upstream add-on; pinned by workflow)",
        "preset": opt.preset,
        "body": body.name,
        "body_bounds": mesh_bounds(body),
        "measurements": {
            "height_m": measured["height"],
            "figure_auto": measured.get("figure_auto"),
            "landmarks_m": landmarks,
            "girths_m": girths,
            "facing": scene.cd.facing,
        },
        "garment": garment.name,
        "garment_vertices": len(garment.data.vertices),
        "garment_faces": len(garment.data.polygons),
        "garment_bounds": mesh_bounds(garment),
        "late_welds": late_welds,
        "simulation_seconds": round(elapsed, 2),
        "penetration_over_4mm": penetrating,
        "evaluated_vertices": len(coords),
        "max_penetration_m": round(max_penetration, 6),
        "outputs": [
            "wren_front.png", "wren_three_quarter.png", "wren_side.png",
            "wren_back.png", os.path.basename(glb)
        ],
        "scope": "research artifact only; no game body, equipment catalogue, runtime attachment, bikini, briefs or piercing changed",
    }
    with open(os.path.join(opt.output_dir, "wren_clothing_design_report.json"), "w") as f:
        json.dump(report, f, indent=2)
    print("WREN_UPSTREAM_CLOTHING_DESIGN_OK", json.dumps(report))
    if penetrating > len(coords) * 0.02:
        raise RuntimeError("Penetration gate failed: %d/%d vertices are >4mm inside body" % (penetrating, len(coords)))


if __name__ == "__main__":
    main()
