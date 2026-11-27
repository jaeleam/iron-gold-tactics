"""Iron & Gold cave builder.

A level is solid rock with air carved out of it. You describe it as a list of pieces (caverns, tunnels, ledges,
stair buttresses, pillars, basins) and the kit turns them into one 3D rock surface with real overhangs, then works
out where things sit on the actual ground (ore, mushrooms, creatures, doors). Godot loads the result.

    cave = Cave(lo=(x,y,z), hi=(x,y,z), cell=1.5, seed=1)
    cave.carve(cave.blob(...)); cave.fill(cave.block(...)); cave.carve(cave.tunnel([...], r=3.5, flat=True))
    cave.stair(p0, p1, width)                       # a stair flight: Godot builds the steps, the kit the rock under it
    cave.spot("camp", cave.ground(x, z, ylo, yhi))   # a named point on the real floor
    cave.scatter("copper", (x, z), radius, ylo, yhi, n)
    cave.export("assets/caves/deep_v2")             # .bin (mesh chunks) + .json (spots, scatter, stairs, water...)

Distances: rock is positive, air negative. carve() takes air away from the rock, fill() puts rock back.
"""
import json, math, struct, zlib
import numpy as np
from scipy import ndimage
from skimage import measure


def smin(a, b, k):
    if k <= 0:
        return np.minimum(a, b)
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
    return b * (1.0 - h) + a * h - k * h * (1.0 - h)


class Shape:
    def __init__(self, fn, bmin, bmax):
        self.fn, self.bmin, self.bmax = fn, np.array(bmin, float), np.array(bmax, float)


class Cave:
    def __init__(self, lo, hi, cell=1.5, seed=1):
        self.lo = np.array(lo, float)
        self.h = float(cell)
        self.n = (np.ceil((np.array(hi, float) - self.lo) / self.h)).astype(int) + 1
        self.d = np.full(tuple(self.n), 8.0, np.float32)
        self.rng = np.random.default_rng(seed)
        self.noise = self._fractal()
        self.out = {"spots": {}, "scatter": {}, "stairs": [], "ramps": [], "water": [], "areas": [], "doors": [],
                    "lights": [], "props": []}
        self.tints = []
        self.wet_zones = []
        self.keep = 1.0          # the share of triangles to keep when the mesh is simplified
        self.ways = []           # stairs, ramps and landings: their headroom is kept clear
        self.open_ways = []      # stairs along a wall: open air kept on their drop side
        self.step_ways = []      # built steps: rock cut away under the treads

    # ------------------------------------------------------------------ noise
    def _fractal(self):
        out = np.zeros(tuple(self.n), np.float32)
        for spacing, amp in [(16.0, 0.62), (6.0, 0.28), (2.6, 0.12)]:
            cn = (np.ceil(self.n * self.h / spacing)).astype(int) + 2
            g = self.rng.standard_normal(tuple(cn)).astype(np.float32)
            z = ndimage.zoom(g, [self.n[i] / cn[i] for i in range(3)], order=1, prefilter=False)
            z = z[: self.n[0], : self.n[1], : self.n[2]]
            pad = [(0, self.n[i] - z.shape[i]) for i in range(3)]
            if any(p[1] > 0 for p in pad):
                z = np.pad(z, pad, mode="edge")
            out += amp * z / max(1e-6, float(z.std()))
            del z, g
        return out

    # ------------------------------------------------------------------ grid helpers
    def _region(self, bmin, bmax):
        i0 = np.maximum(np.floor((np.array(bmin) - self.lo) / self.h).astype(int), 0)
        i1 = np.minimum(np.ceil((np.array(bmax) - self.lo) / self.h).astype(int) + 1, self.n)
        if np.any(i1 <= i0):
            return None
        sl = tuple(slice(int(i0[k]), int(i1[k])) for k in range(3))
        X = (self.lo[0] + self.h * np.arange(i0[0], i1[0], dtype=np.float32))[:, None, None]
        Y = (self.lo[1] + self.h * np.arange(i0[1], i1[1], dtype=np.float32))[None, :, None]
        Z = (self.lo[2] + self.h * np.arange(i0[2], i1[2], dtype=np.float32))[None, None, :]
        return sl, X, Y, Z

    def _apply(self, shape, mode, k):
        pad = k + 8.0
        r = self._region(shape.bmin - pad, shape.bmax + pad)
        if r is None:
            return
        sl, X, Y, Z = r
        s = shape.fn(X, Y, Z, self.noise[sl])
        s = np.broadcast_to(s, self.d[sl].shape).astype(np.float32)
        if mode == "carve":          # air where the shape is: rock only where both are rock
            self.d[sl] = smin(self.d[sl], s, k)
        else:                        # rock where the shape is
            self.d[sl] = -smin(-self.d[sl], s, k)

    def carve(self, shape, k=2.0):
        self._apply(shape, "carve", k)

    def fill(self, shape, k=1.5):
        self._apply(shape, "fill", k)

    # ------------------------------------------------------------------ shapes
    @staticmethod
    def blob(c, r, p=2.0, floor=None, amp=0.0, famp=0.5):
        """A rounded room (p=2 an egg, p=4 a box with round corners and near-upright walls). With floor, air only
        above that height, so the room has a flat-ish floor."""
        c = np.array(c, float); r = np.array(r, float)

        def fn(X, Y, Z, N):
            q = (np.abs((X - c[0]) / r[0]) ** p + np.abs((Y - c[1]) / r[1]) ** p + np.abs((Z - c[2]) / r[2]) ** p) ** (1.0 / p)
            s = (q - 1.0) * r.min() + amp * N
            if floor is not None:
                s = np.maximum(s, floor - Y + famp * N)
            return s
        return Shape(fn, c - r - amp, c + r + amp)

    @staticmethod
    def tunnel(pts, r, flat=True, floor_off=None, amp=0.6, famp=0.12):
        """A tunnel along a line of points. flat: a walkable floor (the line's height minus floor_off)."""
        P = [np.array(p, float) for p in pts]
        fo = floor_off if floor_off is not None else r * 0.6

        def fn(X, Y, Z, N):
            best = None
            for a, b in zip(P[:-1], P[1:]):
                ba = b - a
                bb = float(ba @ ba)
                t = np.clip(((X - a[0]) * ba[0] + (Y - a[1]) * ba[1] + (Z - a[2]) * ba[2]) / bb, 0.0, 1.0)
                dx = X - (a[0] + ba[0] * t); dy = Y - (a[1] + ba[1] * t); dz = Z - (a[2] + ba[2] * t)
                s = np.sqrt(dx * dx + dy * dy + dz * dz) - r + amp * N
                if flat:
                    s = np.maximum(s, (a[1] + ba[1] * t - fo) - Y + famp * N)
                best = s if best is None else np.minimum(best, s)
            return best
        lo = np.min(P, axis=0) - r - amp; hi = np.max(P, axis=0) + r + amp
        return Shape(fn, lo, hi)

    @staticmethod
    def block(x0, x1, z0, z1, top, bottom, round=1.5, amp=0.0, top_amp=0.0):
        """A box of rock (a ledge, a mesa, a shelf). Its top stays flat unless top_amp."""
        c = np.array([(x0 + x1) / 2, (top + bottom) / 2, (z0 + z1) / 2])
        hs = np.array([(x1 - x0) / 2, (top - bottom) / 2, (z1 - z0) / 2])

        def fn(X, Y, Z, N):
            qx = np.abs(X - c[0]) - hs[0] + round
            qy = np.abs(Y - c[1]) - hs[1] + round
            qz = np.abs(Z - c[2]) - hs[2] + round
            o = np.sqrt(np.maximum(qx, 0) ** 2 + np.maximum(qy, 0) ** 2 + np.maximum(qz, 0) ** 2)
            i = np.minimum(np.maximum(np.maximum(qx, qy), qz), 0)
            s = o + i - round
            # rough sides; a clean top and bottom (a ledge's top, a corridor's floor)
            w = np.clip((top - 1.0 - Y) / 2.0, 0.0, 1.0) * np.clip((Y - bottom - 1.0) / 2.0, 0.0, 1.0)
            return s + amp * N * w + top_amp * N * (1 - w)
        return Shape(fn, c - hs - amp, c + hs + amp)

    @staticmethod
    def slope(p0, p1, width, bottom, wall=0.0, ext=0.0, amp=0.0, sink=0.2):
        """Rock under a sloped path from p0 to p1 (a stair's buttress, a ramp). wall: +1 / -1, the side the cliff
        is on (left / right of the way up), and ext how far the rock runs back into it."""
        p0 = np.array(p0, float); p1 = np.array(p1, float)
        u = np.array([p1[0] - p0[0], 0, p1[2] - p0[2]]); L = float(np.linalg.norm(u)); u /= L
        v = np.array([-u[2], 0, u[0]])          # left of the way up
        a0, a1 = -width / 2, width / 2
        if wall > 0:
            a1 += ext
        elif wall < 0:
            a0 -= ext

        def fn(X, Y, Z, N):
            rx = X - p0[0]; rz = Z - p0[2]
            al = rx * u[0] + rz * u[2]
            cr = rx * v[0] + rz * v[2]
            t = np.clip(al / L, 0.0, 1.0)
            top = p0[1] + (p1[1] - p0[1]) * t - sink
            s = np.maximum(np.maximum(-al, al - L), np.maximum(a0 - cr, cr - a1))
            s = np.maximum(s, np.maximum(Y - top, bottom - Y))
            return s + amp * N * np.clip((top - 1.0 - Y) / 2.0, 0.0, 1.0)
        corners = [p0 + v * a0, p0 + v * a1, p1 + v * a0, p1 + v * a1]
        lo = np.min(corners, axis=0); hi = np.max(corners, axis=0)
        lo[1] = bottom; hi[1] = max(p0[1], p1[1])
        return Shape(fn, lo - amp, hi + amp)

    @staticmethod
    def slab(p0, p1, width, height=4.2, past=0.6, amp=0.0):
        """The air over a sloped path: from the path up to height above it, width wide. Carved over every stair and
        ramp at the end, so no bulge of wall or roof hangs over the way."""
        p0 = np.array(p0, float); p1 = np.array(p1, float)
        u = np.array([p1[0] - p0[0], 0, p1[2] - p0[2]]); L = float(np.linalg.norm(u)); u /= L
        v = np.array([-u[2], 0, u[0]])

        def fn(X, Y, Z, N):
            rx = X - p0[0]; rz = Z - p0[2]
            al = rx * u[0] + rz * u[2]
            cr = rx * v[0] + rz * v[2]
            t = np.clip(al / L, 0.0, 1.0)
            line = p0[1] + (p1[1] - p0[1]) * t
            s = np.maximum(np.maximum(-past - al, al - L - past), np.abs(cr) - width / 2 + amp * N)
            return np.maximum(s, np.maximum(Y - (line + height + amp * N), (line - 0.03) - Y))
        corners = [p0 + v * width, p0 - v * width, p1 + v * width, p1 - v * width]
        lo = np.min(corners, axis=0) - past; hi = np.max(corners, axis=0) + past
        lo[1] = min(p0[1], p1[1]) - 1; hi[1] = max(p0[1], p1[1]) + height + 1
        return Shape(fn, lo, hi)

    @staticmethod
    def cone(base, height, r0, r1, amp=0.0):
        """An upright cone or column (stalagmite, pillar, shaft). r0 at the bottom, r1 at the top."""
        b = np.array(base, float)

        def fn(X, Y, Z, N):
            t = np.clip((Y - b[1]) / height, 0.0, 1.0)
            rr = r0 + (r1 - r0) * t
            s = np.sqrt((X - b[0]) ** 2 + (Z - b[2]) ** 2) - rr
            s = np.maximum(s, np.maximum(b[1] - Y, Y - (b[1] + height)))
            return s + amp * N
        R = max(r0, r1) + amp
        return Shape(fn, b - np.array([R, 0, R]), b + np.array([R, height, R]))

    # ------------------------------------------------------------------ the finished rock: queries
    def _at(self, ix, iy, iz):
        if 0 <= ix < self.n[0] and 0 <= iy < self.n[1] and 0 <= iz < self.n[2]:
            return float(self.d[ix, iy, iz])
        return 8.0

    def ground(self, x, z, ylo, yhi, headroom=3.0, flat=0.72):
        """The topmost walkable floor at (x, z) between ylo and yhi, or None."""
        fx = (x - self.lo[0]) / self.h; fz = (z - self.lo[2]) / self.h
        ix, iz = int(round(fx)), int(round(fz))
        if not (1 <= ix < self.n[0] - 1 and 1 <= iz < self.n[2] - 1):
            return None
        j_hi = min(int((yhi - self.lo[1]) / self.h), self.n[1] - 2)
        j_lo = max(int((ylo - self.lo[1]) / self.h), 1)
        col = self.d[ix, :, iz]
        need = int(math.ceil(headroom / self.h))
        for j in range(j_hi, j_lo, -1):
            if col[j] < 0 and col[j - 1] >= 0:
                if any(self._at(ix, jj, iz) >= 0 for jj in range(j, min(j + need, self.n[1]))):
                    continue
                gx = self._at(ix + 1, j, iz) - self._at(ix - 1, j, iz)
                gy = self._at(ix, j + 1, iz) - self._at(ix, j - 2, iz)
                gz = self._at(ix, j, iz + 1) - self._at(ix, j, iz - 1)
                gl = math.sqrt(gx * gx + gy * gy + gz * gz) + 1e-6
                if -gy / gl < flat:
                    return None
                frac = col[j - 1] / (col[j - 1] - col[j])
                return float(self.lo[1] + self.h * (j - 1 + frac))
        return None

    def at(self, x, z, ylo, yhi, **kw):
        y = self.ground(x, z, ylo, yhi, **kw)
        if y is None:
            for r in (1.5, 3.0, 4.5):
                for a in range(8):
                    xx, zz = x + r * math.cos(a * math.pi / 4), z + r * math.sin(a * math.pi / 4)
                    y = self.ground(xx, zz, ylo, yhi, **kw)
                    if y is not None:
                        return [round(xx, 2), round(y, 2), round(zz, 2)]
            raise ValueError("no floor at (%.1f, %.1f) between %.1f and %.1f" % (x, z, ylo, yhi))
        return [round(x, 2), round(y, 2), round(z, 2)]

    def spot(self, name, p):
        self.out["spots"][name] = [round(float(v), 2) for v in p]
        return self.out["spots"][name]

    def scatter(self, kind, c, radius, ylo, yhi, n, gap=4.0, flat=0.72, ring=0.0, avoid=None, tries=40):
        got = self.out["scatter"].setdefault(kind, [])
        placed = []
        for _ in range(n * tries):
            if len(placed) >= n:
                break
            a = self.rng.uniform(0, math.tau)
            rr = math.sqrt(self.rng.uniform((ring / radius) ** 2 if radius else 0, 1.0)) * radius
            x, z = c[0] + math.cos(a) * rr, c[1] + math.sin(a) * rr
            if avoid and any((x - q[0]) ** 2 + (z - q[1]) ** 2 < q[2] ** 2 for q in avoid):
                continue
            y = self.ground(x, z, ylo, yhi, flat=flat)
            if y is None:
                continue
            if any((x - p[0]) ** 2 + (z - p[2]) ** 2 + (y - p[1]) ** 2 < gap * gap for p in placed + got):
                continue
            placed.append([round(x, 2), round(y, 2), round(z, 2), round(float(self.rng.uniform(0, 1)), 3)])
        got.extend(placed)
        return placed

    # ------------------------------------------------------------------ build steps that also tell Godot
    def stair(self, p0, p1, width, wall=0.0, ext=12.0, bottom=-6.0, steps=True, amp=1.2, cheek=7.0):
        """A flight of steps from p0 up (or down) to p1, cut into the rock: a buttress under it, and on the wall
        side (wall=+1 left / -1 right of the way up) a cheek of rough rock rising above it, so the stair is cut into
        the cliff rather than stuck on its face. (Its headroom is carved at the end, by clear_ways().)"""
        self.fill(self.slope(p0, p1, width + 1.5, bottom, wall, ext, amp=amp), k=1.2)
        if wall and cheek > 0:
            a = np.array(p0, float); b = np.array(p1, float)
            u = b - a; u[1] = 0; u /= np.linalg.norm(u)
            v = np.array([-u[2], 0, u[0]]) * wall
            off = v * (width / 2 + 3.0) + np.array([0, cheek, 0])
            self.fill(self.slope(tuple(a + off), tuple(b + off), 6.0, bottom, wall, ext, amp=2.2, sink=0.0), k=1.5)
        self.ways.append((p0, p1, width + 0.6))
        if steps:
            self.step_ways.append((p0, p1, width + 0.3))
        if wall:
            self.open_ways.append((p0, p1, width, wall))
        (self.out["stairs"] if steps else self.out["ramps"]).append({"a": list(map(float, p0)), "b": list(map(float, p1)), "w": width, "wall": wall})

    @staticmethod
    def scree_shape(p0, p1, w0, w1, bottom, amp=1.8, top_amp=0.3):
        """A natural slope of fallen rock from p0 to p1, widening from w0 to w1: rough sides, a lumpy top."""
        p0 = np.array(p0, float); p1 = np.array(p1, float)
        u = np.array([p1[0] - p0[0], 0, p1[2] - p0[2]]); L = float(np.linalg.norm(u)); u /= L
        v = np.array([-u[2], 0, u[0]])

        def fn(X, Y, Z, N):
            rx = X - p0[0]; rz = Z - p0[2]
            al = rx * u[0] + rz * u[2]
            cr = rx * v[0] + rz * v[2]
            t = np.clip(al / L, 0.0, 1.0)
            top = p0[1] + (p1[1] - p0[1]) * t
            hw = (w0 + (w1 - w0) * t) / 2
            s = np.maximum(np.maximum(-al, al - L - 2.0), np.abs(cr) - hw)
            s = np.maximum(s + amp * N, np.maximum(Y - top - top_amp * N, bottom - Y))
            return s
        R = max(w0, w1)
        lo = np.minimum(p0, p1) - R - amp; hi = np.maximum(p0, p1) + R + amp
        lo[1] = bottom
        return Shape(fn, lo, hi)

    def scree(self, p0, p1, w0, w1=None, bottom=None):
        """A walkable fan of scree (natural access, not a built ramp)."""
        w1 = w1 if w1 is not None else w0 * 1.8
        bottom = bottom if bottom is not None else min(p0[1], p1[1]) - 12.0
        self.fill(self.scree_shape(p0, p1, w0, w1, bottom), k=2.5)
        self.ways.append((p0, p1, min(w0, w1) * 0.6))

    def landing(self, c, size, extra=(0, 0, 0, 0)):
        """Headroom over a flat landing (x, y, z) size (sx, sz)."""
        x, y, z = c
        self.ways.append(((x - size[0] / 2, y, z), (x + size[0] / 2, y, z), size[1]))

    def clear_ways(self):
        """Headroom over every stair, ramp and landing, and open air off the drop side of stairs along a wall (so a
        stair on a cliff is a ledge with the view out, never a buried tunnel). Call after smooth()."""
        for p0, p1, w in self.ways:
            self.carve(self.slab(p0, p1, w, amp=0.45), k=0.6)
        # under a flight of built steps the rock is cut a metre lower, so the stone treads stand proud on it and
        # never half-sink into a smooth rock ramp
        for p0, p1, w in self.step_ways:
            lo0 = (p0[0], p0[1] - 1.0, p0[2]); lo1 = (p1[0], p1[1] - 1.0, p1[2])
            self.carve(self.slab(lo0, lo1, w, height=1.2, past=-0.8), k=0.3)
        for p0, p1, w, wall in self.open_ways:
            a = np.array(p0, float); b = np.array(p1, float)
            u = b - a; u[1] = 0; u /= np.linalg.norm(u)
            v = np.array([-u[2], 0, u[0]]) * -wall
            off = v * (w / 2 + 1.0 + 8.0) - np.array([0, 0.4, 0])
            self.carve(self.slab(tuple(a + off), tuple(b + off), 16.0, height=40.0, past=0.0, amp=1.5), k=1.5)

    def passage(self, pts, r, floor_off=None, amp=0.6, ramp=True):
        """A tunnel you can walk into: where it runs out over open floor, a scree ramp of rock up to its floor."""
        fo = floor_off if floor_off is not None else r * 0.6
        if ramp:
            for a, b in zip(pts[:-1], pts[1:]):
                fa = (a[0], a[1] - fo, a[2]); fb = (b[0], b[1] - fo, b[2])
                self.fill(self.scree_shape(fa, fb, r * 1.8, r * 2.6, min(fa[1], fb[1]) - 10.0, amp=1.2, top_amp=0.15), k=2.0)
        self.carve(self.tunnel(pts, r, floor_off=fo, amp=amp), k=1.5)

    def strata(self, box, step_h=11.0, step_w=3.5, ymin=6.0, ymax=170.0, wob=3.0):
        """Canyon walls: over the cavern's walls inside box (x0, x1, z0, z1), the rock steps out in beds, a ledge
        (a bench) at the foot of each one and the cliff leaning back above it, the way a canyon's walls are cut in
        strata. Only on walls (not floors or roofs), and only near the surface; the beds wobble a little in height.
        Call it on the bare cavern, before the places and tunnels are cut, so they cut cleanly through it."""
        x0, x1, z0, z1 = box
        r = self._region((x0, ymin - step_h, z0), (x1, ymax, z1))
        if r is None:
            return
        sl, X, Y, Z = r
        d = self.d[sl]
        gx, gy, gz = np.gradient(d)
        hor = np.sqrt(gx * gx + gz * gz)
        tot = np.sqrt(hor * hor + gy * gy) + 1e-6
        del gx, gz
        wall = np.clip((hor / tot - 0.55) / 0.3, 0.0, 1.0)          # 0 on floors and roofs, 1 on upright rock
        del hor, tot, gy
        near = np.clip(1.0 - (np.abs(d - step_w * 0.5) - step_w) / 3.0, 0.0, 1.0)
        yy = Y + wob * self.noise[sl]
        band = 1.0 - np.mod(yy, step_h) / step_h                    # 1 at the foot of a bed, 0 at its top
        rise = np.clip((Y - ymin) / 4.0, 0.0, 1.0) * np.clip((ymax - Y) / 10.0, 0.0, 1.0)
        self.d[sl] = d + (step_w * band * wall * near * rise).astype(np.float32)

    def tint(self, c, radius, color, strength=0.6):
        self.tints.append((np.array(c, float), float(radius), np.array(color, float), float(strength)))

    def wet(self, c, radius, amount=0.8):
        self.wet_zones.append((np.array(c, float), float(radius), float(amount)))

    # ------------------------------------------------------------------ the mesh
    def smooth(self, sigma=0.85):
        """Soften the rock a little (sigma in cells): takes the sharp little facets off floors so feet don't catch.
        (Deep rock is capped first, so narrow cuts through it don't blur shut.)"""
        np.clip(self.d, -4.0, 4.0, out=self.d)
        self.d = ndimage.gaussian_filter(self.d, sigma).astype(np.float32)

    open_top = False          # (Tactics: seen from above, the caves have no roof)

    def seal(self):
        self.d[0, :, :] = self.d[-1, :, :] = 8.0
        self.d[:, 0, :] = 8.0
        if not self.open_top:
            self.d[:, -1, :] = 8.0
        self.d[:, :, 0] = self.d[:, :, -1] = 8.0

    def _sample(self, P):
        g = (P - self.lo) / self.h
        return ndimage.map_coordinates(self.d, g.T, order=1, mode="nearest")

    def mesh(self):
        self.seal()
        v, f, _, _ = measure.marching_cubes(self.d, 0.0, spacing=(self.h,) * 3, allow_degenerate=False)
        if self.keep < 1.0:
            import pyfqmr
            sim = pyfqmr.Simplify()
            sim.setMesh(v.astype(np.float64), f.astype(np.int32))
            sim.simplify_mesh(target_count=int(len(f) * self.keep), aggressiveness=6, preserve_border=True, verbose=False)
            v, f, _ = sim.getMesh()
        v = v.astype(np.float64) + self.lo
        e = self.h * 0.75
        nx = self._sample(v + [e, 0, 0]) - self._sample(v - [e, 0, 0])
        ny = self._sample(v + [0, e, 0]) - self._sample(v - [0, e, 0])
        nz = self._sample(v + [0, 0, e]) - self._sample(v - [0, 0, e])
        n = -np.stack([nx, ny, nz], 1)
        n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-9
        # Godot draws a triangle's front when it winds clockwise as seen: so the triangle's own (right-hand) normal
        # must point away from the air
        g = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
        if float(np.sum(g * n[f[:, 0]], axis=1).mean()) > 0:
            f = f[:, [0, 2, 1]]
        return v.astype(np.float32), f.astype(np.int32), n.astype(np.float32)

    def colours(self, v, n):
        N = ndimage.map_coordinates(self.noise, ((v - self.lo) / self.h).T, order=1, mode="nearest")
        base = np.array([0.44, 0.40, 0.36])
        col = base[None, :] * (0.82 + 0.22 * np.clip(N, -1.5, 1.5))[:, None]
        up = np.clip((n[:, 1] - 0.45) / 0.4, 0, 1)
        col = col * (1 - up[:, None]) + np.array([0.33, 0.29, 0.25])[None, :] * up[:, None] * (0.85 + 0.2 * N[:, None])
        down = np.clip((-n[:, 1] - 0.4) / 0.4, 0, 1)
        col *= (1 - 0.3 * down)[:, None]
        # a cheap ambient occlusion: how much rock is close in front of the face
        occ = np.zeros(len(v))
        for k in (1.5, 3.5, 7.0):
            occ += np.clip(1.0 - (-self._sample(v + n * k)) / k, 0, 1)
        col *= (1.0 - 0.35 * np.clip(occ / 3.0, 0, 1))[:, None]
        for c, r, tc, s in self.tints:
            w = np.clip(1.0 - np.linalg.norm(v - c, axis=1) / r, 0, 1) ** 1.5 * s
            col = col * (1 - w[:, None]) + (tc[None, :] * (0.8 + 0.25 * N[:, None])) * w[:, None]
        wet = up * 0.25
        for c, r, a in self.wet_zones:
            wet = np.maximum(wet, np.clip(1.0 - np.linalg.norm(v - c, axis=1) / r, 0, 1) * a)
        return np.concatenate([np.clip(col, 0, 1), wet[:, None]], 1).astype(np.float32)

    def export(self, path, chunk=40.0, band=60.0):
        v, f, n = self.mesh()
        c = self.colours(v, n)
        cen = (v[f[:, 0]] + v[f[:, 1]] + v[f[:, 2]]) / 3.0
        key = np.stack([np.floor((cen[:, 0] - self.lo[0]) / chunk), np.floor((cen[:, 1] - self.lo[1]) / band),
                        np.floor((cen[:, 2] - self.lo[2]) / chunk)], 1).astype(np.int64)
        kid = (key[:, 0] * 1000 + key[:, 1]) * 1000 + key[:, 2]
        order = np.argsort(kid, kind="stable")
        kid_s = kid[order]
        cuts = np.flatnonzero(np.diff(kid_s)) + 1
        groups = np.split(order, cuts)
        blobs = []
        for g in groups:
            ff = f[g]
            uv, inv = np.unique(ff.ravel(), return_inverse=True)
            idx = inv.astype(np.int32)
            vv, nn, cc = v[uv], n[uv], c[uv]
            raw = vv.tobytes() + nn.tobytes() + cc.tobytes() + idx.tobytes()
            z = zlib.compress(raw, 6)
            mn, mx = vv.min(0), vv.max(0)
            blobs.append(struct.pack("<6f3I", *mn, *mx, len(uv), len(idx), len(raw)) + struct.pack("<I", len(z)) + z)
        with open(path + ".bin", "wb") as fh:
            fh.write(b"CAV1" + struct.pack("<I", len(blobs)))
            for b in blobs:
                fh.write(b)
        self.out["bounds"] = [list(map(float, self.lo)), list(map(float, self.lo + self.h * (self.n - 1)))]
        with open(path + ".json", "w") as fh:
            json.dump(self.out, fh, indent=0)
        return len(v), len(f), len(blobs)

    def plan_png(self, path, lo_y=-60.0, span=180.0):
        """A plan, to check by eye: the highest floor under the roof at each column, coloured low (blue) to high."""
        from PIL import Image
        air = self.d < 0
        ny = self.d.shape[1]
        ys = self.lo[1] + self.h * np.arange(ny)
        solid_below = np.zeros_like(air)
        solid_below[:, 1:, :] = ~air[:, :-1, :]
        floor = air & solid_below
        idx = np.where(floor.any(1), ny - 1 - np.argmax(floor[:, ::-1, :], axis=1), 0)
        fy = np.where(floor.any(1), ys[idx], np.nan)
        img = np.zeros(fy.shape + (3,), np.uint8)
        t = np.clip((fy - lo_y) / span, 0, 1)
        img[..., 0] = np.nan_to_num(40 + 200 * t).astype(np.uint8)
        img[..., 1] = np.nan_to_num(60 + 120 * (1 - abs(t - 0.5) * 2)).astype(np.uint8)
        img[..., 2] = np.nan_to_num(200 - 170 * t).astype(np.uint8)
        img[np.isnan(fy)] = 0
        Image.fromarray(np.flipud(img.transpose(1, 0, 2))).resize((img.shape[0] * 2, img.shape[1] * 2)).save(path)


# ---------------------------------------------------------------------- canyons (Joe, 22 Nov: study canyons)
def meander(pts, amp, wavelength, seed=0):
    """Densify a line of (x, floor_y, z) points into a meandering one: a sideways swing that passes through every
    given point (so caves and doors fixed to the points stay put), a whole number of half-swings per stretch."""
    rng = np.random.default_rng(seed)
    out = []
    for i, (a, b) in enumerate(zip(pts[:-1], pts[1:])):
        a = np.array(a, float); b = np.array(b, float)
        L = math.hypot(b[0] - a[0], b[2] - a[2])
        halves = max(1, int(round(L / (wavelength / 2))))
        side = np.array([-(b[2] - a[2]), 0, b[0] - a[0]]) / L
        sgn = 1 if rng.uniform() < 0.5 else -1
        n = max(4, int(L / 4))
        for k in range(n):
            t = k / n
            p = a + (b - a) * t + side * amp * sgn * math.sin(math.pi * t * halves)
            out.append(tuple(p))
    out.append(tuple(np.array(pts[-1], float)))
    return out


def canyon_shape(pts, w0, height, step_h=8.0, step_w=4.0, amp=3.0, famp=0.35, roof_k=0.45):
    """A canyon along pts (x, floor_y, z): a floor that follows the points, walls that step out in strata as they
    rise (a cliff most of each band, then a bench), and a roof `height` over the floor, arching down toward the
    walls (in the open, the cavern's own air takes over above it)."""
    P = [np.array(p, float) for p in pts]

    def fn(X, Y, Z, N):
        best_d = None
        best_f = None
        for a, b in zip(P[:-1], P[1:]):
            ba = b - a
            bb = ba[0] * ba[0] + ba[2] * ba[2]
            t = np.clip(((X - a[0]) * ba[0] + (Z - a[2]) * ba[2]) / bb, 0.0, 1.0)
            dx = X - (a[0] + ba[0] * t)
            dz = Z - (a[2] + ba[2] * t)
            dh = np.sqrt(dx * dx + dz * dz)
            fl = a[1] + ba[1] * t
            if best_d is None:
                best_d, best_f = dh, fl
            else:
                m = dh < best_d
                best_d = np.where(m, dh, best_d)
                best_f = np.where(m, fl, best_f)
        h = np.clip(Y - best_f, 0.0, None)
        band = np.floor(h / step_h)
        frac = h / step_h - band
        w = w0 + step_w * (band + np.clip((frac - 0.78) / 0.22, 0.0, 1.0))
        s = best_d - w + amp * N
        s = np.maximum(s, best_f - Y + famp * N)
        s = np.maximum(s, Y - (best_f + height - roof_k * best_d))
        return s
    A = np.array(pts, float)
    R = w0 + step_w * (height / step_h + 1) + amp
    lo = A.min(0) - [R, 0, R]
    hi = A.max(0) + [R, height, R]
    lo[1] = A[:, 1].min() - 2
    return Shape(fn, lo, hi)


def nearest_on(line, x, z):
    """The point of a (meandered) line nearest (x, z)."""
    A = np.array(line, float)
    i = int(np.argmin((A[:, 0] - x) ** 2 + (A[:, 2] - z) ** 2))
    return tuple(A[i])
