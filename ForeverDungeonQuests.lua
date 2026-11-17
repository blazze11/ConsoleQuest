local _, addon = ...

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
        Alliance = {971, 1198, 1199, 1200, 1275, 1806},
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
    [796] = { -- Scarlet Monastery
        neutral = {1951, 78699},
        Alliance = {1050, 1053, 79970, 96800},
        Horde = {1048, 1049, 1051, 1113, 1394},
    },
    [722] = { -- Razorfen Downs
        neutral = {3525, 6626, 93604},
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
        neutral = {2768, 2770, 2846, 2865, 3042, 3527, 82084},
        Alliance = {2991, 96770},
        Horde = {2936, 96775},
    },
    [2100] = { -- Maraudon
        neutral = {7028, 7046, 7066, 7067, 93404},
        Alliance = {7041, 7065, 7070},
        Horde = {7029, 7064, 7068, 96776},
    },
    alcaz = { -- Alcaz Prison
        neutral = {96337},
        Alliance = {95263, 96381, 96772},
        Horde = {95483, 96332, 96334},
    },
    [1477] = { -- The Temple of Atal’Hakkar
        neutral = {1446, 3373, 3446, 3447, 3528, 8232, 8236, 8253, 8257, 8422, 8425, 9053},
        Alliance = {1475, 4143, 8418},
        Horde = {1445, 4146, 8413},
    },
    [1584] = { -- Blackrock Depths
        neutral = {3802, 4024, 4083, 4123, 4136, 4201, 7604, 7848, 9015},
        Alliance = {4126, 4263, 4286, 4322, 4363},
        Horde = {3907, 4004, 4063, 4132, 4134, 7201, 97197},
    },
    [2557] = { -- Dire Maul
        neutral = {5518, 5525, 5526, 7441, 7463, 7483, 7484, 7485, 7498, 7499, 7500, 7501, 7502, 7503,
            7504, 7505, 7506, 7508, 7631, 7703, 7877},
        Alliance = {5247, 7482, 7488, 7643},
        Horde = {7481, 7489},
    },
    [1583] = { -- Blackrock Spire
        neutral = {4729, 4735, 4742, 4743, 4788, 4862, 4866, 4867, 5047, 5127, 5160, 7761},
        Alliance = {4701, 4765, 5081, 5089, 5102, 6502},
        Horde = {4724, 4768, 4903, 4983, 6602},
    },
    [1216] = { -- Blackmaw Hold
        neutral = {92065, 92066, 92067, 92069, 92070, 96246, 97327},
        Alliance = {92344, 97173},
        Horde = {92343, 97198},
    },
    [2057] = { -- Scholomance
        neutral = {4771, 5466, 5529, 7629},
        Alliance = {5343, 7647},
        Horde = {5341, 7668},
    },
    [2017] = { -- Stratholme
        neutral = {5122, 5125, 5212, 5213, 5214, 5243, 5262, 5263, 5282, 5463, 5848, 8945},
        Horde = {6163},
    },
    [16985] = { -- Shaper's Terrace
        Alliance = {95790, 95924, 95925},
        Horde = {95926, 95928, 97049},
    },
}

-- Forever pickup and prerequisite data missing from the installed QuestieDB rows.
-- Pickup locations are cross-checked against Dungeon Journal and NeedRoll where both list them.
addon.foreverDungeonQuestOverrides = {
    [391] = {objectiveDungeon = 717}, -- The Stockade Riots, part of the Defias chain.
    [92415] = {pickupDungeon = 16611}, -- The Blood-Stained Letter is found inside Ruins of Lordaeron.
    [95250] = {pickupDungeon = 16611, pickup = "Captain Truman, just inside the entrance"},
    [95664] = {pickupDungeon = 16732, pickup = "Titan Relic dropped by a Relic Guardian"},
    [95795] = {pickupDungeon = 16732, pickup = "Daewyn Songblade"},
    [95809] = {pickupDungeon = 16732, pickup = "Ardin Grassman"},
    [95810] = {pickupDungeon = 16732, pickup = "Titan Relic dropped by a Relic Guardian"},
    [96987] = {pickupDungeon = 16544, pickup = "Rexxie Copperclutch near the sewer entrance"},
    [94973] = {pickupDungeon = 17780, pickup = "Krol'dok Moulding dropped by Tunk"},
    [94980] = {pickupDungeon = 17780, pickup = "Krol'dok Moulding dropped by Tunk"},
    [95263] = {pickupDungeon = "alcaz", pickup = "After discovering what happened to King Varian Wrynn"},
    [95454] = {pickupDungeon = "alcaz", pickup = "Commander Folkar"},
    [95483] = {pickupDungeon = "alcaz", pickup = "Commander Folkar", all = {96369}},
    [96335] = {pickupDungeon = "alcaz", pickup = "Mason Connery, while still chained"},
    [96337] = {pickupDungeon = "alcaz", pickup = "Mason Connery, after freeing him"},
    [96369] = {pickupDungeon = "alcaz", pickup = "Perfumed Note found after Blazeroar"},
    [92070] = {pickupDungeon = 1216, pickup = "Feathered Charm Necklace looted in Blackmaw Hold"},
    [95790] = {pickupDungeon = 16985, pickup = "Partially Digested Journal on the ground in the Verdant Plains"},
    -- Forever Wowhead quest 79963: player-confirmed room and healing requirement.
    [79963] = {pickupDungeon = 796, pickup = "Aeonas, in Whitemane's room in the Cathedral",
        objectiveNote = "Heal Aeonas to full health before handing in the quest."},
    [79970] = {pickupDungeon = 796, pickup = "Aeonas, in Whitemane's room in the Cathedral",
        turnIn = "Aeonas, Cathedral of Light, Stormwind"},
    [94982] = {all = {94891}}, -- Eye of Mugg (Alliance)
    [78699] = {all = {78676}}, -- The Eye of Bhossca reward hand-in

    -- Blackmaw Reclamation. The open-world lead-in is absent from this QuestieDB build.
    [92065] = {all = {86814}},
    [86814] = {name = "Blackmaw Counter-Offensive", all = {87346}},
    [87346] = {name = "Chieftain Bloodmaw", all = {86798}},
    [86798] = {name = "Timbermaw Reinforcements", all = {86797}},
    [86797] = {name = "Return to Rageroar", any = {86777, 86792, 86796}},
    [86777] = {name = "Master Feardred"},
    [86792] = {name = "Thinning Their Forces"},
    [86796] = {name = "Later, Satyr"},
}
