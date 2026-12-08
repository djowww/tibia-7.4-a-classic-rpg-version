-- The items and the furniture of the house went to the depot of the old owner. Write
-- both sides now (as HouseMenu.leave does): a crash before the next autosave would
-- leave them in the house only (old owner online, not saved yet) or in the house and
-- in the depot (old owner offline, saved by the transfer).
local function saveTransfer(previousGuid)
	if previousGuid <= 0 then
		return
	end
	for _, online in ipairs(Game.getPlayers()) do
		if online:getGuid() == previousGuid then
			online:save()
			break
		end
	end
	saveHouses()
end

function onSay(player, words, param)
	if not player:getGroup():getAccess() then
		return true
	end

	if player:getAccountType() < ACCOUNT_TYPE_GOD then
		return false
	end

	local tile = Tile(player:getPosition())
	local house = tile and tile:getHouse()
	if house == nil then
		player:sendCancelMessage("You are not inside a house.")
		return false
	end

	local previousGuid = house:getOwnerGuid()
	if param == "" or param == "none" then
		house:setOwnerGuid(0)
		saveTransfer(previousGuid)
		HouseMenu.broadcast(house)
		return false
	end

	local targetPlayer = Player(param)
	if targetPlayer == nil then
		player:sendCancelMessage("Player not found.")
		return false
	end

	house:setOwnerGuid(targetPlayer:getGuid())
	saveTransfer(previousGuid)
	HouseMenu.broadcast(house)
	HouseMenu.send(targetPlayer, "M|" .. HouseMenu.mine(targetPlayer))
	return false
end
