-- World map helpers for the Canary fork:
--   * loads the fully revealed minimap generated from the server map (/data/minimap.otmm)
--   * marks temples, depots, banks, boats, shops and crafting stations (/data/map_markers.json)
--   * a search window (Ctrl+Shift+M) to find a place, show it on the big map or auto-walk there
--   * a taller, drag-resizable HUD minimap and a wider zoom range
--
-- Both data files come from tools/minimap/generate_minimap.py in the server repository.

local MARKERS_FILE = '/data/map_markers.json'
local MINIMAP_FILE = '/data/minimap.otmm'
local SETTINGS_KEY = 'MapMarkers'
local MAX_RESULTS = 200
local WALK_RANGE = 250 -- same limit as the minimap's own click-to-walk

-- Marker categories. icon = /images/game/minimap/flag<icon>.png (also the big map's filter buttons).
local CATEGORIES = {
	{ id = 'temple', label = 'Temples', icon = 5, default = true, types = { temple = true } },
	{ id = 'depot', label = 'Depots', icon = 10, default = true, types = { depot = true } },
	{ id = 'bank', label = 'Banks', icon = 13, default = true, types = { bank = true } },
	{ id = 'boat', label = 'Boats', icon = 9, default = true, types = { boat = true } },
	{ id = 'shop', label = 'Shops', icon = 11, default = false, types = { shop = true } },
	{ id = 'station', label = 'Stations', icon = 8, default = false, types = { anvil = true, forge = true, oven = true, loom = true, altar = true } },
}

local MINIMAP_HEIGHT_MIN = 111
local MINIMAP_HEIGHT_MAX = 420

local markers = {}
local settings = { enabled = {}, minimapHeight = MINIMAP_HEIGHT_MIN }
local markersWindow
local markersButton
local grip
local selectedMarker

local function categoryOf(marker)
	for _, category in ipairs(CATEGORIES) do
		if category.types[marker.type] then
			return category
		end
	end
end

local function loadSettings()
	local node = g_settings.getNode(SETTINGS_KEY) or {}
	settings.enabled = {}
	for _, category in ipairs(CATEGORIES) do
		local saved = node.enabled and node.enabled[category.id]
		if saved == nil then
			settings.enabled[category.id] = category.default
		else
			settings.enabled[category.id] = saved == true or saved == 'true'
		end
	end
	settings.minimapHeight = tonumber(node.minimapHeight) or MINIMAP_HEIGHT_MIN
end

local function saveSettings()
	g_settings.setNode(SETTINGS_KEY, { enabled = settings.enabled, minimapHeight = settings.minimapHeight })
end

local function loadMarkers()
	markers = {}
	if not g_resources.fileExists(MARKERS_FILE) then
		g_logger.warning('[game_mapmarkers] ' .. MARKERS_FILE .. ' not found; run tools/minimap/generate_minimap.py')
		return
	end
	local ok, data = pcall(function()
		return json.decode(g_resources.readFileContents(MARKERS_FILE))
	end)
	if not ok or type(data) ~= 'table' then
		g_logger.error('[game_mapmarkers] could not read ' .. MARKERS_FILE)
		return
	end
	for _, marker in ipairs(data) do
		marker.category = categoryOf(marker)
		marker.pos = { x = marker.x, y = marker.y, z = marker.z }
		if marker.category then
			table.insert(markers, marker)
		end
	end
	table.sort(markers, function(a, b)
		return a.name:lower() < b.name:lower()
	end)
end

local function getMinimap()
	return modules.game_minimap and modules.game_minimap.getMiniMapUi and modules.game_minimap.getMiniMapUi()
end

-- Minimap flags -----------------------------------------------------------------------------------

local function removeMarkerFlags(minimap)
	local ours = {}
	for _, flag in pairs(minimap.flags or {}) do
		if flag.mapMarker then
			table.insert(ours, flag)
		end
	end
	for _, flag in ipairs(ours) do
		flag:destroy()
	end
end

local function applyMarkerFlags()
	local minimap = getMinimap()
	if not minimap then
		return
	end
	removeMarkerFlags(minimap)
	for _, marker in ipairs(markers) do
		if settings.enabled[marker.category.id] then
			local before = #minimap.flags
			minimap:addFlag(marker.pos, marker.category.icon, marker.name, true)
			local flag = minimap.flags[#minimap.flags]
			if #minimap.flags > before and flag then
				flag.mapMarker = true
			end
		end
	end
end

-- HUD minimap size ----------------------------------------------------------------------------------

local function applyMinimapHeight()
	local minimap = getMinimap()
	if not minimap then
		return
	end
	local border = minimap:getParent()
	local panel = border and border:getParent()
	if not border or not panel then
		return
	end
	local height = math.max(MINIMAP_HEIGHT_MIN, math.min(MINIMAP_HEIGHT_MAX, settings.minimapHeight))
	border:setHeight(height)
	panel:setHeight(height + 5)
	panel.panelHeight = height + 5
end

local function createGrip()
	local minimap = getMinimap()
	if grip or not minimap then
		return
	end
	local border = minimap:getParent()
	grip = g_ui.createWidget('MinimapResizeGrip', border:getParent())
	grip:addAnchor(AnchorLeft, border:getId(), AnchorLeft)
	grip:addAnchor(AnchorRight, border:getId(), AnchorRight)
	grip:addAnchor(AnchorBottom, border:getId(), AnchorBottom) -- inside the bottom edge of the map
	grip.onDragEnter = function(widget, pos)
		widget.startY = pos.y
		widget.startHeight = border:getHeight()
		return true
	end
	grip.onDragMove = function(widget, pos)
		settings.minimapHeight = math.max(MINIMAP_HEIGHT_MIN, math.min(MINIMAP_HEIGHT_MAX, widget.startHeight + pos.y - widget.startY))
		applyMinimapHeight()
		return true
	end
	grip.onDragLeave = function()
		saveSettings()
		return true
	end
end

local function widenZoom()
	local minimap = getMinimap()
	if minimap and minimap.setMixZoom then
		minimap:setMixZoom(-6) -- the binding really is spelled "setMixZoom"
		minimap:setMaxZoom(6)
	end
end

-- Search window -------------------------------------------------------------------------------------

local function distanceText(marker)
	local player = g_game.getLocalPlayer()
	if not player then
		return ''
	end
	local pos = player:getPosition()
	if pos.z ~= marker.z then
		return string.format('floor %d', marker.z)
	end
	return string.format('%d sqm', math.max(math.abs(pos.x - marker.x), math.abs(pos.y - marker.y)))
end

local function updateButtons()
	local hasSelection = selectedMarker ~= nil
	markersWindow.showButton:setEnabled(hasSelection)
	markersWindow.walkButton:setEnabled(hasSelection)
end

local function fillResults()
	local list = markersWindow.resultList
	list:destroyChildren()
	selectedMarker = nil
	local query = markersWindow.searchText:getText():lower()
	local count = 0
	for _, marker in ipairs(markers) do
		local category = marker.category
		if markersWindow.filters[category.id]:isChecked() and (query == '' or marker.name:lower():find(query, 1, true)) then
			count = count + 1
			if count > MAX_RESULTS then
				break
			end
			local row = g_ui.createWidget('MarkerRow', list)
			row.marker = marker
			row.icon:setImageSource('/images/game/minimap/flag' .. category.icon)
			row.name:setText(marker.name)
			row.detail:setText(string.format('%d, %d, %d  -  %s', marker.x, marker.y, marker.z, distanceText(marker)))
		end
	end
	markersWindow.countLabel:setText(count > MAX_RESULTS and string.format('Showing the first %d results', MAX_RESULTS) or string.format('%d results', count))
	updateButtons()
end

local function showOnMap(marker)
	local minimap = getMinimap()
	if not minimap or not marker then
		return
	end
	if not minimap.fullMapView and modules.game_minimap.fullscreen then
		modules.game_minimap.fullscreen()
	end
	minimap:setCameraPosition(marker.pos)
end

local function walkTo(marker)
	local player = g_game.getLocalPlayer()
	if not player or not marker then
		return
	end
	if Position.distance(player:getPosition(), marker.pos) > WALK_RANGE then
		modules.game_textmessage.displayStatusMessage(tr('Destination is out of range.'))
		return
	end
	player:autoWalk(marker.pos)
end

function toggleWindow()
	if markersWindow:isVisible() then
		markersWindow:hide()
		if markersButton then
			markersButton:setOn(false)
		end
		return
	end
	fillResults()
	markersWindow:show()
	markersWindow:raise()
	markersWindow:focus()
	markersWindow.searchText:focus()
	if markersButton then
		markersButton:setOn(true)
	end
end

local function buildFilters()
	markersWindow.filters = {}
	local panel = markersWindow.filterPanel
	for _, category in ipairs(CATEGORIES) do
		local box = g_ui.createWidget('MarkerFilter', panel)
		box:setText(category.label)
		box:setChecked(settings.enabled[category.id])
		box.onCheckChange = function(widget, checked)
			settings.enabled[category.id] = checked
			saveSettings()
			applyMarkerFlags()
			fillResults()
		end
		markersWindow.filters[category.id] = box
	end
end

-- Lifecycle -------------------------------------------------------------------------------------

local function online()
	if not markersButton then
		markersButton = modules.game_mainpanel.addToggleButton('mapMarkersButton', tr('Find places') .. ' (Ctrl+Shift+M)', '/images/options/button_questlog_tracker', toggleWindow, false, 11)
		markersButton:setOn(false)
	end
	-- After game_minimap has loaded the player's own explored map, lay the full world map over it.
	scheduleEvent(function()
		if g_game.isOnline() and g_resources.fileExists(MINIMAP_FILE) then
			g_minimap.loadOtmm(MINIMAP_FILE)
		end
		widenZoom()
		createGrip()
		applyMinimapHeight()
		applyMarkerFlags()
	end, 200)
end

local function offline()
	markersWindow:hide()
	if markersButton then
		markersButton:setOn(false)
	end
end

function init()
	loadSettings()
	loadMarkers()

	markersWindow = g_ui.displayUI('game_mapmarkers')
	markersWindow:hide()
	buildFilters()

	markersWindow.closeButton.onClick = toggleWindow
	markersWindow.onEscape = toggleWindow
	markersWindow.searchText.onTextChange = fillResults
	markersWindow.resultList.onChildFocusChange = function(_, focused)
		selectedMarker = focused and focused.marker or nil
		updateButtons()
	end
	markersWindow.showButton.onClick = function()
		showOnMap(selectedMarker)
	end
	markersWindow.walkButton.onClick = function()
		walkTo(selectedMarker)
	end

	connect(g_game, { onGameStart = online, onGameEnd = offline })
	g_keyboard.bindKeyDown('Ctrl+Shift+M', toggleWindow)

	if g_game.isOnline() then
		online()
	end
end

function terminate()
	g_keyboard.unbindKeyDown('Ctrl+Shift+M', toggleWindow)
	disconnect(g_game, { onGameStart = online, onGameEnd = offline })
	local minimap = getMinimap()
	if minimap then
		removeMarkerFlags(minimap)
	end
	if grip then
		grip:destroy()
		grip = nil
	end
	if markersButton then
		markersButton:destroy()
		markersButton = nil
	end
	markersWindow:destroy()
end
