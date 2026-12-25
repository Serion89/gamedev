"""python fetch.py <raw>   downloads the CC0 source files of the scene (about 250 MB) from Poly Haven, MakeHuman, OpenGameArt and Wikimedia Commons."""
import json, os, sys, time, urllib.request
from concurrent.futures import ThreadPoolExecutor
RAW = sys.argv[1]; UA = {"User-Agent": "game-asset-demo/1.0"}
MODELS = {"2k": ["service_pistol"], "1k": ["fir_sapling_medium", "fir_sapling", "fern_02", "grass_medium_01", "rock_moss_set_01", "rock_moss_set_02", "boulder_01", "dead_tree_trunk", "tree_stump_01", "root_cluster_01"]}
MAPS = {"fir_sapling_medium": ("2k", ["twigs_diff", "twigs_alpha", "twigs_nor_gl", "twigs_arm", "branches_diff", "branches_nor_gl", "branches_arm"]), "service_pistol": ("4k", ["Diffuse", "nor_gl", "arm"]),
        **{a: ("2k", ["Diffuse", "Alpha", "nor_gl", "arm"]) for a in ("grass_medium_01", "fern_02")}, **{a: ("2k", ["Diffuse", "nor_gl", "arm"]) for a in ("coast_sand_rocks_02", "forrest_ground_01", "brown_mud_leaves_01")}}
HUMAN = {"LICENSE.md": "LICENSE.md", "base.obj": "makehuman/data/3dobjs/base.obj", "default.mhskel": "makehuman/data/rigs/default.mhskel", "weights.mhw": "makehuman/data/rigs/default_weights.mhw"}

SOUNDS = {"reload.wav": "https://opengameart.org/sites/default/files/reload.wav", "river.mp3": "https://opengameart.org/sites/default/files/VistulaShort.mp3",
          "forest.ogg": "https://upload.wikimedia.org/wikipedia/commons/6/65/Waidachswald_Oberschefflenz_Abend_20250616_2005.ogg"}

def get(u):
    for k in range(5):
        try: return urllib.request.urlopen(urllib.request.Request(u, headers=UA), timeout=60).read()
        except OSError:
            if k == 4: raise
            time.sleep(2 << k)

def files(a): return {k.lower(): v for k, v in json.loads(get("https://api.polyhaven.com/files/" + a)).items()}

jobs = [(u, f"{RAW}/snd/{n}") for n, u in SOUNDS.items()] + [(f"https://raw.githubusercontent.com/makehumancommunity/makehuman/master/{u}", f"{RAW}/mh/{n}") for n, u in HUMAN.items()]
for res, names in MODELS.items():
    for a in names:
        e = files(a)["gltf"][res]["gltf"]; base = os.path.realpath(f"{RAW}/ph/{a}"); jobs.append((e["url"], f"{base}/{a}.gltf"))
        for rel, i in e["include"].items():
            p = os.path.realpath(os.path.join(base, rel)); assert p.startswith(base + os.sep), rel   # never write outside the folder
            jobs.append((i["url"], p))
for a, (res, keys) in MAPS.items():
    f = files(a)
    for k in map(str.lower, keys): ext = "png" if "alpha" in k else "jpg"; jobs.append((f[k][res][ext]["url"], f"{RAW}/extra/{a}_{k}.{ext}"))
jobs.append((files("table_mountain_1_puresky")["hdri"]["4k"]["hdr"]["url"], f"{RAW}/sky/sky.hdr"))

def one(j):
    if os.path.exists(j[1]): return
    d = get(j[0]); os.makedirs(os.path.dirname(j[1]), exist_ok=True); open(j[1], "wb").write(d)
with ThreadPoolExecutor(8) as ex: list(ex.map(one, jobs))
print(len(jobs), "files in", RAW)
