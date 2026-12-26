#!/usr/bin/env python3
"""Add the second picture ("_1") to every exercise so the app can play the
two frames like a short GIF.

Usage: python3 tool/add_second_frames.py [--quality 72]

Source: https://github.com/yuhonas/free-exercise-db (public domain). For each
picture assets/exercises/<id>_0.jpg without a <id>_1.jpg, the exercise with
that id is looked up by name in the source list and its second image is
downloaded, resized to exactly the first picture's size (so the two
frames line up and the clip never jumps) and saved; every exercise using <id>_0.jpg then lists
<id>_1.jpg too. Safe to run again: existing files are kept. Saves JPEGs: run
tool/convert_exercise_images.py afterwards.
"""
import argparse
import concurrent.futures as cf
import io
import json
import urllib.request
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / 'assets/data/exercises.json'
IMG = ROOT / 'assets/exercises'
LIST = 'https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/dist/exercises.json'
RAW = 'https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/exercises/'


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--quality', type=int, default=72)
    args = ap.parse_args()

    data = json.loads(DATA.read_text())
    with urllib.request.urlopen(LIST, timeout=60) as r:
        source = json.loads(r.read())
    by_name = {s['name'].lower(): s for s in source}
    by_id = {e['id']: e for e in data}

    # Pictures that still need a second frame: stem -> source image path.
    jobs = {}
    for e in data:
        for p in e.get('imageAssetPaths', [])[:1]:
            ext = Path(p).suffix
            if not p.endswith(f'_0{ext}'):
                continue
            stem = Path(p).name[: -len(f'_0{ext}')]
            if (IMG / f'{stem}_1.jpg').exists() or (
                    IMG / f'{stem}_1.webp').exists() or stem in jobs:
                continue
            owner = by_id.get(stem)
            src = by_name.get((owner or e)['name'].lower()) if owner else None
            if src is None:
                src = by_name.get(e['name'].lower())
            if src and len(src.get('images', [])) > 1:
                jobs[stem] = src['images'][1]

    def fetch(item):
        stem, rel = item
        dest = IMG / f'{stem}_1.jpg'
        try:
            with urllib.request.urlopen(RAW + rel, timeout=30) as r:
                im = Image.open(io.BytesIO(r.read())).convert('RGB')
            first_path = IMG / f'{stem}_0.jpg'
            if not first_path.exists():
                first_path = IMG / f'{stem}_0.webp'
            first = Image.open(first_path)
            # Same size as the first frame: cover-crop then resize.
            fw, fh = first.size
            scale = max(fw / im.width, fh / im.height)
            im = im.resize((round(im.width * scale), round(im.height * scale)),
                           Image.LANCZOS)
            left = (im.width - fw) // 2
            top = (im.height - fh) // 2
            im = im.crop((left, top, left + fw, top + fh))
            im.save(dest, 'JPEG', quality=args.quality, optimize=True,
                    progressive=True)
            return True
        except Exception as ex:  # keep going
            print('failed', stem, ex)
            return False

    with cf.ThreadPoolExecutor(max_workers=10) as pool:
        ok = sum(pool.map(fetch, jobs.items()))
    print(f'downloaded {ok} of {len(jobs)} second frames')

    linked = 0
    for e in data:
        paths = e.get('imageAssetPaths', [])
        if len(paths) == 1 and paths[0].rsplit('.', 1)[0].endswith('_0'):
            second = paths[0].rsplit('.', 1)[0][: -len('_0')] + '_1.jpg'
            if (ROOT / second).exists():
                e['imageAssetPaths'] = [paths[0], second]
                linked += 1
    DATA.write_text(json.dumps(data, indent=2, ensure_ascii=False))
    print(f'linked {linked} exercises')


if __name__ == '__main__':
    main()
