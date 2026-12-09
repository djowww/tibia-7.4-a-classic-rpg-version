#!/usr/bin/env python3
"""Build the pictures of the Houses window of the client (client/modules/game_houses).

- marker_free.png, marker_owned.png, marker_mine.png: 11x11 house icons drawn
  on the minimap (green = free, red = owned, gold = yours).
- facade_free.png, facade_owned.png, facade_mine.png: 244x84 house fronts made
  of game sprites (open door when free, closed door and the owner in front).
- bed.png: the two tiles of a bed, used next to the number of beds.

Writes client/data/images/houses/. Needs the client's Tibia.dat and Tibia.spr
(7.72 format), which are not part of this repository:

    python3 tools/generate/generate-house-images.py --things path/to/client/data/things/772

Requires Pillow.
"""
import argparse
import struct
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'client/data/images/houses'

U16_ATTRS = {0, 8, 9, 25, 28, 29}
LIGHT, DISPLACEMENT, ELEVATION = 21, 24, 25


class Thing:
    pass


def load_dat(path):
    data = path.read_bytes()
    item_count, outfit_count = struct.unpack_from('<2H', data, 4)
    offset = 12

    def one():
        nonlocal offset
        thing = Thing()
        thing.disp, thing.elev = (0, 0), 0
        while True:
            attr = data[offset]
            offset += 1
            if attr == 0xFF:
                break
            if attr in U16_ATTRS:
                if attr == ELEVATION:
                    thing.elev = struct.unpack_from('<H', data, offset)[0]
                offset += 2
            elif attr == LIGHT:
                offset += 4
            elif attr == DISPLACEMENT:
                thing.disp = struct.unpack_from('<2H', data, offset)
                offset += 4
        thing.w, thing.h = data[offset], data[offset + 1]
        offset += 2
        if thing.w > 1 or thing.h > 1:
            offset += 1
        thing.layers, thing.px, thing.py, thing.pz, thing.phases = data[offset:offset + 5]
        offset += 5
        count = thing.w * thing.h * thing.layers * thing.px * thing.py * thing.pz * thing.phases
        thing.sprites = struct.unpack_from('<%dH' % count, data, offset)
        offset += 2 * count
        return thing

    items = {i: one() for i in range(100, item_count + 1)}
    outfits = {i: one() for i in range(1, outfit_count + 1)}
    return items, outfits


class Sprites:
    def __init__(self, path):
        self.data = path.read_bytes()
        self.count = struct.unpack_from('<H', self.data, 4)[0]
        self.cache = {}

    def get(self, index):
        if index in self.cache:
            return self.cache[index]
        image = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
        if 0 < index <= self.count:
            offset = struct.unpack_from('<I', self.data, 6 + (index - 1) * 4)[0]
            if offset:
                size = struct.unpack_from('<H', self.data, offset + 3)[0]
                p, end, pixels, k = offset + 5, offset + 5 + size, image.load(), 0
                while p < end:
                    transparent, colored = struct.unpack_from('<2H', self.data, p)
                    p += 4
                    k += transparent
                    for _ in range(colored):
                        pixels[k % 32, k // 32] = (self.data[p], self.data[p + 1], self.data[p + 2], 255)
                        p += 3
                        k += 1
        self.cache[index] = image
        return image


def thing_image(thing, sprites, px=0, py=0, layer=None):
    image = Image.new('RGBA', (thing.w * 32, thing.h * 32), (0, 0, 0, 0))
    for l in (range(thing.layers) if layer is None else [layer]):
        for h in range(thing.h):
            for w in range(thing.w):
                index = (((((0 * thing.pz) * thing.py + py % thing.py) * thing.px + px % thing.px)
                          * thing.layers + l) * thing.h + h) * thing.w + w
                image.alpha_composite(sprites.get(thing.sprites[index]), ((thing.w - 1 - w) * 32, (thing.h - 1 - h) * 32))
    return image


def outfit_color(c):
    if c >= 133:
        c = 0
    if c % 19 == 0:
        hue, sat, val = 0, 0, 1 - c / 19 / 7
    else:
        hue = (c % 19) / 18.0
        sat, val = [(.25, 1), (.25, .75), (.5, .75), (.667, .75), (1, 1), (1, .75), (1, .5)][c // 19]
    if val == 0:
        return (0, 0, 0)
    if sat == 0:
        v = int(val * 255)
        return (v, v, v)
    if hue < 1 / 6:
        r = val; b = val * (1 - sat); g = b + (val - b) * 6 * hue
    elif hue < 2 / 6:
        g = val; b = val * (1 - sat); r = g - (g - b) * (6 * hue - 1)
    elif hue < 3 / 6:
        g = val; r = val * (1 - sat); b = r + (g - r) * (6 * hue - 2)
    elif hue < 4 / 6:
        b = val; r = val * (1 - sat); g = b - (b - r) * (6 * hue - 3)
    elif hue < 5 / 6:
        b = val; g = val * (1 - sat); r = g + (b - g) * (6 * hue - 4)
    else:
        r = val; g = val * (1 - sat); b = r - (r - g) * (6 * hue - 5)
    return (int(r * 255), int(g * 255), int(b * 255))


def outfit_image(outfits, sprites, look, head, body, legs, feet, direction=2):
    thing = outfits[look]
    base = thing_image(thing, sprites, px=direction, layer=0)
    if thing.layers > 1:
        mask = thing_image(thing, sprites, px=direction, layer=1)
        bp, mp = base.load(), mask.load()
        colors = {(255, 255, 0): outfit_color(head), (255, 0, 0): outfit_color(body),
                  (0, 255, 0): outfit_color(legs), (0, 0, 255): outfit_color(feet)}
        for y in range(base.height):
            for x in range(base.width):
                m = mp[x, y]
                if m[3] and m[:3] in colors:
                    c, q = colors[m[:3]], bp[x, y]
                    bp[x, y] = (q[0] * c[0] // 255, q[1] * c[1] // 255, q[2] * c[2] // 255, q[3])
    return base


def render(tiles, items, sprites, x0, y0, w, h):
    """tiles: {(x, y): [item ids]} -> picture of w x h tiles from (x0, y0)."""
    image = Image.new('RGBA', (w * 32, h * 32), (0, 0, 0, 255))
    for y in range(y0 - 1, y0 + h + 2):
        for x in range(x0 - 1, x0 + w + 2):
            elevation = 0
            for item_id in tiles.get((x, y), []):
                thing = items[item_id]
                sprite = thing_image(thing, sprites, px=x, py=y)
                left = (x - x0) * 32 + 32 - sprite.width - thing.disp[0] - elevation
                top = (y - y0) * 32 + 32 - sprite.height - thing.disp[1] - elevation
                layer = Image.new('RGBA', image.size, (0, 0, 0, 0))
                layer.paste(sprite, (left, top))
                image.alpha_composite(layer)
                elevation = min(24, elevation + thing.elev)
    return image


WALL_FLOOR, WALL, WINDOW, GROUND = 408, 1632, 1640, 104
OPEN_DOOR, CLOSED_DOOR = 1645, 1644


def facade(items, outfits, sprites, door, who=None):
    tiles = {}
    for x in range(-2, 8):
        tiles[(x, -1)] = [WALL_FLOOR]
        tiles[(x, 0)] = [WALL_FLOOR, WALL]
        tiles[(x, 1)] = [GROUND]
        tiles[(x, 2)] = [GROUND]
    tiles[(2, 0)] = [WALL_FLOOR, door]
    for x in (0, 5):
        tiles[(x, 0)] = [WALL_FLOOR, WINDOW]
    image = render(tiles, items, sprites, -1, -1, 9, 4)
    if who:
        person = outfit_image(outfits, sprites, *who)
        image.alpha_composite(person, (104 - person.width, 92 - person.height))
    return image.crop((0, 8, 244, 92)).convert('RGB')


HOUSE_SHAPE = ['....#....', '...###...', '..#####..', '.#######.', '#########',
               '.#######.', '.###.###.', '.###.###.', '.###.###.']
MARKER_COLORS = {'free': (56, 190, 66), 'owned': (200, 58, 48), 'mine': (236, 186, 40)}


def marker(rgb):
    image = Image.new('RGBA', (11, 11), (0, 0, 0, 0))
    pixels = image.load()
    light = tuple(min(255, c + 70) for c in rgb)
    on = {(x + 1, y + 1) for y, row in enumerate(HOUSE_SHAPE) for x, c in enumerate(row) if c == '#'}
    for x, y in on:
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                if 0 <= x + dx < 11 and 0 <= y + dy < 11:
                    pixels[x + dx, y + dy] = (0, 0, 0, 255)
    for x, y in on:
        pixels[x, y] = (light if y <= 4 else rgb) + (255,)
    return image


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--things', required=True, type=Path, help='folder with Tibia.dat and Tibia.spr (7.72)')
    args = parser.parse_args()
    items, outfits = load_dat(args.things / 'Tibia.dat')
    sprites = Sprites(args.things / 'Tibia.spr')
    OUT.mkdir(parents=True, exist_ok=True)
    for name, rgb in MARKER_COLORS.items():
        marker(rgb).save(OUT / ('marker_%s.png' % name))
    facade(items, outfits, sprites, OPEN_DOOR).save(OUT / 'facade_free.png')
    facade(items, outfits, sprites, CLOSED_DOOR, (131, 95, 113, 39, 115)).save(OUT / 'facade_owned.png')
    facade(items, outfits, sprites, CLOSED_DOOR, (128, 78, 88, 58, 76)).save(OUT / 'facade_mine.png')
    bed = render({(0, 0): [2487], (0, 1): [2488]}, items, sprites, 0, 0, 1, 2)
    bed = Image.composite(bed, Image.new('RGBA', bed.size, (0, 0, 0, 0)), bed.convert('L').point(lambda v: 255 if v else 0))
    bed.save(OUT / 'bed.png')
    print('written to', OUT)


if __name__ == '__main__':
    main()
