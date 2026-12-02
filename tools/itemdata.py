"""Read data/items/items.otb + items.xml for the generator scripts.

read_items(root) returns {id: {"name", "description", "flags", "attrs"}} with the classic
flag and attribute names (Take, Unmove, Container, SlotType=HEAD, WeaponType=SWORD...),
so the wiki and minimap generators keep the same rules they always had.
"""
import struct
import xml.etree.ElementTree as ET
from pathlib import Path

OTB_GROUP_FLAGS = {1: "Bank", 3: "Weapon", 5: "Armor", 7: "TeleportAbsolute", 8: "MagicField",
                   10: "Key", 11: "Splash", 12: "FluidContainer"}
OTB_FLAG_NAMES = {0: "Unpass", 1: "Unthrow", 2: "Avoid", 3: "Height", 4: "MultiUse", 5: "Take",
                  7: "Cumulative", 14: "Text", 15: "Rotate", 16: "Hang", 17: "HookEast",
                  18: "HookSouth", 20: "AllowDistRead", 26: "ForceUse"}
FLAG_MOVEABLE = 1 << 6
FLAG_ALWAYSONTOP = 1 << 13
TOP_ORDER_FLAGS = {1: "Clip", 2: "Bottom", 3: "Top"}
TYPE_FLAGS = {"container": "Container", "chest": "Chest", "key": "Key", "door": "Door",
              "teleport": "TeleportAbsolute", "bed": "Bed", "rune": "Rune", "depot": "Depot",
              "mailbox": "Mailbox", "magicfield": "MagicField"}
WEAPON_FLAGS = {"shield": "Shield", "distance": "Distance", "wand": "Wand", "ammunition": "Ammo"}
BOOL_FLAGS = {"changeuse": "ChangeUse", "corpse": "Corpse", "destroy": "Destroy", "disguise": "Disguise",
              "showduration": "ShowDetail", "collisionevent": "CollisionEvent",
              "separationevent": "SeparationEvent", "useevent": "UseEvent", "distuse": "DistUse",
              "stopduration": "ExpireStop"}
ATTR_NAMES = {
    "containersize": "Capacity", "maxtextlen": "MaxLength", "rotateto": "RotateTarget",
    "duration": "TotalExpireTime", "decayto": "ExpireTarget", "charges": "TotalUses",
    "armor": "ArmorValue", "transformequipto": "EquipTarget", "transformdeequipto": "DeEquipTarget",
    "weight": "Weight", "changetarget": "ChangeTarget", "nutrition": "Nutrition",
    "fluidsource": "FluidSource", "avoiddamagetypes": "AvoidDamageTypes", "minimumlevel": "MinimumLevel",
    "beddirection": "BedDirection", "bedtarget": "BedTarget", "bedfree": "BedFree",
    "destroytarget": "DestroyTarget", "slottype": "SlotType", "speedboost": "SpeedBoost",
    "fistboost": "FistBoost", "swordboost": "SwordBoost", "clubboost": "ClubBoost", "axeboost": "AxeBoost",
    "shieldboost": "ShieldBoost", "distanceboost": "DistanceBoost", "magicboost": "MagicBoost",
    "percenthp": "PercentHP", "percentmp": "PercentMP", "suppressdrunk": "SuppressDrunk",
    "hitchance": "Hitchance", "maxhitchance": "MaxHitChance", "walkstack": "WalkStack",
    "invisible": "Invisible", "manashield": "ManaShield", "healthticks": "HealthTicks",
    "healthgain": "HealthGain", "manaticks": "ManaTicks", "managain": "ManaGain",
    "absorbmagic": "AbsorbMagic", "absorbenergy": "AbsorbEnergy", "absorbfire": "AbsorbFire",
    "absorbpoison": "AbsorbPoison", "absorblifedrain": "AbsorbLifeDrain", "absorbmanadrain": "AbsorbManaDrain",
    "absorbphysical": "AbsorbPhysical", "absorbhealing": "AbsorbHealing", "absorbundefined": "AbsorbUndefined",
    "attack": "Attack", "defense": "Defense", "range": "Range", "ammotype": "AmmoType",
    "missileeffect": "MissileEffect", "disguisetarget": "DisguiseTarget",
}
UPPER_VALUES = {"SlotType", "AmmoType", "FluidSource", "AvoidDamageTypes", "BedDirection"}


def otb_nodes(path):
    """Yield (group, flags, attributes) for every item node of an OTB file."""
    raw = Path(path).read_bytes()
    pos, depth, node, nodes = 4, 0, None, []
    while pos < len(raw):
        byte = raw[pos]
        pos += 1
        if byte == 0xFE:
            if node is not None:
                nodes.append(node)
            node = [depth, raw[pos], bytearray()]
            depth += 1
            pos += 1
        elif byte == 0xFF:
            if node is not None:
                nodes.append(node)
                node = None
            depth -= 1
        else:
            if byte == 0xFD:
                byte = raw[pos]
                pos += 1
            node[2].append(byte)
    for level, group, props in nodes:
        if level != 1:
            continue
        flags = struct.unpack_from("<I", props)[0]
        attrs, at = {}, 4
        while at < len(props):
            attr, size = props[at], struct.unpack_from("<H", props, at + 1)[0]
            attrs[attr] = bytes(props[at + 3:at + 3 + size])
            at += 3 + size
        yield group, flags, attrs


def read_items(root):
    root = Path(root)
    items = {}
    for group, otb_flags, otb_attrs in otb_nodes(root / "data/items/items.otb"):
        item_id = struct.unpack("<H", otb_attrs[0x10])[0]
        flags = {name for bit, name in OTB_FLAG_NAMES.items() if otb_flags & (1 << bit)}
        if not otb_flags & FLAG_MOVEABLE:
            flags.add("Unmove")
        if otb_flags & FLAG_ALWAYSONTOP and 0x2B in otb_attrs:
            flags.add(TOP_ORDER_FLAGS[otb_attrs[0x2B][0]])
        if group in OTB_GROUP_FLAGS:
            flags.add(OTB_GROUP_FLAGS[group])
        attrs = {}
        if 0x14 in otb_attrs:
            attrs["Waypoints"] = str(struct.unpack("<H", otb_attrs[0x14])[0])
        if 0x2A in otb_attrs:
            level, color = struct.unpack("<HH", otb_attrs[0x2A])
            attrs["Brightness"], attrs["LightColor"] = str(level), str(color)
        items[item_id] = {"name": "", "description": None, "flags": flags, "attrs": attrs}

    for node in ET.parse(root / "data/items/items.xml").getroot().iter("item"):
        item = items[int(node.get("id"))]
        article = node.get("article")
        item["name"] = (article + " " if article else "") + node.get("name", "")
        for attribute in node.findall("attribute"):
            key, value = attribute.get("key").lower(), attribute.get("value")
            if key == "description":
                item["description"] = value
            elif key == "type":
                item["flags"].add(TYPE_FLAGS[value])
            elif key == "weapontype" and value in WEAPON_FLAGS:
                item["flags"].add(WEAPON_FLAGS[value])
            elif key == "weapontype":
                item["attrs"]["WeaponType"] = value.upper()
            elif key in BOOL_FLAGS:
                item["flags"].add(BOOL_FLAGS[key])
            elif key == "allowpickupable":
                item["flags"].add("Unlay")
            elif key == "replaceable":
                item["flags"].add("NoReplace")
            elif key in ("writeable", "writeonceitemid"):
                item["flags"].add("Write" if key == "writeable" else "WriteOnce")
            elif key in ATTR_NAMES:
                name = ATTR_NAMES[key]
                item["attrs"][name] = value.upper() if name in UPPER_VALUES else value
        if "TotalExpireTime" in item["attrs"] and "ExpireStop" not in item["flags"]:
            item["flags"].add("Expire")
    return items
