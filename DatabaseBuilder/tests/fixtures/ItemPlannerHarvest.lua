
-- A small harvest in the shape the game writes, for the builder's end-to-end test.
-- Stats are the in-game results from 2026-12-08 (plan, Test fixtures). Item 863 is renamed
-- "Monster - Axe" here so the unused-item rule has something to drop. Runed Ring of Healing (862:13054) is
-- from the first real harvest (build 71346): the game folds the ring's +7 damage and healing into the suffix.
ItemPlannerHarvestDB = {
	["version"] = 1,
	["chars"] = {
		["Testchar-WARRIOR"] = {
			["build"] = "1.60.1.71309",
			["class"] = "WARRIOR",
			["level"] = 19,
			["faction"] = "Alliance",
			["list"] = "slice",
			["timing"] = {
				["seconds"] = 100,
				["harvested"] = 4,
			},
			["ratings"] = {
				[19] = {
					["CR_HIT_MELEE"] = 41.2,
				},
			},
			["missing"] = {
				[999999] = "noanswer",
			},
			["missingVariants"] = {
			},
			["items"] = {
				[862] = {
					["info"] = {
						["name"] = "Runed Ring",
						["quality"] = 3,
						["itemLevel"] = 50,
						["minLevel"] = 45,
						["classID"] = 4,
						["subclassID"] = 0,
						["bindType"] = 2,
						["equipLoc"] = "INVTYPE_FINGER",
					},
					["stats"] = {
						["ITEM_MOD_SPELL_POWER_SHORT"] = 7,
					},
					["tip"] = {
						{
							["l"] = "Runed Ring",
						}, -- [1]
						{
							["l"] = "Equip: Increases damage and healing done by magical spells and effects by up to 7.",
							["lc"] = "ff00ff00",
						}, -- [2]
					},
				},
				[15331] = {
					["info"] = {
						["name"] = "Wrangler's Wristbands",
						["quality"] = 2,
						["itemLevel"] = 23,
						["minLevel"] = 18,
						["classID"] = 4,
						["subclassID"] = 2,
						["bindType"] = 2,
						["equipLoc"] = "INVTYPE_WRIST",
					},
					["stats"] = {
						["RESISTANCE0_NAME"] = 36,
					},
					["tip"] = {
						{
							["l"] = "Wrangler's Wristbands",
						}, -- [1]
						{
							["l"] = "Binds when equipped",
						}, -- [2]
						{
							["l"] = "Wrist",
							["r"] = "Leather",
						}, -- [3]
						{
							["l"] = "36 Armor",
						}, -- [4]
						{
							["l"] = "Requires Level 18",
						}, -- [5]
					},
				},
				[866] = {
					["info"] = {
						["name"] = "Monk's Staff",
						["quality"] = 2,
						["itemLevel"] = 42,
						["minLevel"] = 37,
						["classID"] = 2,
						["subclassID"] = 10,
						["bindType"] = 2,
					},
					["stats"] = {
						["ITEM_MOD_DAMAGE_PER_SECOND_SHORT"] = 31.25,
					},
					["tip"] = {
						{
							["l"] = "Monk's Staff",
						}, -- [1]
						{
							["l"] = "Binds when equipped",
						}, -- [2]
						{
							["l"] = "Two-Hand",
							["r"] = "Staff",
						}, -- [3]
						{
							["l"] = "79 - 119 Damage",
							["r"] = "Speed 3.20",
						}, -- [4]
						{
							["l"] = "(31.3 damage per second)",
						}, -- [5]
						{
							["l"] = "Requires Level 37",
						}, -- [6]
					},
				},
				[12640] = {
					["info"] = {
						["name"] = "Lionheart Helm",
						["quality"] = 4,
						["itemLevel"] = 61,
						["minLevel"] = 56,
						["classID"] = 4,
						["subclassID"] = 4,
						["bindType"] = 2,
					},
					["stats"] = {
						["ITEM_MOD_STRENGTH_SHORT"] = 18,
						["ITEM_MOD_CRIT_RATING_SHORT"] = 28,
						["ITEM_MOD_HIT_RATING_SHORT"] = 20,
						["RESISTANCE0_NAME"] = 565,
						["RESISTANCE2_NAME"] = 10,
						["ITEM_MOD_FIRE_RESISTANCE_SHORT"] = 10,
					},
					["tip"] = {
						{
							["l"] = "Lionheart Helm",
						}, -- [1]
						{
							["l"] = "Binds when equipped",
						}, -- [2]
						{
							["l"] = "Head",
							["r"] = "Plate",
						}, -- [3]
						{
							["l"] = "565 Armor",
						}, -- [4]
						{
							["l"] = "+18 Strength",
						}, -- [5]
						{
							["l"] = "Requires Level 56",
							["lc"] = "ffff2020",
						}, -- [6]
						{
							["l"] = "Equip: Increases attack power by 20.",
							["lc"] = "ff00ff00",
						}, -- [7]
						{
							["l"] = "Equip: Your attacks have a chance to make you feel brave.",
							["lc"] = "ff00ff00",
						}, -- [8]
						{
							["l"] = "Equip: Improves your chance to get a critical strike by 2.0%.",
							["lc"] = "ff00ff00",
						}, -- [9]
						{
							["l"] = "+10 Fire Resistance",
						}, -- [10]
					},
				},
				[21269] = {
					["info"] = {
						["name"] = "Blessed Qiraji Bulwark",
						["quality"] = 4,
						["itemLevel"] = 79,
						["minLevel"] = 60,
						["classID"] = 4,
						["subclassID"] = 6,
						["bindType"] = 1,
					},
					["stats"] = {
						["ITEM_MOD_STAMINA_SHORT"] = 20,
						["ITEM_MOD_BLOCK_VALUE_SHORT"] = 15,
						["ITEM_MOD_DEFENSE_SKILL_RATING_SHORT"] = 8,
						["ITEM_MOD_BLOCK_RATING_SHORT"] = 15,
						["RESISTANCE0_NAME"] = 2964,
					},
					["tip"] = {
						{
							["l"] = "Blessed Qiraji Bulwark",
						}, -- [1]
						{
							["l"] = "Binds when picked up",
						}, -- [2]
						{
							["l"] = "Unique",
						}, -- [3]
						{
							["l"] = "Off Hand",
							["r"] = "Shield",
						}, -- [4]
						{
							["l"] = "2,964 Armor",
						}, -- [5]
						{
							["l"] = "55 Block",
						}, -- [6]
						{
							["l"] = "+20 Stamina",
						}, -- [7]
						{
							["l"] = "Equip: Increased Defense +8.",
							["lc"] = "ff00ff00",
						}, -- [8]
						{
							["l"] = "Equip: Increases your chance to Block attacks with a shield by 3.0%.",
							["lc"] = "ff00ff00",
						}, -- [9]
						{
							["l"] = "Equip: Increases the Block Value of your shield by 15.",
							["lc"] = "ff00ff00",
						}, -- [10]
						{
							["l"] = "Requires Level 60",
							["lc"] = "ffff2020",
						}, -- [11]
					},
				},
				[863] = {
					["info"] = {
						["name"] = "Monster - Axe",
						["quality"] = 2,
						["itemLevel"] = 37,
						["minLevel"] = 32,
					},
					["stats"] = {
					},
				},
				[2589] = {
					["info"] = {
						["name"] = "Linen Cloth",
						["quality"] = 1,
					},
				},
			},
			["variants"] = {
				["862:13054"] = {
					["stats"] = {
						["ITEM_MOD_SPELL_HEALING_DONE_SHORT"] = 33,
						["ITEM_MOD_SPELL_DAMAGE_DONE_SHORT"] = 16,
					},
				},
				["15331:12721"] = {
					["stats"] = {
						["RESISTANCE0_NAME"] = 36,
						["ITEM_MOD_AGILITY_SHORT"] = 3,
						["ITEM_MOD_STAMINA_SHORT"] = 3,
					},
				},
				["866:12733"] = {
					["stats"] = {
						["ITEM_MOD_ATTACK_POWER_SHORT"] = 34,
						["ITEM_MOD_DAMAGE_PER_SECOND_SHORT"] = 31.25,
					},
				},
				["15331:12722"] = {
					["stats"] = {
						["RESISTANCE0_NAME"] = 36,
						["ITEM_MOD_STRENGTH_SHORT"] = 9,
						["ITEM_MOD_STAMINA_SHORT"] = 3,
					},
				},
			},
		},
	},
}
