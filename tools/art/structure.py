"""Builds the snap-together structure kit on a 2 m grid. Blender Z up -> glTF/Godot Y up.
Origin of every piece: floor level, centred on its grid cell(s). Walls run along X, front face toward -Y (Godot +Z)."""
import bpy, bmesh, math, random, os
from mathutils import Vector, noise
OUT='/home/claude/kit/out/structure/'; TEX='/home/claude/kit/out/textures/'
mats={}
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True); mats.clear()
def mat(name, tex=None, color=(0.3,0.3,0.3,1), metal=0.0, rough=0.9):
    if name in mats: return mats[name]
    m=bpy.data.materials.new(name); m.use_nodes=True; b=m.node_tree.nodes['Principled BSDF']
    b.inputs['Roughness'].default_value=rough; b.inputs['Metallic'].default_value=metal
    if tex:
        t=m.node_tree.nodes.new('ShaderNodeTexImage'); t.image=bpy.data.images.load(TEX+tex+'.jpg')
        m.node_tree.links.new(t.outputs['Color'], b.inputs['Base Color'])
    else: b.inputs['Base Color'].default_value=color
    mats[name]=m; return m
def box_uv(bm, scale):
    uv=bm.loops.layers.uv.verify()
    for f in bm.faces:
        n=f.normal; ax=max(range(3), key=lambda i: abs(n[i]))
        for l in f.loops:
            c=l.vert.co
            u,v = {0:(c.y,c.z),1:(c.x,c.z),2:(c.x,c.y)}[ax]
            if ax==0 and n[0]<0: u=-u
            if ax==1 and n[1]>0: u=-u
            l[uv].uv=(u/scale, v/scale)
def obj_from_bm(name, bm, material):
    me=bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); o=bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o); me.materials.append(material); return o
def cube(bm, x0,y0,z0, x1,y1,z1):
    r=bmesh.ops.create_cube(bm, size=1); vs=r['verts']
    for v in vs:
        v.co.x = x0 if v.co.x<0 else x1; v.co.y = y0 if v.co.y<0 else y1; v.co.z = z0 if v.co.z<0 else z1
    return vs
def export(name):
    bpy.ops.export_scene.gltf(filepath=OUT+name+'.glb', export_format='GLB'); print('built', name)

# floors: 2x2 m, 0.1 thick, top at z=0
for name, tex, sc in [('floor_stone_2m','stone_floor',4.0),('floor_mine_2m','mine_floor',2.0)]:
    reset(); bm=bmesh.new(); cube(bm,-1,-1,-0.1,1,1,0); box_uv(bm,sc); obj_from_bm(name,bm,mat(name,tex)); export(name)

# carved wall: 2 wide, 4 tall, 0.5 thick, centred on the grid line y=0
reset(); bm=bmesh.new(); cube(bm,-1,-0.25,0,1,0.25,4); box_uv(bm,4.0); obj_from_bm('wall_carved_2m',bm,mat('carved','carved_wall')); export('wall_carved_2m')

# rough rock wall: same footprint, front and back faces broken up with noise; side edges stay flat so pieces meet
def rock_block(bm, x0,y0,z0,x1,y1,z1, amp, seed, cuts=10, keep_bottom=True):
    vs=cube(bm,x0,y0,z0,x1,y1,z1)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=cuts, use_grid_fill=True)
    for v in bm.verts:
        edge = abs(v.co.x-x0)<1e-4 or abs(v.co.x-x1)<1e-4 or (keep_bottom and abs(v.co.z-z0)<1e-4)
        if edge: continue
        p=v.co*0.9+Vector((seed,seed*2,seed*3))
        d=noise.fractal(p,1.0,2.0,4)*amp
        if abs(v.co.y-y0)<1e-4: v.co.y -= abs(d)
        elif abs(v.co.y-y1)<1e-4: v.co.y += abs(d)
        if abs(v.co.z-z1)<1e-4: v.co.z += d*0.6
for i in range(2):
    reset(); bm=bmesh.new(); rock_block(bm,-1,-0.25,0,1,0.25,4,0.35,i*7.3,12); bm.normal_update(); box_uv(bm,3.0)
    o=obj_from_bm('wall_rock_2m_%s'%'ab'[i],bm,mat('rock','rough_rock')); export('wall_rock_2m_%s'%'ab'[i])

# boarded timber wall for the mine: planks between shoring frames
reset(); bm=bmesh.new(); cube(bm,-1,-0.06,0,1,0.06,2.2); box_uv(bm,2.0); obj_from_bm('wall_timber_2m',bm,mat('timber','timber')); export('wall_timber_2m')

# ledge: 2x2 footprint, 1 m high block for high ground; top uses floor texture, sides rock
for name, toptex, sc in [('ledge_stone_2m','stone_floor',4.0),('ledge_mine_2m','mine_floor',2.0)]:
    reset(); bm=bmesh.new(); rock_block(bm,-1,-1,-1.0,1,1,1.0-1.0,0.12,3.1,6); bm.normal_update()
    # flatten the top so units stand level
    for v in bm.verts:
        if v.co.z>-0.05: v.co.z=0.0
    for v in bm.verts: v.co.z += 1.0
    box_uv(bm,sc); bm.normal_update()
    me_mats=[mat('rock','rough_rock'), mat(name+'_top',toptex)]
    for f in bm.faces: f.material_index = 1 if f.normal.z>0.9 else 0
    me=bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); o=bpy.data.objects.new(name,me); bpy.context.scene.collection.objects.link(o)
    for m in me_mats: me.materials.append(m)
    export(name)

# stairs: 2 wide, climbs 1 m over 2 m (5 steps), from y=-1 (bottom) to y=+1 (top, meets a ledge)
reset(); bm=bmesh.new()
for s in range(5):
    cube(bm,-1,-1+s*0.4,0,1,1,(s+1)*0.2)
box_uv(bm,4.0); obj_from_bm('stairs_stone_2m',bm,mat('stairs','stone_floor')); export('stairs_stone_2m')

# rails: gauge 0.6 m, sleepers every 0.5 m

def rails(name, path):
    reset(); iron=mat('iron',None,(0.12,0.11,0.1,1),0.8,0.55); wood=mat('timber','timber'); bw=bmesh.new(); bi=bmesh.new()
    for i in range(len(path)-1):
        (x0,y0,a0),(x1,y1,a1)=path[i],path[i+1]
        for side in (-0.3,0.3):
            p0=Vector((x0,y0,0))+Vector((math.cos(a0),math.sin(a0),0))*side
            p1=Vector((x1,y1,0))+Vector((math.cos(a1),math.sin(a1),0))*side
            d=(p1-p0); L=d.length; ang=math.atan2(d.y,d.x)
            vs=cube(bi,-L/2-0.01,-0.03,0.08,L/2+0.01,0.03,0.16)
            for v in vs: v.co.rotate(__import__('mathutils').Euler((0,0,ang))); v.co += (p0+p1)/2
    for i in range(0,len(path)-1, max(1,(len(path)-1)//4 if len(path)>5 else 1)):
        pass
    step=0.5; acc=0.25; tot=0.0
    pts=[Vector((x,y,0)) for x,y,a in path]; angs=[a for x,y,a in path]
    for i in range(len(pts)-1):
        seg=(pts[i+1]-pts[i]).length
        while acc<=tot+seg:
            t=(acc-tot)/seg; c=pts[i].lerp(pts[i+1],t); a=angs[i]+(angs[i+1]-angs[i])*t
            vs=cube(bw,-0.5,-0.11,0,0.5,0.11,0.08)
            for v in vs: v.co.rotate(__import__('mathutils').Euler((0,0,a))); v.co+=c
            acc+=step
        tot+=seg
    box_uv(bw,1.0); box_uv(bi,1.0)
    obj_from_bm(name+'_sleepers',bw,wood); obj_from_bm(name+'_rails',bi,iron); export(name)
# straight: along X from -1 to +1. Rail cross-direction is the path angle + 90 deg, so angle stored = pi/2 for travel along X
rails('rails_straight_2m', [(-1+i*0.25,0,math.pi/2) for i in range(9)])
# curve: quarter circle radius 4 m (centre line), starting at (-1? ) -> from (0,-4)+centre... keep simple: centre at (0,4), from (0,0) heading +X to (4,4) heading +Y
R=4.0; pts=[]
for i in range(25):
    t=i/24*math.pi/2; x=R*math.sin(t); y=R-R*math.cos(t); pts.append((x,y,t+math.pi/2))
rails('rails_curve_r4', pts)
