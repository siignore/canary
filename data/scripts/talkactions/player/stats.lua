local statsCommand = TalkAction("!stats")

function statsCommand.onSay(player, words, param)
	local data = PlayerStats.collect(player)

	local lines = { "Character Attributes:", "" }
	for _, stat in ipairs(PlayerStats.NAMES) do
		lines[#lines + 1] = string.format("%s: %d", (stat:gsub("^%l", string.upper)), data.values[stat])
	end
	lines[#lines + 1] = ""
	lines[#lines + 1] = "Unspent Points: " .. data.points
	lines[#lines + 1] = ""
	lines[#lines + 1] = "---Effects---"
	for _, stat in ipairs(PlayerStats.NAMES) do
		lines[#lines + 1] = PlayerStats.describe(stat, data.values[stat])
	end

	player:showTextDialog(639, table.concat(lines, "\n"))
	player:sendStatsPanel()
	return true
end

statsCommand:groupType("normal")
statsCommand:setDescription("[Usage]: !stats - Display your character attributes")
statsCommand:register()
