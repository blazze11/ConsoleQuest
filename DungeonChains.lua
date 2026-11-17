local _, addon = ...
local db = QuestieLoader:ImportModule("QuestieDB")
local player = QuestieLoader:ImportModule("QuestiePlayer")
local data = QuestieLoader:ImportModule("TrackerData")
local distance = QuestieLoader:ImportModule("DistanceUtils")
local zones = QuestieLoader:ImportModule("ZoneDB")
local questLib = QuestieLoader:ImportModule("QuestieLib")
local corrections = QuestieLoader:ImportModule("QuestieCorrections")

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

-- Forever's recommended ranges and encounter counts, with the wings combined where the browser groups them.
-- https://forevermastery.com/en/dungeons
-- Minimum level, maximum level, entrance zone, encounters, entrance faction.
local dungeonFacts = {
    [2437] = {13, 18, "Orgrimmar", 4, "Horde"},
    [16919] = {13, 18, "Ironforge", 4, "Alliance"},
    [16611] = {15, 20, "Tirisfal Glades", 7, "Horde"},
    [718] = {15, 24, "The Barrens", 8, "Horde"},
    [1581] = {17, 26, "Westfall", 8, "Alliance"},
    [209] = {20, 30, "Silverpine Forest", 8, "Horde"},
    [16732] = {24, 29, "Wetlands", 4},
    [719] = {24, 32, "Ashenvale", 7},
    [717] = {24, 32, "Stormwind City", 5, "Alliance"},
    [16544] = {28, 33, "Alterac Mountains", 9},
    [721] = {29, 38, "Dun Morogh", 5, "Alliance"},
    [491] = {29, 38, "The Barrens", 6, "Horde"},
    [796] = {30, 46, "Tirisfal Glades", 7, "Horde"},
    drowned = {35, 40, "Stranglethorn Vale", 6},
    [722] = {37, 46, "The Barrens", 6, "Horde"},
    [17780] = {40, 45, "Riverglades", 5},
    [1337] = {41, 51, "Badlands", 8},
    [1176] = {44, 54, "Tanaris", 8},
    [2100] = {46, 55, "Desolace", 8},
    alcaz = {48, 53, "Dustwallow Marsh", 5},
    [1477] = {50, 60, "Swamp of Sorrows", 8},
    [1584] = {52, 60, "Blackrock Mountain", 21},
    [2557] = {54, 60, "Feralas", 19},
    [1583] = {55, 60, "Blackrock Mountain", 14},
    [1216] = {55, 60, "Azshara", 7},
    [2057] = {58, 60, "Western Plaguelands", 14},
    [2017] = {58, 60, "Eastern Plaguelands", 19},
    [16985] = {58, 60, "Un'Goro Crater", 11},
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

local function QuestName(id)
    return db.QueryQuestSingle(id, "name")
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

function addon.GetDungeonChain(id)
    if not db.QueryQuestSingle then return end
    local route = UnitFactionGroup and drownedCity[UnitFactionGroup("player")]
    if not route then return end
    if id == nil then return route end
    for _, step in ipairs(route) do
        if step == id then return route end
    end
end

local dungeonRoutes
function addon.GetDungeonRoute(dungeon)
    if dungeon.id == "drowned" then return addon.GetDungeonChain() or {name = dungeon.name} end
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

local function GetStarter(id)
    local starts = db.QueryQuestSingle(id, "startedBy")
    if not starts then return end
    local npcs, objects, items = starts[1], starts[2], starts[3]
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
    local _, starters = GetStarter(id)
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

local function GroupDungeonSteps(steps)
    local quests, byId = {}, {}
    for _, step in ipairs(steps) do byId[step.id] = step end
    for _, quest in ipairs(steps) do
        if dungeonQuests[quest.id] then
            local entry = byId[finalHandIns[quest.id]] or quest
            entry.prerequisites = ListPrerequisites(entry, steps, byId)
            entry.expandable = #entry.prerequisites > 0
            entry.summary = entry.minLevel and entry.minLevel > 0
                and "Available from level " .. entry.minLevel or entry.shortStatus
            quests[#quests + 1] = entry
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
            local any = db.QueryQuestSingle(id, "preQuestSingle")
            if any and not next(any) then any = nil end
            local all = not any and db.QueryQuestSingle(id, "preQuestGroup")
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
            local starter = GetStarter(id)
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
                id = id, text = QuestTitle(id, name, route.grouped), detail = detail, state = state, requires = any or all,
                grouped = route.grouped,
                shortStatus = state == "locked" and "Locked" or not state and "Available" or status,
                minLevel = level,
            }
        end
    end
    local grouped = route.grouped and GroupDungeonSteps(steps)
    return steps, activeId or nextId or (steps[1] and steps[1].id), grouped
end

function addon.GetDungeonQuestCount(dungeon)
    if dungeon.id ~= "drowned" then return "Unverified" end
    local route = addon.GetDungeonChain()
    if not route then return "Unavailable" end
    local _, _, grouped = addon.GetDungeonChainSteps(route)
    return #grouped.quests
end

function addon.GetDungeonQuestPreview(route, id)
    local steps = addon.GetDungeonChainSteps(route)
    local byId = {}
    for _, step in ipairs(steps) do byId[step.id] = step end
    local quest = byId[id]
    if not quest then return end

    local prerequisites = quest.prerequisites or ListPrerequisites(quest, steps, byId)
    local location = questLocations[id]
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
        pickup = location and location[1],
        turnIn = location and (location[2] or location[1]),
        progress = progress,
    }
end
