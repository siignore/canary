-- Character attributes for the Canary player stat system, shown inside the Skills window:
--   * attributes + unspent points right below Fishing (separated by a divider)
--   * "Attribute Bonuses" (the effect of each attribute) at the bottom of the window
--
-- Talks to data/scripts/creaturescripts/player/stats_panel.lua over extended opcode 200:
--   server -> client: "points=<n>;<stat>=<n>;...;fx_<stat>=<label>|<value>;..."
--   client -> server: "get" | "add:<stat>:<amount>"

local OPCODE = 200

-- bonus: default label of the attribute's effect, shown until the server sends its own.
local STATS = {
	{ id = 'strength', label = 'Strength', bonus = 'Melee Damage' },
	{ id = 'dexterity', label = 'Dexterity', bonus = 'Attack Speed' },
	{ id = 'constitution', label = 'Constitution', bonus = 'Max Health' },
	{ id = 'intelligence', label = 'Intelligence', bonus = 'Magic Level' },
	{ id = 'wisdom', label = 'Wisdom', bonus = 'Max Mana' },
	{ id = 'charisma', label = 'Charisma', bonus = 'NPC Prices' },
}

-- Widget below which the attributes are inserted (the Fishing row in game_skills/skills.otui).
-- Row styles (game_stats.otui) mirror SmallSkillButton/SkillNameLabel and use margin-bottom only,
-- because game_skills.updateHeight() sums each child's height + margin-bottom.
local ANCHOR_ID = 'skillId6'

-- Space reserved to the left of the + button (14px button + 4px gap) when it is visible.
local ADD_BUTTON_SPACE = 18

local widgets = {} -- every widget we injected, for cleanup
local rows = {}
local bonusRows = {}
local pointsRow = nil

local BONUS_ACTIVE_COLOR = '#44AD25'
local BONUS_INACTIVE_COLOR = '#C0C0C0'
local current = { points = 0, values = {}, effects = {} }

local function send(message)
	local protocol = g_game.getProtocolGame()
	if protocol then
		protocol:sendExtendedOpcode(OPCODE, message)
	end
end

local function parse(buffer)
	local data = { points = 0, values = {}, effects = {} }
	for key, value in buffer:gmatch('([^=;]+)=([^;]*)') do
		if key == 'points' then
			data.points = tonumber(value) or 0
		elseif key:sub(1, 3) == 'fx_' then
			local label, text = value:match('^([^|]*)|(.*)$')
			data.effects[key:sub(4)] = { label = label or value, text = text or '' }
		else
			data.values[key] = tonumber(value) or 0
		end
	end
	return data
end

local function skillsModule()
	return modules.game_skills
end

local function updateSkillsHeight()
	local skills = skillsModule()
	if skills and skills.updateHeight and skills.skillsWindow then
		skills.updateHeight()
	end
end

local function refresh()
	if pointsRow then
		pointsRow:getChildById('value'):setText(tostring(current.points))
	end

	-- Only show the + buttons when there is a point to spend; the value then shifts left to make room.
	local canSpend = current.points > 0
	for _, stat in ipairs(STATS) do
		local row = rows[stat.id]
		if row then
			local value = row:getChildById('value')
			value:setText(tostring(current.values[stat.id] or 0))
			value:setMarginRight(canSpend and ADD_BUTTON_SPACE or 0)
			row:getChildById('add'):setVisible(canSpend)
			local effect = current.effects[stat.id]
			row:setTooltip(effect and (effect.label .. ' ' .. effect.text) or stat.label)
		end

		local bonusRow = bonusRows[stat.id]
		if bonusRow then
			local effect = current.effects[stat.id]
			if effect then
				bonusRow:getChildById('name'):setText(effect.label)
			end
			local text = effect and effect.text or '-'
			local valueLabel = bonusRow:getChildById('value')
			valueLabel:setText(text)
			-- Highlight bonuses that currently do something (any non-zero digit).
			valueLabel:setColor(text:find('[1-9]') and BONUS_ACTIVE_COLOR or BONUS_INACTIVE_COLOR)
		end
	end
end

local function onExtendedOpcode(protocol, opcode, buffer)
	current = parse(buffer)
	refresh()
end

local function removeRows()
	for _, widget in ipairs(widgets) do
		if not widget:isDestroyed() then
			widget:destroy()
		end
	end
	widgets = {}
	rows = {}
	bonusRows = {}
	pointsRow = nil
end

local function injectRows()
	local skills = skillsModule()
	local skillsWindow = skills and skills.skillsWindow
	if not skillsWindow then
		g_logger.warning('[game_stats] Skills window not found; attributes not shown.')
		return false
	end

	local anchor = skillsWindow:recursiveGetChildById(ANCHOR_ID)
	if not anchor then
		g_logger.warning('[game_stats] Fishing row (' .. ANCHOR_ID .. ') not found in the Skills window.')
		return false
	end

	removeRows()

	local parent = anchor:getParent()
	local index = parent:getChildIndex(anchor)

	local function insert(style, id)
		local widget = g_ui.createWidget(style)
		widget:setId(id)
		index = index + 1
		parent:insertChild(index, widget)
		widgets[#widgets + 1] = widget
		return widget
	end

	insert('AttributeSeparator', 'attributesSeparator')
	pointsRow = insert('AttributePointsRow', 'attributesPoints')

	for _, stat in ipairs(STATS) do
		local row = insert('AttributeRow', 'attribute_' .. stat.id)
		row:getChildById('name'):setText(stat.label)
		row:getChildById('add'):setTooltip(tr('Spend 1 point on %s', stat.label))
		row:getChildById('add').onClick = function()
			send('add:' .. stat.id .. ':1')
		end
		rows[stat.id] = row
	end

	-- Attribute Bonuses: appended at the very bottom of the Skills window.
	local function append(style, id)
		local widget = g_ui.createWidget(style, parent)
		widget:setId(id)
		widgets[#widgets + 1] = widget
		return widget
	end

	append('AttributeSeparator', 'attributeBonusesSeparator')
	append('AttributeBonusHeader', 'attributeBonusesHeader')
	for _, stat in ipairs(STATS) do
		local row = append('AttributeBonusRow', 'attributeBonus_' .. stat.id)
		row:getChildById('name'):setText(stat.bonus)
		row:setTooltip(tr('From %s', stat.label))
		bonusRows[stat.id] = row
	end

	refresh()
	updateSkillsHeight()
	return true
end

local function online()
	-- The server pushes stats on login; re-inject in case game_skills rebuilt its window.
	if not pointsRow or pointsRow:isDestroyed() then
		injectRows()
	end
	updateSkillsHeight()
end

local function offline()
	current = { points = 0, values = {}, effects = {} }
	refresh()
end

function init()
	g_ui.importStyle('game_stats')
	ProtocolGame.registerExtendedOpcode(OPCODE, onExtendedOpcode)
	connect(g_game, { onGameStart = online, onGameEnd = offline })

	injectRows()

	if g_game.isOnline() then
		online()
	end
end

function terminate()
	ProtocolGame.unregisterExtendedOpcode(OPCODE)
	disconnect(g_game, { onGameStart = online, onGameEnd = offline })
	removeRows()
	updateSkillsHeight()
end
