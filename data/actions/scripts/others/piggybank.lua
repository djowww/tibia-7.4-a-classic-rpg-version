-- Each shake gives one coin: almost always a gold coin, a platinum coin only
-- rarely (1%). One shake in six breaks the piggy bank.
local PLATINUM_CHANCE = 1 -- percent

function onUse(player, item, fromPosition, target, toPosition, isHotkey)
	if math.random(6) == 1 then
		item:getPosition():sendMagicEffect(3)
		item:transform(2996)

		player:addItem(ITEM_GOLD_COIN, 1)
	else
		item:getPosition():sendMagicEffect(22)
		if math.random(100) <= PLATINUM_CHANCE then
			player:addItem(ITEM_PLATINUM_COIN, 1)
		else
			player:addItem(ITEM_GOLD_COIN, 1)
		end
	end
	return true
end
