"""python demo/fetch.py [folder]   downloads the CC0 textures and skies of the demo scenes (about 70 MB) from Poly Haven into demo/cc0."""
import json, sys, time, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parent / "cc0"
UA = {"User-Agent": "game-asset-demo/1.0"}
MAPS = {"diff": "diffuse", "nor": "nor_gl", "rough": "rough", "ao": "ao"}
TEXTURES = ["bark_brown_02", "brown_leather", "fabric_pattern_07", "forrest_ground_01", "metal_plate", "mossy_rock",
            "painted_plaster_wall", "red_brick_03", "wood_floor_deck", "wood_table_001"]
SHARP = {"bark_brown_02": MAPS, "forrest_ground_01": MAPS, "mossy_rock": MAPS, "wood_floor_deck": ["diff"]}  # 2k, used by level "extreme"
SKIES = {"kloofendal_48d_partly_cloudy_puresky": "2k", "studio_small_08": "1k"}


def get(url):
    for k in range(5):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60) as r:
                return r.read()
        except OSError:
            if k == 4:
                raise
            time.sleep(2 << k)


def files(asset):
    return {k.lower(): v for k, v in json.loads(get("https://api.polyhaven.com/files/" + asset)).items()}


def save(job):
    url, path = job
    if not path.exists():
        part = path.with_suffix(".part")  # a broken download never looks finished
        part.write_bytes(get(url))
        part.replace(path)


jobs = []
for a in TEXTURES:
    f = files(a)
    f.setdefault("diffuse", f.get("col_2"))  # fabric_pattern_07 comes in several colours
    jobs += [(f[MAPS[m]]["1k"]["jpg"]["url"], OUT / f"{a}_{m}.jpg") for m in MAPS]
    jobs += [(f[MAPS[m]]["2k"]["jpg"]["url"], OUT / f"{a}_{m}_2k.jpg") for m in SHARP.get(a, [])]
jobs += [(files(a)["hdri"][res]["hdr"]["url"], OUT / f"{a}.hdr") for a, res in SKIES.items()]
OUT.mkdir(parents=True, exist_ok=True)
with ThreadPoolExecutor(8) as ex:
    list(ex.map(save, jobs))
print(len(jobs), "files in", OUT)
