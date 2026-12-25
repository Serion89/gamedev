#!/usr/bin/env python3
"""Put before and after shots side by side and print how much changed.

    python compare.py shots/before shots/after shots/compare

Pairs PNG files by name. If both folders hold timings.csv (written by the
capture scripts), the frame time goes into the label, and triangles and draw
calls are printed. Needs Pillow.
"""
import argparse
import csv
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont, ImageStat

GAP, BAR = 8, 40


def timings(folder):
    path = folder / "timings.csv"
    if not path.is_file():
        return {}
    with path.open(newline="", encoding="utf-8") as f:
        return {row["name"]: row for row in csv.DictReader(f)}


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("before", type=Path)
    ap.add_argument("after", type=Path)
    ap.add_argument("out", type=Path)
    ap.add_argument("--stack", action="store_true", help="before above after, for very wide shots")
    args = ap.parse_args()

    before = {p.name: p for p in args.before.glob("*.png")}
    after = {p.name: p for p in args.after.glob("*.png")}
    for name in sorted(before.keys() ^ after.keys()):
        print(f"no partner: {name} only in {'before' if name in before else 'after'}")
    names = sorted(before.keys() & after.keys())
    if not names:
        sys.exit("no PNG pairs with the same name")

    args.out.mkdir(parents=True, exist_ok=True)
    rows_before, rows_after = timings(args.before), timings(args.after)
    font = ImageFont.load_default(size=24)

    for name in names:
        a = Image.open(before[name]).convert("RGB")
        b = Image.open(after[name]).convert("RGB")
        if a.size != b.size:
            print(f"{name}: SKIPPED, sizes differ {a.size} and {b.size}; capture both at one resolution")
            continue
        diff = ImageChops.difference(a, b)
        mean = sum(ImageStat.Stat(diff).mean) / 3
        r, g, bl = diff.split()
        peak = ImageChops.lighter(ImageChops.lighter(r, g), bl)
        changed = 100 * sum(peak.histogram()[9:]) / (a.width * a.height)

        w, h = a.size
        if args.stack:
            sheet = Image.new("RGB", (w, 2 * (h + BAR) + GAP), "black")
            places = [(0, 0), (0, h + BAR + GAP)]
        else:
            sheet = Image.new("RGB", (2 * w + GAP, h + BAR), "black")
            places = [(0, 0), (w + GAP, 0)]
        draw = ImageDraw.Draw(sheet)
        stem = Path(name).stem
        for image, label, rows, (x, y) in zip((a, b), ("before", "after"), (rows_before, rows_after), places):
            sheet.paste(image, (x, y + BAR))
            if stem in rows:
                label += f"   {float(rows[stem]['median_ms']):.2f} ms"
            draw.text((x + 12, y + 6), label, fill="white", font=font)
        sheet.save(args.out / name)

        line = f"{name}: mean diff {mean:.2f}/255, {changed:.1f} % of pixels changed"
        if stem in rows_before and stem in rows_after:
            old, new = rows_before[stem], rows_after[stem]
            line += f", {float(old['median_ms']):.2f} -> {float(new['median_ms']):.2f} ms"
            for key in ("triangles", "draw_calls"):
                if int(old.get(key) or 0) and int(new.get(key) or 0):
                    line += f", {int(old[key]):,} -> {int(new[key]):,} {key.replace('_', ' ')}"
        print(line)


if __name__ == "__main__":
    main()
