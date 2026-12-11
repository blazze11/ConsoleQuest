local _, addon = ...

-- WoW Forever boss rosters, creature display IDs and known drop item IDs.
-- Reference: https://www.foreverjournal.pro/ (the Dungeon Journal for Forever).
-- Dungeon keys match DungeonChains.lua. Item names, icons and stats come from the client.
addon.ForeverDungeonLoot = {
    [16919] = { -- Hall of Thanes
        {
            name = "Faldrim Anvilmar", level = "16", displayID = 142826,
            loot = {
                270227, 271096, 271097,
            },
        },
        {
            name = "Magmatus", level = "16", displayID = 1070,
            loot = {
                270230, 270231, 271095,
            },
        },
        {
            name = "Plunder", level = "16", displayID = 142840,
            loot = {
                270228, 271098, 270229,
            },
        },
        {
            name = "Durgen Dirgehammer", level = "16", displayID = 142837,
            loot = {
                270256, 270260, 270261, 274286,
            },
        },
    },
    [2437] = { -- Ragefire Chasm
        {
            name = "Oggleflint", level = "16", displayID = 11611,
            loot = {
                272999, 272996, 272998, 252781, 252782,
            },
        },
        {
            name = "Taragaman the Hungerer", level = "16", displayID = 7970,
            loot = {
                14149, 14148, 14145, 251361, 251362, 251363, 252782,
            },
        },
        {
            name = "Jergosh the Invoker", level = "16", displayID = 11429,
            loot = {
                14150, 14147, 14151, 251360, 253906,
            },
        },
        {
            name = "Bazzalan", level = "16", displayID = 2007,
            loot = {
                273003, 273007, 273005, 252780, 252782, 253908, 253910,
            },
        },
    },
    [16611] = { -- Ruins of Lordaeron
        {
            name = "The Baron", level = "17", displayID = 144188,
            loot = {
                271204, 271205, 271206, 280438,
            },
        },
        {
            name = "Witherfang", level = "17", displayID = 144189,
            loot = {
                271201, 271202, 271203,
            },
        },
        {
            name = "Viktor the Vile", level = "19", displayID = 139455,
            loot = {
                271211, 271212, 271218,
            },
        },
        {
            name = "The Abandoned", level = "18", displayID = 138667,
            loot = {
                271207, 271208, 271216,
            },
        },
        {
            name = "Bjork", level = "19", displayID = 144170,
            loot = {
                271209, 271210, 271217,
            },
        },
        {
            name = "Rath'mael", level = "20", displayID = 144175,
            loot = {
                271213, 271214, 271215, 273085,
            },
        },
        {
            name = "Lordaeron Captain", level = "19", tag = "Rare",
            loot = {
                6641, 6642,
            },
        },
    },
    [1581] = { -- The Deadmines
        {
            name = "Rhahk'Zor", level = "19", displayID = 14403,
            loot = {
                872, 5187, 273289, 251362, 251364, 253906, 251363,
            },
        },
        {
            name = "Miner Johnson", level = "19", tag = "Rare", displayID = 556,
            loot = {
                5443, 5444,
            },
        },
        {
            name = "Sneed's Shredder", level = "20", displayID = 1269,
            loot = {
                1937, 2169, 285292,
            },
        },
        {
            name = "Sneed", level = "20", displayID = 7125,
            loot = {
                5194, 5195, 273293, 273092, 251360, 251364, 253902, 251361,
            },
        },
        {
            name = "Gilnid", level = "20", displayID = 7124,
            loot = {
                1156, 5199, 273297, 252777, 252778, 252780, 252782, 253904, 253906, 273086, 251340, 251341,
                251342, 251343, 251344, 252771, 252772, 252773, 252774, 252775, 252776, 253908,
            },
        },
        {
            name = "Mr. Smite", level = "20", displayID = 2026,
            loot = {
                7230, 5192, 5196, 284715, 251362, 252779, 252780, 252781, 252782,
            },
        },
        {
            name = "Captain Greenskin", level = "20", displayID = 7113,
            loot = {
                5201, 10403, 5200,
            },
        },
        {
            name = "Edwin VanCleef", level = "21", displayID = 2029,
            loot = {
                5193, 5202, 10399, 5191, 2874, 252799, 252800, 252801, 252803, 253938, 253948, 251345,
                251346, 251347, 251348, 251349, 251383, 252792, 252793, 252794, 252795, 252796, 252797, 253940,
                253942, 253944, 253946,
            },
        },
        {
            name = "Cookie", level = "20", displayID = 1305,
            loot = {
                5198, 5197, 273298, 251360, 252778, 252779, 253910, 253912, 273102, 8490,
            },
        },
    },
    [718] = { -- Wailing Caverns
        {
            name = "Lord Cobrahn", level = "20", displayID = 4213,
            loot = {
                6460, 10410, 6465, 252782,
            },
        },
        {
            name = "Lady Anacondra", level = "20", displayID = 4313,
            loot = {
                10412, 5404, 6446, 273088, 273098,
            },
        },
        {
            name = "Kresh", level = "20", displayID = 5126,
            loot = {
                13245, 6447, 273084,
            },
        },
        {
            name = "Lord Pythas", level = "21", displayID = 4214,
            loot = {
                6472, 6473, 273089, 253938, 253940, 253946,
            },
        },
        {
            name = "Skum", level = "21", displayID = 4203,
            loot = {
                6449, 6448, 273137, 253944,
            },
        },
        {
            name = "Lord Serpentis", level = "21", displayID = 4215,
            loot = {
                6469, 5970, 10411, 6459, 273087, 253942,
            },
        },
        {
            name = "Verdan the Everliving", level = "21", displayID = 4256,
            loot = {
                6630, 6631, 6629, 253948,
            },
        },
        {
            name = "Mutanus the Devourer", level = "22", displayID = 4088,
            loot = {
                6461, 6627, 6463, 10441, 252798,
            },
        },
        {
            name = "Deviate Faerie Dragon", level = "20", tag = "Rare", displayID = 1267,
            loot = {
                5243, 6632, 252781,
            },
        },
    },
    [209] = { -- Shadowfang Keep
        {
            name = "Rethilgore", level = "20", displayID = 524,
            loot = {
                5254, 273457, 273456,
            },
        },
        {
            name = "Fel Steed / Shadow Charger", level = "19-21", tag = "Optional", displayID = 1951,
            loot = {
                6341, 932, 251341, 251362, 251363, 251364, 252781, 252782, 253902, 253904, 253906, 253908,
                253910, 253912, 251381, 251382, 252799, 252801, 252803, 253940, 253946, 253948,
            },
        },
        {
            name = "Razorclaw the Butcher", level = "22", displayID = 524,
            loot = {
                1292, 6226, 6633, 273096, 253938, 253942, 253944,
            },
        },
        {
            name = "Baron Silverlaine", level = "24", displayID = 3222,
            loot = {
                6321, 6323, 273637,
            },
        },
        {
            name = "Commander Springvale", level = "24", displayID = 3223,
            loot = {
                6320, 3191, 273643, 273105, 6341,
            },
        },
        {
            name = "Odo the Blindwatcher", level = "24", displayID = 522,
            loot = {
                6318, 6319, 273645,
            },
        },
        {
            name = "Deathsworn Captain", level = "25", tag = "Rare", displayID = 3224,
            loot = {
                6642, 6641,
            },
        },
        {
            name = "Arugal's Voidwalker", level = "24-25", displayID = 1131,
            loot = {
                5943,
            },
        },
        {
            name = "Fenrus the Devourer", level = "25", displayID = 2352,
            loot = {
                6340, 3230, 273646, 251380,
            },
        },
        {
            name = "Wolf Master Nandos", level = "25", displayID = 11179,
            loot = {
                3748, 6314, 273647,
            },
        },
        {
            name = "Archmage Arugal", level = "24", displayID = 2353,
            loot = {
                6324, 6392, 6220,
            },
        },
    },
    [719] = { -- Blackfathom Deeps
        {
            name = "Ghamoo-ra", level = "25", displayID = 5027,
            loot = {
                6907, 6908, 273839, 251382, 252801, 253940, 253942, 251384, 252800, 253938, 252798, 253946,
                251381, 251380, 252803, 253944, 251383, 251345, 251346, 251347, 251348, 251349, 252792, 252793,
                252794, 252795, 252796, 252797, 253948,
            },
        },
        {
            name = "Lady Sarevess", level = "25", displayID = 4979,
            loot = {
                888, 3078, 11121, 252798, 251382, 251383, 253944, 251380, 251381, 252802, 252803, 252799,
                253946, 253948, 253942, 251384, 253940, 252800, 253938, 251345, 251346, 251347, 251348, 251349,
                252792, 252793, 252794, 252795, 252796, 252797,
            },
        },
        {
            name = "Gelihast", level = "26", displayID = 1773,
            loot = {
                6906, 6905, 1470, 273840, 251375, 251377, 252820, 252821, 252825, 253978, 253980, 273141,
                253976, 253982, 251376, 251378, 251379, 252822, 252823, 252824, 253986, 251350, 251351, 251352,
                251353, 251354, 252814, 252815, 252816, 252817, 252818, 252819, 253984,
            },
            shared = {
                252512, 252513, 252456, 252514, 252515,
            },
        },
        {
            name = "Lorgus Jett", level = "26", displayID = 12822,
            loot = {
                273843, 273841, 273842, 253978, 253982, 251377, 251350, 251351, 251352, 251353, 251354, 252814,
                252815, 252816, 252817, 252818, 252819, 253976, 253980, 253984, 253986,
            },
            shared = {
                252512, 252513, 252455,
            },
        },
        {
            name = "Old Serra'kis", level = "26", displayID = 1816,
            loot = {
                6901, 6904, 6902, 251375, 252825, 253978, 253982, 253986, 252820, 251379, 251376, 251377,
                252823, 251378, 252821, 252822, 252824, 253976, 251350, 251351, 251352, 251353, 251354, 252814,
                252815, 252816, 252817, 252818, 252819, 253980, 253984,
            },
            shared = {
                252455, 252456,
            },
        },
        {
            name = "Baron Aquanis", level = "28", tag = "Optional", summoned = true, displayID = 110, trackInRun = true,
            loot = {16782},
        },
        {
            name = "Twilight Lord Kelris", level = "27", displayID = 4939,
            loot = {
                1155, 6903, 273846, 252820, 252821, 252822, 252823, 252825, 253982, 251379, 252824, 253986,
                251378, 253980, 253984, 251377, 253976, 251375, 251376, 251350, 251351, 251352, 251353, 251354,
                252814, 252815, 252816, 252817, 252818, 252819, 253978,
            },
            shared = {
                252513, 252455, 252456, 252515,
            },
        },
        {
            name = "Aku'mai", level = "28", displayID = 2837,
            loot = {
                6911, 6910, 6909, 251376, 251377, 251378, 252821, 252824, 253980, 253984, 251379, 252820,
                252822, 253982, 251375, 252823, 253986, 251350, 251351, 251352, 251353, 251354, 252814, 252815,
                252816, 252817, 252818, 252819, 253976, 253978,
            },
            shared = {
                252512, 252455, 252456, 252514, 252515,
            },
        },
    },
    [717] = { -- The Stockade
        {
            name = "Targorr the Dread", level = "24", displayID = 517,
            loot = {
                273805, 273804, 273806, 251380, 251382, 253942, 251345, 251346, 251347, 251348, 251349, 252792,
                252793, 252794, 252795, 252796, 252797, 253938, 253940, 253944, 253946, 253948,
            },
        },
        {
            name = "Kam Deepfury", level = "27", displayID = 825,
            loot = {
                2280, 273807, 273808, 251379, 252825, 252815, 251350, 251351, 251352, 251353, 251354, 252814,
                252816, 252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986,
            },
            shared = {
                252512, 252513, 252455, 252515,
            },
        },
        {
            name = "Hamhock", level = "28", displayID = 3250,
            loot = {
                273809, 273810, 273811, 251377, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816,
                252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986,
            },
            shared = {
                252513,
            },
        },
        {
            name = "Dextren Ward", level = "26", displayID = 2149,
            loot = {
                273817, 273819, 273820, 251375, 251376, 252820, 252821, 251350, 251351, 251352, 251353, 251354,
                252814, 252815, 252816, 252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986,
            },
            shared = {
                252512, 252456, 252514, 252515,
            },
        },
        {
            name = "Bazil Thredd", level = "29", displayID = 1621,
            loot = {
                273827, 273824, 273825, 273829, 252824, 253976, 253986, 251350, 251351, 251352, 251353, 251354,
                252814, 252815, 252816, 252817, 252818, 252819, 253978, 253980, 253982, 253984,
            },
            shared = {
                252455, 252456, 252515,
            },
        },
        {
            name = "Bruegal Ironknuckle", level = "26", tag = "Rare", displayID = 2142,
            loot = {
                3228, 2941, 2942, 251350, 251351, 251352, 251353, 251354, 252814, 252816, 252817, 252818,
                252819, 253976, 253978, 253980, 253984, 253986,
            },
        },
    },
    [16732] = { -- Excavation Site: Wetlands
        {
            name = "Saltspine", level = "28", displayID = 144209,
            loot = {
                273024, 273022, 273023,
            },
        },
        {
            name = "Shadetooth", level = "29", displayID = 144210,
            loot = {
                273025, 273026, 273027, 273106,
            },
        },
        {
            name = "Highland Horror", level = "28", tag = "Optional", displayID = 9010, trackInRun = true,
            loot = {270180},
        },
        {
            name = "Relic Guardian", level = "31", displayID = 144224,
            loot = {
                273028, 273029, 273030, 270866, 273097,
            },
        },
    },
    [16544] = { -- City of Dalaran
        {
            name = "Atrexis the Grave Knight", level = "29", displayID = 145787,
            loot = {
                273032, 273036, 273033,
            },
        },
        {
            name = "Arcane Anomaly", level = "30", displayID = 129891,
            loot = {
                273034, 273031, 273035,
            },
        },
        {
            name = "Fel Ancient", level = "32", displayID = 129894,
            loot = {
                273037, 273039, 273038,
            },
        },
        {
            name = "Unstable Sentinel", level = "31", displayID = 129954,
            loot = {
                273046, 273047, 273048, 273099,
            },
        },
        {
            name = "Mana Devourer", level = "31", displayID = 129895,
            loot = {
                273041, 273040, 273042,
            },
        },
        {
            name = "Arcanic Enigma", level = "30", displayID = 129900,
            loot = {
                273045, 273044, 273043,
            },
        },
        {
            name = "Lyn the Ignored", tag = "Rare", summoned = true, displayID = 130235,
            loot = {
                273055, 273054, 273053,
            },
        },
        {
            name = "Shade of the Archmage", level = "33", displayID = 130061,
            loot = {
                273052, 273049, 273051, 273103,
            },
        },
    },
    [721] = { -- Gnomeregan
        {
            name = "Grubbis", level = "32", displayID = 144378,
            loot = {
                9445, 274043, 274042, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817,
                252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986,
            },
        },
        {
            name = "Viscous Fallout", level = "30", displayID = 5497,
            loot = {
                9452, 9453, 9454, 7091, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816,
                252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986,
            },
        },
        {
            name = "Electrocutioner 6000", level = "32", displayID = 6915,
            loot = {
                9446, 9447, 9448, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817,
                252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986,
            },
        },
        {
            name = "Crowd Pummeler 9-60", level = "32", displayID = 6774,
            loot = {
                9449, 9450, 274068, 274049, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816,
                252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986,
            },
        },
        {
            name = "Mekgineer Thermaplugg", level = "34", displayID = 6980,
            loot = {
                9458, 9459, 9461, 9492, 4408, 4409, 4410, 4411, 4412, 4413, 4414, 4415,
                4416, 4417, 6672, 6716, 7192, 7742, 7560, 251350, 251351, 251352, 251353, 251354,
                252814, 252815, 252816, 252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986,
            },
        },
        {
            name = "Dark Iron Ambassador", level = "33", tag = "Rare", displayID = 6669,
            loot = {
                9455, 9456, 9457, 251350, 251351, 251352, 251353, 252814, 252816, 253976, 253978, 253980,
                253984,
            },
        },
    },
    [491] = { -- Razorfen Kraul
        {
            name = "Roogug", level = "28", displayID = 6110,
            loot = {
                274155, 274149, 274152, 6841, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816,
                252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986,
            },
            shared = {
                252512,
            },
        },
        {
            name = "Aggem Thorncurse", level = "30", displayID = 6097,
            loot = {
                6681, 274158, 274159, 252820, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816,
                252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986,
            },
            shared = {
                252512, 252455,
            },
        },
        {
            name = "Death Speaker Jargba", level = "30", displayID = 4644,
            loot = {
                2816, 6685, 6682, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817,
                252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986,
            },
            shared = {
                252512, 252515,
            },
        },
        {
            name = "Overlord Ramtusk", level = "32", displayID = 4652,
            loot = {
                6687, 6686, 274161, 251379, 252821, 251350, 251351, 251352, 251353, 251354, 252814, 252815,
                252816, 252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986,
            },
            shared = {
                252512, 252513, 252515,
            },
        },
        {
            name = "Agathelos the Raging", level = "33", displayID = 2450,
            loot = {
                6691, 6690, 274160, 251378, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816,
                252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986,
            },
            shared = {
                252512, 252513, 252455,
            },
        },
        {
            name = "Charlga Razorflank", level = "33", displayID = 4642,
            loot = {
                6693, 6694, 6692, 273103, 17008, 274463, 251350, 251351, 251352, 251353, 251354, 252814,
                252815, 252816, 252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986,
            },
            shared = {
                252512, 252455, 252456, 252515,
            },
        },
        {
            name = "Blind Hunter", level = "32", tag = "Rare", displayID = 4735,
            loot = {
                6695, 6697, 6696, 251351, 251352, 251353, 252814, 252815, 252816, 252817, 252818, 252819,
                253976, 253978, 253980, 253982, 253984,
            },
        },
        {
            name = "Earthcaller Halmgar", level = "32", tag = "Rare", displayID = 6102,
            loot = {
                6689, 6688, 251351, 251352, 251353, 252815, 252818, 252819, 253976, 253980, 253984,
            },
            shared = {
                252455, 252514,
            },
        },
    },
    scarletGraveyard = { -- Scarlet Monastery: Graveyard
        {
            name = "Interrogator Vishas", level = "32", displayID = 2044,
            loot = {
                7682, 7683, 274290, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817,
                252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986,
            },
            shared = {
                252513, 252455,
            },
        },
        {
            name = "Azshir the Sleepless", level = "33", tag = "Rare", displayID = 5534,
            loot = {
                7709, 7708, 7731, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817,
                252819, 253976, 253980, 253982, 253984, 253986,
            },
            shared = {
                252512, 252456,
            },
        },
        {
            name = "Fallen Champion", level = "33", tag = "Rare", displayID = 5230,
            loot = {
                7691, 7690, 7689, 251350, 251352, 251353, 251354, 252818, 252819, 253976, 253982, 253986,
            },
            shared = {
                252513,
            },
        },
        {
            name = "Ironspine", level = "33", tag = "Rare", displayID = 5231,
            loot = {
                7688, 7687, 7686, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817,
                252818, 253976, 253978, 253980, 253984, 253986,
            },
        },
        {
            name = "Bloodmage Thalnos", level = "34", displayID = 11396,
            loot = {
                7685, 7684, 274291, 252822, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816,
                252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986,
            },
            shared = {
                252513, 252455,
            },
        },
    },
    scarletLibrary = { -- Scarlet Monastery: Library
        {
            name = "Houndmaster Loksey", level = "34", displayID = 2040,
            loot = {
                7756, 3456, 7710, 274292, 273109, 251350, 251351, 251352, 251353, 251354, 252814, 252815,
                252816, 252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986,
            },
        },
        {
            name = "Arcanist Doan", level = "37", displayID = 5266,
            loot = {
                7714, 7713, 274293, 7712, 7711, 274294, 7146, 251398, 251399, 251400, 251401, 251402,
                252843, 252844, 252845, 252846, 252847, 252896, 252897, 252898, 252899, 254038, 254040, 254042,
                254044, 254046, 254048,
            },
        },
    },
    drowned = { -- The Drowned City
        partial = true,
        {
            name = "Zul'Alai", level = "37", displayID = 144475,
            loot = {
                274599, 274598, 274600,
            },
            shared = {
                271718,
            },
        },
        {
            name = "Var'Taka", level = "38", displayID = 144487,
            loot = {
                274602, 274601, 274613,
            },
            shared = {
                271718,
            },
        },
        {
            name = "Captain Dreadrise", level = "38", displayID = 142144,
            loot = {
                274604, 274605, 274603,
            },
            shared = {
                271718,
            },
        },
        {
            name = "Deathless Marrow", level = "39", displayID = 142245,
            loot = {
                274606, 274614, 274607, 276894,
            },
            shared = {
                271718,
            },
        },
        {
            name = "Primeval Elemental", level = "38", tag = "Optional", displayID = 143898, trackInRun = true,
            loot = {
                274612, 274611, 274615,
            },
            shared = {
                271718,
            },
        },
        {
            name = "Gill", level = "38", tag = "Rare", displayID = 144023,
            loot = {
                286646, 286649,
            },
            shared = {
                271718,
            },
        },
        {
            name = "Umbra", level = "38", tag = "Rare", displayID = 144022,
            loot = {
                286662, 286658,
            },
        },
        {
            name = "\"Pyromancer\" Braxton", level = "38", tag = "Rare", displayID = 142457,
            loot = {
                286650, 286651,
            },
        },
        {
            name = "Min'loth the Serpent", level = "40", displayID = 142322,
            loot = {
                274610, 274608, 274609,
            },
            shared = {
                271718,
            },
        },
    },
    scarletArmory = { -- Scarlet Monastery: Armory
        {
            name = "Herod", level = "40", displayID = 2041,
            loot = {
                7718, 7719, 7717, 10330, 274295, 251398, 251399, 251400, 251401, 251402, 252843, 252844,
                252845, 252846, 252847, 252896, 252897, 252898, 252899, 254038, 254040, 254042, 254044, 254046,
                254048,
            },
        },
    },
    scarletCathedral = { -- Scarlet Monastery: Cathedral
        partial = true,
        {
            name = "High Inquisitor Fairbanks", level = "40", displayID = 2605,
            loot = {
                19507, 19508, 19509, 251398, 251399, 251400, 251401, 251402, 252843, 252844, 252845, 252846,
                252847, 252896, 252897, 252898, 252899, 254038, 254040, 254042, 254046, 254048,
            },
        },
        {
            name = "Scarlet Commander Mograine", level = "42", displayID = 2042,
            loot = {
                7726, 7724, 7723, 10330, 251398, 251399, 251400, 251401, 251402, 252843, 252844, 252845,
                252846, 252847, 252896, 252897, 252898, 252899, 254038, 254040, 254042, 254044, 254046, 254048,
            },
        },
        {
            name = "High Inquisitor Whitemane", level = "42", displayID = 2043,
            loot = {
                7722, 7720, 7721, 251398, 251399, 251400, 251401, 251402, 252843, 252844, 252845, 252846,
                252847, 252896, 252898, 252899, 254040, 254042, 254044, 254046, 254048,
            },
        },
    },
    [722] = { -- Razorfen Downs
        partial = true,
        {
            name = "Tuten'kash", level = "40", summoned = true, displayID = 7845,
            loot = {
                10776, 10775, 10777, 251398, 254042, 254040, 251402, 254038, 254046, 252844, 252846, 251401,
                252896, 252847, 252843, 254048, 252845, 251399, 251400,
            },
        },
        {
            name = "Plaguemaw the Rotting", level = "40", displayID = 6124,
            loot = {
                10760, 10766, 274380, 254042, 254038, 252845, 254044, 254040, 251398, 251401, 252844, 252897,
                252896, 252847, 252899, 252843, 252898, 252846, 251399, 251400,
            },
        },
        {
            name = "Mordresh Fire Eye", level = "39", displayID = 8055,
            loot = {
                10770, 10769, 10771, 254044, 254042, 252843, 251402, 254040, 252847, 254048, 252898, 252896,
                254046, 252897, 252845, 251398, 251401, 251399, 254038, 252846, 251400,
            },
        },
        {
            name = "Glutton", level = "40", displayID = 7864,
            loot = {
                10772, 10774, 274385, 251402, 252846, 254038, 252843, 252897, 252896, 252845, 254044, 252847,
                254048, 252844, 254042, 254046, 252899, 251398, 251401, 251400,
            },
        },
        {
            name = "Ragglesnout", level = "37", tag = "Rare", displayID = 11382,
            loot = {
                10758, 10767, 10768, 251399, 252897, 254038, 252899, 252843, 252898, 252845,
            },
        },
        {
            name = "Amnennar the Coldbringer", level = "41", displayID = 7971,
            loot = {
                10762, 10763, 10764, 10765, 10761, 274381, 252899, 252896, 251402, 254044, 254042, 252847,
                252843, 252845, 251401, 251400, 254040, 252898, 252846, 252897, 251398,
            },
        },
    },
    [17780] = { -- Krol'dok Stronghold
        partial = true,
        {
            name = "Slavecrusher Grox", level = "42", displayID = 141217,
            loot = {
                274996, 274997, 274995, 273101,
            },
        },
        {
            name = "Twilight Commander Zarmok", level = "43", displayID = 141219,
            loot = {
                275000, 274998, 274999,
            },
        },
        {
            name = "War Handler Ashka", level = "43", displayID = 141443,
            loot = {
                275001, 275002, 275003,
            },
        },
        {
            name = "Nar'gurk", level = "44", displayID = 141215,
            loot = {
                275004, 275005, 275006,
            },
        },
        {
            name = "Bossman Toof", level = "42", displayID = 14424,
            loot = {
                286430, 286429, 286428,
            },
        },
        {
            name = "Kroog", level = "41", tag = "Rare", displayID = 17273,
            loot = {
                279863, 279857,
            },
        },
        {
            name = "Overlord Mugg", level = "45", displayID = 141218,
            loot = {
                275009, 275007, 275008, 275010,
            },
        },
    },
    [1337] = { -- Uldaman
        partial = true,
        {
            name = "Revelosh", level = "40", displayID = 5945,
            loot = {
                9389, 9388, 9387, 9390,
            },
        },
        {
            name = "The Lost Dwarves", level = "41", faction = "Horde", displayID = 5710,
            loot = {
                9400, 9401, 9398, 9394, 9403, 9404, 9399, 251400, 252896,
            },
        },
        {
            name = "Ironaya", level = "40", displayID = 6089,
            loot = {
                9407, 9409, 9408, 274484,
            },
        },
        {
            name = "Obsidian Sentinel", level = "42", displayID = 5285,
            -- Forever player reports confirmed the loot returned on November 24.
            loot = {274430, 274428, 274425, 274485, 251400},
        },
        {
            name = "Ancient Stone Keeper", level = "44", displayID = 10798,
            loot = {
                9410, 9411, 274431,
            },
        },
        {
            name = "Galgann Firehammer", level = "45", displayID = 6059,
            loot = {
                11311, 11310, 9419, 9412, 251402,
            },
        },
        {
            name = "Grimlok", level = "45", displayID = 11165,
            loot = {
                9415, 9414, 9416,
            },
        },
        {
            name = "Archaedas", level = "47", displayID = 5988,
            loot = {
                11118, 9413, 9418, 274432, 252868, 254100, 252871, 254096, 254106, 252870, 252919, 251404,
                251405,
            },
        },
    },
    [1176] = { -- Zul'Farrak
        partial = true,
        {
            name = "Theka the Martyr", level = "46", displayID = 6696,
            loot = {
                274641, 274639, 274638, 254098, 254096, 252920, 251403,
            },
        },
        {
            name = "Antu'sul", level = "48", displayID = 7353,
            loot = {
                9640, 9639, 9641, 9379, 9484, 251407, 252920, 252869, 252868, 252870, 251403, 251405,
            },
        },
        {
            name = "Witch Doctor Zum'rah", level = "46", displayID = 6434,
            loot = {
                18082, 18083, 274642, 252868, 252918, 252869, 251403, 252871, 254106, 252870, 251404, 251405,
            },
        },
        {
            name = "Nekrum Gutchewer", level = "45", displayID = 6690,
            loot = {
                274644, 274645, 274643, 252871, 252868, 251400,
            },
        },
        {
            name = "Shadowpriest Sezz'ziz", level = "47", displayID = 6441,
            loot = {
                9470, 9473, 9474, 9475, 254102, 251404, 254098, 252919, 252918, 251407, 251403,
            },
        },
        {
            name = "Sergeant Bly", level = "45", displayID = 6433,
            loot = {
                274646, 274647, 274648, 8548, 252896, 251399, 251400, 251402,
            },
        },
        {
            name = "Hydromancer Velratha", level = "46", displayID = 6685,
            loot = {
                274653, 274651, 274652,
            },
        },
        {
            name = "Gahz'rilla", level = "46", tag = "Summoned", displayID = 7271,
            loot = {
                9467, 9469, 274657, 254096, 252871, 254106, 254098, 252867, 252868, 252869,
            },
        },
        {
            name = "Zerillis", level = "45", tag = "Rare", displayID = 9293,
            loot = {
                274658, 12470, 251400,
            },
        },
        {
            name = "Sandarr Dunereaver", level = "45", tag = "Rare", displayID = 9291,
            loot = {
                274660, 274659,
            },
        },
        {
            name = "Dustwraith", level = "45", tag = "Rare", displayID = 9292,
            loot = {
                12471, 12469, 251399,
            },
        },
        {
            name = "Ruuzlu", level = "46", displayID = 6687,
            loot = {
                274654, 274655, 9511, 252919, 254100, 252869, 254102, 254096, 252870, 252918, 251407, 251405,
            },
        },
        {
            name = "Chief Ukorz Sandscalp", level = "48", displayID = 6439,
            loot = {
                9476, 9477, 9478, 9479, 11086, 254100, 254096, 254102, 251407, 254098, 252871, 252867,
                254106, 251404, 251405,
            },
        },
    },
    [2100] = { -- Maraudon
        partial = true,
        {
            name = "Noxxion", level = "48", displayID = 11172,
            loot = {
                17744, 17746, 17745, 254100, 254096, 252918, 251405,
            },
        },
        {
            name = "Razorlash", level = "48", displayID = 12389,
            loot = {
                17748, 17749, 17750, 17751, 252869, 254100, 254096, 252871, 251407,
            },
        },
        {
            name = "Lord Vyletongue", level = "47", displayID = 12334,
            loot = {
                17752, 17754, 17755, 275864,
            },
        },
        {
            name = "Meshlok the Harvester", level = "48", tag = "Rare", displayID = 9014,
            loot = {
                17767, 17741, 17742, 251407,
            },
        },
        {
            name = "Celebras the Cursed", level = "49", displayID = 12350,
            loot = {
                17738, 17739, 17740, 251405, 254098, 252920, 252868,
            },
        },
        {
            name = "Landslide", level = "50", displayID = 12293,
            loot = {
                17943, 17736, 17737, 17734, 252868, 252918, 254098, 252867, 254106, 252920, 252919, 251404,
            },
        },
        {
            name = "Tinkerer Gizlock", level = "50", displayID = 7125,
            loot = {
                17717, 17718, 17719, 254098, 252867, 254106, 252920, 252868, 251404,
            },
        },
        {
            name = "Rotgrip", level = "50", displayID = 13589,
            loot = {
                17732, 17728, 17730, 252918, 254102, 254100, 252919,
            },
        },
        {
            name = "Princess Theradras", level = "51", displayID = 12292,
            loot = {
                17713, 17714, 17707, 17715, 17766, 17710, 17711, 17780, 254100, 252868, 252869, 251407,
                251403,
            },
        },
    },
    alcaz = { -- Alcaz Prison
        partial = true,
        {
            name = "Overseer Wrex", level = "50", displayID = 7914,
            loot = {
                276733, 276734, 276732,
            },
        },
        {
            name = "The Questioner", level = "51", displayID = 140092,
            loot = {
                276742, 276743, 276741, 274029,
            },
        },
        {
            name = "Tidemistress Ca'zass", level = "50", displayID = 4973,
            loot = {
                276735, 276736, 276737, 273883,
            },
        },
        {
            name = "Katerina the Cleaner", level = "52", displayID = 2317,
            loot = {
                276739, 276738, 276740,
            },
        },
        {
            name = "Blazeroar", level = "53", displayID = 6374,
            loot = {
                276744, 276745, 276746, 276890,
            },
        },
    },
    [1477] = { -- Sunken Temple
        partial = true,
        {
            name = "Altar Bosses", displayID = 6698,
            loot = {
                10783, 10784, 10787, 10785, 10786, 10788,
            },
        },
        {
            name = "Gasher", level = "51", displayID = 6698,
            loot = {
                10783, 10784, 10787, 10785, 10786, 10788,
            },
        },
        {
            name = "Hukku", level = "52", displayID = 6702,
            loot = {
                10783, 10784, 10787, 10785, 10786, 10788,
            },
        },
        {
            name = "Loro", level = "51", displayID = 6700,
            loot = {
                10783, 10784, 10787, 10785, 10786, 10788,
            },
        },
        {
            name = "Mijan", level = "52", displayID = 6707,
            loot = {
                10783, 10784, 10787, 10785, 10786, 10788,
            },
        },
        {
            name = "Zolo", level = "51", displayID = 6699,
            loot = {
                10783, 10784, 10787, 10785, 10786, 10788,
            },
        },
        {
            name = "Zul'Lor", level = "52", displayID = 6701,
            loot = {
                10783, 10784, 10787, 10785, 10786, 10788,
            },
        },
        {
            name = "Atal'alarion", level = "50", summoned = true, displayID = 7873,
            loot = {
                10800, 10798, 10799,
            },
        },
        {
            name = "Morphaz & Hazzas", level = "52-53", displayID = 7975,
            loot = {
                10795, 10796, 10797, 12243, 12463, 12464, 12465, 12466, 20019, 20022, 20025, 20085,
            },
        },
        {
            name = "Jammal'an the Prophet", level = "54", displayID = 6708,
            loot = {
                10806, 10807, 10808, 254102, 252919, 252918, 252869, 251405, 273119,
            },
        },
        {
            name = "Ogom the Wretched", level = "53", displayID = 6709,
            loot = {
                10804, 10803, 10805,
            },
        },
        {
            name = "Dreamscythe & Weaver", level = "51-53", displayID = 7553,
            loot = {
                10795, 10796, 10797, 12243, 12463, 12464, 12465, 12466,
            },
        },
        {
            name = "Shade of Eranikus", level = "55", displayID = 7806,
            loot = {
                10829, 10833, 10835, 10836, 10828, 10837, 10847, 254106, 252919, 251403, 10454,
            },
        },
        {
            name = "Avatar of Hakkar", level = "55", summoned = true, displayID = 8053,
            loot = {
                12462, 10838, 10842, 10843, 10844, 10845, 10846, 252871, 10663,
            },
        },
    },
    [1584] = { -- Blackrock Depths
        partial = true,
        {
            name = "High Interrogator Gerstahn", level = "52", displayID = 8761,
            loot = {
                11624, 11625, 11626, 22240,
            },
        },
        {
            name = "Lord Roccor", level = "51", displayID = 5781,
            loot = {
                11632, 11631, 22234, 22397, 11630, 11813,
            },
        },
        {
            name = "Houndmaster Grebmar", level = "52", displayID = 9212,
            loot = {
                11627, 11623, 11628, 11629,
            },
        },
        {
            name = "Gorosh the Dervish", level = "56", displayID = 8760,
            loot = {
                11726, 22257, 22266, 22271,
            },
        },
        {
            name = "Grizzle", level = "54", displayID = 7873,
            loot = {
                11702, 11703, 11722, 22270, 277117, 11610,
            },
        },
        {
            name = "Eviscerator", level = "54", displayID = 523,
            loot = {
                11679, 11685, 11686, 11730,
            },
        },
        {
            name = "Ok'thor the Breaker", level = "53", displayID = 11538,
            loot = {
                11662, 11665, 11824, 11728,
            },
        },
        {
            name = "Anub'shiah", level = "54", displayID = 3004,
            loot = {
                11675, 11677, 11678, 11731,
            },
        },
        {
            name = "Hedrum the Creeper", level = "53", displayID = 8271,
            loot = {
                11633, 11634, 11635, 11729,
            },
        },
        {
            name = "Theldren", level = "60", tag = "Rare", summoned = true, displayID = 15981,
            loot = {
                22330, 22305, 22317, 22318,
            },
        },
        {
            name = "Pyromancer Loregrain", level = "52", displayID = 8762,
            loot = {
                11747, 11748, 11749, 11750, 11207,
            },
        },
        {
            name = "Fineous Darkvire", level = "54", displayID = 8704,
            loot = {
                11841, 11842, 11839, 22223, 11840,
            },
        },
        {
            name = "Warder Stilgiss", level = "56", displayID = 9089,
            loot = {
                11782, 11783, 11784, 22241, 11755, 22242,
            },
        },
        {
            name = "Verek", level = "55", tag = "Rare", displayID = 9019,
            loot = {11755, 22242, 276884},
        },
        {
            name = "Lord Incendius", level = "55", displayID = 1204,
            loot = {
                11764, 11765, 11766, 11767, 11768,
            },
        },
        {
            name = "Bael'Gar", level = "54", displayID = 12162,
            loot = {
                11802, 11803, 11805, 11807,
            },
        },
        {
            name = "General Angerforge", level = "57", displayID = 8756,
            loot = {
                11816, 11820, 11821, 11817, 11810,
            },
        },
        {
            name = "Golem Lord Argelmach", level = "57", displayID = 8759,
            loot = {
                11822, 11823, 11669, 11819, 273113,
            },
        },
        {
            name = "Hurley Blackbreath", level = "55", displayID = 8658,
            loot = {
                18044, 18043, 22275, 11735,
            },
        },
        {
            name = "Phalanx", level = "55", displayID = 8177,
            loot = {
                11745, 11744, 22212, 11746, 11743, 276879,
            },
        },
        {
            name = "Ribbly Screwspigot", level = "53", displayID = 8667,
            loot = {
                11742, 2662, 2663, 11612,
            },
        },
        {
            name = "Plugger Spazzring", level = "55", displayID = 8652,
            loot = {
                12793, 12791, 276877, 18653,
            },
        },
        {
            name = "Ambassador Flamelash", level = "57", displayID = 8329,
            loot = {
                11812, 11814, 11809, 11832, 11808, 273122,
            },
        },
        {
            name = "Panzor the Invincible", level = "57", tag = "Rare", displayID = 8270,
            loot = {
                11787, 11786, 11785, 22245,
            },
        },
        {
            name = "The Seven", level = "57", displayID = 8687,
            loot = {
                11920, 11921, 11922, 11926, 11927, 11923, 11925, 11929,
            },
        },
        {
            name = "Magmus", level = "57", displayID = 12162,
            loot = {
                11935, 22208, 22395, 22400, 11746, 277129,
            },
        },
        {
            name = "Princess Moira Bronzebeard", level = "58", tag = "Optional", displayID = 8705, trackInRun = true,
            loot = {
                12553, 12554, 12556, 12557,
            },
        },
        {
            name = "Emperor Dagran Thaurissan", level = "59", displayID = 8807,
            loot = {
                11684, 11815, 11924, 11928, 11930, 11931, 11932, 11933, 11934, 22204, 22207,
            },
        },
    },
    lbrs = { -- Lower Blackrock Spire
        partial = true,
        {
            name = "Spirestone Butcher", level = "57", tag = "Rare", displayID = 11574,
            loot = {
                12608, 13286,
            },
        },
        {
            name = "Spirestone Battle Lord", level = "58", tag = "Rare", displayID = 11576,
            loot = {
                13284, 13285,
            },
        },
        {
            name = "Spirestone Lord Magus", level = "58", tag = "Rare", displayID = 11578,
            loot = {
                13283, 13282, 13261,
            },
        },
        {
            name = "Highlord Omokk", level = "59", displayID = 11565,
            loot = {
                12336, 13166, 13167, 13168, 13169, 13170, 16670,
            },
        },
        {
            name = "Shadow Hunter Vosh'gajin", level = "58", displayID = 9732,
            loot = {
                13255, 12626, 16712, 13257, 12651, 12653, 12654,
            },
        },
        {
            name = "War Master Voone", level = "59", displayID = 9733,
            loot = {
                12335, 13177, 13179, 16676, 12582, 22231, 13173,
            },
        },
        {
            name = "Mor Grayhoof", tag = "Rare", summoned = true, displayID = 15997, trackInRun = false,
            loot = {
                22306, 22319, 22322, 22325, 22398,
            },
        },
        {
            name = "Mother Smolderweb", level = "59", displayID = 9929,
            loot = {
                13244, 16715, 13213, 13183, 249521,
            },
        },
        {
            name = "Crystal Fang", level = "60", tag = "Rare", displayID = 9755,
            loot = {
                13185, 13184, 13218,
            },
        },
        {
            name = "Urok Doomhowl", level = "60", summoned = true, displayID = 11583,
            loot = {
                13258, 13259, 22232, 13178, 13053,
            },
        },
        {
            name = "Bannok Grimaxe", level = "59", tag = "Rare", displayID = 9668,
            loot = {
                12634, 12637, 12621, 12838,
            },
        },
        {
            name = "Burning Felguard", tag = "Rare", displayID = 5047, trackInRun = false,
            loot = {
                13181, 13182,
            },
        },
        {
            name = "Quartermaster Zigris", level = "59", displayID = 9738,
            loot = {
                13252, 13253, 16673, 16680, 16683, 16696, 16703, 16713, 16735, 16716, 12835, 273115,
            },
        },
        {
            name = "Halycon", level = "59", displayID = 9567,
            loot = {
                13212, 13211, 13210, 22313,
            },
        },
        {
            name = "Gizrul the Slavener", level = "60", displayID = 9564,
            loot = {
                13206, 13205, 13208, 16718,
            },
        },
        {
            name = "Ghok Bashguud", level = "59", tag = "Rare", displayID = 11809,
            loot = {
                13203, 13204, 13198,
            },
        },
        {
            name = "Overlord Wyrmthalak", level = "60", displayID = 8711,
            loot = {
                12337, 13161, 13162, 13163, 13164, 16679, 22321, 13143,
            },
        },
    },
    ubrs = { -- Upper Blackrock Spire
        partial = true,
        {
            name = "Pyroguard Emberseer", level = "60", displayID = 2172,
            loot = {
                12905, 12926, 12927, 12929, 16672, 249520,
            },
        },
        {
            name = "Solakar Flamewreath", level = "60", displayID = 9581,
            loot = {
                12589, 12603, 12606, 12609, 16695, 18657,
            },
        },
        {
            name = "Jed Runewatcher", level = "59", tag = "Rare", displayID = 9686,
            loot = {
                12604, 12605, 12930,
            },
        },
        {
            name = "Goraluk Anvilcrack", level = "61", displayID = 10222,
            loot = {
                18048, 13498, 18047, 13502, 12834, 12837, 12728,
            },
        },
        {
            name = "Gyth", level = "62", displayID = 9806,
            loot = {
                12952, 12953, 12960, 16669, 22225, 12871, 13522,
            },
        },
        {
            name = "Warchief Rend Blackhand", level = "62", displayID = 9778,
            loot = {
                12583, 12587, 12590, 12935, 12936, 12939, 12940, 16733, 18102, 18103, 18104, 22247,
            },
        },
        {
            name = "The Beast", level = "62", displayID = 10193,
            loot = {
                12709, 12963, 12964, 12965, 12966, 12967, 12968, 12969, 16729, 22311, 273109,
            },
        },
        {
            name = "Lord Valthalak", level = "62", tag = "Rare", summoned = true, displayID = 14308,
            loot = {
                22335, 22336, 22337, 22339, 22340, 22342, 22343, 22302,
            },
        },
        {
            name = "General Drakkisath", level = "62", displayID = 10115,
            loot = {
                13141, 13098, 13142, 12602, 22253, 22267, 22269, 22268, 16730, 16726, 16674, 16666,
                16706, 16721, 16688, 16690, 16700, 12592, 15730, 13519,
            },
        },
    },
    direMaulEast = { -- Dire Maul: East
        partial = true,
        {
            name = "Pusillin", level = "57", displayID = 7552,
            loot = {
                18316, 18320, 18267,
            },
        },
        {
            name = "Zevrim Thornhoof", level = "57", displayID = 11335,
            loot = {
                18313, 18323, 18319, 18308, 18306,
            },
        },
        {
            name = "Hydrospawn", level = "57", displayID = 5489,
            loot = {
                18322, 18317, 18324, 18305, 18307, 7091,
            },
        },
        {
            name = "Lethtendris", level = "57", displayID = 14378,
            loot = {
                18325, 18311, 18301, 18302, 18354,
            },
        },
        {
            name = "Alzzin the Wildshaper", level = "58", displayID = 14416,
            loot = {
                18309, 18310, 18312, 18314, 18315, 18318, 18321, 18326, 18327, 18328,
            },
        },
        {
            name = "Isalien", tag = "Rare", summoned = true, displayID = 16000,
            loot = {
                22314, 22472, 22315, 22304, 22401, 22345, 21984, 22046,
            },
        },
    },
    direMaulWest = { -- Dire Maul: West
        partial = true,
        {
            name = "Tendris Warpwood", level = "60", displayID = 14383,
            loot = {
                18390, 18393, 18352, 18353, 273120,
            },
        },
        {
            name = "Tsu'zee", level = "59", tag = "Rare", displayID = 11250,
            loot = {
                18387, 18345, 18346,
            },
        },
        {
            name = "Magister Kalendris", level = "60", displayID = 14384,
            loot = {
                18374, 18397, 18371, 18350, 18351, 22309,
            },
        },
        {
            name = "Illyanna Ravenoak", level = "60", displayID = 11270,
            loot = {
                18383, 18386, 18347, 18349,
            },
        },
        {
            name = "Immol'thar", level = "61", displayID = 14173,
            loot = {
                18377, 18379, 18381, 18391, 18385, 18384, 18389, 18394, 18372, 18370,
            },
        },
        {
            name = "Lord Hel'nurath", level = "62", tag = "Optional", summoned = true, displayID = 14556, trackInRun = true,
            loot = {
                18755, 18756, 18754, 18757,
            },
        },
        {
            name = "Prince Tortheldrin", level = "61", displayID = 11256,
            loot = {
                18382, 18395, 18380, 18378, 18396, 18392, 18376, 18375, 18388, 18373,
            },
        },
    },
    direMaulNorth = { -- Dire Maul: North
        partial = true,
        {
            name = "Guard Mol'dar", level = "59", displayID = 11561,
            loot = {
                18494, 18493, 18496, 18497, 18498, 18450, 18451, 18458, 18459, 18460, 18462, 18463,
                18464,
            },
        },
        {
            name = "Stomper Kreeg", level = "59", displayID = 11545,
            loot = {
                18425,
            },
        },
        {
            name = "Guard Fengus", level = "59", displayID = 11561,
            loot = {
                18494, 18493, 18496, 18497, 18498, 18450, 18451, 18458, 18459, 18460, 18462, 18463,
                18464,
            },
        },
        {
            name = "Guard Slip'kik", level = "59", displayID = 11561,
            loot = {
                18494, 18493, 18496, 18497, 18498, 18450, 18451, 18458, 18459, 18460, 18462, 18463,
                18464,
            },
        },
        {
            name = "Captain Kromcrush", level = "61", displayID = 11564,
            loot = {
                18503, 18507, 18502, 18505,
            },
        },
        {
            name = "Cho'Rush the Observer", level = "60", displayID = 11537,
            loot = {
                18483, 18484, 18485, 18490,
            },
        },
        {
            name = "King Gordok", level = "62", displayID = 11583,
            loot = {
                18526, 18525, 18527, 18524, 18521, 18520, 18522, 18523,
            },
        },
    },
    [1216] = { -- Blackmaw Hold
        partial = true,
        {
            name = "Impaan the Imprisoner", level = "57", displayID = 130432,
            loot = {
                280057, 280056, 280058,
            },
        },
        {
            name = "Bonesnout the Unbroken", level = "58", displayID = 130427,
            loot = {
                280059, 280060, 280061,
            },
        },
        {
            name = "Moontouched Wanderer", level = "55", tag = "Rare", displayID = 12235,
            loot = {
                280080, 280079,
            },
        },
        {
            name = "Gortek the Apprentice", level = "55", tag = "Rare", displayID = 145808,
            loot = {
                280077, 280078,
            },
        },
        {
            name = "Tunnelweb Matriarch", level = "55", tag = "Rare", displayID = 2424,
            loot = {
                280085, 280086,
            },
        },
        {
            name = "Sabella No-Eyes", tag = "Rare", displayID = 6829,
            loot = {280083, 280084},
        },
        {
            name = "Mopes", tag = "Rare", displayID = 130499,
            loot = {280081, 280082},
        },
        {
            name = "Withermaw", level = "58", displayID = 140708,
            loot = {
                280063, 280062, 280064,
            },
        },
        {
            name = "Elder Shaman Bloodmane", level = "59", displayID = 130440,
            loot = {
                280070, 280069, 280068,
            },
        },
        {
            name = "Blackmaw Behemoth", level = "59", displayID = 130436,
            loot = {
                280065, 280066, 280067,
            },
        },
        {
            name = "Unbound Spirit", level = "59", displayID = 131644,
            loot = {
                280072, 280073, 280071,
            },
        },
        {
            name = "Varrox Bleakhoof", level = "60", displayID = 130447,
            loot = {
                280076, 280075, 280074,
            },
        },
    },
    stratholmeLiving = { -- Stratholme: Living
        partial = true,
        {
            name = "Skul", level = "58", tag = "Rare", displayID = 2606,
            loot = {
                13394, 13396, 13395,
            },
        },
        {
            name = "Hearthsinger Forresten", level = "57", tag = "Rare", displayID = 10482,
            loot = {
                13378, 13379, 13384, 13383, 16682,
            },
        },
        {
            name = "The Unforgiven", level = "57", displayID = 10771,
            loot = {
                13405, 13404, 13408, 13409, 16717,
            },
        },
        {
            name = "Timmy the Cruel", level = "58", displayID = 571,
            loot = {
                13400, 13402, 13401, 13403, 16724,
            },
        },
        {
            name = "Malor the Zealous", level = "60", tag = "Optional", displayID = 10458, trackInRun = true,
            loot = {
                276398, 276399, 276397, 12845,
            },
        },
        {
            name = "Postmaster Malown", level = "60", tag = "Optional", summoned = true, displayID = 10669, trackInRun = true,
            loot = {
                13392, 13388, 13389, 13391, 13393, 13390,
            },
        },
        {
            name = "Ezra Grimm", level = "61", tag = "Optional", summoned = true, displayID = 10475, trackInRun = true,
            loot = {
                276396, 276395, 276394, 13172, 273129, 273117,
            },
        },
        {
            name = "Crimson Hammersmith", tag = "Optional", summoned = true, displayID = 10637, trackInRun = true,
            loot = {276403, 276404, 276419, 18781, 13351},
        },
        {
            name = "Cannon Master Willey", level = "60", displayID = 10674,
            loot = {
                22403, 13380, 13382, 18721, 13377, 22407, 16708, 13381, 22405, 22404, 22406, 12839,
            },
        },
        {
            name = "Archivist Galford", level = "60", displayID = 10544,
            loot = {
                13387, 13386, 18716, 16692, 13385,
            },
        },
        {
            name = "Balnazzar", level = "62", displayID = 10691,
            loot = {
                13353, 13348, 13358, 13359, 18718, 18720, 13360, 12103, 18717, 13369, 16725, 14512,
                13520,
            },
        },
        {
            name = "Jarien and Sothos", tag = "Rare", summoned = true, displayID = 16018,
            loot = {
                22301, 22327, 22328, 22329, 22334,
            },
        },
    },
    stratholmeUndead = { -- Stratholme: Undead
        partial = true,
        {
            name = "Stonespine", level = "60", tag = "Rare", displayID = 7856,
            loot = {
                13399, 13397, 13954,
            },
        },
        {
            name = "Nerub'enkan", level = "60", displayID = 9793,
            loot = {
                13529, 13508, 16675, 18738, 18739, 18740, 13530, 13531, 13532, 13533,
            },
        },
        {
            name = "Baroness Anastari", level = "59", displayID = 10698,
            loot = {
                16704, 13534, 18728, 18730, 18729, 13514, 13535, 13537, 13538, 13539, 273124,
            },
        },
        {
            name = "Black Guard Swordsmith", level = "61-62", tag = "Optional", summoned = true, displayID = 775, trackInRun = true,
            loot = {276434, 276456, 276455, 18783, 13350},
        },
        {
            name = "Maleki the Pallid", level = "61", displayID = 10546,
            loot = {
                18737, 16691, 13524, 18734, 18735, 13525, 13526, 13527, 13528, 12833,
            },
        },
        {
            name = "Magistrate Barthilas", level = "58", displayID = 10433,
            loot = {
                18722, 13376, 18725, 18727, 18726, 23198,
            },
        },
        {
            name = "Ramstein the Gorger", level = "61", displayID = 12818,
            loot = {
                16737, 13372, 13373, 13374, 13375, 13515, 18723,
            },
        },
        {
            name = "Baron Rivendare", level = "62", displayID = 10729,
            loot = {
                13340, 22408, 22409, 13346, 22412, 13344, 13349, 13361, 13368, 22410, 22411, 13345,
                16678, 16687, 16694, 16709, 16668, 16699, 16719, 16728, 16732, 13251, 13505,
            },
        },
    },
    [2057] = { -- Scholomance
        partial = true,
        {
            name = "Kirtonos the Herald", level = "60", summoned = true, displayID = 143673,
            loot = {
                13960, 13967, 13969, 14024, 13957, 16734, 13955, 13956, 13983,
            },
        },
        {
            name = "Jandice Barov", level = "61", displayID = 11073,
            loot = {
                16701, 14545, 14541, 14548, 18690, 18689, 22394,
            },
        },
        {
            name = "Rattlegore", level = "61", displayID = 12073,
            loot = {
                16711, 14528, 14531, 14537, 14538, 14539, 18686,
            },
        },
        {
            name = "Marduk Blackpool", level = "58", displayID = 10248,
            loot = {
                14576, 18692, 276069, 276071,
            },
        },
        {
            name = "Vectus", level = "60", displayID = 2606,
            loot = {
                14577, 18691, 276073, 276072, 273121,
            },
        },
        {
            name = "Ras Frostwhisper", level = "62", displayID = 7919,
            loot = {
                16689, 14487, 14502, 18694, 18696, 13952, 14340, 14522, 14525, 18693, 13314, 14503,
                18695, 13521, 273112,
            },
        },
        {
            name = "Instructor Malicia", level = "60", displayID = 11069,
            loot = {
                16710, 23201, 23200, 18680, 14614, 14616, 14615, 14611, 14612, 18681, 14637, 14636,
                14640, 14638, 14641, 14624, 14622, 14620, 14623, 14621, 18684, 18682, 18683, 14631,
                14629, 14632, 14633, 14626,
            },
        },
        {
            name = "Doctor Theolen Krastinov", level = "60", displayID = 10901,
            loot = {
                16684, 14617, 23201, 23200, 18680, 14614, 14616, 14615, 14611, 14612, 18681, 14637,
                14636, 14640, 14638, 14641, 14624, 14622, 14620, 14623, 14621, 18684, 18682, 18683,
                14631, 14629, 14632, 14633, 14626, 273118,
            },
        },
        {
            name = "Lorekeeper Polkelt", level = "60", displayID = 11492,
            loot = {
                16705, 23201, 23200, 18680, 14614, 14616, 14615, 14611, 14612, 18681, 14637, 14636,
                14640, 14638, 14641, 14624, 14622, 14620, 14623, 14621, 18684, 18682, 18683, 14631,
                14629, 14632, 14633, 14626,
            },
        },
        {
            name = "The Ravenian", level = "60", displayID = 10433,
            loot = {
                16716, 23201, 23200, 18680, 14614, 14616, 14615, 14611, 14612, 18681, 14637, 14636,
                14640, 14638, 14641, 14624, 14622, 14620, 14623, 14621, 18684, 18682, 18683, 14631,
                14629, 14632, 14633, 14626,
            },
        },
        {
            name = "Lord Alexei Barov", level = "60", displayID = 11072,
            loot = {
                16722, 23201, 23200, 18680, 14614, 14616, 14615, 14611, 14612, 18681, 14637, 14636,
                14640, 14638, 14641, 14624, 14622, 14620, 14623, 14621, 18684, 18682, 18683, 14631,
                14629, 14632, 14633, 14626,
            },
        },
        {
            name = "Lady Illucia Barov", level = "60", displayID = 11835,
            loot = {
                23201, 23200, 18680, 14614, 14616, 14615, 14611, 14612, 18681, 14637, 14636, 14640,
                14638, 14641, 14624, 14622, 14620, 14623, 14621, 18684, 18682, 18683, 14631, 14629,
                14632, 14633, 14626,
            },
        },
        {
            name = "Darkmaster Gandling", level = "61", displayID = 11070,
            loot = {
                16677, 16686, 16731, 16698, 16693, 16720, 16707, 13951, 13398, 13938, 13944, 13953,
                13964, 22433, 13937, 16667, 16727, 14514, 13501,
            },
        },
        {
            name = "Death Knight Darkreaver", level = "62", tag = "Rare", summoned = true, displayID = 14591,
            loot = {
                18758, 18759, 18760, 18761, 18749, 18880,
            },
        },
        {
            name = "Kormok", level = "60", tag = "Rare", summoned = true, displayID = 16020,
            loot = {
                22332, 22303, 22326, 22331, 22333, 21984, 22046,
            },
        },
    },
    [16985] = { -- Shaper's Terrace
        partial = true,
        {
            name = "Titanosaur", level = "61", displayID = 142989,
            loot = {
                280009, 280011, 280010,
            },
        },
        {
            name = "Venomridge", level = "61", displayID = 144511,
            loot = {
                280015, 280017, 280016,
            },
        },
        {
            name = "Thunderhoof", level = "61", displayID = 144514,
            loot = {
                280018, 280020, 280019,
            },
        },
        {
            name = "Direhorn Matriarch", level = "61", displayID = 144515,
            loot = {
                280045, 280022, 280021,
            },
        },
        {
            name = "Cinder", level = "61", displayID = 143035,
            loot = {
                280029, 280028,
            },
        },
        {
            name = "Bolt", level = "62", displayID = 143063,
            loot = {
                280031, 280032,
            },
        },
        {
            name = "Snowtalon", level = "62", displayID = 143122,
            loot = {
                280026, 280027,
            },
        },
        {
            name = "King Op", tag = "Rare", displayID = 143129,
            loot = {280026, 280027},
        },
        {
            name = "Vitrix", level = "62", displayID = 147098,
            loot = {
                280032, 280026, 280031, 280029, 280027, 280028,
            },
        },
        {
            name = "Izha'Rel and Tor'Rel", level = "61", displayID = 143040,
            loot = {
                280014, 280013, 280012,
            },
        },
        {
            name = "Nanaya", level = "62", displayID = 143832,
            loot = {
                280023, 280025, 273128, 280024, 273116,
            },
        },
    },
}
