local _, addon = ...
local data = addon.QuestData
local byMap, builtRevision, builtReady, builtZones, retryAt

local function AddMap(maps, id)
    if not (issecretvalue and issecretvalue(id)) and type(id) == "number" and id > 0 then
        maps[id] = true
        return true
    end
end

local function IsTable(value)
    return not (issecretvalue and issecretvalue(value)) and type(value) == "table"
        and not (issecrettable and issecrettable(value))
end

local function AddSpawns(maps, spawns)
    if not IsTable(spawns) then return end
    local found, partial
    for area, points in pairs(spawns) do
        if (issecretvalue and issecretvalue(area)) or not IsTable(points) then
            partial = true
        elseif next(points) and AddMap(maps, data.GetUiMapIdByAreaId(area)) then
            found = true
        end
    end
    return found, partial
end

local function ReadTable(reader, id, key)
    if not reader then return end
    local ok, value = pcall(reader, id, key)
    if ok and IsTable(value) then return value end
end

-- Only use entries exposed by the live tracker. Questie can promote an
-- extra to a normal log row or suppress it until all objectives are mapped.
local function AddExtraSpawns(maps, objective, extra)
    if not IsTable(extra) or not objective.isSpecial or extra[4] ~= objective.RealObjectiveIndex then return end
    local refs = extra[5]
    if not refs then
        return not objective.Type and AddSpawns(maps, extra[1])
    end
    -- References override direct coordinates. NPC and item sources depend
    -- on Questie's blacklists and vendor rules. Keep mixed lists intact.
    if objective.Type ~= "object" or not IsTable(refs) or not IsTable(refs[1])
        or refs[1][2] ~= objective.Id then return end
    local candidates = {}
    for _, ref in pairs(refs) do
        if not IsTable(ref) or ref[1] ~= "object" or type(ref[2]) ~= "number" then return end
        if not AddSpawns(candidates, ReadTable(data.Object, ref[2], "spawns")) then return end
    end
    for id in pairs(candidates) do maps[id] = true end
    return true
end

local function AddObjectives(maps, objectives, questId)
    if not objectives then return end
    local extras = questId and next(objectives) and data and ReadTable(data.Quest, questId, "extraObjectives")
    for index, objective in pairs(objectives) do
        if not objective.Completed and not (extras and AddExtraSpawns(maps, objective, extras[index])) then
            for _, spawn in pairs(objective.spawnList or {}) do AddSpawns(maps, spawn.Spawns) end
        end
    end
end

-- A successful nil faction is allowed on both sides. A failed or restricted
-- read is different: skip this NPC until eligibility can be confirmed.
local function FriendlyFinisher(id)
    local ok, flag = pcall(data.Npc, id, "friendlyToFaction")
    if not ok or (issecretvalue and issecretvalue(flag)) then return end
    if flag == nil or flag == "AH" then return true end
    if type(flag) ~= "string" then return end
    if flag ~= "A" and flag ~= "H" then return false end
    local known, side = pcall(UnitFactionGroup, "player")
    if not known or (issecretvalue and issecretvalue(side)) or (side ~= "Horde" and side ~= "Alliance") then return end
    return (flag == "A") == (side == "Alliance")
end

local function AddFinisherSpawns(maps, reader, id)
    local ok, spawns = pcall(reader, id, "spawns")
    if not ok or (issecretvalue and issecretvalue(spawns)) then return false end
    if spawns == nil then return true end
    if not IsTable(spawns) then return false end
    local _, partial = AddSpawns(maps, spawns)
    return not partial
end

local function AddFinishers(maps, finisher)
    local complete = true
    for _, id in pairs(finisher.NPC or {}) do
        local friendly = FriendlyFinisher(id)
        if friendly == nil or (friendly and not AddFinisherSpawns(maps, data.Npc, id)) then complete = false end
    end
    for _, id in pairs(finisher.GameObject or {}) do
        if not AddFinisherSpawns(maps, data.Object, id) then complete = false end
    end
    return complete
end

local function BuildCounts(quests, dataReady)
    local counts, complete = {}, true
    for id, quest in pairs(quests) do
        local state = quest:IsComplete()
        if state ~= -1 then
            local native = C_QuestLog and C_QuestLog.ReadyForTurnIn and C_QuestLog.ReadyForTurnIn(id)
            local ready = state == 1 or quest.isComplete or (not (issecretvalue and issecretvalue(native)) and native == true)
            local maps = {}
            if ready then
                if dataReady and not AddFinishers(maps, quest.Finisher or {}) then complete = false end
            else
                AddObjectives(maps, quest.Objectives)
                AddObjectives(maps, quest.SpecialObjectives, id)
            end
            -- For database-unknown quests use the client's quest map. An active quest
            -- can also fall back to its log zone. A log header alone cannot locate a turn-in.
            if not next(maps) and GetQuestUiMapID then AddMap(maps, GetQuestUiMapID(id)) end
            if not ready and not next(maps) then
                local area = quest.zoneOrSort
                if not (area and area > 0) and quest.zoneName then
                    local partial
                    area, partial = data.GetAreaIdByName(quest.zoneName)
                    if partial then complete = false end
                end
                if area and area > 0 then AddMap(maps, data.GetUiMapIdByAreaId(area)) end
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
    return lines, complete
end

function addon.GetZoneQuestText(mapID)
    if (issecretvalue and issecretvalue(mapID)) or type(mapID) ~= "number" or not addon.IsQuestieReady() then return end
    local quests, revision = addon.GetTrackerQuestSnapshot()
    local ready = data and (not data.IsReady or data.IsReady())
    local zonesReady = data.IsZoneDataReady()
    if not byMap or builtRevision ~= revision or builtReady ~= ready or builtZones ~= zonesReady
        or (retryAt and (not GetTime or GetTime() >= retryAt)) then
        local lines, complete = BuildCounts(quests, ready)
        byMap, builtRevision, builtReady, builtZones = lines, revision, ready, zonesReady
        -- Pan can request the same summary every frame. Retry partial reads
        -- only while the map is in use, without a recurring timer.
        retryAt = not complete and (GetTime and GetTime() + 1 or 0) or nil
    end
    return byMap[mapID]
end
