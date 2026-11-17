local _, addon = ...
local db = QuestieLoader:ImportModule("QuestieDB")
local player = QuestieLoader:ImportModule("QuestiePlayer")
local data = QuestieLoader:ImportModule("TrackerData")
local distance = QuestieLoader:ImportModule("DistanceUtils")
local zones = QuestieLoader:ImportModule("ZoneDB")
local questLib = QuestieLoader:ImportModule("QuestieLib")
local corrections = QuestieLoader:ImportModule("QuestieCorrections")
local trackerUtils = QuestieLoader:ImportModule("TrackerUtils")
local catalogueQuests = addon.foreverDungeonQuests or {}
local questOverrides = addon.foreverDungeonQuestOverrides or {}

local drownedCityName = "The Drowned City"

-- The guide index supplies membership and display order. Questie supplies the actual links and requirements.
-- https://www.wowhead.com/forever/guide/the-drowned-city-dungeon-overview-location-rewards
local drownedCity = {
    Alliance = {203, 204, 207, 205, 95786, 95787, 95788, 97130, 95789, 95791, 95799, 95798,
        name = drownedCityName, grouped = true},
    Horde = {629, 95748, 95770, 95773, 95775, 95776, 96774, 95789, 95791, 96078,
        name = drownedCityName, grouped = true},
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
local catalogue, dungeonByArea

-- Forever's recommended ranges and regular encounters. Combined wings use their total.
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
    [796] = {30, 46, "Tirisfal Glades", 8, "Horde"},
    drowned = {35, 40, "Stranglethorn Vale", 5},
    [722] = {37, 46, "The Barrens", 4, "Horde"},
    [17780] = {40, 45, "Riverglades", 6},
    [1337] = {41, 51, "Badlands", 8},
    [1176] = {44, 54, "Tanaris", 9},
    [2100] = {46, 55, "Desolace", 8},
    alcaz = {48, 53, "Dustwallow Marsh", 5},
    [1477] = {50, 60, "Swamp of Sorrows", 9},
    [1584] = {52, 60, "Blackrock Mountain", 21},
    [2557] = {54, 60, "Feralas", 18},
    [1583] = {55, 60, "Blackrock Mountain", 16},
    [1216] = {55, 60, "Azshara", 7},
    [2057] = {58, 60, "Western Plaguelands", 14},
    [2017] = {58, 60, "Eastern Plaguelands", 13},
    [16985] = {58, 60, "Un'Goro Crater", 9},
}

local function AddDungeon(list, areas, id, name, aliases)
    local facts = dungeonFacts[id]
    local dungeon = {
        id = id, name = name, low = facts[1], high = facts[2],
        levels = ("%d–%d"):format(facts[1], facts[2]), zone = facts[3],
        encounters = facts[4], faction = facts[5] or "Neutral",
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
        if dungeon then
            local name = zones.GetLocalizedDungeonName and zones:GetLocalizedDungeonName(area) or dungeon[1]
            AddDungeon(list, areas, area, name, dungeon[2])
        end
    end
    for area, name in pairs(extraDungeons) do AddDungeon(list, areas, area, name) end
    if areas[16544] then areas[16560] = areas[16544] end
    -- Dire Maul's wings have separate Questie area IDs.
    for area = 10022, 10027 do areas[area] = areas[2557] end
    AddDungeon(list, areas, "drowned", drownedCityName)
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

local function IsTurnedIn(id)
    local completed = Questie.db and Questie.db.char and Questie.db.char.complete
    return (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(id))
        or (completed and completed[id])
end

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

local function ReadPrerequisites(id)
    local override = questOverrides[id]
    if override and (override.any or override.all) then return override.any, override.all end
    local any = db.QueryQuestSingle(id, "preQuestSingle")
    if any and next(any) then return any, nil end
    return nil, db.QueryQuestSingle(id, "preQuestGroup")
end

local function CharacterMatches(id)
    local races = db.QueryQuestSingle(id, "requiredRaces")
    local classes = db.QueryQuestSingle(id, "requiredClasses")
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
    local route, seen = {name = name, area = area, grouped = true, entries = entries}, {}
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
    if routeByQuest[id] then return routeByQuest[id] end
    if not db.QueryQuestSingle then return end
    local _, areas = addon.GetDungeonCatalogue()
    local area = db.QueryQuestSingle(id, "zoneOrSort")
    local dungeon = areas[area]
    if dungeon then GetCatalogueRoute(dungeon.id, dungeon.name) end
    if not routeByQuest[id] then
        local catalogueDungeon = areas[dungeonByQuest[id]]
        if catalogueDungeon then GetCatalogueRoute(catalogueDungeon.id, catalogueDungeon.name) end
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
                local classes = db.QueryQuestSingle(id, "requiredClasses")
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
    if IsTurnedIn(id) or data.ContainsQuest(id) then return end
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
                        or option.state == "active" and 2 or option.state == "locked" and 0 or 1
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
    return prerequisites
end

local function GroupDungeonSteps(route, steps)
    local quests, byId = {}, {}
    for _, step in ipairs(steps) do byId[step.id] = step end
    local function AddEntry(entry, prerequisites)
        entry.prerequisites = prerequisites
        entry.expandable = #prerequisites > 0
        entry.summary = entry.minLevel and entry.minLevel > 0
            and "Available from level " .. entry.minLevel or entry.shortStatus
        if not entry.pickupDungeon then
            for _, step in ipairs(prerequisites) do
                if step.pickupDungeon and step.pickupDungeon.id == route.area then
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
            if entry then AddEntry(entry, ListCataloguePrerequisites(entry, byId)) end
        end
        return {quests = quests}
    end
    for _, quest in ipairs(steps) do
        if dungeonQuests[quest.id] then
            local entry = byId[finalHandIns[quest.id]] or quest
            AddEntry(entry, ListPrerequisites(entry, steps, byId))
        end
    end
    return {quests = quests}
end

local function QuestTitle(id, name, grouped)
    if not grouped then
        return questLib.GetColoredQuestName and questLib:GetColoredQuestName(id, true, false) or name
    end
    local level = questLib.GetEffectiveQuestLevel and questLib.GetEffectiveQuestLevel(id)
        or db.QueryQuestSingle(id, "questLevel")
    if not level or level <= 0 then return name end
    if dungeonQuests[id] then return ("[%dD] %s"):format(level, name) end
    local prefix = questLib.GetLevelString and questLib:GetLevelString(id, level) or ("[%d] "):format(level)
    return prefix .. name
end

function addon.GetDungeonChainSteps(route)
    local steps, activeId, nextId = {}, nil, nil
    for _, id in ipairs(route) do
        local name = QuestName(id)
        if name then
            local level = db.QueryQuestSingle(id, "requiredLevel")
            local races = db.QueryQuestSingle(id, "requiredRaces")
            local classes = db.QueryQuestSingle(id, "requiredClasses")
            local any, all = ReadPrerequisites(id)
            local status, state
            if IsTurnedIn(id) then
                status, state = "Turned in", "completed"
            elseif data.ContainsQuest(id) or (C_QuestLog and C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(id)) then
                activeId = activeId or id
                local quest = data.GetQuest(id)
                local ready = (C_QuestLog and C_QuestLog.ReadyForTurnIn and C_QuestLog.ReadyForTurnIn(id))
                    or (quest and quest.IsComplete and quest:IsComplete() == 1)
                status, state = ready and "Ready to turn in" or "In quest log", ready and "ready" or "active"
            elseif player.HasRequiredRace and not player.HasRequiredRace(races) then
                status, state = "Faction or race restricted", "locked"
            elseif player.HasRequiredClass and not player.HasRequiredClass(classes) then
                status, state = "Class restricted", "locked"
            elseif level and UnitLevel and UnitLevel("player") < level then
                status, state = "Level too low", "locked"
            elseif not HasCompletedPrerequisites(any, all) then
                status, state = "Prerequisites incomplete", "locked"
            else
                status = "Requirements met"
                nextId = nextId or id
            end
            local starter = GetEndpoint(id, "startedBy")
            local override = questOverrides[id]
            local objectiveArea = override and override.objectiveDungeon
            local objectiveDungeon = objectiveArea and (zones.GetLocalizedDungeonName
                and zones:GetLocalizedDungeonName(objectiveArea) or "The Stockade")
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
                objectiveDungeon = objectiveDungeon,
                grouped = route.grouped, any = any, requiredClasses = classes,
                shortStatus = state == "locked" and "Locked" or not state and "Available" or status,
                minLevel = level,
            }
        end
    end
    local grouped = route.grouped and GroupDungeonSteps(route, steps)
    return steps, activeId or nextId or (steps[1] and steps[1].id), grouped
end

function addon.GetDungeonQuestCount(dungeon)
    local _, total = addon.GetDungeonQuestProgress(dungeon)
    return total or (dungeon.id == "drowned" and "Unavailable" or "Unverified")
end

function addon.GetDungeonQuestProgress(dungeon)
    local entries
    if dungeon.id == "drowned" then
        local route = GetDrownedRoute()
        if not route then return end
        local _, _, groups = addon.GetDungeonChainSteps(route)
        entries = {}
        for _, quest in ipairs(groups.quests) do entries[#entries + 1] = quest.id end
    else
        entries = GetCatalogueEntries(dungeon.id)
    end
    if not entries then return end
    local completed = 0
    for _, id in ipairs(entries) do
        if IsTurnedIn(id) then completed = completed + 1 end
    end
    return completed, #entries
end

local function GetQuestLocation(id, field)
    local name, endpoints = GetEndpoint(id, field)
    if not name or not endpoints or not distance.GetNearestFinisherOrStarter then return name end
    local _, area, nearestName = distance.GetNearestFinisherOrStarter(endpoints)
    local zone = area and trackerUtils.GetZoneNameByID and trackerUtils:GetZoneNameByID(area)
    return zone and (nearestName or name) .. ", " .. zone or name
end

function addon.GetDungeonQuestPreview(route, id)
    local steps = addon.GetDungeonChainSteps(route)
    local byId = {}
    for _, step in ipairs(steps) do byId[step.id] = step end
    local quest = byId[id]
    if not quest then return end

    local prerequisites = quest.prerequisites
        or (route.entries and ListCataloguePrerequisites(quest, byId) or ListPrerequisites(quest, steps, byId))
    local location = questLocations[id]
    local override = questOverrides[id]
    local progress
    if #prerequisites > 0 then
        for index, step in ipairs(prerequisites) do
            if step.state ~= "completed" then
                progress = ("Step %d of %d"):format(index, #prerequisites)
                if step.state == "ready" then progress = progress .. " · Ready to turn in" end
                break
            end
        end
        progress = progress or ("All %d required steps complete"):format(#prerequisites)
    end
    return {
        objective = questObjectives[id],
        objectiveNote = override and override.objectiveNote,
        requiredClasses = quest.requiredClasses,
        pickup = (location and location[1]) or (override and override.pickup) or GetQuestLocation(id, "startedBy"),
        pickupDungeon = quest.pickupDungeon,
        turnIn = location and (location[2] or location[1]) or (override and override.turnIn)
            or GetQuestLocation(id, "finishedBy"),
        progress = progress,
    }
end
