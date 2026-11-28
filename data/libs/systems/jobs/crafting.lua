-- Crafting engine. Recipes and stations are data in recipes.lua; the success formula is in config.lua.

Jobs.Crafting = Jobs.Crafting or {}

local stationByItem -- item id -> { station keys }

local function stationIndex()
	if not stationByItem then
		stationByItem = {}
		for key, station in pairs(Jobs.STATIONS) do
			for _, id in ipairs(station.ids) do
				stationByItem[id] = stationByItem[id] or {}
				table.insert(stationByItem[id], key)
			end
		end
	end
	return stationByItem
end

-- Station keys found within 1 square of the player (same floor).
function Jobs.Crafting.nearbyStations(player)
	local index = stationIndex()
	local found = {}
	local center = player:getPosition()
	for dx = -1, 1 do
		for dy = -1, 1 do
			local tile = Tile(Position(center.x + dx, center.y + dy, center.z))
			if tile then
				local things = tile:getItems() or {}
				local ground = tile:getGround()
				if ground then
					things[#things + 1] = ground
				end
				for _, thing in ipairs(things) do
					local keys = index[thing:getId()]
					if keys then
						for _, key in ipairs(keys) do
							found[key] = true
						end
					end
				end
			end
		end
	end
	return found
end

function Jobs.Crafting.recipeStations(recipe)
	if recipe.station then
		return { recipe.station }
	end
	return Jobs.JOB_STATIONS[recipe.job] or {}
end

local function stationAvailable(recipe, nearby)
	for _, key in ipairs(Jobs.Crafting.recipeStations(recipe)) do
		if nearby[key] then
			return true
		end
	end
	return false
end

function Jobs.Crafting.successChance(player, recipe)
	local level = Jobs.getLevel(player, recipe.job)
	local chance = Jobs.CONFIG.craftSuccessChance(level, recipe.level) + Jobs.perk(player, recipe.job, "success")
	return math.max(5, math.min(100, chance))
end

local function itemName(itemId)
	return ItemType(itemId):getName()
end

-- Recipe list for the client, with the player's material counts and whether a station is near.
function Jobs.Crafting.describeRecipes(player, nearby)
	local recipes = {}
	for _, recipe in ipairs(Jobs.RECIPES) do
		local job = Jobs.get(recipe.job)
		local materials = {}
		local hasAll = true
		for _, material in ipairs(recipe.materials) do
			local have = player:getItemCount(material[1])
			hasAll = hasAll and have >= material[2]
			materials[#materials + 1] = { itemId = material[1], name = itemName(material[1]), count = material[2], have = have }
		end
		local stationNames = {}
		for _, key in ipairs(Jobs.Crafting.recipeStations(recipe)) do
			stationNames[#stationNames + 1] = Jobs.STATIONS[key] and Jobs.STATIONS[key].name or key
		end
		local jobLevel = Jobs.getLevel(player, recipe.job)
		local atStation = stationAvailable(recipe, nearby)
		recipes[#recipes + 1] = {
			id = recipe.id,
			job = recipe.job,
			jobName = job and job.name or recipe.job,
			name = itemName(recipe.product),
			itemId = recipe.product,
			count = recipe.count,
			level = recipe.level,
			xp = recipe.xp,
			mana = recipe.mana,
			chance = Jobs.Crafting.successChance(player, recipe),
			station = table.concat(stationNames, " or "),
			atStation = atStation,
			materials = materials,
			canCraft = atStation and hasAll and jobLevel >= recipe.level and player:getMana() >= recipe.mana,
		}
	end
	return recipes
end

function Jobs.Crafting.sendWindow(player, open)
	local nearby = Jobs.Crafting.nearbyStations(player)
	local stations = {}
	for key in pairs(nearby) do
		stations[#stations + 1] = Jobs.STATIONS[key].name
	end
	table.sort(stations)
	Jobs.send(player, {
		action = "crafting",
		open = open == true,
		atStation = #stations > 0,
		stations = stations,
		recipes = Jobs.Crafting.describeRecipes(player, nearby),
	})
end

local function hasMaterials(player, recipe)
	for _, material in ipairs(recipe.materials) do
		if player:getItemCount(material[1]) < material[2] then
			return false
		end
	end
	return player:getMana() >= recipe.mana
end

local function consumeMaterials(player, recipe)
	for _, material in ipairs(recipe.materials) do
		player:removeItem(material[1], material[2])
	end
end

-- Crafts up to `amount` times. Returns ok, message.
function Jobs.Crafting.craft(player, recipeId, amount)
	local recipe = Jobs.RECIPES_BY_ID[recipeId]
	if not recipe then
		return false, "Unknown recipe."
	end
	amount = math.floor(tonumber(amount) or 1)
	if amount < 1 or amount > Jobs.CONFIG.maxCraftAmount then
		return false, "Invalid amount."
	end
	if Jobs.getLevel(player, recipe.job) < recipe.level then
		return false, string.format("You need %s level %d.", Jobs.get(recipe.job).name, recipe.level)
	end
	if not stationAvailable(recipe, Jobs.Crafting.nearbyStations(player)) then
		local names = {}
		for _, key in ipairs(Jobs.Crafting.recipeStations(recipe)) do
			names[#names + 1] = Jobs.STATIONS[key].name:lower()
		end
		return false, string.format("You must stand next to a %s.", table.concat(names, " or "))
	end

	local crafted, failed, attempts = 0, 0, 0
	for _ = 1, amount do
		if not hasMaterials(player, recipe) then
			break
		end
		attempts = attempts + 1
		if recipe.mana > 0 then
			player:addMana(-recipe.mana)
		end

		if Jobs.roll(Jobs.Crafting.successChance(player, recipe)) then
			if not Jobs.roll(Jobs.perk(player, recipe.job, "save")) then
				consumeMaterials(player, recipe)
			end
			local output = recipe.count
			if Jobs.roll(Jobs.perk(player, recipe.job, "double")) then
				output = output * 2
			end
			Jobs.giveItem(player, recipe.product, output)
			crafted = crafted + output
			Jobs.addXp(player, recipe.job, recipe.xp)
		else
			if Jobs.CONFIG.failedCraftLosesMaterials then
				consumeMaterials(player, recipe)
			end
			failed = failed + 1
			Jobs.addXp(player, recipe.job, math.floor(recipe.xp * Jobs.CONFIG.failedCraftExperience))
		end
	end

	if attempts == 0 then
		return false, "You don't have the materials or mana for that."
	end

	player:getPosition():sendMagicEffect(crafted > 0 and CONST_ME_MAGIC_GREEN or CONST_ME_POFF)
	local name = itemName(recipe.product)
	if failed == 0 then
		return true, string.format("You crafted %dx %s.", crafted, name)
	elseif crafted == 0 then
		return false, string.format("Crafting %s failed%s.", name, failed > 1 and string.format(" %d times", failed) or "")
	end
	return true, string.format("You crafted %dx %s (%d attempt%s failed).", crafted, name, failed, failed > 1 and "s" or "")
end
