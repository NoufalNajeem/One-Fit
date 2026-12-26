#!/usr/bin/env python3
"""Extends assets/data/exercises.json from the public-domain free-exercise-db.

Usage (from the project root):
  python3 -I tool/build_exercise_library.py <free-exercise-db exercises.json>

Existing entries are never changed or removed (saved plans and workout history
refer to their ids); only new ids are appended. One small JPEG per new
exercise is downloaded into assets/exercises/. Safe to re-run.
Source: https://github.com/yuhonas/free-exercise-db
LICENCE: the exercise TEXT (names, instructions) is public domain (Unlicense).
The PHOTOS are NOT confirmed public domain: the dataset's README says not to
assume so and to review copyright before commercial or public release. They are
fine for private testing. Before publishing the app, either clear the photos
with their owners or run this script with --no-images and ship text-only.

Modes:
  default       curated quotas per muscle (the first import)
  --all         import every usable exercise (no quotas; skips strongman)
  --no-images   do not download pictures (entries are kept, imageAssetPaths = [])

Saves JPEGs: run tool/convert_exercise_images.py afterwards.
"""
import concurrent.futures as cf
import io
import json
import re
import sys
import urllib.request
from collections import defaultdict
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT_JSON = ROOT / 'assets/data/exercises.json'
OUT_IMG = ROOT / 'assets/exercises'
RAW = 'https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/exercises/'

GROUP = {
    'chest': 'chest',
    'lats': 'back', 'middle back': 'back', 'lower back': 'back', 'traps': 'back',
    'shoulders': 'shoulders', 'neck': 'shoulders',
    'biceps': 'arms', 'triceps': 'arms', 'forearms': 'arms',
    'abdominals': 'core',
    'quadriceps': 'legs', 'hamstrings': 'legs', 'glutes': 'legs',
    'calves': 'legs', 'abductors': 'legs', 'adductors': 'legs',
}
LEVEL = {'beginner': 'beginner', 'intermediate': 'intermediate', 'expert': 'advanced'}
GYM_EQUIPMENT = {'barbell', 'dumbbell', 'cable', 'machine', 'e-z curl bar', 'kettlebells'}
EXTRA_EQUIPMENT = {'bands', 'medicine ball', 'exercise ball', 'other', 'foam roll'}
EQUIP_LABEL = {
    'barbell': 'Barbell', 'dumbbell': 'Dumbbell', 'cable': 'Cable', 'machine': 'Machine',
    'e-z curl bar': 'EZ bar', 'kettlebells': 'Kettlebell', 'body only': 'Body only',
    'bands': 'Bands', 'medicine ball': 'Medicine ball', 'exercise ball': 'Exercise ball',
    'foam roll': 'Foam roller', 'other': 'Other',
}
# (primary muscle -> max new gym exercises)
GYM_QUOTA = {
    'chest': 24, 'lats': 12, 'middle back': 10, 'lower back': 6, 'traps': 8,
    'shoulders': 26, 'biceps': 16, 'triceps': 16, 'forearms': 6, 'abdominals': 16,
    'quadriceps': 18, 'hamstrings': 12, 'glutes': 12, 'calves': 8,
    'adductors': 4, 'abductors': 4,
}
HOME_QUOTA = {'chest': 7, 'shoulders': 5, 'triceps': 5, 'abdominals': 8,
              'quadriceps': 7, 'hamstrings': 3, 'glutes': 5, 'calves': 3,
              'lats': 3, 'biceps': 2, 'middle back': 2, 'lower back': 2}


def slug(s):
    return re.sub(r'[^a-z0-9]+', '_', s.lower()).strip('_')


def pick(cands, quota):
    """Take up to `quota`, favouring compound moves, level variety and equipment variety."""
    rank = {'expert': 0, 'intermediate': 1, 'beginner': 2}
    cands = sorted(cands, key=lambda x: (x.get('mechanic') != 'compound',
                                         rank[x['level']], x['name']))
    chosen, used_equipment, per_level = [], defaultdict(int), defaultdict(int)
    # round 1: one of each equipment/level combo, then fill the rest
    seen = set()
    for x in cands:
        key = (x['equipment'], x['level'])
        if key not in seen and len(chosen) < quota:
            seen.add(key)
            chosen.append(x)
    for x in cands:
        if len(chosen) >= quota:
            break
        if x not in chosen:
            chosen.append(x)
    return chosen


def entry(x, category, sets, reps, rest, difficulty=None):
    sid = slug(x['id'])
    return {
        'id': sid,
        'name': x['name'],
        'category': category,
        'muscleGroup': GROUP.get(x['primaryMuscles'][0], 'fullBody') if x['primaryMuscles'] else 'fullBody',
        'difficulty': difficulty or LEVEL[x['level']],
        'equipment': EQUIP_LABEL.get(x['equipment'] or 'other', 'Other'),
        'defaultSets': sets,
        'defaultReps': reps,
        'restSeconds': rest,
        'instructions': x['instructions'],
        'imageAssetPaths': [f'assets/exercises/{sid}_0.jpg'],
        '_src': x['images'][0] if x['images'] else None,
    }


# Hand-written warm-ups/cool-downs had no picture. Attach the matching
# free-exercise-db photo (by exact dataset name); ids and text stay unchanged.
IMAGE_FOR_EXISTING = {
    'jumping_jacks': 'Star Jump',  # no photo for 'Jumping Jacks' in the dataset
    'wu_light_cardio': 'Star Jump',
    'wu_arm_circles': 'Arm Circles',
    'wu_shoulder_rolls': 'Shoulder Circles',
    'wu_hip_circles': 'Standing Hip Circles',
    'wu_leg_swings': 'Front Leg Raises',
    'wu_bw_squats': 'Bodyweight Squat',
    'wu_walking_lunges': 'Bodyweight Walking Lunge',
    'wu_cat_cow': 'Cat Stretch',
    'wu_inchworm': 'Inchworm',
    'cd_chest_stretch': 'Chest And Front Of Shoulder Stretch',
    'cd_triceps_stretch': 'Overhead Triceps',
    'cd_quad_stretch': 'On-Your-Back Quad Stretch',
    'cd_hamstring_stretch': 'Hamstring Stretch',
    'cd_hip_flexor_stretch': 'Kneeling Hip Flexor',
    'cd_glute_figure4': 'IT Band and Glute Stretch',
    'cd_calf_stretch': 'Calf Stretch Hands Against Wall',
    'cd_childs_pose': "Child's Pose",
}


def attach_images_to_existing(data, existing):
    by_name = {x['name'].lower(): x for x in data}
    jobs = []
    for e in existing:
        want = IMAGE_FOR_EXISTING.get(e['id'])
        if not want or e.get('imageAssetPaths'):
            continue
        src = by_name.get(want.lower())
        if src and src['images']:
            jobs.append((e, src['images'][0]))

    def fetch(job):
        e, rel = job
        dest = OUT_IMG / f"{e['id']}_0.jpg"
        try:
            if not dest.exists():
                with urllib.request.urlopen(RAW + rel, timeout=30) as r:
                    im = Image.open(io.BytesIO(r.read())).convert('RGB')
                im.thumbnail((480, 480))
                im.save(dest, 'JPEG', quality=72, optimize=True, progressive=True)
            e['imageAssetPaths'] = [f'assets/exercises/{e["id"]}_0.jpg']
            return True
        except Exception as ex:
            print('image failed', e['id'], ex)
            return False

    with cf.ThreadPoolExecutor(max_workers=6) as pool:
        done = sum(pool.map(fetch, jobs))
    print('attached images to existing entries:', done)


ALL = '--all' in sys.argv
NO_IMAGES = '--no-images' in sys.argv


def main(src):
    data = json.load(open(src))
    existing = json.load(open(OUT_JSON))
    have_ids = {e['id'] for e in existing}
    have_names = {e['name'].lower() for e in existing}
    new = []

    def add(e):
        if (e['id'] in have_ids or e['name'].lower() in have_names or not e['_src']
                or not e['instructions']):
            return
        have_ids.add(e['id']); have_names.add(e['name'].lower()); new.append(e)

    # ---- gym ----
    gym_cats = ('strength', 'powerlifting', 'olympic weightlifting') if ALL else ('strength', 'powerlifting')
    gym_equip = GYM_EQUIPMENT | EXTRA_EQUIPMENT if ALL else GYM_EQUIPMENT
    strength = [x for x in data if x['category'] in gym_cats
                and x['equipment'] in gym_equip and x['primaryMuscles']]
    if ALL:  # plyometrics that need a box, band or ball still count as gym work
        strength += [x for x in data
                     if x['category'] == 'plyometrics' and x['equipment'] != 'body only'
                     and x['primaryMuscles']]
    by_muscle = defaultdict(list)
    for x in strength:
        by_muscle[x['primaryMuscles'][0]].append(x)
    for muscle in (by_muscle if ALL else GYM_QUOTA):
        quota = 10**6 if ALL else GYM_QUOTA[muscle]
        for x in pick(by_muscle[muscle], quota):
            compound = x.get('mechanic') == 'compound'
            beginner = x['level'] == 'beginner'
            sets = 4 if compound and not beginner else 3
            reps = '6\u201310 reps' if compound else '10\u201312 reps'
            if muscle == 'calves':
                reps = '12\u201320 reps'
            add(entry(x, 'gym', sets, reps, 120 if compound else 75))

    # ---- home / bodyweight ----
    bw = [x for x in data if x['category'] in ('strength', 'plyometrics')
          and x['equipment'] == 'body only' and x['primaryMuscles']]
    by_muscle = defaultdict(list)
    for x in bw:
        by_muscle[x['primaryMuscles'][0]].append(x)
    for muscle in (by_muscle if ALL else HOME_QUOTA):
        quota = 10**6 if ALL else HOME_QUOTA[muscle]
        for x in pick(by_muscle[muscle], quota):
            add(entry(x, 'home', 3, '10\u201315 reps', 60))

    # ---- cardio (all, timed) ----
    for x in data:
        if x['category'] == 'cardio':
            e = entry(x, 'cardio', 1, '20 min', 0)
            e['muscleGroup'] = 'fullBody'
            add(e)

    # ---- stretching (static holds, used for the cool-down and the Stretch tab) ----
    for x in data:
        if x['category'] == 'stretching' and x['primaryMuscles']:
            add(entry(x, 'cooldown', 2, '30 sec hold', 15, difficulty='beginner'))

    # ---- images ----
    OUT_IMG.mkdir(parents=True, exist_ok=True)

    def fetch(e):
        dest = OUT_IMG / f"{e['id']}_0.jpg"
        if NO_IMAGES:
            e['imageAssetPaths'] = []
            return e, True
        if dest.exists():
            return e, True
        try:
            with urllib.request.urlopen(RAW + e['_src'], timeout=30) as r:
                im = Image.open(io.BytesIO(r.read())).convert('RGB')
            im.thumbnail((420, 420))
            im.save(dest, 'JPEG', quality=66, optimize=True, progressive=True)
            return e, True
        except Exception as ex:  # keep going, drop the entry if no image
            print('image failed', e['id'], ex)
            return e, False

    with cf.ThreadPoolExecutor(max_workers=10) as pool:
        results = list(pool.map(fetch, new))
    ok = [e for e, good in results if good]
    for e in ok:
        e.pop('_src', None)

    OUT_IMG.mkdir(parents=True, exist_ok=True)
    attach_images_to_existing(data, existing)
    out = existing + ok
    with open(OUT_JSON, 'w') as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    from collections import Counter
    print('added', len(ok), 'total', len(out))
    print(Counter(e['category'] for e in out))
    print(Counter(e['difficulty'] for e in out))
    print(Counter(e['muscleGroup'] for e in out if e['category'] == 'gym'))


if __name__ == '__main__':
    main(sys.argv[1])
