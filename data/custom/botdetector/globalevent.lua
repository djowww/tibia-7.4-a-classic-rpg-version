-- Scores every online player once a minute; see data/custom/botdetector/lib.lua.
function onThink(interval)
	BotDetector.checkAll()
	return true
end
