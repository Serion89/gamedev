import json, os, numpy as np
T = {5120:np.int8,5121:np.uint8,5122:np.int16,5123:np.uint16,5125:np.uint32,5126:np.float32}
N = {"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}
class Gltf:
    def __init__(s, path):
        s.d = json.load(open(path)); s.dir = os.path.dirname(path)
        s.buf = [open(os.path.join(s.dir, b["uri"]), "rb").read() for b in s.d["buffers"]]
    def acc(s, i):
        a = s.d["accessors"][i]; v = s.d["bufferViews"][a["bufferView"]]; n = N[a["type"]]; t = np.dtype(T[a["componentType"]])
        off = v.get("byteOffset",0) + a.get("byteOffset",0); st = v.get("byteStride", n*t.itemsize)
        assert st == n*t.itemsize
        r = np.frombuffer(s.buf[v["buffer"]], t, a["count"]*n, off)
        return r.reshape(-1, n) if n > 1 else r
    def tex(s, info):
        return os.path.join(s.dir, s.d["images"][s.d["textures"][info["index"]]["source"]]["uri"])
    def parts(s):
        """name, T, material dict, pos, nrm, uv, tris"""
        for n in s.d["nodes"]:
            if "mesh" not in n: continue
            for p in s.d["meshes"][n["mesh"]]["primitives"]:
                a = p["attributes"]; m = s.d["materials"][p["material"]]
                uv = s.acc(a["TEXCOORD_0"]).astype(np.float32)
                x = m["pbrMetallicRoughness"]["baseColorTexture"].get("extensions",{}).get("KHR_texture_transform")
                if x: uv = uv*np.float32(x.get("scale",[1,1])) + np.float32(x.get("offset",[0,0]))
                yield n["name"], np.float32(n.get("translation",[0,0,0])), m, s.acc(a["POSITION"]), s.acc(a["NORMAL"]), uv, s.acc(p["indices"]).reshape(-1,3).astype(np.int64)
