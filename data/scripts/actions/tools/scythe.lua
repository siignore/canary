local scythe = Action()

function scythe.onUse(player, item, fromPosition, target, toPosition, isHotkey)
	-- Jobs: harvesting wheat (Farmer); everything else keeps the regular scythe behaviour.
	if Jobs and Jobs.Gathering.onUseTool(player, "farmer", item, target, toPosition) then
		return true
	end
	return onUseScythe(player, item, fromPosition, target, toPosition, isHotkey)
end

scythe:id(3453)
scythe:register()
