#!/usr/bin/env python3
"""Draws client/modules/game_wiki/shadows.png, the creatures nobody has met yet.

The Bestiary shows a creature the character never killed as a dark shape.
The sheet has one 48x48 cell per entry of data/monsters.lua, in the same
order, 16 per row: run this again after tools/generate/generate-game-wiki.py adds,
removes or reorders creatures. It reads the sprites of the client:

    python3 tools/generate/generate-bestiary-shadows.py --things <folder with Tibia.dat and Tibia.spr>
"""
import argparse
import re
import struct
from pathlib import Path

from PIL import Image

CELL = 48
COLUMNS = 16
SHADE = (14, 14, 14, 255)
U16_ATTRIBUTES = {0, 8, 9, 25, 28, 29}


def read_outfits(path):
    data = path.read_bytes()
    items, outfits = struct.unpack_from('<2H', data, 4)
    offset = 12
    things = {}
    for index in range(100, items + 1 + outfits):
        while True:
            attribute = data[offset]
            offset += 1
            if attribute == 0xFF:
                break
            if attribute in U16_ATTRIBUTES:
                offset += 2
            elif attribute in (21, 24):
                offset += 4
        width, height = data[offset], data[offset + 1]
        offset += 3 if width > 1 or height > 1 else 2
        layers, px, py, pz, phases = data[offset:offset + 5]
        offset += 5
        count = width * height * layers * px * py * pz * phases
        if index > items:
            things[index - items] = (width, height, layers, px, struct.unpack_from('<%dH' % count, data, offset))
        offset += 2 * count
    return things


def sprite_mask(data, index):
    mask = Image.new('L', (32, 32), 0)
    if index <= 0 or index > struct.unpack_from('<H', data, 4)[0]:
        return mask
    address = struct.unpack_from('<I', data, 6 + (index - 1) * 4)[0]
    if not address:
        return mask
    size = struct.unpack_from('<H', data, address + 3)[0]
    position, end, pixel = address + 5, address + 5 + size, 0
    pixels = mask.load()
    while position < end:
        transparent, coloured = struct.unpack_from('<2H', data, position)
        position += 4 + 3 * coloured
        pixel += transparent
        for _ in range(coloured):
            pixels[pixel % 32, pixel // 32] = 255
            pixel += 1
    return mask


def shadow(outfit, sprites):
    """South-facing frame of the outfit as a flat dark shape that fits the cell."""
    width, height, layers, directions, ids = outfit
    direction = 2 % directions
    mask = Image.new('L', (width * 32, height * 32), 0)
    for y in range(height):
        for x in range(width):
            index = ((direction * layers) * height + y) * width + x
            tile = sprite_mask(sprites, ids[index])
            mask.paste(255, ((width - 1 - x) * 32, (height - 1 - y) * 32), tile)
    box = mask.getbbox()
    if not box:
        return None
    mask = mask.crop(box)
    if max(mask.size) > CELL:
        scale = CELL / max(mask.size)
        mask = mask.resize((max(1, round(mask.width * scale)), max(1, round(mask.height * scale))), Image.NEAREST)
    return mask


def main():
    root = Path(__file__).resolve().parents[2]
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--things', type=Path, required=True)
    parser.add_argument('--out', type=Path, default=root / 'client/modules/game_wiki/shadows.png')
    args = parser.parse_args()
    source = (root / 'client/modules/game_wiki/data/monsters.lua').read_text(encoding='utf-8')
    looks = [int(value) for value in re.findall(r'^\t\t\{name = "[^"]+".*?look = \{type = (\d+)', source, re.M)]
    outfits = read_outfits(args.things / 'Tibia.dat')
    sprites = (args.things / 'Tibia.spr').read_bytes()
    sheet = Image.new('RGBA', (COLUMNS * CELL, (len(looks) + COLUMNS - 1) // COLUMNS * CELL), (0, 0, 0, 0))
    for index, look in enumerate(looks):
        mask = shadow(outfits[look], sprites)
        if mask:
            left = index % COLUMNS * CELL + (CELL - mask.width) // 2
            top = index // COLUMNS * CELL + (CELL - mask.height) // 2
            sheet.paste(SHADE, (left, top), mask)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(args.out, optimize=True)
    print('%d shadows -> %s' % (len(looks), args.out))


if __name__ == '__main__':
    main()
