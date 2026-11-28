-- Jobs and crafting windows for the Canary jobs system (data/libs/systems/jobs on the server).
--
-- Extended opcode 201:
--   client -> server: "sync" | "craft:open" | "craft:<recipeId>:<amount>"
--   server -> client: JSON { action = "jobs" | "crafting" | "result", ... }

local OPCODE = 201

local COLOR_READY = '#44AD25'
local COLOR_MISSING = '#C0C0C0'
local COLOR_LOCKED = '#D33C3C'
local COLOR_PERK_ACTIVE = '#44AD25'
local COLOR_PERK_LOCKED = '#8F8F8F'

local jobsWindow
local craftingWindow
local jobsButton

local jobs = {}
local jobLevels = {}
local selectedJobId

local crafting = { recipes = {}, stations = {}, atStation = false }
local selectedRecipeId
local filterJob = 'all'
local filling = false

local function send(message)
	local protocol = g_game.getProtocolGame()
	if protocol then
		protocol:sendExtendedOpcode(OPCODE, message)
	end
end

-- Jobs window -----------------------------------------------------------------------------------

local function percentOf(job)
	if job.level >= job.maxLevel or job.nextXp <= job.levelXp then
		return 100
	end
	return math.floor((job.xp - job.levelXp) * 100 / (job.nextXp - job.levelXp))
end

local function findJob(jobId)
	for _, job in ipairs(jobs) do
		if job.id == jobId then
			return job
		end
	end
end

local function showJobDetails(job)
	if not job then
		return
	end
	jobsWindow.jobIcon:setItemId(job.icon)
	jobsWindow.jobName:setText(job.name)
	if job.level >= job.maxLevel then
		jobsWindow.jobLevel:setText(string.format('Level %d (max)', job.level))
	else
		jobsWindow.jobLevel:setText(string.format('Level %d  -  %d / %d xp to level %d', job.level, job.xp - job.levelXp, job.nextXp - job.levelXp, job.level + 1))
	end
	jobsWindow.jobDescription:setText(job.description)
	jobsWindow.jobProgress:setPercent(percentOf(job))

	local perkList = jobsWindow.perkList
	perkList:destroyChildren()
	for _, perk in ipairs(job.perks) do
		local row = g_ui.createWidget('PerkRow', perkList)
		row:setText(string.format('Level %d: %s', perk.level, perk.text))
		row:setColor(perk.active and COLOR_PERK_ACTIVE or COLOR_PERK_LOCKED)
	end
end

local function fillJobs()
	local list = jobsWindow.jobList
	list:destroyChildren()
	local focus
	for _, job in ipairs(jobs) do
		local row = g_ui.createWidget('JobRow', list)
		row.jobId = job.id
		row.icon:setItemId(job.icon)
		row.name:setText(job.name)
		row.level:setText(string.format('Lv %d', job.level))
		row.progress:setPercent(percentOf(job))
		row:setTooltip(job.description)
		if job.id == selectedJobId or not focus then
			focus = row
		end
	end
	if focus then
		list:focusChild(focus, KeyboardFocusReason)
		showJobDetails(findJob(focus.jobId))
	end
end

-- Crafting window --------------------------------------------------------------------------------

local function findRecipe(recipeId)
	for _, recipe in ipairs(crafting.recipes) do
		if recipe.id == recipeId then
			return recipe
		end
	end
end

local function recipeColor(recipe)
	if (jobLevels[recipe.job] or 1) < recipe.level then
		return COLOR_LOCKED
	end
	return recipe.canCraft and COLOR_READY or COLOR_MISSING
end

local function showRecipeDetails(recipe)
	local window = craftingWindow
	if not recipe then
		window.productIcon:setItemId(0)
		window.productName:setText('')
		window.productJob:setText('')
		window.recipeInfo:setText('Select a recipe.')
		window.materialList:destroyChildren()
		window.craftButton:setEnabled(false)
		return
	end

	window.productIcon:setItemId(recipe.itemId)
	window.productIcon:setItemCount(recipe.count)
	window.productName:setText(recipe.count > 1 and string.format('%dx %s', recipe.count, recipe.name) or recipe.name)
	local jobLevel = jobLevels[recipe.job] or 1
	window.productJob:setText(string.format('%s level %d (yours: %d)', recipe.jobName, recipe.level, jobLevel))
	window.productJob:setColor(jobLevel >= recipe.level and '#C0C0C0' or COLOR_LOCKED)

	local info = {
		string.format('Success chance: %d%%', recipe.chance),
		string.format('Experience: %d', recipe.xp),
		string.format('Station: %s%s', recipe.station, recipe.atStation and '' or ' (not nearby)'),
	}
	if recipe.mana > 0 then
		table.insert(info, 3, string.format('Mana: %d', recipe.mana))
	end
	window.recipeInfo:setText(table.concat(info, '\n'))

	local materialList = window.materialList
	materialList:destroyChildren()
	for _, material in ipairs(recipe.materials) do
		local row = g_ui.createWidget('MaterialRow', materialList)
		row.icon:setItemId(material.itemId)
		row.icon:setItemCount(material.count)
		row.text:setText(string.format('%s  %d / %d', material.name, material.have, material.count))
		row.text:setColor(material.have >= material.count and COLOR_READY or COLOR_LOCKED)
	end

	window.craftButton:setEnabled(recipe.canCraft)
end

local function recipeVisible(recipe)
	if filterJob ~= 'all' and recipe.job ~= filterJob then
		return false
	end
	if craftingWindow.craftableOnly:isChecked() and not recipe.canCraft then
		return false
	end
	return true
end

local function fillRecipes()
	local list = craftingWindow.recipeList
	list:destroyChildren()
	local focus
	for _, recipe in ipairs(crafting.recipes) do
		if recipeVisible(recipe) then
			local row = g_ui.createWidget('RecipeRow', list)
			row.recipeId = recipe.id
			row.icon:setItemId(recipe.itemId)
			row.icon:setItemCount(recipe.count)
			row.name:setText(recipe.count > 1 and string.format('%dx %s', recipe.count, recipe.name) or recipe.name)
			row.name:setColor(recipeColor(recipe))
			row.detail:setText(string.format('%s Lv %d', recipe.jobName, recipe.level))
			if recipe.id == selectedRecipeId or not focus then
				focus = row
			end
		end
	end
	if focus then
		list:focusChild(focus, KeyboardFocusReason)
		selectedRecipeId = focus.recipeId
		showRecipeDetails(findRecipe(focus.recipeId))
	else
		showRecipeDetails(nil)
	end
end

local function fillJobFilter()
	local combo = craftingWindow.jobFilter
	filling = true
	combo:clearOptions()
	combo:addOption('All crafts', 'all')
	local seen = {}
	for _, recipe in ipairs(crafting.recipes) do
		if not seen[recipe.job] then
			seen[recipe.job] = true
			combo:addOption(recipe.jobName, recipe.job)
		end
	end
	combo:setCurrentOptionByData(filterJob, true)
	filling = false
end

local function updateStationLabel()
	if crafting.atStation then
		craftingWindow.stationLabel:setText('Nearby stations: ' .. table.concat(crafting.stations, ', '))
	else
		craftingWindow.stationLabel:setText('No crafting station nearby. Stand next to one and press Refresh.')
	end
end

-- Server messages --------------------------------------------------------------------------------

local function onJobs(data)
	jobs = data.jobs or {}
	jobLevels = {}
	for _, job in ipairs(jobs) do
		jobLevels[job.id] = job.level
	end
	if jobsWindow:isVisible() then
		fillJobs()
	end
end

local function onCrafting(data)
	local firstFill = #crafting.recipes == 0
	crafting.recipes = data.recipes or {}
	crafting.stations = data.stations or {}
	crafting.atStation = data.atStation == true
	if firstFill then
		fillJobFilter()
	end
	updateStationLabel()
	if data.open then
		craftingWindow.resultLabel:setText('')
		craftingWindow:show()
		craftingWindow:raise()
		craftingWindow:focus()
	end
	if craftingWindow:isVisible() then
		fillRecipes()
	end
end

local function onResult(data)
	craftingWindow.resultLabel:setText(data.message or '')
	craftingWindow.resultLabel:setColor(data.ok and COLOR_READY or COLOR_LOCKED)
end

local function onJobsData(protocol, opcode, data)
	if type(data) ~= 'table' then
		return
	end
	if data.action == 'jobs' then
		onJobs(data)
	elseif data.action == 'crafting' then
		onCrafting(data)
	elseif data.action == 'result' then
		onResult(data)
	end
end

-- Toggles -------------------------------------------------------------------------------------

function toggleJobs()
	if jobsWindow:isVisible() then
		jobsWindow:hide()
		if jobsButton then
			jobsButton:setOn(false)
		end
		return
	end
	fillJobs()
	jobsWindow:show()
	jobsWindow:raise()
	jobsWindow:focus()
	if jobsButton then
		jobsButton:setOn(true)
	end
	send('sync')
end

function openCrafting()
	send('craft:open')
end

local function closeJobs()
	jobsWindow:hide()
	if jobsButton then
		jobsButton:setOn(false)
	end
end

local function online()
	if not jobsButton then
		jobsButton = modules.game_mainpanel.addToggleButton('jobsButton', tr('Jobs') .. ' (Ctrl+J)', '/images/options/button_taskboard', toggleJobs, false, 10)
		jobsButton:setOn(false)
	end
	crafting.recipes = {}
	send('sync')
end

local function offline()
	jobsWindow:hide()
	craftingWindow:hide()
	jobs = {}
	crafting = { recipes = {}, stations = {}, atStation = false }
	if jobsButton then
		jobsButton:setOn(false)
	end
end

function init()
	jobsWindow = g_ui.displayUI('game_jobs')
	jobsWindow:hide()
	craftingWindow = g_ui.displayUI('game_crafting')
	craftingWindow:hide()

	jobsWindow.closeButton.onClick = closeJobs
	jobsWindow.onEscape = closeJobs
	jobsWindow.craftingButton.onClick = openCrafting
	jobsWindow.jobList.onChildFocusChange = function(_, focused)
		if focused and focused.jobId then
			selectedJobId = focused.jobId
			showJobDetails(findJob(focused.jobId))
		end
	end

	craftingWindow.closeButton.onClick = function()
		craftingWindow:hide()
	end
	craftingWindow.onEscape = function()
		craftingWindow:hide()
	end
	craftingWindow.refreshButton.onClick = openCrafting
	craftingWindow.jobsButton.onClick = toggleJobs
	craftingWindow.recipeList.onChildFocusChange = function(_, focused)
		if focused and focused.recipeId then
			selectedRecipeId = focused.recipeId
			showRecipeDetails(findRecipe(focused.recipeId))
		end
	end
	craftingWindow.jobFilter.onOptionChange = function(combo, text, data)
		if filling then
			return
		end
		filterJob = data or 'all'
		fillRecipes()
	end
	craftingWindow.craftableOnly.onCheckChange = function()
		fillRecipes()
	end
	craftingWindow.craftButton.onClick = function()
		if not selectedRecipeId then
			return
		end
		local amount = craftingWindow.amount:getValue() or 1
		send(string.format('craft:%s:%d', selectedRecipeId, amount))
	end

	ProtocolGame.registerExtendedJSONOpcode(OPCODE, onJobsData)
	connect(g_game, { onGameStart = online, onGameEnd = offline })
	g_keyboard.bindKeyDown('Ctrl+J', toggleJobs)

	if g_game.isOnline() then
		online()
	end
end

function terminate()
	g_keyboard.unbindKeyDown('Ctrl+J', toggleJobs)
	disconnect(g_game, { onGameStart = online, onGameEnd = offline })
	ProtocolGame.unregisterExtendedJSONOpcode(OPCODE)
	if jobsButton then
		jobsButton:destroy()
		jobsButton = nil
	end
	jobsWindow:destroy()
	craftingWindow:destroy()
end
