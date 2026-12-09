#!/usr/bin/env python3
"""Adds the two custom wall boards of the depots: the task board and the daily reward board.

The 7.72 client has one board to hang on a wall, the blackboard. These two are
drawn here so they cannot be mistaken for it, with the rules every wall hanging
of the game follows: the picture is drawn flat and then sheared by 45 degrees,
2x1 tiles on a north wall and 1x2 tiles on a west wall, lit from the top left,
with a black outline of one pixel.

    client item   server item   board
    5302          5365          task board, north wall
    5303          5366          task board, west wall
    5304          5367          reward board, north wall
    5305          5368          reward board, west wall

The server ids differ because 5302-5364 are retired server items; the server
items are disguised as the client ones (items.xml, disguisetarget).

    python3 tools/generate/generate-wall-boards.py --things path/to/client/data/things/772

appends the four items to that Tibia.dat / Tibia.spr (not part of this
repository). Every run also makes sure data/items/items.otb and items.xml have
the server items and writes client/data/images/dailyrewards/medals.png.
Running it again changes nothing. Requires Pillow.
"""
import argparse
import math
import struct
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
BASE_ITEMS = 5301          # last item of the original 7.72 Tibia.dat
FIRST_SERVER_ID = 5365
BLACKBOARD_NORTH, BLACKBOARD_WEST = 2597, 2602
U16_ATTRS = {0, 8, 9, 25, 28, 29}

K = (8, 6, 4, 255)
WOOD = [(58, 34, 14), (104, 64, 26), (146, 96, 42), (186, 132, 66), (214, 168, 100)]
DARK = [(30, 20, 12), (60, 40, 22), (88, 60, 34), (120, 86, 50), (150, 112, 70)]
CORK = [(120, 88, 50), (156, 120, 74), (180, 144, 94)]
PAPER = [(132, 106, 62), (190, 168, 116), (222, 204, 154), (240, 228, 188)]
RED = [(96, 14, 12), (164, 28, 24), (214, 66, 52)]
BLUE = [(24, 40, 96), (40, 70, 150)]
PLANK = [(52, 32, 16), (78, 50, 24), (98, 66, 34)]
BRONZE = [(96, 52, 22), (164, 98, 48), (216, 150, 90)]
SILVER = [(84, 88, 98), (152, 158, 170), (226, 230, 238)]
GOLD = [(120, 84, 14), (200, 152, 40), (246, 218, 104)]
IRON = [(40, 40, 46), (110, 112, 120), (180, 182, 190)]
INK = (60, 40, 24)


def rgba(colour):
    return colour + (255,)


def frame(width, height, ramp):
    """Wooden frame of 3 pixels inside a black outline; the top and left edges catch the light."""
    image = Image.new('RGBA', (width, height), (0, 0, 0, 0))
    pixels = image.load()
    for y in range(height):
        for x in range(width):
            edge = min(x, y, width - 1 - x, height - 1 - y)
            if edge == 0:
                pixels[x, y] = K
            elif edge == 1:
                pixels[x, y] = rgba(ramp[4] if (y == 1 or x == 1) and x < width - 2 and y < height - 2 else ramp[1])
            elif edge == 2:
                pixels[x, y] = rgba(ramp[3] if y == 2 or x == 2 else ramp[2])
            elif edge == 3:
                pixels[x, y] = rgba(ramp[0])
    for x in range(5, width - 4, 7):
        pixels[x, 2] = rgba(ramp[2])
    for y in range(6, height - 4, 6):
        pixels[2, y] = rgba(ramp[2])
    return image


def fill(image, colour_at):
    pixels = image.load()
    for y in range(4, image.height - 4):
        for x in range(4, image.width - 4):
            pixels[x, y] = rgba(colour_at(x - 4, y - 4))


def task_board(width, height):
    """Cork in a dark frame with three "wanted" posters, each one nailed and with a dark head on it."""
    image = frame(width, height, DARK)
    pixels = image.load()
    fill(image, lambda x, y: CORK[2] if (x * 7 + y * 5) % 11 == 0 else (CORK[0] if (x * 3 + y * 7) % 13 == 0 else CORK[1]))
    for x in range(4, width - 4):
        pixels[x, 4] = rgba(CORK[0])
    for y in range(4, height - 4):
        pixels[4, y] = rgba(CORK[0])
    upright = height > width
    if upright:
        posters = [(7, 6 + index * 7, 13, 6) for index in range(3)]
    else:
        posters = [(6 + index * 7, 7 + (index % 2), 6, 12) for index in range(3)]
    for index, (left, top, w, h) in enumerate(posters):
        for y in range(top, top + h):
            for x in range(left, left + w):
                pixels[x, y] = rgba(PAPER[2] if (x + y * 3 + index) % 7 else PAPER[3])
        for x in range(left, left + w):
            pixels[x, top + h - 1] = rgba(PAPER[1])
        for y in range(top, top + h):
            pixels[left + w - 1, y] = rgba(PAPER[1])
        for x in range(left + 1, left + w):                      # shadow on the cork
            pixels[x, top + h] = rgba(CORK[0])
        pixels[left + w // 2, top] = rgba(IRON[2])               # nail
        pixels[left + w // 2, top + 1] = rgba(IRON[0])
        if upright:
            cx, cy = left + 3, top + 3
            for x in range(left + 6, left + w - 2):
                pixels[x, top + 2] = rgba(INK) if x % 3 else rgba(PAPER[1])
                pixels[x, top + 4] = rgba(RED[1])
        else:
            cx, cy = left + 2, top + 5
            for x in range(left + 1, left + w - 1):
                pixels[x, top + 2] = rgba(INK)                   # "WANTED"
                pixels[x, top + 9] = rgba(RED[1])                # the reward
        for dx in (0, 1):                                        # the wanted head
            for dy in (0, 1, 2):
                pixels[cx + dx, cy + dy - 1] = rgba(INK)
        pixels[cx, cy - 1] = rgba(DARK[3])
    return image


def medal(pixels, cx, cy, ramp):
    for dx, dy in ((0, -1), (-1, 0), (0, 0), (1, 0), (0, 1)):
        pixels[cx + dx, cy + dy] = rgba(ramp[1])
    for dx, dy in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
        pixels[cx + dx, cy + dy] = rgba(ramp[0])
    pixels[cx, cy - 1] = rgba(ramp[2])
    pixels[cx - 1, cy] = rgba(ramp[2])
    pixels[cx + 1, cy + 1] = rgba(ramp[0])
    pixels[cx, cy + 1] = rgba(ramp[0])
    for dx in (-2, 2):
        pixels[cx + dx, cy] = K


def reward_board(width, height):
    """Dark planks in a light frame with three medals on ribbons: bronze, silver and gold."""
    image = frame(width, height, WOOD)
    pixels = image.load()
    fill(image, lambda x, y: PLANK[0] if x % 6 == 5 else (PLANK[2] if (x * 7 + y * 3) % 13 == 0 else PLANK[1]))
    upright = height > width
    for index, ramp in enumerate((BRONZE, SILVER, GOLD)):
        if upright:
            cx, cy = width // 2 + (index - 1) * 3, 8 + index * 8
        else:
            cx, cy = 8 + index * 7, height // 2 + 2 + (index - 1) * 2
        top = max(5, cy - 5)
        ribbon = BLUE if index == 1 else RED
        for y in range(top, cy):
            pixels[cx, y] = rgba(ribbon[1])
            pixels[cx - 1, y] = rgba(ribbon[0])
        pixels[cx, top] = rgba(IRON[2])
        pixels[cx - 1, top] = rgba(IRON[1])
        medal(pixels, cx, cy + 1, ramp)
    return image


def north(art):
    """30x28 flat picture -> 64x32, hanging on a north wall (each row one pixel further right)."""
    out = Image.new('RGBA', (64, 32), (0, 0, 0, 0))
    source, target = art.load(), out.load()
    for y in range(art.height):
        for x in range(art.width):
            target[x + y + 3, y] = source[x, y]
    return out


def west(art):
    """28x30 flat picture -> 32x64, hanging on a west wall (each column one pixel further down)."""
    out = Image.new('RGBA', (32, 64), (0, 0, 0, 0))
    source, target = art.load(), out.load()
    for y in range(art.height):
        for x in range(art.width):
            target[x, y + x + 3] = source[x, y]
    return out


# name, like (the blackboard whose flags are copied), picture, tiles as (left, top) in sprite order
BOARDS = [
    ('task board', BLACKBOARD_NORTH, lambda: north(task_board(30, 28)), ((32, 0), (0, 0))),
    ('task board', BLACKBOARD_WEST, lambda: west(task_board(28, 30)), ((0, 32), (0, 0))),
    ('reward board', BLACKBOARD_NORTH, lambda: north(reward_board(30, 28)), ((32, 0), (0, 0))),
    ('reward board', BLACKBOARD_WEST, lambda: west(reward_board(28, 30)), ((0, 32), (0, 0))),
]


# ---------------------------------------------------------------- Tibia.dat / Tibia.spr
def skip_thing(raw, pos):
    """Returns (offset where the attributes end, offset after the thing)."""
    while True:
        attr = raw[pos]
        pos += 1
        if attr == 0xFF:
            break
        if attr in U16_ATTRS:
            pos += 2
        elif attr in (21, 24):  # light, displacement
            pos += 4
    attrs_end = pos
    width, height = raw[pos], raw[pos + 1]
    pos += 2
    if width > 1 or height > 1:
        pos += 1
    count = width * height
    for value in raw[pos:pos + 5]:
        count *= value
    return attrs_end, pos + 5 + 2 * count


def encode_sprite(image):
    """One 32x32 RGBA tile -> sprite record (colour key, size, transparent/coloured runs)."""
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


def build_things(things, out):
    dat_raw, spr_raw = (things / 'Tibia.dat').read_bytes(), (things / 'Tibia.spr').read_bytes()
    items = struct.unpack_from('<H', dat_raw, 4)[0]
    if items == BASE_ITEMS + len(BOARDS):
        print('The boards are already in these files; nothing to do.')
        return False
    if items != BASE_ITEMS:
        raise SystemExit(f'Expected a 7.72 Tibia.dat with {BASE_ITEMS} items, found {items}.')
    spr_signature, spr_count = struct.unpack_from('<IH', spr_raw, 0)

    pos, attributes = 12, {}
    for item_id in range(100, items + 1):
        start = pos
        attrs_end, pos = skip_thing(dat_raw, pos)
        if item_id in (BLACKBOARD_NORTH, BLACKBOARD_WEST):
            attributes[item_id] = dat_raw[start:attrs_end]  # same flags as the blackboard, 0xFF included
    items_end = pos

    records, entries, next_id = [], bytearray(), spr_count
    for _name, like, draw, tiles in BOARDS:
        picture = draw()
        ids = []
        for left, top in tiles:
            next_id += 1
            records.append(encode_sprite(picture.crop((left, top, left + 32, top + 32))))
            ids.append(next_id)
        size = (2, 1) if like == BLACKBOARD_NORTH else (1, 2)
        # width, height, exact size 32, 1 layer, 1x1x1 patterns, 1 frame
        entries += attributes[like] + bytes(size + (32, 1, 1, 1, 1, 1)) + struct.pack('<2H', *ids)
    if next_id > 0xFFFF:
        raise SystemExit('Tibia.spr has no room for more sprites.')

    new_dat = bytearray(dat_raw[:items_end] + bytes(entries) + dat_raw[items_end:])
    struct.pack_into('<H', new_dat, 4, items + len(BOARDS))

    added, table_end = len(records), 6 + spr_count * 4
    offsets = [offset + 4 * added if offset else 0 for offset in struct.unpack_from(f'<{spr_count}I', spr_raw, 6)]
    position = len(spr_raw) + 4 * added
    for record in records:
        offsets.append(position)
        position += len(record)
    new_spr = (struct.pack('<IH', spr_signature, spr_count + added) + struct.pack(f'<{len(offsets)}I', *offsets)
               + spr_raw[table_end:] + b''.join(records))

    out.mkdir(parents=True, exist_ok=True)
    (out / 'Tibia.dat').write_bytes(bytes(new_dat))
    (out / 'Tibia.spr').write_bytes(new_spr)
    print(f'Added items {BASE_ITEMS + 1}-{BASE_ITEMS + len(BOARDS)} and {added} sprites to {out}.')
    return True


# ---------------------------------------------------------------- items.otb / items.xml
def escape(data):
    out = bytearray()
    for byte in data:
        if byte >= 0xFD:
            out.append(0xFD)
        out.append(byte)
    return bytes(out)


def build_server_items(root):
    otb_path, xml_path = root / 'data/items/items.otb', root / 'data/items/items.xml'
    otb, xml = otb_path.read_bytes(), xml_path.read_text(encoding='utf-8')
    changed = False
    if f'<item id="{FIRST_SERVER_ID}"' not in xml:
        lines = []
        for index, (name, _like, _draw, _tiles) in enumerate(BOARDS):
            lines.append(f'\t<item id="{FIRST_SERVER_ID + index}" article="a" name="{name}">\n'
                         '\t\t<attribute key="disguise" value="1" />\n'
                         f'\t\t<attribute key="disguisetarget" value="{BASE_ITEMS + 1 + index}" />\n'
                         '\t</item>\n')
        xml_path.write_text(xml.replace('</items>', ''.join(lines) + '</items>'), encoding='utf-8', newline='\n')
        changed = True
    last = struct.pack('<H', FIRST_SERVER_ID + len(BOARDS) - 1)
    if escape(b'\x10\x02\x00' + last) not in otb:
        if not otb.endswith(b'\xff\xff'):
            raise SystemExit('Unexpected end of items.otb.')
        nodes = bytearray()
        for index in range(len(BOARDS)):
            server_id = struct.pack('<H', FIRST_SERVER_ID + index)
            # group none, flag "hangable" like the blackboard, server id, client id
            props = struct.pack('<I', 0x100000) + b'\x10\x02\x00' + server_id + b'\x11\x02\x00' + server_id
            nodes += b'\xfe\x00' + escape(props) + b'\xff'
        otb_path.write_bytes(otb[:-1] + bytes(nodes) + b'\xff')
        changed = True
    print('items.otb and items.xml: ' + (f'added {FIRST_SERVER_ID}-{FIRST_SERVER_ID + len(BOARDS) - 1}.' if changed else 'already have the boards.'))


# ---------------------------------------------------------------- client pictures
def medal_picture(low, mid, high, ribbon, ribbon_dark):
    """26x36: a ribbon and a round medal with a cross, lit from the top left."""
    image = Image.new('RGBA', (26, 36), (0, 0, 0, 0))
    pixels = image.load()
    for y in range(36):
        for x in range(26):
            colour = None
            if y < 16:
                centre = abs(x - 12.5)
                if centre < 5:
                    colour = (17, 17, 17) if centre > 4 else (ribbon_dark if x < 12 else ribbon)
            else:
                dx, dy = x - 12.5, y - 24.5
                distance = math.hypot(dx, dy)
                if distance <= 10.4:
                    if distance > 9.2:
                        colour = (17, 17, 17)
                    elif distance > 6.6:
                        colour = high if dx + dy < 0 else low
                    elif distance > 5.6:
                        colour = low if dx + dy < 0 else high
                    elif (abs(dx) < 1.2 and abs(dy) < 3.6) or (abs(dy) < 1.2 and abs(dx) < 3.6):
                        colour = low
                    else:
                        colour = mid
            if colour:
                pixels[x, y] = rgba(colour)
    return image


def build_client_pictures(root):
    out = root / 'client/data/images/dailyrewards'
    out.mkdir(parents=True, exist_ok=True)
    medals = [medal_picture(BRONZE[0], BRONZE[1], BRONZE[2], RED[1], RED[0]),
              medal_picture(SILVER[0], SILVER[1], SILVER[2], BLUE[1], BLUE[0]),
              medal_picture(GOLD[0], GOLD[1], GOLD[2], RED[1], RED[0])]
    sheet = Image.new('RGBA', (26 * 3, 36 * 2), (0, 0, 0, 0))
    for index, picture in enumerate(medals):
        sheet.alpha_composite(picture, (index * 26, 0))
        grey = picture.convert('LA').point(lambda value: value * 0.55).convert('RGBA')
        grey.putalpha(picture.getchannel('A'))
        sheet.alpha_composite(grey, (index * 26, 36))  # second row: seal still locked
    sheet.save(out / 'medals.png', optimize=True)
    print('wrote', out / 'medals.png', sheet.size)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--things', type=Path, help="folder with the client's Tibia.dat and Tibia.spr (data/things/772)")
    parser.add_argument('--out', type=Path, help='where to write the new pair (default: over the originals)')
    args = parser.parse_args()
    build_server_items(ROOT)
    build_client_pictures(ROOT)
    if args.things:
        build_things(args.things, args.out or args.things)


if __name__ == '__main__':
    main()
