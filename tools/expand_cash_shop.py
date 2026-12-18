#!/usr/bin/env python3
"""Local Maple.GD catalog expansion. Dry run unless --apply is supplied."""
import argparse
import collections
import datetime
import json
import os
from pathlib import Path
import re
import shutil
import tempfile

if __package__:
    from .fix_cash_shop import ACCESSORY_NAMES, split_accessories
else:
    from fix_cash_shop import ACCESSORY_NAMES, split_accessories

BASE_GROUPS = [
    ('Hats', {100}, 1000), ('Outfits', {105}, 1100),
    ('Tops', {104}, 1000), ('Bottoms', {106}, 800), ('Shoes', {107}, 800),
]
EXTRA_GROUPS = [(name, {family}, 1000) for family, name in ACCESSORY_NAMES.items()] + [
    ('Gear', {108, 109, 110}, 1000), ('Weapons', {170}, 1500),
]


def parse_catalog(text):
    pattern = r'(?ms)^(categories = Array\[Dictionary\]\()(\[.*?\])(\)\s*\ncommodities = )(\{.*?\})(\s*\npackages = )'
    m = re.search(pattern, text)
    if not m:
        raise ValueError('Unrecognized catalog format; no changes made.')
    cats = json.loads(m[2])
    goods = json.loads(re.sub(r'(?m)^(\s*)(\d+):', r'\1"\2":', m[4]))
    if any(int(k) != v['SN'] for k, v in goods.items()):
        raise ValueError('Commodity SN mismatch; no changes made.')
    return m, cats, goods


def serialise(text, m, cats, goods):
    categories = json.dumps(cats, ensure_ascii=False, indent=2)
    commodities = json.dumps(goods, ensure_ascii=False, indent=2)
    commodities = re.sub(r'(?m)^(\s*)"(\d+)":', r'\1\2:', commodities)
    result = text[:m.start()] + m[1] + categories + m[3] + commodities + m[5] + text[m.end():]
    _, c, g = parse_catalog(result)
    if c != cats or g != goods:
        raise ValueError('Round-trip validation failed.')
    return result


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--root', type=Path, default=Path.cwd(), help='Maple.GD repository directory')
    p.add_argument('--limit-per-tab', type=int, default=12, help='Maximum generated listings per group; 0 means unlimited')
    p.add_argument('--extra-tabs', action='store_true', help='Add Face, Eye, Earrings, Rings, Gear and Weapons subtabs')
    p.add_argument('--apply', action='store_true', help='Back up and replace catalog; otherwise read-only')
    args = p.parse_args()
    if args.limit_per_tab < 0:
        p.error('Limit must be nonnegative.')
    assets = args.root / 'src' / 'assets_cw'
    path = assets / 'etc' / 'cash_shop.tres'
    text = path.read_text(encoding='utf-8-sig')
    if args.extra_tabs:
        text = split_accessories(text)
    m, cats, goods = parse_catalog(text)
    fashion = next(c for c in cats if c['name'] == 'Fashion')
    subs = {s['name']: s for s in fashion['subs']}
    groups = BASE_GROUPS + (EXTRA_GROUPS if args.extra_tabs else [])
    wanted = set().union(*(g[1] for g in groups))
    if not (assets / 'character').is_dir():
        raise ValueError('Converted character assets not found.')
    avatar_ids = {int(f.stem) for f in (assets / 'character').rglob('*.tres') if f.stem.isdecimal()}
    candidates = collections.defaultdict(list)
    skipped = collections.Counter()
    for f in sorted((assets / 'item').glob('*.tres')):
        if not f.stem.isdecimal():
            continue
        item_id = int(f.stem)
        if item_id // 10000 not in wanted:
            continue
        resource = f.read_text(encoding='utf-8-sig').split('\n[resource]\n')[-1]
        if not re.search(r'"cash"\s*:\s*1\b', resource):
            continue
        name = re.search(r'(?m)^item_name\s*=\s*"((?:[^"\\]|\\.)*)"', resource)
        if not name or not name[1].strip():
            skipped['unnamed'] += 1
            continue
        if not re.search(r'(?m)^icon(?:_raw)?\s*=\s*SubResource\(', resource) or not f.with_suffix('.png').is_file():
            skipped['missing icon/texture'] += 1
            continue
        if item_id not in avatar_ids:
            skipped['missing matching avatar resource'] += 1
            continue
        if re.search(r'"(?:quest|notSale|noSale)"\s*:\s*[1-9]\d*\b', resource):
            skipped['quest/no-sale flag'] += 1
            continue
        candidates[item_id // 10000].append((item_id, name[1]))
    if not any(candidates.values()):
        raise ValueError('No eligible cash equipment found; no changes made.')
    # Only existing Fashion entries are made permanent. Other products and packages are untouched.
    def listed(sub, sn):
        return sn in sub.get('sns', []) or sn // 100000 % 1000 in sub.get('scope', [])
    fashion_ids = set()
    made_permanent = 0
    for key, item in goods.items():
        if any(listed(sub, int(key)) for sub in fashion['subs']):
            fashion_ids.add(item['ItemId'])
            if item.get('Period', 0) != 0:
                item['Period'] = 0
                made_permanent += 1
            item.pop('termStart', None)
            item.pop('termEnd', None)
    added = 0
    for label, families, price in groups:
        sub = subs.get(label)
        if sub is None:
            sub = {'name': label, 'sns': [], 'scope': []}
            fashion['subs'].append(sub)
            subs[label] = sub
        items = sorted((x for family in families for x in candidates[family]), key=lambda x: x[0])
        previous = sum(1 for sn in sub.get('sns', []) if 191000000 <= sn < 192000000 and str(sn) in goods)
        n = 0
        for item_id, name in items:
            if item_id in fashion_ids:
                continue
            if args.limit_per_tab and previous + n >= args.limit_per_tab:
                break
            sn = 190000000 + item_id
            if str(sn) in goods:
                raise ValueError(f'Generated SN collision: {sn}; no changes made.')
            if any(sn // 100000 % 1000 in s.get('scope', []) for c in cats for s in c['subs']):
                raise ValueError(f'Generated SN overlaps an existing category scope: {sn}')
            digit = item_id // 1000 % 10
            gender = 0 if digit in (0, 5) else 1 if digit in (1, 6) else 2
            goods[str(sn)] = {'SN': sn, 'ItemId': item_id, 'Count': 1, 'Price': price, 'Bonus': 0,
                              'Period': 0, 'Priority': 0, 'ReqPOP': 0, 'ReqLEV': 0, 'Gender': gender,
                              'OnSale': 1, 'originalPrice': price, 'Refundable': 0, 'WebShop': 0}
            sub['sns'].append(sn)
            fashion_ids.add(item_id)
            n += 1
        added += n
        print(f'{label:12} eligible={len(items):4}  new={n:4}  price={price} MP')
    print(f'Existing fashion purchases made permanent: {made_permanent}')
    print(f'New listings: {added}; total commodities: {len(goods)}')
    print(f'Skipped candidates: {dict(skipped)}')
    result = serialise(text, m, cats, goods)
    if not args.apply:
        print('DRY RUN: no files changed. Add --apply to write the catalog.')
        return
    stamp = datetime.datetime.now().strftime('%Y%m%d-%H%M%S-%f')
    backup = path.with_name(f'{path.name}.backup-{stamp}')
    shutil.copy2(path, backup)
    tmp = None
    try:
        with tempfile.NamedTemporaryFile(mode='w', encoding='utf-8', newline='\n', dir=path.parent, delete=False) as handle:
            tmp = Path(handle.name)
            handle.write(result)
        os.replace(tmp, path)
    finally:
        if tmp is not None and tmp.exists():
            tmp.unlink()
    print(f'Backup: {backup}')
    print(f'Updated: {path}')


if __name__ == '__main__':
    main()
