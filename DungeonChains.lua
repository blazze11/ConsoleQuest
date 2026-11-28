local _, addon = ...
local db = QuestieLoader:ImportModule("QuestieDB")
local player = QuestieLoader:ImportModule("QuestiePlayer")
local data = QuestieLoader:ImportModule("TrackerData")
local distance = QuestieLoader:ImportModule("DistanceUtils")
local zones = QuestieLoader:ImportModule("ZoneDB")
local questLib = QuestieLoader:ImportModule("QuestieLib")
local professions = QuestieLoader:ImportModule("QuestieProfessions")
local corrections = QuestieLoader:ImportModule("QuestieCorrections")
local trackerUtils = QuestieLoader:ImportModule("TrackerUtils")
local catalogueQuests = addon.foreverDungeonQuests or {}
local questOverrides = addon.foreverDungeonQuestOverrides or {}
local catalogueObjectives = addon.foreverDungeonObjectives or {}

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

-- ZoneDB also contains raids, battlegrounds and expansion dungeons. List only Forever five-player areas.
local dungeonAreas = {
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

local dungeonAccess = {
    scarletArmory = "Access: Scarlet Key from Doan's Strongbox in the Library, or Lockpicking 175.",
    scarletCathedral = "Access: Scarlet Key from Doan's Strongbox in the Library, or Lockpicking 175.",
    direMaulWest = "Access: Crescent Key from Pusillin in East, or Lockpicking 300.",
    direMaulNorth = "Access: Crescent Key from Pusillin in East, or Lockpicking 300.",
    ubrs = "A group member needs the Seal of Ascension. The quest starts in Lower Blackrock Spire.",
    [1584] = "The Shadowforge Key opens shortcuts through the dungeon.",
    [2057] = "A group member can use the Skeleton Key to open the entrance in Caer Darrow.",
    stratholmeLiving = "The Scarlet Key opens the Scarlet Hold. Lockpicking 275 also works.",
    stratholmeUndead = "The Key to the City opens the side entrance. Lockpicking 275 also works.",
}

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
    local zoneDungeons = zones.GetDungeons and zones:GetDungeons()
    local list, areas = {}, {}
    for _, area in ipairs(dungeonAreas) do
        local dungeon = zoneDungeons and zoneDungeons[area]
        local wings = dungeonWings[area]
        if wings then
            local parent = {id = area, name = dungeon and dungeon[1] or wings[1][2]}
            areas[area] = parent
            for _, alias in ipairs(dungeon and dungeon[2] or {}) do areas[alias] = parent end
            for _, wing in ipairs(wings) do AddDungeon(list, areas, wing[1], wing[2], nil, parent) end
        elseif dungeon then
            local name = zones.GetLocalizedDungeonName and zones:GetLocalizedDungeonName(area) or dungeon[1]
            AddDungeon(list, areas, area, name, dungeon[2])
        end
    end
    for area, name in pairs(extraDungeons) do AddDungeon(list, areas, area, name) end
    AddDungeon(list, areas, "drowned", drownedCityName)
    for alias, id in pairs(dungeonAreaAliases) do areas[alias] = areas[id] end
    -- Dire Maul's wings have separate Questie area IDs.
    for area = 10022, 10027 do areas[area] = areas[2557] end
    table.sort(list, function(a, b)
        if a.low ~= b.low then return a.low < b.low end
        if a.high ~= b.high then return a.high < b.high end
        return a.name < b.name
    end)
    if zoneDungeons then catalogue, dungeonByArea = list, areas end
    return list, areas
end

local pickupDungeons = {}

local function FindDungeonSpawn(ids, query, areas)
    if not query then return end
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
    if seen[itemId] or not db.QueryItemSingle then return end
    seen[itemId] = true
    local query = db.QueryItemSingle
    local dungeon = FindDungeonSpawn(query(itemId, "npcDrops"), db.QueryNPCSingle, areas)
        or FindDungeonSpawn(query(itemId, "objectDrops"), db.QueryObjectSingle, areas)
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
    local starters = db.QueryQuestSingle(id, "startedBy")
    if not dungeon and starters then
        dungeon = FindDungeonSpawn(starters[1], db.QueryNPCSingle, areas)
            or FindDungeonSpawn(starters[2], db.QueryObjectSingle, areas)
        local seen = {}
        for _, item in ipairs(starters[3] or {}) do
            if dungeon then break end
            dungeon = FindItemPickup(item, areas, seen)
        end
    end
    if dungeonByArea then pickupDungeons[id] = dungeon or false end
    return dungeon
end

local function QuestName(id)
    local override = questOverrides[id]
    return db.QueryQuestSingle(id, "name") or (override and override.name)
end

local function IsQuestFlaggedComplete(id)
    local completed = Questie.db and Questie.db.char and Questie.db.char.complete
    return (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(id))
        or (completed and completed[id])
end

local function IsTurnedIn(id)
    if IsQuestFlaggedComplete(id) then return true end
    local override = questOverrides[id]
    for _, alternate in ipairs(override and override.equivalents or {}) do
        if IsQuestFlaggedComplete(alternate) then return true end
    end
end

addon.IsDungeonQuestTurnedIn = IsTurnedIn

local function IsOnQuest(id)
    return data.ContainsQuest(id) or (C_QuestLog and C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(id))
end

addon.IsQuestInLog = IsOnQuest

local function HasCompletedPrerequisites(any, all)
    if any then
        for _, id in ipairs(any) do
            if IsTurnedIn(id) then return true end
        end
        return false
    end
    for _, id in ipairs(all or {}) do
        if not IsTurnedIn(math.abs(id))
            and not (db.IsPreQuestGroupFulfilled and db:IsPreQuestGroupFulfilled({id})) then
            return false
        end
    end
    return true
end

local function GetDrownedRoute(id)
    if not db.QueryQuestSingle then return end
    local route = UnitFactionGroup and drownedCity[UnitFactionGroup("player")]
    if not route then return end
    if id == nil then return route end
    for _, step in ipairs(route) do
        if step == id then return route end
    end
end

local knownRoutes, catalogueEntries, routeByQuest, dungeonByQuest = {}, {}, {}, {}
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
    local any = db.QueryQuestSingle(id, "preQuestSingle")
    if any and next(any) then return any, nil end
    return nil, db.QueryQuestSingle(id, "preQuestGroup")
end

-- Dungeon Journal's Forever routes, checked against Blizzard's raid overview.
local onyxia = {
    Alliance = {minimum = 48, 4182, 4183, 4184, 4185, 4186, 4223, 4224, 4241,
        4242, 4264, 4282, 4322, 6402, 6403, 6501, 6502},
    Horde = {minimum = 55, 98325, 4903, 4941, 4974, 6566, 6567, 6568, 6569,
        6570, 6582, 6583, 6584, 6585, 6601, 6602},
}

function addon.GetRaidAttunement()
    local faction = UnitFactionGroup and UnitFactionGroup("player")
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
    return override and override.requiredClasses or db.QueryQuestSingle(id, "requiredClasses")
end

local function CharacterMatches(id)
    local races = db.QueryQuestSingle(id, "requiredRaces")
    local classes = RequiredClasses(id)
    return (not player.HasRequiredRace or player.HasRequiredRace(races))
        and (not player.HasRequiredClass or player.HasRequiredClass(classes))
end

local function AddRouteQuest(route, seen, id)
    if seen[id] or not QuestName(id) or not CharacterMatches(id) then return end
    seen[id] = true
    local any, all = ReadPrerequisites(id)
    for _, requirement in ipairs(any or all or {}) do
        AddRouteQuest(route, seen, math.abs(requirement))
    end
    local override = questOverrides[id]
    if override and override.leadIn then AddRouteQuest(route, seen, override.leadIn) end
    route[#route + 1] = id
    if not routeByQuest[id] then routeByQuest[id] = route end
end

local function GetCatalogueEntries(area)
    if catalogueEntries[area] then return catalogueEntries[area] end
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    local factions = catalogueQuests[area]
    if not (faction and factions and db.QueryQuestSingle) then return end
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
    local route, seen = {name = name, area = area, grouped = true, entries = entries, access = dungeonAccess[area]}, {}
    for _, id in ipairs(entries) do AddRouteQuest(route, seen, id) end
    knownRoutes[area] = route
    return route
end

function addon.GetDungeonChain(id, preferredRoute)
    for _, questId in ipairs(preferredRoute or {}) do
        if questId == id then return preferredRoute end
    end
    local route = GetDrownedRoute(id)
    if route or not id then return route end
    if not db.QueryQuestSingle then return end
    local dungeons, areas = addon.GetDungeonCatalogue()
    local owner = areas[dungeonByQuest[id]]
    if owner then
        local ownerRoute = GetCatalogueRoute(owner.id, owner.name)
        for _, questId in ipairs(ownerRoute or {}) do
            if questId == id then return ownerRoute end
        end
    end
    if routeByQuest[id] then return routeByQuest[id] end
    local area = db.QueryQuestSingle(id, "zoneOrSort")
    local dungeon = areas[area]
    if dungeon then GetCatalogueRoute(dungeon.id, dungeon.name) end
    for _, candidate in ipairs(dungeons) do
        if routeByQuest[id] then break end
        GetCatalogueRoute(candidate.id, candidate.name)
    end
    return routeByQuest[id]
end

local dungeonRoutes
function addon.GetDungeonRoute(dungeon)
    if dungeon.id == "drowned" then return GetDrownedRoute() or {name = dungeon.name} end
    local route = GetCatalogueRoute(dungeon.id, dungeon.name)
    if route then return route end
    local _, areas = addon.GetDungeonCatalogue()
    if not dungeonRoutes and db.QuestPointers and db.QueryQuestSingle then
        dungeonRoutes = {}
        local hiddenQuests = corrections.hiddenQuests or {}
        for id in pairs(db.QuestPointers) do
            local area = db.QueryQuestSingle(id, "zoneOrSort")
            local owner = areas[area]
            if owner and not hiddenQuests[id] then
                local races = db.QueryQuestSingle(id, "requiredRaces")
                local classes = RequiredClasses(id)
                if (not player.HasRequiredRace or player.HasRequiredRace(races))
                    and (not player.HasRequiredClass or player.HasRequiredClass(classes)) then
                    local route = dungeonRoutes[owner.id] or {name = owner.name, zoneQuests = true}
                    dungeonRoutes[owner.id] = route
                    route[#route + 1] = id
                end
            end
        end
        for _, route in pairs(dungeonRoutes) do table.sort(route) end
    end
    return dungeonRoutes and dungeonRoutes[dungeon.id] or {name = dungeon.name, zoneQuests = true}
end

local function GetEndpoint(id, field)
    local endpoint = db.QueryQuestSingle(id, field)
    if not endpoint then return end
    local npcs, objects, items = endpoint[1], endpoint[2], endpoint[3]
    if items and items[1] and db.QueryItemSingle then
        return db.QueryItemSingle(items[1], "name")
    end
    local name
    if npcs and npcs[1] and db.QueryNPCSingle then
        name = db.QueryNPCSingle(npcs[1], "name")
    elseif objects and objects[1] and db.QueryObjectSingle then
        name = db.QueryObjectSingle(objects[1], "name")
    end
    return name, {NPC = npcs, GameObject = objects}
end

function addon.GetDungeonQuestStarter(id)
    local questArea = dungeonByArea and db.QueryQuestSingle and db.QueryQuestSingle(id, "zoneOrSort")
    if not (addon.GetDungeonChain(id) or dungeonByArea and dungeonByArea[questArea]) then return end
    if IsTurnedIn(id) or IsOnQuest(id) then return end
    local _, starters = GetEndpoint(id, "startedBy")
    if not (starters and distance.GetNearestFinisherOrStarter and zones.GetUiMapIdByAreaId) then return end
    local spawn, area = distance.GetNearestFinisherOrStarter(starters)
    local mapId = spawn and area and zones:GetUiMapIdByAreaId(area)
    if mapId and mapId > 0 then return mapId, spawn end
end

local function RequirementNames(ids)
    local names = {}
    for _, id in ipairs(ids) do
        names[#names + 1] = QuestName(math.abs(id)) or ("Quest #" .. math.abs(id))
    end
    return table.concat(names, ", ")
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

local function ListCataloguePrerequisites(quest, byId)
    local prerequisites, seen = {}, {}
    local function Visit(id, optional)
        local step = byId[math.abs(id)]
        if not step or seen[step.id] then return end
        seen[step.id] = true
        if step.any then
            local alternative, priority
            for _, candidate in ipairs(step.any) do
                local option = byId[math.abs(candidate)]
                if option then
                    local rank = option.state == "completed" and 4 or option.state == "ready" and 3
                        or option.state == "active" and 2 or option.state == "locked" and 0 or 1
                    if not priority or rank > priority then alternative, priority = candidate, rank end
                end
            end
            if alternative then Visit(alternative, optional) end
        else
            for _, requirement in ipairs(step.requires or {}) do Visit(requirement, optional) end
        end
        if step.leadIn then Visit(step.leadIn, true) end
        if step ~= quest then
            if optional then
                local leadIn = {optional = true}
                for key, value in pairs(step) do leadIn[key] = value end
                step = leadIn
            end
            prerequisites[#prerequisites + 1] = step
        end
    end
    Visit(quest.id)
    return prerequisites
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
    return nextRequired
end

local function FormatChainStep(number, total)
    return ("Step %d of %d"):format(number, total)
end

local function GetChainListStatus(entry, currentStep, objective)
    if entry.state == "completed" then return entry.status, entry.state end
    if IsStepInLog(entry) then
        if objective and objective.state == "completed" then
            local status = entry.state == "active" and "Final quest in log" or "Final quest ready to turn in"
            return "Dungeon quest turned in · " .. status, entry.state
        end
        return entry.status, entry.state
    end

    local current = IsStepInLog(currentStep) and currentStep
    local currentStatus = current and current.status .. ": " .. current.name
    if objective then
        if objective.state == "completed" then
            return "Dungeon quest turned in · " .. (currentStatus or "Follow-up pending"), currentStep and currentStep.state
        elseif objective.state == "active" or objective.state == "ready" then
            local status = objective.state == "active" and "Dungeon quest in log" or "Dungeon quest ready to turn in"
            if entry.name ~= objective.name then status = status .. ": " .. objective.name end
            return status, objective.state
        elseif not objective.state then
            return "Dungeon quest available"
        end
    end
    if entry.state == "locked" and current then return currentStatus, current.state end
    local statusQuest = objective or entry
    return statusQuest.status == "Requirements met" and "Available" or statusQuest.status, statusQuest.state
end

local function GetCatalogueObjectiveId(id, area)
    local objectiveId = catalogueObjectives[id]
    if type(objectiveId) == "table" then return objectiveId[area] end
    return objectiveId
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
        end
    end
    return ids
end

local function GroupDungeonSteps(route, steps, dungeon)
    local quests, byId = {}, {}
    local completed, total, inLog = 0, 0, 0
    local countedObjectives = {}
    local parentId = dungeon and dungeon.parent and dungeon.parent.id
    for _, step in ipairs(steps) do byId[step.id] = step end
    local function AddEntry(entry, prerequisites, objectiveId)
        entry.prerequisites = prerequisites
        entry.expandable = #prerequisites > 0
        local stepNumbers, count = {}, 0
        for _, step in ipairs(prerequisites) do
            if not step.optional then count = count + 1 end
            stepNumbers[step.id] = not step.optional and count
        end
        stepNumbers[entry.id] = count + 1
        entry.stepNumbers, entry.stepCount = stepNumbers, count + 1
        entry.dungeonObjective = stepNumbers[objectiveId] and byId[objectiveId]
        local current = GetCurrentChainStep(entry, prerequisites, entry.dungeonObjective)
        if current then
            entry.currentStepId = current.id
            entry.currentStepStatus = IsStepInLog(current) and current.status or nil
            if count > 0 then entry.stepPosition = FormatChainStep(stepNumbers[current.id], entry.stepCount) end
        end
        entry.summary, entry.listState = GetChainListStatus(entry, current, entry.dungeonObjective)
        if entry.repeatable then
            entry.summary = entry.summary .. " · Repeatable"
        else
            total = total + 1
            if entry.state == "completed" then completed = completed + 1 end
            local objective = entry.dungeonObjective or entry
            if IsStepInLog(objective) and not countedObjectives[objective.id] then
                countedObjectives[objective.id] = true
                inLog = inLog + 1
            end
        end
        if not entry.pickupDungeon then
            for _, step in ipairs(prerequisites) do
                local pickupId = step.pickupDungeon and step.pickupDungeon.id
                if pickupId and (pickupId == route.area or pickupId == parentId) then
                    entry.chainPickup = step
                    entry.summary = entry.summary .. "\nDungeon pickup: " .. step.name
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
                AddEntry(entry, ListCataloguePrerequisites(entry, byId), GetCatalogueObjectiveId(id, route.area))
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
    return {quests = quests, completed = completed, total = total, inLog = inLog}
end

local function QuestTitle(id, name, grouped)
    if not grouped then
        return questLib.GetColoredQuestName and questLib:GetColoredQuestName(id, true, false) or name
    end
    local override = questOverrides[id]
    local level = override and override.questLevel or questLib.GetEffectiveQuestLevel and questLib.GetEffectiveQuestLevel(id)
        or db.QueryQuestSingle(id, "questLevel")
    if not level or level <= 0 then return name end
    if dungeonQuests[id] then return ("[%dD] %s"):format(level, name) end
    local prefix = questLib.GetLevelString and questLib:GetLevelString(id, level) or ("[%d] "):format(level)
    return prefix .. name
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
    local faction = C_Reputation and C_Reputation.GetFactionDataByID and C_Reputation.GetFactionDataByID(factionId)
    local name, reaction, lower, upper, current
    if faction then
        name, reaction = faction.name, faction.reaction
        lower, upper, current = faction.currentReactionThreshold, faction.nextReactionThreshold, faction.currentStanding
    end
    if type(reaction) == "nil" and GetFactionInfoByID then
        local _
        name, _, reaction, lower, upper, current = GetFactionInfoByID(factionId)
    end
    if type(reaction) ~= "number" or issecretvalue and issecretvalue(reaction) then return end
    if type(name) ~= "string" or issecretvalue and issecretvalue(name) then name = nil end

    local target = ReputationStandingLabel(required)
    local met = reaction >= required
    local progress = {name = name, reaction = reaction, standing = ReputationStandingLabel(reaction),
        target = target, met = met}
    if met then
        progress.fraction = 1
        progress.label = target
        progress.summary = target and (target .. " reached")
    elseif type(lower) == "number" and type(upper) == "number" and type(current) == "number"
        and not (issecretvalue and (issecretvalue(lower) or issecretvalue(upper) or issecretvalue(current))) then
        -- For the next standing, use the faction's own threshold.
        local threshold = reaction + 1 == required and upper or reputationThresholds[required]
        if threshold and threshold > lower then
            local total = threshold - lower
            local earned = math.max(0, math.min(total, current - lower))
            local remaining = total - earned
            progress.fraction = earned / total
            progress.label = ("%s / %s"):format(formatReputation(earned), formatReputation(total))
            if target then
                progress.summary = ("%s to %s"):format(formatReputation(remaining), target)
            end
        end
    end
    return progress
end

local function GetRequirementStatus(id, override)
    if not override then return end
    if override.skill and professions and professions.HasProfessionAndSkillLevel then
        local hasProfession, hasLevel = professions:HasProfessionAndSkillLevel(override.skill)
        if not (hasProfession and hasLevel) then return "Profession requirement unmet" end
    end
    local reputation = addon.GetQuestReputationProgress(id)
    if reputation and not reputation.met then
        if reputation.name and reputation.summary then return reputation.name .. " · " .. reputation.summary end
        return "Reputation too low"
    end
end

local function GetQuestStatus(id, level, races, classes, any, all, override)
    local inLog = IsOnQuest(id)
    local repeating = inLog and (override and override.repeatable or db.IsRepeatable and db.IsRepeatable(id))
    if not repeating and IsTurnedIn(id) then return "Turned in", "completed" end
    if inLog then
        local quest = data.GetQuest(id)
        local ready = (C_QuestLog and C_QuestLog.ReadyForTurnIn and C_QuestLog.ReadyForTurnIn(id))
            or (quest and quest.IsComplete and quest:IsComplete() == 1)
        if ready then return "Ready to turn in", "ready" end
        return "In quest log", "active"
    end
    if player.HasRequiredRace and not player.HasRequiredRace(races) then return "Faction or race restricted", "locked" end
    if player.HasRequiredClass and not player.HasRequiredClass(classes) then return "Class restricted", "locked" end
    if level and UnitLevel and UnitLevel("player") < level then return "Level too low", "locked" end
    local requirement = GetRequirementStatus(id, override)
    if requirement then return requirement, "locked" end
    if not HasCompletedPrerequisites(any, all) then return "Prerequisites incomplete", "locked" end
    return "Requirements met"
end

function addon.GetQuestListState(id)
    local override = questOverrides[id]
    local level = override and override.level or db.QueryQuestSingle(id, "requiredLevel")
    local any, all = ReadPrerequisites(id)
    local _, state = GetQuestStatus(id, level, db.QueryQuestSingle(id, "requiredRaces"),
        RequiredClasses(id), any, all, override)
    return state
end

function addon.GetDungeonChainSteps(route)
    local steps, activeId, nextId = {}, nil, nil
    local _, areas = addon.GetDungeonCatalogue()
    for _, id in ipairs(route) do
        local name = QuestName(id)
        if name then
            local override = questOverrides[id]
            local level = (id == route[1] and route.minimum) or override and override.level
                or db.QueryQuestSingle(id, "requiredLevel")
            local races = db.QueryQuestSingle(id, "requiredRaces")
            local classes = RequiredClasses(id)
            local any, all = ReadPrerequisites(id, route)
            local status, state = GetQuestStatus(id, level, races, classes, any, all, override)
            if state == "ready" or state == "active" then
                activeId = activeId or id
            elseif not state then
                nextId = nextId or id
            end
            local starter = GetEndpoint(id, "startedBy")
            local objectiveArea = override and override.objectiveDungeon
            local objectiveDungeon = areas[objectiveArea]
            local meta = {status}
            if level and level > 0 then meta[#meta + 1] = "Min. level " .. level end
            local detail = table.concat(meta, "  ·  ")
            if starter then detail = detail .. "\nStarts with " .. starter end
            if any and #any > 0 then
                detail = detail .. "\n" .. (#any > 1 and "Complete any: " or "Complete: ") .. RequirementNames(any)
            elseif all and #all > 0 then
                detail = detail .. "\nComplete all: " .. RequirementNames(all)
            end
            steps[#steps + 1] = {
                id = id, name = name, text = QuestTitle(id, name, route.grouped), detail = detail, state = state,
                requires = any or all, pickupDungeon = route.grouped and GetPickupDungeon(id),
                objectiveDungeon = objectiveDungeon and objectiveDungeon.name,
                grouped = route.grouped, any = any, requiredClasses = classes,
                leadIn = override and override.leadIn, repeatable = override and override.repeatable,
                status = status,
                minLevel = level,
            }
        end
    end
    local grouped = route.grouped and GroupDungeonSteps(route, steps, areas[route.area])
    return steps, activeId or nextId or (steps[1] and steps[1].id), grouped
end

function addon.GetDungeonQuestCount(dungeon)
    local _, total = addon.GetDungeonQuestProgress(dungeon)
    return total or (dungeon.id == "drowned" and "Unavailable" or "Unverified")
end

function addon.GetDungeonQuestProgress(dungeon)
    if dungeon.id == "drowned" then
        local route = GetDrownedRoute()
        if not route then return end
        local _, _, groups = addon.GetDungeonChainSteps(route)
        return groups.completed, groups.total, groups.inLog
    end
    local entries = GetCatalogueEntries(dungeon.id)
    if not entries then return end
    local completed, total, inLog = 0, 0, 0
    local countedObjectives = {}
    for _, id in ipairs(entries) do
        local override = questOverrides[id]
        if not (override and override.repeatable) then
            total = total + 1
            if IsTurnedIn(id) then completed = completed + 1 end
            local objectiveId = GetCatalogueObjectiveId(id, dungeon.id) or id
            if not countedObjectives[objectiveId] and IsOnQuest(objectiveId) and not IsTurnedIn(objectiveId) then
                countedObjectives[objectiveId] = true
                inLog = inLog + 1
            end
        end
    end
    return completed, total, inLog
end

local function GetQuestLocation(id, field)
    local name, endpoints = GetEndpoint(id, field)
    if not name or not endpoints or not distance.GetNearestFinisherOrStarter then return name end
    local spawn, area, nearestName = distance.GetNearestFinisherOrStarter(endpoints)
    local zone = area and trackerUtils.GetZoneNameByID and trackerUtils:GetZoneNameByID(area)
    return zone and (nearestName or name) .. ", " .. zone or name, spawn, area
end

-- Keep known outdoor stops usable even when Questie has no friendly NPC spawn.
local ekkal = {mapID = 1447, x = 0.420, y = 0.389, label = "Ekkal, Ruins of Eldarath, Azshara"}
local rageroar = {mapID = 1447, x = 0.424, y = 0.202, label = "Gatekeeper Rageroar, Ursolan, Azshara"}
local korsa = {mapID = 1447, x = 0.630, y = 0.233, label = "Korsa, Legashi Stronghold, Azshara"}
local gorn = {mapID = 1448, x = 0.652, y = 0.026, label = "Gorn One Eye, Timbermaw Hold"}
local nok = {mapID = 1447, x = 0.414, y = 0.200, label = "Lorekeeper Nok, Ursolan, Azshara"}
local ogtinc = {mapID = 1447, x = 0.424, y = 0.427, label = "Ogtinc, Azshara"}
local nara = {mapID = 1456, x = 0.756, y = 0.310, label = "Nara Wildmane, Elder Rise, Thunder Bluff"}
local mathrengyl = {mapID = 1457, x = 0.354, y = 0.084, label = "Mathrengyl Bearwalker, Cenarion Enclave, Darnassus"}
local timear = {mapID = 1416, x = 0.154, y = 0.740, label = "Archmage Timear, Dalaran"}
local muln = {mapID = 1412, x = 0.334, y = 0.225, label = "Muln Earthfury, Skywatcher Plateau, Mulgore"}
local mourner = {mapID = 1420, x = 0.176, y = 0.674, label = "Knight of Mourning, Tirisfal Glades"}
local blackmawStops = {
    [86746] = {ekkal, ekkal}, [86752] = {ekkal, rageroar}, [86791] = {rageroar, korsa},
    [86777] = {korsa, korsa}, [86792] = {korsa, korsa}, [86797] = {korsa, rageroar},
    [86798] = {rageroar, gorn}, [87346] = {gorn, gorn}, [86814] = {gorn, rageroar},
    [92065] = {rageroar, rageroar}, [92066] = {nok, nok}, [92069] = {ogtinc, ogtinc},
    [92070] = {nil, {mapID = 1447, x = 0.434, y = 0.174, label = "Unele, Ursolan, Azshara"}},
    [92343] = {nara, nara}, [92344] = {mathrengyl, mathrengyl},
    [92345] = {{mapID = 1447, x = 0.118, y = 0.783, label = "Commander Truesong, Azshara"}, mathrengyl},
    [92346] = {{mapID = 1447, x = 0.225, y = 0.514, label = "Jediga, Valormok, Azshara"}, nara},
    [97173] = {timear, timear}, [97198] = {muln, muln}, [97327] = {ekkal, ekkal},
    [93030] = {mourner, mourner}, [99187] = {mourner, mourner},
}

local function GetPreparationStop(id, turnIn)
    local stops = blackmawStops[id]
    local point = stops and stops[turnIn and 2 or 1]
    local override = questOverrides[id]
    local label = override and (turnIn and override.turnIn or not turnIn and override.pickup)
    if point then return label or point.label, point end
    local name, spawn, area = GetQuestLocation(id, turnIn and "finishedBy" or "startedBy")
    local mapID = spawn and area and zones.GetUiMapIdByAreaId and zones:GetUiMapIdByAreaId(area)
    if mapID and mapID > 0 and type(spawn[1]) == "number" and type(spawn[2]) == "number" then
        point = {mapID = mapID, x = spawn[1] / 100, y = spawn[2] / 100}
    end
    return label or name, point
end

function addon.HasDungeonPreparation(dungeon)
    return dungeon and dungeon.id == 1216
end

function addon.GetDungeonPreparation(dungeon)
    local route = addon.GetDungeonRoute(dungeon)
    local steps, _, groups = addon.GetDungeonChainSteps(route)
    local byId = {}
    for _, step in ipairs(steps) do byId[step.id] = step end

    local pickup = {heading = "Pick up now"}
    local first = {heading = "Do first"}
    local inside = {heading = "Pick up inside"}
    local inLog = {heading = "In quest log"}
    local unknown = {heading = "Pickup unverified"}
    for _, entry in ipairs(groups and groups.quests or {}) do
        local objective = entry.dungeonObjective or entry
        -- Blackmaw Pouches has a separate repeatable quest after the first turn-in.
        if objective.state ~= "completed" and not entry.repeatable and objective.id ~= 96246 then
            local step = byId[entry.currentStepId] or objective
            local category, label, point, status
            if IsStepInLog(objective) then
                step, category = objective, inLog
            elseif objective.pickupDungeon and objective.pickupDungeon.id == dungeon.id
                and objective == step and not objective.state then
                category = inside
            elseif step ~= objective or objective.state == "locked" then
                category = first
            else
                step, category = objective, pickup
            end
            local state = step.state
            if state == "active" then
                status = step.status
                point = addon.GetWorldMapQuestPoint(step.id)
            elseif state == "ready" then
                label, point = GetPreparationStop(step.id, true)
                status = label and "Turn in: " .. label or step.status
                point = point or addon.GetWorldMapQuestPoint(step.id)
            elseif state == "locked" then
                status = step.status == "Level too low" and ("Requires level %d"):format(step.minLevel) or step.status
            else
                label, point = GetPreparationStop(step.id, false)
                status = label and (category == first and "Pick up: " .. label or label)
                if category == pickup and (not label or step.id == 92067) then
                    local override = questOverrides[step.id]
                    category, point, status = unknown, nil, override and override.objective
                end
            end
            if step ~= objective then
                local position = entry.stepNumbers[step.id]
                local chain = objective.name .. (position and " · " .. FormatChainStep(position, entry.stepCount) or "")
                status = (status and status .. "\n" or "") .. chain
            end
            category[#category + 1] = {
                id = step.id, text = step.text, state = state, root = entry.id, route = route,
                description = status, point = point,
            }
        end
    end
    return {pickup, first, inside, inLog, unknown}
end

function addon.FindDungeonQuestChainEntry(groups, id, preferredId)
    local firstMatch, ownEntry
    for _, entry in ipairs(groups and groups.quests or {}) do
        if entry.stepNumbers[id] ~= nil then
            if entry.id == preferredId then return entry end
            if entry.id == id then ownEntry = entry end
            firstMatch = firstMatch or entry
        end
    end
    return ownEntry or firstMatch
end

local function GetMissingPrerequisiteText(any, all)
    if HasCompletedPrerequisites(any, all) then return end
    if any then
        return (#any > 1 and "Complete any of " or "Complete ") .. RequirementNames(any)
    end
    local unmet = {}
    for _, id in ipairs(all or {}) do
        if not HasCompletedPrerequisites(nil, {id}) then unmet[#unmet + 1] = id end
    end
    return (#unmet > 1 and "Complete all of " or "Complete ") .. RequirementNames(unmet)
end

local function GetSinglePrerequisite(id)
    local any, all = ReadPrerequisites(id)
    local required = any or all
    if not required or not next(required) then return end
    if #required == 1 and required[1] > 0 then return required[1] end
    return false
end

local function GetLinearQuestChain(id, buildRoute)
    local seen = {[id] = true}
    local backwards = buildRoute and {id}
    local root, step = id, 1
    local previous = GetSinglePrerequisite(root)
    while previous do
        if seen[previous] or not QuestName(previous) or db.QueryQuestSingle(previous, "nextQuestInChain") ~= root then return end
        seen[previous], root, step = true, previous, step + 1
        if backwards then backwards[#backwards + 1] = previous end
        previous = GetSinglePrerequisite(root)
    end
    if previous == false then return end
    local route
    if backwards then
        route = {name = QuestName(root), area = "quest", grouped = true}
        for i = #backwards, 1, -1 do route[#route + 1] = backwards[i] end
    end
    local last, count = id, step
    local following = db.QueryQuestSingle(last, "nextQuestInChain")
    while following and following > 0 do
        if seen[following] or not QuestName(following) or GetSinglePrerequisite(following) ~= last then return end
        seen[following], last, count = true, following, count + 1
        if route then route[#route + 1] = following end
        following = db.QueryQuestSingle(last, "nextQuestInChain")
    end
    if count > 1 then
        if route then route.entries = {last} end
        return QuestName(root), step, count, route
    end
end

function addon.GetLinearQuestRoute(id)
    if not (QuestName(id) and CharacterMatches(id)) then return end
    local _, _, _, route = GetLinearQuestChain(id, true)
    for _, step in ipairs(route or {}) do
        if not CharacterMatches(step) then return end
    end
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

local function GetStandaloneDungeonName(id, route, entry)
    if route and ((entry and entry.id == id) or dungeonQuests[id]) then
        return dungeonShortNames[route.area] or route.name
    end
    local _, areas = addon.GetDungeonCatalogue()
    local dungeon = areas[db.QueryQuestSingle(id, "zoneOrSort")]
    if dungeon and db.IsDungeonQuest and db.IsDungeonQuest(id) then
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
            local chain = entry and entry.expandable and entry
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
                local minimum = (route and id == route[1] and route.minimum) or override and override.level
                    or db.QueryQuestSingle(id, "requiredLevel")
                local races = db.QueryQuestSingle(id, "requiredRaces")
                detail.classes = RequiredClasses(id)
                local any, all = ReadPrerequisites(id, route)
                detail.status, detail.state = GetQuestStatus(id, minimum, races, detail.classes, any, all, override)
                if detail.state == "locked" then detail.missing = GetMissingPrerequisiteText(any, all) end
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
    local position, progress
    if entry and entry.expandable then
        local number = entry.stepNumbers[id]
        position = number and FormatChainStep(number, entry.stepCount) or "Optional step"
        if entry.state == "completed" then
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
        requirement = override and override.requirement,
        requiredClasses = quest.requiredClasses,
        pickup = (location and location[1]) or (override and override.pickup)
            or (stops and stops[1] and stops[1].label) or GetQuestLocation(id, "startedBy"),
        pickupDungeon = quest.pickupDungeon,
        turnIn = location and (location[2] or location[1]) or (override and override.turnIn)
            or (stops and stops[2] and stops[2].label) or GetQuestLocation(id, "finishedBy"),
        position = position,
        chainName = position and entry.id ~= id and entry.name or nil,
        progress = progress,
    }
end
