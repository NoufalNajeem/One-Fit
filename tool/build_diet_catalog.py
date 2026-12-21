#!/usr/bin/env python3
"""Builds assets/data/diet_catalog.json: which foods can be used to build a diet,
in what role (carb / protein / veg / fruit / dairy / fat / snack), for which
meals, for which eating pattern, and which allergens or dislikes they contain.

  python3 -I tool/build_diet_catalog.py

Nutrition numbers are NOT stored here; they stay in foods.json. This file only
adds the planning metadata. Rules are matched on the food NAME, first match wins.
Foods that match no rule (spices, sauces, oils, syrups...) are left out.

Pattern: vegan < veg (dairy, honey) < egg < nonveg (meat, fish).
tag 'limit' = fried, sweet or heavily processed: never chosen automatically,
only offered under "Occasionally" when the user picks foods by hand.
"""
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
foods = json.load(open(ROOT / 'assets/data/foods.json'))

B, L, D, S = 'breakfast', 'lunch', 'dinner', 'snack'

# (regex on lower-case name, role, meals, extra)
RULES = [
    # ---- occasional / limit first (fried, sweet, rich, processed) ----
    (r'ularthiyathu|chicken fry|meen varuthathu|mathi fry|duck roast|parotta|biryani|sadya|nei choru|'
     r'pazham pori|banana chips|unniyappam|achappam|kozhukatta|ela ada|parippu vada|uzhunnu vada|sukhiyan|'
     r'payasam|pradhaman|sharkara upperi|chaya \(tea|bagel|pasta, enriched|granola|dark chocolate|'
     r'jerky|bacon|sausage|deli slices|chicken wing|kappa puzhukku|tortilla chips|pretzels|honey|maple',
     'treat', [S], {'tag': 'limit'}),
    # ---- carbs ----
    (r'puttu', 'carb', [B, D], {}),
    (r'^appam|palappam|idiyappam', 'carb', [B, D], {}),
    (r'kerala dosa|^idli', 'carb', [B, D], {}),
    (r'rava upma', 'carb', [B], {'allergens': ['gluten']}),
    (r'pathiri', 'carb', [L, D], {}),
    (r'chapati', 'carb', [L, D], {'allergens': ['gluten']}),
    (r'tortilla, whole wheat', 'carb', [B, L, D], {'allergens': ['gluten']}),
    (r'tortilla, corn', 'carb', [B, L, D], {}),
    (r'bread, whole wheat|bread, sprouted|bread, sourdough|english muffin', 'carb', [B, S], {'allergens': ['gluten']}),
    (r'matta|rice, brown|rice, white|rice, basmati|^white rice', 'carb', [L, D], {}),
    (r'kanji', 'carb', [B, D], {}),
    (r'kappa \(boiled', 'carb', [B, L], {}),
    (r'oats, rolled|oatmeal|oat bran', 'carb', [B], {}),
    (r'quinoa|buckwheat', 'carb', [L, D], {}),
    (r'bulgur|barley|couscous|pasta, whole wheat', 'carb', [L, D], {'allergens': ['gluten']}),
    (r'sweet potato|potato, russet|corn, sweet', 'carb', [L, D, S], {}),
    # ---- protein: eggs ----
    (r'^eggs, whole|boiled nadan eggs', 'protein', [B, L, D, S], {'pattern': 'egg', 'allergens': ['egg']}),
    (r'egg whites', 'protein', [B, S], {'pattern': 'egg', 'allergens': ['egg']}),
    (r'egg roast|egg curry', 'protein', [L, D], {'pattern': 'egg', 'allergens': ['egg']}),
    # ---- protein: poultry, meat ----
    (r'chicken breast, skinless, grilled|chicken thigh|chicken drumstick|nadan chicken curry|turkey breast, skinless, roasted',
     'protein', [L, D], {'pattern': 'nonveg'}),
    (r'beef top sirloin|beef tenderloin|flank steak|kerala beef curry', 'protein', [L, D],
     {'pattern': 'nonveg', 'allergens': ['beef']}),
    (r'pork tenderloin', 'protein', [L, D], {'pattern': 'nonveg', 'allergens': ['pork']}),
    (r'mutton stew', 'protein', [L, D], {'pattern': 'nonveg'}),
    # ---- protein: fish ----
    (r'cod, |tilapia|tuna, light|tuna, white|shrimp|halibut|mahi|haddock|snapper|trout|salmon|mackerel, atlantic|sardines|catfish|'
     r'meen curry|ayala curry|chemmeen curry|karimeen',
     'protein', [L, D], {'pattern': 'nonveg', 'allergens': ['seafood']}),
    # ---- protein: plant ----
    (r'tofu', 'protein', [B, L, D], {'allergens': ['soy']}),
    (r'edamame', 'protein', [B, L, D, S], {'allergens': ['soy']}),
    (r'tempeh|soya chunks', 'protein', [L, D], {'allergens': ['soy']}),
    (r'seitan', 'protein', [L, D], {'allergens': ['gluten']}),
    (r'cherupayar thoran|chickpeas', 'protein', [B, L, D, S], {}),
    (r'kadala curry|parippu curry', 'protein', [B, L, D], {}),
    (r'lentils|black beans|kidney beans|pinto beans', 'protein', [L, D], {}),
    # ---- dairy ----
    (r'greek yogurt|icelandic skyr|cottage cheese', 'dairy', [B, S], {'pattern': 'veg', 'allergens': ['dairy']}),
    (r'paneer', 'protein', [L, D], {'pattern': 'veg', 'allergens': ['dairy']}),
    (r'whey protein|casein protein|protein bar', 'snack', [S], {'pattern': 'veg', 'allergens': ['dairy']}),
    (r'milk, nonfat|milk, reduced|milk, whole|kefir', 'dairy', [B, S], {'pattern': 'veg', 'allergens': ['dairy']}),
    (r'homemade curd|moru / sambharam', 'dairy', [L, D, S], {'pattern': 'veg', 'allergens': ['dairy']}),
    (r'kachiyamoru', 'dairy', [L, D], {'pattern': 'veg', 'allergens': ['dairy']}),
    (r'soy milk', 'dairy', [B, S], {'allergens': ['soy']}),
    (r'oat milk', 'dairy', [B, S], {}),
    (r'almond milk', 'dairy', [B, S], {'allergens': ['nuts']}),
    (r'mozzarella|feta|ricotta', 'snack', [S], {'pattern': 'veg', 'allergens': ['dairy']}),
    # ---- vegetables ----
    (r'kaalan|pulissery', 'veg', [L, D], {'pattern': 'veg', 'allergens': ['dairy']}),
    (r'sambar', 'veg', [B, L, D], {}),
    (r'thoran|avial|olan|ishtu|erissery|pachadi|kichadi|rasam', 'veg', [L, D], {}),
    (r'spinach|kale|lettuce|arugula|bok choy|broccoli|cauliflower|asparagus|brussels|green beans|zucchini|okra|'
     r'cabbage|celery|eggplant|mushrooms|bell pepper|carrots|cucumber|tomato|radishes|beets|snow peas|squash|artichoke|peas, green',
     'veg', [L, D], {}),
    # ---- fruit ----
    (r'^banana|^apple|blueberries|strawberries|raspberries|blackberries|orange|grapefruit|grapes|watermelon|cantaloupe|'
     r'pineapple|mango|peach|^pear|kiwifruit|cherries|plum|pomegranate|papaya|apricots|figs|honeydew|nendran banana',
     'fruit', [B, S], {}),
    (r'dates, medjool|raisins|cranberries, dried', 'treat', [S], {'tag': 'limit'}),
    # ---- fats / nuts / seeds ----
    (r'almonds|walnuts|cashews|pecans|pistachios|macadamia|brazil nuts|peanuts|peanut butter|almond butter', 'fat', [B, S],
     {'allergens': ['nuts']}),
    (r'chia|flaxseed|pumpkin seeds|sunflower seed|hemp seeds', 'fat', [B, S], {}),
    (r'avocado, raw', 'fat', [B, L], {}),
    # ---- snacks ----
    (r'popcorn|rice cakes', 'snack', [S], {}),
    (r'hummus', 'snack', [S], {}),
    # ---- drinks ----
    (r'green tea|coffee, brewed|sulaimani|kattan chaya|tender coconut', 'drink', [B, S], {}),
]

# Servings the planner may use at most (default per role below).
MAX_BY_ROLE = {'carb': 3, 'protein': 2.5, 'veg': 2, 'fruit': 2, 'dairy': 2, 'fat': 1, 'snack': 2, 'treat': 1, 'drink': 2}
MAX_OVERRIDE = {r'whey|casein|protein bar': 1, r'greek yogurt|skyr|cottage': 1.5, r'^eggs, whole|boiled nadan': 2,
                r'paneer': 1.5, r'soya chunks': 1.5, r'oats|oatmeal': 2, r'mozzarella|feta|ricotta|hummus|popcorn': 1}

# Foods most people actually eat day to day; the planner picks these first and
# only reaches for others when nothing common fits (or the user chose them).
COMMON = (
    # rice, rotis and tiffin
    r'matta|^white rice|rice, brown|rice, basmati|chapati|puttu|^idli|kerala dosa|^appam|palappam|idiyappam|rava upma|'
    r'pathiri|kanji|kappa \(boiled|oats, rolled|oatmeal|bread, whole wheat|bread, sprouted|tortilla, whole wheat|'
    # egg
    r'^eggs, whole|boiled nadan|egg whites|egg curry|egg roast|'
    # chicken, meat
    r'chicken breast|chicken thigh|chicken drumstick|nadan chicken curry|beef top sirloin|beef tenderloin|kerala beef curry|'
    r'mutton stew|'
    # fish and seafood
    r'meen curry|ayala curry|chemmeen curry|karimeen|tuna, light|salmon, atlantic|tilapia|shrimp|sardines|mackerel|cod, |'
    # soy, paneer, dal, pulses
    r'^tofu|soya chunks|paneer|parippu curry|cherupayar|kadala curry|chickpeas|^lentils|kidney beans|'
    # vegetables
    r'thoran|avial|sambar|olan|pachadi|kichadi|erissery|ishtu|spinach, boiled|cabbage|^carrots|cucumber|^tomato|okra|'
    r'green beans|cauliflower|broccoli|beets|'
    # fruit (banana first)
    r'^banana|nendran banana|^apple|^orange|papaya|watermelon|pineapple|^mango|^pear|grapes|pomegranate|'
    # milk, curd, yogurt
    r'milk, nonfat|milk, reduced|milk, whole|homemade curd|moru|greek yogurt|'
    # peanuts and everyday nuts
    r'peanuts|peanut butter|almonds|cashews|walnuts|'
    r'whey protein|popcorn'
)

MEAT_WORDS = r'chicken|turkey|beef|pork|lamb|mutton|duck|venison|bison|jerky|bacon|sausage|salmon|tuna|cod|tilapia|shrimp|' \
             r'halibut|mahi|haddock|snapper|trout|mackerel|sardine|catfish|meen|mathi|ayala|chemmeen|karimeen'


# Allergens and eating pattern are inferred from the NAME for every food, on top of
# anything a rule states, so no fried or sweet "limit" food can slip past an
# allergy or a vegetarian choice.
INFER = {
    'seafood': r'fish|meen|mathi|ayala|chemmeen|karimeen|tuna|salmon|shrimp|prawn|sardine|mackerel|cod,|tilapia|'
               r'halibut|mahi|haddock|snapper|trout|catfish|crab|oyster|mussel|scallop|anchov',
    'beef': r'beef|ularthiyathu',
    'pork': r'pork|bacon',
    'egg': r'\beggs?\b|egg roast|egg curry|\bmayonnaise',
    'dairy': r'(^|[^a-z] )milk, (nonfat|reduced|whole)|milk\b(?!.*(soy|almond|oat))|yogurt|curd|thairu|moru|kefir|cheese|'
             r'paneer|butter(?! \w*beans)|ghee|nei |whey|casein|payasam|pradhaman|chaya \(tea|kaalan|pulissery|'
             r'kachiyamoru|biryani|sadya|skyr|ricotta|mozzarella|feta',
    'nuts': r'almond|cashew|peanut|walnut|pecan|pistachio|macadamia|brazil nut|hazelnut|granola|protein bar|payasam|'
            r'pradhaman|sadya',
    'gluten': r'wheat|bread|pasta|bagel|tortilla, whole|muffin|couscous|bulgur|barley|seitan|chapati|upma|parotta|'
              r'granola|pretzel|sadya|biryani',
    'soy': r'tofu|tempeh|soya|soy |soy,|edamame|soy sauce',
}
INFER_PATTERN = [('nonveg', ['seafood', 'beef', 'pork']), ('egg', ['egg']), ('veg', ['dairy'])]
RANK = {'vegan': 0, 'veg': 1, 'egg': 2, 'nonveg': 3}
PLANT_MILK = r'(soy|almond|oat|coconut) milk'


def infer(name):
    tags = set()
    for tag, rx in INFER.items():
        if re.search(rx, name):
            tags.add(tag)
    if re.search(PLANT_MILK, name):
        tags.discard('dairy')
        if 'almond' in name:
            tags.add('nuts')
        if 'soy' in name:
            tags.add('soy')
    if re.search(r'eggplant', name):
        tags.discard('egg')
    if re.search(MEAT_WORDS, name):
        tags.add('_meat')
    return tags


def entry(food, role, meals, extra):
    name = food['name'].lower()
    pattern = extra.get('pattern', 'vegan')
    inferred = infer(name)
    for pat, tags in INFER_PATTERN:
        if inferred & set(tags) and RANK[pat] > RANK[pattern]:
            pattern = pat
    if '_meat' in inferred and RANK[pattern] < RANK['nonveg']:
        pattern = 'nonveg'
    if re.search(r'\bhoney\b', name) and RANK[pattern] < RANK['veg']:
        pattern = 'veg'
    extra = dict(extra)
    extra['allergens'] = sorted(set(extra.get('allergens', [])) | (inferred - {'_meat'}))
    max_serv = MAX_BY_ROLE[role]
    for rx, m in MAX_OVERRIDE.items():
        if re.search(rx, name):
            max_serv = m
    out = {'id': food['id'], 'role': role, 'meals': meals, 'pattern': pattern,
           'allergens': sorted(set(extra.get('allergens', []))), 'max': max_serv}
    if extra.get('tag'):
        out['tag'] = extra['tag']
    if re.search(COMMON, name) and role not in ('treat', 'drink'):
        out['common'] = True
    # nuts hidden in mixed foods
    if re.search(r'granola|protein bar', name):
        out['allergens'] = sorted(set(out['allergens']) | {'nuts'})
    return out


catalog, seen = [], set()
for f in foods:
    n = f['name'].lower()
    for rx, role, meals, extra in RULES:
        if re.search(rx, n):
            if f['id'] not in seen:
                seen.add(f['id'])
                catalog.append(entry(f, role, meals, extra))
            break

json.dump(catalog, open(ROOT / 'assets/data/diet_catalog.json', 'w'), indent=1)

from collections import Counter
print('entries', len(catalog), 'of', len(foods), 'foods')
print('by role   ', dict(Counter(e['role'] for e in catalog)))
print('by pattern', dict(Counter(e['pattern'] for e in catalog)))
print('common', sum(1 for e in catalog if e.get('common')))
for r in ('carb','protein','veg','fruit','dairy','fat'):
    print('  common', r, sum(1 for e in catalog if e.get('common') and e['role']==r), 'of', sum(1 for e in catalog if e['role']==r))
auto = [e for e in catalog if e.get('tag') != 'limit' and e['role'] not in ('treat', 'drink')]
for role in ('carb', 'protein', 'veg', 'fruit', 'dairy', 'fat', 'snack'):
    for meal in (B, L, D, S):
        c = [e for e in auto if e['role'] == role and meal in e['meals']]
        if c:
            print(f"  {role:8} {meal:9} total {len(c):3}  vegan {sum(e['pattern']=='vegan' for e in c):3}  "
                  f"veg+ {sum(e['pattern'] in ('vegan','veg') for e in c):3}")
