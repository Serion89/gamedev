"""A gloved right hand and forearm from the MakeHuman base mesh (CC0), with bones.

Metres. Rest frame: wrist at the origin, F (towards the fingers) = -Z, palm normal N = -X,
thumb side = +Y. That is how a right hand holds a pistol that points along -Z.
"""
import json
import numpy as np
from scipy.spatial.transform import Rotation as Rot


def norm(v): return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


BONES = ["arm", "wrist"] + [f"m{i}" for i in (1, 2, 3, 4)] + [f"f{i}{j}" for i in (1, 2, 3, 4, 5) for j in (1, 2, 3)]
PARENT = {"wrist": "arm", **{f"m{i}": "wrist" for i in (1, 2, 3, 4)}, "f11": "wrist", **{f"f{i}1": f"m{i-1}" for i in (2, 3, 4, 5)},
          **{f"f{i}{j}": f"f{i}{j-1}" for i in (1, 2, 3, 4, 5) for j in (2, 3)}}
SOURCE = {"arm": ["lowerarm01.R", "lowerarm02.R"], "wrist": ["wrist.R"], **{f"m{i}": [f"metacarpal{i}.R"] for i in (1, 2, 3, 4)},
          **{f"f{i}{j}": [f"finger{i}-{j}.R"] for i in (1, 2, 3, 4, 5) for j in (1, 2, 3)}}


def catmull(p, w, uv, q, qt):
    """One Catmull-Clark step on quads. w: skin weights, uv has its own indices."""
    def topo(q):
        e = np.sort(np.stack([q, np.roll(q, -1, 1)], -1).reshape(-1, 2), 1)
        u, inv = np.unique(e, axis=0, return_inverse=True); return u, inv.reshape(-1, 4)
    n, m = len(p), len(q); E, Ei = topo(q); cnt = np.bincount(Ei.ravel(), minlength=len(E))
    out = []
    for k, a in enumerate((p, w)):
        f = a[q].mean(1); mid = a[E].mean(1)
        fs = np.zeros_like(mid); np.add.at(fs, Ei.ravel(), np.repeat(f, 4, 0))
        edge = np.where((cnt == 2)[:, None], (a[E].sum(1) + fs) / 4, mid) if k == 0 else mid
        if k == 0:
            val = np.bincount(q.ravel(), minlength=n)[:, None].clip(1)
            F = np.zeros_like(a); np.add.at(F, q.ravel(), np.repeat(f, 4, 0)); F /= val
            ve = np.bincount(E.ravel(), minlength=n)[:, None].clip(1)
            M = np.zeros_like(a); np.add.at(M, E.ravel(), np.repeat(mid, 2, 0)); M /= ve
            v = (F + 2 * M + (val - 3) * a) / val
            b = E[cnt == 1]; hit = np.unique(b)
            B = np.zeros_like(a); np.add.at(B, b.ravel(), a[b[:, ::-1]].reshape(-1, a.shape[1]))
            v[hit] = 0.75 * a[hit] + 0.125 * B[hit]
        else: v = a
        out.append(np.vstack([v, edge, f]))
    quads = lambda q, Ei, n, ne: np.stack([q, n + Ei, np.broadcast_to((n + ne + np.arange(len(q)))[:, None], q.shape), n + np.roll(Ei, 1, 1)], -1).reshape(-1, 4)
    Et, Eti = topo(qt)
    return out[0], out[1], np.vstack([uv, uv[Et].mean(1), uv[qt].mean(1)]), quads(q, Ei, n, len(E)), quads(qt, Eti, len(uv), len(Et))


def normals(p, t):
    n = np.zeros_like(p); c = np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]])
    for k in range(3): np.add.at(n, t[:, k], c)
    return norm(n)


class Hand:
    def __init__(s, folder, steps=2):
        V, VT, Q, QT = [], [], [], []; keep = False
        for l in open(folder + "/base.obj"):
            if l.startswith("v "): V.append([float(x) for x in l.split()[1:4]])
            elif l.startswith("vt "): VT.append([float(x) for x in l.split()[1:3]])
            elif l.startswith("g "): keep = l.split()[1] == "body"
            elif l.startswith("f ") and keep:
                c = [x.split("/") for x in l.split()[1:]]
                if len(c) == 4: Q.append([int(x[0]) - 1 for x in c]); QT.append([int(x[1]) - 1 for x in c])
        V, VT, Q, QT = np.array(V) * 0.1, np.array(VT), np.array(Q), np.array(QT)
        skel = json.load(open(folder + "/default.mhskel")); W = json.load(open(folder + "/weights.mhw"))["weights"]
        joint = lambda n: V[skel["joints"][n]].mean(0)
        w = np.zeros((len(V), len(BONES)))
        for k, b in enumerate(BONES):
            for src in SOURCE[b]:
                for i, x in W.get(src, []): w[i, k] += x
        tot = np.zeros(len(V))
        for src in W.values():
            for i, x in src: tot[i] += x
        arm_top, elbow = joint("lowerarm01.R____head"), joint("wrist.R____head")
        along = (V - arm_top) @ norm(elbow - arm_top) / np.linalg.norm(elbow - arm_top)
        inside = (w.sum(1) > 0.5 * tot) & (tot > 0) & ((along > 0.12) | (w[:, 1:].sum(1) > 0.3))
        f = inside[Q].all(1); Q, QT = Q[f], QT[f]
        used, q = np.unique(Q, return_inverse=True); ut, qt = np.unique(QT, return_inverse=True)
        p, w, uv = V[used], w[used], VT[ut]; w /= w.sum(1, keepdims=True); q, qt = q.reshape(-1, 4), qt.reshape(-1, 4)
        for _ in range(steps): p, w, uv, q, qt = catmull(p, w, uv, q, qt)
        # rest frame
        head = {b: joint(SOURCE[b][0] + "____head") for b in BONES}; tail = {b: joint(SOURCE[b][-1] + "____tail") for b in BONES}
        F = norm(head["f31"] - head["wrist"]); side = head["f21"] - head["f51"]; N = norm(np.cross(F, side))
        pad = p[w[:, BONES.index("f33")] > 0.5].mean(0) - tail["f33"]                  # finger pads tell which side is the palm
        curl = tail["f33"] - head["f33"] - ((tail["f33"] - head["f33"]) @ F) * F
        s.palm_sign = 1.0 if curl @ N > 0 else -1.0; N = N * s.palm_sign; T = np.cross(N, F) * 1.0
        R = np.stack([-N, np.cross(-F, -N), -F])                                       # rows: x, y, z of the rest frame
        s.flip = R[1] @ side < 0
        o = head["wrist"].copy()
        s.p = (p - o) @ R.T; s.w = w; s.q = q; s.qt = qt; s.uv = uv
        s.head = {b: (h - o) @ R.T for b, h in head.items()}; s.tail = {b: (h - o) @ R.T for b, h in tail.items()}
        s.tri = np.vstack([q[:, [0, 1, 2]], q[:, [0, 2, 3]]]); s.trit = np.vstack([qt[:, [0, 1, 2]], qt[:, [0, 2, 3]]])
        c = np.linalg.det(R); s.det = c
        # joint axes: bend = curls the finger into the palm, spread = sideways
        s.axes = {}
        for i in (2, 3, 4, 5):
            d = norm(s.head[f"f{i}2"] - s.head[f"f{i}1"]); bend = norm(np.cross(d, [-1, 0, 0]))
            for j in (1, 2, 3): s.axes[f"f{i}{j}"] = (bend, norm(np.cross(bend, d)))
        d = norm(s.tail["f13"] - s.head["f12"]); k = norm(np.cross(norm(s.head["f13"] - s.head["f12"]), norm(s.tail["f13"] - s.head["f13"])))
        across = norm(s.head["f51"] - s.head["f11"]); bend = norm(np.cross(d, across))
        for j in (1, 2, 3): s.axes[f"f1{j}"] = (bend, norm(np.cross(bend, d)))

    def pose(s, a, arm=None):
        """a: {finger number: [spread, bend1, bend2, bend3, (thumb: twist)]} degrees, optional 'cup'. Returns bone matrices (rest -> hand space)."""
        M = {"wrist": np.eye(4)}
        def local(b, R):
            m = np.eye(4); m[:3, :3] = R; m[:3, 3] = s.head[b] - R @ s.head[b]; return m
        cup = a.get("cup", 0.0)
        for i in (1, 2, 3, 4): M[f"m{i}"] = local(f"m{i}", Rot.from_rotvec(np.radians([0, 0, 0]) if i < 3 else s.axes[f"f{i+1}1"][0] * np.radians(cup * (i - 2) / 2)).as_matrix())
        for i in (1, 2, 3, 4, 5):
            v = list(a.get(i, [0, 0, 0, 0])) + [0.0]
            for j in (1, 2, 3):
                b = f"f{i}{j}"; bend, spread = s.axes[b]
                r = Rot.from_rotvec(bend * np.radians(v[j]))
                if j == 1: r = Rot.from_rotvec(spread * np.radians(v[0])) * r
                if i == 1 and j == 1: r = r * Rot.from_rotvec(norm(s.head["f12"] - s.head["f11"]) * np.radians(v[4]))
                M[b] = M[PARENT[b]] @ local(b, r.as_matrix())
        m = np.eye(4)
        if arm is not None: m[:3, :3] = arm
        M["arm"] = m
        return np.stack([M[b] for b in BONES])

    def skin(s, M, p=None, w=None):
        p = s.p if p is None else p; w = s.w if w is None else w
        A = np.einsum("vb,bij->vij", w, M); return np.einsum("vij,vj->vi", A[:, :3, :3], p) + A[:, :3, 3]
