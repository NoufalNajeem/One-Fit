#!/usr/bin/env python3
"""Converts the exercise photos to WebP (about 22% smaller than JPEG at the
same look) and points assets/data/exercises.json at the new files.

Usage: python3 tool/convert_exercise_images.py [--quality 80]

Safe to run again: only .jpg files are converted (and then deleted). Run it
after tool/build_exercise_library.py, tool/add_second_frames.py or
tool/add_motion_frames.py, which download JPEGs.
"""
import argparse
import json
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / 'assets/data/exercises.json'
IMG = ROOT / 'assets/exercises'


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--quality', type=int, default=80)
    args = ap.parse_args()

    before = after = converted = 0
    for jpg in sorted(IMG.glob('*.jpg')):
        webp = jpg.with_suffix('.webp')
        before += jpg.stat().st_size
        Image.open(jpg).convert('RGB').save(
            webp, 'WEBP', quality=args.quality, method=6)
        after += webp.stat().st_size
        jpg.unlink()
        converted += 1

    data = json.loads(DATA.read_text())
    relinked = 0
    for e in data:
        paths = e.get('imageAssetPaths', [])
        new = [p[:-4] + '.webp' if p.endswith('.jpg') else p for p in paths]
        if new != paths:
            e['imageAssetPaths'] = new
            relinked += 1
    missing = [p for e in data for p in e.get('imageAssetPaths', [])
               if not (ROOT / p).exists()]
    if missing:
        raise SystemExit(f'missing after conversion: {missing[:5]}')
    DATA.write_text(json.dumps(data, indent=2, ensure_ascii=False))
    if converted:
        print(f'converted {converted} photos: {before / 1e6:.1f} MB -> '
              f'{after / 1e6:.1f} MB')
    print(f'relinked {relinked} exercises')


if __name__ == '__main__':
    main()
