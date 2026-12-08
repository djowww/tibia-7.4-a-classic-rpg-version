-- Core API functions implemented in Lua
dofile('data/lib/core/core.lua')
dofile('data/lib/lamp_states.lua')

-- Compatibility library for our old Lua API
dofile('data/lib/compat/compat.lua')

-- Crash-safe inventory/SQL changes for purchases and currency exchange.
dofile('data/lib/custom/economy.lua')

-- Global experience/skill/magic boost started with /globalboost.
dofile('data/lib/custom/globalBoost.lua')

-- Persistent online bonus and fixed-point fractional gain accounting.
dofile('data/lib/custom/onlineBonus.lua')
dofile('data/lib/custom/regenStatus.lua')

-- Persistent per-character Bestiary kill progress.
dofile('data/lib/custom/antigasBestiary.lua')
dofile('data/lib/custom/antigasAchievements.lua')

-- Night hunts and per-creature hunting fatigue.
dofile('data/lib/custom/huntRules.lua')
-- Fixed town lights that turn on at dusk and cannot be put out until dawn.
dofile('data/lib/custom/cityLights.lua')
-- Town guards attack monsters that enter the towns (no lure into towns).
dofile('data/lib/custom/cityGuards.lua')
-- Gold bounty on players who kill unjustified.
dofile('data/lib/custom/bounty.lua')

-- Hidden exploration chests: one per region, permanent per-character rewards.
dofile('data/lib/custom/explorationChests.lua')

-- Behaviour-based bot detection: scores and staff alerts, no punishment.
dofile('data/lib/custom/botDetector.lua')

-- Launcher sessions (Guardian): what the official launcher reports, read by the bot detector.
dofile('data/lib/custom/guardian.lua')

-- Staff command list for the client F1 window, read from talkactions.xml.
dofile('data/lib/custom/gmCommands.lua')

-- House list and the Buy house / Leave house options of the door menu.
dofile('data/lib/custom/houseMenu.lua')
dofile('data/lib/custom/furniture.lua')

-- Info window: world time, rates, frags, bounties, fatigue (the old "!" commands).
dofile('data/lib/custom/infoPanel.lua')

-- Task board of the depots: 3 hunting tasks drawn per level range and the wanted player killers.
dofile('data/lib/custom/taskBoard.lua')

-- Reward board of the depots: three seals a day (visit, experience, one task) and the weekly chest.
dofile('data/lib/custom/dailyRewards.lua')

-- Tournament Camp: damage test dummies and offline training on the straw mats.
dofile('data/lib/custom/campTraining.lua')
