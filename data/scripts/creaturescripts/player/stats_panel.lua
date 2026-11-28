-- Server side of the OTClient "game_stats" attributes panel.
--
-- Protocol (extended opcode PlayerStats.OPCODE, plain text):
--   client -> server: "get"                     request a refresh
--                     "add:<stat>:<amount>"     spend unspent points
--   server -> client: PlayerStats.serialize()   see data/libs/functions/player_stats.lua
--
-- Official (CipSoft) clients never receive these messages: Player.sendStatsPanel is a no-op for them.

local function handleSpend(player, stat, amount)
	if not PlayerStats.isValid(stat) then
		player:sendCancelMessage("Unknown stat.")
		return
	end

	amount = tonumber(amount)
	if not amount or amount <= 0 or amount ~= math.floor(amount) or amount > PlayerStats.MAX_SPEND_PER_REQUEST then
		player:sendCancelMessage("Invalid amount.")
		return
	end

	if not player:spendStatPoint(stat, amount) then
		player:sendCancelMessage("You don't have enough unspent stat points.")
	end
end

local statsOpcode = CreatureEvent("StatsPanelOpcode")

function statsOpcode.onExtendedOpcode(player, opcode, buffer)
	if opcode ~= PlayerStats.OPCODE then
		return
	end

	if buffer ~= "get" then
		local action, stat, amount = buffer:match("^(%a+):(%a+):(%d+)$")
		if action == "add" then
			handleSpend(player, stat, amount)
		else
			return
		end
	end

	player:sendStatsPanel()
end

statsOpcode:register()

local statsAdvance = CreatureEvent("StatsPanelAdvance")

function statsAdvance.onAdvance(player, skill, oldLevel, newLevel)
	if skill == SKILL_LEVEL then
		player:sendStatsPanel()
	end
	return true
end

statsAdvance:register()

local statsLogin = CreatureEvent("StatsPanelLogin")

function statsLogin.onLogin(player)
	if not player:isUsingOtClient() then
		return true
	end

	player:registerEvent("StatsPanelOpcode")
	player:registerEvent("StatsPanelAdvance")

	-- Opcode 0 tells OTClient the server accepts extended opcodes, enabling client -> server messages.
	player:sendExtendedOpcode(0, "")

	local playerId = player:getId()
	addEvent(function()
		local onlinePlayer = Player(playerId)
		if onlinePlayer then
			onlinePlayer:sendStatsPanel()
		end
	end, 500)
	return true
end

statsLogin:register()
