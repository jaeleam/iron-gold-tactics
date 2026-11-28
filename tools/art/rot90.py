import bpy,sys,math
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=sys.argv[1])
for o in bpy.context.scene.objects:
    if o.parent is None: o.rotation_mode='XYZ'; o.rotation_euler.z += math.radians(90)
bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.transform_apply(rotation=True)
bpy.ops.export_scene.gltf(filepath=sys.argv[1], export_format='GLB')
m=[o for o in bpy.context.scene.objects if o.type=='MESH'][0]; print('ROT', sys.argv[1], round(m.dimensions.x,2), round(m.dimensions.y,2))
