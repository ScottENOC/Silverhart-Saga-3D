#!/usr/bin/env python3
"""Nix/Snik lower-body geometry diagnostics. Run with Blender --background --python."""
import argparse, json, os, sys
import bpy
from mathutils import Vector

HEIGHTS = {"nix_sharpear": 6.658, "snik_fangtooth": 6.121}
REGIONS = {
    "torso": (0.8, 0.25, 0.15, 1), "hip": (0.95, 0.65, 0.12, 1),
    "upperleg": (0.2, 0.65, 0.95, 1), "lowerleg": (0.25, 0.8, 0.35, 1),
    "foot": (0.7, 0.35, 0.9, 1), "other": (0.35, 0.38, 0.42, 1),
}
def parse():
    raw=sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
    p=argparse.ArgumentParser()
    p.add_argument("--input",required=True); p.add_argument("--output-dir",required=True)
    p.add_argument("--character",required=True); return p.parse_args(raw)
def material(name,color,wire=False):
    m=bpy.data.materials.new(name); m.diffuse_color=color; m.use_nodes=True
    bs=m.node_tree.nodes.get("Principled BSDF"); bs.inputs["Base Color"].default_value=color
    bs.inputs["Roughness"].default_value=.82
    return m
def aim(obj,target):
    obj.rotation_euler=(Vector(target)-obj.location).to_track_quat("-Z","Y").to_euler()
def setup_scene(target,scale,out):
    s=bpy.context.scene
    s.render.engine="BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items.keys() else "BLENDER_EEVEE"
    s.render.resolution_x=900; s.render.resolution_y=1100; s.render.resolution_percentage=100
    s.render.image_settings.file_format="PNG"; s.render.film_transparent=False
    s.view_settings.view_transform="Standard"
    world=bpy.data.worlds.new("DiagnosticWorld"); world.use_nodes=True
    world.node_tree.nodes["Background"].inputs["Color"].default_value=(.12,.13,.15,1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value=.7; s.world=world
    for name,loc,power,size in [("Key",(3,-4,4),1000,4),("Fill",(-3,-2,2),550,3),("Rim",(0,3,3),700,3)]:
        ld=bpy.data.lights.new(name,"AREA"); ld.energy=power; ld.shape="DISK"; ld.size=size
        ob=bpy.data.objects.new(name,ld); s.collection.objects.link(ob); ob.location=loc; aim(ob,target)
    cd=bpy.data.cameras.new("DiagnosticCamera"); cam=bpy.data.objects.new("DiagnosticCamera",cd); s.collection.objects.link(cam)
    cam.data.type="ORTHO"; cam.data.ortho_scale=scale; s.camera=cam
    return cam
def main():
    a=parse(); os.makedirs(a.output_dir,exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=os.path.abspath(a.input))
    scene=bpy.context.scene; meshes=[o for o in scene.objects if o.type=="MESH"]
    if not meshes: raise RuntimeError("GLB imported without mesh objects")
    # Use imported world bounds for camera framing; report original local Y for Ara's exact sampling heights.
    world_pts=[o.matrix_world @ v.co for o in meshes for v in o.data.vertices]
    lo=Vector(tuple(min(p[i] for p in world_pts) for i in range(3)))
    hi=Vector(tuple(max(p[i] for p in world_pts) for i in range(3)))
    centre=(lo+hi)*.5; height=hi.z-lo.z
    report={"character":a.character,"source_glb":a.input,"mesh_objects":[],"target_sampling_height_local_y":HEIGHTS[a.character],
            "semantic_groups":{},"cross_sections":[],"attempted_trouser_meshes":[]}
    region_mats={k:material("Region_"+k,v) for k,v in REGIONS.items()}
    wiremat=material("Wireframe",(0.025,.035,.045,1))
    for obj in meshes:
        group_names=[g.name for g in obj.vertex_groups]
        report["mesh_objects"].append({"name":obj.name,"vertices":len(obj.data.vertices),"faces":len(obj.data.polygons),
          "vertex_groups":group_names,"materials":[m.name if m else None for m in obj.data.materials]})
        for g in group_names:
            report["semantic_groups"][g]=report["semantic_groups"].get(g,0)+1
        # Per-face dominant semantic region, using vertex-group weights.
        obj.data.materials.clear()
        for key in REGIONS: obj.data.materials.append(region_mats[key])
        group_map={g.index:g.name.lower() for g in obj.vertex_groups}
        for poly in obj.data.polygons:
            totals={k:0.0 for k in REGIONS}
            for vi in poly.vertices:
                for gi,name in group_map.items():
                    try: w=obj.vertex_groups[gi].weight(vi)
                    except (RuntimeError,IndexError): continue
                    for key in ("torso","hip","upperleg","lowerleg","foot"):
                        if key in name: totals[key]+=w
            winner=max(totals,key=totals.get)
            if totals[winner] <= 0: winner="other"
            poly.material_index=list(REGIONS).index(winner)
        # Exact cross-section in the source mesh's local Y coordinates. Each
        # mesh edge crossing the requested height contributes a line segment.
        y=HEIGHTS[a.character]; segments=[]
        edge_set={tuple(sorted(e.vertices)) for e in obj.data.edges}
        for i,j in edge_set:
            p=obj.data.vertices[i].co; q=obj.data.vertices[j].co
            if (p.y-y)*(q.y-y)>0 or abs(p.y-q.y)<1e-10: continue
            t=(y-p.y)/(q.y-p.y)
            hit=p.lerp(q,t); segments.append(obj.matrix_world @ hit)
        report["cross_sections"].append({"mesh":obj.name,"height_local_y":y,"intersected_edges":len(segments)})
        if segments:
            # Connect the exact-height edge intersections into a contour.
            # This is a visual diagnostic of the actual mesh section, not a
            # guessed horizontal ring.
            segments.sort(key=lambda p: __import__("math").atan2((p-centre).y, (p-centre).x))
            curve=bpy.data.curves.new("Slice_"+obj.name,"CURVE"); curve.dimensions="3D"; curve.bevel_depth=.004; curve.bevel_resolution=2
            sp=curve.splines.new("POLY"); sp.points.add(len(segments)-1); sp.use_cyclic_u=True
            for index,point in enumerate(segments): sp.points[index].co=(*point,1)
            ob=bpy.data.objects.new("ExactSlice_"+obj.name,curve); scene.collection.objects.link(ob)
            ob.data.materials.append(material("Exact sampling plane",(1,.15,.025,1)))
        if any(x in obj.name.lower() for x in ("pant","trouser","fatigue")):
            report["attempted_trouser_meshes"].append({"name":obj.name,"vertices":len(obj.data.vertices),"faces":len(obj.data.polygons)})
    # Render full-body and focused lower-body front/side/rear, with semantic colors and slice overlay.
    cam=setup_scene(centre,max(height*1.18,1.0),os.path.join(a.output_dir,"full_body_front.png"))
    distance=max(height*3,3)
    views={"full_body_front":(centre+Vector((0,-distance,0)),centre,max(height*1.18,1.0)),
           "full_body_side":(centre+Vector((distance,0,0)),centre,max(height*1.18,1.0)),
           "full_body_rear":(centre+Vector((0,distance,0)),centre,max(height*1.18,1.0))}
    lower=Vector((centre.x,centre.y,lo.z+height*.32))
    views.update({"lower_body_front":(lower+Vector((0,-distance*.45,0)),lower,max(height*.48,.6)),
                  "lower_body_side":(lower+Vector((distance*.45,0,0)),lower,max(height*.48,.6)),
                  "lower_body_rear":(lower+Vector((0,distance*.45,0)),lower,max(height*.48,.6))})
    for name,(pos,target,scale) in views.items():
        cam.location=pos; aim(cam,target); cam.data.ortho_scale=scale
        scene.render.filepath=os.path.join(a.output_dir,name+".png"); bpy.ops.render.render(write_still=True)
        if not os.path.isfile(scene.render.filepath) or os.path.getsize(scene.render.filepath)<1000:
            raise RuntimeError("Failed to render "+name)
    # A separate topology image: wireframe overlay on all meshes.
    for obj in meshes:
        obj.show_wire=True; obj.show_all_edges=True
        obj.display_type="WIRE"
    cam.location=lower+Vector((0,-distance*.45,0)); aim(cam,lower); cam.data.ortho_scale=max(height*.48,.6)
    scene.render.filepath=os.path.join(a.output_dir,"lower_body_wireframe.png"); bpy.ops.render.render(write_still=True)
    report["attempted_trouser_geometry_status"]="present" if report["attempted_trouser_meshes"] else "not present in source GLB; bake-time generator output not yet exported"
    with open(os.path.join(a.output_dir,"geometry-report.json"),"w",encoding="utf-8") as f: json.dump(report,f,indent=2)
    print("NIX_SNI K_GEOMETRY_DIAGNOSTIC_OK",json.dumps({"character":a.character,"height":HEIGHTS[a.character],"meshes":len(meshes),"sections":report["cross_sections"],"trousers":report["attempted_trouser_geometry_status"]}))
if __name__=="__main__": main()
