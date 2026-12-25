"""Finds the sun in the sky picture and writes one light description for both engines."""
import json, sys, shutil
import numpy as np, cv2
raw, out, azimuth, lift = sys.argv[1], sys.argv[2], float(sys.argv[3]), float(sys.argv[4])
im = cv2.imread(raw + "/sky/sky.hdr", cv2.IMREAD_UNCHANGED)[..., ::-1]
lum = cv2.GaussianBlur(im.sum(2), (0, 0), 3); y, x = np.unravel_index(lum.argmax(), lum.shape)
h, w = lum.shape; az0, el = x / w * 360 - 180, 90 - y / h * 180
print("sun in picture: azimuth", round(az0, 1), "elevation", round(el, 1), "max", im.max())
soft = np.minimum(im, 30.0).astype(np.float32)          # the directional light is the sun; keep the glow only
cv2.imwrite(out + "/sky.hdr", soft[..., ::-1])
a, e = np.radians(azimuth), np.radians(el + lift)
# tall trunks towards the sun that only cast shadows: they cut the misty light into shafts
d = np.array([np.sin(a) * np.cos(e), np.sin(e), -np.cos(a) * np.cos(e)]); u = np.cross([0, 1, 0], d); u /= np.linalg.norm(u); v = np.cross(d, u)
rng = np.random.default_rng(3); C = np.array([-2.0, 4.0, -24.0]); cam = (np.array([0.0, 2.3, -0.4]) - C) @ u; blockers = []; s = -34.0
while s < 34:
    w = rng.uniform(0.5, 1.7); s += rng.uniform(0.9, 3.4) + w
    if abs(s - cam) < 1.6 + w: continue
    c = C + d * 48 + u * s; blockers.append([(c + u * x * w / 2 + v * y).tolist() for x, y in ((-1, -30), (1, -30), (1, 26), (-1, 26))])
eye = np.array([0.0, 2.3, 0.0]); shafts = []
for k in range(11):
    top = np.array([rng.uniform(-34, 8), rng.uniform(13, 19), rng.uniform(-46, -16)]); L = top[1] / d[1] * 0.97; end = top - d * L
    side = np.cross(d, (top + end) / 2 - eye); side /= np.linalg.norm(side); a0, a1 = rng.uniform(0.5, 1.6), rng.uniform(1.4, 3.2)
    shafts.append(dict(at=[(top - side * a0).tolist(), (top + side * a0).tolist(), (end + side * a1).tolist(), (end - side * a1).tolist()], power=float(rng.uniform(0.10, 0.24))))
x, y = np.meshgrid(np.linspace(-1, 1, 256), np.linspace(0, 1, 512)); streak = cv2.GaussianBlur(np.tile(rng.random((1, 256)), (512, 1)).astype(np.float32), (0, 0), 7)
g = np.exp(-(x / 0.42) ** 2) * np.clip(y / 0.18, 0, 1) * np.clip((1 - y) / 0.45, 0, 1) * (0.55 + 0.9 * (streak - streak.min()) / np.ptp(streak)) * (np.abs(x) < 0.98)
cv2.imwrite(out + "/tex/shaft.png", np.dstack([np.full(g.shape, 255)] * 3 + [np.clip(g * 255, 0, 255)]).astype(np.uint8))
json.dump(dict(shafts=shafts, blockers=blockers, to_sun=[float(np.sin(a) * np.cos(e)), float(np.sin(e)), float(-np.cos(a) * np.cos(e))], azimuth=azimuth, picture_azimuth=float(az0),
               godot_sky_yaw=float(-(azimuth - az0)), unity_sky_yaw=float(azimuth - az0)), open(out + "/light.json", "w"))
