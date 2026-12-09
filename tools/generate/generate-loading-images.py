#!/usr/bin/env python3
"""Build the pictures of the character screen (client_entergame, "Night Watch").

Writes to client/data/images/charselect/fx/:
  light.png        night colour with a soft round hole, warm in the middle (the light around the hero)
  portrait.png     dark round plate behind the portrait of the character
  button-enter.png Enter Game button: normal, hover and pressed, one under the other
  button-nav.png   previous / next character button, same three states
  iris.png         black square with a stepped round hole (the iris that opens on the game)
  teleport.png     the teleport magic effect of the client, 8 frames of 32x32 side by side

and to client/data/fonts/ the font of the character name and of the clock
(charselect-title: white letters with a black outline, so the text reads on
any scenery without a box behind it).

Needs the client's Tibia.dat and Tibia.spr (7.72) for the teleport effect and
a bold TrueType font for the title font:

    python3 tools/generate/generate-loading-images.py --things path/to/client/data/things/772

Requires Pillow. Uses the readers of tools/generate/generate-charselect-scenes.py.
"""
import argparse
import importlib.util
import math
import struct
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
TELEPORT_EFFECT = 11
NIGHT = (6, 9, 30)        # same colour and alpha as the night widgets of characterlist.otui
NIGHT_ALPHA = 219
WARM = (255, 170, 80)
BONE = (235, 229, 214)
SCALE = 4                 # shapes are drawn bigger and reduced, for smooth edges


def scenes_module():
    spec = importlib.util.spec_from_file_location('scenes', ROOT / 'tools/generate/generate-charselect-scenes.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def light(n=256):
    """Night with a hole. The edge has exactly the night colour, so the plain
    widgets around the picture continue it."""
    image = Image.new('RGBA', (n, n))
    pixels = image.load()
    for y in range(n):
        for x in range(n):
            r = min(1, math.hypot(x + .5 - n / 2, y + .5 - n / 2) / (n / 2))
            if r < .45:
                k = r / .45
                rgb = tuple(round(WARM[i] + (NIGHT[i] - WARM[i]) * k) for i in range(3))
                alpha = 22 + (40 - 22) * k
            else:
                k = (r - .45) / .55
                k = k * k * (3 - 2 * k)
                rgb = NIGHT
                alpha = 40 + (NIGHT_ALPHA - 40) * k
            pixels[x, y] = rgb + (round(alpha),)
    return image


def rounded(size, radius, fill, outline=None):
    w, h = size
    image = Image.new('RGBA', (w * SCALE, h * SCALE))
    draw = ImageDraw.Draw(image)
    box = (0, 0, w * SCALE - 1, h * SCALE - 1)
    if outline:
        draw.rounded_rectangle(box, radius * SCALE, fill=outline)
        box = (SCALE, SCALE, (w - 1) * SCALE - 1, (h - 1) * SCALE - 1)
        radius -= 1
    draw.rounded_rectangle(box, radius * SCALE, fill=fill)
    return image.resize(size, Image.LANCZOS)


def states(size, radius, fills, outline=None):
    sheet = Image.new('RGBA', (size[0], size[1] * len(fills)))
    for index, fill in enumerate(fills):
        sheet.alpha_composite(rounded(size, radius, fill, outline), (0, index * size[1]))
    return sheet


def portrait(n=112):
    return rounded((n, n), n // 2, (20, 22, 26, 190), BONE + (110,))


def title_font(ttf, out, size=30, cell=48, stroke=2):
    """OTClient font: 16 columns of cp1252 glyphs from 32, widths measured by
    the client from the pixels of each cell."""
    font = ImageFont.truetype(str(ttf), size)
    ascent, _descent = font.getmetrics()
    sheet = Image.new('RGBA', (16 * cell, 14 * cell))
    draw = ImageDraw.Draw(sheet)
    for code in range(32, 256):
        try:
            char = bytes([code]).decode('cp1252')
        except UnicodeDecodeError:
            continue
        if char.isspace():
            continue
        left = font.getbbox(char, stroke_width=stroke)[0]
        x, y = (code - 32) % 16 * cell, (code - 32) // 16 * cell
        draw.text((x - left, y + 4), char, font=font, fill=(255, 255, 255, 255),
                  stroke_width=stroke, stroke_fill=(0, 0, 0, 255))
    out.mkdir(parents=True, exist_ok=True)
    sheet.save(out / 'charselect-title_cp1252.png', optimize=True)
    (out / 'charselect-title.otfont').write_text(
        'Font\n  name: charselect-title\n  texture: charselect-title_cp1252\n'
        '  height: %d\n  glyph-size: %d %d\n  spacing: -3 0\n  space-width: %d\n'
        % (ascent + 12, cell, cell, size // 3))


def iris(n=320):
    image = Image.new('RGBA', (n, n))
    pixels = image.load()
    for y in range(n):
        for x in range(n):
            r = math.hypot(x + .5 - n / 2, y + .5 - n / 2) / (n / 2)
            pixels[x, y] = (0, 0, 0, 0 if r < .80 else (90 if r < .86 else (170 if r < .92 else 255)))
    return image


def teleport(things):
    scenes = scenes_module()
    data = (things / 'Tibia.dat').read_bytes()
    sprites = scenes.Sprites(things / 'Tibia.spr')
    item_count, outfit_count, effect_count, missile_count = struct.unpack_from('<4H', data, 4)
    offset = 12
    for index in range((item_count - 99) + outfit_count + TELEPORT_EFFECT):
        while True:
            attr = data[offset]
            offset += 1
            if attr == 0xFF:
                break
            if attr in scenes.ATTR_U16:
                offset += 2
            elif attr in (scenes.ATTR_LIGHT, scenes.ATTR_DISPLACEMENT):
                offset += 4
        w, h = data[offset], data[offset + 1]
        offset += 2
        if w > 1 or h > 1:
            offset += 1
        layers, px, py, pz, phases = data[offset:offset + 5]
        offset += 5
        count = w * h * layers * px * py * pz * phases
        ids = struct.unpack_from('<%dH' % count, data, offset)
        offset += 2 * count
    # the last thing read is the teleport effect (1x1, one layer)
    strip = Image.new('RGBA', (32 * phases, 32))
    for phase in range(phases):
        strip.alpha_composite(sprites.get(ids[phase * px * py * pz * layers]), (phase * 32, 0))
    return strip


def main():
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--things', required=True, type=Path, help='folder with Tibia.dat and Tibia.spr (7.72)')
    parser.add_argument('--out', type=Path, default=ROOT / 'client/data/images/charselect/fx')
    parser.add_argument('--fonts', type=Path, default=ROOT / 'client/data/fonts')
    parser.add_argument('--ttf', type=Path, default=Path('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'),
                        help='bold TrueType font for the character name (default: DejaVu Sans Bold)')
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    light().save(args.out / 'light.png', optimize=True)
    portrait().save(args.out / 'portrait.png', optimize=True)
    states((48, 44), 12, [(224, 147, 74, 255), (238, 166, 96, 255), (198, 124, 56, 255)]).save(
        args.out / 'button-enter.png', optimize=True)
    states((44, 44), 12, [(20, 22, 26, 185), (44, 48, 54, 225), (12, 13, 16, 235)], BONE + (70,)).save(
        args.out / 'button-nav.png', optimize=True)
    iris().save(args.out / 'iris.png', optimize=True)
    teleport(args.things).save(args.out / 'teleport.png', optimize=True)
    title_font(args.ttf, args.fonts)
    print('written to', args.out, 'and', args.fonts)


if __name__ == '__main__':
    main()
