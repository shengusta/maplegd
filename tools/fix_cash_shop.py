#!/usr/bin/env python3
"""Maple.GD: compact Cash Shop pagination and split the generated Gear tab.
Run from the repository root. Dry run by default; --apply writes changes.
"""
import argparse
import datetime
import json
import os
from pathlib import Path
import re
import shutil
import tempfile

OLD_RENDER = '''\tfor index: int in pages:
\t\tif index > 0:
\t\t\tparts.append(_make_line(PAGE_SEPARATOR, false, Color.WHITE, PAGER_SIZE))
\t\tparts.append(_make_line(str(index + 1), index == page, Color.WHITE, PAGER_SIZE))'''
NEW_RENDER = '''\t# Keep the pager bounded even for a large local catalog.
\tvar first: int = clampi(page - 3, 0, maxi(pages - 7, 0))
\tvar last: int = mini(first + 6, pages - 1)
\tvar labels: Array[String] = []
\tif first > 0:
\t\tlabels.append("1")
\t\tif first > 1:
\t\t\tlabels.append("...")
\tfor index: int in range(first, last + 1):
\t\tlabels.append(str(index + 1))
\tif last < pages - 1:
\t\tif last < pages - 2:
\t\t\tlabels.append("...")
\t\tlabels.append(str(pages))
\tfor index: int in labels.size():
\t\tif index > 0:
\t\t\tparts.append(_make_line(PAGE_SEPARATOR, false, Color.WHITE, PAGER_SIZE))
\t\tvar label: String = labels[index]
\t\tparts.append(_make_line(label, label == str(page + 1), Color.WHITE, PAGER_SIZE))'''
OLD_CLICK = '''\tvar number: int = 0
\tfor child: Node in pager.get_children():
\t\tvar part: UiText = child
\t\tif part.text == PAGE_SEPARATOR:
\t\t\tcontinue
\t\tif Rect2(pager.position + part.position, part.size).has_point(at):
\t\t\tpage = number
\t\t\trefresh()
\t\t\treturn
\t\tnumber += 1'''
NEW_CLICK = '''\tfor child: Node in pager.get_children():
\t\tvar part: UiText = child
\t\tif not part.text.is_valid_int():
\t\t\tcontinue
\t\tif Rect2(pager.position + part.position, part.size).has_point(at):
\t\t\tpage = clampi(int(part.text) - 1, 0, get_page_count() - 1)
\t\t\trefresh()
\t\t\treturn'''


def patch_ui(text):
    for old, new in [(OLD_RENDER, NEW_RENDER), (OLD_CLICK, NEW_CLICK)]:
        if text.count(new) == 1 and old not in text:
            continue
        if text.count(old) != 1 or new in text:
            raise ValueError('Unrecognized pager source; refusing to overwrite. Review the upstream change first.')
        text = text.replace(old, new, 1)
    return text


ACCESSORY_NAMES = {101: 'Face', 102: 'Eye', 103: 'Earrings', 111: 'Rings'}


def split_group(text, group_name, names):
    # Match the format produced by the converter and expand_cash_shop.py.
    m = re.search(r'(?ms)^(categories = Array\[Dictionary\]\()(\[.*?\])(\)\s*\ncommodities = )(\{.*?\})(\s*\npackages = )', text)
    if not m:
        raise ValueError('Unrecognized catalog format.')
    cats = json.loads(m[2])
    goods = json.loads(re.sub(r'(?m)^(\s*)(\d+):', r'\1"\2":', m[4]))
    fashion = [c for c in cats if c['name'] == 'Fashion']
    if len(fashion) != 1:
        raise ValueError('Expected exactly one Fashion category.')
    subs = fashion[0]['subs']
    source = [s for s in subs if s['name'] == group_name]
    if not source:
        print(f'{group_name} tab absent; no catalog changes needed.')
        return text
    if len(source) != 1 or source[0].get('scope'):
        raise ValueError(f'Unexpected {group_name} tab layout; refusing to change catalog.')
    source = source[0]
    existing = {s['name']: s for s in subs if s['name'] in names.values()}
    if len(existing) != sum(s['name'] in names.values() for s in subs):
        raise ValueError('Duplicate target tab names.')
    groups = {name: [] for name in names.values()}
    for sn in source.get('sns', []):
        item = goods.get(str(sn))
        if item is None or item.get('SN') != sn or item['ItemId'] // 10000 not in names:
            raise ValueError(f'Unexpected {group_name} commodity {sn}; no changes made.')
        groups[names[item['ItemId'] // 10000]].append(sn)
    replacements = []
    for name, sns in groups.items():
        if name in existing:
            sub = existing[name]
            sub['sns'] = list(dict.fromkeys(sub.get('sns', []) + sns))
        else:
            sub = {'name': name, 'sns': list(dict.fromkeys(sns)), 'scope': []}
            replacements.append(sub)
        print(f'{name}: {len(sub["sns"])} explicit listings')
    index = subs.index(source)
    subs[index:index+1] = replacements
    # Only replace categories: commodities and packages remain byte-for-byte identical.
    result = text[:m.start(2)] + json.dumps(cats, ensure_ascii=False, indent=2) + text[m.end(2):]
    return result


def split_gear(text):
    return split_group(text, 'Gear', {108: 'Gloves', 109: 'Shields', 110: 'Capes'})


def split_accessories(text):
    return split_group(text, 'Accessories', ACCESSORY_NAMES)


def split_catalog(text):
    return split_accessories(split_gear(text))


def write_atomic(path, content):
    tmp = None
    try:
        with tempfile.NamedTemporaryFile(mode='w', encoding='utf-8', newline='\n', dir=path.parent, delete=False) as f:
            tmp = Path(f.name)
            f.write(content)
        os.replace(tmp, path)
    finally:
        if tmp is not None and tmp.exists():
            tmp.unlink()


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--root', type=Path, default=Path.cwd())
    p.add_argument('--apply', action='store_true')
    p.add_argument('--catalog-only', action='store_true', help='Skip the GDScript pager patch')
    args = p.parse_args()
    ui = args.root / 'src/ui/cash_shop_stage.gd'
    catalog = args.root / 'src/assets_cw/etc/cash_shop.tres'
    changes = []
    operations = [(catalog, split_catalog)]
    if not args.catalog_only:
        operations.insert(0, (ui, patch_ui))
    for path, operation in operations:
        original = path.read_text(encoding='utf-8-sig')
        updated = operation(original)
        print(f'{path.name}: {"would change" if updated != original else "unchanged"}')
        if updated != original:
            changes.append((path, updated))
    if not args.apply:
        print('DRY RUN: no files changed. Add --apply to apply.')
        return
    if not changes:
        print('Already applied; no files changed.')
        return
    stamp = datetime.datetime.now().strftime('%Y%m%d-%H%M%S-%f')
    backups = {}
    for path, _ in changes:
        backup = path.with_name(f'{path.name}.backup-{stamp}')
        shutil.copy2(path, backup)
        backups[path] = backup
        print(f'Backup: {backup}')
    written = []
    try:
        for path, updated in changes:
            write_atomic(path, updated)
            written.append(path)
            print(f'Updated: {path}')
    except Exception:
        for path in written:
            shutil.copy2(backups[path], path)
        raise


if __name__ == '__main__':
    main()
