function onLogin(cid)
	local player = Player(cid)
	if not player then
		return true
	end

	if player:getStorageValue(7895412) ~= 1 then
		player:setStorageValue(7895412, 1)
		player:popupFYI("Welcome to Antigas 7.4!")
	end
	return true
end
