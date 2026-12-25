"""python fetch.py   downloads the scans of the room (about 80 MB) into src/.
All are from Poly Haven, CC0. They come from a copy on GitHub, fixed to one commit, listed in files.txt."""
import time, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent


def get(line):
    url, out = line.split()
    out = HERE / out
    if out.exists():
        return
    out.parent.mkdir(parents=True, exist_ok=True)
    for k in range(5):
        try:
            with urllib.request.urlopen("https://raw.githubusercontent.com/zuujis-cc0/" + url, timeout=60) as r:
                part = out.with_suffix(".part")  # a broken download never looks finished
                part.write_bytes(r.read())
                part.replace(out)
                return
        except OSError:
            if k == 4:
                raise
            time.sleep(2 << k)


lines = (HERE / "files.txt").read_text().splitlines()
with ThreadPoolExecutor(8) as pool:
    list(pool.map(get, lines))
print(len(lines), "files in", HERE / "src")
