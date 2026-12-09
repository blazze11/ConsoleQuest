local _, addon = ...
local zones = QuestieLoader:ImportModule("ZoneDB")
local db = QuestieLoader:ImportModule("QuestieDB")
local byMap, builtRevision

local function AddMap(maps, id)
    if not (issecretvalue and issecretvalue(id)) and type(id) == "number" and id > 0 then maps[id] = true end
end

local function AddSpawns(maps, spawns)
    for area, points in pairs(spawns or {}) do
        if type(points) == "table" and next(points) then AddMap(maps, zones:GetUiMapIdByAreaId(area)) end
    end
end

local function AddObjectives(maps, objectives)
    for _, objective in pairs(objectives or {}) do
        if not objective.Completed then
            for _, spawn in pairs(objective.spawnList or {}) do AddSpawns(maps, spawn.Spawns) end
        end
    end
end

local function AddFinishers(maps, finisher)
    for _, id in pairs(finisher.NPC or {}) do
        local npc = db:GetNPC(id)
        if npc and npc.friendly ~= false then AddSpawns(maps, npc.spawns) end
    end
    for _, id in pairs(finisher.GameObject or {}) do
        local object = db:GetObject(id)
        if object then AddSpawns(maps, object.spawns) end
    end
end

local function BuildCounts(quests)
    local counts = {}
    for id, quest in pairs(quests) do
        local state = quest:IsComplete()
        if state ~= -1 then
            local native = C_QuestLog and C_QuestLog.ReadyForTurnIn and C_QuestLog.ReadyForTurnIn(id)
            local ready = state == 1 or quest.isComplete or (not (issecretvalue and issecretvalue(native)) and native == true)
            local maps = {}
            if ready then
                AddFinishers(maps, quest.Finisher or {})
            else
                AddObjectives(maps, quest.Objectives)
                AddObjectives(maps, quest.SpecialObjectives)
            end
            -- For database-unknown quests use the client's quest map. An active quest
            -- can also fall back to its log zone. A log header alone cannot locate a turn-in.
            if not next(maps) and GetQuestUiMapID then AddMap(maps, GetQuestUiMapID(id)) end
            if not ready and not next(maps) then
                local area = quest.zoneOrSort
                if not (area and area > 0) and quest.zoneName then area = zones:GetAreaIdByName(quest.zoneName) end
                if area and area > 0 then AddMap(maps, zones:GetUiMapIdByAreaId(area)) end
            end
            for mapID in pairs(maps) do
                local count = counts[mapID] or {0, 0}
                local i = ready and 2 or 1
                count[i] = count[i] + 1
                counts[mapID] = count
            end
        end
    end
    local lines = {}
    for mapID, count in pairs(counts) do
        local active, ready = count[1], count[2]
        local parts = {}
        if active > 0 then parts[#parts + 1] = active .. (active == 1 and " active quest" or " active quests") end
        if ready > 0 then parts[#parts + 1] = ready .. " ready to turn in" end
        lines[mapID] = table.concat(parts, " · ")
    end
    return lines
end

function addon.GetZoneQuestText(mapID)
    if (issecretvalue and issecretvalue(mapID)) or type(mapID) ~= "number" or not addon.IsQuestieReady() then return end
    local quests, revision = addon.GetTrackerQuestSnapshot()
    if not byMap or builtRevision ~= revision then
        byMap, builtRevision = BuildCounts(quests), revision
    end
    return byMap[mapID]
end
