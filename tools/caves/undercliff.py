"""The Undercliff (Joe, 27 Nov): the open cavern between Lower Street and the Greystone Mine, the first place you
can roam. Shaped the way Iron & Gold's caves are (water-cut halls that widen and pinch, pillars, a pond), with no
roof, since it's seen from above. Mushrooms and iron to gather, and a nest of giant rats for the first fight.

Run:  python3 tools/caves/undercliff.py   (writes assets/caves/undercliff.bin/.json, /tmp/undercliff_plan.png)
"""
import math, os, sys, time
import numpy as np
sys.path.insert(0, os.path.dirname(__file__))
from cavekit import Cave, Shape, meander

T0 = time.time()
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "assets", "caves", "undercliff")
cave = Cave(lo=(-8, -8, -60), hi=(176, 14, 60), cell=1.0, seed=909)
cave.open_top = True
rng = np.random.default_rng(9)


def hall(c, rx, rz, amp=3.5, famp=0.35):
    """A room with walls that stand near upright, and a floor at 0."""
    cx, cz = c
    rmin = min(rx, rz)
    def fn(X, Y, Z, N):
        q = np.sqrt(((X - cx) / rx) ** 2 + ((Z - cz) / rz) ** 2)
        s = (q - 1.0) * rmin - 0.06 * np.clip(Y, 0.0, None) + amp * N
        return np.maximum(s, -Y + famp * N)
    w = max(rx, rz) + amp + 4
    return Shape(fn, (cx - w, -4, cz - w), (cx + w, 30, cz + w))


# the way in from Lower Street's gate, then three halls joined by a wandering gallery
cave.carve(cave.block(-8, 8, -3.5, 3.5, 6.0, 0.0, round=0.8, amp=0.4), k=1.0)
line = meander([(4, 0, 0), (30, 0, 2), (62, 0, 12), (92, 0, 4), (122, 0, -6), (152, 0, -6)], 7.0, 50.0, seed=4)
for i, (x, _, z) in enumerate(line):
    if i % 3 == 0:
        cave.carve(hall((x, z), 7.0 + 2.0 * math.sin(i * 0.37), 7.5), k=3.0)
for c, r in [((26, 0), (18, 15)),        # the Landing: mushrooms, the first iron
             ((68, 12), (24, 19)),       # the Rat Hall: the pond, the rats' nest
             ((116, -6), (21, 17))]:     # the Grove: giant mushrooms, the pillars, the mine's mouth beyond
    cave.carve(hall(c, r[0], r[1]), k=5.0)
cave.carve(cave.block(138, 172, -11, -1, 6.0, 0.0, round=1.0, amp=0.6), k=1.5)     # the mine's mouth, cut square, from the Grove
cave.carve(hall((142, -6), 9.0, 7.0), k=3.0)                                           # and the way from the Grove to it
# level the floor (soft unions sag it)
cave.fill(cave.block(-10, 180, -62, 62, -0.15, -8.0, round=0.4, top_amp=0.25), k=1.0)
# the pond in the Rat Hall
cave.carve(cave.blob((76, -1, 22), (9, 3, 6), p=2.4, floor=-2.5, amp=0.5), k=1.5)
cave.out["water"].append({"name": "pond", "c": [76, -0.6, 22], "r": [9.5, 6.5]})
# pillars and stalagmites
# (Joe, 27 Nov: the path ran straight into one) pillars stand well off the road: pushed aside if they'd crowd it
def road_z(x):
    return float(np.interp(x, [p[0] for p in line], [p[2] for p in line]))
for x, z, r in [(20, -6, 2.6), (60, 4, 3.2), (110, -12, 2.8), (122, 2, 2.4)]:
    rz = road_z(x)
    if abs(z - rz) < r * 1.25 + 4.5:
        z = rz + (r * 1.25 + 5.0) * (1 if z >= rz else -1)
    cave.fill(cave.cone((x, -2, z), 30, r * 1.25, r * 0.8, amp=0.6), k=2.0)
for _ in range(18):
    x, z = rng.uniform(10, 140), rng.uniform(-20, 26)
    if abs(z - np.interp(x, [p[0] for p in line], [p[2] for p in line])) < 6:
        continue
    cave.fill(cave.cone((x, -1, z), rng.uniform(1.5, 4.5), rng.uniform(0.6, 1.4), 0.15, amp=0.2), k=0.8)
# no roof: the rock stops at a ragged top, 7 to 10 m up
cave.carve(cave.block(-20, 190, -80, 80, 40.0, 8.0, round=0.5, top_amp=2.0), k=2.0)
cave.tint((116, 0, -6), 30, (0.30, 0.22, 0.38), 0.55)
cave.tint((68, 0, 12), 24, (0.26, 0.24, 0.22), 0.3)
cave.wet((76, 0, 22), 16, 0.9)
cave.smooth(0.7)
print("carved %.1fs" % (time.time() - T0))

g = cave.at
cave.spot("entry", g(2, 0, -2, 2))
cave.spot("gate_back", [-6, 0, 0])
cave.spot("landing", g(26, 0, -2, 2))
cave.spot("rat_hall", g(66, 8, -2, 2))
cave.spot("nest", g(62, 24, -2, 2))
cave.spot("grove", g(116, -6, -2, 2))
cave.spot("mine_mouth", [166, 0, -6])
cave.spot("pond", [76, -0.6, 22])
cave.out["road"] = [[round(float(x), 2), 0.0, round(float(z), 2)] for (x, _, z) in line]
S = cave.scatter
AV = [(p[0], p[2], 3.0) for p in line[::2]]
S("mushroom", (26, 0), 15, -2, 2, 5, gap=3.5, ring=6, avoid=AV)
S("iron", (26, 0), 17, -2, 2, 2, gap=6, ring=13)
S("iron", (68, 12), 22, -2, 2, 3, gap=6, ring=17)
S("glowcap", (68, 12), 20, -2, 2, 8, gap=3)
S("rat", (62, 22), 6, -2, 2, 3, gap=2.5)
S("giant_mush", (116, -6), 17, -2, 2, 5, gap=7, ring=7, avoid=AV)
S("mushtree", (26, 0), 16, -2, 2, 4, gap=5, ring=8, avoid=AV)
S("mushtree", (68, 12), 22, -2, 2, 5, gap=5, ring=10, avoid=AV)
S("mushtree", (116, -6), 18, -2, 2, 5, gap=5, ring=5, avoid=AV)
S("mushroom", (116, -6), 18, -2, 2, 5, gap=3.5, avoid=AV)
S("iron", (116, -6), 19, -2, 2, 2, gap=6, ring=15)
S("glowcap", (116, -6), 18, -2, 2, 10, gap=2.5)
cave.out["areas"] = [["THE LANDING", 26, 2, 0, 20, 8, 17], ["THE RAT HALL", 68, 2, 12, 26, 8, 21], ["THE GROVE", 116, 2, -6, 23, 8, 19]]
cave.keep = 0.5
nv, nf, nc = cave.export(OUT)
print("mesh: %d verts, %d tris, %d chunks  %.1fs" % (nv, nf, nc, time.time() - T0))
print({k: len(v) for k, v in cave.out["scatter"].items()})
cave.plan_png("/tmp/undercliff_plan.png", lo_y=-4, span=16)
