"""Bakes an empty pistol reload, first person, 60 fps, for any engine.

    python reload.py <raw folder> <pack folder> <grips.json>

Beats: ready, press, magazine drops, hand to the pouch, find the well, seat, over the slide, pull, let go, settle.
Keys give the target of the gun, springs follow it, impacts kick the springs. Hands hang on what they hold.
All results are in camera space: metres, X right, Y up, -Z forward.
"""
import json, sys
import numpy as np
from PIL import Image
from scipy.spatial.transform import Rotation as Rot, Slerp
from hand import Hand, BONES, norm
from grip import gun_parts, SLIDE_LOCK, SLIDE_BACK
from glove import build, noise3
from world import material, blob, materials, meshes, add_mesh   # shared pack helpers

FPS, LENGTH = 60, 3.0
PRESS, DROP, SEAT, PULL, RELEASE = 0.34, 0.38, 1.32, 1.86, 2.02
REST, REST_R = np.array([0.108, -0.078, -0.345]), np.array([5.0, 36.0, -7.0])            # pitch, yaw, roll; turned far enough to see the length of the barrel
WORK, WORK_R = np.array([0.040, -0.040, -0.350]), np.array([16.0, 24.0, -30.0])
RACK, RACK_R = np.array([0.050, -0.088, -0.345]), np.array([7.0, 28.0, -11.0])
WELL = norm(np.array([0.0, 0.976, -0.216])); MAG_AT = np.array([0.0, -0.002, 0.0])
smooth = lambda a, b, t: (lambda x: x * x * x * (x * (6 * x - 15) + 10))(np.clip((t - a) / (b - a), 0, 1))
euler = lambda r: Rot.from_euler("YXZ", [r[1], r[0], r[2]], degrees=True)


def curve(t, keys):
    """Hermite through the keys, flat at both ends."""
    if t <= keys[0][0]: return np.array(keys[0][1], float)
    for i in range(1, len(keys)):
        if t > keys[i][0]: continue
        (ta, a), (tb, b) = keys[i - 1], keys[i]; a, b = np.array(a, float), np.array(b, float); s = tb - ta; ma = mb = 0 * a
        if i > 1: ma = (b - keys[i - 2][1]) / (tb - keys[i - 2][0]) * s * 0.6
        if i < len(keys) - 1: mb = (np.array(keys[i + 1][1]) - a) / (keys[i + 1][0] - ta) * s * 0.6
        u = (t - ta) / s
        return a * (2*u**3 - 3*u*u + 1) + ma * (u**3 - 2*u*u + u) + b * (3*u*u - 2*u**3) + mb * (u**3 - u*u)
    return np.array(keys[-1][1], float)


class T:
    """Rigid transform."""
    def __init__(s, r=None, p=(0, 0, 0)): s.r = r or Rot.identity(); s.p = np.array(p, float)
    def __matmul__(s, o): return T(s.r * o.r, s.r.apply(o.p) + s.p)
    def row(s): return np.round(np.r_[s.p, s.r.as_quat()], 6).tolist()


def mix(a, b, u, bow=(0, 0, 0)):
    return T(Slerp([0, 1], Rot.concatenate([a.r, b.r]))(u), a.p + (b.p - a.p) * u + np.array(bow) * np.sin(np.pi * u))


def slide_at(t):
    if t < PULL: return SLIDE_LOCK
    if t < RELEASE: return SLIDE_LOCK + (SLIDE_BACK - SLIDE_LOCK) * smooth(PULL, PULL + 0.12, t)
    return SLIDE_BACK * (1 - min((t - RELEASE) / 0.045, 1.0) ** 2)


def simulate():
    """Gun and camera springs at 960 Hz, sampled at FPS."""
    pos, rot, v, w, cam, cv = REST.copy(), REST_R.copy(), np.zeros(3), np.zeros(3), np.zeros(3), np.zeros(3)
    events = [(PRESS, (0, 0, 0), (0, 0, -55), (0, 0, 0)),
              (DROP, (0, 0.05, 0), (25, 0, 0), (3, 0, 0)),
              (1.16, (0.05, 0.10, 0), (20, -30, 25), (3, -2, 0)),                         # the magazine finds the lip of the well
              (SEAT, (0.03, 0.80, 0.03), (260, 0, 70), (34, 0, 10)),                      # palm drives it home
              (PULL, (0, -0.02, 0.28), (-60, 25, 0), (0, 4, 0)),
              (RELEASE + 0.045, (0, 0.06, -0.62), (-240, 25, 20), (-26, 7, 5))]           # slide hits its stop
    kp = [[0, REST], [0.13, REST + [0.004, -0.010, 0.010]], [0.44, WORK], [0.95, WORK + [-0.002, 0.005, 0]], [1.24, WORK + [0, -0.006, 0.002]], [1.44, WORK], [1.76, RACK], [2.06, RACK], [2.44, REST + [0, 0.004, 0]], [2.75, REST], [LENGTH, REST]]
    kr = [[0, REST_R], [0.13, REST_R + [-3, 0, 4]], [0.44, WORK_R], [0.95, WORK_R + [1.5, 1, -2]], [1.24, WORK_R + [-2.5, 0, 1.5]], [1.44, WORK_R], [1.76, RACK_R], [2.06, RACK_R], [2.44, REST_R + [0.8, 0, 0.6]], [2.75, REST_R], [LENGTH, REST_R]]
    out, dt, t, done = [], 1 / 960, 0.0, set()
    for f in range(int(LENGTH * FPS) + 1):
        while t < f / FPS - 1e-9:
            t += dt
            for i, e in enumerate(events):
                if t >= e[0] and i not in done: done.add(i); v += e[1]; w += e[2]; cv += e[3]
            v += ((curve(t, kp) - pos) * 1450 - v * 46) * dt; pos = pos + v * dt
            w += ((curve(t, kr) - rot) * 1050 - w * 36) * dt; rot = rot + w * dt
            cv += (-cam * 380 - cv * 22) * dt; cam = cam + cv * dt
        ph = 2 * np.pi * t / LENGTH                                                        # breathing loops with the clip
        out.append((T(euler(rot + [0.25 * np.sin(2 * ph), 0.2 * np.sin(ph), 0]), pos + [0.0008 * np.sin(ph), 0.0013 * np.sin(2 * ph), 0]), cam * 0.32))
    return out


RELAX = {1: [0, 8, 10, 12, 0], 2: [0, 14, 22, 12, 0], 3: [0, 22, 28, 16, 0], 4: [0, 26, 32, 18, 0], 5: [0, 28, 32, 18, 0], "cup": 0}


def fingers(g): return {**{int(k): v for k, v in g["fingers"].items()}, "cup": g["cup"]}


def blend(a, b, u, open_=0.0):
    out = {}
    for k in RELAX:
        x = np.array(a[k], float) * (1 - u) + np.array(b[k], float) * u; o = np.sin(np.pi * u) * open_
        x = x * (1 - o) + np.array(RELAX[k], float) * o; out[k] = x.tolist() if k != "cup" else float(x)
    return out


def steel(diffuse, arm, pack):
    """Blued steel: metal goes darker and cooler, wood stays."""
    c = np.asarray(Image.open(diffuse).convert("RGB"), np.float32) / 255; m = np.asarray(Image.open(arm).convert("RGB").resize(c.shape[1::-1]), np.float32)[..., 2:] / 255
    c = np.where(m > 0.5, c * (0.22 / np.maximum(c.mean(-1, keepdims=True), 0.22)) ** 0.75, c)                 # the slide is much brighter than the frame: bring both close to gunmetal
    out = pack + "/tex/steel_tmp.png"; Image.fromarray(np.uint8(np.clip(c * (1 - m) + c * m * [0.60, 0.64, 0.72], 0, 1) * 255)).save(out); return out


def main():
    raw, pack, grips = sys.argv[1:4]; g = json.load(open(grips)); hand, parts = build(raw, pack + "/tex"); G = gun_parts(raw)
    at = {k: T(Rot.from_matrix(np.array(v["rot"])), v["pos"]) for k, v in g.items()}; pose = {k: fingers(v) for k, v in g.items()}
    M = np.diag([-1.0, 1, 1]); flip = lambda t: T(Rot.from_matrix(M @ t.r.as_matrix() @ M), t.p * [-1, 1, 1])
    for k in ("mag", "rack"): at[k] = flip(at[k])                                # true left-hand place
    d0 = norm(hand.head["arm"]); elbow_r, elbow_l = np.array([0.23, -0.40, 0.05]), np.array([-0.36, -0.36, 0.00])
    names = ["gun", "slide", "hammer", "trigger", "old_mag", "new_mag"]; tracks = {n: [] for n in names}; show = {n: [] for n in names + ["left", "right"]}
    hands, cams = {"right": [], "left": []}, []; free = None

    def bones(h, a, elbow, left):
        r = h.r if not left else Rot.from_matrix(M @ h.r.as_matrix() @ M); p = h.p * ([-1, 1, 1] if left else 1); e = elbow * ([-1, 1, 1] if left else 1)
        want = r.inv().apply(norm(e + 0.35 * (p - (e * [0.4, 0.3, 0] + [0, 0, -0.3])) - p)); ax = np.cross(d0, want); s = np.linalg.norm(ax); ang = np.arctan2(s, d0 @ want)
        arm = Rot.from_rotvec(ax / max(s, 1e-9) * np.clip(ang, 0, np.radians(62))).as_matrix(); B = hand.pose(a, arm); rows = []
        for m in B:                                                                         # rest space -> camera space
            q = T(r, p) @ T(Rot.from_matrix(m[:3, :3]), m[:3, 3]); rows.append((flip(q) if left else q).row())
        return rows

    for f, (gun, cam) in enumerate(simulate()):
        t = f / FPS; back = slide_at(t); well = gun @ T(None, MAG_AT)
        tracks["gun"].append(gun.row())
        sl = gun @ T(None, G["slide_a"][4] + [0, 0, back]); tracks["slide"].append(sl.row())
        cock = 62.0
        tracks["hammer"].append((gun @ T(Rot.from_euler("x", cock, degrees=True), G["hammer_a"][4])).row()); tracks["trigger"].append((gun @ T(None, G["trigger_a"][4])).row())
        # old magazine: guided by the well, then free fall with a slow tumble
        dt = t - DROP
        if dt <= 0: old = well
        elif dt <= 0.12: old = well @ T(None, -WELL * 0.5 * 9.8 * dt * dt * 1.7); free = old
        else: k = dt - 0.12; old = T(free.r * Rot.from_euler("xz", [-4.2 * k, 0.9 * k]), free.p + free.r.apply(-WELL) * 1.75 * k + [0.03 * k, -4.9 * k * k, 0])
        tracks["old_mag"].append(old.row())
        # new magazine: up from the pouch, tip to the well, tilt closes, one hard push
        tilt = 1 - smooth(0.92, 1.20, t); lean = euler(np.array([-20, 14, 26]) * tilt)
        off = curve(t, [[0.60, [-0.16, -0.30, 0.10]], [0.86, [-0.050, -0.165, 0.030]], [1.04, [-0.006, -0.122, 0.006]], [1.17, [0, -0.104, 0]]])
        if t < 1.17: new = well @ T(lean, off * [1, 0, 1] + WELL * off[1])
        else: new = well @ T(lean, -WELL * (0.104 - 0.022 * smooth(1.17, 1.25, t) if t < 1.25 else 0.082 * (1 - min((t - 1.25) / (SEAT - 1.25), 1) ** 2.2)))
        tracks["new_mag"].append(new.row())
        # firing hand: thumb reaches for the magazine release, then comes back
        a = {k: list(v) if k != "cup" else v for k, v in pose["grip"].items()}; push = smooth(PRESS - 0.16, PRESS, t) * (1 - smooth(DROP + 0.05, DROP + 0.28, t))
        a[1][2] += 16 * push; a[1][3] += 12 * push; a[1][1] += 6 * push; a[2][1] += 3 * np.sin(2 * np.pi * t / LENGTH) ** 2
        hands["right"].append(bones(gun @ at["grip"], a, elbow_r, False))
        # support hand
        down = T(at["mag"].r, [-0.20, -0.46, -0.22]); mag, rack = new @ at["mag"], sl @ T(None, -np.array(G["slide_a"][4]) - [0, 0, SLIDE_LOCK]) @ at["rack"]
        if t < 0.60: u = smooth(0.30, 0.60, t); h, a = mix(down, mag, u), pose["mag"]
        elif t < 1.40: h, a = mag, pose["mag"]
        elif t < 1.76: u = smooth(1.40, 1.76, t); h, a = mix(mag, rack, u, (-0.075, 0.0, 0.035)), blend(pose["mag"], pose["rack"], u, 0.85)
        elif t < RELEASE: h, a = rack, pose["rack"]
        else:
            k = t - RELEASE; hold = gun @ T(None, [0, 0, SLIDE_BACK - SLIDE_LOCK]) @ at["rack"]
            fly = T(Rot.from_euler("zx", [14 * smooth(0, 0.12, k), 10 * smooth(0, 0.12, k)], degrees=True) * hold.r, hold.p + np.array([-0.10, 0.02, 0.10]) * smooth(0, 0.20, k))
            u = smooth(0.08, 0.46, k); h, a = mix(fly, down, u, (-0.05, 0.02, 0.0)), blend(pose["rack"], RELAX, u, 0.8)
        hands["left"].append(bones(h, a, elbow_l, True)); cams.append(np.round(cam, 5).tolist())
        for n in ("gun", "slide", "hammer", "trigger", "right", "left"): show[n].append(1)
        show["old_mag"].append(int(dt < 0.7)); show["new_mag"].append(int(t > 0.56))
    # meshes
    blob.clear(); meshes.clear(); materials.clear()
    e = raw + "/extra/service_pistol_"; material("pistol", steel(e + "diffuse.jpg", e + "arm.jpg", pack), e + "nor_gl.jpg", e + "arm.jpg", size=4096)
    for n, src in (("gun", "pistol_a"), ("slide", "slide_a"), ("hammer", "hammer_a"), ("trigger", "trigger_a"), ("old_mag", "magazine_empty"), ("new_mag", "magazine_loaded")):
        p, nr, uv, tr, o = G[src]; add_mesh(n, [[("pistol", p + (o if n == "gun" else 0), nr, uv, tr)]], [1e9])
    skins = {}
    for n, (p, nr, uv, tr, w) in parts.items():
        for side in ("right", "left"):
            l = side == "left"; k = np.argsort(-w, 1)[:, :4]; ww = np.take_along_axis(w, k, 1); ww = ww / ww.sum(1, keepdims=True); tt = tr[:, ::-1] if l else tr
            skins[f"{side}_{n}"] = dict(mat=n, hand=side, at=len(blob), verts=len(p), indices=tt.size)
            for x, ty in ((p * ([-1, 1, 1] if l else 1), "<f4"), (nr * ([-1, 1, 1] if l else 1), "<f4"), (uv, "<f4"), (k, "<i4"), (ww, "<f4"), (tt, "<u4")): blob.extend(np.ascontiguousarray(x).astype(ty).tobytes())
        materials[n] = dict(color=n + "_c.jpg", alpha=False)
    json.dump(dict(fps=FPS, frames=len(cams), bones=BONES, tracks=tracks, show=show, hands=hands, camera=cams, meshes=meshes, skins=skins, materials=materials), open(pack + "/reload.json", "w"))
    open(pack + "/reload.bin", "wb").write(blob); print("frames", len(cams), "MB", len(blob) / 1e6)


if __name__ == "__main__": main()
