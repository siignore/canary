-- Classless mode: blocks equipping armor/weapons whose attribute or proficiency requirements
-- the player does not meet. Rules and numbers live in data/libs/functions/equipment_requirements.lua.
-- Must not send messages: the server also runs this check for probing moves.

local callback = EventCallback("EquipmentRequirementsOnEquipCheck")

function callback.playerOnEquipCheck(player, item, slot)
	if not EquipmentRequirements or not item then
		return true
	end
	return EquipmentRequirements.check(player, item:getType())
end

callback:register()
