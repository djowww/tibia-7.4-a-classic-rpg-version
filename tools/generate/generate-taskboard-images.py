#!/usr/bin/env python3
"""Build the pictures of the task board window of the client.

The window is the wooden board that hangs in every depot: three "WANTED"
posters with the hunting tasks drawn for the character, and a second tab with
small posters of the wanted player killers (client/modules/game_taskboard).

Writes into client/data/images/taskboard:

    board.png   560x212  wooden planks with a dark frame
    poster.png  176x196  parchment of a hunting task, nailed at the top
    card.png    180x62   small parchment of a wanted player

The planks are the wooden floor of the game, so it needs the client's
Tibia.dat and Tibia.spr (7.72 format), which are not part of this repository:

    python3 tools/generate/generate-taskboard-images.py --things path/to/client/data/things/772

The sizes are mirrored in taskboard.otui. Requires Pillow.
"""
import argparse
import importlib.util
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
_spec = importlib.util.spec_from_file_location('scenes', Path(__file__).with_name('generate-charselect-scenes.py'))
scenes = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(scenes)

WOODEN_FLOOR = 408
BOARD = (560, 212)
POSTER = (176, 196)
CARD = (180, 62)
PAPER, PAPER_LIGHT, PAPER_EDGE, RULE = (214, 192, 140), (230, 214, 168), (111, 90, 48), (138, 116, 70)


def board(items, sprites):
    plank = sprites.get(items[WOODEN_FLOOR].sprites[0]).convert('RGB')
    picture = Image.new('RGB', BOARD)
    for y in range(0, BOARD[1], 32):
        for x in range(0, BOARD[0], 32):
            picture.paste(plank, (x, y))
    # Darker towards the frame, like a board lit from the middle of the room.
    pixels = picture.load()
    for y in range(BOARD[1]):
        for x in range(BOARD[0]):
            edge = min(x, y, BOARD[0] - 1 - x, BOARD[1] - 1 - y)
            shade = 0.5 + 0.28 * min(1.0, edge / 22.0)
            r, g, b = pixels[x, y]
            pixels[x, y] = (int(r * shade), int(g * shade), int(b * shade))
    draw = ImageDraw.Draw(picture)
    draw.rectangle((0, 0, BOARD[0] - 1, BOARD[1] - 1), outline=(42, 23, 8), width=2)
    draw.rectangle((2, 2, BOARD[0] - 3, BOARD[1] - 3), outline=(107, 69, 32), width=2)
    draw.rectangle((4, 4, BOARD[0] - 5, BOARD[1] - 5), outline=(42, 23, 8), width=1)
    return picture


def paper(size, rules=(), nail=True):
    width, height = size
    picture = Image.new('RGBA', size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(picture)
    draw.rectangle((2, 3, width - 1, height - 1), fill=(0, 0, 0, 115))  # shadow on the wood
    draw.rectangle((0, 0, width - 3, height - 4), fill=PAPER_EDGE + (255,))
    draw.rectangle((1, 1, width - 4, height - 5), fill=PAPER_LIGHT + (255,))
    draw.rectangle((2, 2, width - 5, height - 6), fill=PAPER + (255,))
    for y in rules:
        draw.line((14, y, width - 17, y), fill=RULE + (255,))
    if nail:
        x = (width - 3) // 2 - 2
        draw.rectangle((x - 1, 3, x + 5, 9), fill=(34, 34, 34, 255))
        draw.rectangle((x, 4, x + 4, 8), fill=(138, 138, 138, 255))
        draw.rectangle((x + 2, 6, x + 4, 8), fill=(84, 84, 84, 255))
    return picture


def main():
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--things', type=Path, required=True, help='folder with Tibia.dat and Tibia.spr (7.72)')
    parser.add_argument('--out', type=Path, default=ROOT / 'client/data/images/taskboard')
    args = parser.parse_args()

    items = scenes.load_items(args.things / 'Tibia.dat')
    sprites = scenes.Sprites(args.things / 'Tibia.spr')
    args.out.mkdir(parents=True, exist_ok=True)
    pictures = {
        'board.png': board(items, sprites),
        'poster.png': paper(POSTER, rules=(27, 118)),
        'card.png': paper(CARD, nail=False),
    }
    for name, picture in pictures.items():
        picture.save(args.out / name, optimize=True)
        print('wrote', args.out / name, picture.size)


if __name__ == '__main__':
    main()
