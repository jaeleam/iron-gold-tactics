"""Check that a rigged glb uses the crew's skeleton before it goes in a final art request.
usage: python3 tools/art/check_skeleton.py model.glb [reference.glb]
Passes only if the skin has the same bone names and parent chain as the reference (bind pose is reported, not required)
(default: the game's base body). Exit code 1 on any mismatch, so it can gate a commit.
"""
import os, sys, numpy as np
sys.path.insert(0, os.path.dirname(__file__))
from gl import GLB
ref = sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(__file__), '..', '..', 'assets', 'models', 'armour', 'base_body.glb')
def skel(p):
    G = GLB(p); j = G.j
    if not j.get('skins'): return None, None, None
    sk = j['skins'][0]; names = [j['nodes'][x]['name'] for x in sk['joints']]
    par = {c: i for i, n in enumerate(j['nodes']) for c in n.get('children', [])}
    parents = {j['nodes'][x]['name']: (j['nodes'][par[x]]['name'] if x in par else None) for x in sk['joints']}
    ibm = {n: m for n, m in zip(names, G.acc(sk['inverseBindMatrices']))}
    return names, parents, ibm
a, ap, ai = skel(sys.argv[1]); b, bp, bi = skel(ref)
bad = []; note = []
if a is None: bad.append('no skin: the model is not rigged')
else:
    if len(a) != len(b): bad.append(f'{len(a)} bones, expected {len(b)}')
    miss = [n for n in b if n not in a]; extra = [n for n in a if n not in b]
    if miss: bad.append(f'missing bones: {miss[:8]}{" ..." if len(miss) > 8 else ""}')
    if extra: bad.append(f'unexpected bones: {extra[:8]}{" ..." if len(extra) > 8 else ""}')
    wrong = [n for n in b if n in ap and ap[n] != bp[n]]
    if wrong: bad.append(f'different parents: {wrong[:8]}')
    rot = [n for n in b if n in ai and np.abs(ai[n].reshape(4, 4)[:3, :3] - bi[n].reshape(4, 4)[:3, :3]).max() > 0.05]
    if rot: note.append(f'bind pose differs from the base body on {len(rot)} bones (expected for a differently shaped character; a body double should match)')
if bad:
    print('FAIL', sys.argv[1]); [print('  -', x) for x in bad]; sys.exit(1)
print('OK', sys.argv[1], f'{len(a)} bones, same names and parents as {os.path.basename(ref)}'); [print('  note:', x) for x in note]
