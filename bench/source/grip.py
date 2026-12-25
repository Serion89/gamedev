"""Fits the hand to the gun: signed distance field + least squares.

    python grip.py <raw folder> <out.json>

Gun space: barrel along -Z, up +Y. Left hands are solved mirrored (x -> -x) with the right-hand model.
"""
import json, sys
import numpy as np
from concurrent.futures import ProcessPoolExecutor
from scipy import ndimage as ndi
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.optimize import least_squares
from scipy.spatial.transform import Rotation as Rot
from gltf import Gltf
from hand import Hand, BONES, norm, normals

VOX = 0.0008
GLOVE = 0.0011
SLIDE_LOCK, SLIDE_BACK = 0.0, 0.036   # at rest, pulled


def gun_parts(raw):
    """name -> (pos, nrm, uv, tris) in gun space, each part around its own origin; plus origins."""
    turn = lambda p: np.column_stack([p[:, 2], p[:, 1], -p[:, 0]])
    out = {}
    for n, T, m, p, nr, uv, t in Gltf(f"{raw}/ph/service_pistol/service_pistol.gltf").parts():
        out[n.replace("service_pistol_", "")] = (turn(p), turn(nr), uv, t, turn(T[None])[0])
    full_slide(out); return out


def full_slide(G):
    """The source pistol has 68 mm of bare barrel. Run slide and frame forward to the muzzle and put the front sight on the slide."""
    p, nr, uv, t, o = G["pistol_a"]; p = p + o; q, qn, quv, qt, qo = G["slide_a"]; q = q + qo
    def pieces(p, t):
        _, w = np.unique(np.round(p, 5), axis=0, return_inverse=True); w = w.ravel()
        return connected_components(coo_matrix((np.ones(len(t) * 2), (np.r_[w[t[:, 0]], w[t[:, 1]]], np.r_[w[t[:, 1]], w[t[:, 2]]])), shape=(w.max() + 1,) * 2), False)[1][w]
    lab, side = pieces(p, t), pieces(q, qt)
    sight = next(lab == c for c in np.unique(lab[p[:, 2] < -0.158]) if p[lab == c, 1].min() > 0.066)            # the loose piece on top of the collar
    for c in np.unique(side):
        if q[side == c, 1].min() > 0.068: q[side == c, 2] += 0.011                                             # rear sight: from the middle to the back
    barrel = (p[:, 2] < -0.150) & ~sight
    axis = np.array([(p[barrel, 0].min() + p[barrel, 0].max()) / 2, 0.0605]); r = p[barrel, :2] - axis; d = np.linalg.norm(r, axis=1, keepdims=True); p[barrel, :2] = axis + r * np.minimum(1, 0.0071 / np.maximum(d, 1e-6))   # no sight base
    dust = (p[:, 2] < -0.075) & (p[:, 1] > 0.036) & (p[:, 1] < 0.0545) & (lab == lab[np.argmin(p[:, 1])])
    p[dust, 2] -= 0.018 * np.clip((-0.075 - p[dust, 2]) / 0.030, 0, 1); p[barrel, 2] += 0.042
    q[q[:, 2] < -0.085, 2] -= 0.022
    s = p[sight] + [0, -0.001, 0.0452]; at = np.cumsum(sight) - 1; on = sight[t[:, 0]]
    G["slide_a"] = (np.vstack([q, s]) - qo, np.vstack([qn, nr[sight]]), np.vstack([quv, uv[sight]]), np.vstack([qt, at[t[on]] + len(q)]), qo)
    G["pistol_a"] = (p - o, nr, uv, t[~on], o)


class Field:
    """Solid voxel version of some triangles, as a signed distance."""
    def __init__(s, parts, pad=0.045):
        rng = np.random.default_rng(0); pts = []
        for p, t in parts:
            a = np.linalg.norm(np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]]), axis=1) / 2
            i = rng.choice(len(t), int(a.sum() / VOX ** 2 * 9) + 1000, p=a / a.sum()); u = rng.random((len(i), 2)); f = u.sum(1) > 1; u[f] = 1 - u[f]
            pts.append(p[t[i, 0]] * (1 - u.sum(1))[:, None] + p[t[i, 1]] * u[:, :1] + p[t[i, 2]] * u[:, 1:])
        pts = np.vstack(pts); s.lo = pts.min(0) - pad
        g = np.zeros(np.ceil((np.ptp(pts, 0) + 2 * pad) / VOX).astype(int) + 1, bool)
        g[tuple(((pts - s.lo) / VOX).round().astype(int).T)] = True
        g = ndi.binary_closing(g, iterations=2)
        for ax in range(3):                                       # holes that are closed in a slice count as solid
            g = np.stack([ndi.binary_fill_holes(x) for x in np.moveaxis(g, ax, 0)]).__array__(); g = np.moveaxis(g, 0, ax)
        s.f = ((ndi.distance_transform_edt(~g) - ndi.distance_transform_edt(g)) * VOX).astype(np.float32)

    def __call__(s, p): return ndi.map_coordinates(s.f, ((p - s.lo) / VOX).T, order=1, mode="nearest")


def fit(args):
    name, hand, field, rot0, pos0, prior, tips, touch, palm = args
    rng = np.random.default_rng(1)
    arm = hand.w[:, 0] > 0.3
    idx = rng.permutation(np.flatnonzero(~arm))[:1600]
    p, w = (hand.p + normals(hand.p, hand.tri) * GLOVE)[idx], hand.w[idx]
    main = w.argmax(1); rest_n = normals(hand.p, hand.tri)[idx]
    group = {}
    for i in (1, 2, 3, 4, 5):
        for j in (2, 3):
            b = BONES.index(f"f{i}{j}"); group[(i, j)] = np.flatnonzero((main == b) & ((rest_n[:, 0] < 0.3) if i > 1 else True))
    palmv = np.flatnonzero(np.isin(main, [1, 2, 3, 4, 5]) & (rest_n[:, 0] < -0.5) & (p[:, 2] < -0.03))
    base = Rot.from_euler("yxz", rot0, degrees=True); x0 = np.concatenate([np.zeros(6), np.array([prior[i] for i in (1, 2, 3, 4, 5)], float).ravel() / 30, [0.2]])
    p0 = x0.copy(); pos0 = np.array(pos0)
    tip_rest = np.array([hand.tail[f"f{i}3"] for i in (1, 2, 3, 4, 5)]); tip_b = [BONES.index(f"f{i}3") for i in (1, 2, 3, 4, 5)]
    lo = np.r_[[-0.7] * 3, [-0.04] * 3, np.array([[-30, -40, -25, -25, -50]] + [[-14, -15, 0, 0, -1]] * 4).ravel() / 30, 0]
    hi = np.r_[[0.7] * 3, [0.04] * 3, np.array([[45, 60, 60, 70, 50]] + [[14, 95, 108, 75, 1]] * 4).ravel() / 30, 0.6]

    def unpack(x):
        a = {i: list(x[6 + 5 * k:11 + 5 * k] * 30) for k, i in enumerate((1, 2, 3, 4, 5))}; a["cup"] = x[31] * 30
        R = (Rot.from_rotvec(x[:3]) * base).as_matrix(); return a, R, pos0 + x[3:6]

    def residual(x):
        a, R, t = unpack(x); M = hand.pose(a); q = hand.skin(M, p, w) @ R.T + t; d = field(q)
        out = [np.minimum(d, 0) * 900]                                                     # do not enter the gun
        for g in touch: out.append([np.sort(d[group[g]])[:5].mean() * 260])                 # pads touch
        if palm: out.append([np.sort(d[palmv])[:palm].mean() * 260])
        T = np.einsum("bij,bj->bi", M[tip_b][:, :3, :3], tip_rest) + M[tip_b][:, :3, 3]; T = T @ R.T + t
        for i, v in tips.items(): out.append((T[i - 1] - v) * 70)
        s = np.r_[[2.2] * 3, [55] * 3, np.tile([1.6, 0.6, 0.6, 0.9, 1.2], 5), 1.0]
        out.append((x - p0) * s * 0.6)
        for i in (2, 3, 4, 5): out.append([(x[6 + 5 * (i - 1) + 3] - 0.62 * x[6 + 5 * (i - 1) + 2]) * 1.2])   # last joint follows the middle one
        return np.concatenate([np.atleast_1d(o).ravel() for o in out])

    best = None
    for k in range(3):
        r = least_squares(residual, np.clip(x0 + (0 if k == 0 else rng.normal(0, 0.15, len(x0)) * np.r_[[1] * 3, [0.03] * 3, [1.5] * 26]), lo + 1e-6, hi - 1e-6), bounds=(lo, hi), diff_step=2e-3, max_nfev=45)
        if best is None or r.cost < best.cost: best = r
    a, R, t = unpack(best.x); q = hand.skin(hand.pose(a), p, w) @ R.T + t; d = field(q)
    print(f"{name:8} cost {best.cost:8.2f}  deepest {d.min()*1000:6.2f} mm  touching(<1mm) {(d<0.001).mean()*100:4.1f}%  thumb {np.round(a[1],0)} index {np.round(a[2],0)} middle {np.round(a[3],0)}", flush=True)
    return name, dict(fingers={str(i): np.round(a[i], 3).tolist() for i in (1, 2, 3, 4, 5)}, cup=float(a["cup"]), rot=R.tolist(), pos=t.tolist())


def main():
    raw, out = sys.argv[1:3]; only = sys.argv[3].split(",") if len(sys.argv) > 3 else None
    try: old = json.load(open(out))
    except OSError: old = {}
    G = gun_parts(raw); hand = Hand(raw + "/mh", 1)
    at = lambda n, off=(0, 0, 0): (G[n][0] + G[n][4] + np.array(off), G[n][3])
    locked = [at("pistol_a"), at("slide_a", (0, 0, SLIDE_LOCK)), at("trigger_a")]
    flip = lambda parts: [(p * [-1, 1, 1], t) for p, t in parts]
    mag = [(G["magazine_loaded"][0], G["magazine_loaded"][3])]
    curl = [0, 60, 75, 45, 0]
    first = {}
    if not only or "grip" in only:
        first["grip"] = ("grip", hand, Field([at("pistol_a"), at("slide_a"), at("trigger_a")]), (-22, -12, 0), (0.024, 0.002, 0.118),
            {1: [0, 0, 5, 10, 0], 2: [0, 12, 18, 10, 0], 3: curl, 4: curl, 5: curl},
            {1: (-0.027, 0.040, 0.0), 2: (0.024, 0.038, -0.052), 3: (-0.022, 0.016, 0.010), 4: (-0.022, -0.004, 0.014), 5: (-0.021, -0.024, 0.018)},
            [(1, 3), (2, 3), (3, 2), (3, 3), (4, 2), (4, 3), (5, 2), (5, 3)], 60)
    if not only or "mag" in only:
        first["mag"] = ("mag", hand, Field(flip(mag)), (0, 80, 0), (0.0, -0.118, -0.030),
            {1: [0, 0, 10, 10, 0], 2: [0, 15, 20, 10, 0], 3: [0, 40, 40, 25, 0], 4: [0, 50, 50, 30, 0], 5: [0, 55, 55, 35, 0]},
            {1: (0.018, 0.000, -0.004), 2: (0.0, 0.036, -0.038), 3: (-0.018, 0.022, -0.012), 4: (-0.018, 0.000, -0.002), 5: (-0.018, -0.022, 0.006)},
            [(1, 3), (2, 3), (3, 3), (4, 3), (5, 3)], 30)
    if not only or "rack" in only:
        first["rack"] = ("rack", hand, Field(flip([at("pistol_a"), at("slide_a", (0, 0, SLIDE_LOCK))])), (90, 0, -90), (0.082, 0.076, -0.012),
            {1: [0, 0, 5, 5, 0], 2: [0, 45, 45, 25, 0], 3: [0, 45, 45, 25, 0], 4: [0, 45, 45, 25, 0], 5: [0, 45, 45, 25, 0]},
            {1: (0.021, 0.055, 0.028), 2: (-0.022, 0.046, 0.022), 3: (-0.022, 0.043, 0.002), 4: (-0.022, 0.044, -0.018), 5: (-0.021, 0.049, -0.038)},
            [(1, 3), (2, 3), (3, 3), (4, 3), (5, 3)], 160)
    with ProcessPoolExecutor(3) as ex: old.update(dict(ex.map(fit, first.values())))
    json.dump(old, open(out, "w"), indent=1)


if __name__ == "__main__": main()
