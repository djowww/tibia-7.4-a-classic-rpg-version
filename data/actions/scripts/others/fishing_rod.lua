function onUse(player, item, fromPosition, target, toPosition)
 -- A plain "Use" (no crosshair) comes without a target, as a plain table.
 if not target or type(target.isItem) ~= "function" or not target:isItem() then return false end
 local id = target:getId()
 if (id < 4597 or id > 4602) and (id < 4609 or id > 4614) then return false end
 target:getPosition():sendMagicEffect(CONST_ME_LOSEENERGY)
 if id > 4602 or item:getId() ~= 3483 then return true end
 -- No bait: worms are not part of this 7.4 world, a fishing rod is enough.
 if Tile(player:getPosition()):hasFlag(TILESTATE_PROTECTIONZONE) then return true end
 -- TestSkill credits before both inclusive tests, including failed attempts.
 player:addSkillTries(SKILL_FISHING, 1)
 if math.random(0, 79) <= player:getEffectiveSkillLevel(SKILL_FISHING) and math.random(0, 99) <= 50 then
  player:addItem(3578, 1)
  if AntigasDeeds then AntigasDeeds.add(player, 'angler') end
  target:transform(id + 12)
 end
 return true
end
