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
        Alliance = {17, 704, 1139, 1360, 2240, 2361, 2398, 2439},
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
        Alliance = {95263, 96377, 96381, 96772},
        Horde = {95483, 96332, 96334, 96376},
    },
    [1477] = { -- The Temple of Atal’Hakkar
        neutral = {1446, 3373, 3446, 3447, 3528, 8232, 8236, 8253, 8257, 8422, 8425, 9053},
        Alliance = {1475, 4143, 8418},
        Horde = {1445, 4146, 8413},
    },
    [1584] = { -- Blackrock Depths
        neutral = {3802, 4024, 4083, 4123, 4136, 4201, 4295, 7604, 7848, 9015},
        Alliance = {4126, 4263, 4286, 4322, 4363},
        Horde = {3907, 4004, 4063, 4132, 4134, 7201, 97197},
    },
    direMaulEast = {
        neutral = {5526, 7441, 7463, 8967, 8990},
        Alliance = {7488},
        Horde = {7489},
    },
    direMaulWest = {
        neutral = {7877, 7631, 8950, 98830},
        Alliance = {5247, 7482, 7643},
        Horde = {7481},
    },
    direMaulNorth = {
        neutral = {5518, 5525, 5528, 7703, 1193, 7483, 7484, 7485, 7498, 7499, 7500, 7501, 7502, 7503,
            7504, 7505, 7506, 7508},
        Alliance = {7482},
        Horde = {7481},
    },
    lbrs = {
        neutral = {4729, 4743, 4788, 4862, 4866, 4867, 8966, 8989},
        Alliance = {4701, 5081, 5089},
        Horde = {4724, 4903, 4983},
    },
    ubrs = {
        neutral = {4735, 5047, 5127, 5160, 7761, 6821, 8996},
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
        Alliance = {5343, 7647},
        Horde = {5341, 7668},
    },
    stratholmeLiving = {
        -- Aurius' Reckoning and Above and Beyond use both sides.
        neutral = {5125, 5214, 5263, 5282, 5848, 8968, 8991},
    },
    stratholmeUndead = {
        neutral = {5125, 5212, 5213, 5243, 5263, 5463, 8945},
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
    [3369] = 6981,   -- In Nightmares (Horde)
    [3370] = 6981,   -- In Nightmares (Alliance)
    [396] = {[1581] = 373, [717] = 391}, -- An Audience with the King
    [1806] = 1654,   -- The Test of Righteousness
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
    [95263] = 95262, -- Somber News
    [96376] = 96335, -- State Secrets (Horde)
    [96377] = 96335, -- State Secrets (Alliance)
    [95483] = 95454, -- Thrall Needs to Know
    [4363] = 4362,   -- The Princess's Surprise
    [4004] = 4003,   -- The Princess Saved?
    [7877] = 7461,   -- The Treasure of the Shen'dralar
    [4983] = 4982,   -- Bijou's Reconnaissance Report
    [4765] = 4764,   -- Delivery to Ridgewell
    [8996] = 8995,   -- Return to Bodley
    [5125] = {stratholmeLiving = 5122}, -- Aurius' Reckoning
    [5263] = {stratholmeLiving = 5262}, -- Above and Beyond
}

-- Forever pickup and prerequisite data missing from the installed QuestieDB rows.
-- Pickup locations are cross-checked against Dungeon Journal and NeedRoll where both list them.
addon.foreverDungeonQuestOverrides = {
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
    [92066] = {level = 47, pickup = "Lorekeeper Nok, Ursolan, Azshara (41.4, 20.0)",
        turnIn = "Lorekeeper Nok, Ursolan, Azshara (41.4, 20.0)"},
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
    -- Optional introductions remain breadcrumbs, rather than blocking quests.
    [95284] = {leadIn = 95283},
    [1275] = {leadIn = 3765},
    [1838] = {leadIn = 1825},

    -- Forever's Onyxia introduction was added ahead of the existing Horde route.
    [98325] = {name = "Blood and Thunder", level = 55, questLevel = 60,
        pickup = "Warlord Goretooth, Kargath, Badlands", turnIn = "Warlord Goretooth, Kargath, Badlands",
        objective = "Speak to Warlord Goretooth in Kargath."},
    [4903] = {all = {98325}, objectiveDungeon = "lbrs"},
    [6403] = {equivalents = {99435}},
    [99435] = {name = "The Great Masquerade", equivalents = {6403}},
    [6502] = {objectiveDungeon = "ubrs"},
    [6602] = {objectiveDungeon = "ubrs"},
    [4742] = {pickupDungeon = "lbrs"},
    [5089] = {pickupDungeon = "lbrs"},
    [4981] = {pickupDungeon = "lbrs"},
    [5047] = {pickupDungeon = "ubrs", level = 57,
        requirement = "A group member with Skinning 300 must skin The Beast to free Pip Quickwit."},
    [5160] = {pickupDungeon = "ubrs"},
    [5127] = {requirement = "Blacksmithing 270.", skill = {164, 270}},
    [4764] = {leadIn = 4766},
    [4768] = {leadIn = 4769},
    [4734] = {leadIn = 4907},
    [8966] = {objectiveDungeon = "lbrs"},
    [8989] = {objectiveDungeon = "lbrs"},
    [8995] = {objectiveDungeon = "ubrs", requirement = "Use the Brazier of Beckoning in The Beast's chamber."},
    [8996] = {requirement = "Bodley assigns one dungeon for each amulet piece. Follow the variant in your quest log."},

    [92401] = {pickup = "The Sepulcher, Silverpine Forest"},
    [96773] = {pickup = "Archmage Lan'dalock, outside Violet Hold, Dalaran"},
    [276] = {leadIn = 463},
    [95647] = {leadIn = 95737},
    [1200] = {leadIn = 1198},
    [2926] = {leadIn = 2927},
    [2922] = {leadIn = 2923},
    [2930] = {leadIn = 2931},
    [2924] = {leadIn = 2925},
    [2951] = {pickupDungeon = 721, requirement = "Bring a Grime-Encrusted Item and 3 silver.",
        equivalents = {2952, 2953, 4601, 4602, 4603, 4604, 4605, 4606}},
    [1221] = {requirement = "Pick up the quest supplies beside Mebok Mizzyrix in Ratchet."},
    [1051] = {pickupDungeon = "scarletGraveyard"},
    [2240] = {leadIn = 2398, pickupDungeon = 1337},
    [2846] = {leadIn = 2861},
    [2865] = {leadIn = 2864},
    [2770] = {requirement = "A group member must bring the Mallet of Zul'Farrak to summon Gahz'rilla."},
    [96335] = {pickupDungeon = "alcaz", pickup = "Mason Connery, while still chained", level = 48,
        requirement = "Leave The Questioner alive until Mason Connery assigns this quest."},
    [96337] = {pickupDungeon = "alcaz", pickup = "Mason Connery, after freeing him", level = 48,
        turnIn = "Loose floorboards, Moonbrook inn, Westfall",
        requirement = "Keep the Document Box from the hand-in for State Secrets."},
    [96376] = {all = {96337}, pickup = "Rix Xizzix, Booty Bay", turnIn = "Rix Xizzix, Booty Bay"},
    [96377] = {all = {96337}, pickup = "Renzik the Shiv, Stormwind", turnIn = "Renzik the Shiv, Stormwind"},
    [4136] = {leadIn = 4324},
    [4126] = {leadIn = 4128},
    [4134] = {leadIn = 4133},
    [4295] = {pickupDungeon = 1584, requirement = "Bring Dark Iron Ale from Plugger Spazzring in the Grim Guzzler.",
        repeatable = true},
    [7481] = {leadIn = 7492},
    [5525] = {pickupDungeon = "direMaulNorth", level = 56, equivalents = {7429},
        requirement = "Bring a Gordok Shackle Key to free Knot Thimblejack."},
    [5518] = {pickupDungeon = "direMaulNorth", equivalents = {5519}},
    [5528] = {pickupDungeon = "direMaulNorth", requirement = "Speak to Stomper Kreeg after a Tribute run."},
    -- Both pairs share a title, objective and reward. Keep one row for each quest.
    [7703] = {pickupDungeon = "direMaulNorth", equivalents = {1318},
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
    [95809] = {pickupDungeon = 16732, pickup = "Ardin Grassman"},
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
    [79963] = {pickupDungeon = "scarletCathedral", pickup = "Aeonas, in Whitemane's room in the Cathedral",
        objectiveNote = "Heal Aeonas to full health before handing in the quest."},
    [79970] = {pickupDungeon = "scarletCathedral", pickup = "Aeonas, in Whitemane's room in the Cathedral",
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
    [86752] = {name = "Report to Rageroar", all = {86746}},
    [86746] = {name = "The Legashi Threat", level = 47},
}
