-- One player's inventory and SQL commit together. No yielding/notifications
-- inside work(). Detached clones are temporary script items, released by TFS.
Economy = Economy or {}
function Economy.integer(n,low,high)
    return type(n)=='number' and n==n and n%1==0 and n>=low and n<=high
end
function Economy.changed(query)
    if not db.query(query) then return false end
    local r=db.storeQuery('SELECT ROW_COUNT() AS n')
    if not r then return false end
    local ok=result.getDataInt(r,'n')==1
    result.free(r)
    return ok
end
function Economy.owned(player,item)
    if not item or not item:isItem() then return false end
    local parent=item:getTopParent()
    return parent and parent:isPlayer() and parent:getId()==player:getId()
end
function Economy.inventory(player)
    local todo,out,seen={},{},{}
    for slot=1,10 do
        local item=player:getSlotItem(slot)
        if item then todo[#todo+1]={item=item,parent=player,slot=slot} end
    end
    while #todo>0 do
        if #out>=10000 then return nil end
        local e=table.remove(todo)
        local uid=e.item:getUniqueId()
        if not seen[uid] then
            seen[uid]=true;out[#out+1]=e
            if e.item:isContainer() then
                for i=0,e.item:getSize()-1 do
                    local child=e.item:getItem(i)
                    if child then todo[#todo+1]={item=child,parent=e.item} end
                end
            end
        end
    end
    return out
end
-- Player:addItemEx takes the first empty hand or ammunition slot before any
-- bag: change of the Market, a Store item or a reward ended up wielded, and the
-- Market (which only counts the backpack) no longer saw those coins. Bags
-- first, the backpack before the bags inside it; the old rule comes last.
function Economy.addToBags(player,item,flags)
    flags=flags or 0
    -- FLAG_NOLIMIT (no capacity check) also lifts the size of a bag: a full
    -- backpack would take a 21st item. Such an item needs an empty slot.
    local unlimited=flags~=0 and math.floor(flags/FLAG_NOLIMIT)%2==1
    local todo,next={player:getSlotItem(CONST_SLOT_BACKPACK)},1
    while todo[next] and next<=200 do
        local bag=todo[next];next=next+1
        if bag:isContainer() then
            local ret=(not unlimited or bag:getEmptySlots(false)>0) and bag:addItemEx(item,INDEX_WHEREEVER,flags)
            if ret==RETURNVALUE_NOERROR or ret==RETURNVALUE_NOTENOUGHCAPACITY then return ret end
            for i=0,bag:getSize()-1 do
                local child=bag:getItem(i)
                if child and child:isContainer() then todo[#todo+1]=child end
            end
        end
    end
    return player:addItemEx(item,false,INDEX_WHEREEVER,flags)
end
function Economy.run(player,work)
    if not player.marketTransaction then return false end
    local ctx={player=player,bank=player:getBankBalance(),removed={},added={},attributes={}}
    function ctx:take(item,count,knownEntry)
        if not Economy.owned(self.player,item) or not Economy.integer(count,1,10000) then return false end
        if ItemType(item:getId()):isRetired() then return false end
        local entries=knownEntry and {knownEntry} or Economy.inventory(self.player)
        if not entries then return false end
        for _,e in ipairs(entries) do
            if e.item==item then
                local old=ItemType(item:getId()):isStackable() and item:getCount() or 1
                if count>old then return false end
                local copy=item:clone()
                if not copy then return false end
                local partial=count<old and item or nil
                if not item:remove(count) then copy:remove();return false end
                self.removed[#self.removed+1]={copy=copy,parent=e.parent,slot=e.slot,partial=partial,id=copy:getId(),count=old}
                return true
            end
        end
        return false
    end
    function ctx:give(id,count)
        if not Economy.integer(count,1,10000) then return false end
        if ItemType(id):isRetired() then return false end
        local stackable=ItemType(id):isStackable()
        while count>0 do
            if #self.added>=100 then return false end
            local n=stackable and math.min(100,count) or 1
            local item=Game.createItem(id,ItemType(id):isFluidContainer() and FLUID_NONE or n)
            if not item then return false end
            if Economy.addToBags(self.player,item,FLAG_IGNOREAUTOSTACK)~=RETURNVALUE_NOERROR then item:remove();return false end
            self.added[#self.added+1]=item;count=count-n
        end
        return true
    end
    function ctx:setAttribute(item,key,value)
        if not Economy.owned(player,item) then return false end
        self.attributes[#self.attributes+1]={item=item,key=key,exists=item:hasAttribute(key),value=item:getAttribute(key)}
        return item:setAttribute(key,value)
    end
    return player:marketTransaction(function() return work(ctx)==true end,function()
        for i=#ctx.added,1,-1 do if not ctx.added[i]:remove() then return false end end
        player:setBankBalance(ctx.bank)
        for i=#ctx.attributes,1,-1 do
            local a=ctx.attributes[i]
            if a.exists then a.item:setAttribute(a.key,a.value) else a.item:removeAttribute(a.key) end
        end
        for i=#ctx.removed,1,-1 do
            local e=ctx.removed[i]
            if e.partial then
                if not e.partial:transform(e.id,e.count) then return false end
            else
                local flags=FLAG_NOLIMIT+FLAG_IGNOREAUTOSTACK
                local ret=e.slot and player:addItemEx(e.copy,false,e.slot,flags) or e.parent:addItemEx(e.copy,INDEX_WHEREEVER,flags)
                if ret~=RETURNVALUE_NOERROR then return false end
            end
        end
        return true
    end)
end
function Economy.redeemPoints(player,item,points)
    local ok=Economy.run(player,function(ctx)
        return ctx:take(item,1) and Economy.changed('UPDATE accounts SET premium_points=premium_points+'..points..' WHERE id='..player:getAccountId()..' AND premium_points<='..(2000000000-points))
    end)
    if ok then
        player:sendTextMessage(MESSAGE_EVENT_ADVANCE,points..' premium points have been added to your account.')
        player:getPosition():sendMagicEffect(13)
    else player:sendCancelMessage('Keep the coin in your inventory. If the service is unavailable, nothing is consumed.') end
    return true
end

-- Tibia 7.4 has no bank. Gold owed to a player goes to the depot of a town as
-- coins, the biggest first. Returns the gold actually placed.
function Economy.goldToDepot(player,amount,townId)
    local depot=player:getDepotChest(townId,true)
    if not depot or not Economy.integer(amount,1,9007199254740991) then return 0 end
    local placed=0
    for _,coin in ipairs({{3043,10000},{3035,100},{3031,1}}) do
        local n=math.floor((amount-placed)/coin[2])
        while n>0 do
            local k=math.min(100,n)
            local item=Game.createItem(coin[1],k)
            if not item then return placed end
            if depot:addItemEx(item,INDEX_WHEREEVER,FLAG_NOLIMIT)~=RETURNVALUE_NOERROR then item:remove();return placed end
            placed=placed+k*coin[2];n=n-k
        end
    end
    return placed
end
-- Gold left in the old bank balance (Market sales, tasks, bounties) moves to the
-- depot of the player's town once, at login. The house rent does the same.
-- Rookgaard has no depot on the map: gold placed there could never be taken
-- out. The balance waits until the character reaches the mainland.
function Economy.depotTown(player)
    local town=player:getTown()
    if not town or town:getName()=="Rookgaard" then return nil end
    return town
end
-- An item owed to a player (task bonus, daily reward) that did not fit in the
-- bags. FLAG_NOLIMIT: the 30 slots of a locker must not destroy a reward.
-- Returns the town of the depot, or nil when the character has no depot to
-- reach (Rookgaard, unknown town): the caller keeps the item.
function Economy.itemToDepot(player,item)
    local town=Economy.depotTown(player)
    local depot=town and player:getDepotChest(town:getId(),true)
    if depot and depot:addItemEx(item,INDEX_WHEREEVER,FLAG_NOLIMIT)==RETURNVALUE_NOERROR then return town end
    return nil
end
function Economy.moveOldBank(player)
    local bank=player:getBankBalance()
    local town=Economy.depotTown(player)
    if bank<=0 or not town then return end
    local placed=Economy.goldToDepot(player,bank,town:getId())
    if placed<=0 then return end
    player:setBankBalance(bank-placed)
    player:save()
    player:sendTextMessage(MESSAGE_EVENT_ADVANCE,string.format(
        "There are no banks in Tibia 7.4: the %d gold of your old bank balance is now in your depot in %s.",placed,town:getName()))
end
