-- Crafting stations and recipes. First-pass placeholder content: add recipes and rebalance freely.
--
-- A recipe:
--   job        job id from config.lua
--   level      job level required
--   product    item id crafted, count = how many one craft makes
--   materials  { { itemId, count }, ... } consumed per craft
--   station    station group (STATIONS below); defaults to the job's station list (JOB_STATIONS)
--   xp         job experience per craft (default 10 + level * 2)
--   mana       mana consumed per craft (runecrafting, enchanting)
--
-- Stations are world objects: a player must stand within 1 square of one to craft its recipes.
-- Restart the server after editing.

Jobs.STATIONS = {
	oven = { name = "Oven", ids = { 2535, 2536, 2537, 2538, 2539, 2540, 2541, 2542, 6355, 6356, 6357, 6358, 6359, 6360, 6361, 6362, 34272, 34273, 34274, 34275, 34324, 34325 } },
	forge = { name = "Forge", ids = { 35155, 35156, 35157 } },
	anvil = { name = "Anvil", ids = { 3458, 7843 } },
	loom = { name = "Loom", ids = { 32588 } },
	altar = { name = "Altar", ids = { 3515, 3516, 3517, 3518, 3523, 3524 } },
	workbench = { name = "Workbench (any table)", ids = { 2322, 2323, 2324, 2325, 2326, 2327, 2328, 2329, 2330, 2331, 2332, 2333, 2334, 2335, 2336, 2337, 2338, 2339, 2340, 2341, 11056, 13874, 13875, 13876, 13877, 13878, 13879, 13880, 13881, 13882, 13883, 13884, 13885, 13886, 13887, 13888, 13889, 13890, 13891, 13892, 13893, 13894 } },
}

-- Stations a job can use when a recipe does not name one (any of them works).
Jobs.JOB_STATIONS = {
	cook = { "oven" },
	forester = { "workbench" },
	metalsmith = { "anvil" },
	weaponsmith = { "anvil" },
	woodworker = { "workbench" },
	jeweller = { "workbench" },
	scholar = { "workbench" },
	tailor = { "loom", "workbench" },
	runecrafter = { "altar" },
	enchanter = { "altar" },
}

Jobs.RECIPES = {}
Jobs.RECIPES_BY_ID = {}

local function add(job, level, product, count, materials, options)
	options = options or {}
	local recipe = {
		id = options.id or string.format("%s.%d", job, product),
		job = job,
		level = level,
		product = product,
		count = count,
		materials = materials,
		station = options.station,
		xp = options.xp or (10 + level * 2),
		mana = options.mana or 0,
	}
	if Jobs.RECIPES_BY_ID[recipe.id] then
		logger.warn("[Jobs] Duplicate recipe id {}", recipe.id)
		return
	end
	Jobs.RECIPES[#Jobs.RECIPES + 1] = recipe
	Jobs.RECIPES_BY_ID[recipe.id] = recipe
end

-- Material ids used below (for readability).
local WOOD, PLANK, IRON_ORE, COAL, IRON, GOLD_NUGGET, GOLD_INGOT = 5901, 5295, 5880, 12600, 3110, 3040, 9058
local WOOL, YARN, CLOTH, BROWN_CLOTH, LIZARD_LEATHER, MINOTAUR_LEATHER, SPIDER_SILK = 10319, 5886, 5909, 5913, 5876, 5878, 5879
local SMALL_STONE, BLANK_RUNE = 1781, 3147
local DIAMOND, RUBY, SAPPHIRE, EMERALD, AMETHYST, TOPAZ, WHITE_PEARL, BLACK_PEARL = 3028, 3030, 3029, 3032, 3033, 9057, 3026, 3027
local ENCH_SAPPHIRE, ENCH_RUBY, ENCH_EMERALD, ENCH_AMETHYST = 675, 676, 677, 678

-- Cook ----------------------------------------------------------------------------------------
add("cook", 1, 3603, 1, { { 3605, 1 } }) -- flour <- bunch of wheat
add("cook", 1, 3604, 1, { { 3603, 1 } }) -- lump of dough <- flour
add("cook", 1, 3600, 1, { { 3604, 1 } }) -- bread <- lump of dough
add("cook", 5, 22187, 1, { { 22186, 1 } }) -- roasted meat <- raw meat
add("cook", 10, 3582, 1, { { 3577, 2 } }) -- ham <- 2 meat
add("cook", 15, 3598, 5, { { 3603, 1 }, { 3606, 1 } }) -- 5 cookies <- flour + egg
add("cook", 20, 3579, 1, { { 3578, 2 } }) -- salmon <- 2 fish (smoked fillet)

-- Forester (refining) ---------------------------------------------------------------------------
add("forester", 1, PLANK, 1, { { WOOD, 2 } }) -- wooden plank <- 2 wood

-- Metalsmith: smelting at a forge or oven, armor and shields at an anvil ------------------------
add("metalsmith", 1, IRON, 1, { { IRON_ORE, 2 }, { COAL, 1 } }, { station = "forge", id = "metalsmith.smelt.iron" })
add("metalsmith", 1, IRON, 1, { { IRON_ORE, 2 }, { COAL, 1 } }, { station = "oven", id = "metalsmith.smelt.iron.oven", xp = 8 })
add("metalsmith", 20, GOLD_INGOT, 1, { { GOLD_NUGGET, 5 }, { COAL, 1 } }, { station = "forge", id = "metalsmith.smelt.gold" })
add("metalsmith", 20, GOLD_INGOT, 1, { { GOLD_NUGGET, 5 }, { COAL, 1 } }, { station = "oven", id = "metalsmith.smelt.gold.oven", xp = 40 })
add("metalsmith", 1, 3352, 1, { { IRON, 2 } }) -- chain helmet
add("metalsmith", 3, 3558, 1, { { IRON, 3 } }) -- chain legs
add("metalsmith", 5, 3358, 1, { { IRON, 4 } }) -- chain armor
add("metalsmith", 8, 3430, 1, { { IRON, 3 }, { PLANK, 1 } }) -- copper shield
add("metalsmith", 10, 3353, 1, { { IRON, 3 } }) -- iron helmet
add("metalsmith", 15, 3409, 1, { { IRON, 5 }, { PLANK, 1 } }) -- steel shield
add("metalsmith", 20, 3351, 1, { { IRON, 4 } }) -- steel helmet
add("metalsmith", 25, 3357, 1, { { IRON, 8 } }) -- plate armor
add("metalsmith", 25, 3557, 1, { { IRON, 6 } }) -- plate legs
add("metalsmith", 30, 3410, 1, { { IRON, 6 }, { PLANK, 1 } }) -- plate shield
add("metalsmith", 35, 3554, 1, { { IRON, 5 }, { GOLD_INGOT, 1 } }) -- steel boots
add("metalsmith", 50, 3370, 1, { { IRON, 10 }, { GOLD_INGOT, 2 } }) -- knight armor
add("metalsmith", 50, 3371, 1, { { IRON, 8 }, { GOLD_INGOT, 2 } }) -- knight legs

-- Weaponsmith ---------------------------------------------------------------------------------
add("weaponsmith", 1, 3267, 1, { { IRON, 1 } }) -- dagger
add("weaponsmith", 1, 3276, 1, { { IRON, 1 }, { PLANK, 1 } }) -- hatchet
add("weaponsmith", 3, 3264, 1, { { IRON, 2 }, { PLANK, 1 } }) -- sword
add("weaponsmith", 3, 3286, 1, { { IRON, 2 }, { PLANK, 1 } }) -- mace
add("weaponsmith", 5, 3274, 1, { { IRON, 2 }, { PLANK, 1 } }) -- axe
add("weaponsmith", 10, 3285, 1, { { IRON, 3 }, { PLANK, 1 } }) -- longsword
add("weaponsmith", 15, 3266, 1, { { IRON, 4 }, { PLANK, 2 } }) -- battle axe
add("weaponsmith", 15, 3282, 1, { { IRON, 4 }, { PLANK, 1 } }) -- morning star
add("weaponsmith", 20, 3301, 1, { { IRON, 5 }, { PLANK, 1 } }) -- broadsword
add("weaponsmith", 25, 3305, 1, { { IRON, 6 }, { PLANK, 2 } }) -- battle hammer
add("weaponsmith", 30, 3271, 1, { { IRON, 6 }, { GOLD_INGOT, 1 } }) -- spike sword
add("weaponsmith", 30, 3342, 1, { { IRON, 6 }, { GOLD_INGOT, 1 }, { PLANK, 1 } }) -- war axe
add("weaponsmith", 30, 3311, 1, { { IRON, 6 }, { GOLD_INGOT, 1 } }) -- clerical mace
add("weaponsmith", 40, 3265, 1, { { IRON, 8 }, { PLANK, 1 } }) -- two handed sword
add("weaponsmith", 45, 3279, 1, { { IRON, 10 }, { GOLD_INGOT, 1 }, { PLANK, 2 } }) -- war hammer
add("weaponsmith", 50, 3318, 1, { { IRON, 10 }, { GOLD_INGOT, 2 }, { PLANK, 1 } }) -- knight axe
add("weaponsmith", 60, 3280, 1, { { IRON, 10 }, { GOLD_INGOT, 2 }, { RUBY, 3 } }) -- fire sword

-- Woodworker ----------------------------------------------------------------------------------
add("woodworker", 1, 3270, 1, { { PLANK, 1 } }) -- club
add("woodworker", 1, 3447, 15, { { PLANK, 1 } }) -- 15 arrows
add("woodworker", 3, 3412, 1, { { PLANK, 3 } }) -- wooden shield
add("woodworker", 5, 3289, 1, { { PLANK, 2 } }) -- staff
add("woodworker", 8, 3350, 1, { { PLANK, 3 }, { YARN, 1 } }) -- bow
add("woodworker", 10, 3336, 1, { { PLANK, 2 }, { IRON, 1 } }) -- studded club
add("woodworker", 12, 3446, 15, { { PLANK, 1 }, { IRON, 1 } }) -- 15 bolts
add("woodworker", 15, 3426, 1, { { PLANK, 4 }, { IRON, 1 } }) -- studded shield
add("woodworker", 20, 3349, 1, { { PLANK, 4 }, { IRON, 2 }, { YARN, 1 } }) -- crossbow
add("woodworker", 25, 3413, 1, { { PLANK, 5 }, { IRON, 2 } }) -- battle shield

-- Jeweller ------------------------------------------------------------------------------------
add("jeweller", 1, 3056, 1, { { IRON, 1 } }) -- bronze amulet
add("jeweller", 5, 3054, 1, { { IRON, 1 }, { WHITE_PEARL, 1 } }) -- silver amulet
add("jeweller", 10, 3063, 1, { { GOLD_INGOT, 1 } }) -- gold ring
add("jeweller", 15, 3083, 1, { { IRON, 1 }, { WHITE_PEARL, 2 } }) -- garlic necklace
add("jeweller", 20, 3051, 1, { { GOLD_INGOT, 1 }, { AMETHYST, 1 } }) -- energy ring
add("jeweller", 20, 3052, 1, { { GOLD_INGOT, 1 }, { EMERALD, 1 } }) -- life ring
add("jeweller", 25, 3084, 1, { { GOLD_INGOT, 1 }, { BLACK_PEARL, 1 } }) -- protection amulet
add("jeweller", 30, 3098, 1, { { GOLD_INGOT, 1 }, { EMERALD, 2 }, { WHITE_PEARL, 1 } }) -- ring of healing
add("jeweller", 30, 3016, 1, { { GOLD_INGOT, 2 }, { RUBY, 2 } }) -- ruby necklace
add("jeweller", 35, 3085, 1, { { GOLD_INGOT, 2 }, { RUBY, 1 }, { SAPPHIRE, 1 } }) -- dragon necklace
add("jeweller", 40, 3048, 1, { { GOLD_INGOT, 2 }, { DIAMOND, 1 } }) -- might ring
add("jeweller", 45, 3053, 1, { { GOLD_INGOT, 2 }, { TOPAZ, 2 } }) -- time ring
add("jeweller", 50, 3055, 1, { { GOLD_INGOT, 3 }, { DIAMOND, 1 }, { BLACK_PEARL, 1 } }) -- platinum amulet

-- Scholar: wands and rods ---------------------------------------------------------------------
add("scholar", 1, 3074, 1, { { PLANK, 1 }, { AMETHYST, 1 } }) -- wand of vortex
add("scholar", 1, 3066, 1, { { PLANK, 1 }, { EMERALD, 1 } }) -- snakebite rod
add("scholar", 10, 3075, 1, { { PLANK, 1 }, { RUBY, 2 } }) -- wand of dragonbreath
add("scholar", 10, 3070, 1, { { PLANK, 1 }, { SAPPHIRE, 2 } }) -- moonlight rod
add("scholar", 20, 3072, 1, { { PLANK, 2 }, { AMETHYST, 2 }, { BLACK_PEARL, 1 } }) -- wand of decay
add("scholar", 20, 3069, 1, { { PLANK, 2 }, { EMERALD, 2 }, { BLACK_PEARL, 1 } }) -- necrotic rod
add("scholar", 30, 8093, 1, { { PLANK, 2 }, { RUBY, 3 }, { GOLD_INGOT, 1 } }) -- wand of draconia
add("scholar", 30, 8083, 1, { { PLANK, 2 }, { SAPPHIRE, 3 }, { GOLD_INGOT, 1 } }) -- northwind rod
add("scholar", 40, 3073, 1, { { PLANK, 2 }, { AMETHYST, 4 }, { GOLD_INGOT, 1 } }) -- wand of cosmic energy
add("scholar", 40, 3065, 1, { { PLANK, 2 }, { EMERALD, 4 }, { GOLD_INGOT, 1 } }) -- terra rod
add("scholar", 50, 3071, 1, { { PLANK, 2 }, { RUBY, 5 }, { DIAMOND, 1 } }) -- wand of inferno
add("scholar", 50, 3067, 1, { { PLANK, 2 }, { SAPPHIRE, 5 }, { DIAMOND, 1 } }) -- hailstorm rod

-- Tailor --------------------------------------------------------------------------------------
add("tailor", 1, YARN, 1, { { WOOL, 3 } }, { id = "tailor.yarn.wool" }) -- spool of yarn <- wool
add("tailor", 5, YARN, 1, { { SPIDER_SILK, 4 } }, { id = "tailor.yarn.silk" }) -- spool of yarn <- spider silk
add("tailor", 3, CLOTH, 1, { { YARN, 2 } }) -- white piece of cloth
add("tailor", 1, 3355, 1, { { MINOTAUR_LEATHER, 1 } }) -- leather helmet
add("tailor", 2, 3552, 1, { { MINOTAUR_LEATHER, 1 } }) -- leather boots
add("tailor", 3, 3559, 1, { { MINOTAUR_LEATHER, 2 } }) -- leather legs
add("tailor", 5, 3361, 1, { { MINOTAUR_LEATHER, 3 } }) -- leather armor
add("tailor", 5, 3572, 1, { { CLOTH, 1 } }) -- scarf
add("tailor", 8, 2853, 1, { { CLOTH, 2 } }, { id = "tailor.bag" }) -- bag
add("tailor", 10, 3561, 1, { { CLOTH, 2 } }) -- jacket
add("tailor", 12, 3376, 1, { { MINOTAUR_LEATHER, 2 }, { IRON, 1 } }) -- studded helmet
add("tailor", 15, 3362, 1, { { MINOTAUR_LEATHER, 3 }, { IRON, 1 } }) -- studded legs
add("tailor", 18, 3378, 1, { { MINOTAUR_LEATHER, 4 }, { IRON, 2 } }) -- studded armor
add("tailor", 20, 2854, 1, { { CLOTH, 3 }, { MINOTAUR_LEATHER, 1 } }) -- backpack
add("tailor", 25, 3563, 1, { { CLOTH, 4 }, { EMERALD, 1 } }) -- green tunic
add("tailor", 30, 3567, 1, { { CLOTH, 6 }, { SAPPHIRE, 2 }, { LIZARD_LEATHER, 2 } }) -- blue robe
add("tailor", 40, 7992, 1, { { CLOTH, 4 }, { AMETHYST, 2 }, { SPIDER_SILK, 10 } }) -- mage hat

-- Runecrafter ---------------------------------------------------------------------------------
add("runecrafter", 1, BLANK_RUNE, 1, { { SMALL_STONE, 2 } }) -- blank rune <- 2 small stones
add("runecrafter", 1, 3174, 5, { { BLANK_RUNE, 1 } }, { mana = 40 }) -- light magic missile
add("runecrafter", 5, 3152, 3, { { BLANK_RUNE, 1 } }, { mana = 80 }) -- intense healing
add("runecrafter", 10, 3198, 5, { { BLANK_RUNE, 1 } }, { mana = 120 }) -- heavy magic missile
add("runecrafter", 12, 3153, 3, { { BLANK_RUNE, 1 } }, { mana = 60 }) -- cure poison
add("runecrafter", 15, 3189, 5, { { BLANK_RUNE, 1 } }, { mana = 150 }) -- fireball
add("runecrafter", 20, 3179, 5, { { BLANK_RUNE, 1 } }, { mana = 160 }) -- stalagmite
add("runecrafter", 20, 3158, 5, { { BLANK_RUNE, 1 } }, { mana = 160 }) -- icicle
add("runecrafter", 25, 3160, 3, { { BLANK_RUNE, 1 } }, { mana = 200 }) -- ultimate healing
add("runecrafter", 30, 3191, 4, { { BLANK_RUNE, 1 }, { RUBY, 1 } }, { mana = 240 }) -- great fireball
add("runecrafter", 30, 3161, 4, { { BLANK_RUNE, 1 }, { SAPPHIRE, 1 } }, { mana = 240 }) -- avalanche
add("runecrafter", 30, 3202, 4, { { BLANK_RUNE, 1 }, { AMETHYST, 1 } }, { mana = 240 }) -- thunderstorm
add("runecrafter", 30, 3175, 4, { { BLANK_RUNE, 1 }, { EMERALD, 1 } }, { mana = 240 }) -- stone shower
add("runecrafter", 35, 3200, 4, { { BLANK_RUNE, 1 } }, { mana = 280 }) -- explosion
add("runecrafter", 45, 3180, 3, { { BLANK_RUNE, 1 }, { DIAMOND, 1 } }, { mana = 400 }) -- magic wall
add("runecrafter", 55, 3155, 3, { { BLANK_RUNE, 1 }, { AMETHYST, 1 }, { BLACK_PEARL, 1 } }, { mana = 450 }) -- sudden death

-- Enchanter: enchanted gems, then elemental weapons -----------------------------------------------
add("enchanter", 1, ENCH_RUBY, 1, { { RUBY, 1 } }, { mana = 100 }) -- small enchanted ruby
add("enchanter", 1, ENCH_SAPPHIRE, 1, { { SAPPHIRE, 1 } }, { mana = 100 }) -- small enchanted sapphire
add("enchanter", 1, ENCH_EMERALD, 1, { { EMERALD, 1 } }, { mana = 100 }) -- small enchanted emerald
add("enchanter", 1, ENCH_AMETHYST, 1, { { AMETHYST, 1 } }, { mana = 100 }) -- small enchanted amethyst

-- { base weapon, fiery, icy, earth, energy, level }
local ENCHANTABLE = {
	{ 3271, 660, 679, 779, 794, 15 }, -- spike sword
	{ 3342, 669, 688, 788, 805, 15 }, -- war axe
	{ 3311, 670, 689, 789, 806, 15 }, -- clerical mace
	{ 3317, 665, 684, 784, 801, 25 }, -- barbarian axe
	{ 3318, 666, 685, 785, 802, 30 }, -- knight axe
	{ 3279, 674, 693, 793, 810, 30 }, -- war hammer
	{ 7383, 661, 680, 780, 795, 40 }, -- relic sword
	{ 3333, 671, 690, 790, 807, 40 }, -- crystal mace
	{ 7380, 668, 687, 787, 804, 45 }, -- headchopper
	{ 7392, 673, 692, 792, 809, 45 }, -- orcish maul
	{ 7406, 663, 682, 782, 797, 50 }, -- blacksteel sword
	{ 7389, 667, 686, 786, 803, 55 }, -- heroic axe
	{ 7415, 672, 691, 791, 808, 55 }, -- cranial basher
	{ 7384, 662, 681, 781, 796, 60 }, -- mystic blade
	{ 7402, 664, 683, 783, 798, 70 }, -- dragon slayer
}
local ELEMENT_GEMS = { ENCH_RUBY, ENCH_SAPPHIRE, ENCH_EMERALD, ENCH_AMETHYST }
for _, entry in ipairs(ENCHANTABLE) do
	for element = 1, 4 do
		add("enchanter", entry[6], entry[1 + element], 1, { { entry[1], 1 }, { ELEMENT_GEMS[element], 1 } }, { mana = 150 + entry[6] * 5 })
	end
end
