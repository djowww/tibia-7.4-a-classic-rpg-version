#!/usr/bin/env python3
"""Draws client/data/images/ui/rarity_glint.png, the ground mark of rare items.

One row per rarity tier, 32x32 columns. Column 0 is empty. Then come six spots
on the tile, each with the four 150 ms steps of a small star that lights up and
fades. game_rarityvisuals picks the column; nothing here needs the game files.
"""
import argparse
from pathlib import Path

from PIL import Image

TILE = 32
COLORS = [(95, 174, 120), (95, 143, 202), (160, 116, 200), (214, 168, 66), (210, 84, 90)]
SPOTS = [(11, 10), (20, 13), (14, 19), (22, 20), (9, 16), (17, 8)]
# (arm length, strength) of each step; Mythic gets a star one pixel larger.
STEPS = [(1, 0.6), (2, 1.0), (2, 0.8), (1, 0.45)]
STEPS_MYTHIC = [(2, 0.6), (3, 1.0), (2, 0.8), (1, 0.45)]


def lighten(color, amount):
    return tuple(round(channel + (255 - channel) * amount) for channel in color)


def put(image, x, y, color, alpha):
    if alpha > 0:
        image.putpixel((x, y), color + (round(min(1.0, alpha) * 255),))


def star(image, left, top, spot, color, arm, strength):
    x, y = left + spot[0], top + spot[1]
    if arm >= 2:
        for dx, dy in ((1, 1), (-1, -1), (1, -1), (-1, 1)):
            put(image, x + dx, y + dy, color, strength * 0.6)
    for distance in range(arm, 0, -1):
        # Only the pixel next to the core is lightened; the tips keep the pure
        # tier color so gold and red do not wash out to white on screen.
        tone = lighten(color, 0.3 if distance == 1 and arm > 1 else 0.0)
        alpha = strength * (1 - (distance - 1) * 0.28)
        for dx, dy in ((distance, 0), (-distance, 0), (0, distance), (0, -distance)):
            put(image, x + dx, y + dy, tone, alpha)
    put(image, x, y, (255, 255, 255), 0.55 + 0.45 * strength)


def build():
    columns = 1 + len(SPOTS) * len(STEPS)
    sheet = Image.new('RGBA', (columns * TILE, len(COLORS) * TILE), (0, 0, 0, 0))
    for row, color in enumerate(COLORS):
        steps = STEPS_MYTHIC if row == len(COLORS) - 1 else STEPS
        for spot_index, spot in enumerate(SPOTS):
            for step_index, (arm, strength) in enumerate(steps):
                column = 1 + spot_index * len(steps) + step_index
                star(sheet, column * TILE, row * TILE, spot, color, arm, strength)
    return sheet


def main():
    root = Path(__file__).resolve().parent.parent
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out', type=Path, default=root / 'client/data/images/ui/rarity_glint.png')
    args = parser.parse_args()
    build().save(args.out, optimize=True)
    print(args.out)


if __name__ == '__main__':
    main()
