/**
 * Tibia GIMUD Server - a free and open-source MMORPG server emulator
 * Copyright (C) 2017  Alejandro Mujica <alejandrodemujica@gmail.com>
 *
 * This program is free software; you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation; either version 2 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License along
 * with this program; if not, write to the Free Software Foundation, Inc.,
 * 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301 USA.
 */

#include "otpch.h"

#include "items.h"
#include "retired_item_ids.h"
#include "spells.h"
#include "movement.h"
#include "weapons.h"
#include "fileloader.h"

#include "pugicast.h"

extern MoveEvents* g_moveEvents;
extern Weapons* g_weapons;

Items::Items()
{
	items.reserve(6000);
	nameToItems.reserve(6000);
}

void Items::clear()
{
	items.clear();
	nameToItems.clear();
}

bool Items::reload()
{
	clear();
	if (!loadItems()) {
		return false;
	}

	g_moveEvents->reload();
	g_weapons->reload();
	g_weapons->loadDefaults();
	return true;
}

namespace {

// items.otb layout (OpenTibia / ItemEditor format; server id == client id here).
enum OtbRootAttr : uint8_t {
	OTB_ROOT_ATTR_VERSION = 0x01,
};

enum OtbItemAttr : uint8_t {
	OTB_ATTR_SERVERID = 0x10,
	OTB_ATTR_CLIENTID = 0x11,
	OTB_ATTR_SPEED = 0x14,
	OTB_ATTR_LIGHT2 = 0x2A,
	OTB_ATTR_TOPORDER = 0x2B,
};

enum OtbItemFlag : uint32_t {
	OTB_FLAG_BLOCK_SOLID = 1 << 0,
	OTB_FLAG_BLOCK_PROJECTILE = 1 << 1,
	OTB_FLAG_BLOCK_PATHFIND = 1 << 2,
	OTB_FLAG_HAS_HEIGHT = 1 << 3,
	OTB_FLAG_USEABLE = 1 << 4,
	OTB_FLAG_PICKUPABLE = 1 << 5,
	OTB_FLAG_MOVEABLE = 1 << 6,
	OTB_FLAG_STACKABLE = 1 << 7,
	OTB_FLAG_ALWAYSONTOP = 1 << 13,
	OTB_FLAG_READABLE = 1 << 14,
	OTB_FLAG_ROTATABLE = 1 << 15,
	OTB_FLAG_HANGABLE = 1 << 16,
	OTB_FLAG_VERTICAL = 1 << 17,
	OTB_FLAG_HORIZONTAL = 1 << 18,
	OTB_FLAG_ALLOWDISTREAD = 1 << 20,
	OTB_FLAG_FORCEUSE = 1 << 26,
};

// OTB groups: 0 none, 1 ground, 2 container, 3 weapon ... 13 door, 14 deprecated.
// The server has no container group (containers are an item type), so OTB 2 is "none".
bool otbGroupToServer(uint8_t otbGroup, itemgroup_t& group)
{
	if (otbGroup == 0 || otbGroup == 2) {
		group = ITEM_GROUP_NONE;
	} else if (otbGroup == 1) {
		group = ITEM_GROUP_GROUND;
	} else if (otbGroup >= 3 && otbGroup <= 13) {
		group = static_cast<itemgroup_t>(otbGroup - 1);
	} else {
		return false;
	}
	return true;
}

bool readOtbAttributeHeader(PropStream& stream, uint8_t& attribute, uint16_t& length)
{
	return stream.read<uint8_t>(attribute) && stream.read<uint16_t>(length) && stream.size() >= length;
}

int32_t xmlNumber(const pugi::xml_node& node)
{
	return pugi::cast<int32_t>(node.attribute("value").value());
}

std::string xmlIdentifier(const pugi::xml_node& node)
{
	return asLowerCaseString(node.attribute("value").as_string());
}

}

bool Items::loadFromOtb(const std::string& file)
{
	FileLoader f;
	if (!f.openFile(file.c_str(), "OTBI")) {
		std::cerr << "[Error - Items::loadFromOtb] Cannot open " << file << std::endl;
		return false;
	}

	uint32_t type;
	NODE root = f.getChildNode(NO_NODE, type);
	PropStream stream;
	if (!root || !f.getProps(root, stream)) {
		std::cerr << "[Error - Items::loadFromOtb] Invalid root node in " << file << std::endl;
		return false;
	}

	uint32_t rootFlags;
	uint8_t attribute;
	uint16_t length;
	if (!stream.read<uint32_t>(rootFlags) || !readOtbAttributeHeader(stream, attribute, length) ||
		attribute != OTB_ROOT_ATTR_VERSION || length < 12 || !stream.read<uint32_t>(majorVersion) ||
		!stream.read<uint32_t>(minorVersion) || !stream.read<uint32_t>(buildNumber)) {
		std::cerr << "[Error - Items::loadFromOtb] Missing version header in " << file << std::endl;
		return false;
	}

	for (NODE node = f.getChildNode(root, type); node != NO_NODE; node = f.getNextNode(node, type)) {
		itemgroup_t group;
		uint32_t flags;
		if (!otbGroupToServer(static_cast<uint8_t>(type), group) || !f.getProps(node, stream) ||
			!stream.read<uint32_t>(flags)) {
			std::cerr << "[Error - Items::loadFromOtb] Invalid item node in " << file << std::endl;
			return false;
		}

		uint16_t serverId = 0;
		uint16_t clientId = 0;
		uint16_t speed = 0;
		uint16_t lightLevel = 0;
		uint16_t lightColor = 0;
		uint8_t topOrder = 0;
		while (stream.size() > 0) {
			if (!readOtbAttributeHeader(stream, attribute, length)) {
				std::cerr << "[Error - Items::loadFromOtb] Truncated attribute in " << file << std::endl;
				return false;
			}

			bool ok;
			switch (attribute) {
				case OTB_ATTR_SERVERID: ok = length == 2 && stream.read<uint16_t>(serverId); break;
				case OTB_ATTR_CLIENTID: ok = length == 2 && stream.read<uint16_t>(clientId); break;
				case OTB_ATTR_SPEED: ok = length == 2 && stream.read<uint16_t>(speed); break;
				case OTB_ATTR_LIGHT2: ok = length == 4 && stream.read<uint16_t>(lightLevel) && stream.read<uint16_t>(lightColor); break;
				case OTB_ATTR_TOPORDER: ok = length == 1 && stream.read<uint8_t>(topOrder); break;
				default: ok = stream.skip(length); break; // name, sprite hash, minimap color...: editor data only
			}
			if (!ok) {
				std::cerr << "[Error - Items::loadFromOtb] Invalid attribute " << +attribute << " in " << file << std::endl;
				return false;
			}
		}

		if (serverId == 0 || clientId != serverId) {
			std::cerr << "[Error - Items::loadFromOtb] Item " << serverId << " must use the same server and client id ("
			          << clientId << ")" << std::endl;
			return false;
		}

		if (serverId >= items.size()) {
			items.resize(serverId + 1);
		}

		ItemType& it = items[serverId];
		if (it.id) {
			std::cerr << "[Error - Items::loadFromOtb] Item " << serverId << " defined twice" << std::endl;
			return false;
		}

		it.id = serverId;
		it.group = group;
		it.blockSolid = hasBitSet(OTB_FLAG_BLOCK_SOLID, flags);
		it.blockProjectile = hasBitSet(OTB_FLAG_BLOCK_PROJECTILE, flags);
		it.blockPathFind = hasBitSet(OTB_FLAG_BLOCK_PATHFIND, flags);
		it.hasHeight = hasBitSet(OTB_FLAG_HAS_HEIGHT, flags);
		it.multiUseEvent = hasBitSet(OTB_FLAG_USEABLE, flags);
		it.pickupable = hasBitSet(OTB_FLAG_PICKUPABLE, flags);
		it.moveable = hasBitSet(OTB_FLAG_MOVEABLE, flags);
		it.stackable = hasBitSet(OTB_FLAG_STACKABLE, flags);
		it.alwaysOnTop = hasBitSet(OTB_FLAG_ALWAYSONTOP, flags);
		it.canReadText = hasBitSet(OTB_FLAG_READABLE, flags);
		it.rotatable = hasBitSet(OTB_FLAG_ROTATABLE, flags);
		it.isHangable = hasBitSet(OTB_FLAG_HANGABLE, flags);
		it.isVertical = hasBitSet(OTB_FLAG_VERTICAL, flags);
		it.isHorizontal = hasBitSet(OTB_FLAG_HORIZONTAL, flags);
		it.allowDistRead = hasBitSet(OTB_FLAG_ALLOWDISTREAD, flags);
		it.forceUse = hasBitSet(OTB_FLAG_FORCEUSE, flags);
		it.alwaysOnTopOrder = it.alwaysOnTop ? topOrder : 0;
		it.speed = speed;
		it.lightLevel = static_cast<uint8_t>(lightLevel);
		it.lightColor = static_cast<uint8_t>(lightColor);
	}

	return true;
}

bool Items::loadFieldFromXml(ItemType& it, const pugi::xml_node& fieldNode)
{
	ConditionDamage* conditionDamage;
	const std::string fieldType = xmlIdentifier(fieldNode);
	if (fieldType == "fire") {
		conditionDamage = new ConditionDamage(CONDITIONID_COMBAT, CONDITION_FIRE);
		it.combatType = COMBAT_FIREDAMAGE;
	} else if (fieldType == "energy") {
		conditionDamage = new ConditionDamage(CONDITIONID_COMBAT, CONDITION_ENERGY);
		it.combatType = COMBAT_ENERGYDAMAGE;
	} else if (fieldType == "poison") {
		conditionDamage = new ConditionDamage(CONDITIONID_COMBAT, CONDITION_POISON);
		conditionDamage->setParam(CONDITION_PARAM_DELAYED, true);
		it.combatType = COMBAT_EARTHDAMAGE;
	} else {
		std::cerr << "[Error - Items::loadFromXml] Item " << it.id << ": unknown field type " << fieldType << std::endl;
		return false;
	}
	it.conditionDamage.reset(conditionDamage);

	// Entries apply in file order: each damage uses the ticks/count/start read before it.
	uint32_t ticks = 0;
	int32_t start = 0;
	int32_t count = 1;
	for (const pugi::xml_node& node : fieldNode.children("attribute")) {
		const std::string key = asLowerCaseString(node.attribute("key").as_string());
		if (key == "ticks") {
			ticks = xmlNumber(node);
		} else if (key == "count") {
			count = std::max<uint32_t>(1, xmlNumber(node));
		} else if (key == "start") {
			start = std::max<uint32_t>(0, xmlNumber(node));
		} else if (key == "damage") {
			int32_t damage = -xmlNumber(node);
			if (start > 0) {
				std::list<int32_t> damageList;
				ConditionDamage::generateDamageList(damage, start, damageList);
				for (int32_t damageValue : damageList) {
					conditionDamage->addDamage(1, ticks, -damageValue);
				}
				start = 0;
			} else {
				conditionDamage->addDamage(count, ticks, damage);
			}
		} else {
			std::cerr << "[Error - Items::loadFromXml] Item " << it.id << ": unknown field key " << key << std::endl;
			return false;
		}
	}

	conditionDamage->setParam(CONDITION_PARAM_FIELD, 1);
	if (conditionDamage->getTotalDamage() > 0) {
		conditionDamage->setParam(CONDITION_PARAM_FORCEUPDATE, 1);
	}
	return true;
}

bool Items::loadAttributeFromXml(ItemType& it, const std::string& key, const pugi::xml_node& node)
{
	if (key == "description") {
		it.description = node.attribute("value").as_string();
	} else if (key == "type") {
		const std::string value = xmlIdentifier(node);
		if (value == "container") {
			it.type = ITEM_TYPE_CONTAINER;
		} else if (value == "chest") {
			it.type = ITEM_TYPE_CHEST;
		} else if (value == "key") {
			it.type = ITEM_TYPE_KEY;
		} else if (value == "door") {
			it.type = ITEM_TYPE_DOOR;
		} else if (value == "teleport") {
			it.type = ITEM_TYPE_TELEPORT;
		} else if (value == "bed") {
			it.type = ITEM_TYPE_BED;
		} else if (value == "rune") {
			it.type = ITEM_TYPE_RUNE;
		} else if (value == "depot") {
			it.type = ITEM_TYPE_DEPOT;
		} else if (value == "mailbox") {
			it.type = ITEM_TYPE_MAILBOX;
		} else if (value == "magicfield") {
			it.type = ITEM_TYPE_MAGICFIELD;
		} else {
			return false;
		}
	} else if (key == "writeable") {
		it.canWriteText = xmlNumber(node) != 0;
	} else if (key == "writeonceitemid") {
		it.writeOnceItemId = xmlNumber(node);
	} else if (key == "changeuse") {
		it.changeUse = xmlNumber(node) != 0;
	} else if (key == "corpse") {
		it.corpse = xmlNumber(node) != 0;
	} else if (key == "destroy") {
		it.destroy = xmlNumber(node) != 0;
	} else if (key == "disguise") {
		it.disguise = xmlNumber(node) != 0;
	} else if (key == "showduration") {
		it.showDuration = xmlNumber(node) != 0;
	} else if (key == "collisionevent") {
		it.collisionEvent = xmlNumber(node) != 0;
	} else if (key == "separationevent") {
		it.separationEvent = xmlNumber(node) != 0;
	} else if (key == "useevent") {
		it.useEvent = xmlNumber(node) != 0;
	} else if (key == "distuse") {
		it.distUse = xmlNumber(node) != 0;
	} else if (key == "allowpickupable") {
		it.allowPickupable = xmlNumber(node) != 0;
	} else if (key == "replaceable") {
		it.replaceable = xmlNumber(node) != 0;
	} else if (key == "stopduration") {
		it.stopTime = xmlNumber(node) != 0;
	} else if (key == "containersize") {
		it.maxItems = xmlNumber(node);
	} else if (key == "changetarget" || key == "bedtarget") {
		it.transformToOnUse = xmlNumber(node);
	} else if (key == "nutrition") {
		it.nutrition = xmlNumber(node);
	} else if (key == "maxtextlen") {
		it.maxTextLen = xmlNumber(node);
	} else if (key == "fluidsource") {
		it.fluidSource = getFluidType(xmlIdentifier(node));
	} else if (key == "avoiddamagetypes") {
		it.combatType = getCombatType(xmlIdentifier(node));
		it.avoidDamageTypes = it.combatType;
	} else if (key == "minimumlevel") {
		it.minReqLevel = xmlNumber(node);
	} else if (key == "beddirection") {
		it.bedPartnerDir = getDirection(xmlIdentifier(node));
	} else if (key == "bedfree") {
		it.transformToFree = xmlNumber(node);
	} else if (key == "weight") {
		it.weight = xmlNumber(node);
	} else if (key == "rotateto") {
		it.rotateTo = xmlNumber(node);
	} else if (key == "destroytarget") {
		it.destroyTarget = xmlNumber(node);
	} else if (key == "slottype") {
		const std::string value = xmlIdentifier(node);
		if (value == "head") {
			it.slotPosition |= SLOTP_HEAD;
			it.legacyBodySlot = 1;
		} else if (value == "body") {
			it.slotPosition |= SLOTP_ARMOR;
			it.legacyBodySlot = 4;
		} else if (value == "legs") {
			it.slotPosition |= SLOTP_LEGS;
			it.legacyBodySlot = 7;
		} else if (value == "feet") {
			it.slotPosition |= SLOTP_FEET;
			it.legacyBodySlot = 8;
		} else if (value == "backpack") {
			it.slotPosition |= SLOTP_BACKPACK;
			it.legacyBodySlot = 3;
		} else if (value == "twohanded") {
			it.slotPosition |= SLOTP_TWO_HAND;
		} else if (value == "righthand") {
			it.slotPosition &= ~SLOTP_LEFT;
		} else if (value == "lefthand") {
			it.slotPosition &= ~SLOTP_RIGHT;
		} else if (value == "necklace") {
			it.slotPosition |= SLOTP_NECKLACE;
			it.legacyBodySlot = 2;
		} else if (value == "ring") {
			it.slotPosition |= SLOTP_RING;
			it.legacyBodySlot = 9;
		} else if (value == "ammo") {
			it.slotPosition |= SLOTP_AMMO;
			it.legacyBodySlot = 10;
		} else if (value == "hand") {
			it.slotPosition |= SLOTP_HAND;
		} else {
			return false;
		}
	} else if (key == "speedboost") {
		it.getAbilities().speed = xmlNumber(node);
	} else if (key == "fistboost") {
		it.getAbilities().skills[SKILL_FIST] = xmlNumber(node);
	} else if (key == "swordboost") {
		it.getAbilities().skills[SKILL_SWORD] = xmlNumber(node);
	} else if (key == "clubboost") {
		it.getAbilities().skills[SKILL_CLUB] = xmlNumber(node);
	} else if (key == "axeboost") {
		it.getAbilities().skills[SKILL_AXE] = xmlNumber(node);
	} else if (key == "shieldboost") {
		it.getAbilities().skills[SKILL_SHIELD] = xmlNumber(node);
	} else if (key == "distanceboost") {
		it.getAbilities().skills[SKILL_DISTANCE] = xmlNumber(node);
	} else if (key == "magicboost") {
		it.getAbilities().stats[STAT_MAGICPOINTS] = xmlNumber(node);
	} else if (key == "percenthp") {
		it.getAbilities().statsPercent[STAT_MAXHITPOINTS] = xmlNumber(node);
	} else if (key == "percentmp") {
		it.getAbilities().statsPercent[STAT_MAXMANAPOINTS] = xmlNumber(node);
	} else if (key == "suppressdrunk") {
		if (xmlNumber(node)) {
			it.getAbilities().conditionSuppressions |= CONDITION_DRUNK;
		}
	} else if (key == "hitchance") {
		it.hitChance = xmlNumber(node);
	} else if (key == "maxhitchance") {
		it.maxHitChance = xmlNumber(node);
	} else if (key == "walkstack") {
		it.walkStack = xmlNumber(node);
	} else if (key == "invisible") {
		if (xmlNumber(node)) {
			it.getAbilities().invisible = true;
		}
	} else if (key == "manashield") {
		if (xmlNumber(node)) {
			it.getAbilities().manaShield = true;
		}
	} else if (key == "healthticks") {
		Abilities& abilities = it.getAbilities();
		abilities.regeneration = true;
		abilities.healthTicks = xmlNumber(node);
	} else if (key == "healthgain") {
		Abilities& abilities = it.getAbilities();
		abilities.regeneration = true;
		abilities.healthGain = xmlNumber(node);
	} else if (key == "manaticks") {
		Abilities& abilities = it.getAbilities();
		abilities.regeneration = true;
		abilities.manaTicks = xmlNumber(node);
	} else if (key == "managain") {
		Abilities& abilities = it.getAbilities();
		abilities.regeneration = true;
		abilities.manaGain = xmlNumber(node);
	} else if (key == "absorbmagic") {
		int32_t percent = xmlNumber(node);
		Abilities& abilities = it.getAbilities();
		abilities.absorbPercent[combatTypeToIndex(COMBAT_ENERGYDAMAGE)] += percent;
		abilities.absorbPercent[combatTypeToIndex(COMBAT_FIREDAMAGE)] += percent;
		abilities.absorbPercent[combatTypeToIndex(COMBAT_EARTHDAMAGE)] += percent;
		abilities.absorbPercent[combatTypeToIndex(COMBAT_LIFEDRAIN)] += percent;
	} else if (key == "absorbenergy") {
		it.getAbilities().absorbPercent[combatTypeToIndex(COMBAT_ENERGYDAMAGE)] += xmlNumber(node);
	} else if (key == "absorbfire") {
		it.getAbilities().absorbPercent[combatTypeToIndex(COMBAT_FIREDAMAGE)] += xmlNumber(node);
	} else if (key == "absorbpoison") {
		it.getAbilities().absorbPercent[combatTypeToIndex(COMBAT_EARTHDAMAGE)] += xmlNumber(node);
	} else if (key == "absorblifedrain") {
		it.getAbilities().absorbPercent[combatTypeToIndex(COMBAT_LIFEDRAIN)] += xmlNumber(node);
	} else if (key == "absorbmanadrain") {
		it.getAbilities().absorbPercent[combatTypeToIndex(COMBAT_MANADRAIN)] += xmlNumber(node);
	} else if (key == "absorbphysical") {
		it.getAbilities().absorbPercent[combatTypeToIndex(COMBAT_PHYSICALDAMAGE)] += xmlNumber(node);
	} else if (key == "absorbhealing") {
		it.getAbilities().absorbPercent[combatTypeToIndex(COMBAT_HEALING)] += xmlNumber(node);
	} else if (key == "absorbundefined") {
		it.getAbilities().absorbPercent[combatTypeToIndex(COMBAT_UNDEFINEDDAMAGE)] += xmlNumber(node);
	} else if (key == "duration") {
		it.decayTime = xmlNumber(node);
	} else if (key == "decayto") {
		it.decayTo = xmlNumber(node);
	} else if (key == "charges") {
		it.charges = xmlNumber(node);
	} else if (key == "weapontype") {
		const std::string value = xmlIdentifier(node);
		if (value == "sword") {
			it.weaponType = WEAPON_SWORD;
		} else if (value == "club") {
			it.weaponType = WEAPON_CLUB;
		} else if (value == "axe") {
			it.weaponType = WEAPON_AXE;
		} else if (value == "shield") {
			it.weaponType = WEAPON_SHIELD;
		} else if (value == "distance") {
			it.weaponType = WEAPON_DISTANCE;
		} else if (value == "wand") {
			it.weaponType = WEAPON_WAND;
		} else if (value == "ammunition") {
			it.weaponType = WEAPON_AMMO;
		} else {
			return false;
		}
	} else if (key == "attack") {
		it.attack = xmlNumber(node);
	} else if (key == "defense") {
		it.defense = xmlNumber(node);
	} else if (key == "range") {
		it.shootRange = static_cast<uint8_t>(xmlNumber(node));
	} else if (key == "ammotype") {
		it.ammoType = getAmmoType(xmlIdentifier(node));
		if (it.ammoType == AMMO_NONE) {
			return false;
		}
	} else if (key == "missileeffect") {
		it.shootType = static_cast<ShootType_t>(xmlNumber(node));
	} else if (key == "armor") {
		it.armor = xmlNumber(node);
	} else if (key == "disguisetarget") {
		it.disguiseId = xmlNumber(node);
	} else if (key == "transformequipto") {
		it.transformEquipTo = xmlNumber(node);
	} else if (key == "transformdeequipto") {
		it.transformDeEquipTo = xmlNumber(node);
	} else if (key == "field") {
		return loadFieldFromXml(it, node);
	} else {
		return false;
	}
	return true;
}

bool Items::loadFromXml(const std::string& file)
{
	pugi::xml_document doc;
	pugi::xml_parse_result result = doc.load_file(file.c_str());
	if (!result) {
		printXMLError("Error - Items::loadFromXml", file, result);
		return false;
	}

	for (const pugi::xml_node& itemNode : doc.child("items").children("item")) {
		const uint16_t id = pugi::cast<uint16_t>(itemNode.attribute("id").value());
		if (id == 0 || id >= items.size() || items[id].id != id) {
			std::cerr << "[Error - Items::loadFromXml] Item " << id << " is not in items.otb" << std::endl;
			return false;
		}

		ItemType& it = items[id];
		it.name = itemNode.attribute("name").as_string();
		it.article = itemNode.attribute("article").as_string();

		// Attributes apply in file order (slot types and absorbs add up, later targets win).
		for (const pugi::xml_node& node : itemNode.children("attribute")) {
			const std::string key = asLowerCaseString(node.attribute("key").as_string());
			if (!loadAttributeFromXml(it, key, node)) {
				std::cerr << "[Error - Items::loadFromXml] Item " << id << ": invalid attribute " << key << " = "
				          << node.attribute("value").as_string() << std::endl;
				return false;
			}
		}
	}
	return true;
}

bool Items::loadItems()
{
	if (!loadFromOtb("data/items/items.otb") || !loadFromXml("data/items/items.xml")) {
		return false;
	}

	items.shrink_to_fit();
	for (uint16_t retiredId : RetiredItems::ids) {
		if (retiredId >= items.size() || items[retiredId].id != retiredId ||
			!items[retiredId].pickupable || !items[retiredId].moveable ||
			items[retiredId].group == ITEM_GROUP_GROUND || items[retiredId].alwaysOnTop) {
			std::cerr << "[Error - Items::loadItems] Invalid retired portable item ID: " << retiredId << std::endl;
			return false;
		}
		items[retiredId].group = ITEM_GROUP_DEPRECATED;
	}

	for (ItemType& type : items) {
		if (type.group != ITEM_GROUP_DEPRECATED) {
			nameToItems.insert({ asLowerCaseString(type.name), type.id });
		}
		if (!type.name.empty() && type.stackable) {
			type.showCount = true;
			type.pluralName = pluralizeString(type.name);
		}
	}

	return true;
}

ItemType& Items::getItemType(size_t id)
{
	if (id < items.size()) {
		return items[id];
	}
	return items.front();
}

const ItemType& Items::getItemType(size_t id) const
{
	if (id < items.size()) {
		return items[id];
	}
	return items.front();
}

uint16_t Items::getItemIdByName(const std::string& name)
{
	auto result = nameToItems.find(asLowerCaseString(name));

	if (result == nameToItems.end())
		return 0;

	return result->second;
}
