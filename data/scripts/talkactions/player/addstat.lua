local addStatCommand = TalkAction("/addstat")

function addStatCommand.onSay(player, words, param)
	local parts = param:split(" ")
	if #parts ~= 2 then
		player:sendCancelMessage("Usage: /addstat <stat> <amount>")
		player:sendTextMessage(MESSAGE_LOOK, "Stats: " .. table.concat(PlayerStats.NAMES, ", "))
		return true
	end

	local stat = parts[1]:lower()
	local amount = tonumber(parts[2])

	if not PlayerStats.isValid(stat) then
		player:sendCancelMessage("Unknown stat. Use one of: " .. table.concat(PlayerStats.NAMES, ", "))
		return true
	end

	if not amount or amount <= 0 or amount ~= math.floor(amount) then
		player:sendCancelMessage("Amount must be a positive whole number.")
		return true
	end

	if player:spendStatPoint(stat, amount) then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Added " .. amount .. " points to " .. stat .. "!")
		player:sendStatsPanel()
	else
		player:sendCancelMessage("Failed to allocate points. Check your unspent points!")
	end

	return true
end

addStatCommand:separator(" ")
addStatCommand:groupType("normal")
addStatCommand:setDescription("[Usage]: /addstat <stat> <amount> - Allocate stat points")
addStatCommand:register()
