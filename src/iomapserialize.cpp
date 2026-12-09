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

#include "iomapserialize.h"
#include "game.h"
#include "bed.h"
#include "house.h"
#include "housetile.h"

#include <set>

extern Game g_game;

void IOMapSerialize::loadHouseItems(Map* map)
{
	int64_t start = OTSYS_TIME();

	DBResult_ptr result = Database::getInstance()->storeQuery("SELECT `data` FROM `tile_store`");
	if (!result) {
		return;
	}

	do {
		unsigned long attrSize;
		const char* attr = result->getStream("data", attrSize);

		PropStream propStream;
		propStream.init(attr, attrSize);

		uint16_t x, y;
		uint8_t z;
		if (!propStream.read<uint16_t>(x) || !propStream.read<uint16_t>(y) || !propStream.read<uint8_t>(z)) {
			continue;
		}

		Tile* tile = map->getTile(x, y, z);
		if (!tile) {
			continue;
		}

		uint32_t item_count;
		if (!propStream.read<uint32_t>(item_count)) {
			continue;
		}

		while (item_count--) {
			if (!loadItem(propStream, tile)) {
				// the stream is out of step: what follows would be read as other items
				break;
			}
		}
	} while (result->next());
	std::cout << "> Loaded house items in: " << (OTSYS_TIME() - start) / (1000.) << " s" << std::endl;
}

bool IOMapSerialize::saveHouseItems()
{
	int64_t start = OTSYS_TIME();
	Database* db = Database::getInstance();
	std::ostringstream query;

	//Start the transaction
	DBTransaction transaction;
	if (!transaction.begin()) {
		return false;
	}

	//clear old tile data
	if (!db->executeQuery("DELETE FROM `tile_store`")) {
		return false;
	}

	DBInsert stmt("INSERT INTO `tile_store` (`house_id`, `data`) VALUES ");

	PropWriteStream stream;
	std::set<const Tile*> savedWalls;
	for (const auto& it : g_game.map.houses.getHouses()) {
		//save house items
		House* house = it.second;
		for (HouseTile* tile : house->getTiles()) {
			saveTile(stream, tile);

			size_t attributesSize;
			const char* attributes = stream.getStream(attributesSize);
			if (attributesSize > 0) {
				query << house->getId() << ',' << db->escapeBlob(attributes, attributesSize);
				if (!stmt.addRow(query)) {
					return false;
				}
				stream.clear();
			}
		}

		// Hanging furniture of a kit (wall lamps, blackboards) sits on the wall west or
		// north of a house tile; such a wall is often not a tile of the house.
		for (HouseTile* tile : house->getTiles()) {
			const Position& pos = tile->getPosition();
			for (int side = 0; side < 2; ++side) {
				const Tile* wall = g_game.map.getTile(side == 0 ? pos.x - 1 : pos.x, side == 0 ? pos.y : pos.y - 1, pos.z);
				if (!wall || dynamic_cast<const HouseTile*>(wall) || !savedWalls.insert(wall).second) {
					continue;
				}

				saveTile(stream, wall, true);

				size_t attributesSize;
				const char* attributes = stream.getStream(attributesSize);
				if (attributesSize > 0) {
					query << house->getId() << ',' << db->escapeBlob(attributes, attributesSize);
					if (!stmt.addRow(query)) {
						return false;
					}
					stream.clear();
				}
			}
		}
	}

	if (!stmt.execute()) {
		return false;
	}

	//End the transaction
	bool success = transaction.commit();
	std::cout << "> Saved house items in: " <<
	          (OTSYS_TIME() - start) / (1000.) << " s" << std::endl;
	return success;
}

// Furniture built from a furniture kit (data/custom/furniture/lib.lua) is not part of the
// map: it has to be stored and created again even when it cannot be moved.
static bool isKitFurniture(const Item* item)
{
	return item->getActionId() == FURNITURE_PIECE_ACTIONID || House::furnitureKitOf(item) != 0;
}

// A bed registers its sleeper while its attributes are read (BedItem::readAttr). An item
// that is thrown away again (a failed read, the content of a retired container) must not
// stay in the sleepers map: the sleeper's next login would wake up a deleted bed.
static void forgetSleepers(Item* item)
{
	if (BedItem* bed = item->getBed()) {
		const uint32_t sleeperGuid = bed->getSleeper();
		if (sleeperGuid != 0 && g_game.getBedBySleeper(sleeperGuid) == bed) {
			g_game.removeBedSleeper(sleeperGuid);
		}
	}
	if (Container* container = item->getContainer()) {
		for (Item* child : container->getItemList()) {
			forgetSleepers(child);
		}
	}
}

bool IOMapSerialize::loadContainer(PropStream& propStream, Container* container)
{
	while (container->serializationCount > 0) {
		if (!loadItem(propStream, container)) {
			std::cout << "[Warning - IOMapSerialize::loadContainer] Unserialization error for container item: " << container->getID() << std::endl;
			return false;
		}
		container->serializationCount--;
	}

	uint8_t endAttr;
	if (!propStream.read<uint8_t>(endAttr) || endAttr != 0) {
		std::cout << "[Warning - IOMapSerialize::loadContainer] Unserialization error for container item: " << container->getID() << std::endl;
		return false;
	}
	return true;
}

bool IOMapSerialize::loadItem(PropStream& propStream, Cylinder* parent)
{
	uint16_t id;
	if (!propStream.read<uint16_t>(id)) {
		return false;
	}

	Tile* tile = nullptr;
	if (parent->getParent() == nullptr) {
		tile = parent->getTile();
	}

	const ItemType& iType = Item::items[id];
	if (iType.moveable || !tile) {
		//create a new item
		Item* item = Item::CreateItem(id);
		if (item) {
			if (item->unserializeAttr(propStream)) {
				Container* container = item->getContainer();
				if (container && !loadContainer(propStream, container)) {
					forgetSleepers(item);
					delete item;
					return false;
				}

				parent->internalAddThing(item);
				item->startDecaying();
			} else {
				std::cout << "WARNING: Unserialization error in IOMapSerialize::loadItem()" << id << std::endl;
				forgetSleepers(item);
				delete item;
				return false;
			}
		} else {
			// The id cannot be created any more (a retired item): its attributes and the
			// content of a container still have to be read, or everything stored after
			// it on this tile (or in this container) is read from the wrong byte.
			Container skipped(id);
			uint8_t attrType;
			while (propStream.read<uint8_t>(attrType) && attrType != 0) {
				if (attrType == ATTR_CONTAINER_ITEMS) {
					if (!propStream.read<uint32_t>(skipped.serializationCount)) {
						return false;
					}
					const bool loaded = loadContainer(propStream, &skipped);
					forgetSleepers(&skipped); // its content is deleted with it
					return loaded;
				}
				if (skipped.readAttr(static_cast<AttrTypes_t>(attrType), propStream) == ATTR_READ_ERROR) {
					return false;
				}
			}
		}
	} else {
		// Furniture built from a kit is stationary too, but the map does not have it:
		// look at its attributes first and create it again.
		{
			PropStream peekStream = propStream;
			std::unique_ptr<Item> peek(Item::CreateItem(id));
			bool furniture = false;
			if (peek) {
				furniture = peek->unserializeAttr(peekStream) && isKitFurniture(peek.get());
				if (BedItem* peekBed = peek->getBed()) {
					if (peekBed->getSleeper() != 0) {
						g_game.removeBedSleeper(peekBed->getSleeper());
					}
				}
			}
			peek.reset();

			if (furniture) {
				Item* item = Item::CreateItem(id);
				if (!item) {
					return false;
				}
				if (!item->unserializeAttr(propStream)) {
					std::cout << "WARNING: Unserialization error in IOMapSerialize::loadItem()" << id << std::endl;
					forgetSleepers(item);
					delete item;
					return false;
				}
				Container* container = item->getContainer();
				if (container && !loadContainer(propStream, container)) {
					forgetSleepers(item);
					delete item;
					return false;
				}
				parent->internalAddThing(item);
				item->startDecaying();
				return true;
			}
		}

		// Stationary items like doors/beds/blackboards/bookcases
		Item* item = nullptr;
		if (const TileItemVector* items = tile->getItemList()) {
			for (Item* findItem : *items) {
				if (findItem->getID() == id) {
					item = findItem;
					break;
				} else if (iType.isDoor() && findItem->getDoor()) {
					item = findItem;
					break;
				} else if (iType.isBed() && findItem->getBed()) {
					item = findItem;
					break;
				}
			}
		}

		if (item) {
			if (item->unserializeAttr(propStream)) {
				Container* container = item->getContainer();
				if (container && !loadContainer(propStream, container)) {
					return false;
				}

				g_game.transformItem(item, id);
			} else {
				std::cout << "WARNING: Unserialization error in IOMapSerialize::loadItem()" << id << std::endl;
			}
		} else {
			//The map changed since the last save, just read the attributes
			std::unique_ptr<Item> dummy(Item::CreateItem(id));
			if (dummy) {
				dummy->unserializeAttr(propStream);
				Container* container = dummy->getContainer();
				if (container) {
					const bool loaded = loadContainer(propStream, container);
					forgetSleepers(dummy.get());
					if (!loaded) {
						return false;
					}
				} else if (BedItem* bedItem = dynamic_cast<BedItem*>(dummy.get())) {
					uint32_t sleeperGUID = bedItem->getSleeper();
					if (sleeperGUID != 0) {
						g_game.removeBedSleeper(sleeperGUID);
					}
				}
			}
		}
	}
	return true;
}

void IOMapSerialize::saveItem(PropWriteStream& stream, const Item* item)
{
	const Container* container = item->getContainer();

	// Write ID & props
	stream.write<uint16_t>(item->getID());
	item->serializeAttr(stream);

	if (container) {
		// Hack our way into the attributes
		stream.write<uint8_t>(ATTR_CONTAINER_ITEMS);
		stream.write<uint32_t>(container->size());
		for (auto it = container->getReversedItems(), end = container->getReversedEnd(); it != end; ++it) {
			saveItem(stream, *it);
		}
	}

	stream.write<uint8_t>(0x00); // attr end
}

void IOMapSerialize::saveTile(PropWriteStream& stream, const Tile* tile, bool furnitureOnly /*= false*/)
{
	const TileItemVector* tileItems = tile->getItemList();
	if (!tileItems) {
		return;
	}

	std::forward_list<Item*> items;
	uint16_t count = 0;
	for (Item* item : *tileItems) {
		const ItemType& it = Item::items[item->getID()];

		// Note that these are NEGATED, ie. these are the items that will be saved.
		if (furnitureOnly) {
			// a wall next to a house: the hanging furniture of a kit, and what the players
			// hung there themselves (pictures, tapestries). isCleanable() leaves out what
			// the map put on the wall: the map creates that again at every start.
			// A blackboard of the map on such a wall keeps what was written on it, like
			// the blackboards on house tiles (loadItem finds it again by its id).
			if (House::furnitureKitOf(item) == 0 && !(it.isHangable && item->isCleanable())
					&& !(it.canWriteText && !it.moveable && !item->getText().empty())) {
				continue;
			}
		} else if (!(it.moveable || item->getDoor() || (item->getContainer() && !item->getContainer()->empty()) || it.canWriteText || item->getBed() || isKitFurniture(item))) {
			continue;
		}

		items.push_front(item);
		++count;
	}

	if (!items.empty()) {
		const Position& tilePosition = tile->getPosition();
		stream.write<uint16_t>(tilePosition.x);
		stream.write<uint16_t>(tilePosition.y);
		stream.write<uint8_t>(tilePosition.z);

		stream.write<uint32_t>(count);
		for (const Item* item : items) {
			saveItem(stream, item);
		}
	}
}

bool IOMapSerialize::loadHouseInfo()
{
	Database* db = Database::getInstance();

	DBResult_ptr result = db->storeQuery("SELECT `id`, `owner`, `paid`, `warnings` FROM `houses`");
	if (!result) {
		return false;
	}

	do {
		House* house = g_game.map.houses.getHouse(result->getNumber<uint32_t>("id"));
		if (house) {
			house->setOwner(result->getNumber<uint32_t>("owner"), false);
			house->setPaidUntil(result->getNumber<time_t>("paid"));
			house->setPayRentWarnings(result->getNumber<uint32_t>("warnings"));
		}
	} while (result->next());

	// The lists hold the bytes the client sent (Latin-1): see houseListLiteral().
	result = db->storeQuery("SELECT `house_id`, `listid`, CAST(CONVERT(`list` USING latin1) AS BINARY) AS `list` FROM `house_lists`");
	if (result) {
		do {
			House* house = g_game.map.houses.getHouse(result->getNumber<uint32_t>("house_id"));
			if (house) {
				house->setAccessList(result->getNumber<uint32_t>("listid"), result->getString("list"));
			}
		} while (result->next());
	}
	return true;
}

// A guest, subowner or door list is text typed by a player, in the Latin-1 of the
// client. As a plain string an accented letter (a with a tilde, byte 0xE3) is not valid UTF-8 for the
// column: the INSERT failed, and with it every house save of the whole server.
static std::string houseListLiteral(const std::string& text)
{
	static const char digits[] = "0123456789ABCDEF";
	std::string literal;
	literal.reserve(text.size() * 2 + 32);
	literal += "CONVERT(UNHEX('";
	for (const char c : text) {
		const uint8_t byte = static_cast<uint8_t>(c);
		literal.push_back(digits[byte >> 4]);
		literal.push_back(digits[byte & 0x0F]);
	}
	literal += "') USING latin1)";
	return literal;
}

bool IOMapSerialize::saveHouseInfo()
{
	Database* db = Database::getInstance();

	DBTransaction transaction;
	if (!transaction.begin()) {
		return false;
	}

	if (!db->executeQuery("DELETE FROM `house_lists`")) {
		return false;
	}

	// One INSERT ... ON DUPLICATE KEY UPDATE per batch of houses instead of a
	// SELECT plus an UPDATE/INSERT per house: the periodic autosave calls this
	// on the dispatcher, and ~1,700 single queries froze the game for ~0.3 s.
	// Columns not listed (bids) keep their value on update, as before.
	static const std::string houseInsert = "INSERT INTO `houses` (`id`, `owner`, `paid`, `warnings`, `name`, `town_id`, `rent`, `size`, `beds`) VALUES ";
	static const std::string houseUpdate = " ON DUPLICATE KEY UPDATE `owner` = VALUES(`owner`), `paid` = VALUES(`paid`), `warnings` = VALUES(`warnings`), `name` = VALUES(`name`), `town_id` = VALUES(`town_id`), `rent` = VALUES(`rent`), `size` = VALUES(`size`), `beds` = VALUES(`beds`)";
	constexpr size_t HOUSES_PER_QUERY = 200;

	std::ostringstream query;
	std::string rows;
	size_t rowCount = 0;
	const auto flushHouses = [&]() {
		if (rowCount == 0) {
			return true;
		}
		const bool ok = db->executeQuery(houseInsert + rows + houseUpdate);
		rows.clear();
		rowCount = 0;
		return ok;
	};

	for (const auto& it : g_game.map.houses.getHouses()) {
		House* house = it.second;
		std::string escapedHouseName;
		if (!db->escapeString(house->getName(), escapedHouseName)) return false;
		query.str(std::string());
		query << '(' << house->getId() << ',' << house->getOwner() << ',' << house->getPaidUntil() << ',' << house->getPayRentWarnings() << ',' << escapedHouseName << ',' << house->getTownId() << ',' << house->getRent() << ',' << house->getTiles().size() << ',' << house->getBedCount() << ')';
		if (rowCount > 0) {
			rows.push_back(',');
		}
		rows += query.str();
		if (++rowCount >= HOUSES_PER_QUERY && !flushHouses()) {
			return false;
		}
	}
	if (!flushHouses()) {
		return false;
	}
	query.str(std::string());

	DBInsert stmt("INSERT INTO `house_lists` (`house_id` , `listid` , `list`) VALUES ");

	for (const auto& it : g_game.map.houses.getHouses()) {
		House* house = it.second;

		std::string listText;
		if (house->getAccessList(GUEST_LIST, listText) && !listText.empty()) {
			query << house->getId() << ',' << GUEST_LIST << ',' << houseListLiteral(listText);
			if (!stmt.addRow(query)) {
				return false;
			}

			listText.clear();
		}

		if (house->getAccessList(SUBOWNER_LIST, listText) && !listText.empty()) {
			query << house->getId() << ',' << SUBOWNER_LIST << ',' << houseListLiteral(listText);
			if (!stmt.addRow(query)) {
				return false;
			}

			listText.clear();
		}

		for (Door* door : house->getDoors()) {
			if (door->getAccessList(listText) && !listText.empty()) {
				query << house->getId() << ',' << door->getDoorId() << ',' << houseListLiteral(listText);
				if (!stmt.addRow(query)) {
					return false;
				}

				listText.clear();
			}
		}
	}

	if (!stmt.execute()) {
		return false;
	}

	return transaction.commit();
}
