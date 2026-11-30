#!/usr/bin/env python3
"""Build an independently designed, panel-based Wren briefs prototype.

Research only. The accepted Wren body and runtime clothing assets are never edited.
The pattern is defined in 2D (front/back x-height panels plus a separate underside
gusset), clipped against continuous analytic boundaries, then projected to the body.
"""
import argparse
import json
import math
import os
import sys

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree


def args():
    raw = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--input-glb", required=True)
    p.add_argument("--output-dir", required=True)
    p.add_argument("--grid-mm", type=float, default=3.0)
    p.add_argument("--offset-mm", type=float, default=2.5)
    p.add_argument("--seam-allowance-mm", type=float, default=6.0)
    return p.parse_args(raw)


def world_mesh(obj):
    verts = [obj.matrix_world @ v.co for v in obj.data.vertices]
    faces = [tuple(p.vertices) for p in obj.data.polygons]
    return verts, faces


def triangulate(faces):
    out = []
    for face in faces:
        for k in range(1, len(face)-1):
            out.append((face[0], face[k], face[k+1]))
    return out


def normals(verts, tris):
    accum = [Vector((0, 0, 0)) for _ in verts]
    for tri in tris:
        a, b, c = (verts[i] for i in tri)
        n = (b-a).cross(c-a)
        for i in tri:
            accum[i] += n
    for n in accum:
        if n.length_squared:
            n.normalize()
    return accum


def clip_polygon(poly, scalar):
    """Clip a 2D polygon against scalar(point) >= 0; interpolate crossings."""
    if not poly:
        return []
    out = []
    prev = poly[-1]
    fp = scalar(prev)
    for cur in poly:
        fc = scalar(cur)
        if (fc >= 0) != (fp >= 0):
            t = fp / (fp-fc)
            out.append((prev[0] + t*(cur[0]-prev[0]),
                        prev[1] + t*(cur[1]-prev[1])))
        if fc >= 0:
            out.append(cur)
        prev, fp = cur, fc
    return out


def panel_curves(x, zmin, height, width, back=False):
    xn = abs(x)/max(width, 1e-8)
    waist = (0.665 if back else 0.650) - 0.022*math.exp(-((xn/0.085)**2))
    leg = (0.355 if back else 0.375) + 0.145*min(xn/0.34, 1.0)**1.65
    # The two independently designed panels have slightly different rise.
    return zmin + height*leg, zmin + height*waist


def panel_grid(name, back, zmin, height, width, grid, bvh, body_normals,
               center, offset, collection, material):
    side = width*0.34
    nx = max(2, int(math.ceil(2*side/grid)))
    nz = max(2, int(math.ceil(height*0.34/grid)))
    dx, dz = 2*side/nx, height*0.34/nz
    vertex_map, vertices, faces = {}, [], []

    def map_point(p):
        key = (round(p[0], 7), round(p[1], 7))
        if key in vertex_map:
            return vertex_map[key]
        # Wren's front is negative Y; back is positive Y.
        query = Vector((p[0], (-1 if not back else 1)*width*1.8, p[1]))
        loc, nrm, face_index, distance = bvh.find_nearest(query)
        if loc is None:
            raise RuntimeError(f"{name}: cannot project pattern point {p}")
        # Use the actual local body normal at the nearest point.
        outward = nrm.normalized()
        if outward.dot(loc-center) < 0:
            outward.negate()
        point = loc + outward*offset
        vertex_map[key] = len(vertices)
        vertices.append(point)
        return vertex_map[key]

    for ix in range(nx):
        x0, x1 = -side+ix*dx, -side+(ix+1)*dx
        for iz in range(nz):
            z0, z1 = zmin+height*0.31+iz*dz, zmin+height*0.31+(iz+1)*dz
            poly = [(x0,z0),(x1,z0),(x1,z1),(x0,z1)]
            poly = clip_polygon(poly, lambda p: p[1]-panel_curves(p[0],zmin,height,width,back)[0])
            poly = clip_polygon(poly, lambda p: panel_curves(p[0],zmin,height,width,back)[1]-p[1])
            if len(poly) < 3:
                continue
            ids = [map_point(p) for p in poly]
            for j in range(1, len(ids)-1):
                faces.append((ids[0], ids[j], ids[j+1]))

    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in vertices], [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    obj.data.materials.append(material)
    for face in obj.data.polygons:
        face.use_smooth = True
    return obj, len(vertices), len(faces)


def gusset_panel(name, verts, faces, body_normals, zmin, height, width,
                 center, offset, collection, material, grid):
    """A distinct diamond-ended underside panel, projected onto downward-facing skin."""
    tri = triangulate(faces)
    underside = [t for t in tri if (body_normals[t[0]].z +
                                     body_normals[t[1]].z +
                                     body_normals[t[2]].z) / 3.0 < -0.12]
    if len(underside) < 20:
        raise RuntimeError("Could not identify enough underside body triangles for gusset")
    bvh = BVHTree.FromPolygons(verts, underside, all_triangles=True)
    # Pattern coordinates are x/y; the ends tuck under the front and rear panels.
    xhalf = width*0.105
    yfront = min(v.y for v in verts) + width*0.43
    yback = max(v.y for v in verts) - width*0.43
    if yback <= yfront:
        yfront, yback = -width*0.16, width*0.16
    ny = max(4, int(math.ceil((yback-yfront)/grid)))
    nx = max(4, int(math.ceil(2*xhalf/grid)))
    dx, dy = 2*xhalf/nx, (yback-yfront)/ny
    points, point_ids, out_faces = [], {}, []

    def inside(x, y):
        t = (y-yfront)/max(yback-yfront, 1e-6)
        half = xhalf*(0.25+0.75*math.sin(math.pi*t)**0.65)
        return abs(x) <= half

    def project(x, y):
        key = (round(x,7),round(y,7))
        if key in point_ids:
            return point_ids[key]
        query = Vector((x,y,zmin+height*0.34))
        loc,nrm,fi,dist = bvh.find_nearest(query)
        if loc is None:
            raise RuntimeError("Could not project gusset point")
        point_ids[key] = len(points)
        outward=nrm.normalized()
        if outward.dot(loc-center) < 0:
            outward.negate()
        points.append(loc+outward*offset)
        return point_ids[key]

    for ix in range(nx):
        for iy in range(ny):
            x0,x1 = -xhalf+ix*dx, -xhalf+(ix+1)*dx
            y0,y1 = yfront+iy*dy, yfront+(iy+1)*dy
            corners=[(x0,y0),(x1,y0),(x1,y1),(x0,y1)]
            # Clip each cell against the smooth tapered gusset envelope.
            poly=[]
            for a,b in zip(corners,corners[1:]+corners[:1]):
                ia,ib=inside(*a),inside(*b)
                if ia: poly.append(a)
                if ia != ib:
                    lo,hi=0.0,1.0
                    for _ in range(18):
                        mid=(lo+hi)*0.5
                        q=(a[0]+(b[0]-a[0])*mid,a[1]+(b[1]-a[1])*mid)
                        if inside(*q)==ia: lo=mid
                        else: hi=mid
                    t=(lo+hi)*0.5
                    poly.append((a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t))
            if len(poly)<3: continue
            ids=[project(*p) for p in poly]
            for j in range(1,len(ids)-1):
                out_faces.append((ids[0],ids[j],ids[j+1]))

    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in points],[],out_faces)
    mesh.update()
    obj=bpy.data.objects.new(name,mesh)
    collection.objects.link(obj)
    obj.data.materials.append(material)
    for f in obj.data.polygons: f.use_smooth=True
    return obj,len(points),len(out_faces)


def boundary_curves(obj, name, collection, material):
    edge_count={}
    for poly in obj.data.polygons:
        ids=list(poly.vertices)
        for i in range(len(ids)):
            e=tuple(sorted((ids[i],ids[(i+1)%len(ids)])))
            edge_count[e]=edge_count.get(e,0)+1
    edges={e for e,c in edge_count.items() if c==1}
    adj={}
    for a,b in edges:
        adj.setdefault(a,set()).add(b); adj.setdefault(b,set()).add(a)
    curve=bpy.data.curves.new(name,"CURVE")
    curve.dimensions="3D"; curve.bevel_depth=0.00065; curve.bevel_resolution=3
    remaining=set(edges); paths=0
    while remaining:
        edge=min(remaining); start=edge[0]; current=start; path=[start]
        while True:
            options=sorted(n for n in adj.get(current,()) if tuple(sorted((current,n))) in remaining)
            if not options: break
            nxt=options[0]; remaining.remove(tuple(sorted((current,nxt))))
            path.append(nxt); current=nxt
            if current==start: break
        if len(path)>1:
            spline=curve.splines.new("POLY"); spline.points.add(len(path)-1)
            for i,vid in enumerate(path):
                p=obj.data.vertices[vid].co
                spline.points[i].co=(p.x,p.y,p.z,1)
            spline.use_cyclic_u=(path[0]==path[-1]); paths+=1
    seam=bpy.data.objects.new(name,curve); collection.objects.link(seam)
    seam.data.materials.append(material)
    return len(edges),paths,seam


def main():
    opt=args()
    os.makedirs(opt.output_dir,exist_ok=True)
    bpy.ops.object.select_all(action="SELECT"); bpy.ops.object.delete(use_global=False)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(opt.input_glb))
    meshes=[o for o in bpy.context.scene.objects if o.type=="MESH"]
    if not meshes: raise RuntimeError("No mesh in Wren GLB")
    body=max(meshes,key=lambda o:len(o.data.polygons))
    verts,source_faces=world_mesh(body)
    tris=triangulate(source_faces)
    nrm=normals(verts,tris)
    zmin=min(v.z for v in verts); zmax=max(v.z for v in verts)
    height=zmax-zmin; width=max(abs(v.x) for v in verts)
    center=sum(verts,Vector((0,0,0)))/len(verts)
    for i, normal in enumerate(nrm):
        if normal.length_squared and normal.dot(verts[i]-center) < 0:
            normal.negate()
    # Directional surface trees prevent front/back projections jumping across the body.
    front_tris=[t for t in tris if sum(nrm[i].y for i in t)/3 < -0.12]
    back_tris=[t for t in tris if sum(nrm[i].y for i in t)/3 > 0.12]
    if min(len(front_tris),len(back_tris))<100: raise RuntimeError("Insufficient front/back body surface")
    front_bvh=BVHTree.FromPolygons(verts,front_tris,all_triangles=True)
    back_bvh=BVHTree.FromPolygons(verts,back_tris,all_triangles=True)
    collection=bpy.data.collections.new("Wren authored panel briefs research")
    bpy.context.scene.collection.children.link(collection)
    fabric=bpy.data.materials.new("Panel fabric prototype")
    fabric.diffuse_color=(0.16,0.22,0.32,1)
    seam_mat=bpy.data.materials.new("Panel seam prototype")
    seam_mat.diffuse_color=(0.78,0.70,0.52,1)
    grid=opt.grid_mm/1000.0; offset=opt.offset_mm/1000.0
    panel_specs=[
        ("FrontPanel",False,front_bvh),
        ("BackPanel",True,back_bvh),
    ]
    objects=[]; report={"input":os.path.basename(opt.input_glb),"panels":{},
                        "grid_mm":opt.grid_mm,"surface_offset_mm":opt.offset_mm,
                        "seam_allowance_mm":opt.seam_allowance_mm}
    for name,is_back,bvh in panel_specs:
        obj,nv,nf=panel_grid(name,is_back,zmin,height,width,grid,bvh,nrm,
                             center,offset,collection,fabric)
        objects.append(obj)
        edge_count,path_count,seam=boundary_curves(obj,name+"Cutline",collection,seam_mat)
        objects.append(seam)
        report["panels"][name]={"vertices":nv,"triangles":nf,
                                "cutline_edges":edge_count,"cutline_paths":path_count}
    gusset,gv,gf=gusset_panel("GussetPanel",verts,source_faces,nrm,zmin,height,width,
                              center,offset,collection,fabric,grid)
    objects.append(gusset)
    ge,gp,gseam=boundary_curves(gusset,"GussetCutline",collection,seam_mat)
    objects.append(gseam)
    report["panels"]["GussetPanel"]={"vertices":gv,"triangles":gf,
                                      "cutline_edges":ge,"cutline_paths":gp}
    # Export only the garment panels and their separate cutline/stitch-guide curves.
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects: obj.select_set(True)
    bpy.context.view_layer.objects.active=objects[0]
    out=os.path.join(opt.output_dir,"wren_panel_briefs_prototype.glb")
    bpy.ops.export_scene.gltf(filepath=out,export_format="GLB",use_selection=True)
    def bounds(obj):
        coords=[obj.matrix_world @ v.co for v in obj.data.vertices]
        return {"min":[min(p[i] for p in coords) for i in range(3)],
                "max":[max(p[i] for p in coords) for i in range(3)]}
    report["coordinate_diagnostics"]={
        "blender_space":"Z-up after glTF import axis conversion",
        "body_bounds":bounds(body),
        "body_center":[center.x,center.y,center.z],
        "front_surface_triangle_count":len(front_tris),
        "back_surface_triangle_count":len(back_tris),
        "front_panel_bounds":bounds(objects[0]),
        "back_panel_bounds":bounds(objects[2]),
        "gusset_bounds":bounds(gusset)
    }
    report["design"]="Independent front/back panels clipped to continuous waist and leg-opening curves, plus a separate underside gusset"
    report["construction_notes"]=[
        "Panel boundaries are generated from analytic curves and clipped per grid cell, not selected from body face centroids.",
        "Front, back, and gusset are separate mesh objects with independent cutline curves.",
        "Seam allowance is a documented 2D pattern allowance, not yet a sewn folded edge or simulated fabric.",
        "Projection is a surface-fit prototype; actual Ara morphs, skin masks, animation, and cloth dynamics remain unvalidated."
    ]
    report["scope"]="research only; accepted Wren GLB, runtime equipment, bikini top, briefs, and piercing unchanged"
    with open(os.path.join(opt.output_dir,"panel_pattern_report.json"),"w") as f:
        json.dump(report,f,indent=2)
    print("WREN_PANEL_PATTERN_OK",json.dumps(report))


if __name__=="__main__":
    main()
