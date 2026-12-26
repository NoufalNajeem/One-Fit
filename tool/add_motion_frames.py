#!/usr/bin/env python3
"""Adds the second position photo ("_1") to warm-up and stretch moves, so
the session screen can play start and end positions as a motion demo.

Usage: python3 tool/add_motion_frames.py [--categories warmup cooldown]

Source: https://github.com/yuhonas/free-exercise-db (public domain).
Moves are matched by name; when the name differs (Fit One's own warm-up
names), the closest names are tried and the match is only accepted when
the source's first photo looks like ours (small grayscale comparison), so
a second frame is never taken from a different exercise. Safe to re-run.

Saves JPEGs: run tool/convert_exercise_images.py afterwards.
"""
import argparse
import concurrent.futures as cf
import io
import json
import re
import urllib.request
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / 'assets/data/exercises.json'
IMG = ROOT / 'assets/exercises'
LIST = 'https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/dist/exercises.json'
RAW = 'https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/exercises/'


def words(s):
    return set(re.findall(r'[a-z]+', s.lower())) - {'the', 'a', 'with', 'and', 'to', 'stretch'}


def thumb(im):
    return list(im.convert('L').resize((16, 16)).getdata())


def distance(a, b):
    return sum(abs(x - y) for x, y in zip(a, b)) / len(a)


def get(rel):
    with urllib.request.urlopen(RAW + rel, timeout=30) as r:
        return Image.open(io.BytesIO(r.read())).convert('RGB')


def find_second(e, by_name, source):
    """The source's second photo for move [e], or None when no safe match."""
    first = ROOT / e['imageAssetPaths'][0]
    exact = by_name.get(e['name'].lower())
    if exact:
        return exact, 0.0
    ours = thumb(Image.open(first))
    candidates = sorted(
        (s for s in source if words(s['name']) & words(e['name'])),
        key=lambda s: -len(words(s['name']) & words(e['name'])),
    )[:3]
    best = None
    for c in candidates:
        try:
            d = distance(ours, thumb(get(c['images'][0])))
        except Exception:
            continue
        if d < 18 and (best is None or d < best[1]):
            best = (c, d)
    return best


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--categories', nargs='+', default=['warmup', 'cooldown'])
    ap.add_argument('--size', type=int, default=320)
    ap.add_argument('--quality', type=int, default=58)
    args = ap.parse_args()

    data = json.loads(DATA.read_text())
    with urllib.request.urlopen(LIST, timeout=60) as r:
        source = [s for s in json.loads(r.read()) if len(s.get('images', [])) > 1]
    by_name = {s['name'].lower(): s for s in source}

    todo = [
        e for e in data
        if e.get('category') in args.categories
        and len(e.get('imageAssetPaths', [])) == 1
        and e['imageAssetPaths'][0].endswith('_0.jpg')
    ]

    def work(e):
        first = ROOT / e['imageAssetPaths'][0]
        second = Path(str(first)[: -len('_0.jpg')] + '_1.jpg')
        if second.exists():
            return e, second, 'kept'
        found = find_second(e, by_name, source)
        if found is None:
            return e, None, 'no safe match'
        im = get(found[0]['images'][1])
        im.thumbnail((args.size, args.size))
        im.save(second, 'JPEG', quality=args.quality, optimize=True, progressive=True)
        return e, second, f"{found[0]['name']} (diff {found[1]:.1f})"

    done = skipped = 0
    with cf.ThreadPoolExecutor(max_workers=12) as pool:
        for e, second, note in pool.map(work, todo):
            if second is None:
                print('  kept one photo:', e['id'], '-', e['name'])
                skipped += 1
                continue
            e['imageAssetPaths'] = [e['imageAssetPaths'][0], str(second.relative_to(ROOT))]
            done += 1
    DATA.write_text(json.dumps(data, indent=2, ensure_ascii=False) + '\n')
    print(f'{done} moves now have two frames; {skipped} kept one')


if __name__ == '__main__':
    main()
