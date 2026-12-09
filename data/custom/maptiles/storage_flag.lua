-- Rules live in data/custom/maptiles/lib.lua, keyed by movement id.
function onStepIn(creature, item, position, fromPosition)
	MapTiles.storageFlagOnStepIn(creature, item)
end
