import json,struct,numpy as np
CT={5126:np.float32,5125:np.uint32,5123:np.uint16,5121:np.uint8}
NC={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
class GLB:
    def __init__(s,p):
        d=open(p,'rb').read(); cl,=struct.unpack('<I',d[12:16]); s.j=json.loads(d[20:20+cl]); o=20+cl
        bl,=struct.unpack('<I',d[o:o+4]); s.bin=bytearray(d[o+8:o+8+bl])
    def acc(s,i):
        a=s.j['accessors'][i]; bv=s.j['bufferViews'][a['bufferView']]; t=CT[a['componentType']]; n=NC[a['type']]
        off=bv.get('byteOffset',0)+a.get('byteOffset',0); stride=bv.get('byteStride',0); isz=np.dtype(t).itemsize*n
        if stride and stride!=isz:
            raw=np.frombuffer(bytes(s.bin[off:off+stride*a['count']]),np.uint8).reshape(a['count'],stride)[:,:isz]
            arr=np.frombuffer(raw.tobytes(),t)
        else: arr=np.frombuffer(bytes(s.bin[off:off+isz*a['count']]),t)
        arr=arr.reshape(a['count'],n).astype(np.float64 if t==np.float32 else np.int64)
        if a.get('normalized') and t!=np.float32: arr=arr/np.iinfo(t).max
        return arr
    def add(s,arr,ctype,typ,target=None):
        t=CT[ctype]; b=np.ascontiguousarray(arr.astype(t)).tobytes()
        while len(s.bin)%4: s.bin+=b'\0'
        bv={'buffer':0,'byteOffset':len(s.bin),'byteLength':len(b)}
        if target: bv['target']=target
        s.bin+=b; s.j['bufferViews'].append(bv)
        a={'bufferView':len(s.j['bufferViews'])-1,'componentType':ctype,'count':len(arr),'type':typ}
        if typ=='VEC3' and ctype==5126: a['min']=arr.min(0).tolist(); a['max']=arr.max(0).tolist()
        s.j['accessors'].append(a); return len(s.j['accessors'])-1
    def save(s,p):
        while len(s.bin)%4: s.bin+=b'\0'
        s.j['buffers'][0]['byteLength']=len(s.bin)
        js=json.dumps(s.j,separators=(',',':')).encode()
        while len(js)%4: js+=b' '
        out=struct.pack('<III',0x46546C67,2,12+8+len(js)+8+len(s.bin))+struct.pack('<II',len(js),0x4E4F534A)+js+struct.pack('<II',len(s.bin),0x004E4942)+bytes(s.bin)
        open(p,'wb').write(out)
def local(n):
    if 'matrix' in n: return np.array(n['matrix']).reshape(4,4).T
    T=np.eye(4); T[:3,3]=n.get('translation',[0,0,0])
    x,y,z,w=n.get('rotation',[0,0,0,1])
    R=np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])
    S=np.diag(n.get('scale',[1,1,1])); T[:3,:3]=R@S; return T
def world(j):
    par={}
    for i,n in enumerate(j['nodes']):
        for c in n.get('children',[]): par[c]=i
    W={}
    def f(i):
        if i in W: return W[i]
        M=local(j['nodes'][i]); W[i]=(f(par[i])@M) if i in par else M; return W[i]
    for i in range(len(j['nodes'])): f(i)
    return W,par
