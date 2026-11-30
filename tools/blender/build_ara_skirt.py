#!/usr/bin/env python3
"""Build a skinned Ara female skirt with the pinned upstream sewing workflow."""
import argparse
import json
import os
import sys
import bpy


def options():
    raw = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--input-glb", required=True)
    parser.add_argument("--addon-root", required=True)
    parser.add_argument("--output-glb", required=True)
    parser.add_argument("--report", required=True)
    return parser.parse_args(raw)


def require_finished(result, label):
    if "FINISHED" not in result:
        raise RuntimeError("%s did not finish: %s" % (label, result))


def main():
    opt = options()
    os.makedirs(os.path.dirname(os.path.abspath(opt.output_glb)), exist_ok=True)
    os.makedirs(os.path.dirname(os.path.abspath(opt.report)), exist_ok=True)
    sys.path.insert(0, os.path.abspath(opt.addon_root))
    bpy.ops.wm.read_homefile(use_empty=True)
    bpy.ops.preferences.addon_enable(module="clothing_design")
    from clothing_design import avatar, build, sim

    bpy.ops.import_scene.gltf(filepath=os.path.abspath(opt.input_glb))
    scene = bpy.context.scene
    meshes = [obj for obj in scene.objects if obj.type == "MESH" and len(obj.data.vertices) > 1000]
    armatures = [obj for obj in scene.objects if obj.type == "ARMATURE"]
    if not meshes or not armatures:
        raise RuntimeError("Canonical Ara female GLB must contain a substantial body mesh and armature")
    body = max(meshes, key=lambda obj: len(obj.data.polygons))
    scene.cd.avatar = body
    scene.cd.facing = avatar.auto_facing(bpy.context, body)
    scene.cd.figure = "WOMAN"
    scene.cd.fabric = "SOFT"
    scene.cd.quality = 16
    scene.cd.coll_distance = 0.002
    scene.cd.stitch_frames = 35
    scene.cd.settle_frames = 70
    scene.cd.keep_off_body = True

    measured = avatar.measure(bpy.context, body, force=True)
    if not measured:
        raise RuntimeError("Upstream avatar.measure() could not measure canonical Ara female body")
    waist_height = avatar.z_of(measured, "waist")
    require_finished(
        bpy.ops.cd.add_garment(preset="SKIRT", fit=0.10, name="AraProceduralSkirt"),
        "add skirt pattern",
    )
    garment = build.garment_object(bpy.context, create=False)
    if garment is None or garment.type != "MESH" or not garment.data.vertices:
        raise RuntimeError("Upstream skirt pattern did not create a mesh")

    require_finished(bpy.ops.cd.sew(), "sew and drape skirt")
    late_welds, _ = sim.close_seams(bpy.context, garment)
    require_finished(bpy.ops.cd.finalize(), "finalize skirt")
    garment = build.garment_object(bpy.context, create=False) or garment
    armature_modifiers = [mod for mod in garment.modifiers if mod.type == "ARMATURE" and mod.object is not None]
    if not armature_modifiers:
        raise RuntimeError("Finalized skirt has no armature modifier; refusing to export an unskinned garment")
    bound_armature = armature_modifiers[0].object
    if bound_armature not in armatures:
        raise RuntimeError("Skirt was bound to an unexpected armature")

    bpy.ops.object.select_all(action="DESELECT")
    garment.select_set(True)
    bound_armature.select_set(True)
    bpy.context.view_layer.objects.active = bound_armature
    bpy.ops.export_scene.gltf(
        filepath=os.path.abspath(opt.output_glb),
        export_format="GLB",
        use_selection=True,
    )
    if not os.path.isfile(opt.output_glb) or os.path.getsize(opt.output_glb) < 1024:
        raise RuntimeError("Skirt GLB export is missing or unexpectedly small")

    report = {
        "method": "Clothing Design for Blender upstream SKIRT block",
        "body": body.name,
        "armature": bound_armature.name,
        "height_m": float(measured["height"]),
        "waist_height_m": float(waist_height),
        "garment": garment.name,
        "vertices": len(garment.data.vertices),
        "faces": len(garment.data.polygons),
        "late_welds": late_welds,
        "armature_modifier": True,
        "output_glb": os.path.basename(opt.output_glb),
        "length_parameter": "runtime length_mm scales the skinned mesh around the waist pivot",
    }
    with open(opt.report, "w", encoding="utf-8") as handle:
        json.dump(report, handle, indent=2)
    print("ARA_SKIRT_BUILD_OK", json.dumps(report))


if __name__ == "__main__":
    main()
