"""Glove and sleeve: geometry from hand.py, textures painted in uv space from the rest position."""
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
from hand import Hand, BONES, norm, normals

step = lambda a, b, v: (lambda t: t * t * (3 - 2 * t))(np.clip((v - a) / (b - a), 0, 1))


def noise3(p, size, seed):
    g = np.random.default_rng(seed).random((48, 48, 48))
    return ndi.map_coordinates(g, (p / size).reshape(-1, 3).T + 100.3, order=1, mode="grid-wrap").reshape(p.shape[:-1]) * 2 - 1


def raster(uv, tri, attrs, size):
    """uv in 0..1 with v down. Returns interpolated attributes and a coverage mask."""
    out = np.zeros((size, size, attrs.shape[1]), np.float32); hit = np.zeros((size, size), bool); px = uv * size - 0.5
    for t in tri:
        a, b, c = px[t]; lo = np.maximum(np.floor(np.minimum(np.minimum(a, b), c)).astype(int), 0); hi = np.minimum(np.ceil(np.maximum(np.maximum(a, b), c)).astype(int) + 1, size)
        if (hi <= lo).any(): continue
        x, y = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1])); d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(d) < 1e-9: continue
        w0 = ((b[1] - c[1]) * (x - c[0]) + (c[0] - b[0]) * (y - c[1])) / d; w1 = ((c[1] - a[1]) * (x - c[0]) + (a[0] - c[0]) * (y - c[1])) / d; w2 = 1 - w0 - w1
        m = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
        out[y[m], x[m]] = w0[m, None] * attrs[t[0]] + w1[m, None] * attrs[t[1]] + w2[m, None] * attrs[t[2]]; hit[y[m], x[m]] = True
    return out, hit


def finish(tex, name, colour, height, rough, ao, hit, metres):
    """metres: size of one texel. height in metres."""
    at = ndi.distance_transform_edt(~hit, return_distances=False, return_indices=True); fill = lambda a: a[at[0], at[1]]
    height, metres = fill(height), ndi.gaussian_filter(fill(metres), 6)
    gx = ndi.sobel(height, 1) / 8 / metres; gy = -ndi.sobel(height, 0) / 8 / metres
    n = norm(np.stack([-gx, -gy, np.ones_like(gx)], -1)) * 0.5 + 0.5
    im = lambda a: Image.fromarray(np.clip(a * 255, 0, 255).astype(np.uint8))
    im(fill(colour)).save(f"{tex}/{name}_c.jpg", quality=94); im(n).save(f"{tex}/{name}_n.jpg", quality=95)
    ao, rough = fill(ao), fill(rough); z = np.zeros_like(ao)
    im(np.stack([ao, rough, z], -1)).save(f"{tex}/{name}_m.jpg", quality=94)
    Image.merge("RGBA", [im(z), im(ao), im(z), im(1 - rough)]).save(f"{tex}/{name}_u.png")


def split(hand, f):
    """Own vertices for uv seams; keeps only the triangles in f."""
    key = np.stack([hand.tri[f].ravel(), hand.trit[f].ravel()], 1); u, inv = np.unique(key, axis=0, return_inverse=True)
    return u[:, 0], pack(hand.uv[u[:, 1]] * [1, -1], hand.p[u[:, 0]], inv.reshape(-1, 3)), inv.reshape(-1, 3)


def pack(uv, p, tri, gap=0.012):
    """Gives every uv island the same texel density and puts them on shelves in one square."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    k, lab = connected_components(coo_matrix((np.ones(len(tri) * 2), (np.r_[tri[:, 0], tri[:, 1]], np.r_[tri[:, 1], tri[:, 2]])), (len(uv),) * 2), False)
    a3 = np.linalg.norm(np.cross(p[tri[:, 1]] - p[tri[:, 0]], p[tri[:, 2]] - p[tri[:, 0]]), axis=1); d1, d2 = uv[tri[:, 1]] - uv[tri[:, 0]], uv[tri[:, 2]] - uv[tri[:, 0]]
    a2 = np.abs(d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]); own = lab[tri[:, 0]]; out = np.zeros_like(uv, float); isl = []
    for i in range(k):
        m = lab == i; q = (uv[m] - uv[m].min(0)) * np.sqrt(a3[own == i].sum() / a2[own == i].sum())
        if np.ptp(q[:, 1]) > np.ptp(q[:, 0]): q = np.column_stack([q[:, 1], np.ptp(q[:, 0]) - q[:, 0]])
        isl.append((m, q))
    isl.sort(key=lambda x: -np.ptp(x[1][:, 1])); best = None
    for wide in np.linspace(0.05, 1.5, 200):
        x = y = row = 0.0; at = []; g = gap * wide
        if max(np.ptp(q[:, 0]) for _, q in isl) + 2 * g > wide: continue
        for m, q in isl:
            w, h = np.ptp(q, 0)
            if x + w + 2 * g > wide: x = 0.0; y += row; row = 0.0
            at.append((x + g, y + g)); x += w + 2 * g; row = max(row, h + 2 * g)
        side = max(wide, y + row)
        if best is None or side < best[0]: best = (side, at)
    for (m, q), o in zip(isl, best[1]): out[m] = (q + o) / best[0]
    return out


def bone_field(hand, p, w):
    """Distance along the owning finger bone to its nearest joint, metres."""
    main = w.argmax(-1); d = np.full(p.shape[:-1], 1.0); wide = np.zeros_like(d)
    for i in (1, 2, 3, 4, 5):
        for j in (2, 3):
            b = f"f{i}{j}"; h = hand.head[b]; ax = norm(hand.tail[b] - h)
            near = np.isin(main, [BONES.index(b), BONES.index(f"f{i}{j-1}")]); s = (p - h) @ ax
            m = near & (np.abs(s) < np.abs(d)); d[m] = s[m]
    return d


def even_wrist(hand):
    """Every ring around the wrist gets one weight, so glove and cuff bend together and do not tear."""
    z = hand.p[:, 2]; m = step(-0.018, 0.004, z)[:, None]; a = step(-0.004, 0.075, z); ring = np.zeros_like(hand.w)
    ring[:, BONES.index("arm")] = a; ring[:, BONES.index("wrist")] = 1 - a; hand.w = hand.w * (1 - m) + ring * m; return hand


def build(raw, tex, size=2048):
    fine, coarse = even_wrist(Hand(raw + "/mh", 2)), Hand(raw + "/mh", 1); parts = {}
    for name in ("glove", "sleeve"):
        def keep(h):
            z = h.p[h.tri][:, :, 2]; return (z.max(1) < 0.040) if name == "glove" else (z.min(1) > 0.012)
        v, uv, tri = split(coarse, keep(coarse)); p0, n0 = coarse.p[v], normals(coarse.p, coarse.tri)[v]
        a3 = np.linalg.norm(np.cross(p0[tri[:, 1]] - p0[tri[:, 0]], p0[tri[:, 2]] - p0[tri[:, 0]]), axis=1).sum()
        d1, d2 = uv[tri[:, 1]] - uv[tri[:, 0]], uv[tri[:, 2]] - uv[tri[:, 0]]; a2 = np.abs(d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]).sum()
        texel = np.sqrt(a3 / a2) / size; print(name, "texel mm", round(texel * 1000, 3))
        A, hit = raster(uv, tri, np.hstack([p0, n0, coarse.w[v]]), size); P, N, W = A[..., :3], norm(A[..., 3:6]), A[..., 6:]
        if name == "glove": paint_glove(coarse, tex, P, N, W, hit, texel)
        else: paint_sleeve(coarse, tex, P, N, hit, texel)
        # final mesh from the finer hand
        v, uv, tri = split(fine, keep(fine)); n = normals(fine.p, fine.tri); p = fine.p + n * lift(fine, name, fine.p, n)[:, None]
        if name == "sleeve": p, n, w, uv, tri = tube(fine, p, v, uv, tri)
        else: n = normals(p, fine.tri)[v]; p, w = p[v], fine.w[v]
        parts[name] = (p, n, uv, tri, w)
        print(name, "triangles", len(tri))
    return coarse, parts


def knuckles(hand, p, n):
    m = np.zeros(p.shape[:-1])
    for i in (2, 3, 4, 5):
        d = (p - hand.head[f"f{i}1"] - np.array([0, 0, 0.004])) / np.array([0.02, 0.0088, 0.0125]); m = np.maximum(m, 1 - (d ** 2).sum(-1) ** 0.5)
    return step(0.0, 0.45, m) * step(0.2, 0.5, n[..., 0])


def lift(hand, name, p, n):
    if name == "glove": return 0.0011 + 0.0022 * knuckles(hand, p, n) + 0.0014 * step(0.016, 0.02, p[:, 2]) * step(0.036, 0.032, p[:, 2]) * 0
    z = p[:, 2]; ring = noise3(p * [0.45, 0.45, 1.9], 0.03, 3) + 0.5 * noise3(p * [0.6, 0.6, 2.2], 0.013, 4)
    return 0.0058 + 0.0034 * ring * step(0.02, 0.05, z) + 0.0016 * step(0.034, 0.030, z)


def tube(hand, p, v, uv, tri):
    """Sleeve: rolls its edge inwards and runs on past the elbow so its end is never seen."""
    w = hand.w[v]; q = p[v]; n0 = normals(p, hand.tri)[v]
    key = np.round(hand.p[v] * 1e6).astype(np.int64); _, inv = np.unique(key, axis=0, return_inverse=True); inv = inv.ravel()
    e = np.sort(inv[np.stack([tri, np.roll(tri, -1, 1)], -1)].reshape(-1, 2), 1); E = np.stack([tri, np.roll(tri, -1, 1)], -1).reshape(-1, 2)
    _, ei, ec = np.unique(e, axis=0, return_inverse=True, return_counts=True); b = E[ec[ei.ravel()] == 1]
    rim = np.isin(inv, np.unique(b if len(b) == 0 else inv[b])) & (q[:, 2] < 0.06); q[rim, 2] = 0.018      # straight cuff
    Q, NN, WW, UU, TT = [q], [n0], [w], [uv], [tri]; base = len(q); axis = norm(hand.head["arm"])
    from scipy.spatial import cKDTree
    rest = hand.p[v]; tree = cKDTree(rest); inside = lambda k, back: uv[tree.query(rest[k] - axis * back)[1]]
    for a, c in b:
        cuff = q[a][2] < 0.06
        if cuff: rows = [(lambda k: q[k], 1, lambda k: uv[k]), (lambda k: q[k] - n0[k] * 0.005 + [0, 0, 0.012], -1, lambda k: uv[k] + 0.01)]
        else: rows = [(lambda k, i=i: q[k] + axis * 0.08 * i + n0[k] * 0.005 * i, 1, lambda k, i=i: inside(k, 0.08 * (i % 2))) for i in range(5)]   # cloth mirrored back and forth
        for (f0, s0, u0), (f1, s1, u1) in zip(rows, rows[1:]):
            Q.append([f0(a), f0(c), f1(c), f1(a)]); NN.append([s0 * n0[a], s0 * n0[c], s1 * n0[c], s1 * n0[a]]); WW.append(w[[a, c, c, a]])
            UU.append([u0(a), u0(c), u1(c), u1(a)]); TT.append([[base, base + 2, base + 1], [base, base + 3, base + 2]]); base += 4
    return np.vstack(Q), np.vstack(NN), np.vstack(WW), np.vstack(UU), np.vstack(TT)


def paint_glove(hand, tex, P, N, W, hit, texel):
    mm = np.full(hit.shape, texel); y, z, x = P[..., 1], P[..., 2], P[..., 0]
    palm = step(0.10, -0.10, N[..., 0] + 0.10 * noise3(P, 0.02, 1)); palm = np.where(z > 0.004, 0, palm)
    joint = bone_field(hand, P, W); tip = np.isin(W.argmax(-1), [BONES.index(f"f{i}3") for i in (1, 2, 3, 4, 5)])
    # knitted back, suede palm
    a = 2 * np.pi / 0.00095; u1 = np.where(np.abs(N[..., 0]) > 0.6, y, x); knit = np.sin(a * (u1 + 0.35 * z)) * np.sin(a * (0.35 * u1 - z) * 1.0)
    grain = noise3(P, 0.0007, 5) * 0.6 + noise3(P, 0.0016, 6)
    H = 0.00004 * knit * (1 - palm) + 0.00006 * grain * palm
    # bending wrinkles at the finger joints, cloth folds elsewhere
    env = np.exp(-(joint / 0.0048) ** 2) * np.where(np.abs(joint) < 0.5, 1, 0)
    H += env * 0.00017 * np.sin(joint * 2 * np.pi / 0.0031 + 1.4 * noise3(P, 0.006, 7))
    H += 0.00055 * noise3(P * [1, 1, 0.5], 0.0065, 8) + 0.0008 * noise3(P, 0.015, 9)
    # seams: palm edge, fingertip caps, cuff band
    seam = np.zeros(hit.shape)
    thread = np.zeros(hit.shape)
    for mask in (palm > 0.5, (joint > 0.006) & tip & (N[..., 0] > -0.2), z > 0.004):
        edge = np.abs(ndi.distance_transform_edt(mask) - ndi.distance_transform_edt(~mask)) * texel
        edge = np.where(np.abs(ndi.gaussian_filter(hit.astype(float), 3) - 1) > 0.02, 1, edge)
        seam = np.maximum(seam, np.exp(-(edge / 0.0005) ** 2))
        line = np.exp(-((edge - 0.0016) / 0.00028) ** 2); dash = step(-0.2, 0.2, np.sin((z * 1.0 + y * 0.8 + x * 0.6) * 2 * np.pi / 0.0026))
        thread = np.maximum(thread, line * dash)
    H += -0.0007 * seam + 0.00028 * thread
    k = knuckles(hand, P, N); rib = step(-0.3, 0.3, np.sin(z * 2 * np.pi / 0.0042)); H += 0.0005 * step(0.15, 0.4, k) + 0.0004 * k * rib
    cuff = step(0.004, 0.006, z); H += cuff * 0.0004 * np.sin(np.arctan2(y, x + 0.01) * 70)
    # colour
    dirt = 0.5 + 0.5 * noise3(P, 0.02, 10); wear = step(0.1, 0.9, noise3(P, 0.009, 11))
    back = np.array([0.034, 0.037, 0.035]) * (1 + 0.22 * knit[..., None]); suede = np.array([0.120, 0.080, 0.048]) * (1 + 0.18 * grain[..., None])
    C = back * (1 - palm[..., None]) + suede * palm[..., None]
    C = C * (0.80 + 0.32 * dirt[..., None]); C = C * (1 - 0.35 * (palm * wear)[..., None]) + 0.006 * wear[..., None]
    C = np.where((k > 0.15)[..., None], np.array([0.016, 0.016, 0.018]) * (1 + 0.5 * rib[..., None] * k[..., None]), C)
    C = C * (1 - 0.35 * cuff[..., None]); C = C * (1 - 0.6 * seam[..., None]); C = C * (1 - thread[..., None]) + np.array([0.16, 0.13, 0.085]) * thread[..., None]
    low = H - ndi.gaussian_filter(H, 9); ao = np.clip(1 + low * 420, 0.45, 1); C = C * (0.65 + 0.35 * ao[..., None])
    R = np.where(k > 0.15, 0.52, 0.86 - 0.16 * palm - 0.12 * palm * wear)
    finish(tex, "glove", np.clip(C, 0, 1) ** (1 / 2.2) * 1.0, H, R, ao, hit, mm)


def paint_sleeve(hand, tex, P, N, hit, texel):
    mm = np.full(hit.shape, texel); ang = np.arctan2(P[..., 1], P[..., 0] + 0.02); z = P[..., 2]
    a = 2 * np.pi / 0.0011; u = ang * 0.032; twill = np.sin(a * (u + z)); grid = np.maximum(step(0.955, 0.995, np.cos(2 * np.pi * u / 0.0052)), step(0.955, 0.995, np.cos(2 * np.pi * z / 0.0052)))
    H = 0.00002 * twill + 0.00005 * grid + 0.0012 * noise3(P * [0.5, 0.5, 1.7], 0.012, 21) + 0.0007 * noise3(P * [0.6, 0.6, 1.5], 0.005, 22)
    hem = np.exp(-((z - 0.036) / 0.0005) ** 2); thread = np.exp(-((z - 0.033) / 0.0003) ** 2) * step(-0.2, 0.2, np.sin(u * 2 * np.pi / 0.003)); H += -0.0006 * hem + 0.0002 * thread
    dirt = noise3(P, 0.03, 23); C = np.array([0.052, 0.056, 0.033]) * (1 + 0.14 * twill + 0.10 * grid + 0.22 * dirt)[..., None]
    C = C * (1 - 0.5 * hem[..., None]) * (1 - thread[..., None]) + np.array([0.09, 0.09, 0.06]) * thread[..., None]
    ao = np.clip(1 + (H - ndi.gaussian_filter(H, 25)) * 350, 0.5, 1); C = C * (0.6 + 0.4 * ao[..., None])
    finish(tex, "sleeve", np.clip(C, 0, 1) ** (1 / 2.2), H, np.full(hit.shape, 0.88), ao, hit, mm)
