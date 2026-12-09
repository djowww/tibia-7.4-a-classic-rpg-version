#!/usr/bin/env python3
"""Gives every furniture kit of the furniture shops its own picture in the client.

The kits (data/custom/furniture/lib.lua) were blank in the 7.72 Tibia.dat of
this project: their item entries point to sprite 0. Each kit gets a wooden
package (the parcel recoloured as wood) with a small picture of the furniture
it builds in the corner, so a backpack full of kits stays readable. The item
entries of the kits are rewritten with the flags of the original furniture
package (2775: avoid, pickupable, elevation) and one new sprite each.

    python3 tools/generate/generate-furniture-kits.py --things path/to/client/data/things/772

rewrites that Tibia.dat / Tibia.spr (not part of this repository). Running it
again only redraws the pictures. Requires Pillow.
"""
import argparse
import importlib.util
import re
import struct
from pathlib import Path

from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
PARCEL = 3503
KIT_TEMPLATE = 2775  # an original furniture package: its flags are copied to every kit
U16_ATTRS = {0, 8, 9, 25, 28, 29}

_spec = importlib.util.spec_from_file_location('scenes', ROOT / 'tools/generate/generate-charselect-scenes.py')
scenes = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(scenes)


def read_kits():
    """kit id -> list of (dx, dy, item id) drawn in the corner of the package."""
    text = (ROOT / 'data/custom/furniture/lib.lua').read_text(encoding='utf-8')
    body = text[text.index('F.kits = {'):]
    body = body[:body.index('\n}\n')]
    kits = {}
    for line in body.splitlines():
        match = re.match(r'\s*\[(\d+)\] = \{name = "[^"]+", (.*)\},?\s*$', line)
        if not match:
            continue
        kit, rest = int(match.group(1)), match.group(2)
        if rest.startswith('layout = one('):
            pieces = [(0, 0, int(re.search(r'one\((\d+)\)', rest).group(1)))]
        elif rest.startswith('layout = pair('):
            a, b, _c, _d = map(int, re.search(r'pair\(([^)]*)\)', rest).group(1).split(','))
            pieces = [(0, 0, a), (1, 0, b)]
        elif rest.startswith('layout = grid('):
            first, width, height = map(int, re.search(r'grid\(([^)]*)\)', rest).group(1).split(','))
            pieces = [(dx, dy, first + dy * width + dx) for dy in range(height) for dx in range(width)]
        elif rest.startswith('layout = {{'):
            first = re.search(r'\{tag = "\w+", (.*?)\}\}', rest).group(1)
            pieces = [tuple(map(int, p)) for p in re.findall(r'\{(-?\d+), (-?\d+), (\d+)\}', first + '}')]
        elif rest.startswith('facing = {'):
            pieces = [(0, 0, int(re.search(r'facing = \{(\d+), (\d+), (\d+)', rest).group(3)))]
        elif rest.startswith('wall = {'):
            pieces = [(0, 0, int(re.search(r'wall = \{(\d+)', rest).group(1)))]
        else:
            raise SystemExit(f'Unknown layout for kit {kit}: {rest}')
        kits[kit] = pieces
    if len(kits) < 40:
        raise SystemExit('Could not read the kits from furniture.lua.')
    return kits


def item_picture(items, sprites, item_id):
    thing = items[item_id]
    image = Image.new('RGBA', (thing.w * 32, thing.h * 32), (0, 0, 0, 0))
    for layer in range(thing.layers):
        for h in range(thing.h):
            for w in range(thing.w):
                index = ((layer * thing.h + h) * thing.w + w)
                image.alpha_composite(sprites.get(thing.sprites[index]), ((thing.w - 1 - w) * 32, (thing.h - 1 - h) * 32))
    return image


def furniture_picture(items, sprites, pieces):
    width = max(p[0] for p in pieces) + 1
    height = max(p[1] for p in pieces) + 1
    canvas = Image.new('RGBA', (width * 32 + 64, height * 32 + 64), (0, 0, 0, 0))
    for dx, dy, item_id in pieces:
        picture = item_picture(items, sprites, item_id)
        canvas.alpha_composite(picture, (64 + dx * 32 + 32 - picture.width, 64 + dy * 32 + 32 - picture.height))
    return canvas.crop(canvas.getbbox())


def wooden_parcel(items, sprites):
    box = item_picture(items, sprites, PARCEL).convert('RGBA')
    pixels = box.load()
    for y in range(box.height):
        for x in range(box.width):
            red, green, blue, alpha = pixels[x, y]
            if alpha:
                light = (red * 30 + green * 59 + blue * 11) / 100
                pixels[x, y] = (int(min(255, light * 0.80 + 28)), int(min(255, light * 0.55 + 10)), int(min(255, light * 0.30)), alpha)
    return box


def kit_picture(box, furniture, size=19):
    picture = furniture.copy()
    picture.thumbnail((size, size), Image.LANCZOS)
    alpha = picture.split()[3].point(lambda value: 255 if value > 60 else 0)
    picture.putalpha(alpha)
    outlined = Image.new('RGBA', (picture.width + 2, picture.height + 2), (0, 0, 0, 0))
    mask = Image.new('L', outlined.size, 0)
    mask.paste(alpha, (1, 1))
    outlined.paste((20, 12, 6, 255), (0, 0), mask.filter(ImageFilter.MaxFilter(3)))
    outlined.alpha_composite(picture, (1, 1))
    image = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
    image.alpha_composite(box)
    image.alpha_composite(outlined, (32 - outlined.width, 32 - outlined.height))
    return image


def encode_sprite(image):
    raw = image.tobytes()
    flat = [raw[index:index + 4] for index in range(0, 4096, 4)]
    body, pos = bytearray(), 0
    while pos < 1024:
        start = pos
        while pos < 1024 and flat[pos][3] == 0:
            pos += 1
        if pos == 1024:
            break
        transparent, start = pos - start, pos
        while pos < 1024 and flat[pos][3] != 0:
            pos += 1
        body += struct.pack('<2H', transparent, pos - start)
        for red, green, blue, _ in flat[start:pos]:
            body += bytes((red, green, blue))
    return bytes((255, 0, 255)) + struct.pack('<H', len(body)) + bytes(body)


def split_things(raw):
    """Returns the header and one bytes object per item entry (ids 100..count)."""
    count = struct.unpack_from('<H', raw, 4)[0]
    pos, entries = 12, []
    for _ in range(100, count + 1):
        start = pos
        while True:
            attr = raw[pos]
            pos += 1
            if attr == 0xFF:
                break
            if attr in U16_ATTRS:
                pos += 2
            elif attr in (21, 24):
                pos += 4
        attrs_end = pos
        width, height = raw[pos], raw[pos + 1]
        pos += 2
        if width > 1 or height > 1:
            pos += 1
        total = width * height
        for value in raw[pos:pos + 5]:
            total *= value
        pos += 5 + 2 * total
        entries.append((start, attrs_end, pos))
    return count, entries, pos


def build(things, out):
    dat_raw, spr_raw = (things / 'Tibia.dat').read_bytes(), (things / 'Tibia.spr').read_bytes()
    items, sprites = scenes.load_items(things / 'Tibia.dat'), scenes.Sprites(things / 'Tibia.spr')
    count, entries, items_end = split_things(dat_raw)
    kits = read_kits()

    template_start, template_attrs_end, _ = entries[KIT_TEMPLATE - 100]
    template_attrs = dat_raw[template_start:template_attrs_end]

    # Kits rewritten by an earlier run reuse their sprite; new ones get a sprite at the end.
    spr_signature, spr_count = struct.unpack_from('<IH', spr_raw, 0)
    offsets = list(struct.unpack_from(f'<{spr_count}I', spr_raw, 6))
    table_end = 6 + spr_count * 4
    blobs = {}
    new_records = []
    box = wooden_parcel(items, sprites)
    kit_sprite = {}
    users = {}
    for thing in items.values():
        for sprite_id in thing.sprites:
            users[sprite_id] = users.get(sprite_id, 0) + 1
    for kit, pieces in sorted(kits.items()):
        thing = items[kit]
        start, attrs_end, _ = entries[kit - 100]
        record = encode_sprite(kit_picture(box, furniture_picture(items, sprites, pieces)))
        current = thing.sprites[0] if len(thing.sprites) == 1 else 0
        # drawn by an earlier run: package flags and a sprite nobody else uses
        if current and dat_raw[start:attrs_end] == template_attrs and users.get(current) == 1:
            blobs[current] = record
            kit_sprite[kit] = current
        else:
            new_records.append(record)
            kit_sprite[kit] = spr_count + len(new_records)
    if spr_count + len(new_records) > 0xFFFF:
        raise SystemExit('Tibia.spr has no room for more sprites.')

    new_dat = bytearray(dat_raw[:12])
    for item_id in range(100, count + 1):
        start, _attrs_end, end = entries[item_id - 100]
        if item_id in kit_sprite:
            # flags of the furniture package, 1x1, 1 layer, 1x1x1 patterns, 1 frame, its sprite
            new_dat += template_attrs + bytes((1, 1, 1, 1, 1, 1, 1)) + struct.pack('<H', kit_sprite[item_id])
        else:
            new_dat += dat_raw[start:end]
    new_dat += dat_raw[items_end:]

    # Rebuild Tibia.spr: same sprites (redrawn kit sprites replaced), new ones appended.
    total = spr_count + len(new_records)
    header = struct.pack('<IH', spr_signature, total)
    data_start = 6 + total * 4
    chunks, new_offsets, position = [], [], data_start
    for index in range(1, spr_count + 1):
        offset = offsets[index - 1]
        if index in blobs:
            blob = blobs[index]
        elif offset == 0:
            new_offsets.append(0)
            continue
        else:
            size = struct.unpack_from('<H', spr_raw, offset + 3)[0]
            blob = spr_raw[offset:offset + 5 + size]
        new_offsets.append(position)
        chunks.append(blob)
        position += len(blob)
    for blob in new_records:
        new_offsets.append(position)
        chunks.append(blob)
        position += len(blob)
    new_spr = header + struct.pack(f'<{total}I', *new_offsets) + b''.join(chunks)

    out.mkdir(parents=True, exist_ok=True)
    (out / 'Tibia.dat').write_bytes(bytes(new_dat))
    (out / 'Tibia.spr').write_bytes(new_spr)
    print(f'{len(kits)} kits: {len(new_records)} new sprites, {len(blobs)} redrawn; written to {out}.')


def main():
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--things', type=Path, required=True, help='folder with Tibia.dat and Tibia.spr (7.72)')
    parser.add_argument('--out', type=Path, help='where to write (default: the same folder)')
    args = parser.parse_args()
    build(args.things, args.out or args.things)


if __name__ == '__main__':
    main()
