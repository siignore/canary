-- Classless mode: every character is an Adventurer.
--
-- Converts any character that logs in with a classic vocation (knight, paladin, sorcerer, druid,
-- monk, promoted or not, and Rookgaard's "None") to the Adventurer vocation. Level, skills,
-- magic level, health and mana are kept; only the vocation changes.
--
-- Done at login rather than as a database migration so this fork never collides with
-- upstream's migration numbering, and so characters created by any tool are covered.

local classlessLogin = CreatureEvent("ClasslessLogin")

function classlessLogin.onLogin(player)
	if not configManager.getBoolean(configKeys.CLASSLESS_MODE) then
		return true
	end

	local vocation = player:getVocation()
	if vocation and vocation:getId() == VOCATION.ID.ADVENTURER then
		return true
	end

	local previous = vocation and vocation:getName() or "none"
	if not player:setVocation(VOCATION.ID.ADVENTURER) then
		logger.error("[ClasslessLogin] Could not set Adventurer vocation for player {}", player:getName())
		return true
	end

	logger.info("[ClasslessLogin] {} converted from {} to Adventurer", player:getName(), previous)
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "You are now an Adventurer: every weapon, armor and spell is open to you. Shape your character with attributes and proficiencies.")
	return true
end

classlessLogin:register()
