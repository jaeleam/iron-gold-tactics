"""Cut a 3-view T-pose sheet on a plain background into front/left/back/right views for Tripo.
Background removed by flood fill from the image border (so grey armour inside the figure stays).
The sheet's side view faces the picture's RIGHT edge = Tripo 'right'; 'left' is its mirror.
usage: python3 cutviews2.py sheet.png name"""
import sys, numpy as np, cv2
from PIL import Image, ImageOps
src, name = sys.argv[1], sys.argv[2]
a = np.array(Image.open(src).convert('RGB')); H, W = a.shape[:2]
bg = np.median(np.concatenate([a[:10].reshape(-1,3), a[:, :10].reshape(-1,3)]), 0)
near = (np.abs(a.astype(int) - bg).max(2) < 14).astype(np.uint8)
ff = near.copy(); mask = np.zeros((H+2, W+2), np.uint8)
for x, y in [(0,0),(W-1,0),(0,H-1),(W-1,H-1)]:
    if ff[y, x] == 1: cv2.floodFill(ff, mask, (x, y), 2)
fig = ff != 2
# ground line: long thin horizontal rows in the lower part
wide = fig.mean(1) > 0.5
y = int(H*0.5)
while y < H:
    if wide[y]:
        e = y
        while e < H and wide[e]: e += 1
        if e - y <= 5: fig[max(0,y-1):e+1] = False   # a thin line is the ground, a thick band is the figure
        y = e
    y += 1
fig = cv2.morphologyEx(fig.astype(np.uint8), cv2.MORPH_OPEN, np.ones((3,3), np.uint8)) > 0
n, lab, st, _ = cv2.connectedComponentsWithStats(fig.astype(np.uint8))
keep = np.zeros(n, bool); keep[1:] = st[1:, 4] > 300; fig = keep[lab]
col = fig.any(0); segs = []; x = 0
while x < W:
    if col[x]:
        s = x
        while x < W and col[x]: x += 1
        segs.append((s, x))
    x += 1
segs = sorted(sorted(segs, key=lambda s: -(s[1]-s[0]))[:3]); assert len(segs) == 3, segs
boxes = []
for s, e in segs:
    ys = np.where(fig[:, s:e].any(1))[0]; boxes.append((s, ys[0], e, ys[-1]+1))
S = 1536; margin = 0.08
scale = S*(1-2*margin) / max(max(b[3]-b[1] for b in boxes), max(b[2]-b[0] for b in boxes))
outs = []
for (x0, y0, x1, y1) in boxes:
    crop = a[y0:y1, x0:x1]; mk = cv2.GaussianBlur(fig[y0:y1, x0:x1].astype(np.float32), (3,3), 0)[..., None]
    crop = (crop*mk + 255*(1-mk)).astype(np.uint8)
    im = Image.fromarray(crop).resize((max(1,int((x1-x0)*scale)), max(1,int((y1-y0)*scale))), Image.LANCZOS)
    out = Image.new('RGB', (S, S), 'white'); out.paste(im, ((S-im.width)//2, int(S*(1-margin))-im.height)); outs.append(out)
outs[0].save(name+'_front.png'); outs[2].save(name+'_back.png'); outs[1].save(name+'_right.png'); ImageOps.mirror(outs[1]).save(name+'_left.png')
print(name, boxes)
