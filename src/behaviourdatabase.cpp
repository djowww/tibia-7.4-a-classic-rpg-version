/**
* Tibia GIMUD Server - a free and open-source MMORPG server emulator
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

#include "behaviourdatabase.h"
#include "npc.h"
#include "player.h"
#include "game.h"
#include "spells.h"
#include "monster.h"
#include "scheduler.h"
#include "npcmarket.h"

extern Game g_game;
extern Monsters g_monsters;
extern Spells* g_spells;

BehaviourDatabase::BehaviourDatabase(Npc * _npc) : npc(_npc) {
	topic = 0;
	data = -1;
	type = 0;
	price = 0;
	amount = 0;
	delay = 1000;
}

BehaviourDatabase::~BehaviourDatabase() {
	reset();
	for (NpcBehaviour* behaviour : behaviourEntries) {
		delete behaviour;
	}
}

bool BehaviourDatabase::loadDatabase(ScriptReader& script)
{
	script.readSymbol('{');
	script.nextToken();
	while (true) {
		if (script.Token == ENDOFFILE) {
			break;
		}

		if (script.Token == SPECIAL && script.getSpecial() == '}') {
			break;
		}

		if (!loadBehaviour(script)) {
			return false;
		}
	}

	return true;
}

bool BehaviourDatabase::loadBehaviour(ScriptReader& script)
{
	NpcBehaviour* behaviour = new NpcBehaviour();

	if (!loadConditions(script, behaviour)) {
		return false;
	}

	if (script.Token != SPECIAL || script.getSpecial() != 'I') {
		script.error("'->' expected");
		delete behaviour;
		return false;
	}

	script.nextToken();
	if (!loadActions(script, behaviour)) {
		delete behaviour;
		return false;
	}

	// set this behaviour priority to condition size
	behaviour->priority += behaviour->conditions.size();

	if (priorityBehaviour) {
		priorityBehaviour->priority += behaviour->priority + 1;
		priorityBehaviour = nullptr;
	}

	// order it correctly
	auto it = std::lower_bound(behaviourEntries.begin(), behaviourEntries.end(), behaviour, compareBehaviour);
	behaviourEntries.insert(it, behaviour);

	// set previous behaviour (*) functionality
	previousBehaviour = behaviour;
	return true;
}

bool BehaviourDatabase::loadConditions(ScriptReader& script, NpcBehaviour* behaviour)
{
	while (true) {
		std::unique_ptr<NpcBehaviourCondition> condition(new NpcBehaviourCondition);

		bool searchTerm = false;
		if (script.Token == IDENTIFIER) {
			std::string identifier = script.getIdentifier();
			if (identifier == "address") {
				condition->situation = SITUATION_ADDRESS;
				behaviour->situation = SITUATION_ADDRESS;
				searchTerm = true;
			} else if (identifier == "busy") {
				condition->situation = SITUATION_BUSY;
				behaviour->situation = SITUATION_BUSY;
				searchTerm = true;
			} else if (identifier == "vanish") {
				condition->situation = SITUATION_VANISH;
				behaviour->situation = SITUATION_VANISH;
				searchTerm = true;
			} else if (identifier == "sorcerer") {
				condition->type = BEHAVIOUR_TYPE_SORCERER;
				searchTerm = true;
			} else if (identifier == "knight") {
				condition->type = BEHAVIOUR_TYPE_KNIGHT;
				searchTerm = true;
			} else if (identifier == "paladin") {
				condition->type = BEHAVIOUR_TYPE_PALADIN;
				searchTerm = true;
			} else if (identifier == "druid") {
				condition->type = BEHAVIOUR_TYPE_DRUID;
				searchTerm = true;
			} else if (identifier == "premium") {
				condition->type = BEHAVIOUR_TYPE_ISPREMIUM;
				searchTerm = true;
			} else if (identifier == "pvpenforced") {
				condition->type = BEHAVIOUR_TYPE_PVPENFORCED;
				searchTerm = true;
			} else if (identifier == "female") {
				condition->type = BEHAVIOUR_TYPE_FEMALE;
				searchTerm = true;
			} else if (identifier == "male") {
				condition->type = BEHAVIOUR_TYPE_MALE;
				searchTerm = true;
			} else if (identifier == "pzblock") {
				condition->type = BEHAVIOUR_TYPE_PZLOCKED;
				searchTerm = true;
			} else if (identifier == "promoted") {
				condition->type = BEHAVIOUR_TYPE_PROMOTED;
				searchTerm = true;
			} else if (identifier == "fulldigit") {
				condition->type = BEHAVIOUR_TYPE_FULL_DIGIT;
				searchTerm = true;
			}
		} else if (script.Token == STRING) {
			const std::string keyString = asLowerCaseString(script.getString());
			condition->setCondition(BEHAVIOUR_TYPE_STRING, 0, keyString);
			behaviour->priority += keyString.length();

			searchTerm = true;
		} else if (script.Token == SPECIAL) {
			if (script.getSpecial() == '!') {
				condition->setCondition(BEHAVIOUR_TYPE_NOP, 0, "");
				searchTerm = true;

				// set this one for behaviour
				priorityBehaviour = behaviour;
			} else if (script.getSpecial() == '%') {
				condition->setCondition(BEHAVIOUR_TYPE_MESSAGE_COUNT, script.readNumber(), "");
				searchTerm = true;
			} else if (script.getSpecial() == ',') {
				script.nextToken();
				continue;
			} else {
				break;
			}
		}

		// relational operation search
		if (!searchTerm) {
			condition->type = BEHAVIOUR_TYPE_OPERATION;
			NpcBehaviourNode* headNode = readValue(script);
			NpcBehaviourNode* nextNode = readFactor(script, headNode);

			// relational operators
			if (script.Token != SPECIAL) {
				script.error("relational operator expected");
				delete nextNode;
				return false;
			}

			NpcBehaviourOperator_t operatorType;
			switch (script.getSpecial()) {
			case '<':
				operatorType = BEHAVIOUR_OPERATOR_LESSER_THAN;
				break;
			case '=':
				operatorType = BEHAVIOUR_OPERATOR_EQUALS;
				break;
			case '>':
				operatorType = BEHAVIOUR_OPERATOR_GREATER_THAN;
				break;
			case 'G':
				operatorType = BEHAVIOUR_OPERATOR_GREATER_OR_EQUALS;
				break;
			case 'N':
				operatorType = BEHAVIOUR_OPERATOR_NOT_EQUALS;
				break;
			case 'L':
				operatorType = BEHAVIOUR_OPERATOR_LESSER_OR_EQUALS;
				break;
			default:
				script.error("relational operator expected");
				delete nextNode;
				return false;
			}

			script.nextToken();
			headNode = new NpcBehaviourNode();
			headNode->type = BEHAVIOUR_TYPE_OPERATION;
			headNode->number = operatorType;
			headNode->left = nextNode;
			nextNode = readValue(script);
			nextNode = readFactor(script, nextNode);
			headNode->right = nextNode;

			condition->expression = headNode;
		} else {
			script.nextToken();
		}

		behaviour->conditions.push_back(condition.release());
	}

	return true;
}

bool BehaviourDatabase::loadActions(ScriptReader& script, NpcBehaviour* behaviour)
{
	while (true) {
		std::unique_ptr<NpcBehaviourAction> action(new NpcBehaviourAction);
		NpcBehaviourParameterSearch_t searchType = BEHAVIOUR_PARAMETER_NONE;

		if (script.Token == STRING) {
			action->type = BEHAVIOUR_TYPE_STRING;
			action->string = script.getString();
		} else if (script.Token == IDENTIFIER) {
			std::string identifier = script.getIdentifier();
			if (identifier == "idle") {
				action->type = BEHAVIOUR_TYPE_IDLE;
			} else if (identifier == "nop") {
				action->type = BEHAVIOUR_TYPE_NOP;
			} else if (identifier == "queue") {
				action->type = BEHAVIOUR_TYPE_QUEUE;
			} else if (identifier == "fulldigit") {
				action->type = BEHAVIOUR_TYPE_FULL_DIGIT;
			} else if (identifier == "createmoney") {
				action->type = BEHAVIOUR_TYPE_CREATEMONEY;
			} else if (identifier == "deletemoney") {
				action->type = BEHAVIOUR_TYPE_DELETEMONEY;
			} else if (identifier == "promote") {
				action->type = BEHAVIOUR_TYPE_PROMOTE;
			} else if (identifier == "topic") {
				action->type = BEHAVIOUR_TYPE_TOPIC;
				searchType = BEHAVIOUR_PARAMETER_ASSIGN;
			} else if (identifier == "price") {
				action->type = BEHAVIOUR_TYPE_PRICE;
				searchType = BEHAVIOUR_PARAMETER_ASSIGN;
			} else if (identifier == "amount") {
				action->type = BEHAVIOUR_TYPE_AMOUNT;
				searchType = BEHAVIOUR_PARAMETER_ASSIGN;
			} else if (identifier == "data") {
				action->type = BEHAVIOUR_TYPE_DATA;
				searchType = BEHAVIOUR_PARAMETER_ASSIGN;
			} else if (identifier == "type") {
				action->type = BEHAVIOUR_TYPE_ITEM;
				searchType = BEHAVIOUR_PARAMETER_ASSIGN;
			} else if (identifier == "string") {
				action->type = BEHAVIOUR_TYPE_TEXT;
				searchType = BEHAVIOUR_PARAMETER_ASSIGN;
			} else if (identifier == "hp") {
				action->type = BEHAVIOUR_TYPE_HEALTH;
				searchType = BEHAVIOUR_PARAMETER_ASSIGN;
			} else if (identifier == "withdraw") {
				action->type = BEHAVIOUR_TYPE_WITHDRAW;
				searchType = BEHAVIOUR_PARAMETER_ONE;
			} else if (identifier == "deposit") {
				action->type = BEHAVIOUR_TYPE_DEPOSIT;
				searchType = BEHAVIOUR_PARAMETER_ONE;
			} else if (identifier == "bless") {
				action->type = BEHAVIOUR_TYPE_BLESS;
				searchType = BEHAVIOUR_PARAMETER_ONE;
			} else if (identifier == "effectme") {
				action->type = BEHAVIOUR_TYPE_EFFECTME;
				searchType = BEHAVIOUR_PARAMETER_ONE;
			} else if (identifier == "effectopp") {
				action->type = BEHAVIOUR_TYPE_EFFECTOPP;
				searchType = BEHAVIOUR_PARAMETER_ONE;
			} else if (identifier == "create") {
				action->type = BEHAVIOUR_TYPE_CREATE;
				searchType = BEHAVIOUR_PARAMETER_ONE;
			} else if (identifier == "delete") {
				action->type = BEHAVIOUR_TYPE_DELETE;
				searchType = BEHAVIOUR_PARAMETER_ONE;
			} else if (identifier == "teachspell") {
				action->type = BEHAVIOUR_TYPE_TEACHSPELL;
				searchType = BEHAVIOUR_PARAMETER_ONE;
			} else if (identifier == "town") {
				action->type = BEHAVIOUR_TYPE_TOWN;
				searchType = BEHAVIOUR_PARAMETER_ONE;
			} else if (identifier == "addoutfit") {
				action->type = BEHAVIOUR_TYPE_ADDOUTFIT;
				searchType = BEHAVIOUR_PARAMETER_ONE;
			} else if (identifier == "profession") {
				action->type = BEHAVIOUR_TYPE_PROFESSION;
				searchType = BEHAVIOUR_PARAMETER_ONE;
			} else if (identifier == "experience") {
				action->type = BEHAVIOUR_TYPE_EXPERIENCE;
				searchType = BEHAVIOUR_PARAMETER_ONE;
			} else if (identifier == "summon") {
				action->type = BEHAVIOUR_TYPE_SUMMON;
				searchType = BEHAVIOUR_PARAMETER_ONE;
			} else if (identifier == "burning") {
				action->type = BEHAVIOUR_TYPE_BURNING;
				searchType = BEHAVIOUR_PARAMETER_TWO;
			} else if (identifier == "setquestvalue") {
				action->type = BEHAVIOUR_TYPE_QUESTVALUE;
				searchType = BEHAVIOUR_PARAMETER_TWO;
			} else if (identifier == "poison") {
				action->type = BEHAVIOUR_TYPE_POISON;
				searchType = BEHAVIOUR_PARAMETER_TWO;
			} else if (identifier == "addaddon") {
				action->type = BEHAVIOUR_TYPE_ADDADDON;
				searchType = BEHAVIOUR_PARAMETER_TWO;
			} else if (identifier == "teleport") {
				action->type = BEHAVIOUR_TYPE_TELEPORT;
				searchType = BEHAVIOUR_PARAMETER_THREE;
			} else if (identifier == "createcontainer") {
				action->type = BEHAVIOUR_TYPE_CREATECONTAINER;
				searchType = BEHAVIOUR_PARAMETER_THREE;
			} else {
				script.error("illegal action term");
				return false;
			}
		} else if (script.Token == SPECIAL) {
			if (script.getSpecial() == '*') {
				if (previousBehaviour == nullptr) {
					script.error("no previous pattern");
					return false;
				}

				for (NpcBehaviourAction* actionCopy : previousBehaviour->actions) {
					behaviour->actions.push_back(actionCopy->clone());
				}
				script.nextToken();
				return true;
			}
		}

		if (searchType == BEHAVIOUR_PARAMETER_ASSIGN) {
			script.readSymbol('=');
			script.nextToken();
			NpcBehaviourNode* headNode = readValue(script);
			NpcBehaviourNode* nextNode = readFactor(script, headNode);
			action->expression = nextNode;
		} else if (searchType == BEHAVIOUR_PARAMETER_ONE) {
			script.readSymbol('(');
			script.nextToken();
			NpcBehaviourNode* headNode = readValue(script);
			NpcBehaviourNode* nextNode = readFactor(script, headNode);
			action->expression = nextNode;
			if (script.Token != SPECIAL || script.getSpecial() != ')') {
				script.error("')' expected");
				return false;
			}
			script.nextToken();
		} else if (searchType == BEHAVIOUR_PARAMETER_TWO) {
			script.readSymbol('(');
			script.nextToken();
			NpcBehaviourNode* headNode = readValue(script);
			NpcBehaviourNode* nextNode = readFactor(script, headNode);
			action->expression = nextNode;
			if (script.Token != SPECIAL || script.getSpecial() != ',') {
				script.error("',' expected");
				return false;
			}
			script.nextToken();
			headNode = readValue(script);
			nextNode = readFactor(script, headNode);
			action->expression2 = nextNode;
			if (script.Token != SPECIAL || script.getSpecial() != ')') {
				script.error("')' expected");
				return false;
			}
			script.nextToken();
		} else if (searchType == BEHAVIOUR_PARAMETER_THREE) {
			script.readSymbol('(');
			script.nextToken();
			NpcBehaviourNode* headNode = readValue(script);
			NpcBehaviourNode* nextNode = readFactor(script, headNode);
			action->expression = nextNode;
			if (script.Token != SPECIAL || script.getSpecial() != ',') {
				script.error("',' expected");
				return false;
			}
			script.nextToken();
			headNode = readValue(script);
			nextNode = readFactor(script, headNode);
			action->expression2 = nextNode;
			if (script.Token != SPECIAL || script.getSpecial() != ',') {
				script.error("',' expected");
				return false;
			}
			script.nextToken();
			headNode = readValue(script);
			nextNode = readFactor(script, headNode);
			action->expression3 = nextNode;
			if (script.Token != SPECIAL || script.getSpecial() != ')') {
				script.error("')' expected");
				return false;
			}
			script.nextToken();
		} else {
			script.nextToken();
		}

		behaviour->actions.push_back(action.release());

		if (script.Token == SPECIAL) {
			if (script.getSpecial() == ',') {
				script.nextToken();
				continue;
			}
		}

		break;
	}

	return true;
}

NpcBehaviourNode* BehaviourDatabase::readValue(ScriptReader& script)
{
	if (script.Token == NUMBER) {
		NpcBehaviourNode* node = new NpcBehaviourNode();
		node->type = BEHAVIOUR_TYPE_NUMBER;
		node->number = script.getNumber();
		script.nextToken();
		return node;
	}

	if (script.Token == STRING) {
		NpcBehaviourNode* node = new NpcBehaviourNode();
		node->type = BEHAVIOUR_TYPE_STRING;
		node->string = script.getString();
		script.nextToken();
		return node;
	}

	if (script.Token == SPECIAL) {
		if (script.getSpecial() != '%') {
			script.error("illegal character");
			return nullptr;
		}

		NpcBehaviourNode* node = new NpcBehaviourNode();
		node->type = BEHAVIOUR_TYPE_MESSAGE_COUNT;
		node->number = script.readNumber();
		script.nextToken();
		return node;
	}

	NpcBehaviourNode* node = nullptr;
	NpcBehaviourParameterSearch_t searchType = BEHAVIOUR_PARAMETER_NONE;

	std::string identifier = script.getIdentifier();
	if (identifier == "topic") {
		node = new NpcBehaviourNode();
		node->type = BEHAVIOUR_TYPE_TOPIC;
	} else if (identifier == "price") {
		node = new NpcBehaviourNode();
		node->type = BEHAVIOUR_TYPE_PRICE;
	} else if (identifier == "type") {
		node = new NpcBehaviourNode();
		node->type = BEHAVIOUR_TYPE_ITEM;
	} else if (identifier == "string") {
		node = new NpcBehaviourNode();
		node->type = BEHAVIOUR_TYPE_TEXT;
	} else if (identifier == "data") {
		node = new NpcBehaviourNode();
		node->type = BEHAVIOUR_TYPE_DATA;
	} else if (identifier == "amount") {
		node = new NpcBehaviourNode();
		node->type = BEHAVIOUR_TYPE_AMOUNT;
	} else if (identifier == "countmoney") {
		node = new NpcBehaviourNode();
		node->type = BEHAVIOUR_TYPE_COUNTMONEY;
	} else if (identifier == "hp") {
		node = new NpcBehaviourNode();
		node->type = BEHAVIOUR_TYPE_HEALTH;
	} else if (identifier == "burning") {
		node = new NpcBehaviourNode();
		node->type = BEHAVIOUR_TYPE_BURNING;
	} else if (identifier == "level") {
		node = new NpcBehaviourNode();
		node->type = BEHAVIOUR_TYPE_LEVEL;
	} else if (identifier == "magiclevel") {
		node = new NpcBehaviourNode();
		node->type = BEHAVIOUR_TYPE_MAGICLEVEL;
	} else if (identifier == "poison") {
		node = new NpcBehaviourNode();
		node->type = BEHAVIOUR_TYPE_POISON;
	} else if (identifier == "balance") {
		node = new NpcBehaviourNode();
		node->type = BEHAVIOUR_TYPE_BALANCE;
	} else if (identifier == "spellknown") {
		node = new NpcBehaviourNode();
		node->type = BEHAVIOUR_TYPE_SPELLKNOWN;
		searchType = BEHAVIOUR_PARAMETER_ONE;
	} else if (identifier == "spelllevel") {
		node = new NpcBehaviourNode();
		node->type = BEHAVIOUR_TYPE_SPELLLEVEL;
		searchType = BEHAVIOUR_PARAMETER_ONE;
	} else if (identifier == "questvalue") {
		node = new NpcBehaviourNode();
		node->type = BEHAVIOUR_TYPE_QUESTVALUE;
		searchType = BEHAVIOUR_PARAMETER_ONE;
	} else if (identifier == "count") {
		node = new NpcBehaviourNode();
		node->type = BEHAVIOUR_TYPE_COUNT;
		searchType = BEHAVIOUR_PARAMETER_ONE;
	} else if (identifier == "random") {
		node = new NpcBehaviourNode();
		node->type = BEHAVIOUR_TYPE_RANDOM;
		searchType = BEHAVIOUR_PARAMETER_TWO;
	}

	if (searchType == BEHAVIOUR_PARAMETER_ONE) {
		script.readSymbol('(');
		script.nextToken();
		NpcBehaviourNode* nextNode = readValue(script);
		nextNode = readFactor(script, nextNode);
		node->left = nextNode;
		if (script.Token != SPECIAL || script.getSpecial() != ')') {
			script.error("')' expected");
		}
	} else if (searchType == BEHAVIOUR_PARAMETER_TWO) {
		script.readSymbol('(');
		script.nextToken();
		NpcBehaviourNode* nextNode = readValue(script);
		nextNode = readFactor(script, nextNode);
		node->left = nextNode;
		if (script.Token != SPECIAL || script.getSpecial() != ',') {
			script.error("',' expected");
		}
		script.nextToken();
		nextNode = readValue(script);
		nextNode = readFactor(script, nextNode);
		node->right = nextNode;
		if (script.Token != SPECIAL || script.getSpecial() != ')') {
			script.error("')' expected");
		}
	}

	if (!node) {
		script.error("unknown value");
	}

	script.nextToken();
	return node;
}

NpcBehaviourNode* BehaviourDatabase::readFactor(ScriptReader& script, NpcBehaviourNode* nextNode)
{
	// * operator
	while (true) {
		if (script.Token != SPECIAL) {
			break;
		}

		if (script.getSpecial() != '*') {
			break;
		}

		NpcBehaviourNode* headNode = new NpcBehaviourNode();
		headNode->type = BEHAVIOUR_TYPE_OPERATION;
		headNode->number = BEHAVIOUR_OPERATOR_MULTIPLY;
		headNode->left = nextNode;

		script.nextToken();
		nextNode = readValue(script);

		headNode->right = nextNode;
		nextNode = headNode;
	}

	// + - operators
	while (true) {
		if (script.Token != SPECIAL) {
			break;
		}

		if (script.getSpecial() != '+' && script.getSpecial() != '-') {
			break;
		}

		NpcBehaviourNode* headNode = new NpcBehaviourNode();
		headNode->type = BEHAVIOUR_TYPE_OPERATION;
		headNode->number = BEHAVIOUR_OPERATOR_SUM;
		if (script.getSpecial() == '-') {
			headNode->number = BEHAVIOUR_OPERATOR_RES;
		}

		headNode->left = nextNode;
		script.nextToken();
		nextNode = readValue(script);

		headNode->right = nextNode;
		nextNode = headNode;
	}

	return nextNode;
}

BehaviourDatabase::DialogueState BehaviourDatabase::saveDialogue() const
{
	DialogueState state;
	state.topic = topic;
	state.data = data;
	state.type = type;
	state.price = price;
	state.amount = amount;
	state.delay = delay;
	state.string = string;
	state.fullDigit = full_digit;
	return state;
}

void BehaviourDatabase::loadDialogue(const DialogueState& state)
{
	topic = state.topic;
	data = state.data;
	type = state.type;
	price = state.price;
	amount = state.amount;
	delay = state.delay;
	string = state.string;
	full_digit = state.fullDigit;
}

void BehaviourDatabase::react(BehaviourSituation_t situation, Player* player, const std::string& message)
{
	if (situation != SITUATION_BUSY || player->getID() == npc->focusCreature) {
		reactBehaviours(situation, player, message);
		return;
	}

	// A bystander talking to a busy NPC gets its own Topic/Price/Amount, so lines such as
	// BUSY,"instant",... cannot overwrite the offer the focused customer is answering.
	const DialogueState focusState = saveDialogue();
	auto it = busyDialogues.find(player->getID());
	loadDialogue(it != busyDialogues.end() ? it->second : DialogueState());
	bystander = true;
	reactBehaviours(situation, player, message);
	bystander = false;
	if (npc->focusCreature != player->getID()) {
		if (busyDialogues.size() >= 64) {
			busyDialogues.clear();
		}
		busyDialogues[player->getID()] = saveDialogue();
		loadDialogue(focusState);
	}
}

void BehaviourDatabase::reactBehaviours(BehaviourSituation_t situation, Player* player, const std::string& message)
{
	for (NpcBehaviour* behaviour : behaviourEntries) {
		bool fulfilled = true;

		if (situation == SITUATION_ADDRESS && behaviour->situation != SITUATION_ADDRESS) {
			continue;
		}

		if (situation == SITUATION_BUSY && behaviour->situation != SITUATION_BUSY) {
			continue;
		}

		if (situation == SITUATION_VANISH && behaviour->situation != SITUATION_VANISH) {
			continue;
		}

		if (situation == SITUATION_NONE && behaviour->situation != SITUATION_NONE) {
			continue;
		}

		bool createsMoney = false;
		bool deletesItems = false;
		for (const NpcBehaviourAction* action : behaviour->actions) {
			createsMoney = createsMoney || action->type == BEHAVIOUR_TYPE_CREATEMONEY;
			deletesItems = deletesItems || action->type == BEHAVIOUR_TYPE_DELETE;
		}
		protectRaritySale = createsMoney && deletesItems;
		excludedRarityFromCount = false;
		raritySaleFailed = false;
		chargedForItems = false;
		refundedGold = 0;
		createsInRule = 0;
		for (const NpcBehaviourAction* action : behaviour->actions) {
			createsInRule += action->type == BEHAVIOUR_TYPE_CREATE ? 1 : 0;
		}
		pendingSaleMoney = 0;

		for (const NpcBehaviourCondition* condition : behaviour->conditions) {
			if (!checkCondition(condition, player, message)) {
				fulfilled = false;
				break;
			}
		}

		if (!fulfilled) {
			if (protectRaritySale && excludedRarityFromCount) {
				// Only reject the sale if this complete dialogue would match using all items.
				// A Count condition must not suppress an unrelated word/topic fallback.
				protectRaritySale = false;
				bool matchesWithRarity = true;
				for (const NpcBehaviourCondition* condition : behaviour->conditions) {
					if (!checkCondition(condition, player, message)) {
						matchesWithRarity = false;
						break;
					}
				}
				protectRaritySale = true;
				if (matchesWithRarity) {
					npc->doSay("I only buy ordinary items. Keep your rare items safe.");
					return;
				}
			}
			continue;
		}
		
		bool has_full_digit = full_digit;

		if (bystander) {
			// Keep the focused customer's pending replies; the bystander's answer starts fresh.
			topic = 0;
			delay = 1000;
		} else {
			if (player->getID() == npc->focusCreature) {
				topic = 0;
			}

			reset();
		}

		if (situation == SITUATION_ADDRESS || npc->focusCreature == player->getID()) {
			attendCustomer(player->getID());
		}

		if (situation == SITUATION_VANISH) {
			npc->conversationEndTime = 0;
			idle();
		}

		if (const char* refusal = purchaseRefusal(behaviour, player)) {
			npc->doSay(refusal);
			return;
		}

		for (const NpcBehaviourAction* action : behaviour->actions) {
			checkAction(action, player, message);
			if (raritySaleFailed) {
				break;
			}
		}
		if (protectRaritySale && !raritySaleFailed && pendingSaleMoney > 0) {
			// Preco dinamico: item muito vendido no servidor rende menos (ver npcmarket.h).
			const uint16_t soldId = static_cast<uint16_t>(type);
			const int32_t percent = NpcMarket::pricePercent(soldId);
			const uint64_t paid = static_cast<uint64_t>(NpcMarket::applyPercent(static_cast<int64_t>(pendingSaleMoney), percent));
			g_game.addMoney(player, paid);
			NpcMarket::recordSale(soldId, static_cast<uint32_t>(std::max<int32_t>(1, amount)));
			lastSalePaid = paid;
			if (percent < 100 && !muteSpeech) {
				std::ostringstream ss;
				ss << "Too many " << Item::items[soldId].getPluralName() << " on the market: the merchant paid only " << percent << "% (" << paid << " gold).";
				player->sendTextMessage(MESSAGE_INFO_DESCR, ss.str());
			}
		}
		
		if (player->getID() == npc->focusCreature) {
			if (has_full_digit) {
				full_digit = false;
			}
		}

		break;
	}
}

bool BehaviourDatabase::checkCondition(const NpcBehaviourCondition* condition, Player* player, const std::string& message)
{
	switch (condition->type) {
	case BEHAVIOUR_TYPE_NOP: break;
	case BEHAVIOUR_TYPE_MESSAGE_COUNT: {
		int32_t value = searchDigit(message);
		if (value < condition->number) {
			return false;
		}
		break;
	}
	case BEHAVIOUR_TYPE_STRING:
		if (!searchWord(condition->string, message)) {
			return false;
		}
		break;
	case BEHAVIOUR_TYPE_SORCERER:
		if (player->getVocationId() != 1 && player->getVocationId() != 5) {
			return false;
		}
		break;
	case BEHAVIOUR_TYPE_DRUID:
		if (player->getVocationId() != 2 && player->getVocationId() != 6) {
			return false;
		}
		break;
	case BEHAVIOUR_TYPE_PALADIN:
		if (player->getVocationId() != 3 && player->getVocationId() != 7) {
			return false;
		}
		break;
	case BEHAVIOUR_TYPE_KNIGHT:
		if (player->getVocationId() != 4 && player->getVocationId() != 8) {
			return false;
		}
		break;
	case BEHAVIOUR_TYPE_ISPREMIUM:
		if (!player->isPremium()) {
			return false;
		}
		break;
	case BEHAVIOUR_TYPE_PVPENFORCED:
		if (g_game.getWorldType() != WORLD_TYPE_PVP_ENFORCED) {
			return false;
		}
		break;
	case BEHAVIOUR_TYPE_FEMALE:
		if (player->getSex() != PLAYERSEX_FEMALE) {
			return false;
		}
		break;
	case BEHAVIOUR_TYPE_MALE:
		if (player->getSex() != PLAYERSEX_MALE) {
			return false;
		}
		break;
	case BEHAVIOUR_TYPE_PZLOCKED:
		if (!player->isPzLocked()) {
			return false;
		}
		break;
	case BEHAVIOUR_TYPE_PROMOTED: {
		int32_t value = 0;
		player->getStorageValue(30018, value);
		if (value != 1) {
			return false;
		}
		break;
	}
	case BEHAVIOUR_TYPE_SPELLKNOWN: {
		if (!player->hasLearnedInstantSpell(string)) {
			return false;
		}

		break;
	}
	case BEHAVIOUR_TYPE_FULL_DIGIT:
		full_digit = true;
		break;
	case BEHAVIOUR_TYPE_OPERATION:
		return checkOperation(player, condition->expression, message) > 0;
	default:
		std::cout << "[Warning - BehaviourDatabase::react]: Unhandled node type " << condition->type << std::endl;
		return false;
	}

	return true;
}

// A paid purchase needs one free place (or a pile of the same item to top up) and
// the strength to carry at least one: the merchant packs the rest into new
// backpacks, but not without room. Returns what the NPC says when it refuses.
const char* BehaviourDatabase::purchaseRefusal(const NpcBehaviour* behaviour, Player* player)
{
	bool pays = false;
	bool creates = false;
	bool createsContainer = false;
	for (const NpcBehaviourAction* action : behaviour->actions) {
		pays = pays || action->type == BEHAVIOUR_TYPE_DELETEMONEY;
		creates = creates || action->type == BEHAVIOUR_TYPE_CREATE;
		createsContainer = createsContainer || action->type == BEHAVIOUR_TYPE_CREATECONTAINER;
	}
	if (!pays || (!creates && !createsContainer)) {
		return nullptr;
	}

	// The item of the first Create: Create(Type) or a fixed id such as Create(3503).
	// Type alone can be left over from an earlier offer of the same conversation.
	int32_t createdId = type;
	for (const NpcBehaviourAction* action : behaviour->actions) {
		if (action->type == BEHAVIOUR_TYPE_CREATE && action->expression) {
			if (action->expression->type == BEHAVIOUR_TYPE_NUMBER) {
				createdId = action->expression->number;
			}
			break;
		}
	}

	if (!creates || createdId <= 0 || createdId >= static_cast<int32_t>(Item::items.size())) {
		// A backpack full of something: it only needs a free place.
		return g_game.getFreeBagSlots(player) == 0 ? "Your bags are full. Make some room first." : nullptr;
	}

	const ItemType& it = Item::items[createdId];
	if (!player->hasFlag(PlayerFlag_HasInfiniteCapacity) && it.weight > player->getFreeCapacity()) {
		return "You cannot carry that much weight.";
	}

	if (g_game.getFreeBagSlots(player) == 0 &&
		(!it.stackable || player->getItemTypeCount(static_cast<uint16_t>(createdId)) == 0)) {
		return "Your bags are full. Make some room first.";
	}
	return nullptr;
}

// Bought items that found no room in the bags: the merchant packs them into new
// backpacks (BACKPACK_PRICE each) and gives back the gold of whatever still cannot
// be carried. Items the NPC gives away (no DeleteMoney) keep the old rule: the floor.
void BehaviourDatabase::deliverOverflow(Player* player, std::vector<Item*>& leftovers, uint32_t totalUnits)
{
	static constexpr uint16_t BACKPACK_ID = 2854;
	static constexpr uint64_t BACKPACK_PRICE = 20;

	if (!chargedForItems) {
		for (Item* item : leftovers) {
			if (g_game.internalPlayerAddItem(player, item) != RETURNVALUE_NOERROR) {
				delete item;
			}
		}
		leftovers.clear();
		return;
	}

	auto unitsOf = [](const Item* item) -> uint32_t {
		return item->isStackable() ? item->getItemCount() : 1;
	};

	// One free place is enough: each backpack keeps its last slot for the next one.
	const uint32_t capacity = Item::items[BACKPACK_ID].maxItems;
	const uint64_t affordable = player->getMoney() / BACKPACK_PRICE;
	size_t toPack = 0;
	uint32_t packs = 0;
	if (capacity > 1) {
		for (size_t left = leftovers.size(); left > 0 && packs < affordable; ++packs) {
			const size_t take = left <= capacity ? left : capacity - 1;
			toPack += take;
			left -= take;
		}
	}

	uint32_t packed = 0;
	uint32_t unplaced = 0;
	if (packs > 0) {
		Item* outer = nullptr;
		Container* current = nullptr;
		size_t next = 0;
		for (uint32_t i = 0; i < packs; ++i) {
			Item* backpack = Item::CreateItem(BACKPACK_ID);
			if (!backpack || !backpack->getContainer()) {
				delete backpack;
				packs = i;
				break;
			}
			if (current) {
				current->internalAddThing(backpack);
			} else {
				outer = backpack;
			}
			current = backpack->getContainer();

			const size_t left = toPack - next;
			const size_t take = left <= capacity ? left : capacity - 1;
			for (size_t j = 0; j < take; ++j) {
				packed += unitsOf(leftovers[next]);
				current->internalAddThing(leftovers[next++]);
			}
		}

		for (size_t i = next; i < toPack; ++i) {
			unplaced += unitsOf(leftovers[i]); // backpack creation failed
			delete leftovers[i];
		}

		if (outer && g_game.internalPlayerAddBoughtItem(player, outer) != RETURNVALUE_NOERROR) {
			unplaced += packed; // too heavy or no free place: refunded below
			packed = 0;
			packs = 0;
			delete outer;
		}
	}

	for (size_t i = toPack; i < leftovers.size(); ++i) {
		unplaced += unitsOf(leftovers[i]);
		delete leftovers[i];
	}
	leftovers.clear();

	// One price pays for every Create of the rule (a parcel and its label): each
	// Create gives back its share of the price, never more than was paid in all.
	// Refunding the whole price per Create paid it back twice and created gold.
	const uint64_t packCost = BACKPACK_PRICE * packs;
	uint64_t refund = 0;
	if (totalUnits > 0 && unplaced > 0) {
		const uint64_t fullPrice = static_cast<uint64_t>(std::max<int32_t>(0, price));
		const uint64_t parts = std::max<uint32_t>(1, createsInRule);
		refund = fullPrice * std::min(unplaced, totalUnits) / (static_cast<uint64_t>(totalUnits) * parts);
		refund = std::min(refund, fullPrice > refundedGold ? fullPrice - refundedGold : 0);
		refundedGold += refund;
	}
	if (refund > packCost) {
		g_game.addMoney(player, refund - packCost);
	} else if (packCost > refund) {
		g_game.removeMoney(player, packCost - refund);
	}

	if (packs > 0) {
		std::ostringstream ss;
		ss << "Your bags were full, so " << npc->getName() << " packed " << packed << (packed == 1 ? " item" : " items")
			<< " in " << packs << (packs == 1 ? " new backpack" : " new backpacks") << " (" << BACKPACK_PRICE << " gold each).";
		player->sendTextMessage(MESSAGE_INFO_DESCR, ss.str());
	}
	if (unplaced > 0) {
		std::ostringstream ss;
		ss << "There was no room for " << unplaced << " of them";
		if (refund > 0) {
			ss << ", so " << refund << " gold " << (refund == 1 ? "was" : "were") << " given back";
		}
		ss << '.';
		player->sendTextMessage(MESSAGE_INFO_DESCR, ss.str());
	}
}

void BehaviourDatabase::checkAction(const NpcBehaviourAction* action, Player* player, const std::string& message)
{
	switch (action->type) {
	case BEHAVIOUR_TYPE_NOP: break;
	case BEHAVIOUR_TYPE_STRING: {
		if (muteSpeech) {
			break;
		}
		const std::string response = parseResponse(player, action->string);
		const CallbackGeneration::Snapshot generation = delayedSayGeneration.snapshot();
		delayedEvents.push_back(g_scheduler.addEvent(createSchedulerTask(
			delay, delayedSayGeneration.guard(generation, std::bind(&Npc::doSay, npc, response))
		)));
		delay += 100 * (message.length() / 5) + 10000;
		break;
	}
	case BEHAVIOUR_TYPE_FULL_DIGIT: 
		full_digit = true;
		break;
	case BEHAVIOUR_TYPE_IDLE:
		// "Idle" on a BUSY line must not end the conversation of the customer being served.
		if (!bystander) {
			idle();
		}
		break;
	case BEHAVIOUR_TYPE_QUEUE:
		queueCustomer(player->getID(), message);
		break;
	case BEHAVIOUR_TYPE_TOPIC:
		topic = evaluate(action->expression, player, message);
		break;
	case BEHAVIOUR_TYPE_PRICE:
		price = evaluate(action->expression, player, message);
		break;
	case BEHAVIOUR_TYPE_DATA:
		data = evaluate(action->expression, player, message);
		break;
	case BEHAVIOUR_TYPE_ITEM:
		type = evaluate(action->expression, player, message);
		break;
	case BEHAVIOUR_TYPE_AMOUNT:
		amount = evaluate(action->expression, player, message);
		break;
	case BEHAVIOUR_TYPE_TEXT:
		string = action->expression->string;
		break;
	case BEHAVIOUR_TYPE_HEALTH: {
		int32_t newHealth = evaluate(action->expression, player, message);
		player->changeHealth(-player->getHealth() + newHealth);
		break;
	}
	case BEHAVIOUR_TYPE_CREATEMONEY:
		if (protectRaritySale) {
			// Award only after every deletion succeeds, even if CreateMoney precedes Delete.
			pendingSaleMoney += std::max<int32_t>(0, price);
		} else {
			g_game.addMoney(player, price);
		}
		break;
	case BEHAVIOUR_TYPE_DELETEMONEY:
		g_game.removeMoney(player, price);
		chargedForItems = true;
		break;
	case BEHAVIOUR_TYPE_CREATE: {
		int32_t itemId = evaluate(action->expression, player, message);
		const ItemType& it = Item::items[itemId];
		const int32_t total = std::max<int32_t>(1, amount);

		// Bought items go into the bags (every bag, not only the first level);
		// what finds no room is handled by deliverOverflow instead of the floor.
		std::vector<Item*> leftovers;
		// A paid purchase bigger than the free room keeps the last free place for
		// the backpack the merchant packs the rest into, or for the gold given
		// back when the player cannot pay for backpacks (see deliverOverflow).
		const int32_t piles = it.stackable ? (total + 99) / 100 : total;
		const bool packing = chargedForItems && static_cast<uint32_t>(piles) > g_game.getFreeBagSlots(player);
		auto keepForPacking = [&](int32_t pilesLeft) {
			return packing && pilesLeft > 0 && g_game.getFreeBagSlots(player) <= 1;
		};
		int32_t pilesLeft = piles;
		if (it.stackable) {
			for (int32_t left = total; left > 0;) {
				int32_t count = std::min<int32_t>(100, left);
				left -= count;

				Item* item = Item::CreateItem(itemId, count);
				if (!item) {
					break;
				}

				if (g_game.internalPlayerAddBoughtItem(player, item, !keepForPacking(pilesLeft--)) != RETURNVALUE_NOERROR) {
					leftovers.push_back(item);
				}
			}
		} else {
			if (it.charges) {
				data = it.charges;
			}

			for (int32_t i = 0; i < total; i++) {
				Item* item = Item::CreateItem(itemId, data);
				if (!item) {
					break;
				}

				if (keepForPacking(pilesLeft--) || g_game.internalPlayerAddBoughtItem(player, item) != RETURNVALUE_NOERROR) {
					leftovers.push_back(item);
				}
			}
		}

		if (!leftovers.empty()) {
			deliverOverflow(player, leftovers, static_cast<uint32_t>(total));
		}
		break;
	}
	case BEHAVIOUR_TYPE_DELETE: {
		type = evaluate(action->expression, player, message);
		const ItemType& itemType = Item::items[type];
		if (itemType.stackable || !itemType.hasSubType()) {
			data = -1;
		}

		if (!player->removeItemOfType(type, amount, data, true, protectRaritySale) &&
			!player->removeItemOfType(type, amount, data, false, protectRaritySale) && protectRaritySale) {
			raritySaleFailed = true;
			npc->doSay("I only buy ordinary items. Keep your rare items safe.");
		}
		break;
	}
	case BEHAVIOUR_TYPE_EFFECTME:
		g_game.addMagicEffect(npc->getPosition(), evaluate(action->expression, player, message));
		break;
	case BEHAVIOUR_TYPE_EFFECTOPP:
		g_game.addMagicEffect(player->getPosition(), evaluate(action->expression, player, message));
		break;
	case BEHAVIOUR_TYPE_BURNING: {
		const int32_t baseDamage = 10;
		int32_t rounds = evaluate(action->expression, player, message);
		int32_t damage = baseDamage + evaluate(action->expression2, player, message);

		if (rounds == 0) {
			player->removeCondition(CONDITION_FIRE, true);
			break;
		}

		ConditionDamage* conditionDamage = new ConditionDamage(CONDITIONID_COMBAT, CONDITION_FIRE);
		conditionDamage->addDamage(rounds, 5000, -damage);
		if (conditionDamage->getTotalDamage() > 0) {
			conditionDamage->setParam(CONDITION_PARAM_FORCEUPDATE, true);
		}

		player->addCondition(conditionDamage);
		break;
	}
	case BEHAVIOUR_TYPE_POISON: {
		int32_t rounds = evaluate(action->expression, player, message);
		/*int32_t damage =*/ evaluate(action->expression2, player, message);

		if (rounds == 0) {
			player->removeCondition(CONDITION_POISON, true);
			break;
		}

		ConditionDamage* conditionDamage = new ConditionDamage(CONDITIONID_COMBAT, CONDITION_POISON);
		std::list<int32_t> damageList;
		ConditionDamage::generateDamageList(rounds, 5, damageList);
		for (int32_t damageValue : damageList) {
			conditionDamage->addDamage(1, 5000, -damageValue);
		}

		if (conditionDamage->getTotalDamage() > 0) {
			conditionDamage->setParam(CONDITION_PARAM_FORCEUPDATE, true);
		}

		player->addCondition(conditionDamage);
		break;
	}
	case BEHAVIOUR_TYPE_TOWN:
		player->setTown(g_game.map.towns.getTown(evaluate(action->expression, player, message)));
		break;
	case BEHAVIOUR_TYPE_TEACHSPELL:
		player->learnInstantSpell(string);
		break;
	case BEHAVIOUR_TYPE_ADDOUTFIT: {
		player->addOutfit(evaluate(action->expression, player, message), 0);
		break;
	}
	case BEHAVIOUR_TYPE_ADDADDON: {
		player->addOutfit(evaluate(action->expression, player, message), evaluate(action->expression2, player, message));
		break;
	}
	case BEHAVIOUR_TYPE_QUESTVALUE: {
		int32_t questNumber = evaluate(action->expression, player, message);
		int32_t questValue = evaluate(action->expression2, player, message);
		player->addStorageValue(questNumber, questValue);
		break;
	}
	case BEHAVIOUR_TYPE_TELEPORT: {
		Position pos;
		pos.x = evaluate(action->expression, player, message);
		pos.y = evaluate(action->expression2, player, message);
		pos.z = evaluate(action->expression3, player, message);
		g_game.internalTeleport(player, pos);
		break;
	}
	case BEHAVIOUR_TYPE_PROFESSION: {
		int32_t newVocation = evaluate(action->expression, player, message);
		player->setVocation(newVocation);
		break;
	}
	case BEHAVIOUR_TYPE_PROMOTE: {
		int32_t newVocation = player->getVocationId() + 4;
		player->setVocation(newVocation);
		player->addStorageValue(30018, 1);
		break;
	}
	case BEHAVIOUR_TYPE_SUMMON: {
		std::string name = action->expression->string;

		Monster* monster = Monster::createMonster(name);
		if (!monster) {
			break;
		}

		if (!g_game.placeCreature(monster, npc->getPosition(), true, true)) {
			delete monster;
		}

		break;
	}
	case BEHAVIOUR_TYPE_EXPERIENCE: {
		int32_t experience = evaluate(action->expression, player, message);
		player->addExperience(nullptr, experience, false);
		break;
	}
	case BEHAVIOUR_TYPE_WITHDRAW: {
		int32_t money = evaluate(action->expression, player, message);
		player->setBankBalance(player->getBankBalance() - money);
		break;
	}
	case BEHAVIOUR_TYPE_DEPOSIT: {
		int32_t money = evaluate(action->expression, player, message);
		player->setBankBalance(player->getBankBalance() + money);
		break;
	}
	case BEHAVIOUR_TYPE_BLESS: {
		uint8_t number = static_cast<uint8_t>(evaluate(action->expression, player, message)) - 1;

		if (!player->hasBlessing(number)) {
			player->addBlessing(1 << number);
		}
		break;
	}
	case BEHAVIOUR_TYPE_CREATECONTAINER: {
		int32_t containerId = evaluate(action->expression, player, message);
		int32_t itemId = evaluate(action->expression2, player, message);
		int32_t data = evaluate(action->expression3, player, message);

		for (int32_t i = 0; i < std::max<int32_t>(1, amount); i++) {
			Item* container = Item::CreateItem(containerId);
			if (!container) {
				std::cout << "[Error - BehaviourDatabase::checkAction]: CreateContainer - failed to create container item" << std::endl;
				break;
			}

			Container* realContainer = container->getContainer();
			for (int32_t c = 0; c < std::max<int32_t>(1, realContainer->capacity()); c++) {
				Item* item = Item::CreateItem(itemId, data);
				if (!item) {
					std::cout << "[Error - BehaviourDatabase::checkAction]: CreateContainer - failed to create item" << std::endl;
					break;
				}

				realContainer->internalAddThing(item);
			}

			if (g_game.internalPlayerAddBoughtItem(player, container) != RETURNVALUE_NOERROR &&
				g_game.internalPlayerAddItem(player, container) != RETURNVALUE_NOERROR) {
				delete container;
				break;
			}
		}

		break;
	}
	default:
		std::cout << "[Warning - BehaviourDatabase::checkAction]: Unhandled node type " << action->type << std::endl;
		break;
	}
}

int32_t BehaviourDatabase::evaluate(NpcBehaviourNode* node, Player* player, const std::string& message)
{
	switch (node->type) {
	case BEHAVIOUR_TYPE_NUMBER:
		return node->number;
	case BEHAVIOUR_TYPE_TOPIC:
		return topic;
	case BEHAVIOUR_TYPE_PRICE:
		return price;
	case BEHAVIOUR_TYPE_DATA:
		return data;
	case BEHAVIOUR_TYPE_ITEM:
		return type;
	case BEHAVIOUR_TYPE_AMOUNT:
		return amount;
	case BEHAVIOUR_TYPE_HEALTH:
		return player->getHealth();
	case BEHAVIOUR_TYPE_COUNT: {
		int32_t itemId = evaluate(node->left, player, message);
		const ItemType& itemType = Item::items[itemId];
		if (itemType.stackable || !itemType.hasSubType()) {
			data = -1;
		}
		const uint32_t count = player->getItemTypeCount(itemId, data, protectRaritySale);
		if (protectRaritySale && count != player->getItemTypeCount(itemId, data)) {
			excludedRarityFromCount = true;
		}
		return count;
	}
	case BEHAVIOUR_TYPE_COUNTMONEY:
		return player->getMoney();
	case BEHAVIOUR_TYPE_BURNING: {
		Condition* condition = player->getCondition(CONDITION_FIRE);
		if (!condition) {
			return false;
		}

		return condition->getTicks();
	}
	case BEHAVIOUR_TYPE_POISON: {
		Condition* condition = player->getCondition(CONDITION_POISON);
		if (!condition) {
			return false;
		}

		return condition->getTicks();
	}
	case BEHAVIOUR_TYPE_LEVEL:
		return player->getLevel();
	case BEHAVIOUR_TYPE_MAGICLEVEL:
		return player->getMagicLevel();
	case BEHAVIOUR_TYPE_RANDOM: {
		int32_t min = evaluate(node->left, player, message);
		int32_t max = evaluate(node->right, player, message);
		return normal_random(min, max);
	}
	case BEHAVIOUR_TYPE_HASOUTFIT: {
		int32_t outfit = evaluate(node->left, player, message);
		int32_t addon = evaluate(node->right, player, message);
		if (player->canWear(outfit, addon)) {
			return 1;
		}

		return 0;
	}
	case BEHAVIOUR_TYPE_QUESTVALUE: {
		int32_t questNumber = evaluate(node->left, player, message);
		int32_t questValue;
		player->getStorageValue(questNumber, questValue);
		return questValue;
	}
	case BEHAVIOUR_TYPE_MESSAGE_COUNT: {
		int32_t value = searchDigit(message);
		if (value < node->number) {
			return false;
		}
		return value;
	}
	case BEHAVIOUR_TYPE_OPERATION:
		return checkOperation(player, node, message);
	case BEHAVIOUR_TYPE_BALANCE:
		return player->getBankBalance();
	case BEHAVIOUR_TYPE_SPELLKNOWN: {
		if (player->hasLearnedInstantSpell(string)) {
			return true;
		}

		break;
	}
	case BEHAVIOUR_TYPE_SPELLLEVEL: {
		InstantSpell* spell = g_spells->getInstantSpellByName(string);
		if (!spell) {
			std::cout << "[Warning - BehaviourDatabase::evaluate]: SpellLevel unknown spell " << node->string << std::endl;
			return std::numeric_limits<int32_t>::max();
		}

		return spell->getMagicLevel();
	}
	default:
		std::cout << "[Warning - BehaviourDatabase::evaluate]: Unhandled node type " << node->type << std::endl;
		break;
	}

	return false;
}

int32_t BehaviourDatabase::checkOperation(Player* player, NpcBehaviourNode* node, const std::string& message)
{
	int32_t leftResult = evaluate(node->left, player, message);
	int32_t rightResult = evaluate(node->right, player, message);
	switch (node->number) {
	case BEHAVIOUR_OPERATOR_LESSER_THAN:
		return leftResult < rightResult;
	case BEHAVIOUR_OPERATOR_EQUALS:
		return leftResult == rightResult;
	case BEHAVIOUR_OPERATOR_GREATER_THAN:
		return leftResult > rightResult;
	case BEHAVIOUR_OPERATOR_GREATER_OR_EQUALS:
		return leftResult >= rightResult;
	case BEHAVIOUR_OPERATOR_LESSER_OR_EQUALS:
		return leftResult <= rightResult;
	case BEHAVIOUR_OPERATOR_NOT_EQUALS:
		return leftResult != rightResult;
	case BEHAVIOUR_OPERATOR_MULTIPLY:
		return leftResult * rightResult;
	case BEHAVIOUR_OPERATOR_SUM:
		return leftResult + rightResult;
	case BEHAVIOUR_OPERATOR_RES:
		return leftResult - rightResult;
	default:
		break;
	}
	return false;
}

int32_t BehaviourDatabase::searchDigit(const std::string& message)
{
	int32_t limit = 500;
	int32_t start = -1;
	int32_t end = -1;
	int32_t value = 0;
	int32_t i = -1;

	for (char c : message) {
		i++;
		if (start == -1 && IsDigit(c)) {
			start = i;
		}
		else if (start != -1 && !IsDigit(c)) {
			end = i;
			break;
		}
	}

	try {
		value = std::stoi(message.substr(start, end).c_str());
	}
	catch (std::invalid_argument) {
		return 0;
	}
	catch (std::out_of_range) {
		return 0;
	}

	if (full_digit) {
		limit = 5000000;
	}

	if (value > limit) {
		value = limit;
	}

	return value;
}

bool BehaviourDatabase::searchWord(const std::string& pattern, const std::string& message)
{
	if (pattern.empty() || message.empty()) {
		return false;
	}

	size_t len = pattern.length();
	bool wholeWord = false;

	if (pattern[len - 1] == '$') {
		len--;
		wholeWord = true;
	}

	std::string newPattern = pattern.substr(0, len);
	std::string actualMessage = asLowerCaseString(message);

	if (actualMessage.find(newPattern) == std::string::npos) {
		return false;
	}

	if (wholeWord) {
		size_t wordPos = actualMessage.find(newPattern);
		size_t wordEnd = wordPos + newPattern.length() - 1;

		if (wordEnd + 1 > actualMessage.length()) {
			return false;
		}

		if (wordEnd + 1 == actualMessage.length()) {
			return true;
		}

		if (!isspace(actualMessage[wordEnd + 1])) {
			return false;
		}
	}

	return true;
}

std::string BehaviourDatabase::parseResponse(Player* player, const std::string& message)
{
	std::string response = message;
	replaceString(response, "%A", std::to_string(amount));
	replaceString(response, "%D", std::to_string(data));
	replaceString(response, "%N", player->getName());
	replaceString(response, "%P", std::to_string(price));
	
	int32_t worldTime = g_game.getLightHour();
	int32_t hours = std::floor<int32_t>(worldTime / 60);
	int32_t minutes = worldTime % 60;
	
	std::stringstream ss;
	ss << hours << ":";
	if (minutes < 10) {
		ss << '0' << minutes;
	} else {
		ss << minutes;
	}

	replaceString(response, "%T", ss.str());
	return response;
}

void BehaviourDatabase::attendCustomer(uint32_t playerId)
{
	std::lock_guard<std::recursive_mutex> lock(mutex);

	if (tradePlayer != 0 && tradePlayer != playerId) {
		closeTrade();
	}

	reset();
	npc->conversationStartTime = OTSYS_TIME();
	npc->conversationEndTime = OTSYS_TIME() + 60000;
	npc->focusCreature = playerId;
}

void BehaviourDatabase::queueCustomer(uint32_t playerId, const std::string& message)
{
	std::lock_guard<std::recursive_mutex> lock(mutex);

	for (NpcQueueEntry entry : queueList) {
		if (entry.playerId == playerId) {
			return;
		}
	}

	NpcQueueEntry customer;
	customer.playerId = playerId;
	customer.text = message;
	queueList.push_back(customer);
}

void BehaviourDatabase::idle()
{
	std::lock_guard<std::recursive_mutex> lock(mutex);

	closeTrade();
	busyDialogues.clear();

	if (queueList.empty()) {
		if (OTSYS_TIME() - npc->conversationStartTime <= 3000) {
			npc->staticMovementTime = OTSYS_TIME() + 5000;
		}

		npc->focusCreature = 0;
	} else {
		while (!queueList.empty()) {
			NpcQueueEntry nextCustomer = queueList.front();
			queueList.pop_front();
			Player* player = g_game.getPlayerByID(nextCustomer.playerId);
			if (!player) {
				continue;
			} else {
				if (!Position::areInRange<3, 3>(player->getPosition(), npc->getPosition())) {
					continue;
				}

				react(SITUATION_ADDRESS, player, nextCustomer.text);
				return;
			}
		}

		npc->focusCreature = 0;
	}
}

void BehaviourDatabase::reset()
{
	delayedSayGeneration.invalidate();
	delay = 1000;
	for (uint32_t eventId : delayedEvents) {
		g_scheduler.stopEvent(eventId);
	}
	delayedEvents.clear();
}

bool NpcBehaviourCondition::setCondition(NpcBehaviourType_t _type, int32_t _number, const std::string & _string)
{
	type = _type;
	number = _number;
	string = _string;
	return false;
}
