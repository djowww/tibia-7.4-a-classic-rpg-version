-- Baú de quest: player normal pega a recompensa uma vez só; GM (capacidade infinita) pode repetir.
ITEM_ATTRIBUTE_CHESTQUESTNUMBER = 28
MESSAGE_INFO_DESCR = 1
RETURNVALUE_NOERROR = 0
PlayerFlag_HasInfiniteCapacity = 2 ^ 20

ItemType = function() return {isRetired = function() return false end} end

local function makePlayer(gm)
	local p = {storage = {}, got = 0, msgs = {}, gm = gm}
	function p:getStorageValue(k) return self.storage[k] or -1 end
	function p:setStorageValue(k, v) self.storage[k] = v end
	function p:getFreeCapacity() return 100000 end
	function p:addItemEx() self.got = self.got + 1; return RETURNVALUE_NOERROR end
	function p:sendTextMessage(_, m) self.msgs[#self.msgs + 1] = m end
	return p
end
getPlayerFlagValue = function(player) return player.gm end

local reward = {}
function reward:getId() return 2152 end
function reward:getType() return {isStackable = function() return true end} end
function reward:getName() return 'platinum coin' end
function reward:getPluralName() return 'platinum coins' end
function reward:getWeight() return 1000 end
function reward:getCount() return 100 end
function reward:getArticle() return 'a' end
function reward:clone() return {remove = function() end} end

local chest = {}
function chest:getAttribute() return 5010 end
function chest:getSize() return 1 end
function chest:getItem() return reward end
function chest:getName() return 'chest' end

dofile('data/actions/scripts/others/chests.lua')

local normal = makePlayer(false)
for _ = 1, 5 do assert(onUse(normal, chest) == true) end
assert(normal.got == 1, 'player normal deve receber a recompensa só uma vez, recebeu ' .. normal.got)
assert(normal.msgs[1] == 'You have found 100 platinum coins.', normal.msgs[1])
assert(normal.msgs[2] == 'The chest is empty.', normal.msgs[2])
assert(normal:getStorageValue(5010) == 1)

local gm = makePlayer(true)
for _ = 1, 3 do onUse(gm, chest) end
assert(gm.got == 3, 'GM pode abrir de novo para testar')
print('PASS: baú de quest dá a recompensa uma vez para player normal; só GM repete')
