local ropeSpots = {
    386, 421
}
 
local holeSpots = {
    293, 294, 369, 370, 385, 394, 411, 412,
    421, 432, 433, 435, 482, 5081, 483, 594,
    595, 607, 609, 610, 615, 1066, 1067, 1080
}
 
function onUse(player, item, fromPosition, target, toPosition)
    local tile = Tile(toPosition)
    if not tile then
        return false
    end
   
    if not target:isItem() then
        return false
    end
   
    if target:getId() >= 2886 and target:getId() <= 2891 then
        target = tile:getGround()
    end
   
    if table.contains(ropeSpots, target:getId()) then
        local landing = player:getLandingPosition(target:getPosition():moveRel(0, 1, -1))
        if not landing then
            player:sendCancelMessage(RETURNVALUE_NOTPOSSIBLE)
            return true
        end
        player:teleportTo(landing)
        return true
    elseif table.contains(holeSpots, target:getId()) or target:getId() == 435 then
        local below = Tile(target:getPosition():moveRel(0, 0, 1))
        if not below then
            return false
        end

        -- Nothing is pulled out of a house through a hole above it.
        if below:getHouse() then
            return true
        end

        local thing = below:getTopCreature() or below:getTopVisibleThing()
        if not thing then
            return true
        end

        if thing:isCreature() then
            -- teleportTo ignores walls, other creatures, houses and protection
            -- zones, so the tile in front of the hole must accept the creature.
            local destination = target:getPosition():moveRel(0, 1, 0)
            local destinationTile = Tile(destination)
            if not destinationTile or destinationTile:queryAdd(thing) ~= RETURNVALUE_NOERROR then
                player:sendCancelMessage(RETURNVALUE_NOTENOUGHROOM)
                return true
            end
            thing:teleportTo(destination, false)
            return true
        end
        if thing:isItem() and thing:getType():isMovable() then
            thing:moveTo(target:getPosition():moveRel(0, 1, 0))
            return true
        end
        return true
    end
    return false
end