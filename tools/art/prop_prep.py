"""Scale a Tripo prop to real size, put its base on the floor at the origin, cap triangles, export.
usage: python3 prop_prep.py in.glb out.glb axis size [max_tris]
axis: h = height, w = longest horizontal side. size in metres (Godot: Y up)."""
import bpy, sys, mathutils
src, dst, axis, size = sys.argv[1], sys.argv[2], sys.argv[3], float(sys.argv[4])
maxt = int(sys.argv[5]) if len(sys.argv) > 5 else 8000
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
bpy.context.view_layer.update()
pts = [o.matrix_world @ mathutils.Vector(c) for o in meshes for c in o.bound_box]
mn = mathutils.Vector([min(p[i] for p in pts) for i in range(3)]); mx = mathutils.Vector([max(p[i] for p in pts) for i in range(3)])
d = mx - mn  # Blender: Z up
cur = d.z if axis == 'h' else max(d.x, d.y)
s = size / cur
for o in meshes:
    o.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
if len(meshes) > 1: bpy.ops.object.join()
o = bpy.context.view_layer.objects.active
o.parent = None
o.matrix_world = mathutils.Matrix.Translation(-mathutils.Vector(((mn.x+mx.x)/2, (mn.y+mx.y)/2, mn.z))) @ o.matrix_world
o.matrix_world = mathutils.Matrix.Scale(s, 4) @ o.matrix_world
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
if tris > maxt:
    m = o.modifiers.new('dec', 'DECIMATE'); m.ratio = maxt / tris; bpy.ops.object.modifier_apply(modifier='dec')
for x in list(bpy.context.scene.objects):
    if x is not o: bpy.data.objects.remove(x)
bpy.ops.export_scene.gltf(filepath=dst, export_format='GLB', use_selection=False)
nd = [o.dimensions.x, o.dimensions.z, o.dimensions.y]
print('OUT %s tris %d -> %d size(w,h,d) %.2f %.2f %.2f' % (dst.split('/')[-1], tris, sum(len(p.vertices)-2 for p in o.data.polygons), *nd))
