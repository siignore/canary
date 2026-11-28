-- Gathering jobs: Prospector, Forester, Farmer, Fisher and Hunter.
--
-- TUNING: the GATHERING / FISHING / HUNTING tables below hold every number. Drop entries:
--   { id = itemId, weight = relative chance, level = job level needed, xp = experience, rare = true/false }
-- "rare" entries become more likely with the job's "rare" perk. Restart the server after editing.

Jobs.Gathering = Jobs.Gathering or {}

-- Tool-based gathering on world objects ("nodes"). A node is any item whose name is listed in
-- nodeNames (pickupable items never count), or, with groundNames, the ground tile itself.
-- Each node position can be gathered `charges` times, then rests for `respawnSeconds`.
local GATHERING = {
	prospector = {
		tools = { 3456 }, -- pick (hooked in data/scripts/actions/tools/pick.lua)
		nodeNames = { "rock", "rocks", "stone", "stones", "stalagmites", "veined rock" },
		charges = 5,
		respawnSeconds = 180,
		successChance = function(level)
			return 55 + level * 0.4
		end,
		effect = CONST_ME_BLOCKHIT,
		verb = "mine",
		drops = {
			{ id = 1781, weight = 40, level = 1, xp = 5 }, -- small stone
			{ id = 5880, weight = 35, level = 1, xp = 10 }, -- iron ore
			{ id = 12600, weight = 20, level = 5, xp = 12 }, -- coal
			{ id = 3040, weight = 8, level = 15, xp = 25, rare = true }, -- gold nugget
			{ id = 3033, weight = 3, level = 20, xp = 40, rare = true }, -- small amethyst
			{ id = 3032, weight = 3, level = 25, xp = 45, rare = true }, -- small emerald
			{ id = 3030, weight = 3, level = 30, xp = 50, rare = true }, -- small ruby
			{ id = 3029, weight = 3, level = 30, xp = 50, rare = true }, -- small sapphire
			{ id = 9057, weight = 2, level = 40, xp = 60, rare = true }, -- small topaz
			{ id = 3028, weight = 1, level = 50, xp = 80, rare = true }, -- small diamond
		},
	},
	forester = {
		tools = { 3276, 3274 }, -- hatchet, axe
		nodeNames = { "tree", "fir tree", "pine", "beech", "birch", "willow", "sycamore", "plum tree", "coconut palm", "mangrove", "dead tree" },
		charges = 4,
		respawnSeconds = 240,
		successChance = function(level)
			return 60 + level * 0.4
		end,
		effect = CONST_ME_GROUNDSHAKER,
		verb = "chop",
		drops = {
			{ id = 5901, weight = 85, level = 1, xp = 10 }, -- wood
			{ id = 5902, weight = 8, level = 10, xp = 20, rare = true }, -- honeycomb
			{ id = 3585, weight = 5, level = 5, xp = 12 }, -- red apple
			{ id = 5879, weight = 2, level = 20, xp = 30, rare = true }, -- spider silk
		},
	},
	farmer = {
		tools = { 3455 }, -- hoe, used on grass
		groundNames = { "grass" },
		charges = 1,
		respawnSeconds = 600,
		successChance = function(level)
			return 50 + level * 0.5
		end,
		effect = CONST_ME_GROUNDSHAKER,
		verb = "till",
		drops = {
			{ id = 3595, weight = 40, level = 1, xp = 10 }, -- carrot
			{ id = 8010, weight = 30, level = 5, xp = 12 }, -- potato
			{ id = 8015, weight = 25, level = 10, xp = 14 }, -- onion
			{ id = 3596, weight = 20, level = 15, xp = 16 }, -- tomato
			{ id = 3597, weight = 15, level = 20, xp = 18 }, -- corncob
			{ id = 3606, weight = 10, level = 10, xp = 12 }, -- egg (found nest)
			{ id = 3594, weight = 6, level = 30, xp = 30, rare = true }, -- pumpkin
			{ id = 3593, weight = 4, level = 40, xp = 40, rare = true }, -- melon
		},
	},
}

-- Harvesting ripe wheat with a scythe (farmer).
local WHEAT = {
	ripe = 3653,
	harvested = 3651,
	product = 3605, -- bunch of wheat
	xp = 15,
}

-- Fisher: experience per catch and bonus catches (rolled after every successful catch).
local FISHING = {
	xpPerCatch = 10,
	xpPerRareCatch = 30,
	bonusChance = function(level)
		return 5 + level * 0.2
	end,
	bonusCatches = {
		{ id = 3578, weight = 60, level = 1, xp = 5 }, -- fish
		{ id = 3579, weight = 20, level = 10, xp = 15 }, -- salmon
		{ id = 7159, weight = 12, level = 20, xp = 20, rare = true }, -- green perch
		{ id = 3580, weight = 6, level = 25, xp = 30, rare = true }, -- northern pike
		{ id = 7158, weight = 2, level = 40, xp = 50, rare = true }, -- rainbow trout
	},
}

-- Hunter: experience for killing beasts and a chance to take extra hides, meat or trophies.
local HUNTING = {
	-- Bestiary classes that count as beasts.
	classes = { Mammal = true, Bird = true, Reptile = true, Amphibic = true, Vermin = true, Aquatic = true, Lycanthrope = true },
	xp = function(monsterExperience)
		return math.max(2, math.min(60, math.floor(monsterExperience / 20)))
	end,
	rewardChance = function(level)
		return 10 + level * 0.2
	end,
	rewards = {
		Mammal = {
			{ id = 3577, weight = 40, level = 1, xp = 2 }, -- meat
			{ id = 22186, weight = 25, level = 1, xp = 3 }, -- raw meat
			{ id = 5878, weight = 20, level = 5, xp = 5 }, -- minotaur leather (hide)
			{ id = 10319, weight = 15, level = 5, xp = 4 }, -- wool
			{ id = 3582, weight = 6, level = 15, xp = 8, rare = true }, -- ham
		},
		Lycanthrope = {
			{ id = 5878, weight = 50, level = 5, xp = 5 }, -- hide
			{ id = 5897, weight = 10, level = 20, xp = 15, rare = true }, -- wolf paw
		},
		Bird = {
			{ id = 3577, weight = 60, level = 1, xp = 2 }, -- meat
			{ id = 3606, weight = 40, level = 1, xp = 2 }, -- egg
		},
		Reptile = {
			{ id = 3577, weight = 50, level = 1, xp = 2 }, -- meat
			{ id = 5876, weight = 30, level = 10, xp = 8, rare = true }, -- lizard leather
		},
		Amphibic = {
			{ id = 3577, weight = 60, level = 1, xp = 2 }, -- meat
			{ id = 5876, weight = 20, level = 10, xp = 8, rare = true }, -- lizard leather
		},
		Vermin = {
			{ id = 5879, weight = 60, level = 1, xp = 3 }, -- spider silk
		},
		Aquatic = {
			{ id = 3578, weight = 70, level = 1, xp = 2 }, -- fish
			{ id = 3026, weight = 5, level = 25, xp = 20, rare = true }, -- white pearl
		},
	},
}

-- Engine ---------------------------------------------------------------------------------------

local toolJobs = {} -- tool item id -> job id
for jobId, config in pairs(GATHERING) do
	for _, toolId in ipairs(config.tools) do
		toolJobs[toolId] = jobId
	end
end
Jobs.Gathering.TOOL_JOBS = toolJobs
Jobs.Gathering.CONFIG = GATHERING

local nodeCache = {} -- jobId -> itemId -> bool
local nodes = {} -- "x:y:z" -> { charges = n, restUntil = seconds }

local function contains(list, value)
	for _, entry in ipairs(list) do
		if entry == value then
			return true
		end
	end
	return false
end

local function isNodeItem(jobId, itemId)
	local config = GATHERING[jobId]
	nodeCache[jobId] = nodeCache[jobId] or {}
	local cached = nodeCache[jobId][itemId]
	if cached == nil then
		local itemType = ItemType(itemId)
		local name = itemType:getName():lower()
		cached = false
		if config.nodeNames and not itemType:isPickupable() and contains(config.nodeNames, name) then
			cached = true
		elseif config.groundNames and itemType:isGroundTile() and contains(config.groundNames, name) then
			cached = true
		end
		nodeCache[jobId][itemId] = cached
	end
	return cached
end

local function positionKey(position)
	return string.format("%d:%d:%d", position.x, position.y, position.z)
end

-- Uses one charge of a node. Returns false (and the seconds left) when it is resting.
local function takeNodeCharge(config, position)
	local key = positionKey(position)
	local node = nodes[key]
	local now = os.time()
	if node and node.restUntil > now then
		return false, node.restUntil - now
	end
	if not node or node.restUntil ~= 0 then
		node = { charges = config.charges, restUntil = 0 }
		nodes[key] = node
	end
	node.charges = node.charges - 1
	if node.charges <= 0 then
		node.restUntil = now + config.respawnSeconds
	end
	return true
end

-- Weighted pick among unlocked entries; the "rare" perk scales rare weights.
local function rollDrop(player, jobId, entries)
	local level = Jobs.getLevel(player, jobId)
	local rareBonus = 1 + Jobs.perk(player, jobId, "rare") / 100
	local pool = {}
	for _, entry in ipairs(entries) do
		if entry.level <= level then
			pool[#pool + 1] = { weight = entry.rare and entry.weight * rareBonus or entry.weight, entry = entry }
		end
	end
	local picked = Jobs.weightedPick(pool)
	return picked and picked.entry or nil
end

-- Gives a drop plus a possible "yield" perk extra. Returns the amount given.
local function giveDrop(player, jobId, drop)
	local amount = 1
	if Jobs.roll(Jobs.perk(player, jobId, "yield")) then
		amount = amount + 1
	end
	Jobs.giveItem(player, drop.id, amount)
	Jobs.addXp(player, jobId, drop.xp)
	return amount
end

local function describe(itemId, amount)
	local itemType = ItemType(itemId)
	if amount > 1 then
		return string.format("%d %s", amount, itemType:getPluralName() ~= "" and itemType:getPluralName() or itemType:getName())
	end
	return string.format("%s %s", itemType:getArticle() ~= "" and itemType:getArticle() or "a", itemType:getName())
end

local function harvestWheat(player, target, toPosition)
	if not target or not target.itemid or target.itemid ~= WHEAT.ripe then
		return false
	end
	target:transform(WHEAT.harvested)
	target:decay()
	local amount = 1
	if Jobs.roll(Jobs.perk(player, "farmer", "yield")) then
		amount = 2
	end
	Jobs.giveItem(player, WHEAT.product, amount)
	Jobs.addXp(player, "farmer", WHEAT.xp)
	toPosition:sendMagicEffect(CONST_ME_GROUNDSHAKER)
	return true
end

-- Called by tool actions (pick, hatchet/axe, hoe, scythe). Returns true when the use was handled,
-- false to let the tool's normal behaviour (quests, digging, ...) run.
function Jobs.Gathering.onUseTool(player, jobId, item, target, toPosition)
	if not Jobs.isEnabled() or not target or type(target) ~= "userdata" or not target.isItem or not target:isItem() then
		return false
	end

	if jobId == "farmer" and item.itemid ~= 3455 then
		return harvestWheat(player, target, toPosition)
	end

	local config = GATHERING[jobId]
	if not config or not isNodeItem(jobId, target.itemid) then
		return false
	end
	if toPosition.x == CONTAINER_POSITION then
		return false
	end
	-- Quest objects (action or unique id) are never gathering nodes.
	local uniqueId = target:getUniqueId()
	if target:getActionId() ~= 0 or (uniqueId > 0 and uniqueId < 65536) then
		return false
	end

	if not Jobs.checkCooldown(player, "gather", Jobs.CONFIG.gatherCooldown) then
		player:sendCancelMessage(RETURNVALUE_YOUAREEXHAUSTED)
		return true
	end

	local available, restSeconds = takeNodeCharge(config, toPosition)
	if not available then
		player:sendCancelMessage(string.format("There is nothing left to %s here. Come back in %d seconds.", config.verb, restSeconds))
		return true
	end

	toPosition:sendMagicEffect(config.effect)
	local level = Jobs.getLevel(player, jobId)
	if not Jobs.roll(config.successChance(level)) then
		Jobs.addXp(player, jobId, 1)
		player:sendCancelMessage(string.format("You %s but find nothing useful.", config.verb))
		return true
	end

	local drop = rollDrop(player, jobId, config.drops)
	if drop then
		local amount = giveDrop(player, jobId, drop)
		player:sendTextMessage(MESSAGE_LOOT, string.format("You gathered %s.", describe(drop.id, amount)))
	end
	return true
end

-- Called by the fishing rod after a successful catch.
function Jobs.Gathering.onCatch(player, itemId, rare)
	if not Jobs.isEnabled() then
		return
	end
	Jobs.addXp(player, "fisher", rare and FISHING.xpPerRareCatch or FISHING.xpPerCatch)
	local level = Jobs.getLevel(player, "fisher")
	local chance = FISHING.bonusChance(level) + Jobs.perk(player, "fisher", "yield")
	if Jobs.roll(chance) then
		local drop = rollDrop(player, "fisher", FISHING.bonusCatches)
		if drop then
			Jobs.giveItem(player, drop.id, 1)
			Jobs.addXp(player, "fisher", drop.xp)
			player:sendTextMessage(MESSAGE_LOOT, string.format("Bonus catch: %s.", describe(drop.id, 1)))
		end
	end
end

-- Called when a player kills a monster.
function Jobs.Gathering.onKill(player, monster)
	if not Jobs.isEnabled() or not monster or not monster:isMonster() or monster:getMaster() then
		return
	end
	local monsterType = monster:getType()
	if not monsterType then
		return
	end
	local class = monsterType:Bestiaryclass()
	if not class or not HUNTING.classes[class] then
		return
	end

	Jobs.addXp(player, "hunter", HUNTING.xp(monsterType:experience() or 0))

	local rewards = HUNTING.rewards[class]
	if not rewards then
		return
	end
	local level = Jobs.getLevel(player, "hunter")
	if not Jobs.roll(HUNTING.rewardChance(level)) then
		return
	end
	local drop = rollDrop(player, "hunter", rewards)
	if drop then
		local amount = giveDrop(player, "hunter", drop)
		player:sendTextMessage(MESSAGE_LOOT, string.format("Hunter: you took %s from the %s.", describe(drop.id, amount), monsterType:name():lower()))
	end
end
