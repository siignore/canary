-- Player attribute (stat) system helpers shared by !stats, /addstat and the OTClient stats panel.
--
-- Effect formulas mirror the StatBalance constants in src/creatures/players/player.cpp.
-- Keep both in sync when rebalancing.

PlayerStats = {
	-- Extended opcode used to talk to the OTClient "game_stats" module.
	OPCODE = 200,

	-- Display order and names (must match Player::spendStatPoint in player.hpp).
	NAMES = { "strength", "dexterity", "constitution", "intelligence", "wisdom", "charisma" },

	-- Largest number of points a single client request may spend.
	MAX_SPEND_PER_REQUEST = 100,
}

-- Each effect returns (label, value text), e.g. "Attack Speed", "-100ms".
local effects = {
	strength = function(v)
		return "Melee Damage", string.format("+%d", math.floor(v / 5))
	end,
	dexterity = function(v)
		return "Attack Speed", string.format("-%dms", math.floor(v / 10) * 50)
	end,
	constitution = function(v)
		return "Max Health", string.format("+%d", math.floor(v / 2))
	end,
	intelligence = function(v)
		return "Magic Level", string.format("+%d", math.floor(v / 10))
	end,
	wisdom = function(v)
		return "Max Mana", string.format("+%d", math.floor(v / 2))
	end,
	charisma = function(v)
		return "NPC Prices", string.format("%d%% better", math.floor(v / 5))
	end,
}

function PlayerStats.isValid(stat)
	return effects[stat] ~= nil
end

-- Returns label, value text for a stat's effect (empty strings for an unknown stat).
function PlayerStats.effect(stat, value)
	local fn = effects[stat]
	if not fn then
		return "", ""
	end
	return fn(value)
end

-- One-line description, e.g. "Attack Speed -100ms".
function PlayerStats.describe(stat, value)
	local label, text = PlayerStats.effect(stat, value)
	if label == "" then
		return ""
	end
	return label .. " " .. text
end

-- Returns { points = n, values = { strength = n, ... } }
function PlayerStats.collect(player)
	local data = { points = player:getUnspentStatPoints(), values = {} }
	for _, stat in ipairs(PlayerStats.NAMES) do
		data.values[stat] = player:getStat(stat)
	end
	return data
end

-- Wire format (one line, ';'-separated key=value pairs):
--   points=<n>;<stat>=<n>;...;fx_<stat>=<effect label>|<effect value>;...
-- Labels and values never contain ';', '=' or '|'.
function PlayerStats.serialize(player)
	local data = PlayerStats.collect(player)
	local parts = { "points=" .. data.points }
	for _, stat in ipairs(PlayerStats.NAMES) do
		parts[#parts + 1] = stat .. "=" .. data.values[stat]
	end
	for _, stat in ipairs(PlayerStats.NAMES) do
		local label, text = PlayerStats.effect(stat, data.values[stat])
		parts[#parts + 1] = "fx_" .. stat .. "=" .. label .. "|" .. text
	end
	return table.concat(parts, ";")
end

-- Push the current stats to an OTClient running the game_stats module. No-op for other clients.
function Player.sendStatsPanel(self)
	if not self:isUsingOtClient() then
		return false
	end
	return self:sendExtendedOpcode(PlayerStats.OPCODE, PlayerStats.serialize(self))
end
