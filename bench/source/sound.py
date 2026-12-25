"""python sound.py <raw> <pictures> <out.mp4>   real recordings on the events of the reload, as a video (needs av, soundfile, pyloudnorm)

<pictures> holds fNNN.png (Godot) and uNNN.png (Unity), every second frame of the 60 fps clip.
Nothing here is generated: every sound is a cut from a recording. The falling magazine lands on soil
off screen; no fitting CC0 recording was found, so it is silent.
"""
import glob, sys
import av, numpy as np, pyloudnorm, soundfile as sf
from PIL import Image, ImageDraw, ImageFont
from scipy.signal import butter, resample_poly, sosfilt
RATE, FPS, LENGTH, ROUNDS = 48000, 30, 3.0, 3
# start and end in the recording, the moment inside it that has to hit, the time in the animation (reload.py), level in dB
EVENTS = {"magazine release": (0.092, 0.215, 0.105, 0.34, 0), "insert and seat": (0.570, 0.900, 0.690, 1.32, -5),
          "slide pull": (1.022, 1.182, 1.035, 1.86, -8), "slide snap": (1.183, 1.480, 1.195, 2.065, -5)}


def load(path):
    x, r = sf.read(path, always_2d=True); x = np.repeat(x, 2, 1) if x.shape[1] == 1 else x
    return x if r == RATE else resample_poly(x, RATE // 100, r // 100)


def fade(x, a, b):
    x = x.copy(); a, b = int(a * RATE), int(b * RATE); x[:a] *= np.linspace(0, 1, a)[:, None]; x[-b:] *= np.linspace(1, 0, b)[:, None]; return x


def mix(raw):
    n = int(LENGTH * ROUNDS * RATE); out = np.zeros((n, 2)); rng = np.random.default_rng(3); gun = load(raw + "/snd/reload.wav")
    for k in range(ROUNDS):
        for name, (a, b, hit, at, db) in EVENTS.items():
            x = fade(gun[int(a * RATE):int(b * RATE)], 0.003, 0.03); p = 1 if k == 0 else 1 + rng.uniform(-0.03, 0.03)          # small pitch change per round
            i = np.arange(0, len(x) - 1, p); x = np.stack([np.interp(i, np.arange(len(x)), x[:, c]) for c in (0, 1)], 1)
            i = int((k * LENGTH + at - (hit - a) / p) * RATE); out[i:i + len(x)] += x[:n - i] * 10 ** ((db + (rng.uniform(-1, 1) if k else 0)) / 20)
    out *= 0.5 / np.abs(out).max(); hits = out.copy()
    low = lambda x, f: sosfilt(butter(2, f, "low", fs=RATE, output="sos"), x, axis=0); high = lambda x, f: sosfilt(butter(2, f, "high", fs=RATE, output="sos"), x, axis=0)
    level = lambda x, lufs: x * 10 ** ((lufs - pyloudnorm.Meter(RATE).integrated_loudness(x)) / 20)
    forest = load(raw + "/snd/forest.ogg")[int(78 * RATE):][:n]; river = load(raw + "/snd/river.mp3")[int(28 * RATE):][:n]
    return fade(out + level(high(forest, 120), -34) + level(low(high(river, 90), 3500), -42), 0.3, 0.6), hits     # birds in front, water far behind


def main():
    raw, pics, out = sys.argv[1:4]; snd, hits = mix(raw)
    print("loudness %.1f LUFS  peak %.1f dB" % (pyloudnorm.Meter(RATE).integrated_loudness(snd), 20 * np.log10(np.abs(snd).max())))
    for name, (a, b, hit, at, db) in EVENTS.items():
        w = hits[int((at - 0.06) * RATE):int((at + 0.06) * RATE)]; e = np.abs(w).max(1); print(f"{name:17} at {at:.3f} s, first strong sample {np.argmax(e > 0.3 * e.max()) / RATE * 1000 - 60:+.0f} ms")
    F = ImageFont.truetype("C:/Windows/Fonts/segoeuib.ttf", 26); frames = []
    for a, b in zip(sorted(glob.glob(pics + "/f[0-9]*.png")), sorted(glob.glob(pics + "/u[0-9]*.png"))):
        o = Image.new("RGB", (1600, 720))
        for x, p, t in ((0, a, "Godot 4.8"), (802, b, "Unity HDRP")):
            i = Image.open(p).convert("RGB").crop((500, 0, 1497, 900)).resize((798, 720), 3); d = ImageDraw.Draw(i); d.rectangle((12, 12, 28 + d.textlength(t, font=F), 50), fill=(0, 0, 0)); d.text((20, 13), t, font=F, fill="white"); o.paste(i, (x, 0))
        frames.append(o)
    assert len(frames) == LENGTH * FPS, len(frames)
    with av.open(out, "w", options={"movflags": "faststart"}) as c:
        v = c.add_stream("libx264", rate=FPS, options={"crf": "21", "preset": "slow"}); v.codec_context.width, v.codec_context.height, v.codec_context.pix_fmt = 1600, 720, "yuv420p"; s = c.add_stream("aac", rate=RATE); s.codec_context.bit_rate = 160000
        for i in range(len(frames) * ROUNDS): c.mux(v.encode(av.VideoFrame.from_image(frames[i % len(frames)])))
        c.mux(v.encode())
        x = np.clip(snd, -1, 1).astype(np.float32).T
        for i in range(0, x.shape[1], 1024):
            f = av.AudioFrame.from_ndarray(np.ascontiguousarray(x[:, i:i + 1024]), format="fltp", layout="stereo"); f.sample_rate = RATE; f.pts = i; c.mux(s.encode(f))
        c.mux(s.encode())


if __name__ == "__main__": main()
