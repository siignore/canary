local pick = Action()

function pick.onUse(player, item, fromPosition, target, toPosition, isHotkey)
	if onUsePick(player, item, fromPosition, target, toPosition, isHotkey) then
		return true
	end
	-- Jobs: mining rocks (Prospector) when no quest or regular pick use applied.
	return Jobs ~= nil and Jobs.Gathering.onUseTool(player, "prospector", item, target, toPosition)
end

pick:id(3456)
pick:register()
