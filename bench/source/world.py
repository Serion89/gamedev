"""Builds the scene that both engines load: meshes with LODs, textures and every placement.

    python world.py <raw folder> <pack folder>

Raw folder: ph/ (Poly Haven glTF), extra/ (2k textures), sky/ (one .hdr). All CC0.
Space: metres, Y up, right-handed, the camera looks along -Z, the water is at y = 0.
"""
import json, os, sys
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from gltf import Gltf

RAW, OUT = sys.argv[1:3]
os.makedirs(OUT + "/tex", exist_ok=True)
rng = np.random.default_rng(7)
blob, meshes, materials, places = bytearray(), {}, {}, {}


def norm(v): return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


# ------------------------------------------------------------------ pack
def add_mesh(name, lods, ends):
    """lods: list of [(material, pos, nrm, uv, tris)], ends: distance where each LOD stops."""
    out = []
    for lod in lods:
        subs = []
        for mat, p, n, uv, t in lod:
            used, inv = np.unique(t.ravel(), return_inverse=True)
            subs.append(dict(mat=mat, at=len(blob), verts=len(used), indices=len(inv)))
            for block in (p[used], n[used], uv[used]): blob.extend(block.astype("<f4").tobytes())   # positions, normals, uvs
            blob.extend(inv.astype("<u4").tobytes())
        out.append(subs)
    meshes[name] = dict(lods=out, ends=ends)
    print(f"{name:22}", " / ".join(str(sum(s["indices"] // 3 for s in l)) for l in out))


def save(img, name): img.save(f"{OUT}/tex/{name}", quality=93); return name


def material(name, diff, nor, arm, alpha=None, size=2048, **extra):
    """Colour (with alpha), normal, and two packings of ao/roughness/metal."""
    c = Image.open(diff).convert("RGB").resize((size, size), 1)
    if alpha:
        a = Image.open(alpha).convert("L").resize((size, size), 1)
        solid = np.asarray(a) > 100
        at = ndi.distance_transform_edt(~solid, return_distances=False, return_indices=True)
        c = Image.fromarray(np.asarray(c)[at[0], at[1]]); c.putalpha(a)
        col = save(c, name + "_c.png")
    else: col = save(c, name + "_c.jpg")
    save(Image.open(nor).convert("RGB").resize((size, size), 1), name + "_n.jpg")
    m = Image.open(arm).convert("RGB").resize((size, size), 1)
    if "_arm" not in arm: m = Image.merge("RGB", (Image.new("L", m.size, 255), m.split()[1], Image.new("L", m.size, 0)))
    pack_arm(name, m)
    materials[name] = dict(color=col, alpha=bool(alpha), **extra)


def model_maps(path):
    g = Gltf(path); m = g.d["materials"][0]; p = m["pbrMetallicRoughness"]
    return g.tex(p["baseColorTexture"]), g.tex(m["normalTexture"]), g.tex(p["metallicRoughnessTexture"])


def pack_arm(name, m):
    ao, ro, me = m.split()
    save(m, name + "_m.jpg")                                      # Godot: ao, roughness, metal
    Image.merge("RGBA", (me, ao, Image.new("L", m.size, 0), ro.point(lambda v: 255 - v))).save(f"{OUT}/tex/{name}_u.png")  # HDRP mask map


# ------------------------------------------------------------------ simplify
def cluster(p, n, uv, t, target):
    """Vertex clustering: grid size found by bisection, uv seams kept by splitting on uv cell."""
    for cells, bend in ((6, 0.9), (2, 0.5), (0, 0)):
        best = search(p, n, uv, t, target, cells, bend)
        if best: break
    inv, cnt, f = best
    avg = lambda a: np.stack([np.bincount(inv, a[:, k], len(cnt)) / cnt for k in range(a.shape[1])], 1)
    return avg(p), norm(avg(n)), avg(uv), np.unique(np.sort(f, 1), axis=0, return_index=True)[1], f


def search(p, n, uv, t, target, cells, bend):
    lo, hi = 1e-4, np.ptp(p, 0).max()
    best = None
    for _ in range(14):
        g = (lo * hi) ** 0.5
        key = np.hstack([np.floor(p / g), np.floor(uv * cells), np.round(n * bend)]).astype(np.int64)
        _, inv, cnt = np.unique(key, axis=0, return_inverse=True, return_counts=True)
        inv = inv.ravel(); f = inv[t]
        f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])]
        if len(f) > target: lo = g
        else: hi = g; best = (inv, cnt, f)
    return best


def simpler(part, target):
    mat, p, n, uv, t = part
    if len(t) <= target: return part
    # weld by position first so clusters do not open cracks
    q, nn, uu, keep, f = cluster(p.astype(float), n.astype(float), uv.astype(float), t, target)
    return mat, q, nn, uu, f[np.sort(keep)]


def simple_model(asset, name_filter, mat, ends, targets, scale=1.0, sink=0.0):
    for name, T, m, p, n, uv, t in Gltf(f"{RAW}/ph/{asset}/{asset}.gltf").parts():
        if name_filter and not name_filter(name): continue
        c = (p.min(0) + p.max(0)) / 2; c[1] = p[:, 1].min() + sink * np.ptp(p[:, 1])
        q = (p - c) * scale
        add_mesh(name.replace("_LOD0", ""), [[simpler((mat, q, n, uv, t), k)] for k in targets], ends)


# ------------------------------------------------------------------ trees from twig cards
SPRAYS = None


def find_sprays():
    a = np.asarray(Image.open(f"{RAW}/extra/fir_sapling_medium_twigs_alpha.png").convert("L").resize((1024, 1024), 1)) > 90
    a[:, :170] = False; a[760:] = False            # bark strip, single needles and twigs
    lab, k = ndi.label(ndi.binary_dilation(a, iterations=5))
    out = []
    for s in ndi.find_objects(lab):
        h, w = s[0].stop - s[0].start, s[1].stop - s[1].start
        if h > 150: out.append((s[1].start / 1024, s[0].start / 1024, s[1].stop / 1024, s[0].stop / 1024, w / h))
    print("sprays", len(out)); return out


def fir(asset, idx, scale, budget, ends, tag):
    global SPRAYS
    SPRAYS = SPRAYS or find_sprays()
    parts = list(Gltf(f"{RAW}/ph/{asset}/{asset}.gltf").parts())
    names = sorted({p[0] for p in parts})
    wood, stems = [], None
    for name, T, m, p, n, uv, t in parts:
        if name != names[idx]: continue
        if "twigs" not in m["name"]:
            wood.append(("fir_bark", p * scale, n, uv * [2.0, 1.0] if "dead" not in m["name"] else uv, t)); continue
        _, inv = np.unique(np.round(p * 1e5).astype(np.int64), axis=0, return_inverse=True); inv = inv.ravel(); g = inv[t]
        c = coo_matrix((np.ones(len(g) * 2), (np.r_[g[:, 0], g[:, 1]], np.r_[g[:, 1], g[:, 2]])), (inv.max() + 1,) * 2)
        _, lab = connected_components(c, False)
        lab = lab[inv]; size = np.bincount(lab[t[:, 0]])
        stems = []
        for s in np.flatnonzero(size > 30):
            q = p[lab == s]; mid = q.mean(0)
            d = np.linalg.svd(q - mid, full_matrices=False)[2][0]
            k = (q - mid) @ d; a, b = mid + d * k.min(), mid + d * k.max()
            if np.hypot(a[0], a[2]) - 0.3 * a[1] > np.hypot(b[0], b[2]) - 0.3 * b[1]: a, b = b, a
            stems.append((a, b))
        stems = np.array(stems)
    length = np.linalg.norm(stems[:, 1] - stems[:, 0], axis=1)
    print(asset, idx, "stems", len(stems), "length", np.percentile(length, [5, 50, 95]).round(3))
    slim = np.array([0.66, 1.0, 0.66]) if "medium" in asset else np.ones(3)       # a grown fir is a spire, not a bush
    wood = [(m, p * slim, n, uv, t) for m, p, n, uv, t in wood]; stems = stems * slim
    height = max(p[1][:, 1].max() for p in wood)
    r = np.random.default_rng(idx + 1)

    def cards(count, grow, cross):
        pick = r.permutation(len(stems))[:count]
        P, N, U, F = [], [], [], []
        for s in pick:
            a, b = stems[s] * scale
            L = np.linalg.norm(b - a); d = (b - a) / L; L = L * grow
            u0, v0, u1, v1, asp = SPRAYS[r.integers(len(SPRAYS))]
            side = norm(np.cross(d, [0, 1, 0]) + r.normal(0, 0.25, 3)); side = norm(side - d * (side @ d))
            for k in range(cross):
                w = side if k == 0 else np.cross(d, side)
                w = w * L * asp * (0.5 if k == 0 else 0.42)
                nn = np.cross(w, d); nn = norm(nn if nn[1] > 0 else -nn)
                droop = np.array([0, -0.12 * L, 0]); base = len(P)
                for t, q in ((0, a - d * L * 0.06), (0.5, a + d * L * 0.5), (1, a + d * L + droop)):
                    for s2 in (-1, 1):
                        x = q + w * s2
                        out = norm(np.array([x[0], 0.35 * (x[1] - height * 0.35), x[2]]))
                        P.append(x); N.append(norm(nn * 0.55 + out * 0.6 + [0, 0.15, 0]))
                        U.append(((u0 if s2 < 0 else u1), v1 + (v0 - v1) * t))
                for z in (0, 2): F += [(base + z, base + z + 1, base + z + 3), (base + z, base + z + 3, base + z + 2)]
        return "fir_twigs", np.array(P), np.array(N), np.array(U), np.array(F)

    n = len(stems); lods = []
    for frac, grow, cross, bark in budget:
        lods.append([simpler(w, max(60, int(len(w[4]) * bark))) for w in wood if bark > 0.2 or len(w[4]) > 2000 or w is wood[0]]
                    + [cards(min(n, int(n * frac)), grow, cross)])
    add_mesh(tag, lods, ends)


# ------------------------------------------------------------------ ground
def noise(x, z, step, seed):
    g = np.random.default_rng(seed).random((256, 256))
    return ndi.map_coordinates(g, [np.asarray(x) / step + 91.3, np.asarray(z) / step + 47.7], order=3, mode="grid-wrap") * 2 - 1


def shore(x, z):
    """Signed distance to the lake edge in metres, > 0 on land."""
    a = np.arctan2((z + 47) / 41, x / 60)
    r = np.hypot(x / 60, (z + 47) / 41)
    wob = 0.10 * np.sin(3 * a + 1.0) + 0.06 * np.sin(5 * a + 2.2) + 0.035 * np.sin(9 * a)
    fade = np.clip((np.hypot(x, z) - 6) / 25, 0, 1)
    return (r - 1 - wob * fade) * 45 + 0.35 * noise(x, z, 2.3, 5)


def height(x, z):
    d = shore(x, z); far = np.hypot(x, z)
    land = 0.62 * (1 - np.exp(-np.maximum(d, 0) / 3.2)) + 0.045 * np.maximum(d - 8, 0) + 0.0042 * np.maximum(d - 14, 0) ** 2
    land = np.minimum(land, 24 + 0.05 * d) + 1.2 * noise(x, z, 19, 1) * np.clip((d - 6) / 20, 0, 1)
    h = np.where(d > 0, land, np.maximum(d * 0.16, -3.0))
    small = 0.09 * noise(x, z, 1.9, 2) + 0.035 * noise(x, z, 0.55, 3)
    return h + small * np.clip(np.abs(d) / 1.5, 0.15, 1)


def ground():
    k = np.linspace(-1, 1, 361)
    ax = np.sinh(k * 5.2) / np.sinh(5.2) * 150
    near = 14.0
    ax[np.argmin(abs(ax - near))] = near; ax[np.argmin(abs(ax + near))] = -near
    X, Z = np.meshgrid(ax, ax, indexing="ij"); Y = height(X, Z)
    e = 0.05
    n = norm(np.stack([-(height(X + e, Z) - height(X - e, Z)) / (2 * e), np.ones_like(X), -(height(X, Z + e) - height(X, Z - e)) / (2 * e)], -1)).reshape(-1, 3)
    p = np.stack([X, Y, Z], -1).reshape(-1, 3)
    m = len(ax); i = np.arange(m * m).reshape(m, m)
    q = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4)
    inner = (np.abs(p[q][:, :, [0, 2]]).max((1, 2)) <= near + 1e-6)
    tri = lambda q: np.vstack([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])
    parts = [("ground_near", p, n, p[:, [0, 2]] / (2 * near) + 0.5, tri(q[inner])), ("ground_far", p, n, p[:, [0, 2]] / 300 + 0.5, tri(q[~inner]))]
    add_mesh("ground", [parts], [1e9])
    for name, half in (("ground_near", near), ("ground_far", 150.0)):
        if "--keep-maps" in sys.argv and os.path.exists(f"{OUT}/tex/{name}_u.png"): materials[name] = dict(color=name + "_c.jpg", alpha=False)
        else: ground_maps(name, half)


def ground_maps(name, half, size=4096):
    """One baked map per patch: forest floor, leaf mud, wet gravel, mixed by shore distance and noise."""
    c = (np.arange(size) + 0.5) / size * 2 * half - half
    X, Z = np.meshgrid(c, c)                       # image row = z, column = x
    s = 1024 if size == 4096 else size; k = size // s
    lo = lambda f: np.asarray(Image.fromarray(f(X[::k, ::k], Z[::k, ::k]).astype(np.float32)).resize((size, size), 2))
    d, n1, n2 = lo(shore), lo(lambda x, z: noise(x, z, 1.7, 11)), lo(lambda x, z: noise(x, z, 0.23, 12))
    n3 = lo(lambda x, z: noise(x, z, 9.0, 13))
    layers = [("forrest_ground_01", 2.6), ("brown_mud_leaves_01", 2.2), ("coast_sand_rocks_02", 2.4)]
    step = lambda a, b, v: (lambda t: t * t * (3 - 2 * t))(np.clip((v - a) / (b - a), 0, 1))
    beach = 1 - step(1.1, 2.6, d + n1 * 0.9 + n2 * 0.5)
    leaves = step(-0.1, 0.45, n3 + n2 * 0.4 + n1 * 0.3) * (1 - beach)
    w = np.stack([1 - beach - leaves, leaves, beach])
    wet = 1 - step(0.05, 0.75, d + n2 * 0.25)
    far = half > 50
    for kind, suffix in (("diffuse", "_c"), ("nor_gl", "_n"), ("arm", "_m")):
        acc = np.zeros((size, size, 3), np.float32)
        for (tex, metres), wi in zip(layers, w):
            im = Image.open(f"{RAW}/extra/{tex}_{kind}.jpg").convert("RGB")
            if far: im = im.resize((64, 64), 4)
            a = np.asarray(im, np.float32); t = a.shape[0]
            iu, iv = (X / metres * t).astype(int) % t, (Z / metres * t).astype(int) % t
            acc += a[iv, iu] * wi[..., None]
        if kind == "diffuse":
            acc *= (1 - 0.5 * wet)[..., None] * (1 + 0.14 * n1 + 0.10 * n3)[..., None]
            if far: acc *= 0.85
        if kind == "arm":
            acc[..., 1] = acc[..., 1] * (1 - 0.62 * wet); acc[..., 2] = 0
        img = Image.fromarray(np.clip(acc, 0, 255).astype(np.uint8))
        if far and kind != "diffuse": img = img.resize((1024, 1024), 1)
        save(img, name + suffix + ".jpg")
        if kind == "arm": pack_arm(name, img)
    materials[name] = dict(color=name + "_c.jpg", alpha=False)


# ------------------------------------------------------------------ placing
def put(name, x, z, scale, yaw=None, tilt=0.03, sink=0.0, y=None):
    n = len(x); yaw = rng.random(n) * 360 if yaw is None else np.broadcast_to(yaw, n)
    ry = np.radians(yaw) / 2; tx, tz = rng.normal(0, tilt, (2, n)) / 2
    qy = np.stack([0 * ry, np.sin(ry), 0 * ry, np.cos(ry)], 1); qt = norm(np.stack([tx, 0 * tx, tz, np.ones(n)], 1))
    a, b = qt.T, qy.T                                             # tilt after yaw
    q = np.stack([a[3]*b[0]+a[0]*b[3]+a[1]*b[2]-a[2]*b[1], a[3]*b[1]-a[0]*b[2]+a[1]*b[3]+a[2]*b[0], a[3]*b[2]+a[0]*b[1]-a[1]*b[0]+a[2]*b[3], a[3]*b[3]-a[0]*b[0]-a[1]*b[1]-a[2]*b[2]], 1)
    h = (height(x, z) if y is None else y) - sink
    places.setdefault(name, []).append(np.column_stack([x, np.broadcast_to(h, n), z, q, np.broadcast_to(scale, n)]))


def scatter(count, keep, lim=125, near=None, gap=0.0, taken=None):
    x, z = (rng.uniform(-lim, lim, (2, count)) if near is None else near(count))
    d = shore(x, z); ok = keep(x, z, d); x, z = x[ok], z[ok]
    if gap:
        from scipy.spatial import cKDTree
        out = list(taken or [])
        base = len(out); tree = {}
        for a, b in zip(x, z):
            c = (int(a // gap), int(b // gap))
            if any((a - u) ** 2 + (b - v) ** 2 < gap * gap for i in (-1, 0, 1) for j in (-1, 0, 1) for u, v in tree.get((c[0] + i, c[1] + j), ())): continue
            tree.setdefault(c, []).append((a, b)); out.append((a, b))
        x, z = np.array(out[base:]).T
    return x, z


def view_clear(x, z):
    """Keeps the corridor from the camera to the lake open."""
    ang = np.degrees(np.arctan2(x, -z)); r = np.hypot(x, z)
    return ~((np.abs(ang) < 40) & (z < 0) & (r < 40)) & (r > 8.5)


def dress():
    trees = ["fir_a", "fir_b", "fir_c"]
    x, z = scatter(9000, lambda x, z, d: (d > 3.5) & view_clear(x, z) & (rng.random(len(x)) < np.clip(0.35 + 0.5 * noise(x, z, 14, 21) + d / 60, 0.1, 1)), gap=3.1)
    kind = rng.integers(0, 3, len(x))
    for i, t in enumerate(trees):
        m = kind == i; put(t, x[m], z[m], rng.uniform(1.5, 2.7, m.sum()) * [1, 1.15, 1.45][i], sink=0.1)
    print("trees", len(x))
    # hand-placed frame: large firs left and right
    for t, a, b, s in (("fir_a", -9.4, -10.5, 2.3), ("fir_b", 11.2, -11.5, 2.4), ("fir_c", 8.6, -7.4, 1.3), ("fir_c", -7.0, -6.2, 0.9)):
        put(t, np.array([a]), np.array([b]), s, sink=0.1)
    disc = lambda r: (lambda n: (lambda a, q: (np.sin(a) * q, -np.cos(a) * q))(rng.uniform(-np.pi, np.pi, n), r * np.sqrt(rng.random(n))))
    x, z = scatter(1500, lambda x, z, d: (d > 1.6) & (np.hypot(x, z) > 2.4) & ((np.abs(np.degrees(np.arctan2(x, -z))) > 24) | (z > 0) | (d > 20)), near=disc(60), gap=1.2)
    k = rng.integers(0, 3, len(x))
    for i, t in enumerate(("fir_sapling_a", "fir_sapling_b", "fir_sapling_c")): put(t, x[k == i], z[k == i], rng.uniform(0.7, 1.9, (k == i).sum()))
    x, z = scatter(6000, lambda x, z, d: (d > 1.5) & (noise(x, z, 3.1, 31) > -0.05) & (np.hypot(x, z) > 1.6), near=disc(38), gap=0.5)
    k = rng.integers(0, 4, len(x)); print("ferns", len(x))
    for i in range(4): put("fern_02_" + "abcd"[i], x[k == i], z[k == i], rng.uniform(0.7, 1.5, (k == i).sum()), tilt=0.12, sink=0.01)
    grass = ["grass_medium_01_" + g for g in ("tall_a", "tall_b", "mid_a", "mid_b", "mid_c", "small_a", "small_b", "tall_c")]
    x, z = scatter(42000, lambda x, z, d: (d > 0.55) & (noise(x, z, 1.5, 41) + 0.5 * noise(x, z, 6, 42) + np.clip(1 - np.abs(d - 2.2) / 2.5, 0, 1) * 0.55 > 0.12), near=disc(30))
    k = rng.integers(0, 8, len(x)); print("grass", len(x))
    for i, g in enumerate(grass): put(g, x[k == i], z[k == i], rng.uniform(0.9, 2.1, (k == i).sum()), tilt=0.1, sink=0.006)
    # rocks: along the water line, big ones half sunk
    rocks = [m for m in meshes if m.startswith("rock_moss")]
    x, z = scatter(5200, lambda x, z, d: (np.abs(d - 0.1) < 1.3) & (np.hypot(x, z) > 2.8) & (noise(x, z, 4, 51) > -0.1), near=lambda n: (rng.uniform(-75, 75, n), rng.uniform(-100, 6, n)), gap=1.1)
    k = rng.integers(0, len(rocks), len(x)); print("rocks", len(x))
    for i, g in enumerate(rocks): put(g, x[k == i], z[k == i], rng.uniform(0.12, 0.62, (k == i).sum()) ** 1.25, tilt=0.18, sink=0.06)
    x, z = scatter(260, lambda x, z, d: (d > 5) & view_clear(x, z), lim=60, gap=5)
    k = rng.integers(0, len(rocks), len(x))
    for i, g in enumerate(rocks): put(g, x[k == i], z[k == i], rng.uniform(0.5, 1.5, (k == i).sum()), tilt=0.1, sink=0.25)
    one = lambda n, x, z, s, yaw, sink=0.0, tilt=0.0, y=None: put(n, np.array([x]), np.array([z]), s, np.array([yaw]), tilt, sink, y)
    one("boulder_01", 3.9, -6.6, 1.25, 40, 0.25); one("boulder_01", -14, -16, 1.8, 120, 0.4)
    one("rock_moss_set_01_rock04", -2.9, -7.6, 0.62, 200, 0.12); one("rock_moss_set_01_rock01", 1.6, -9.4, 0.45, 80, 0.10)
    one("dead_tree_trunk", -3.0, -5.1, 1.35, 62, 0.05); one("root_cluster_01", 7.4, -6.6, 0.8, 200, 0.12)
    one("tree_stump_01", 2.35, -3.7, 0.85, 20, 0.04)


def main():
    P, E = f"{RAW}/ph", f"{RAW}/extra"
    f = E + "/fir_sapling_medium_"
    material("fir_twigs", f + "twigs_diff.jpg", f + "twigs_nor_gl.jpg", f + "twigs_arm.jpg", f + "twigs_alpha.png", leaf=0.5)
    material("fir_bark", f + "branches_diff.jpg", f + "branches_nor_gl.jpg", f + "branches_arm.jpg")
    for a, leaf in (("grass_medium_01", 0.7), ("fern_02", 0.6)):
        material(a, f"{E}/{a}_diffuse.jpg", f"{E}/{a}_nor_gl.jpg", f"{E}/{a}_arm.jpg", f"{E}/{a}_alpha.png", leaf=leaf)
    for a in ("rock_moss_set_01", "rock_moss_set_02", "boulder_01", "dead_tree_trunk", "tree_stump_01", "root_cluster_01"):
        material(a, *model_maps(f"{P}/{a}/{a}.gltf"), size=1024)
    ground()
    far = 220
    for i, t in enumerate("abc"):
        fir("fir_sapling_medium", i, 1.0, [(1, 1.35, 2, 1), (0.85, 1.45, 1, 0.35), (0.5, 1.8, 1, 0.12), (0.26, 2.3, 1, 0.06)], [14, 34, 75, far], "fir_" + t)
        fir("fir_sapling", i, 1.0, [(1, 1.3, 2, 1), (0.6, 1.7, 1, 0.5)], [10, 45], "fir_sapling_" + t)
    simple_model("grass_medium_01", lambda n: any(g in n for g in ("tall_", "mid_", "small_")), "grass_medium_01", [9, 26], [1200, 120])
    simple_model("fern_02", None, "fern_02", [12, 36], [2400, 420])
    for a in ("rock_moss_set_01", "rock_moss_set_02"): simple_model(a, None, a, [9, 30, 130], [11000, 2200, 400])
    simple_model("boulder_01", None, "boulder_01", [12, 40, 130], [40000, 6000, 900])
    for a in ("dead_tree_trunk", "tree_stump_01", "root_cluster_01"): simple_model(a, None, a, [14, 60], [60000, 8000])
    dress()
    data = {k: np.vstack(v) for k, v in places.items()}
    json.dump(dict(meshes=meshes, materials=materials, places={k: np.round(v, 4).tolist() for k, v in data.items()},
                   ground_at_camera=float(height(np.array([0.0]), np.array([0.0]))[0])), open(OUT + "/world.json", "w"))
    open(OUT + "/world.bin", "wb").write(blob)
    print("instances", sum(len(v) for v in data.values()), "bin MB", len(blob) / 1e6)


if __name__ == "__main__": main()
