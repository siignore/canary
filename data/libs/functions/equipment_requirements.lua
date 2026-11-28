-- Equipment requirements for classless mode.
--
--   * Armor (anything that is not a weapon, including shields, spellbooks and quivers)
--     requires an ATTRIBUTE, picked from the vocations the item was made for:
--     knight gear -> strength, paladin gear -> dexterity, sorcerer/druid gear -> intelligence.
--   * Weapons require PROFICIENCY in their weapon family (sword, axe, club, distance, fist);
--     wands and rods require magic level.
--
-- Only active when classlessMode = true in config.lua. Enforced through the playerOnEquipCheck
-- callback (data/scripts/eventcallbacks/player/on_equip_requirements.lua) and listed when a
-- player looks at the item.
--
-- TUNING: everything below CONFIG is meant to be edited. Numbers are placeholders, balance later.
-- After editing, restart the server (or /reload libs).

EquipmentRequirements = {}

local CONFIG = {
	-- Attribute required by armor, by the item's vocation family.
	armorAttribute = {
		knight = "strength",
		paladin = "dexterity",
		sorcerer = "intelligence",
		druid = "intelligence",
		monk = "dexterity",
	},

	-- Items made for several families (e.g. knights and paladins):
	-- "any" = meeting one of the attributes is enough, "all" = every attribute is required.
	multiFamilyMode = "any",

	-- Attribute needed for armor, from the item's level requirement (1 attribute point per level).
	armorFormula = function(itemLevel)
		return math.ceil(itemLevel * 0.4)
	end,

	-- Proficiency needed for weapons. Uses the item's level requirement when it has one,
	-- otherwise its attack value, so common weapons (sabre, giant sword...) also scale.
	-- Proficiencies start at 10, so anything at or below 10 counts as "no requirement".
	weaponFormula = function(itemLevel, attack)
		if itemLevel > 0 then
			return 10 + math.floor(itemLevel * 0.5)
		end
		return 10 + math.max(0, attack - 25)
	end,

	-- Magic level needed for wands and rods, from the item's level requirement.
	magicFormula = function(itemLevel)
		return math.floor(itemLevel / 8)
	end,

	-- Per-item overrides, by item id. Replaces the formulas entirely for that item.
	--   [3357] = { strength = 25 },               -- plate armor needs 25 strength
	--   [7774] = { sword = 40 },                  -- jagged sword needs sword proficiency 40
	--   [3074] = { magic = 2 },                   -- wand of vortex needs magic level 2
	--   [3381] = { strength = 30, constitution = 10 }, -- several requirements, all needed
	--   [3350] = false,                           -- bow has no requirement at all
	-- Keys: strength, dexterity, constitution, intelligence, wisdom, charisma,
	--       fist, club, sword, axe, distance, shielding, fishing, magic.
	overrides = {},
}

-- Proficiencies (skills) every character starts with.
local BASE_PROFICIENCY = 10

-- Weapon family -> proficiency key.
local WEAPON_PROFICIENCY = {
	[WEAPON_SWORD] = "sword",
	[WEAPON_AXE] = "axe",
	[WEAPON_CLUB] = "club",
	[WEAPON_DISTANCE] = "distance",
	[WEAPON_MISSILE] = "distance",
	[WEAPON_FIST] = "fist",
	[WEAPON_WAND] = "magic",
}

local PROFICIENCY_SKILL = {
	fist = SKILL_FIST,
	club = SKILL_CLUB,
	sword = SKILL_SWORD,
	axe = SKILL_AXE,
	distance = SKILL_DISTANCE,
	shielding = SKILL_SHIELD,
	fishing = SKILL_FISHING,
}

local LABELS = {
	strength = "Strength",
	dexterity = "Dexterity",
	constitution = "Constitution",
	intelligence = "Intelligence",
	wisdom = "Wisdom",
	charisma = "Charisma",
	fist = "Fist Proficiency",
	club = "Club Proficiency",
	sword = "Sword Proficiency",
	axe = "Axe Proficiency",
	distance = "Distance Proficiency",
	shielding = "Shielding Proficiency",
	fishing = "Fishing Proficiency",
	magic = "Magic Level",
}

-- Stable display order.
local ORDER = { "strength", "dexterity", "constitution", "intelligence", "wisdom", "charisma", "fist", "club", "sword", "axe", "distance", "shielding", "fishing", "magic" }

local cache = {}

function EquipmentRequirements.isEnabled()
	return configManager.getBoolean(configKeys.CLASSLESS_MODE)
end

-- Families (knight, paladin, ...) named in the item's vocation text, e.g. "knights and paladins".
local function vocationFamilies(itemType)
	local text = (itemType:getVocationString() or ""):lower()
	local families = {}
	for family in pairs(CONFIG.armorAttribute) do
		if text:find(family, 1, true) then
			families[#families + 1] = family
		end
	end
	table.sort(families)
	return families
end

-- Builds { mode = "all" | "any", list = { { key = "strength", value = 20 }, ... } } or nil.
local function compute(itemType)
	local override = CONFIG.overrides[itemType:getId()]
	if override == false then
		return nil
	end
	if type(override) == "table" then
		local list = {}
		for _, key in ipairs(ORDER) do
			if override[key] and override[key] > 0 then
				list[#list + 1] = { key = key, value = override[key] }
			end
		end
		return #list > 0 and { mode = "all", list = list } or nil
	end

	local level = itemType:getRequiredLevel() or 0
	local weaponType = itemType:getWeaponType()
	local proficiency = WEAPON_PROFICIENCY[weaponType]

	if proficiency == "magic" then
		local value = CONFIG.magicFormula(level)
		return value > 0 and { mode = "all", list = { { key = "magic", value = value } } } or nil
	elseif proficiency then
		local value = CONFIG.weaponFormula(level, itemType:getAttack() or 0)
		return value > BASE_PROFICIENCY and { mode = "all", list = { { key = proficiency, value = value } } } or nil
	elseif weaponType == WEAPON_AMMO then
		return nil
	end

	-- Armor: attribute(s) from the vocation families the item was made for.
	local value = CONFIG.armorFormula(level)
	if value <= 0 then
		return nil
	end
	local seen, list = {}, {}
	for _, family in ipairs(vocationFamilies(itemType)) do
		local attribute = CONFIG.armorAttribute[family]
		if not seen[attribute] then
			seen[attribute] = true
			list[#list + 1] = { key = attribute, value = value }
		end
	end
	if #list == 0 then
		return nil
	end
	return { mode = CONFIG.multiFamilyMode == "all" and "all" or "any", list = list }
end

-- Returns the requirement set for an item type (cached), or nil when it has none.
function EquipmentRequirements.get(itemType)
	local id = itemType:getId()
	local entry = cache[id]
	if entry == nil then
		entry = compute(itemType) or false
		cache[id] = entry
	end
	return entry or nil
end

local function playerValue(player, key)
	if key == "magic" then
		return player:getBaseMagicLevel()
	end
	local skill = PROFICIENCY_SKILL[key]
	if skill then
		return player:getSkillLevel(skill)
	end
	return player:getStat(key)
end

-- True when the player may equip the item type.
function EquipmentRequirements.check(player, itemType)
	if not EquipmentRequirements.isEnabled() then
		return true
	end
	local requirement = EquipmentRequirements.get(itemType)
	if not requirement then
		return true
	end
	local anyMet = false
	for _, entry in ipairs(requirement.list) do
		local met = playerValue(player, entry.key) >= entry.value
		if requirement.mode == "all" and not met then
			return false
		end
		anyMet = anyMet or met
	end
	return requirement.mode == "all" or anyMet
end

-- Look text, e.g. "Requires: Strength 20 (you have 12)". Empty string when nothing is required.
function EquipmentRequirements.describe(player, itemType)
	if not EquipmentRequirements.isEnabled() then
		return ""
	end
	local requirement = EquipmentRequirements.get(itemType)
	if not requirement then
		return ""
	end
	local parts = {}
	for _, entry in ipairs(requirement.list) do
		parts[#parts + 1] = string.format("%s %d (you have %d)", LABELS[entry.key], entry.value, playerValue(player, entry.key))
	end
	local joiner = requirement.mode == "any" and " or " or ", "
	return "Requires: " .. table.concat(parts, joiner) .. "."
end

-- Forget cached requirements (call after changing CONFIG at runtime).
function EquipmentRequirements.clearCache()
	cache = {}
end
