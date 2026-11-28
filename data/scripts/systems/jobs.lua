-- Jobs system: login, OTClient protocol, gathering tools, hunter kills and talkactions.
-- The engine and all tuning tables live in data/libs/systems/jobs/.

local CRAFT_REQUEST_COOLDOWN = 300 -- milliseconds between two craft requests

-- OTClient protocol ------------------------------------------------------------------------------

local jobsOpcode = CreatureEvent("JobsOpcode")

function jobsOpcode.onExtendedOpcode(player, opcode, buffer)
	if opcode ~= Jobs.OPCODE or not Jobs.isEnabled() then
		return
	end

	if buffer == "sync" then
		Jobs.sendJobs(player)
		return
	end

	if buffer == "craft:open" then
		Jobs.Crafting.sendWindow(player, true)
		return
	end

	local recipeId, amount = buffer:match("^craft:([%w%._]+):(%d+)$")
	if recipeId then
		if not Jobs.checkCooldown(player, "craft", CRAFT_REQUEST_COOLDOWN) then
			return
		end
		local ok, message = Jobs.Crafting.craft(player, recipeId, tonumber(amount))
		Jobs.sendResult(player, ok, message)
		Jobs.Crafting.sendWindow(player, false)
	end
end

jobsOpcode:register()

local jobsLogin = CreatureEvent("JobsLogin")

function jobsLogin.onLogin(player)
	player:registerEvent("JobsLogout")
	if not player:isUsingOtClient() or not Jobs.isEnabled() then
		return true
	end

	player:registerEvent("JobsOpcode")
	player:sendExtendedOpcode(0, "")

	local playerId = player:getId()
	addEvent(function()
		local onlinePlayer = Player(playerId)
		if onlinePlayer then
			Jobs.sendJobs(onlinePlayer)
		end
	end, 600)
	return true
end

jobsLogin:register()

local jobsLogout = CreatureEvent("JobsLogout")

function jobsLogout.onLogout(player)
	Jobs.clearPlayer(player)
	return true
end

jobsLogout:register()

-- Gathering tools (hatchet, axe, hoe) ---------------------------------------------------------------
-- The hatchet and axe are also weapons that smash furniture (datapack destroy.lua); this action takes
-- their registration, so it falls back to onDestroyItem when the target is not a gathering node.

local gatherTool = Action()

function gatherTool.onUse(player, item, fromPosition, target, toPosition, isHotkey)
	local jobId = Jobs.Gathering.TOOL_JOBS[item.itemid]
	if jobId and Jobs.Gathering.onUseTool(player, jobId, item, target, toPosition) then
		return true
	end
	if onDestroyItem and item.itemid ~= 3455 then
		return onDestroyItem(player, item, fromPosition, target, toPosition, isHotkey)
	end
	return false
end

gatherTool:id(3276, 3274, 3455) -- hatchet, axe, hoe
gatherTool:register()

-- Hunter ----------------------------------------------------------------------------------------

local hunterKill = EventCallback("JobsHunterOnKill")

function hunterKill.playerOnKill(player, monster)
	if player and monster then
		Jobs.Gathering.onKill(player, monster)
	end
end

hunterKill:register()

-- Talkactions -----------------------------------------------------------------------------------

local jobsTalk = TalkAction("!jobs")

function jobsTalk.onSay(player, words, param)
	if player:isUsingOtClient() then
		Jobs.sendJobs(player)
	end
	player:showTextDialog(3456, Jobs.textSummary(player))
	return true
end

jobsTalk:groupType("normal")
jobsTalk:register()

local craftTalk = TalkAction("!craft")

-- "!craft" opens the crafting window (OTClient); "!craft <recipe id>, <amount>" crafts directly.
function craftTalk.onSay(player, words, param)
	param = param:trim()
	if param == "" then
		if player:isUsingOtClient() then
			Jobs.Crafting.sendWindow(player, true)
		else
			player:sendTextMessage(MESSAGE_INFO_DESCR, "Usage: !craft <recipe id>, <amount>. Recipe ids are listed in data/libs/systems/jobs/recipes.lua.")
		end
		return true
	end
	local recipeId, amount = param:match("^([%w%._]+)%s*,?%s*(%d*)$")
	if not recipeId then
		player:sendCancelMessage("Usage: !craft <recipe id>, <amount>")
		return true
	end
	local ok, message = Jobs.Crafting.craft(player, recipeId, tonumber(amount) or 1)
	Jobs.sendResult(player, ok, message)
	return true
end

craftTalk:separator(" ")
craftTalk:groupType("normal")
craftTalk:register()

-- Startup check: every item id used by the jobs data must exist --------------------------------

local jobsValidate = GlobalEvent("JobsValidateData")

function jobsValidate.onStartup()
	local problems = 0
	local function check(itemId, where)
		if not itemId or ItemType(itemId):getId() == 0 then
			problems = problems + 1
			logger.warn("[Jobs] Unknown item id {} in {}", tostring(itemId), where)
		end
	end
	for _, recipe in ipairs(Jobs.RECIPES) do
		check(recipe.product, recipe.id)
		for _, material in ipairs(recipe.materials) do
			check(material[1], recipe.id .. " materials")
		end
		for _, key in ipairs(Jobs.Crafting.recipeStations(recipe)) do
			if not Jobs.STATIONS[key] then
				problems = problems + 1
				logger.warn("[Jobs] Unknown station '{}' in {}", key, recipe.id)
			end
		end
		if not Jobs.get(recipe.job) then
			problems = problems + 1
			logger.warn("[Jobs] Unknown job '{}' in {}", recipe.job, recipe.id)
		end
	end
	logger.info("[Jobs] {} jobs, {} recipes loaded ({} problems)", #Jobs.LIST, #Jobs.RECIPES, problems)
	return true
end

jobsValidate:register()
