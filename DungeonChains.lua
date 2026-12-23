local _, addon = ...
local questData = addon.QuestData
local questInfo = addon.foreverQuestInfo or {}
local unavailableStatus = "Currently unavailable"

local function IsUnavailable(id)
    local info = questInfo[id]
    return info and info.status == "unavailable"
end

local catalogueQuests = addon.foreverDungeonQuests or {}
local questOverrides = addon.foreverDungeonQuestOverrides or {}
local catalogueObjectives = addon.foreverDungeonObjectives or {}
local trackingQuests = addon.foreverDungeonTrackingQuests or {}
local outdoorQuests = addon.foreverDungeonOutdoorQuests or {}
local weeklyQuests = addon.foreverDungeonWeeklies or {}

local drownedCityName = "The Drowned City"

-- The guide index supplies membership and display order. Questie supplies the actual links and requirements.
-- https://www.wowhead.com/forever/guide/the-drowned-city-dungeon-overview-location-rewards
local drownedCity = {
    Alliance = {203, 204, 207, 205, 95786, 95787, 95788, 97130, 95789, 95791, 95799, 95798,
        name = drownedCityName, area = "drowned", grouped = true},
    Horde = {629, 95748, 95770, 95773, 95775, 95776, 96774, 95789, 95791, 96078,
        name = drownedCityName, area = "drowned", grouped = true},
}
local dungeonQuests = {
    [95775] = true, [95776] = true, [95787] = true, [95788] = true,
    [95789] = true, [95791] = true, [96774] = true, [97130] = true,
}
local finalHandIns = {[95775] = 96078, [95787] = 95799, [95788] = 95798}

-- Pickup and hand-in locations for the Forever Drowned City quests.
local dibbs = "Loremaster Dibbs, Southshore, Hillsbrad Foothills"
local yohwa = "Sergeant Yohwa, Rebel Camp, Stranglethorn Vale"
local nimetz = "Brother Nimetz, Rebel Camp, Stranglethorn Vale"
local kinweelay = "Kin'weelay, Grom'gol Base Camp, Stranglethorn Vale"
local aggroGosh = "Commander Aggro'gosh, Grom'gol Base Camp, Stranglethorn Vale"
local krazek = "Krazek, Booty Bay, Stranglethorn Vale"
local questLocations = {
    [203] = {yohwa}, [204] = {yohwa}, [207] = {nimetz}, [205] = {nimetz}, [95786] = {nimetz, dibbs},
    [629] = {kinweelay}, [95748] = {kinweelay}, [95770] = {kinweelay}, [95775] = {kinweelay},
    [95773] = {aggroGosh}, [95776] = {aggroGosh}, [95787] = {dibbs}, [95788] = {dibbs},
    [95789] = {krazek}, [95791] = {krazek}, [96774] = {"Mazu'kon, Mulgore"},
    [97130] = {"Archmage Timear, Dalaran, Alterac Mountains"},
    [95799] = {dibbs, "Historian Karnik, Hall of Explorers, Ironforge"},
    [95798] = {dibbs, "Abra Cadabra, Dalaran"},
    [96078] = {kinweelay, "Master Gadrin, Sen'jin Village, Durotar"},
}
local questObjectives = {
    [203] = "Kill 15 Kurzen Jungle Fighters.",
    [204] = "Bring 7 Jungle Remedies and 1 Venom Fern Extract to Sergeant Yohwa.",
    [207] = "Find the four Troll Legends at the tablets along the coast and in the Vile Reef.",
    [205] = "Bring 4 Skullsplitter Fetishes to Brother Nimetz.",
    [95786] = "Deliver the Savage Coast Report Bundle to Loremaster Dibbs in Southshore.",
    [629] = "Bring a Tablet Shard to Kin'weelay.",
    [95748] = "Make a rubbing of the Third Troll Legend tablet.",
    [95770] = "Find the cavern entrance near the Vile Reef and report back to Kin'weelay.",
    [95773] = "Collect 10 Brinescale Tridents from Brinescale Skirmishers.",
    [95775] = "Make rubbings of the four Tablets of I'lalai inside the Drowned City.",
    [95776] = "Defeat Var'Taka in the Drowned City.",
    [95787] = "Make rubbings of the four Tablets of I'lalai inside the Drowned City.",
    [95788] = "Collect 5 I'lalai Fetishes from trolls in the Drowned City.",
    [95789] = "Collect 10 Voodoo-Infused Artifacts from Saltseer pirates in the Drowned City.",
    [95791] = "Defeat Captain Dreadrise and 3 Saltseer Coroners in the Drowned City.",
    [96774] = "Recover an Ancient Gurubashi Idol from the Drowned City.",
    [97130] = "Recover an Ancient Gurubashi Idol from the Drowned City.",
    [95799] = "Deliver Dibbs' I'lalai translations to Historian Karnik in Ironforge.",
    [95798] = "Bring the I'lalai Fetish to Abra Cadabra in Dalaran.",
    [96078] = "Bring the tablet rubbings to Master Gadrin in Sen'jin Village.",
}

-- Only Forever five-player areas. QuestData checks these before it
-- publishes zone data so a partial provider cannot retire a saved filter.
addon.requiredDungeonAreas = {
    209, 491, 717, 718, 719, 721, 722, 796, 1176, 1337, 1477, 1581, 1583, 1584,
    2017, 2057, 2100, 2437, 2557, 16544, 16611, 16732, 16919,
}
local extraDungeons = {
    [1216] = "Blackmaw Hold", alcaz = "Alcaz Prison", [16985] = "Shaper's Terrace",
    [17780] = "Krol'dok Stronghold",
}
-- QuestieDB's quest area IDs can differ from the IDs used by the journal and saved chains.
local dungeonAreaAliases = {
    [16550] = "drowned", [16554] = 1216, [16560] = 16544,
    [16620] = "alcaz", [16842] = 17780,
}
local dungeonWings = {
    [796] = {
        {"scarletGraveyard", "Scarlet Monastery: Graveyard"},
        {"scarletLibrary", "Scarlet Monastery: Library"},
        {"scarletArmory", "Scarlet Monastery: Armory"},
        {"scarletCathedral", "Scarlet Monastery: Cathedral"},
    },
    [1583] = {{"lbrs", "Lower Blackrock Spire"}, {"ubrs", "Upper Blackrock Spire"}},
    [2017] = {
        {"stratholmeLiving", "Stratholme: Living"},
        {"stratholmeUndead", "Stratholme: Undead"},
    },
    [2557] = {
        {"direMaulEast", "Dire Maul: East"},
        {"direMaulWest", "Dire Maul: West"},
        {"direMaulNorth", "Dire Maul: North"},
    },
}
local catalogue, dungeonByArea

-- Forever's recommended ranges and regular encounters.
-- https://forevermastery.com/en/dungeons
-- Encounter rosters cross-checked against NeedRoll and Forever Dungeon Journal, excluding rares and loot-only entries.
-- Minimum level, maximum level, entrance zone, encounters, entrance faction.
local dungeonFacts = {
    [2437] = {13, 18, "Orgrimmar", 4, "Horde"},
    [16919] = {13, 18, "Ironforge", 4, "Alliance"},
    [16611] = {15, 20, "Tirisfal Glades", 6, "Horde"},
    [718] = {15, 24, "The Barrens", 8, "Horde"},
    [1581] = {17, 26, "Westfall", 8, "Alliance"},
    [209] = {20, 30, "Silverpine Forest", 8, "Horde"},
    [16732] = {24, 29, "Wetlands", 3},
    [719] = {24, 32, "Ashenvale", 8},
    [717] = {24, 32, "Stormwind City", 5, "Alliance"},
    [16544] = {28, 33, "Alterac Mountains", 7},
    [721] = {29, 38, "Dun Morogh", 5, "Alliance"},
    [491] = {29, 38, "The Barrens", 6, "Horde"},
    scarletGraveyard = {28, 38, "Tirisfal Glades", 2, "Horde"},
    scarletLibrary = {29, 39, "Tirisfal Glades", 2, "Horde"},
    scarletArmory = {32, 42, "Tirisfal Glades", 1, "Horde"},
    scarletCathedral = {35, 45, "Tirisfal Glades", 3, "Horde"},
    drowned = {35, 40, "Stranglethorn Vale", 5},
    [722] = {37, 46, "The Barrens", 4, "Horde"},
    [17780] = {40, 45, "Riverglades", 6},
    [1337] = {41, 51, "Badlands", 8},
    [1176] = {44, 54, "Tanaris", 9},
    [2100] = {46, 55, "Desolace", 8},
    alcaz = {48, 53, "Dustwallow Marsh", 5},
    [1477] = {50, 60, "Swamp of Sorrows", 9},
    [1584] = {52, 60, "Blackrock Mountain", 21},
    direMaulEast = {54, 60, "Feralas", 6},
    direMaulWest = {56, 60, "Feralas", 5},
    direMaulNorth = {56, 60, "Feralas", 7},
    lbrs = {55, 60, "Blackrock Mountain", 9},
    ubrs = {58, 60, "Blackrock Mountain", 7},
    [1216] = {55, 60, "Azshara", 7},
    [2057] = {58, 60, "Western Plaguelands", 14},
    -- Forever Dungeon Journal lists eight Living and six Undead encounters after excluding rares.
    stratholmeLiving = {58, 60, "Eastern Plaguelands", 8},
    stratholmeUndead = {58, 60, "Eastern Plaguelands", 6},
    [16985] = {58, 60, "Un'Goro Crater", 9},
}

local accessByArea, accessByQuest = {}, {}
for _, entry in ipairs(addon.dungeonAccessItems or {}) do
    for _, area in ipairs(entry.areas or {}) do
        accessByArea[area] = accessByArea[area] or {}
        table.insert(accessByArea[area], entry)
    end
    for _, field in ipairs({"quest", "Alliance", "Horde"}) do
        if entry[field] then accessByQuest[entry[field]] = entry end
    end
end

function addon.GetDungeonAccessItems(area)
    return accessByArea[area]
end

function addon.IsAttunementChain(chain)
    return chain.area == "onyxia" or accessByQuest[chain.root] ~= nil
end

local function AddDungeon(list, areas, id, name, aliases, parent)
    local facts = dungeonFacts[id]
    local dungeon = {
        id = id, name = name, low = facts[1], high = facts[2],
        levels = ("%d–%d"):format(facts[1], facts[2]), zone = facts[3],
        encounters = facts[4], faction = facts[5] or "Neutral", parent = parent,
    }
    list[#list + 1] = dungeon
    areas[id] = dungeon
    for _, alias in ipairs(aliases or {}) do areas[alias] = dungeon end
end

function addon.GetDungeonCatalogue()
    if catalogue then return catalogue, dungeonByArea end
    local zoneDungeons = questData.GetDungeons and questData.GetDungeons()
    local list, areas = {}, {}
    for _, area in ipairs(addon.requiredDungeonAreas) do
        local dungeon = zoneDungeons and zoneDungeons[area]
        local wings = dungeonWings[area]
        if wings then
            local parent = {id = area, name = dungeon and dungeon[1] or wings[1][2]}
            areas[area] = parent
            for _, alias in ipairs(dungeon and dungeon[2] or {}) do areas[alias] = parent end
            for _, wing in ipairs(wings) do AddDungeon(list, areas, wing[1], wing[2], nil, parent) end
        elseif dungeon then
            local name = questData.GetLocalizedDungeonName and questData.GetLocalizedDungeonName(area) or dungeon[1]
            AddDungeon(list, areas, area, name, dungeon[2])
        end
    end
    for area, name in pairs(extraDungeons) do AddDungeon(list, areas, area, name) end
    AddDungeon(list, areas, "drowned", drownedCityName)
    for alias, id in pairs(dungeonAreaAliases) do areas[alias] = areas[id] end
    -- Dire Maul's wings have separate Questie area IDs.
    for area = 10022, 10027 do areas[area] = areas[2557] end
    table.sort(list, function(firstDungeon, secondDungeon)
        if firstDungeon.low ~= secondDungeon.low then return firstDungeon.low < secondDungeon.low end
        if firstDungeon.high ~= secondDungeon.high then return firstDungeon.high < secondDungeon.high end
        return firstDungeon.name < secondDungeon.name
    end)
    if zoneDungeons then catalogue, dungeonByArea = list, areas end
    return list, areas, not zoneDungeons
end

local pickupDungeons = {}

local function FindDungeonSpawn(ids, query, areas)
    for _, id in ipairs(ids or {}) do
        local found
        local spawns = query(id, "spawns")
        if type(spawns) == "table" then
            for area in pairs(spawns) do
                if areas[area] and (not found or area < found) then found = area end
            end
        end
        if found then return areas[found] end
    end
end

local function FindItemPickup(itemId, areas, seen)
    if seen[itemId] then return end
    seen[itemId] = true
    local query = questData.Item
    local dungeon = FindDungeonSpawn(query(itemId, "npcDrops"), questData.Npc, areas)
        or FindDungeonSpawn(query(itemId, "objectDrops"), questData.Object, areas)
    if dungeon then return dungeon end
    for _, container in ipairs(query(itemId, "itemDrops") or {}) do
        dungeon = FindItemPickup(container, areas, seen)
        if dungeon then return dungeon end
    end
end

local function GetPickupDungeon(id)
    if pickupDungeons[id] ~= nil then return pickupDungeons[id] or nil end
    local _, areas = addon.GetDungeonCatalogue()
    local override = questOverrides[id]
    local dungeon = override and areas[override.pickupDungeon]
    local starters = questData.Quest(id, "startedBy")
    if not dungeon and starters then
        dungeon = FindDungeonSpawn(starters[1], questData.Npc, areas)
            or FindDungeonSpawn(starters[2], questData.Object, areas)
        local seen = {}
        for _, item in ipairs(starters[3] or {}) do
            if dungeon then break end
            dungeon = FindItemPickup(item, areas, seen)
        end
    end
    if dungeonByArea and questData.IsReady() then pickupDungeons[id] = dungeon or false end
    return dungeon
end

local function QuestName(id)
    local override = questOverrides[id]
    return questData.Quest(id, "name") or (override and override.name)
end

local function IsSecret(value)
    return issecretvalue and issecretvalue(value)
end

local function IsReadableTable(value)
    return not IsSecret(value) and type(value) == "table" and not (issecrettable and issecrettable(value))
end

local function Read(api, arg)
    if not api then return nil end
    local ok, value = pcall(api, arg)
    if ok and not IsSecret(value) and not (type(value) == "table" and issecrettable and issecrettable(value)) then
        return value
    end
    return nil
end

local function IsRepeatable(id)
    local flags = questData.Quest(id, "specialFlags")
    return type(flags) == "number" and flags % 2 == 1
end

local function ReadHistory(id)
    local db = Questie and Questie.db
    local char = IsReadableTable(db) and db.char
    local completed = IsReadableTable(char) and char.complete
    if IsReadableTable(completed) then return completed[id] end
end

local function IsQuestFlaggedComplete(id, exclusive)
    -- Questie records early turn-ins and marks some alternatives explicitly
    -- false when they become available again despite WoW's completed flag.
    local history = Read(ReadHistory, id)
    if history == true or exclusive and history == false then return history end
    local flagged = Read(C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted or IsQuestFlaggedCompleted, id)
    return flagged == true
end

-- Quest Details distinguishes a hand-in from credit for an equivalent quest.
function addon.GetTurnedInQuestID(id)
    if IsQuestFlaggedComplete(id) then return id end
    local override = questOverrides[id]
    for _, alternate in ipairs(override and override.equivalents or {}) do
        if IsQuestFlaggedComplete(alternate) then return alternate end
    end
end

local function IsTurnedIn(id)
    if addon.GetTurnedInQuestID(id) then return true end
end

addon.IsDungeonQuestTurnedIn = IsTurnedIn

local IsOnQuest = addon.IsQuestInLog

-- Match the existing suggestion filters, including Questie's map-only flag.
-- Never use these rules to filter the player's log or curated dungeon entries.
function addon.IsQuestSuggestionHidden(id)
    local info = questInfo[id]
    local status = info and info.status
    if status == "hidden" or status == "hideOnMap" or status == "unavailable" then return true end

    if status == "event" then
        if addon.IsQuestEventActive and addon.IsQuestEventActive(id) then return false end
        return not IsOnQuest(id)
    end
    return false
end

local function GroupRequirementMet(id)
    if IsTurnedIn(math.abs(id)) then return true end
    -- Negative group IDs require that exact step, never an exclusive branch.
    if id > 0 then
        for _, other in ipairs(questData.Quest(id, "exclusiveTo") or {}) do
            if IsQuestFlaggedComplete(other, true) then return true end
        end
    end
    return false
end

local function HasCompletedPrerequisites(any, all)
    if any then
        for _, id in ipairs(any) do
            if IsTurnedIn(id) then return true end
        end
        return false
    end
    for _, id in ipairs(all or {}) do
        if not GroupRequirementMet(id) then return false end
    end
    return true
end

-- Use the same confirmed faction for the readiness check and all routes.
local playerFaction
local function PlayerFaction()
    if playerFaction then return playerFaction end
    local faction = Read(UnitFactionGroup, "player")
    if faction == "Alliance" or faction == "Horde" then playerFaction = faction end
    return playerFaction
end

local function GetDrownedRoute(id)
    if not questData.IsReady() then return end
    local route = drownedCity[PlayerFaction()]
    if not route then return end
    if id == nil then return route end
    for _, step in ipairs(route) do
        if step == id then return route end
    end
end

local knownRoutes, catalogueEntries, routeByQuest, routeByBreadcrumb, dungeonByQuest = {}, {}, {}, {}, {}
for area, factions in pairs(catalogueQuests) do
    for _, entries in pairs(factions) do
        for _, id in ipairs(entries) do
            local previous = dungeonByQuest[id]
            if not previous or tostring(area) < tostring(previous) then dungeonByQuest[id] = area end
        end
    end
end

local function ReadPrerequisites(id, route)
    if route and route.prerequisites then return nil, route.prerequisites[id] end
    local override = questOverrides[id]
    if override and (override.any or override.all) then return override.any, override.all end
    local any = questData.Quest(id, "preQuestSingle")
    if any and next(any) then return any, nil end
    return nil, questData.Quest(id, "preQuestGroup")
end

local function GetBreadcrumbs(id)
    local breadcrumbs = questData.Quest(id, "breadcrumbs")
    for _, sourceId in ipairs(breadcrumbs or {}) do
        if sourceId ~= id then return breadcrumbs end
    end
    local override = questOverrides[id]
    return override and override.breadcrumbs
end

-- Dungeon Journal's Forever routes, checked against Blizzard's raid overview.
local onyxia = {
    Alliance = {minimum = 48, 4182, 4183, 4184, 4185, 4186, 4223, 4224, 4241,
        4242, 4264, 4282, 4322, 6402, 6403, 6501, 6502},
    Horde = {minimum = 55, 98325, 4903, 4941, 4974, 6566, 6567, 6568, 6569,
        6570, 6582, 6583, 6584, 6585, 6601, 6602},
}

function addon.GetRaidAttunement()
    local faction = PlayerFaction()
    local quests = onyxia[faction]
    if not quests then return end
    local route = {
        name = "Onyxia Attunement", area = "onyxia", grouped = true, entries = {quests[#quests]},
        faction = faction, minimum = quests.minimum, prerequisites = {},
        access = "Carry the Drakefire Amulet to enter Onyxia's Lair.",
    }
    for index, id in ipairs(quests) do
        if id == 6403 and (IsOnQuest(99435) or IsQuestFlaggedComplete(99435)) then id = 99435 end
        route[index] = id
        if index > 1 then route.prerequisites[id] = {route[index - 1]} end
    end
    if faction == "Horde" then
        -- Emberstrife offers the first three trials together and Axtroz afterward.
        route.prerequisites[6583] = {6570}
        route.prerequisites[6584] = {6570}
        route.prerequisites[6585] = {6582, 6583, 6584}
    end
    return route
end

local function RequiredClasses(id)
    local override = questOverrides[id]
    return override and override.requiredClasses or questData.Quest(id, "requiredClasses")
end

local function PlayerID(api)
    if not api then return end
    local ok, _, _, id = pcall(api, "player")
    if ok and not IsSecret(id) and type(id) == "number" and id > 0 and id % 1 == 0 then return id end
end

-- These masks are constant for the character. Don't cache incomplete routes
-- during login, and never truncate Skyborne bits 32/33 with bit.band.
local raceMask, classMask
local function PlayerMasksReady()
    if not raceMask then
        local id = PlayerID(UnitRace)
        local mask = id and Read(questData.GetRaceMask, id)
        if type(mask) == "number" and mask > 0 then raceMask = mask end
    end
    if not classMask then
        local id = PlayerID(UnitClass)
        if id then classMask = 2 ^ (id - 1) end
    end
    return raceMask ~= nil and classMask ~= nil
end

function addon.IsDungeonCharacterReady()
    return PlayerMasksReady() and PlayerFaction() ~= nil
end

local function MatchesMask(required, mask)
    return not required or required == 0 or (mask and required % (2 * mask) >= mask)
end

local function CharacterRestriction(races, classes)
    PlayerMasksReady()
    if not MatchesMask(races, raceMask) then return "Faction or race restricted" end
    if not MatchesMask(classes, classMask) then return "Class restricted" end
end

local function CharacterMatches(id)
    return not CharacterRestriction(questData.Quest(id, "requiredRaces"), RequiredClasses(id))
end

-- Read skills only for steps with a profession requirement. Never expand
-- the player's skill headers or treat a collapsed list as proof of absence.
local skills, collapsed
local skillAPI = C_SkillInfo and C_SkillInfo.GetNumSkillLines and C_SkillInfo.GetSkillLineInfo and C_SkillInfo
if skillAPI then
    local events = addon.CreateFrame("Frame", "QuestSkillEvents")
    events:RegisterEvent("SKILL_LINES_CHANGED")
    events:SetScript("OnEvent", function() skills, collapsed = nil, nil end)
end

local function ReadSkills()
    local count = skillAPI.GetNumSkillLines()
    if IsSecret(count) or type(count) ~= "number" or count <= 0 then return end
    local ranks, partial = {}, false
    for i = 1, count do
        local line = skillAPI.GetSkillLineInfo(i)
        if not IsReadableTable(line) or IsSecret(line.isHeader) or IsSecret(line.isCollapsed) then return end
        if line.isHeader then
            if line.isCollapsed then partial = true end
        else
            if line.isCollapsed then return end
            if IsSecret(line.skillID) or type(line.skillID) ~= "number" or line.skillID <= 0
                or IsSecret(line.rank) or type(line.rank) ~= "number" or line.rank < 0 then return end
            ranks[line.skillID] = line.rank
        end
    end
    if partial or next(ranks) then return ranks, partial end
end

-- A zero-rank placeholder is untrained. Keep nil for an unknown result so
-- that unreadable skills don't hide possible follow-ups.
local function SkillRank(id)
    if not skills and skillAPI then
        local ok, ranks, partial = pcall(ReadSkills)
        if ok then skills, collapsed = ranks, partial end
    end
    if skills and (skills[id] or not collapsed) then
        local rank = skills[id]
        return rank and rank > 0 and rank or false
    end
    -- A collapsed header hides rows from the list. Look up the base rank
    -- directly. A blank result during an incomplete scan is inconclusive.
    local byID = C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID
    if not byID then return end
    local ok, line = pcall(byID, id)
    if not ok or IsSecret(line) then return end
    if line == nil and (collapsed or not skillAPI) then return false end
    if not IsReadableTable(line) or IsSecret(line.isHeader) or line.isHeader
        or IsSecret(line.skillID) or line.skillID ~= id
        or IsSecret(line.rank) or type(line.rank) ~= "number" or line.rank < 0 then return end
    if line.rank == 0 then return false end
    return line.rank
end

local function HasSkill(skill)
    local rank = SkillRank(skill[1])
    if rank == nil then return end
    return rank ~= false, rank and (not skill[2] or rank >= skill[2])
end

-- A profession key can mark the choice of a first specialization. Weapon
-- subtypes count for their own spell checks only.
local firstChoices = {
    ALCHEMY = {"ELIXIR", "POTION", "TRANSMUTATION"},
    BLACKSMITHING = {"ARMOR", "WEAPON"},
    ENGINEERING = {"GNOMISH", "GOBLIN"},
    LEATHERWORKING = {"DRAGONSCALE", "ELEMENTAL", "TRIBAL"},
    TAILORING = {"MOONCLOTH", "SHADOWEAVE", "SPELLFIRE"},
}

local function AllowsSpecialization(id)
    local professions, specs = questData.GetProfessionKeys()
    if not professions then return true end
    local known = C_SpellBook and C_SpellBook.IsSpellKnown or IsPlayerSpell
    for name, profession in pairs(professions) do
        if profession == id then
            if not firstChoices[name] then return SkillRank(id) ~= false end
            for _, branch in ipairs(firstChoices[name]) do
                local spell = specs[name .. "_" .. branch]
                if spell and Read(known, spell) == true then return false end
            end
            return true
        end
    end
    for _, spell in pairs(specs) do
        if spell == id then return Read(known, id) ~= false end
    end
    return true
end

-- A future step can be above the player's level or have unmet prerequisites.
-- Only reject a branch the character cannot take.
local function CanShowPanStep(id)
    if not QuestName(id) or addon.IsQuestSuggestionHidden(id)
        or not CharacterMatches(id) then return false end
    local skill = questData.Quest(id, "requiredSkill")
    if skill and HasSkill(skill) == false then return false end
    local ranks = questData.Quest(id, "requiredRanks")
    if ranks then
        -- For a future step, knowing ANY listed profession suffices. Negative
        -- ranks exclude an exact rank and never exclude a whole career.
        local eligible = false
        for _, rank in ipairs(ranks) do
            if rank[2] <= 0 or HasSkill(rank) ~= false then eligible = true break end
        end
        if not eligible then return false end
    end
    local spec = questData.Quest(id, "requiredSpecialization")
    return not spec or spec <= 0 or AllowsSpecialization(spec)
end

function addon.GetPanFollowUps(id)
    local following, seen = {}, {[id] = true}
    while true do
        local step = questData.Quest(id, "nextQuestInChain")
        if not step or step == 0 then step = questData.Quest(id, "breadcrumbForQuestId") end
        if type(step) ~= "number" or step <= 0 or seen[step] then break end
        if not CharacterMatches(step) then
            for _, alternative in ipairs(questData.Quest(step, "exclusiveTo") or {}) do
                if CanShowPanStep(alternative) then step = alternative break end
            end
        end
        if seen[step] or not CanShowPanStep(step) then break end
        following[#following + 1], seen[step], id = step, true, step
    end
    return following
end

function addon.GetPanBreadcrumbs(id)
    local crumbs = {}
    for _, step in ipairs(questData.Quest(id, "breadcrumbs") or {}) do
        for _, other in ipairs(questData.Quest(step, "exclusiveTo") or {}) do
            if IsQuestFlaggedComplete(other) or IsOnQuest(other) then return {} end
        end
        local untilId = questData.Quest(step, "availableUntilCompleted")
        if CanShowPanStep(step) and not IsQuestFlaggedComplete(step)
            and not (untilId and untilId > 0 and IsQuestFlaggedComplete(untilId)) then
            crumbs[#crumbs + 1] = step
        end
    end
    return crumbs
end

function addon.GetPanInstanceName(id)
    local area = questData.Quest(id, "zoneOrSort")
    if area and area > 0 and questData.GetLocalizedDungeonName then return questData.GetLocalizedDungeonName(area) end
end

local function AddRouteQuest(route, seen, id)
    if seen[id] or not QuestName(id) or not CharacterMatches(id) then return end
    seen[id] = true
    local any, all = ReadPrerequisites(id)
    for _, requirement in ipairs(any or all or {}) do
        AddRouteQuest(route, seen, math.abs(requirement))
    end
    route[#route + 1] = id
    if not route.accessItem and not routeByQuest[id] then routeByQuest[id] = route end
end

local function GetCatalogueEntries(area)
    if catalogueEntries[area] then return catalogueEntries[area] end
    local faction = PlayerFaction()
    local factions = catalogueQuests[area]
    if not (faction and factions and questData.IsReady() and PlayerMasksReady()) then return end
    local entries = {}
    for _, list in ipairs({factions.neutral or {}, factions[faction] or {}}) do
        for _, id in ipairs(list) do
            if QuestName(id) and CharacterMatches(id) then entries[#entries + 1] = id end
        end
    end
    catalogueEntries[area] = entries
    return entries
end

local function GetCatalogueRoute(area, name)
    if knownRoutes[area] then return knownRoutes[area] end
    local entries = GetCatalogueEntries(area)
    if not entries then return end
    local route, seen = {name = name, area = area, grouped = true, entries = entries}, {}
    for _, id in ipairs(entries) do AddRouteQuest(route, seen, id) end
    for index = 1, #route do
        for _, id in ipairs(GetBreadcrumbs(route[index]) or {}) do
            if not seen[id] and QuestName(id) and CharacterMatches(id) then
                seen[id] = true
                route[#route + 1] = id
                if not routeByBreadcrumb[id] then routeByBreadcrumb[id] = route end
            end
        end
    end
    knownRoutes[area] = route
    return route
end

function addon.GetDungeonChain(id, preferredRoute)
    for _, questId in ipairs(preferredRoute or {}) do
        if questId == id then return preferredRoute end
    end
    local route = GetDrownedRoute(id)
    if route or not id then return route end
    if not questData.IsReady() then return end
    local dungeons, areas = addon.GetDungeonCatalogue()
    local owner = areas[dungeonByQuest[id]]
    if owner then
        local ownerRoute = GetCatalogueRoute(owner.id, owner.name)
        for _, questId in ipairs(ownerRoute or {}) do
            if questId == id then return ownerRoute end
        end
    end
    if routeByQuest[id] then return routeByQuest[id] end
    local area = questData.Quest(id, "zoneOrSort")
    local dungeon = areas[area]
    if dungeon then GetCatalogueRoute(dungeon.id, dungeon.name) end
    for _, candidate in ipairs(dungeons) do
        if routeByQuest[id] then break end
        GetCatalogueRoute(candidate.id, candidate.name)
    end
    return routeByQuest[id] or routeByBreadcrumb[id]
end

local dungeonRoutes, indexedIDs
function addon.GetDungeonRoute(dungeon)
    if dungeon.id == "drowned" then return GetDrownedRoute() or {name = dungeon.name} end
    local route = GetCatalogueRoute(dungeon.id, dungeon.name)
    if route then return route end
    local _, areas, partial = addon.GetDungeonCatalogue()
    -- QuestieDB replaces the shared ID map when corrections change membership.
    local ids = not partial and addon.IsDungeonCharacterReady() and questData.GetQuestIDs()
    if ids and ids ~= indexedIDs then
        dungeonRoutes, indexedIDs = {}, ids
        for id in pairs(ids) do
            local area = questData.Quest(id, "zoneOrSort")
            local owner = areas[area]
            -- Index holiday candidates even when the calendar is still loading.
            -- Their visibility can change without a new QuestieDB ID map.
            local seasonal = questInfo[id] and questInfo[id].status == "event"
            if owner and (seasonal or not addon.IsQuestSuggestionHidden(id)) and CharacterMatches(id) then
                local route = dungeonRoutes[owner.id] or {name = owner.name, zoneQuests = true}
                dungeonRoutes[owner.id] = route
                route[#route + 1] = id
                if seasonal then route.seasonal = true end
            end
        end
        for _, route in pairs(dungeonRoutes) do table.sort(route) end
    end
    local indexed = ids and dungeonRoutes[dungeon.id]
    if indexed and indexed.seasonal then
        local visible = {name = indexed.name, zoneQuests = true}
        for _, id in ipairs(indexed) do
            if not addon.IsQuestSuggestionHidden(id) then visible[#visible + 1] = id end
        end
        return visible
    end
    return indexed or {name = dungeon.name, zoneQuests = true}
end

local function GetEndpoint(id, field)
    local endpoint = questData.Quest(id, field)
    if not endpoint then return end
    local npcs, objects, items = endpoint[1], endpoint[2], endpoint[3]
    if items and items[1] then
        return questData.Item(items[1], "name")
    end
    local name
    if npcs and npcs[1] then
        name = questData.Npc(npcs[1], "name")
    elseif objects and objects[1] then
        name = questData.Object(objects[1], "name")
    end
    return name, {NPC = npcs, GameObject = objects}
end

function addon.GetDungeonQuestStarter(id)
    local questArea = dungeonByArea and questData.Quest(id, "zoneOrSort")
    if not (addon.GetDungeonChain(id) or dungeonByArea and dungeonByArea[questArea]) then return end
    if IsTurnedIn(id) or IsOnQuest(id) or IsUnavailable(id) then return end
    local _, starters = GetEndpoint(id, "startedBy")
    if not (starters and questData.GetNearestEndpoint and questData.GetUiMapIdByAreaId) then return end
    local spawn, area = questData.GetNearestEndpoint(starters)
    local mapId = spawn and area and questData.GetUiMapIdByAreaId(area)
    if mapId and mapId > 0 then return mapId, spawn end
end

local function FormatPrerequisiteText(ids, alternatives)
    local names, counts, seenIds = {}, {}, {}
    for _, id in ipairs(ids) do
        local questId = math.abs(id)
        if not seenIds[questId] then
            seenIds[questId] = true
            local name = QuestName(questId) or ("Quest #" .. questId)
            if not counts[name] then names[#names + 1] = name end
            counts[name] = (counts[name] or 0) + 1
        end
    end
    if #names == 0 then return end
    -- Class and faction variants often share a title. Keep counts when every quest is required.
    if not alternatives then
        for index, name in ipairs(names) do
            if counts[name] > 1 then names[index] = ("%s (%d quests)"):format(name, counts[name]) end
        end
    end
    if #names == 1 then return "Complete " .. names[1] end
    return (alternatives and "Complete any of " or "Complete all of ") .. table.concat(names, ", ")
end

local function CollectPrerequisites(step, byId, seen)
    for _, requirement in ipairs(step.requires or {}) do
        local id = math.abs(requirement)
        local prerequisite = byId[id]
        if prerequisite and not seen[id] then
            seen[id] = true
            CollectPrerequisites(prerequisite, byId, seen)
        end
    end
end

local function ListPrerequisites(quest, steps, byId)
    local requires, prerequisites = {[quest.id] = true}, {}
    CollectPrerequisites(quest, byId, requires)
    for _, step in ipairs(steps) do
        if step ~= quest and requires[step.id] then prerequisites[#prerequisites + 1] = step end
    end
    return prerequisites
end

local function ListCataloguePrerequisites(quest, byId, countsOnly)
    local prerequisites, seen = {}, {}
    local function Visit(id)
        local step = byId[math.abs(id)]
        if not step or seen[step.id] then return end
        seen[step.id] = true
        if step.any then
            local alternative, priority
            for _, candidate in ipairs(step.any) do
                local option = byId[math.abs(candidate)]
                if option then
                    local rank = option.state == "completed" and 4 or option.state == "ready" and 3
                        or option.state == "active" and 2 or option.status == unavailableStatus and -1
                        or option.state == "locked" and 0 or 1
                    if not priority or rank > priority then alternative, priority = candidate, rank end
                end
            end
            if alternative then Visit(alternative) end
        else
            for _, requirement in ipairs(step.requires or {}) do Visit(requirement) end
        end
        if step ~= quest then prerequisites[#prerequisites + 1] = step end
    end
    Visit(quest.id)
    if countsOnly then return prerequisites end -- Optional breadcrumbs never decide the current step.
    local steps = {}
    local function AddBreadcrumbs(target)
        for _, id in ipairs(GetBreadcrumbs(target.id) or {}) do
            local step = byId[id]
            if step and not seen[id] then
                seen[id] = true
                local breadcrumb = {optional = true, breadcrumbFor = quest.id}
                for key, value in pairs(step) do breadcrumb[key] = value end
                steps[#steps + 1] = breadcrumb
            end
        end
    end
    for _, step in ipairs(prerequisites) do AddBreadcrumbs(step) end
    AddBreadcrumbs(quest)
    for _, step in ipairs(prerequisites) do steps[#steps + 1] = step end
    return steps
end

local function IsStepInLog(step)
    return step and (step.state == "active" or step.state == "ready")
end

local function GetCurrentChainStep(entry, prerequisites, objective)
    if entry.state == "completed" then return end
    if IsStepInLog(entry) then return entry end
    if IsStepInLog(objective) then return objective end

    local nextRequired = entry
    for index = #prerequisites, 1, -1 do
        local step = prerequisites[index]
        if not step.optional and step.state ~= "completed" then
            if IsStepInLog(step) then return step end
            nextRequired = step
        end
    end
    if entry.status == unavailableStatus then return nil, entry end
    if nextRequired.status == unavailableStatus then return nil, nextRequired end
    return nextRequired
end

local function FormatChainStep(number, total)
    return ("Step %d of %d"):format(number, total)
end

-- A catalogue row can be named for the final hand-in while an earlier quest is active.
function addon.GetJournalStepAction(title, step)
    if step.name ~= title then
        if step.state == "active" then return "Continue " .. step.name end
        if step.state == "ready" then return "Turn in " .. step.name end
        if not step.state then return "Next: " .. step.name end
    end
    return step.status
end

local function GetCatalogueObjectiveId(id, area)
    local objectiveId = catalogueObjectives[id]
    if type(objectiveId) == "table" then return objectiveId[area] end
    return objectiveId
end

function addon.GetDungeonPickupReminder(id)
    local override = questOverrides[id]
    local reminder = override and override.pickupReminder
    if reminder and not IsTurnedIn(id) and not IsOnQuest(reminder.id) and not IsTurnedIn(reminder.id) then
        return reminder.text
    end
end

function addon.GetDungeonObjectiveIDs(dungeon)
    local ids = {}
    if dungeon.id == "drowned" then
        for _, id in ipairs(GetDrownedRoute() or {}) do
            if dungeonQuests[id] then ids[id] = true end
        end
    else
        for _, root in ipairs(GetCatalogueEntries(dungeon.id) or {}) do
            ids[GetCatalogueObjectiveId(root, dungeon.id) or root] = true
            local override = questOverrides[root]
            if override and override.pickupDungeon == dungeon.id then ids[root] = true end
        end
        for _, id in ipairs(trackingQuests[dungeon.id] or {}) do
            -- An accepted quest overrides stale eligibility data. QuestieDB
            -- marks even the Alliance hunter's Hyjal token quest as Horde.
            if CharacterMatches(id) or IsOnQuest(id) then ids[id] = true end
        end
        for _, id in ipairs(outdoorQuests[dungeon.id] or {}) do ids[id] = nil end
    end
    for id, weekly in pairs(weeklyQuests) do
        if weekly.objectives[dungeon.id] then ids[id] = true end
    end
    return ids
end

local function IsRegularDungeonQuest(id)
    local override = questOverrides[id]
    return not weeklyQuests[id] and not (override and override.repeatable) and not IsRepeatable(id)
end

local function CountDungeonQuestsInLog(dungeon)
    local count = 0
    for id in pairs(addon.GetDungeonObjectiveIDs(dungeon)) do
        if IsOnQuest(id) and IsRegularDungeonQuest(id) and not IsTurnedIn(id) then
            count = count + 1
        end
    end
    return count
end

local function GroupDungeonSteps(route, steps, dungeon, countsOnly)
    local quests, byId = {}, {}
    local progress = {quests = quests, completed = 0, total = 0, available = 0, active = 0, ready = 0, inLog = 0}
    local countedObjectives, countedSteps = {}, {}
    local parentId = dungeon and dungeon.parent and dungeon.parent.id
    for _, step in ipairs(steps) do byId[step.id] = step end
    local function AddEntry(entry, prerequisites, objectiveId)
        entry.prerequisites = prerequisites
        local stepNumbers, count = {}, 0
        for _, step in ipairs(prerequisites) do
            if not step.optional then count = count + 1 end
            stepNumbers[step.id] = not step.optional and count
        end
        stepNumbers[entry.id] = count + 1
        entry.stepNumbers, entry.stepCount = stepNumbers, count + 1
        entry.expandable = count > 0
        entry.dungeonObjective = stepNumbers[objectiveId] and byId[objectiveId]
        local current, blocked = GetCurrentChainStep(entry, prerequisites, entry.dungeonObjective)
        -- Count each normal ending once, but a shared prerequisite is only one
        -- action. Tracker eligibility still depends on actual dungeon objectives.
        if IsRegularDungeonQuest(entry.id) then
            progress.total = progress.total + 1
            if entry.state == "completed" then
                progress.completed = progress.completed + 1
            elseif current and current.state ~= "locked" and not countedSteps[current.id]
                and (current == entry or IsRegularDungeonQuest(current.id)) then
                countedSteps[current.id] = true
                local state = current.state or "available"
                progress[state] = progress[state] + 1
                -- Boss priority needs the actual offer, not the chain's final hand-in.
                if countsOnly and state == "available" then
                    progress.availableIds = progress.availableIds or {}
                    progress.availableIds[current.id] = true
                end
            end
            local objective = entry.dungeonObjective or entry
            if not dungeon and IsStepInLog(objective) and not countedObjectives[objective.id] then
                countedObjectives[objective.id] = true
                progress.inLog = progress.inLog + 1
            end
        end
        if countsOnly then return end
        if current then
            entry.currentStepId = current.id
            entry.currentStepStatus = IsStepInLog(current) and current.status or nil
            if count > 0 then entry.stepPosition = FormatChainStep(stepNumbers[current.id], entry.stepCount) end
        end
        local displayed = current or blocked or entry
        entry.summary = addon.GetJournalStepAction(entry.name, displayed)
        entry.listState = displayed.state
        if current and current.id ~= entry.id and not current.state then entry.listState = "chain" end
        if route.area == 719 and entry.state ~= "completed" and addon.GetDungeonPickupReminder(objectiveId) then
            entry.summary = entry.summary .. "\nBefore you enter · Pick up Seeking the Kor Gem."
        end
        if entry.repeatable then entry.summary = entry.summary .. " · Repeatable" end
        if not entry.pickupDungeon then
            for _, step in ipairs(prerequisites) do
                local pickupId = step.pickupDungeon and step.pickupDungeon.id
                if not step.optional and pickupId and (pickupId == route.area or pickupId == parentId) then
                    entry.chainPickup = step
                    break
                end
            end
        end
        quests[#quests + 1] = entry
    end
    if route.entries then
        for _, id in ipairs(route.entries) do
            local entry = byId[id]
            if entry then
                AddEntry(entry, ListCataloguePrerequisites(entry, byId, countsOnly), GetCatalogueObjectiveId(id, route.area))
            end
        end
    else
        for _, quest in ipairs(steps) do
            if dungeonQuests[quest.id] then
                local entry = byId[finalHandIns[quest.id]] or quest
                AddEntry(entry, ListPrerequisites(entry, steps, byId), entry ~= quest and quest.id or nil)
            end
        end
    end
    if dungeon then progress.inLog = CountDungeonQuestsInLog(dungeon) end
    return progress
end

-- Keep Questie's difficulty color on the level prefix and retain its optional quest ID.
function addon.ColorJournalQuestPrefix(text)
    local color, prefix, name = text:match("^(|c%x%x%x%x%x%x%x%x)(%b[]%s*)(.*)|r$")
    if prefix then return color .. prefix .. "|r" .. name end
    return text
end

local function QuestTitle(id, name, grouped)
    if not grouped then
        return addon.ColorJournalQuestPrefix(addon.GetDatabaseQuestTitle(id, true))
    end
    local override = questOverrides[id]
    local level = override and override.questLevel or addon.GetEffectiveQuestLevel(id)
    if not level or level <= 0 then return name end
    local prefix = addon.GetChainLevelPrefix(id, level, dungeonQuests[id], override and override.outsideDungeon)
    return prefix .. " " .. name, prefix
end

local reputationThresholds = {-42000, -6000, -3000, 0, 3000, 9000, 21000, 42000}
local formatReputation = BreakUpLargeNumbers or tostring

local function ReputationStandingLabel(reaction)
    local key = "FACTION_STANDING_LABEL" .. reaction
    return GetText and GetText(key, UnitSex("player")) or _G[key]
end

function addon.GetQuestReputationProgress(questId)
    local override = questOverrides[questId]
    if not (override and override.reputation) then return end
    local factionId, required = unpack(override.reputation)
    local faction = Read(C_Reputation and C_Reputation.GetFactionDataByID, factionId)
    local name, reaction, lower, upper, current
    if type(faction) == "table" then
        name, reaction = faction.name, faction.reaction
        lower, upper, current = faction.currentReactionThreshold, faction.nextReactionThreshold, faction.currentStanding
    end
    if (IsSecret(reaction) or type(reaction) ~= "number") and GetFactionInfoByID then
        local ok, _
        ok, name, _, reaction, lower, upper, current = pcall(GetFactionInfoByID, factionId)
        if not ok then return end
    end
    if IsSecret(reaction) or type(reaction) ~= "number" then return end
    if IsSecret(name) or type(name) ~= "string" then name = nil end

    local target = ReputationStandingLabel(required)
    local met = reaction >= required
    local progress = {name = name, reaction = reaction, standing = ReputationStandingLabel(reaction),
        target = target, met = met}
    if met then
        progress.fraction = 1
        progress.summary = target and (target .. " reached")
    end
    if type(lower) == "number" and type(upper) == "number" and type(current) == "number"
        and not (IsSecret(lower) or IsSecret(upper) or IsSecret(current)) then
        local threshold = reaction + 1 == required and upper or reaction == required and lower
            or reputationThresholds[required]
        -- Once met, keep counting from the standing immediately below the requirement.
        local baseline = met and reputationThresholds[required - 1] or lower
        if threshold and threshold > baseline then
            local total = threshold - baseline
            local earned = math.max(0, current - baseline)
            progress.fraction = met and 1 or math.min(1, earned / total)
            progress.label = ("%s / %s"):format(formatReputation(earned), formatReputation(total))
            if target and not met then
                progress.summary = ("%s to %s"):format(formatReputation(math.max(0, total - earned)), target)
            end
        end
    end
    return progress
end

local function GetRequirementStatus(id, override)
    if not override then return end
    if override.skill then
        local hasProfession, hasLevel = HasSkill(override.skill)
        if hasProfession == nil or (hasProfession and hasLevel == nil) then return "Skill check unavailable" end
        if not (hasProfession and hasLevel) then
            local skillId, rank = unpack(override.skill)
            local name = skillId == 186 and "Mining" or skillId == 164 and "Blacksmithing"
            if name and rank then return ("Requires %s %d"):format(name, rank) end
            return override.requirement or "Profession requirement unmet"
        end
    end
    local reputation = addon.GetQuestReputationProgress(id)
    if override.reputation and not reputation then return "Reputation unavailable" end
    if reputation and not reputation.met then
        if reputation.name and reputation.target then return "Requires " .. reputation.target .. " with " .. reputation.name end
        return "Reputation too low"
    end
end

local function GetMissingPrerequisiteText(any, all)
    if HasCompletedPrerequisites(any, all) then return end
    if any then
        return FormatPrerequisiteText(any, true)
    end
    local unmet = {}
    for _, id in ipairs(all or {}) do
        if not HasCompletedPrerequisites(nil, {id}) then unmet[#unmet + 1] = id end
    end
    return FormatPrerequisiteText(unmet, false)
end

local function GetQuestStatus(id, level, races, classes, any, all, override, countsOnly)
    local inLog = IsOnQuest(id)
    local repeating = inLog and (override and override.repeatable or IsRepeatable(id))
    if not repeating and IsTurnedIn(id) then return "Turned in", "completed" end
    if inLog then
        if addon.IsQuestReadyForTurnIn(id) then
            return "Ready to turn in", "ready"
        end
        return "In progress", "active"
    end
    if IsUnavailable(id) then return unavailableStatus, "locked" end
    local restricted = CharacterRestriction(races, classes)
    if restricted then return restricted, "locked" end
    if level and level > 1 and addon.GetPlayerLevel() < level then return "Requires level " .. level, "locked" end
    local requirement = GetRequirementStatus(id, override)
    if requirement then return requirement, "locked" end
    if countsOnly then
        if not HasCompletedPrerequisites(any, all) then return nil, "locked" end
        return "Available"
    end
    local missing = GetMissingPrerequisiteText(any, all)
    if missing then return missing, "locked" end
    return "Available"
end

function addon.GetQuestMinimumLevel(id, route)
    if route and route[1] == id and route.minimum then return route.minimum end
    local override = questOverrides[id]
    return override and override.level or questData.Quest(id, "requiredLevel") or (weeklyQuests[id] and 60)
end

function addon.GetQuestListState(id)
    local override = questOverrides[id]
    local level = addon.GetQuestMinimumLevel(id)
    local any, all = ReadPrerequisites(id)
    local _, state = GetQuestStatus(id, level, questData.Quest(id, "requiredRaces"),
        RequiredClasses(id), any, all, override)
    return state
end

function addon.GetDungeonChainSteps(route, countsOnly)
    local steps, activeId, nextId, firstVisibleId = {}, nil, nil, nil
    local _, areas = addon.GetDungeonCatalogue()
    for _, id in ipairs(route) do
        local name = QuestName(id)
        if name then
            local override = questOverrides[id]
            local level = addon.GetQuestMinimumLevel(id, route)
            local races = questData.Quest(id, "requiredRaces")
            local classes = RequiredClasses(id)
            local any, all = ReadPrerequisites(id, route)
            local status, state = GetQuestStatus(id, level, races, classes, any, all, override, countsOnly)
            if status ~= unavailableStatus then firstVisibleId = firstVisibleId or id end
            if state == "ready" or state == "active" then
                activeId = activeId or id
            elseif not state then
                nextId = nextId or id
            end
            local objectiveArea = override and override.objectiveDungeon
            local objectiveDungeon = areas[objectiveArea]
            local text, levelText
            if not countsOnly then text, levelText = QuestTitle(id, name, route.grouped) end
            steps[#steps + 1] = {
                id = id, name = name, text = text, levelText = levelText, state = state,
                requires = any or all, pickupDungeon = not countsOnly and route.grouped and GetPickupDungeon(id),
                objectiveDungeon = objectiveDungeon and objectiveDungeon.name,
                grouped = route.grouped, any = any, requiredClasses = classes,
                repeatable = override and override.repeatable,
                status = status,
            }
        end
    end
    local grouped = route.grouped and GroupDungeonSteps(route, steps, areas[route.area], countsOnly)
    return steps, activeId or nextId or firstVisibleId, grouped
end

-- Reuse the quest page's route and current-step rules without building row
-- text, looking up item pickups or walking optional breadcrumbs for every row.
function addon.GetDungeonQuestSummary(dungeon)
    if not questData.IsReady() or not addon.IsDungeonCharacterReady() then return end
    local route = addon.GetDungeonRoute(dungeon)
    if not route.grouped then return end
    local _, _, progress = addon.GetDungeonChainSteps(route, true)
    return progress
end

function addon.GetDungeonQuestCount(dungeon)
    local _, total = addon.GetDungeonQuestProgress(dungeon)
    return total or (dungeon.id == "drowned" and "Unavailable" or "Unverified")
end

function addon.GetDungeonQuestProgress(dungeon)
    if dungeon.id == "drowned" then
        local route = GetDrownedRoute()
        if not route then return end
        local _, _, groups = addon.GetDungeonChainSteps(route, true)
        return groups.completed, groups.total, groups.inLog
    end
    local entries = GetCatalogueEntries(dungeon.id)
    if not entries then return end
    local completed, total = 0, 0
    for _, id in ipairs(entries) do
        if IsRegularDungeonQuest(id) then
            total = total + 1
            if IsTurnedIn(id) then completed = completed + 1 end
        end
    end
    return completed, total, CountDungeonQuestsInLog(dungeon)
end

function addon.GetQuestAreaName(area)
    if IsSecret(area) or type(area) ~= "number" or area <= 0 then return end
    local name = Read(questData.GetZoneName, area)
    if type(name) == "string" and name ~= "" then return name end
end

function addon.GetQuestLocation(id, field)
    local name, endpoints = GetEndpoint(id, field)
    if not name or not endpoints or not questData.GetNearestEndpoint then return name end
    local _, area, nearestName = questData.GetNearestEndpoint(endpoints)
    local zone = addon.GetQuestAreaName(area)
    name = nearestName or name
    return zone and name .. ", " .. zone or name
end

-- Keep known outdoor stops usable even when Questie has no friendly NPC spawn.
local ekkal = "Ekkal, Ruins of Eldarath, Azshara"
local rageroar = "Gatekeeper Rageroar, Ursolan, Azshara"
local korsa = "Korsa, Legashi Stronghold, Azshara"
local gorn = "Gorn One Eye, Timbermaw Hold"
local nok = "Lorekeeper Nok, Ursolan, Azshara"
local ogtinc = "Ogtinc, Azshara"
local nara = "Nara Wildmane, Elder Rise, Thunder Bluff"
local mathrengyl = "Mathrengyl Bearwalker, Cenarion Enclave, Darnassus"
local timear = "Archmage Timear, Dalaran"
local muln = "Muln Earthfury, Skywatcher Plateau, Mulgore"
local mourner = "Knight of Mourning, Tirisfal Glades"
local blackmawStops = {
    [86746] = {ekkal, ekkal}, [86752] = {ekkal, rageroar}, [86791] = {rageroar, korsa},
    [86777] = {korsa, korsa}, [86792] = {korsa, korsa}, [86797] = {korsa, rageroar},
    [86798] = {rageroar, gorn}, [87346] = {gorn, gorn}, [86814] = {gorn, rageroar},
    [92065] = {rageroar, rageroar}, [92066] = {nok, nok}, [92069] = {ogtinc, ogtinc},
    [92070] = {nil, "Unele, Ursolan, Azshara"},
    [92343] = {nara, nara}, [92344] = {mathrengyl, mathrengyl},
    [92345] = {"Commander Truesong, Azshara", mathrengyl},
    [92346] = {"Jediga, Valormok, Azshara", nara},
    [97173] = {timear, timear}, [97198] = {muln, muln}, [97327] = {ekkal, ekkal},
    [93030] = {mourner, mourner}, [99187] = {mourner, mourner},
}

function addon.FindDungeonQuestChainEntry(groups, id, preferredId)
    local firstStep, firstBreadcrumb, ownEntry
    for _, entry in ipairs(groups and groups.quests or {}) do
        local step = entry.stepNumbers[id]
        if step ~= nil then
            if entry.id == preferredId then return entry end
            if entry.id == id then ownEntry = entry end
            if step then
                firstStep = firstStep or entry
            else
                firstBreadcrumb = firstBreadcrumb or entry
            end
        end
    end
    return ownEntry or firstStep or firstBreadcrumb
end

-- A terminal repeat of the same quest (e.g. Counting Out Time) is an offer
-- unlocked by the last turn-in. Keep the actual prerequisite and follow-up
-- for availability and browsing, but stop numbering at the one-time quest.
function addon.GetRepeatablePredecessor(id)
    if not IsRepeatable(id) then return end
    local following = questData.Quest(id, "nextQuestInChain")
    if following and following ~= 0 then return end
    local any, all = ReadPrerequisites(id)
    local required = any or all
    local previous = required and #required == 1 and required[1]
    if not previous or previous <= 0 or questData.Quest(previous, "nextQuestInChain") ~= id then return end
    local name = QuestName(id)
    if name and name == QuestName(previous) and not IsRepeatable(previous) then return previous end
end

local function GetSinglePrerequisite(id)
    local any, all = ReadPrerequisites(id)
    local required = any or all
    if not required or not next(required) then return end
    if #required == 1 and required[1] > 0 then
        if addon.GetRepeatablePredecessor(id) then return end
        return required[1]
    end
    return nil, required
end

-- Follow only reciprocal, unambiguous links. An external prerequisite still
-- gates the first step, but need not belong to this chain (e.g. 358 → 405).
local function GetLinearQuestChain(id, buildRoute)
    local seen = {[id] = true}
    local backwards = buildRoute and {id}
    local root, step = id, 1
    local previous, boundary = GetSinglePrerequisite(root)
    while previous do
        if seen[previous] then return end
        if not QuestName(previous) or questData.Quest(previous, "nextQuestInChain") ~= root then break end
        seen[previous], root, step = true, previous, step + 1
        if backwards then backwards[#backwards + 1] = previous end
        previous, boundary = GetSinglePrerequisite(root)
    end
    local route
    if backwards then
        route = {name = QuestName(root), area = "quest", grouped = true}
        for i = #backwards, 1, -1 do route[#route + 1] = backwards[i] end
    end
    local last, count = id, step
    local following = questData.Quest(last, "nextQuestInChain")
    while type(following) == "number" and following > 0 do
        if seen[following] then return end
        if not QuestName(following) or GetSinglePrerequisite(following) ~= last then break end
        seen[following], last, count = true, following, count + 1
        if route then route[#route + 1] = following end
        following = questData.Quest(last, "nextQuestInChain")
    end
    if count > 1 then
        -- A boundary prerequisite may point to a step only seen on the way forward.
        if previous and seen[previous] then return end
        if boundary then
            for _, prerequisite in ipairs(boundary) do
                if seen[math.abs(prerequisite)] then return end
            end
        end
        -- Tooltips and the journal must agree even if only one step is restricted.
        for questID in pairs(seen) do
            if not CharacterMatches(questID) then return end
        end
        if route then route.entries = {last} end
        return QuestName(root), step, count, route
    end
end

function addon.GetLinearQuestRoute(id)
    if not QuestName(id) then return end
    local _, _, _, route = GetLinearQuestChain(id, true)
    return route
end

-- Stop at the quest that grants the item. Some access quests have later
-- follow-ups or parallel prerequisites, so a linear chain can miss the key.
function addon.GetAccessQuestRoute(id)
    local item = accessByQuest[id]
    if not item or not QuestName(id) or not CharacterMatches(id) then return end
    local route = {area = "quest", name = QuestName(id), entries = {id}, grouped = true, accessItem = item}
    AddRouteQuest(route, {}, id)
    return route
end

local dungeonShortNames = {
    [2437] = "RFC", [16919] = "Thanes", [16611] = "RoL", [718] = "WC", [1581] = "Deadmines",
    [209] = "SFK", [16732] = "Wetlands Dig", [719] = "BFD", [717] = "Stocks", [16544] = "Dalaran",
    [721] = "Gnomer", [491] = "RFK", scarletGraveyard = "SM:GY", scarletLibrary = "SM:Lib",
    scarletArmory = "SM:Arm", scarletCathedral = "SM:Cath", drowned = "Drowned City", [722] = "RFD",
    [17780] = "Krol'dok", [1337] = "Ulda", [1176] = "ZF", [2100] = "Mara", alcaz = "Alcaz",
    [1477] = "ST", [1584] = "BRD", direMaulEast = "DM:E", direMaulWest = "DM:W", direMaulNorth = "DM:N",
    lbrs = "LBRS", ubrs = "UBRS", [1216] = "Blackmaw", [2057] = "Scholo",
    stratholmeLiving = "Strat:Live", stratholmeUndead = "Strat:UD", [16985] = "Shaper's",
    [796] = "SM", [1583] = "BRS", [2017] = "Strat", [2557] = "DM",
}

-- Use the numeric dungeon tag (81) in every locale. An empty result while
-- loading is not proof of an untagged quest.
local function ReadDungeonTag(id)
    local tag, _, readable = addon.ReadNativeQuestTag(id)
    if not readable then return end
    if tag then return tag == 81 end
    if Read(HaveQuestData or (C_QuestLog and C_QuestLog.HaveQuestData), id) == true then return false end
end

local pendingTags
local function RetryDungeonTags()
    local pending = pendingTags
    pendingTags = nil
    local changed
    for id in pairs(pending) do
        if ReadDungeonTag(id) then
            changed = true
            if addon.InvalidatePartyQuestTag then addon.InvalidatePartyQuestTag(id) end
        end
    end
    if changed then
        if addon.InvalidatePanQuestTooltip then addon.InvalidatePanQuestTooltip() end
        if addon.RefreshCursorQuestTooltip then addon.RefreshCursorQuestTooltip() end
        if addon.RefreshNPCTooltip then addon.RefreshNPCTooltip() end
    end
end

local function IsDungeonQuest(id)
    local tag = questInfo[id] and questInfo[id].tag
    if tag then return tag == "Dungeon" end
    if not ((C_QuestLog and C_QuestLog.GetQuestTagInfo) or GetQuestTagInfo) then return false end
    local dungeon = ReadDungeonTag(id)
    -- One retry for the whole tooltip cluster. Subsequent hovers always
    -- read the live tag, including after a restricted result.
    if dungeon == nil and C_Timer and C_Timer.After then
        if pendingTags then
            pendingTags[id] = true
        else
            pendingTags = {[id] = true}
            C_Timer.After(1, RetryDungeonTags)
        end
    end
    return dungeon
end

local function GetStandaloneDungeonName(id, route, entry)
    local override = questOverrides[id]
    if override and override.outsideDungeon then return end
    if route and ((entry and entry.id == id) or dungeonQuests[id]) then
        return dungeonShortNames[route.area] or route.name
    end
    local _, areas = addon.GetDungeonCatalogue()
    local dungeon = areas[questData.Quest(id, "zoneOrSort")]
    if not dungeon then return end
    if IsDungeonQuest(id) then
        return dungeonShortNames[dungeon.id] or dungeon.name
    end
end

function addon.GetQuestTooltipDetails(ids, includeRequirements)
    local details, chainGroups = {}, {}
    local attunement = addon.GetRaidAttunement()
    for _, id in ipairs(ids) do
        local name = QuestName(id)
        if name then
            local route = addon.GetDungeonChain(id, attunement)
            local groups = route and chainGroups[route]
            if route and groups == nil then
                local _, _, value = addon.GetDungeonChainSteps(route)
                groups = value or false
                chainGroups[route] = groups
            end
            local entry = addon.FindDungeonQuestChainEntry(groups, id)
            local chain = entry and (entry.expandable or entry.stepNumbers[id] == false) and entry
            local journal, step, count, kind
            if chain then
                journal, step, count = route.name, chain.stepNumbers[id], chain.stepCount
                kind = route.area == "onyxia" and "RA" or "DC"
            else
                journal, step, count = GetLinearQuestChain(id)
                kind = "QC"
            end
            local dungeon = kind == "DC" and (" · " .. (dungeonShortNames[route.area] or route.name)) or ""
            local tag = step and count > 1 and ("[%s %d/%d%s]"):format(kind, step, count, dungeon) or nil
            if not tag and not chain then
                local shortName = GetStandaloneDungeonName(id, route, entry)
                if shortName then tag = "[" .. shortName .. "]" end
            end
            local detail = {
                name = name, journal = journal,
                chainName = chain and chain.id ~= id and chain.name,
                tag = tag,
                optional = chain and step == false,
            }
            if includeRequirements then
                local override = questOverrides[id]
                local minimum = addon.GetQuestMinimumLevel(id, route)
                local races = questData.Quest(id, "requiredRaces")
                local classes = RequiredClasses(id)
                local any, all = ReadPrerequisites(id, route)
                detail.status, detail.state = GetQuestStatus(id, minimum, races, classes, any, all, override)
                if detail.state == "locked" then
                    local missing = GetMissingPrerequisiteText(any, all)
                    if missing ~= detail.status then detail.missing = missing end
                end
                detail.requirement = override and override.requirement
            end
            details[id] = detail
        end
    end
    return details
end

function addon.GetDungeonQuestPreview(route, id, chainRoot)
    local steps, _, groups = addon.GetDungeonChainSteps(route)
    local quest
    for _, step in ipairs(steps) do
        if step.id == id then quest = step break end
    end
    if not quest then return end

    local location = questLocations[id]
    local override = questOverrides[id]
    local stops = route.area == 1216 and blackmawStops[id]
    local entry = addon.FindDungeonQuestChainEntry(groups, id, chainRoot)
    local prerequisite = quest.state == "locked" and GetMissingPrerequisiteText(quest.any, quest.requires) or nil
    local position, progress
    if entry and (entry.expandable or entry.stepNumbers[id] == false) then
        local number = entry.stepNumbers[id]
        position = number and FormatChainStep(number, entry.stepCount) or "Optional breadcrumb"
        if not number then
            progress = quest.status
        elseif entry.state == "completed" then
            progress = "Chain complete"
        elseif entry.currentStepId == id then
            progress = quest.status
        elseif entry.stepPosition then
            local status = entry.currentStepStatus
            progress = status and ("Current: " .. entry.stepPosition .. " · " .. status)
                or ("Next required: " .. entry.stepPosition)
        end
    end
    return {
        objective = questObjectives[id] or (override and override.objective),
        objectiveNote = override and override.objectiveNote,
        pickupReminder = addon.GetDungeonPickupReminder(id)
            or (route.area == 719 and entry and entry.id == id and entry.dungeonObjective
                and addon.GetDungeonPickupReminder(entry.dungeonObjective.id)),
        requirement = override and override.requirement,
        requiredClasses = quest.requiredClasses,
        pickup = (location and location[1]) or (override and override.pickup)
            or (stops and stops[1]) or addon.GetQuestLocation(id, "startedBy"),
        pickupDungeon = quest.pickupDungeon,
        turnIn = location and (location[2] or location[1]) or (override and override.turnIn)
            or (stops and stops[2]) or addon.GetQuestLocation(id, "finishedBy"),
        position = position,
        chainName = position and entry.id ~= id and entry.name or nil,
        progress = quest.status == unavailableStatus and unavailableStatus or (progress ~= prerequisite and progress or nil),
        prerequisite = prerequisite,
    }
end
