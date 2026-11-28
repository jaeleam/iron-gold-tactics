"""Put a Tripo build onto body D's skeleton.
Copies body D's glb (skeleton, skin, HeightNormalise root, idle/walk animations) and swaps in the new
mesh, aligned to D and skinned by copying D's weights from the nearest point on D's surface.
usage: python3 tools/art/body_double.py new_unrigged.glb out.glb [yaw_deg]   (BODY=other.glb to copy a different body)
yaw_deg turns the new mesh about Y so it faces D's way (-90 maps a +X-facing Tripo build to D's +Z).
"""
import sys, io, json, numpy as np, trimesh
from PIL import Image
from scipy.spatial import cKDTree
sys.path.insert(0, __import__('os').path.dirname(__file__))
from gl import GLB

import os
# the body to copy the skeleton, weights and animations from (default: the game's base body, body D with its height baked in)
DPATH = os.environ.get('BODY', os.path.join(os.path.dirname(__file__), '..', '..', 'assets', 'models', 'armour', 'base_body.glb'))
src, outp = sys.argv[1], sys.argv[2]
yaw = float(sys.argv[3]) if len(sys.argv) > 3 else -90.0

D = GLB(DPATH); dp = D.j['meshes'][0]['primitives'][0]
DP = D.acc(dp['attributes']['POSITION']); DF = D.acc(dp['indices']).reshape(-1, 3)
DJ = D.acc(dp['attributes']['JOINTS_0']).astype(int); DW = D.acc(dp['attributes']['WEIGHTS_0'])
NJ = len(D.j['skins'][0]['joints'])

M = GLB(src); mp = M.j['meshes'][0]['primitives'][0]
MP = M.acc(mp['attributes']['POSITION']); MN = M.acc(mp['attributes']['NORMAL'])
MUV = M.acc(mp['attributes']['TEXCOORD_0']); MF = M.acc(mp['indices']).reshape(-1, 3)

# 1. align: yaw, then scale and place by bounding box, then a few rounds of scaled ICP
a = np.radians(yaw); R = np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]])
X = MP @ R.T; N = MN @ R.T
s = (np.ptp(DP[:, 1])) / np.ptp(X[:, 1])
X = (X - [X[:, 0].mean(), X[:, 1].min(), X[:, 2].mean()]) * s + [DP[:, 0].mean(), DP[:, 1].min(), DP[:, 2].mean()]
tree = cKDTree(DP)
for it in range(15):
    d, i = tree.query(X); keep = d < np.percentile(d, 80)
    A, B = X[keep], DP[i[keep]]; ca, cb = A.mean(0), B.mean(0)
    U, S, Vt = np.linalg.svd((A - ca).T @ (B - cb)); Rr = (U @ Vt).T
    if np.linalg.det(Rr) < 0: Vt[-1] *= -1; Rr = (U @ Vt).T
    sc = S.sum() / ((A - ca) ** 2).sum()
    X = (X - ca) @ Rr.T * sc + cb; N = N @ Rr.T
X[:, 1] -= X[:, 1].min() - DP[:, 1].min()  # soles on the ground, like D
d, _ = tree.query(X)
print('fit: median %.4f  p95 %.4f  max %.4f (units, D height %.3f)' % (np.median(d), np.percentile(d, 95), d.max(), np.ptp(DP[:, 1])))

# 2. weights: dense per-vertex weights on D, barycentric at closest surface point
Wd = np.zeros((len(DP), NJ))
for k in range(4): np.add.at(Wd, (np.arange(len(DP)), DJ[:, k]), DW[:, k])
dm = trimesh.Trimesh(DP, DF, process=False)
cp, dist, tri = trimesh.proximity.closest_point(dm, X)
bc = trimesh.triangles.points_to_barycentric(dm.triangles[tri], cp)
W = np.einsum('vk,vkj->vj', bc, Wd[DF[tri]])
# loose clothing (sleeves, robes, fur hanging off the T-pose arms) sits far from the body; its nearest body point can be
# the wrong part (a hanging sleeve lands on the hip). For points over 2 cm out, blend toward the body point found with
# height counted at 30%, so whatever hangs below an arm follows the arm and a robe follows the leg it covers.
far = dist > 0.02
if far.any():
    sc = np.array([1.0, 0.3, 1.0]); dd, jj = cKDTree(DP * sc).query(X[far] * sc, k=6)
    ww = 1.0 / np.maximum(dd, 1e-6); ww /= ww.sum(1, keepdims=True)
    Wf = np.einsum('vk,vkj->vj', ww, Wd[jj])
    b = np.clip((dist[far] - 0.02) / 0.03, 0, 1)[:, None]
    W[far] = (1 - b) * W[far] + b * Wf
    print('loose points re-weighted: %d of %d' % (far.sum(), len(X)))
# smooth over the new mesh's welded neighbours so seams and stray points don't tear
mm = trimesh.Trimesh(X, MF, process=False); weld = trimesh.Trimesh(X, MF, process=True)
idx = cKDTree(weld.vertices).query(X)[1]
Ww = np.zeros((len(weld.vertices), NJ)); np.add.at(Ww, idx, W); cnt = np.bincount(idx, minlength=len(weld.vertices))[:, None]; Ww /= np.maximum(cnt, 1)
L = weld.vertex_neighbors
for it in range(3):
    Ww = 0.5 * Ww + 0.5 * np.array([Ww[n].mean(0) if n else Ww[v] for v, n in enumerate(L)])
W = Ww[idx]
top = np.argsort(-W, 1)[:, :4]; tw = np.take_along_axis(W, top, 1); tw /= tw.sum(1, keepdims=True)

# 3. write: D's json + new mesh + new material/textures (1K)
J = json.loads(json.dumps(D.j))
D.j = J
pr = J['meshes'][0]['primitives'][0]
pr['attributes'] = {
    'POSITION': D.add(X, 5126, 'VEC3', 34962), 'NORMAL': D.add(N / np.linalg.norm(N, axis=1, keepdims=True), 5126, 'VEC3', 34962),
    'TEXCOORD_0': D.add(MUV, 5126, 'VEC2', 34962), 'JOINTS_0': D.add(top, 5123, 'VEC4', 34962), 'WEIGHTS_0': D.add(tw, 5126, 'VEC4', 34962)}
pr['indices'] = D.add(MF.reshape(-1, 1), 5125, 'SCALAR', 34963)
pr.pop('targets', None)
# textures
def img_bytes(G, k):
    im = G.j['images'][k]; bv = G.j['bufferViews'][im['bufferView']]; o = bv.get('byteOffset', 0)
    return bytes(G.bin[o:o + bv['byteLength']]), im.get('mimeType')
mat = json.loads(json.dumps(M.j['materials'][mp['material']]))
J['images'] = []; J['textures'] = []; J['samplers'] = M.j.get('samplers', [{}])
remap = {}
def tex(ti):
    if ti in remap: return remap[ti]
    t = M.j['textures'][ti]; raw, mime = img_bytes(M, t['source'])
    im = Image.open(io.BytesIO(raw)); im = im.resize((1024, 1024), Image.LANCZOS)
    b = io.BytesIO(); im.convert('RGB').save(b, 'JPEG', quality=92); b = b.getvalue()
    while len(D.bin) % 4: D.bin += b'\0'
    J['bufferViews'].append({'buffer': 0, 'byteOffset': len(D.bin), 'byteLength': len(b)}); D.bin += b
    J['images'].append({'bufferView': len(J['bufferViews']) - 1, 'mimeType': 'image/jpeg', 'name': M.j['images'][t['source']].get('name', 'img')})
    J['textures'].append({'source': len(J['images']) - 1, **({'sampler': t['sampler']} if 'sampler' in t else {})})
    remap[ti] = len(J['textures']) - 1; return remap[ti]
def walk(o):
    if isinstance(o, dict):
        for k, v in o.items():
            if isinstance(v, dict) and 'index' in v and k.lower().endswith('texture'): v['index'] = tex(v['index'])
            else: walk(v)
    elif isinstance(o, list):
        for v in o: walk(v)
walk(mat)
J['materials'] = [mat]; pr['material'] = 0
J.pop('extensionsUsed', None) if not any('extensions' in m for m in J['materials']) else None
# 4. compact: keep only buffer views still referenced (drops D's old mesh and textures)
used = set()
for m in J['meshes']:
    for p in m['primitives']:
        used |= set(p['attributes'].values()); used.add(p['indices'])
for sk in J['skins']:
    if 'inverseBindMatrices' in sk: used.add(sk['inverseBindMatrices'])
for an in J.get('animations', []):
    for sm in an['samplers']: used |= {sm['input'], sm['output']}
amap = {}; acc = []; bvs = []; newbin = bytearray(); bvmap = {}
def copy_bv(k):
    if k in bvmap: return bvmap[k]
    bv = dict(J['bufferViews'][k]); o = bv.get('byteOffset', 0); data = bytes(D.bin[o:o + bv['byteLength']])
    while len(newbin) % 4: newbin.extend(b'\0')
    bv['byteOffset'] = len(newbin); newbin.extend(data); bvs.append(bv); bvmap[k] = len(bvs) - 1; return bvmap[k]
for k in sorted(used):
    a = dict(J['accessors'][k]); a['bufferView'] = copy_bv(a['bufferView']); acc.append(a); amap[k] = len(acc) - 1
for im in J['images']: im['bufferView'] = copy_bv(im['bufferView'])
for m in J['meshes']:
    for p in m['primitives']:
        p['attributes'] = {k: amap[v] for k, v in p['attributes'].items()}; p['indices'] = amap[p['indices']]
for sk in J['skins']:
    if 'inverseBindMatrices' in sk: sk['inverseBindMatrices'] = amap[sk['inverseBindMatrices']]
for an in J.get('animations', []):
    for sm in an['samplers']: sm['input'] = amap[sm['input']]; sm['output'] = amap[sm['output']]
J['accessors'] = acc; J['bufferViews'] = bvs; D.bin = newbin
D.save(outp)
print('wrote', outp, len(newbin), 'bytes of data')
