#!/usr/bin/env python3
"""Build the minimap marks every player starts with (data/minimap-markers.txt).

Positions come from the server data, so the file follows the map:

  stairs, ladders and rope spots that lead up   -> up arrow
  holes, stairs and grates that lead down       -> down arrow
    (not inside the towns, where they cover the whole map)
  NPCs selling runes, wands, mana/life fluids   -> bag
  NPCs selling weapons, armor or shields        -> sword
  NPCs selling bows, arrows, bolts or spears    -> spear
  NPCs selling food                             -> mouth
  NPCs selling tools (rope, shovel, torch...)   -> check mark
  money changers, jewellers and gem traders     -> dollar sign
  other shops (furniture, flowers, music...)    -> star
  captains, ferrymen and carpet pilots          -> flag
  depots (one mark per group of lockers)        -> lock
  town temples                                  -> cross
  quest chests                                  -> exclamation mark

NPC positions come from data/world/spawns.xml, the file the server spawns
them from; the Home line of an .npc file is not used.

Each line of the output is `x,y,z,icon,description`. The client reads it in
modules/gamelib/ui/uiminimap.lua and shows the marks without saving them, so
the marks a player creates stay in that player's own settings.

    python3 tools/generate/generate-minimap-markers.py
"""
import argparse
import importlib.util
import re
import struct
import xml.etree.ElementTree as ET
from pathlib import Path

import sys
sys.path.insert(0, str(Path(__file__).resolve().parent))
import itemdata  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]

# Icon numbers of the client images /images/game/minimap/flagN.png.
ICON_TOOLS, ICON_QUEST, ICON_SHOP, ICON_TEMPLE, ICON_FOOD, ICON_AMMO, ICON_MELEE = 0, 2, 3, 5, 6, 7, 8
ICON_TRAVEL, ICON_DEPOT, ICON_MAGIC, ICON_BANK, ICON_UP, ICON_DOWN = 9, 10, 11, 13, 14, 15

# A tile holds one mark; when two things share a tile the first of these wins.
PRIORITY = [ICON_TEMPLE, ICON_DEPOT, ICON_TRAVEL, ICON_BANK, ICON_MAGIC, ICON_MELEE, ICON_AMMO, ICON_FOOD,
            ICON_TOOLS, ICON_SHOP, ICON_QUEST, ICON_UP, ICON_DOWN]

BLANK_RUNE = 3147
VIAL = 2874
MAGIC_FLUIDS = {10, 11}  # mana fluid, life fluid
TOOL_WORDS = ("rope", "shovel", "pick", "torch", "machete", "crowbar", "fishing rod", "scythe", "backpack", "watch")
JEWEL_WORDS = re.compile(r"\b(pearl|small (ruby|amethyst|diamond|emerald|sapphire)|ring|amulet|necklace|talisman|scarab coin)$")
# Fewest goods of a kind before the NPC counts as that kind of shop.
MIN_GOODS = {"melee": 3, "tools": 3, "food": 2, "shop": 2}
SHOP_KINDS = {
    "magic": (ICON_MAGIC, "Runas e fluidos"),
    "melee": (ICON_MELEE, "Armas e armaduras"),
    "ammo": (ICON_AMMO, "Arcos e flechas"),
    "food": (ICON_FOOD, "Comida"),
    "tools": (ICON_TOOLS, "Ferramentas"),
    "jewel": (ICON_BANK, "Joias e gemas"),
    "shop": (ICON_SHOP, "Loja"),
}
KIND_ORDER = ["magic", "melee", "ammo", "jewel", "food", "tools", "shop"]
TRAVEL_JOB = re.compile(r"captain|ferr|carpet|steamship|take along people|transport", re.I)
DEPOT_GROUP = 12  # lockers closer than this many tiles belong to the same depot
OTBM_ITEM, OTBM_TOWN = 6, 13

# Towns where the up and down arrows are left out: name, x and y range, floors.
# The ranges follow the house tiles of each town with some margin around them.
# Floors below the street level (sewers, caves) keep their arrows, except in
# Kazordoon, which is built inside the mountain.
TOWN_AREAS = [
    ("Thais", 32240, 32495, 32128, 32351, 0, 7),
    ("Carlin", 32240, 32447, 31632, 31871, 0, 7),
    ("Ab'Dendriel", 32592, 32751, 31552, 31711, 0, 7),
    ("Kazordoon", 32560, 32687, 31792, 31983, 0, 12),
    ("Venore", 32864, 33023, 32016, 32159, 0, 7),
    ("Edron", 33120, 33359, 31728, 31919, 0, 7),
    ("Darashia", 33168, 33311, 32368, 32495, 0, 7),
    ("Ankrahmun", 33040, 33263, 32752, 32895, 0, 7),
    ("Port Hope", 32528, 32719, 32720, 32831, 0, 7),
]


def in_town(x, y, z):
    return any(x0 <= x <= x1 and y0 <= y <= y1 and z0 <= z <= z1 for _, x0, x1, y0, y1, z0, z1 in TOWN_AREAS)
OTBM_ATTR_CHEST_QUEST = 28
# Sizes of the OTBM item attributes that come before the chest quest number.
OTBM_ATTR_SIZES = {3: 4, 4: 2, 5: 2, 8: 5, 9: 2, 10: 2, 12: 1, 14: 1, 15: 1, 16: 4, 17: 1,
                   18: 4, 20: 4, 21: 4, 22: 2, 23: 2, 24: 2, 25: 2, 26: 2, 27: 2, 28: 2,
                   33: 4, 34: 4, 35: 4, 36: 4, 37: 1, 38: 1}
OTBM_ATTR_STRINGS = {1, 2, 6, 7, 11, 13, 19, 30, 31, 32}


def lua_id_list(text, name):
    body = re.search(r"local\s+%s\s*=\s*\{(.*?)\}" % name, text, re.S)
    return {int(number) for number in re.findall(r"\d+", body.group(1))} if body else set()


def floor_change_items(root):
    """Item ids that take a player up or down, read from the scripts that do it."""
    up, down = set(), set()
    step = (root / "data/movements/scripts/others/floorchange.lua").read_text(encoding="latin-1")
    for item_id, z in re.findall(r"\[(\d+)\]\s*=\s*\{[^}]*z\s*=\s*(-?\d+)", step):
        (down if int(z) > 0 else up).add(int(item_id))
    use = (root / "data/actions/scripts/others/teleporters.lua").read_text(encoding="latin-1")
    up |= lua_id_list(use, "upstairs")
    down |= lua_id_list(use, "downstairs")
    rope = (root / "data/actions/scripts/others/rope.lua").read_text(encoding="latin-1")
    up |= lua_id_list(rope, "ropeSpots")
    return up, down - up




def npc_text(root, path, seen=None):
    """An NPC file with the generic files it includes."""
    seen = seen or set()
    if path in seen or not path.exists():
        return ""
    seen.add(path)
    text = path.read_text(encoding="latin-1")
    for include in re.findall(r'^\s*@"([^"]+)"', text, re.M):
        text += "\n" + npc_text(root, root / "data/npc" / include, seen)
    return text


def item_kind(item, data, info, fluids):
    """Kind of shop an item belongs to. Vials count as magic goods at the NPCs
    that sell mana or life fluid (Sandra in Edron sells them with potions)."""
    flags, attrs = info.get("flags", set()), info.get("attrs", {})
    name = info.get("name", "")
    if item == VIAL:
        return "magic" if fluids else "shop"
    if item == BLANK_RUNE or flags & {"Rune", "Wand"}:
        return "magic"
    if flags & {"Distance", "Ammo"}:
        return "ammo"
    if flags & {"Weapon", "Armor", "Shield"}:
        return "melee"
    if JEWEL_WORDS.search(name):
        return "jewel"
    if "Nutrition" in attrs:
        return "food"
    if any(word in name for word in TOOL_WORDS):
        return "tools"
    return "shop"


def npc_spawns(root):
    """Name and position of every NPC the server spawns."""
    tree = ET.parse(root / "data/world/spawns.xml").getroot()
    for spawn in tree.iter("spawn"):
        cx, cy = int(spawn.get("centerx")), int(spawn.get("centery"))
        for npc in spawn.findall("npc"):
            yield npc.get("name"), (cx + int(npc.get("x")), cy + int(npc.get("y")), int(npc.get("z")))


def npc_marks(root, items):
    marks = []
    for file_name, pos in npc_spawns(root):
        path = root / "data/npc" / (file_name.lower() + ".npc")
        if not path.exists():
            continue
        own = path.read_text(encoding="latin-1")
        found = re.search(r'^Name\s*=\s*"([^"]+)"', own, re.M)
        name = found.group(1) if found else file_name
        text = npc_text(root, path)
        job = re.search(r'^\s*"job"\s*->\s*"([^"]*)"', own, re.M)
        sails = len(re.findall(r'"bring".*Teleport\(', own))
        if "Teleport(" in own and (sails >= 2 or (job and TRAVEL_JOB.search(job.group(1)))):
            marks.append((pos, ICON_TRAVEL, "Viagem: " + name))
            continue
        if re.search(r'^\s*@"gen-bank\.ndb"', own, re.M):
            marks.append((pos, ICON_BANK, "Troca de moedas: " + name))
            continue
        if re.search(r'^\s*@"gen-t-furniture', own, re.M):
            marks.append((pos, ICON_SHOP, "Moveis: " + name))
            continue
        sold, bought = {}, {}
        for line in text.splitlines():
            line = line.strip()
            if line.startswith("#") or "Price=" not in line:
                continue
            found = re.search(r"\bType=(\d+)", line)
            if not found:
                continue
            item = int(found.group(1))
            data = re.search(r"\bData=(\d+)", line)
            key = (item, int(data.group(1)) if data else None)
            # "Do you want to buy" is the player buying, so the NPC sells it.
            (sold if re.search(r"want to buy|wanna buy", line, re.I) else bought)[key] = True
        counts = {kind: 0 for kind in KIND_ORDER}
        # Count each good once. An NPC that sells only one or two things (a
        # smith with throwing knives) is marked by what it buys as well.
        goods = sold if len(sold) >= 3 else {**sold, **bought}
        fluids = any(item == VIAL and data in MAGIC_FLUIDS for item, data in sold)
        for item, data in goods:
            kind = item_kind(item, data, items.get(item, {}), fluids)
            if kind != "shop" or (item, data) in sold:  # a quest NPC buying odd things is no shop
                counts[kind] += 1
        for kind, least in MIN_GOODS.items():
            if counts[kind] < least:  # a general store with a knife is not a weapon shop
                counts[kind] = 0
        if not any(counts.values()):
            continue
        # The kind of goods the NPC trades the most of decides the mark; the
        # star is only for shops that fit no other kind.
        named = [k for k in KIND_ORDER if k != "shop" and counts[k]]
        kind = max(named, key=lambda k: (counts[k], -KIND_ORDER.index(k))) if named else "shop"
        icon, label = SHOP_KINDS[kind]
        marks.append((pos, icon, "%s: %s" % (label, name)))
    return marks


def depot_marks(lockers):
    """One mark for each group of depot lockers, on the locker in the middle."""
    groups = []
    for pos in sorted(lockers):
        for group in groups:
            if any(p[2] == pos[2] and abs(p[0] - pos[0]) <= DEPOT_GROUP and abs(p[1] - pos[1]) <= DEPOT_GROUP for p in group):
                group.append(pos)
                break
        else:
            groups.append([pos])
    marks = []
    for group in groups:
        cx = sum(p[0] for p in group) / len(group)
        cy = sum(p[1] for p in group) / len(group)
        middle = min(group, key=lambda p: (p[0] - cx) ** 2 + (p[1] - cy) ** 2)
        marks.append((middle, ICON_DEPOT, "Depot"))
    return marks


def chest_quest(props):
    """Quest number of a map item, or None when it is not a quest chest."""
    offset = 2
    while offset < len(props):
        attr = props[offset]
        offset += 1
        if attr == 0:
            return None
        if attr in OTBM_ATTR_STRINGS:
            offset += 2 + struct.unpack_from("<H", props, offset)[0]
            continue
        if attr == OTBM_ATTR_CHEST_QUEST:
            return struct.unpack_from("<H", props, offset)[0]
        if attr not in OTBM_ATTR_SIZES:
            raise ValueError(f"unknown OTBM item attribute {attr}")
        offset += OTBM_ATTR_SIZES[attr]
    return None


def map_marks(root, up, down, lockers_ids=frozenset()):
    """Stairs, holes, quest chests and temples of the map."""
    spec = importlib.util.spec_from_file_location("generate_minimap", ROOT / "tools/generate/generate-minimap.py")
    minimap = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(minimap)
    map_path = root / "data/world/map.otbm"
    marks, temples, lockers = [], {}, []
    # First pass for what read_map does not report: item attributes and towns.
    raw = map_path.read_bytes()
    stack, pos = [], 4
    while pos < len(raw):
        byte = raw[pos]
        pos += 1
        if byte == 0xFE:
            if stack:
                minimap.finish(stack[-1])
            parent = stack[-1] if stack else None
            node = {"kind": raw[pos], "props": bytearray(), "items": None, "tile": None,
                    "area": parent["area"] if parent else None,
                    "where": parent.get("where") if parent else None}
            stack.append(node)
            pos += 1
        elif byte == 0xFF:
            node = stack.pop()
            minimap.finish(node)
            props = bytes(node["props"])
            if node["kind"] in (5, 14):
                pass
            elif node["kind"] == OTBM_ITEM and node["where"] and chest_quest(props) is not None:
                marks.append((node["where"], ICON_QUEST, "Quest"))
            elif node["kind"] == OTBM_TOWN:
                size = struct.unpack_from("<H", props, 4)[0]
                town = props[6:6 + size].decode("latin-1")
                temples[struct.unpack_from("<HHB", props, 6 + size)] = "Templo de " + town
        else:
            if byte == 0xFD:
                byte = raw[pos]
                pos += 1
            stack[-1]["props"].append(byte)
            node = stack[-1]
            # A tile knows its position once its two offset bytes are read.
            if node["kind"] in (5, 14) and len(node["props"]) == 2 and node["area"]:
                node["where"] = (node["area"][0] + node["props"][0], node["area"][1] + node["props"][1], node["area"][2])

    for x, y, z, items in minimap.read_map(map_path):
        ids = set(items)
        if ids & lockers_ids:
            lockers.append((x, y, z))
        # Towns left in the map without a temple tile get no mark.
        if (x, y, z) in temples:
            marks.append(((x, y, z), ICON_TEMPLE, temples[(x, y, z)]))
        if in_town(x, y, z):
            continue
        if ids & up:
            marks.append(((x, y, z), ICON_UP, "Subida"))
        elif ids & down:
            marks.append(((x, y, z), ICON_DOWN, "Descida"))
    return marks + depot_marks(lockers)


def build(root, out_path):
    up, down = floor_change_items(root)
    items = itemdata.read_items(root)
    lockers = frozenset(i for i, item in items.items() if "Depot" in item["flags"] and "locker" in item["name"])
    marks = map_marks(root, up, down, lockers) + npc_marks(root, items)
    by_tile = {}
    for pos, icon, description in marks:
        current = by_tile.get(pos)
        if current is None or PRIORITY.index(icon) < PRIORITY.index(current[0]):
            by_tile[pos] = (icon, description)
    lines = ["# x,y,z,icon,description - generated by tools/generate/generate-minimap-markers.py"]
    counts = {}
    for (x, y, z), (icon, description) in sorted(by_tile.items(), key=lambda entry: (entry[0][2], entry[0][1], entry[0][0])):
        lines.append("%d,%d,%d,%d,%s" % (x, y, z, icon, description))
        counts[icon] = counts.get(icon, 0) + 1
    Path(out_path).write_text("\n".join(lines) + "\n", encoding="ascii")
    return counts


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--root", type=Path, default=ROOT)
    parser.add_argument("--out", type=Path, default=ROOT / "client/data/minimap-markers.txt")
    args = parser.parse_args()
    names = {ICON_UP: "subidas", ICON_DOWN: "descidas", ICON_MAGIC: "runas e fluidos", ICON_MELEE: "armas e armaduras",
             ICON_AMMO: "arcos e flechas", ICON_BANK: "moedas e joias", ICON_TEMPLE: "templos", ICON_QUEST: "quests",
             ICON_FOOD: "comida", ICON_TOOLS: "ferramentas", ICON_SHOP: "outras lojas", ICON_TRAVEL: "viagem",
             ICON_DEPOT: "depots"}
    result = build(args.root, args.out)
    for icon in PRIORITY:
        print("%-18s %d" % (names[icon], result.get(icon, 0)))
    print("total", sum(result.values()), "->", args.out)
