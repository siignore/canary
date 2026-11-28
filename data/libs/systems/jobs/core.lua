-- Jobs system core: levels, experience, perks, persistence and the OTClient protocol.
--
-- Files (all under data/libs/systems/jobs/):
--   core.lua       this file: engine, no balance numbers
--   config.lua     job list, experience curve, perks, crafting success formula   <- tune here
--   recipes.lua    crafting stations and recipes                                 <- tune here
--   gathering.lua  gathering tools, nodes, drop tables and hunter rewards        <- tune here
--
-- Job experience is stored in the player's KV store (scope "jobs", key = job id).
--
-- OTClient protocol (extended opcode Jobs.OPCODE):
--   client -> server (plain text): "sync" | "craft:open" | "craft:<recipeId>:<amount>"
--   server -> client (JSON, split into S/P/E chunks when large):
--     { action = "jobs", jobs = [...] }
--     { action = "crafting", atStation = bool, stations = [...], recipes = [...] }
--     { action = "result", ok = bool, message = "..." }

Jobs = Jobs or {}

Jobs.OPCODE = 201
Jobs.KV_SCOPE = "jobs"

-- Filled by config.lua / recipes.lua / gathering.lua.
Jobs.CONFIG = Jobs.CONFIG or {}
Jobs.LIST = Jobs.LIST or {} -- ordered job definitions
Jobs.BY_ID = Jobs.BY_ID or {}

local CHUNK_SIZE = 8000

function Jobs.isEnabled()
	return Jobs.CONFIG.enabled ~= false
end

function Jobs.get(jobId)
	return Jobs.BY_ID[jobId]
end

-- Registers the job definitions (called from config.lua).
function Jobs.define(list)
	Jobs.LIST = list
	Jobs.BY_ID = {}
	for _, job in ipairs(list) do
		Jobs.BY_ID[job.id] = job
	end
end

-- Experience ----------------------------------------------------------------------------------

-- Total experience needed to reach a level (level 1 = 0).
function Jobs.xpForLevel(level)
	if level <= 1 then
		return 0
	end
	return Jobs.CONFIG.experienceForLevel(level)
end

function Jobs.levelFromXp(xp)
	local maxLevel = Jobs.CONFIG.maxLevel
	local level = 1
	while level < maxLevel and xp >= Jobs.xpForLevel(level + 1) do
		level = level + 1
	end
	return level
end

local function kv(player)
	return player:kv():scoped(Jobs.KV_SCOPE)
end

function Jobs.getXp(player, jobId)
	return tonumber(kv(player):get(jobId)) or 0
end

function Jobs.getLevel(player, jobId)
	return Jobs.levelFromXp(Jobs.getXp(player, jobId))
end

-- Adds job experience (after the job's "xp" perk bonus). Returns the experience actually added.
function Jobs.addXp(player, jobId, amount)
	local job = Jobs.get(jobId)
	if not job or not amount or amount <= 0 then
		return 0
	end

	local bonus = Jobs.perk(player, jobId, "xp")
	amount = math.floor(amount * Jobs.CONFIG.experienceRate * (1 + bonus / 100) + 0.5)
	if amount <= 0 then
		return 0
	end

	local maxXp = Jobs.xpForLevel(Jobs.CONFIG.maxLevel)
	local oldXp = Jobs.getXp(player, jobId)
	if oldXp >= maxXp then
		return 0
	end
	local newXp = math.min(oldXp + amount, maxXp)
	kv(player):set(jobId, newXp)

	local oldLevel, newLevel = Jobs.levelFromXp(oldXp), Jobs.levelFromXp(newXp)
	if newLevel > oldLevel then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("You advanced from %s level %d to %d.", job.name, oldLevel, newLevel))
		player:getPosition():sendMagicEffect(CONST_ME_FIREWORK_YELLOW)
		for _, perk in ipairs(job.perks or {}) do
			if perk.level > oldLevel and perk.level <= newLevel then
				player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("New %s perk: %s", job.name, perk.text))
			end
		end
	end

	Jobs.sendJobs(player)
	return newXp - oldXp
end

-- Sum of all unlocked perks of a type for a job (e.g. "yield", "success", "double").
function Jobs.perk(player, jobId, perkType)
	local job = Jobs.get(jobId)
	if not job or not job.perks then
		return 0
	end
	local level = Jobs.getLevel(player, jobId)
	local total = 0
	for _, perk in ipairs(job.perks) do
		if perk.type == perkType and perk.level <= level then
			total = total + perk.value
		end
	end
	return total
end

-- True with the given percent chance.
function Jobs.roll(percent)
	return percent > 0 and math.random() * 100 < percent
end

-- Picks one entry from a list of { weight = n, ... } entries.
function Jobs.weightedPick(entries)
	local total = 0
	for _, entry in ipairs(entries) do
		total = total + entry.weight
	end
	if total <= 0 then
		return nil
	end
	local roll = math.random() * total
	for _, entry in ipairs(entries) do
		roll = roll - entry.weight
		if roll < 0 then
			return entry
		end
	end
	return entries[#entries]
end

-- Gives items to the player (falls back to the floor when they cannot carry it).
function Jobs.giveItem(player, itemId, count)
	if count <= 0 then
		return
	end
	local itemType = ItemType(itemId)
	if itemType:isStackable() then
		local remaining = count
		while remaining > 0 do
			local stack = math.min(remaining, 100)
			if not player:addItem(itemId, stack) then
				Game.createItem(itemId, stack, player:getPosition())
			end
			remaining = remaining - stack
		end
	else
		for _ = 1, count do
			if not player:addItem(itemId, 1) then
				Game.createItem(itemId, 1, player:getPosition())
			end
		end
	end
end

-- Per-player action cooldown (milliseconds), kept in memory.
local cooldowns = {}

function Jobs.checkCooldown(player, key, milliseconds)
	local id = player:getGuid()
	cooldowns[id] = cooldowns[id] or {}
	local now = systemTime()
	local readyAt = cooldowns[id][key] or 0
	if now < readyAt then
		return false
	end
	cooldowns[id][key] = now + milliseconds
	return true
end

function Jobs.clearPlayer(player)
	cooldowns[player:getGuid()] = nil
end

-- JSON encoding (the server has no JSON library) -----------------------------------------------

local function encodeString(value)
	return '"' .. value:gsub('[%c"\\]', function(c)
		local map = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }
		return map[c] or string.format("\\u%04x", c:byte())
	end) .. '"'
end

local function isArray(value)
	if next(value) == nil then
		return true
	end
	local count = 0
	for key in pairs(value) do
		if type(key) ~= "number" or key < 1 or key ~= math.floor(key) then
			return false
		end
		count = count + 1
	end
	return count == #value
end

local function encode(value)
	local valueType = type(value)
	if valueType == "string" then
		return encodeString(value)
	elseif valueType == "number" then
		if value ~= value or value == math.huge or value == -math.huge then
			return "0"
		end
		if value == math.floor(value) then
			return string.format("%d", value)
		end
		return string.format("%.4f", value)
	elseif valueType == "boolean" then
		return value and "true" or "false"
	elseif valueType == "table" then
		local parts = {}
		if isArray(value) then
			for _, item in ipairs(value) do
				parts[#parts + 1] = encode(item)
			end
			return "[" .. table.concat(parts, ",") .. "]"
		end
		for key, item in pairs(value) do
			parts[#parts + 1] = encodeString(tostring(key)) .. ":" .. encode(item)
		end
		return "{" .. table.concat(parts, ",") .. "}"
	end
	return "null"
end

Jobs.encodeJson = encode

-- Sends a table as JSON to OTClient, split into S/P/E chunks like OTClient's sendExtendedJSONOpcode.
function Jobs.send(player, data)
	if not player:isUsingOtClient() then
		return
	end
	local buffer = encode(data)
	if #buffer <= CHUNK_SIZE then
		player:sendExtendedOpcode(Jobs.OPCODE, buffer)
		return
	end
	local chunks = {}
	for i = 1, #buffer, CHUNK_SIZE do
		chunks[#chunks + 1] = buffer:sub(i, i + CHUNK_SIZE - 1)
	end
	for index, chunk in ipairs(chunks) do
		local prefix = index == 1 and "S" or (index == #chunks and "E" or "P")
		player:sendExtendedOpcode(Jobs.OPCODE, prefix .. chunk)
	end
end

-- Job list for the client.
function Jobs.describeJobs(player)
	local list = {}
	for _, job in ipairs(Jobs.LIST) do
		local xp = Jobs.getXp(player, job.id)
		local level = Jobs.levelFromXp(xp)
		local perks = {}
		for _, perk in ipairs(job.perks or {}) do
			perks[#perks + 1] = { level = perk.level, text = perk.text, active = perk.level <= level }
		end
		list[#list + 1] = {
			id = job.id,
			name = job.name,
			kind = job.kind,
			description = job.description,
			icon = job.icon or 0,
			level = level,
			maxLevel = Jobs.CONFIG.maxLevel,
			xp = xp,
			levelXp = Jobs.xpForLevel(level),
			nextXp = level < Jobs.CONFIG.maxLevel and Jobs.xpForLevel(level + 1) or xp,
			perks = perks,
		}
	end
	return list
end

function Jobs.sendJobs(player)
	Jobs.send(player, { action = "jobs", jobs = Jobs.describeJobs(player) })
end

function Jobs.sendResult(player, ok, message)
	Jobs.send(player, { action = "result", ok = ok, message = message })
	player:sendTextMessage(ok and MESSAGE_EVENT_ADVANCE or MESSAGE_FAILURE, message)
end

-- Plain-text summary for players without OTClient (!jobs).
function Jobs.textSummary(player)
	local lines = { "Your jobs:" }
	for _, entry in ipairs(Jobs.describeJobs(player)) do
		local progress = entry.level >= entry.maxLevel and "max" or string.format("%d/%d xp", entry.xp - entry.levelXp, entry.nextXp - entry.levelXp)
		lines[#lines + 1] = string.format("%s: level %d (%s)", entry.name, entry.level, progress)
	end
	return table.concat(lines, "\n")
end
