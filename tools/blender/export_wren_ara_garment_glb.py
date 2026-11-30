#!/usr/bin/env python3
"""Export an Ara garment as a standalone GLB, without copying or modifying Wren."""
import argparse
import json
import os
import sys
from pathlib import Path
import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from attach_wren_ara_bikini import parse_obj, read_mtl, blender_material, sha256, clear_scene

def main():
    p = argparse.ArgumentParser()
    p.add_argument("--accepted-wren-glb", required=True)
    p.add_argument("--garment-obj", required=True)
    p.add_argument("--generation-report", required=True)
    p.add_argument("--output-glb", required=True)
    p.add_argument("--report", required=True)
    opt = p.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    body_path = os.path.abspath(opt.accepted_wren_glb)
    obj_path = os.path.abspath(opt.garment_obj)
    out_path = os.path.abspath(opt.output_glb)
    with open(opt.generation_report, "r", encoding="utf-8") as f:
        generation = json.load(f)
    expected_source = "accepted %s GLB geometry" % generation.get("characterName", "")
    if generation.get("bodySource") != expected_source:
        raise RuntimeError("Garment was not generated against the named accepted character geometry")
    if generation.get("bodySurfaceSha256") != sha256(body_path):
        raise RuntimeError("Garment fit does not match the supplied accepted Wren GLB")
    if generation.get("includedPiercingObjects") and generation.get("piercingGeometryUsedDuringGeneration") is not True:
        raise RuntimeError("Available piercing geometry was not included in garment fitting")
    clear_scene()
    vertices, uvs, faces, face_uvs, face_materials = parse_obj(obj_path)
    specs = read_mtl(os.path.splitext(obj_path)[0] + ".mtl")
    mats = {name: blender_material(spec, os.path.dirname(obj_path)) for name, spec in specs.items()}
    mesh = bpy.data.meshes.new("Ara_Bikini_Mesh")
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    garment = bpy.data.objects.new("Ara_Bikini", mesh)
    bpy.context.scene.collection.objects.link(garment)
    for mat in mats.values():
        mesh.materials.append(mat)
    material_index = {name: i for i, name in enumerate(mats)}
    uv_layer = mesh.uv_layers.new(name="AraUV")
    for poly, uv_indices, mat_name in zip(mesh.polygons, face_uvs, face_materials):
        if mat_name not in material_index:
            raise RuntimeError("Missing Ara material: " + str(mat_name))
        poly.material_index = material_index[mat_name]
        for loop_index, uv_index in zip(poly.loop_indices, uv_indices):
            if uv_index >= 0:
                uv_layer.data[loop_index].uv = uvs[uv_index]
        poly.use_smooth = True
    bpy.ops.object.select_all(action="DESELECT")
    garment.select_set(True)
    bpy.context.view_layer.objects.active = garment
    Path(out_path).parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out_path, export_format="GLB", use_selection=True, export_animations=False)
    if not os.path.isfile(out_path) or os.path.getsize(out_path) < 1000:
        raise RuntimeError("Standalone garment GLB export failed")
    report = {
        "output_glb": out_path,
        "accepted_character": generation.get("characterName"),
        "accepted_character_sha256": sha256(body_path),
        "body_surface_sha256": generation["bodySurfaceSha256"],
        "selected_material": generation["selectedMaterial"],
        "selected_colour": generation["selectedColour"],
        "garment_vertex_count": len(vertices),
        "garment_face_count": len(faces),
        "garment_materials": sorted(mats),
        "standalone_garment_only": True,
        "body_mesh_included": False,
        "static_fit_preview_not_skinned": True,
        "piercing_geometry_used_during_generation": generation.get("piercingGeometryUsedDuringGeneration", False),
    }
    Path(opt.report).parent.mkdir(parents=True, exist_ok=True)
    Path(opt.report).write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print("ARA_STANDALONE_GARMENT_GLB_OK", json.dumps(report))

if __name__ == "__main__":
    main()
