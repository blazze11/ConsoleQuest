local _, addon = ...

-- Pix Xizzix's rotating Forever weeklies. These are separate from the one-time dungeon catalogue.
-- Wowhead Forever quests 96075, 96076, 96087, and 96088.
addon.foreverDungeonWeeklies = {
    [96075] = {
        name = "In Demand - Blackrock Legal Records",
        objectives = {
            ubrs = "Nefarion's Remit from General Drakkisath",
            lbrs = "Overseer's License from Overlord Wyrmthalak",
            [1584] = "Bronzebeard Wedding Contract from Emperor Thaurissan",
        },
    },
    [96076] = {
        name = "In Demand - Ancient Elven Curiosities",
        objectives = {
            direMaulEast = "Felvine Seed from Alzzin the Wildshaper",
            direMaulWest = "Ancient Memento from Prince Tortheldrin",
            direMaulNorth = "Earthstone Diamond Pinky Ring from King Gordok",
        },
    },
    [96087] = {
        name = "In Demand - Plague Records",
        objectives = {
            [2057] = "Headmaster's Records from Darkmaster Gandling",
            stratholmeUndead = "Grain Shipment Records from Baron Rivendare",
            stratholmeLiving = "Dathrohan's Correspondence from Grand Crusader Saidan Dathrohan",
        },
    },
    [96088] = {
        name = "In Demand - Titan Relics",
        objectives = {
            [1477] = "Ysera's Tear from Shade of Eranikus",
            [1216] = "Mark of Xavius from Varrox Bleakhoof",
            [16985] = "Freya's Sigil from Nanaya",
        },
    },
}

-- Dungeon quest membership cross-checked against the Forever Dungeon Journal and QuestieDB Forever.
-- List the final quest for a chain. QuestieDB supplies prerequisites and character requirements at runtime.
addon.foreverDungeonQuests = {
    [2437] = { -- Ragefire Chasm
        Horde = {5723, 5724, 5725, 5730, 5761},
    },
    [16919] = { -- Hall of Thanes
        neutral = {96395, 96403},
        Alliance = {96393, 96394, 98423},
    },
    [16611] = { -- Ruins of Lordaeron
        Alliance = {95161, 95189, 95195, 95250},
        Horde = {92401, 92421, 92422, 95204, 95216, 97292},
    },
    [718] = { -- Wailing Caverns
        neutral = {959, 1486, 1487, 1491},
        Alliance = {3370},
        Horde = {914, 962, 3369},
    },
    [1581] = { -- The Deadmines
        Alliance = {166, 167, 168, 214, 396, 1806, 2040, 92819},
        Horde = {95140},
    },
    [209] = { -- Shadowfang Keep
        neutral = {1740, 78307},
        Alliance = {1806},
        Horde = {1013, 1014, 1098, 95140},
    },
    [16732] = { -- Excavation Site: Wetlands
        Alliance = {95646, 95795, 95809, 98815, 98824},
        Horde = {95682, 95697, 98823},
    },
    [719] = { -- Blackfathom Deeps
        neutral = {1740},
        Alliance = {971, 1199, 1200, 1275, 1806},
        Horde = {6561, 6563, 6565, 6921, 6922, 95140},
    },
    [717] = { -- The Stockade
        Alliance = {377, 378, 386, 387, 388, 396},
    },
    [16544] = { -- City of Dalaran
        Alliance = {92456, 92457, 92459, 92489},
        Horde = {96986, 96987, 96988, 97287},
    },
    [721] = { -- Gnomeregan
        neutral = {2904, 2951},
        Alliance = {2922, 2924, 2928, 2929, 2930, 2948, 2962},
        Horde = {2841, 2843, 2950},
    },
    [491] = { -- Razorfen Kraul
        neutral = {1144, 1221},
        Alliance = {1101, 1142, 1782, 96016},
        Horde = {1102, 1109, 1848, 6522, 79442},
    },
    scarletGraveyard = {
        neutral = {78699},
        Horde = {1051, 1113},
    },
    scarletLibrary = {
        neutral = {1951, 78699},
        Alliance = {1050, 1053, 96800},
        Horde = {1048, 1049, 1113, 1394},
    },
    scarletArmory = {
        Alliance = {1053},
        Horde = {1048, 1113},
    },
    scarletCathedral = {
        Alliance = {1053, 79970},
        Horde = {1048, 1113},
    },
    [722] = { -- Razorfen Downs
        -- November 17 Forever hotfix moved Agamaggan's Blood (93604) outside.
        neutral = {3525, 6626},
        Alliance = {3636, 96773},
        Horde = {3341, 6521, 97196},
    },
    [17780] = { -- Krol'dok Stronghold
        Alliance = {94981, 94982, 94984, 94998, 96771},
        Horde = {94968, 94972, 94974, 94975},
    },
    [1337] = { -- Uldaman
        neutral = {709, 1956, 2418},
        Alliance = {17, 704, 1139, 1360, 2240, 2361, 2439},
        Horde = {2202, 2341, 2342, 2440},
    },
    [1176] = { -- Zul'Farrak
        neutral = {2768, 2770, 2846, 2865, 3042, 3527, 82084, 80455},
        Alliance = {2991, 96770},
        Horde = {2936, 96775},
    },
    [2100] = { -- Maraudon
        neutral = {7028, 7046, 7066, 7067, 93404},
        Alliance = {7041, 7065, 7070, 81790},
        Horde = {7029, 7064, 7068, 96776},
    },
    alcaz = { -- Alcaz Prison
        Alliance = {95263, 96377, 96381, 96772},
        Horde = {95483, 96332, 96334, 96376},
    },
    [1477] = { -- The Temple of Atal’Hakkar
        neutral = {1446, 3373, 3446, 3447, 3528, 8232, 8236, 8253, 8257, 8422, 8425, 9053},
        Alliance = {1475, 4143, 8418},
        Horde = {1445, 4146, 8413},
    },
    [1584] = { -- Blackrock Depths
        neutral = {3802, 4024, 4083, 4123, 4136, 4201, 4295, 7604, 7848, 9015, 82062},
        Alliance = {4126, 4263, 4286, 4322, 4363, 81790},
        Horde = {3907, 4004, 4063, 4132, 4134, 7201, 97197},
    },
    direMaulEast = {
        neutral = {5526, 7441, 7463, 7581, 8967, 8990},
        Alliance = {7488},
        Horde = {7489},
    },
    direMaulWest = {
        neutral = {7877, 7631, 7703, 8950, 98830},
        Alliance = {5247, 7482, 7643},
        Horde = {7481, 97182},
    },
    direMaulNorth = {
        neutral = {5518, 5525, 5528, 7703, 1193, 7483, 7484, 7485, 7498, 7499, 7500, 7501, 7502, 7503,
            7504, 7505, 7506, 7508},
        Alliance = {7482},
        Horde = {7481},
    },
    lbrs = {
        neutral = {4729, 4743, 4788, 4862, 4866, 4867, 5103, 8966, 8989},
        Alliance = {4701, 5081, 5089},
        Horde = {4724, 4903, 4983},
    },
    ubrs = {
        neutral = {4735, 5047, 5127, 5166, 5167, 7761, 6821, 8996},
        Alliance = {4765, 5102, 6502},
        Horde = {4768, 6602},
    },
    [1216] = { -- Blackmaw Hold
        neutral = {92065, 92066, 92067, 92069, 92070, 96246, 97327},
        Alliance = {92344, 97173},
        Horde = {92343, 97198, 99187},
    },
    [2057] = { -- Scholomance
        neutral = {4771, 5466, 5529, 5582, 7629, 8969, 8992},
        Alliance = {5343, 7647, 97169},
        Horde = {5341, 8258, 97185},
    },
    stratholmeLiving = {
        -- Aurius' Reckoning and Above and Beyond use both sides.
        neutral = {5125, 5212, 5214, 5243, 5263, 5282, 5848, 8968, 8991},
    },
    stratholmeUndead = {
        neutral = {5125, 5212, 5213, 5243, 5263, 5282, 5463, 8945, 84332},
        Horde = {6163},
    },
    [16985] = { -- Shaper's Terrace
        Alliance = {95790, 95924, 95925},
        Horde = {95926, 95928, 97049},
    },
}

-- Dungeon objectives behind catalogue entries named for a later quest.
-- The Defias chain has a different dungeon objective in each instance.
addon.foreverDungeonObjectives = {
    [5724] = 5722,   -- Returning the Lost Satchel
    [5730] = 5728,   -- Hidden Enemies
    [95161] = 92415, -- Remember That I Love You
    [97292] = 97288, -- Unending Torment starts with the Baron's head.
    [3369] = 6981,   -- In Nightmares (Horde)
    [3370] = 6981,   -- In Nightmares (Alliance)
    [396] = {[1581] = 373, [717] = 391}, -- An Audience with the King
    [1806] = 1654,   -- The Test of Righteousness
    [95140] = 95036, -- A Moon-Kissed Blade needs materials from Deadmines, SFK and BFD.
    [78307] = 78261, -- The Horn of Xelthos is recovered in solo Shadowfang Keep.
    [92819] = 92753, -- Destruction in Deadmines
    [95795] = 95772, -- Fallen in the Fen
    [95809] = 95647, -- Heartwoven
    [98824] = 95810, -- Prehistoric Prism
    [98823] = 95664, -- Earthen Echo
    [92459] = 92458, -- Friend of the Kirin Tor
    [97287] = 96984, -- Shrewd Negotiations
    [2948] = 2945,   -- Gnome Improvement
    [2950] = 2945,   -- Nogg's Ring Redo
    [1782] = 1701,   -- Furen's Armor
    [1848] = 1838,   -- Brutal Hauberk
    [96016] = 96264, -- The Tempest's Weapons (Alliance)
    [79442] = 79360, -- The Tempest's Weapons (Horde)
    [1394] = 1160,   -- Final Passage
    [78699] = 78676, -- The Eye of Bhossca reward hand-in
    [79970] = 79963, -- Aeonas the Vindicated
    [94981] = 94980, -- Key Ingredients (Alliance)
    [94974] = 94973, -- Key Ingredients (Horde)
    [94998] = 94983, -- Curios of Curiosity
    [2439] = 2278,   -- The Platinum Discs (Alliance)
    [2440] = 2278,   -- The Platinum Discs (Horde)
    [80455] = 80411, -- Biding Our Time
    [95263] = 95262, -- Somber News
    [96376] = 96335, -- State Secrets (Horde)
    [96377] = 96335, -- State Secrets (Alliance)
    [95483] = 95454, -- Thrall Needs to Know
    [4363] = 4362,   -- The Princess's Surprise
    [4004] = 4003,   -- The Princess Saved?
    [7877] = 7461,   -- The Treasure of the Shen'dralar
    [4743] = 4742,   -- Seal of Ascension gem collection
    [4983] = 4982,   -- Bijou's Reconnaissance Report
    [4765] = 4764,   -- Delivery to Ridgewell
    [8996] = 8995,   -- Return to Bodley
    [5125] = {stratholmeLiving = 5122}, -- Aurius' Reckoning
    [5263] = {stratholmeLiving = 5262}, -- Above and Beyond
    [84332] = 84330, -- A Thane's Gratitude requires Maleki's runestone in Stratholme.
}

-- Additional accepted stages with an objective, pickup or hand-in in the instance.
-- These supplement the catalogue's grouped rows without adding duplicate journal entries.
-- Loren Ravenlock's level 60 gear quests have three class variants each.
-- Keep them in the accepted-quest filter only. Both Stratholme wings are required.
addon.foreverDungeonTrackingQuests = {
    [2437] = {5724}, -- Ragefire Chasm
    [719] = {1198, 1442, 95042}, -- Blackfathom Deeps
    [721] = {2926, 2947, 2949, 2952, 2953, 4601, 4602, 4603, 4604, 4605, 4606}, -- Gnomeregan
    scarletCathedral = {79946},
    [722] = {3523}, -- Razorfen Downs
    [1337] = {2198, 2200, 2201, 2204, 2279, 2280, 2283, 2284, 2318, 2339, 2398}, -- Uldaman
    [2100] = {7044}, -- Maraudon
    alcaz = {95309, 96337, 96369},
    [1584] = {3981, 3982, 4001, 4081, 4082, 4241, 4242, 4264, 4282, 4341, 4342, 4361,
        6642, 6643, 6644, 6645, 6646, 8961}, -- Blackrock Depths
    lbrs = {4981, 4983, 5001, 5002, 5306, 8949, 8994},
    ubrs = {4734, 4974, 5160, 6569, 8961, 8994, 8996,
        98969, 98970, 98974}, -- The Eyes of the Spire
    -- Both Dire Maul entrances can reach the Athenaeum.
    direMaulWest = {1318, 7462, 7463, 7483, 7484, 7485, 7498, 7499, 7500, 7501, 7502, 7503, 7504,
        7505, 7506, 7507, 7508, 7509, 7644, 7649, 7650, 7651, 8948, 8949, 9015,
        99008, 99010, 99015}, -- Blood Pact
    direMaulNorth = {1318, 5519, 7429, 7462, 7463, 7877, 7507, 7509, 7649, 7650, 7651, 8948, 8949, 8950, 9015,
        99027, 99030, 99033}, -- A Kingly Tribute
    [2057] = {5167, 5382, 5384, 5515, 99036, 99039, 99042}, -- Scholomance, The Path of Frost
    stratholmeLiving = {5251, 5305, 98979, 98981, 99004}, -- The Weight of the World
    stratholmeUndead = {5122, 5166, 5307, 5464, 8946, 98979, 98981, 99004},
    [16985] = {99019, 99020, 99025}, -- Shaper's Terrace, Heart of Flesh, Heart of Stone
}

-- Accepted quests with individual objectives in other dungeons. Keep these
-- out of catalogue rows and counts. Only look up targets for known quests.
local sourceQuests = {}
-- Four Dungeon Set upgrade stages, including Horde paladins and Alliance shamans.
for id = 84147, 84210 do sourceQuests[id] = true end
for id = 97411, 97414 do sourceQuests[id] = true end
for id = 97447, 97450 do sourceQuests[id] = true end
for _, id in ipairs({
    4463, 4482, 4483, 7484, 7485, 98685, -- Librams
    5063, 5067, 5068, 5124, 8869, -- Crafted gear and Sweet Serenity
    7642, 97179, 7668, 6569, 8950, -- Paladin supplies, Darkreaver, Oculus, Instigator
    9319, 9386, -- A Light in Dark Places
}) do sourceQuests[id] = true end
addon.foreverDungeonSourceQuests = sourceQuests

-- QuestieDB item/object IDs, cross-checked against Forever boss loot and
-- NeedRoll's set sources. Include ordinary creatures as well as bosses.
-- A turn-in inside the instance still matters after the last item drops.
addon.foreverDungeonSources = {
    lbrs = {
        item = {16670, 16673, 16676, 16679, 16680, 16681, 16683, 16685, 16696,
            16703, 16710, 16712, 16713, 16715, 16716, 16717, 16718, 16735, 16736,
            12812, 16786}, -- Unfired Plate Gauntlets, Black Dragonspawn Eye
        object = {181347},
    },
    ubrs = {
        item = {16666, 16669, 16672, 16673, 16674, 16680, 16681, 16683, 16688, 16690,
            16695, 16696, 16700, 16703, 16706, 16713, 16717, 16721, 16726, 16729,
            16730, 16733, 16735, 12731}, -- Pristine Hide of the Beast
    },
    [2057] = { -- Scholomance
        item = {16667, 16671, 16677, 16684, 16685, 16686, 16689, 16693, 16698,
            16701, 16702, 16705, 16707, 16710, 16711, 16714, 16716, 16720, 16722,
            16727, 16731, 16734, 12736, 12753, 18880, 20520},
        object = {181349},
    },
    stratholmeLiving = {
        item = {16671, 16681, 16682, 16685, 16692, 16697, 16702, 16708, 16710,
            16714, 16717, 16723, 16724, 16725, 16736, 12734, 13180, 13351},
        object = {181348},
    },
    stratholmeUndead = {
        item = {16668, 16671, 16675, 16678, 16681, 16685, 16687, 16691, 16694,
            16697, 16699, 16702, 16704, 16709, 16710, 16714, 16716, 16719, 16722,
            16723, 16728, 16732, 16736, 16737, 12735, 13180},
    },
    [1584] = {item = {11751, 11752, 11753}}, -- Blackrock Depths, Dark Coffer
    direMaulWest = {item = {282712}, turnIn = {98685}},
    direMaulNorth = {object = {181346}, turnIn = {98685}},
    [1581] = {turnIn = {7938}}, -- Your Fortune Awaits You...
    [718] = {turnIn = {7944}},
}

-- These quests belong to the area guide but their objectives are outside the instance.
addon.foreverDungeonOutdoorQuests = {
    [1581] = {167, 168}, -- The Deadmines entrance tunnels
    [722] = {6521, 6626}, -- Razorfen Downs entrance maze
    [1337] = {704, 709, 1360, 2342}, -- Uldaman excavation outside the portal
}

-- Forever pickup and prerequisite data missing from the installed QuestieDB rows.
-- Pickup locations are cross-checked against Dungeon Journal and NeedRoll where both list them.
local drownedTabletLocations = "Look for the tablets downstairs on the left after Zul'Alai, "
    .. "beside Var'Taka, in Captain Dreadrise's area, and beside Min'loth."

local darkIronGhost = "Release your spirit and speak to Franclorn Forgewright while in ghost form."

addon.foreverDungeonQuestOverrides = {
    -- Connections and dungeon membership checked against the Forever quest records.
    [2770] = {requirement = "A group member must bring the Mallet of Zul'Farrak to summon Gahz'rilla."},
    [4735] = {objectiveDungeon = "ubrs"},
    [5166] = {objectiveDungeon = "ubrs"},
    [5167] = {objectiveDungeon = "ubrs"},
    [5244] = {breadcrumbs = {5249, 5250}},
    [6163] = {breadcrumbs = {5961}}, -- Optional introduction to Nathanos for the Ramstein chain.
    [7643] = {objectiveDungeon = "direMaulWest",
        requirement = "Get Manna-Enriched Horse Feed from Merideth Carlson in Southshore before entering Dire Maul."},
    [8251] = {breadcrumbs = {8250}},
    [8258] = {level = 58, objectiveDungeon = 2057},
    [8414] = {breadcrumbs = {8415}}, -- Chillwind Point introduces Dispelling Evil.
    [79946] = {objectiveDungeon = "scarletCathedral"},
    [80411] = {objectiveDungeon = 1176, requirement = "Enter Zul'Farrak alone to access the solo version for this quest."},
    [80453] = {all = {80411}},
    [80454] = {all = {80453}},
    [80455] = {all = {80454}},
    [80526] = {all = {6681, 78699}, objectiveNote = "Visit a capital city after finishing the Ravenholdt jobs to receive Fahrad's letter."},
    [81762] = {all = {79970}},
    [81764] = {all = {81762}},
    [81765] = {all = {81764}, objectiveNote = "Loot the Bloody Missive from Elrick before turning in this quest."},
    [81766] = {all = {81765}},
    [81790] = {all = {96476},
        objectiveNote = "Collect the grave dust near Princess Theradras in Maraudon and buy the lager from Plugger Spazzring in Blackrock Depths."},
    [82062] = {pickupDungeon = 1584, objectiveDungeon = 1584,
        pickup = "Rugged Traveler, hidden ledge above the lava in Blackrock Depths",
        turnIn = "Rugged Traveler, Blackrock Depths", requirement = "Bring the Wanted Notice."},
    [84330] = {all = {84319}, objectiveDungeon = "stratholmeUndead"},
    [84414] = {all = {84330}}, -- Send Me On Me Way
    [84332] = {all = {84414}}, -- A Thane's Gratitude
    [96476] = {all = {81766}, objectiveNote = "Interact with the Silver Hand Charger at Emerald Sanctuary before following the trail."},
    [97169] = {all = {97168}, level = 58, requiredClasses = 64, objectiveDungeon = 2057}, -- Shaman

    -- NeedRoll 2.0.2, Dungeon Journal 2.1.7 and the Forever quest records.
    [1649] = {any = {1793, 1794}, pickup = "Read the Tome of Valor", turnIn = "Duthorian Rall, Cathedral Square, Stormwind"},
    [3463] = {objectiveNote = "Equip the Torch of Retribution, then use it on the brazier at the top of each tower."},
    [3801] = {outsideDungeon = true, objectiveNote = darkIronGhost},
    [3802] = {objectiveNote = darkIronGhost},
    [4022] = {pickup = "Cyrus Therepentous, Slither Rock, Burning Steppes",
        objectiveNote = "Open the Hoard of the Black Dragonflight from Trinkets… to retrieve the molt."},
    [4023] = {pickup = "Cyrus Therepentous, Slither Rock, Burning Steppes",
        objectiveNote = "After accepting, ask Cyrus how to prove your worth to summon the Frenzied Black Drake."},
    [4024] = {objectiveNote = "Use the Altered Black Dragonflight Molt on Bael'Gar's corpse."},
    [4262] = {outsideDungeon = true,
        objectiveNote = "Defeat Overmaster Pyron in the quarry outside the Blackrock Depths entrance, then return to Jalinda Sprig at Morgan's Vigil."},
    [3906] = {outsideDungeon = true},
    [4787] = {objectiveNote = "The egg is deep inside the cave at the top of Jintha'Alor in the Hinterlands."},
    [6521] = {objectiveNote = "Look for Ambassador Malcin in the thorn maze outside Razorfen Downs."},
    [6626] = {objectiveNote = "The mobs for A Host of Evil are in the thorn maze outside Razorfen Downs."},
    [94727] = {objectiveNote = "Find Clubtoe down the stairs in the Sunnyglade ruins near 50, 46."},
    [94974] = {objectiveNote = "Bring 4 Thick Leather and 12 Iron Bars before going in to loot the moulding from Tunk."},
    [94981] = {objectiveNote = "Bring 4 Thick Leather and 12 Iron Bars before going in to loot the moulding from Tunk."},
    [95775] = {objectiveNote = drownedTabletLocations},
    [95787] = {objectiveNote = drownedTabletLocations},
    [97288] = {pickupDungeon = 16611, pickup = "Abominable Head dropped by The Baron",
        turnIn = "Master Apothecary Faranell, Undercity"},

    -- Dungeon Journal 2.1.8, checked against the Forever QuestieDB records.
    [1654] = {pickupReminder = {id = 1442,
        text = "Before Blackfathom Deeps, pick up Seeking the Kor Gem from Thundris Windweaver in Auberdine, Darkshore."}},
    [95036] = {objectiveNote = "In Shadowfang Keep, loot the Enchanted Silver Ingot from the table beside Archmage Arugal.",
        pickupReminder = {id = 95042,
        text = "Before Blackfathom Deeps, pick up Seeking the Kor Gem from Ulric Frostveil at Zoram'gar Outpost, Ashenvale."}},
    [4123] = {objectiveNote = "Bring 12 Relic Coffer Keys as a group to open the vault coffers. Defeat Watchman Doomgrip when he spawns, then loot the Heart."},
    [4083] = {pickupDungeon = 1584, requirement = "Requires Mining 230.", skill = {186, 230}},
    [4201] = {pickupDungeon = 1584,
        objectiveNote = "Fill Nagmara's Vial atop the hill at Golakka Hot Springs in Un'Goro Crater before returning to the Grim Guzzler."},
    [3982] = {pickupDungeon = 1584},
    [4001] = {pickupDungeon = 1584},
    [4004] = {pickupDungeon = 1584},
    [4242] = {pickupDungeon = 1584},
    [4264] = {pickupDungeon = 1584},
    [4282] = {pickupDungeon = 1584},
    [4322] = {pickupDungeon = 1584},
    [4342] = {pickupDungeon = 1584},
    [4361] = {outsideDungeon = true, pickupDungeon = 1584,
        objectiveNote = "Pick up the quest from Kharan Mighthammer in Blackrock Depths, then deliver his news to King Magni Bronzebeard in Ironforge."},
    [4363] = {pickupDungeon = 1584},
    [5002] = {outsideDungeon = true, pickupDungeon = "lbrs"},
    [5103] = {pickupDungeon = "lbrs", pickup = "Human Remains, on the lowest level of Lower Blackrock Spire",
        turnIn = "Malyfous Darkhammer, Everlook, Winterspring",
        requirement = "Requires Blacksmithing 270.", skill = {164, 270}},

    -- Dungeon Journal 3.0.3 dungeon quest notes.
    [4121] = {objectiveNote = "If you lose the shackles, ask Lexlort in Kargath for a replacement."},
    [4867] = {objectiveNote = "Take the Roughshod Pike from the wall by the two sleeping orcs near the start of Lower Blackrock Spire."},

    -- NeedRoll 1.8.1 / Forever Dungeon Journal 2.0.10 audit (2026-11-17).
    -- Both Forever catalogues agree on these levels; retain disputed values.
    [914] = {level = 10},
    [7066] = {level = 39},
    [93404] = {level = 35},
    [1475] = {level = 38},
    [2341] = {level = 37},
    [92457] = {level = 30},
    [96334] = {questLevel = 50},
    [97197] = {level = 49},
    -- Dungeon Journal 2.1.3, Uldaman excavation and necklace quests.
    [17] = {objectiveNote = "Magenta Fungus Caps also grow in the excavation outside Uldaman."},
    [704] = {objectiveNote = "Collect the urns in the excavation outside Uldaman."},
    [709] = {objectiveNote = "The Tablet of Ryun'eh is in the Ancient Chest outside Uldaman."},
    [721] = {objectiveNote = "Find Hammertoe Grez in the excavation outside Uldaman."},
    [722] = {objectiveNote = "Recover the amulet from Magregan Deepshadow in the excavation outside Uldaman."},
    [723] = {objectiveNote = "Speak with Prospector Ryedol outside Uldaman."},
    [1360] = {objectiveNote = "Krom Stoutarm's chest is in the excavation outside Uldaman."},
    [2198] = {objectiveNote = "The Shattered Necklace can drop from elites in the excavation outside Uldaman."},
    [2201] = {objectiveNote = "Finish this step before killing Archaedas. The next step requires his power source."},
    [2202] = {objectiveNote = "Magenta Fungus Caps also grow in the excavation outside Uldaman."},
    [2283] = {objectiveNote = "The Shattered Necklace can drop from elites in the excavation outside Uldaman."},
    [2342] = {objectiveNote = "The Garrett Family Chest is in the excavation outside Uldaman."},
    [2418] = {objectiveNote = "Power Stones also drop from elite dwarves outside Uldaman."},
    [92067] = {level = 45, questLevel = 55, objective = "Collect Fel-Tainted Flesh."},
    [92069] = {level = 45, pickup = "Ogtinc, Azshara (42.4, 42.7)",
        turnIn = "Ogtinc, Azshara (42.4, 42.7)"},
    -- Forever players confirmed pickup at Neutral: https://www.wowhead.com/forever/quest=92066/the-twin-bears#comments
    [92066] = {level = 47, pickup = "Lorekeeper Nok, Ursolan, Azshara (41.4, 20.0)",
        turnIn = "Lorekeeper Nok, Ursolan, Azshara (41.4, 20.0)",
        requirement = "Reach Neutral reputation with Timbermaw Hold.", reputation = {576, 4}},
    [97327] = {level = 55, pickup = "Ekkal, Ruins of Eldarath, Azshara (42.0, 38.9)",
        turnIn = "Ekkal, Ruins of Eldarath, Azshara (42.0, 38.9)"},
    -- QuestieDB has the class/race masks, but not this prerequisite link.
    -- Wowhead Forever 99187 lists 93030 before the Blackmaw Hold objective.
    [99187] = {all = {93030}, objectiveDungeon = 1216,
        pickup = "Knight of Mourning, Tirisfal Glades (17.6, 67.4)",
        turnIn = "Knight of Mourning, Tirisfal Glades (17.6, 67.4)"},
    [93030] = {pickup = "Knight of Mourning, Tirisfal Glades (17.6, 67.4)",
        turnIn = "Knight of Mourning, Tirisfal Glades (17.6, 67.4)"},
    -- The orb chain is required for Battle at the Mannoroc Coven (confirmed
    -- in Forever comments on quest 96438). These links are absent in QuestieDB.
    [78093] = {all = {78092}},
    [96438] = {all = {78093}},
    [79939] = {all = {96438}},
    [79945] = {all = {79940}},
    -- Forever player report on 94768: Rumblings is needed; Rise Up! is not.
    [94768] = {all = {94745, 94748, 95431}},
    -- Optional introductions omitted from the direct links in QuestieDB.
    [95646] = {breadcrumbs = {463}},
    [96393] = {breadcrumbs = {96408}},
    [95284] = {breadcrumbs = {95283}},

    -- Forever's Onyxia introduction was added ahead of the existing Horde route.
    [98325] = {name = "Blood and Thunder", level = 55, questLevel = 60,
        pickup = "Warlord Goretooth, Kargath, Badlands", turnIn = "Warlord Goretooth, Kargath, Badlands",
        objective = "Speak to Warlord Goretooth in Kargath."},
    [4903] = {all = {98325}, objectiveDungeon = "lbrs"},
    [6403] = {equivalents = {99435}},
    [99435] = {name = "The Great Masquerade", equivalents = {6403}},
    [6502] = {objectiveDungeon = "ubrs"},
    [6602] = {objectiveDungeon = "ubrs"},
    [4742] = {pickupDungeon = "lbrs", objectiveDungeon = "lbrs"},
    [4743] = {pickupDungeon = "lbrs", outsideDungeon = true}, -- Forge the seal in Dustwallow Marsh.
    [5089] = {pickupDungeon = "lbrs"},
    [4981] = {pickupDungeon = "lbrs"},
    [5047] = {pickupDungeon = "ubrs", level = 57,
        requirement = "A group member with Skinning 300 must skin The Beast to free Pip Quickwit."},
    [5160] = {pickupDungeon = "ubrs"},
    [5127] = {requirement = "Blacksmithing 270.", skill = {164, 270}},
    [4734] = {objectiveDungeon = "ubrs"},
    [8966] = {objectiveDungeon = "lbrs"},
    [8989] = {objectiveDungeon = "lbrs"},
    [8995] = {objectiveDungeon = "ubrs", requirement = "Use the Brazier of Beckoning in The Beast's chamber."},
    [8996] = {requirement = "Bodley assigns one dungeon for each amulet piece. Follow the variant in your quest log."},

    [92401] = {pickup = "The Sepulcher, Silverpine Forest"},
    [96773] = {pickup = "Archmage Lan'dalock, outside Violet Hold, Dalaran"},
    [95647] = {breadcrumbs = {95737}},
    [1200] = {breadcrumbs = {1198}},
    [2951] = {pickupDungeon = 721, requirement = "Bring a Grime-Encrusted Item and 3 silver.",
        equivalents = {2952, 2953, 4601, 4602, 4603, 4604, 4605, 4606}},
    [1221] = {requirement = "Pick up the quest supplies beside Mebok Mizzyrix in Ratchet."},
    [1051] = {pickupDungeon = "scarletGraveyard"},
    [2240] = {breadcrumbs = {2398}, pickupDungeon = 1337},
    [96335] = {pickupDungeon = "alcaz", pickup = "Mason Connery, while still chained", level = 48,
        turnIn = "Mason Connery in Alcaz Prison. After you free him, you can also turn it in at the prison entrance.",
        requirement = "Leave The Questioner alive until Mason Connery assigns this quest."},
    [96337] = {pickupDungeon = "alcaz", pickup = "Mason Connery, after freeing him", level = 48,
        turnIn = "Loose floorboards, Moonbrook inn, Westfall",
        requirement = "Keep the Document Box from the hand-in for State Secrets."},
    [96376] = {all = {96337}, pickup = "Rix Xizzix, Booty Bay", turnIn = "Rix Xizzix, Booty Bay"},
    [96377] = {all = {96337}, pickup = "Renzik the Shiv, Stormwind", turnIn = "Renzik the Shiv, Stormwind"},
    [4295] = {pickupDungeon = 1584, requirement = "Bring Dark Iron Ale from Plugger Spazzring in the Grim Guzzler.",
        repeatable = true},
    [7481] = {breadcrumbs = {7492}},
    [5525] = {pickupDungeon = "direMaulNorth", level = 56, equivalents = {7429},
        requirement = "Bring a Gordok Shackle Key to free Knot Thimblejack."},
    [5518] = {pickupDungeon = "direMaulNorth", equivalents = {5519}},
    [5528] = {pickupDungeon = "direMaulNorth", requirement = "Speak to Stomper Kreeg after a Tribute run."},
    -- Both quest IDs represent the same cross-wing objective.
    [7703] = {pickupDungeon = "direMaulNorth", objectiveDungeon = "direMaulWest", equivalents = {1318},
        requirement = "Take the quest during a Tribute run. Loot the Gauntlet of Gordok Might after killing Prince Tortheldrin in West, then return to Captain Kromcrush during a Tribute run."},
    [1193] = {pickupDungeon = "direMaulNorth",
        requirement = "Bring Frost Oil and a Thorium Widget to repair the trap."},
    [7877] = {pickupDungeon = "direMaulWest", equivalents = {7462}},
    [98830] = {name = "The Broken Glaive", level = 52, questLevel = 60, pickupDungeon = "direMaulWest",
        pickup = "Tortheldrin's Broken Glaive, beside Prince Tortheldrin",
        turnIn = "Shen'dralar Ancient, the Athenaeum",
        objective = "Take Tortheldrin's Broken Glaive to the Shen'dralar Ancient."},
    [8967] = {objectiveDungeon = "direMaulEast"},
    [8990] = {objectiveDungeon = "direMaulEast"},
    [5582] = {pickupDungeon = 2057, repeatable = true},
    [5466] = {requirement = "Equip Spectral Essence to see Magistrate Marduke."},
    [8945] = {requirement = "Wear the Extra-Dimensional Ghost Revealer to see Anthion Harmon."},
    [5122] = {pickupDungeon = "stratholmeUndead", objectiveDungeon = "stratholmeLiving",
        pickup = "Aurius, Alonsus Chapel",
        requirement = "Loot the medallion from the chest behind Malor the Zealous in the Living side, then return to Aurius."},
    [5125] = {pickupDungeon = "stratholmeUndead", objectiveDungeon = "stratholmeUndead"},
    [5251] = {objectiveDungeon = "stratholmeLiving"},
    [5262] = {pickupDungeon = "stratholmeLiving"},
    [5263] = {objectiveDungeon = "stratholmeUndead"},
    [8968] = {objectiveDungeon = "stratholmeLiving"},
    [8991] = {objectiveDungeon = "stratholmeLiving"},

    [391] = {objectiveDungeon = 717}, -- The Stockade Riots, part of the Defias chain.
    [92415] = {pickupDungeon = 16611}, -- The Blood-Stained Letter is found inside Ruins of Lordaeron.
    [95250] = {pickupDungeon = 16611, pickup = "Captain Truman, just inside the entrance"},
    [95664] = {pickupDungeon = 16732, pickup = "Titan Relic dropped by a Relic Guardian"},
    [95795] = {pickupDungeon = 16732, pickup = "Daewyn Songblade"},
    [95809] = {all = {95647}, pickupDungeon = 16732, pickup = "Ardin Grassman"},
    [95810] = {pickupDungeon = 16732, pickup = "Titan Relic dropped by a Relic Guardian"},
    [96987] = {pickupDungeon = 16544, pickup = "Rexxie Copperclutch near the sewer entrance"},
    [94973] = {pickupDungeon = 17780, pickup = "Krol'dok Moulding dropped by Tunk"},
    [94980] = {pickupDungeon = 17780, pickup = "Krol'dok Moulding dropped by Tunk"},
    [95263] = {pickupDungeon = "alcaz", pickup = "After discovering what happened to King Varian Wrynn"},
    [95454] = {pickupDungeon = "alcaz", pickup = "Commander Folkar"},
    [95483] = {pickupDungeon = "alcaz", pickup = "Commander Folkar", all = {96369}},
    [96369] = {pickupDungeon = "alcaz", pickup = "Perfumed Note found after Blazeroar"},
    [92070] = {pickupDungeon = 1216, level = 47, pickup = "Feathered Charm Necklace looted in Blackmaw Hold",
        turnIn = "Unele, Ursolan, Azshara (43.4, 17.4)"},
    [95790] = {pickupDungeon = 16985, pickup = "Partially Digested Journal on the ground in the Verdant Plains"},
    -- Forever Wowhead quest 79963: player-confirmed room and healing requirement.
    [79963] = {all = {79946}, pickupDungeon = "scarletCathedral", pickup = "Aeonas, in Whitemane's room in the Cathedral",
        objectiveNote = "Heal Aeonas to full health before handing in the quest."},
    [79970] = {all = {79963}, pickupDungeon = "scarletCathedral", pickup = "Aeonas, in Whitemane's room in the Cathedral",
        turnIn = "Aeonas, Cathedral of Light, Stormwind"},
    [94982] = {all = {94891}}, -- Eye of Mugg (Alliance)
    [78699] = {all = {78676},
        requirement = "The route visits the Graveyard and Library. Complete the job alone."},

    -- Blackmaw Reclamation, following the prerequisites verified in Dungeon Journal 2.1.1.
    -- Whether Later, Satyr (86796) is also required still needs live verification.
    [92065] = {all = {86814}, level = 47, requirement = "Reach Neutral reputation with Timbermaw Hold.",
        reputation = {576, 4}},
    [86814] = {name = "Blackmaw Counter-Offensive", all = {87346}},
    [87346] = {name = "Chieftain Bloodmaw", all = {86798}},
    [86798] = {name = "Timbermaw Reinforcements", all = {86797}},
    [86797] = {name = "Return to Rageroar", all = {86777, 86792}},
    [86777] = {name = "Master Feardred", all = {86791}},
    [86792] = {name = "Thinning Their Forces", all = {86791}},
    [86791] = {name = "Missing Blackmaw Scouts", all = {86752}},
    -- Forever player reports: https://www.wowhead.com/forever/quest=86752/report-to-rageroar#comments
    [86752] = {name = "Report to Rageroar", all = {86746},
        requirement = "Reach Neutral reputation with Timbermaw Hold.", reputation = {576, 4}},
    [86746] = {name = "The Legashi Threat", level = 47},
}

-- Access items are listed separately from dungeon objectives. Areas include the
-- wing that supplies a key as well as the wings where it can be used.
-- The first area supplies the level range for the destination shown in the index.
addon.dungeonAccessItems = {
    {item = 277507, name = "Dalaran Sewer Key", place = "City of Dalaran", areas = {16544},
        use = "Opens the sewer gate by Lordamere Lake.",
        source = "The Image of Archmage Modera gives you the key when you accept Heart of Disruption at the gate.",
        Alliance = 92458, Horde = 96984},
    {item = 6893, name = "Workshop Key", place = "Gnomeregan", areas = {721},
        use = "Opens the back entrance to the Engineering Labs.",
        source = "Defeat Electrocutioner 6000 on the raised platform in the Launch Bay and loot the key."},
    {item = 7146, name = "The Scarlet Key", place = "Scarlet Monastery: Library", areas = {"scarletLibrary", "scarletArmory", "scarletCathedral", "stratholmeLiving"},
        use = "Opens the Armory and Cathedral doors. Lockpicking 175 also works.",
        wingUse = {stratholmeLiving = "Opens the Scarlet Hold. Lockpicking 275 also works."},
        source = "In the Scarlet Monastery Library, defeat Arcanist Doan and open Doan's Strongbox at the back of his room."},
    {item = 267089, name = "Krol'dok Compound Key", place = "Krol'dok Stronghold", areas = {17780},
        use = "Opens the shortcut to Overlord Mugg.",
        source = "Loot the moulding from Tunk and use it to start Krol'dok Moulding. Bring 4 Thick Leather and 12 Iron Bars for Key Ingredients.",
        Alliance = 94981, Horde = 94974},
    {item = 7733, name = "Staff of Prehistoria", place = "Uldaman", areas = {1337},
        use = "Opens Ironaya's chamber.", action = "How to get the staff",
        source = "Take the Shaft of Tsol from Revelosh and the Gni'kiv Medallion from Baelog's Chest. Combine them and use the staff in the Map Chamber."},
    {item = 9240, name = "Mallet of Zul'Farrak", place = "Zul'Farrak", areas = {1176},
        use = "Strike the gong at the pool to summon Gahz'rilla.", action = "How to get the mallet",
        source = "Loot the Sacred Mallet from Qiaga the Keeper at the Altar of Zul in the Hinterlands. Use it at the altar atop Jintha'Alor."},
    {item = 17191, name = "Scepter of Celebras", place = "Maraudon", areas = {2100},
        use = "Opens the shortcut portal to Earth Song Falls.", action = "How to get the scepter",
        source = "Collect the Celebrian Rod from Noxxion and the Celebrian Diamond from Lord Vyletongue. Defeat Celebras the Cursed and help his spirit assemble the scepter.",
        quest = 7046},
    {item = 10465, name = "Egg of Hakkar", place = "Sunken Temple", areas = {1477},
        use = "Starts the Avatar of Hakkar summoning event.", action = "Show quest chain",
        source = "Follow Yeh'kinya's quests from Steamwheedle Port through The Ancient Egg. Take the egg to the Sanctum of the Fallen God for The God Hakkar.",
        quest = 3528},
    {item = 11000, name = "Shadowforge Key", place = "Blackrock Depths", areas = {1584},
        use = "Opens the Shadowforge gates and the East Garrison shortcut.",
        source = "Speak to Franclorn Forgewright on the Molten Span while dead. Loot Ironfel from Fineous Darkvire and take it to Franclorn's statue at the Shrine of Thaurissan.",
        quest = 3802},
    {item = 11140, name = "Prison Cell Key", place = "Blackrock Depths", areas = {1584},
        use = "Opens the Detention Block cells.",
        source = "Loot the key from High Interrogator Gerstahn in the Detention Block."},
    {item = 18249, name = "Crescent Key", place = "Dire Maul: West & North", areas = {"direMaulWest", "direMaulNorth", "direMaulEast"},
        use = "Opens Dire Maul West and North. Lockpicking 300 also works.",
        source = "Speak to Pusillin in Dire Maul East. Follow him through the wing, then defeat him at the end of the chase and loot the key."},
    {item = 18266, name = "Gordok Courtyard Key", place = "Dire Maul North", areas = {"direMaulNorth"},
        use = "Unlocks the courtyard gate inside the North wing.",
        source = "Open Fengus's Chest in the courtyard patrolled by Guard Fengus."},
    {item = 18268, name = "Gordok Inner Door Key", place = "Dire Maul North", areas = {"direMaulNorth"},
        use = "Opens the inner door on the way to King Gordok.",
        source = "Loot the key from Guard Mol'dar in the Gordok Commons."},
    {item = 12344, name = "Seal of Ascension", place = "Upper Blackrock Spire", areas = {"ubrs", "lbrs"},
        use = "Opens the door to Upper Blackrock Spire.", action = "How to get the seal",
        source = "Take an Unadorned Seal of Ascension to Vaelan in Lower Blackrock Spire. Collect the three boss gems, forge the seal with Emberstrife in Dustwallow Marsh, and return to Vaelan.",
        quest = 4743},
    {item = 13704, name = "Skeleton Key", place = "Scholomance", areas = {2057},
        use = "Opens the entrance on Caer Darrow.",
        source = "Follow the Western Plaguelands chain through Araj's Scarab and collect the finished key in The Key to Scholomance.",
        Alliance = 5505, Horde = 5511},
    {item = 13873, name = "Viewing Room Key", place = "Scholomance", areas = {2057},
        use = "Opens the Viewing Room inside Scholomance.",
        source = "Defeat Rattlegore in the Great Ossuary and loot the key."},
    {item = 12382, name = "Key to the City", place = "Stratholme", areas = {"stratholmeUndead"},
        use = "Opens the service entrance. Lockpicking 275 also works.",
        source = "Enter through the main gate and defeat Magistrate Barthilas in Stratholme to loot the key."},
    {item = 16309, name = "Drakefire Amulet", place = "Onyxia's Lair", raid = {low = 60, high = 60, levels = "60"},
        use = "Each raider carries the amulet to enter Onyxia's Lair.", action = "Show attunement",
        source = "Complete your faction's Onyxia attunement chain to receive the amulet."},
}
