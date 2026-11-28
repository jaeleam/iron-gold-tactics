"""Shrink every texture embedded in a .glb to at most 1024 px (Joe's 1K rule).

Usage: python3 glb_textures_1k.py <in.glb> <out.glb> [max_px]
Images keep their format (JPEG stays JPEG at quality 90, PNG stays PNG).
Geometry and materials are untouched; the binary chunk is rebuilt with 4-byte alignment.
"""
import io, json, struct, sys
from PIL import Image

src, dst = sys.argv[1], sys.argv[2]
max_px = int(sys.argv[3]) if len(sys.argv) > 3 else 1024
data = open(src, 'rb').read()
assert data[:4] == b'glTF'
jlen = struct.unpack('<I', data[12:16])[0]
j = json.loads(data[20:20 + jlen])
boff = 20 + jlen
blen = struct.unpack('<I', data[boff:boff + 4])[0]
bin_ = data[boff + 8:boff + 8 + blen]

views = j['bufferViews']
image_views = {img['bufferView']: img for img in j.get('images', []) if 'bufferView' in img}
chunks = []
for i, v in enumerate(views):
    raw = bin_[v.get('byteOffset', 0):v.get('byteOffset', 0) + v['byteLength']]
    if i in image_views:
        im = Image.open(io.BytesIO(raw))
        fmt = im.format
        if max(im.size) > max_px:
            s = max_px / max(im.size)
            im = im.resize((round(im.width * s), round(im.height * s)), Image.LANCZOS)
            out = io.BytesIO()
            if fmt == 'JPEG':
                im.convert('RGB').save(out, 'JPEG', quality=90)
            else:
                im.save(out, 'PNG', optimize=True)
            raw = out.getvalue()
            print(f"image view {i}: {fmt} -> {im.size}, {len(raw)} bytes")
    chunks.append(raw)

new_bin = b''
for v, raw in zip(views, chunks):
    while len(new_bin) % 4:
        new_bin += b'\0'
    v['byteOffset'] = len(new_bin)
    v['byteLength'] = len(raw)
    new_bin += raw
while len(new_bin) % 4:
    new_bin += b'\0'
j['buffers'][0]['byteLength'] = len(new_bin)
js = json.dumps(j, separators=(',', ':')).encode()
while len(js) % 4:
    js += b' '
out = b'glTF' + struct.pack('<II', 2, 12 + 8 + len(js) + 8 + len(new_bin))
out += struct.pack('<I', len(js)) + b'JSON' + js
out += struct.pack('<I', len(new_bin)) + b'BIN\0' + new_bin
open(dst, 'wb').write(out)
print(f"{src}: {len(data)} -> {dst}: {len(out)} bytes")
