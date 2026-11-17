local _, addon = ...
local db = QuestieLoader:ImportModule("QuestieDB")
local player = QuestieLoader:ImportModule("QuestiePlayer")
local data = QuestieLoader:ImportModule("TrackerData")
local distance = QuestieLoader:ImportModule("DistanceUtils")
local zones = QuestieLoader:ImportModule("ZoneDB")
local questLib = QuestieLoader:ImportModule("QuestieLib")

-- The guide index supplies membership and display order. Questie supplies the actual links and requirements.
-- https://www.wowhead.com/forever/guide/the-drowned-city-dungeon-overview-location-rewards
local drownedCity = {
    Alliance = {203, 204, 207, 205, 95786, 95787, 95788, 97130, 95789, 95791, 95799, 95798},
    Horde = {629, 95748, 95770, 95773, 95775, 95776, 96774, 95789, 95791, 96078},
}
local dungeonQuests = {
    [95775] = true, [95776] = true, [95787] = true, [95788] = true,
    [95789] = true, [95791] = true, [96774] = true, [97130] = true,
}
local followUps = {[95798] = true, [95799] = true, [96078] = true}

local function QuestName(id)
    return db.QueryQuestSingle(id, "name")
end

local function IsTurnedIn(id)
    local completed = Questie.db and Questie.db.char and Questie.db.char.complete
    return (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(id))
        or (completed and completed[id])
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
    if not addon.GetDungeonChain(id) or IsTurnedIn(id) or data.ContainsQuest(id) then return end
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

function addon.GetDungeonChainSteps(route)
    local steps, activeId, nextId = {}, nil, nil
    for _, id in ipairs(route) do
        local name = QuestName(id)
        if name then
            local level = db.QueryQuestSingle(id, "requiredLevel")
            local races = db.QueryQuestSingle(id, "requiredRaces")
            local classes = db.QueryQuestSingle(id, "requiredClasses")
            local any = db.QueryQuestSingle(id, "preQuestSingle")
            local all = not any and db.QueryQuestSingle(id, "preQuestGroup")
            local phase = dungeonQuests[id] and "Dungeon quest" or followUps[id] and "Follow-up" or "Lead-in"
            local status
            if IsTurnedIn(id) then
                status = "Turned in"
            elseif data.ContainsQuest(id) then
                activeId = activeId or id
                local quest = data.GetQuest(id)
                status = quest and quest.IsComplete and quest:IsComplete() == 1 and "Ready to turn in" or "In quest log"
            elseif player.HasRequiredRace and not player.HasRequiredRace(races) then
                status = "Faction or race restricted"
            elseif player.HasRequiredClass and not player.HasRequiredClass(classes) then
                status = "Class restricted"
            elseif level and UnitLevel and UnitLevel("player") < level then
                status = "Level too low"
            elseif (any and db.IsPreQuestSingleFulfilled and not db:IsPreQuestSingleFulfilled(any))
                or (all and db.IsPreQuestGroupFulfilled and not db:IsPreQuestGroupFulfilled(all)) then
                status = "Prerequisites incomplete"
            else
                status = "Requirements met"
                nextId = nextId or id
            end
            local starter = GetStarter(id)
            local meta = {phase, status}
            if level and level > 0 then meta[#meta + 1] = "Min. level " .. level end
            local detail = table.concat(meta, "  ·  ")
            if starter then detail = detail .. "\nStarts with " .. starter end
            if any and #any > 0 then
                detail = detail .. "\n" .. (#any > 1 and "Complete any: " or "Complete: ") .. RequirementNames(any)
            elseif all and #all > 0 then
                detail = detail .. "\nComplete all: " .. RequirementNames(all)
            end
            local title = questLib.GetColoredQuestName and questLib:GetColoredQuestName(id, true, false) or name
            steps[#steps + 1] = {id = id, text = title, detail = detail}
        end
    end
    return steps, activeId or nextId or (steps[1] and steps[1].id)
end
