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

local function AddObjectiveList(maps, list)
    if not IsTable(list) then return end
    local mapped = true
    for _, spawn in pairs(list) do
        if IsTable(spawn) and IsTable(spawn.Spawns) and next(spawn.Spawns) then
            if not AddSpawns(maps, spawn.Spawns) then mapped = false end
        end
    end
    return mapped
end

local function AddObjectives(maps, objectives, locations, special)
    if not IsTable(objectives) then return end
    for index, objective in pairs(objectives) do
        if IsTable(objective) and not (issecretvalue and issecretvalue(objective.Completed)) and not objective.Completed then
            local list = locations and locations[index]
            if special and list and IsTable(objective.spawnList) and next(objective.spawnList) then
                -- A coordinate can be usable for distance but lack a zone map.
                -- Fall back as a group to keep all sources consistent.
                local candidates = {}
                if AddObjectiveList(candidates, list) then
                    for map in pairs(candidates) do maps[map] = true end
                else
                    AddObjectiveList(maps, objective.spawnList)
                end
            else
                AddObjectiveList(maps, list or objective.spawnList)
            end
        end
    end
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
        local friendly = data.IsFriendlyNPC(id)
        if friendly == nil or (friendly and not AddFinisherSpawns(maps, data.Npc, id)) then complete = false end
    end
    for _, id in pairs(finisher.GameObject or {}) do
        if not AddFinisherSpawns(maps, data.Object, id) then complete = false end
    end
    return complete
end

local function AddQuestZone(maps, id, quest, label)
    local area, complete = quest.zoneOrSort, true
    if issecretvalue and issecretvalue(area) then area, complete = nil, false end
    if type(area) ~= "number" then
        local ok, stored = pcall(data.Quest, id, "zoneOrSort")
        if not ok or (issecretvalue and issecretvalue(stored)) then complete = false
        elseif type(stored) == "number" then area = stored end
    end
    if type(area) == "number" and area > 0 then
        if AddMap(maps, data.GetUiMapIdByAreaId(area)) then return complete end
    end
    local name = label.zoneName
    if issecretvalue and issecretvalue(name) then return false end
    if type(name) == "string" and name ~= "" then
        local zone, partial = data.GetAreaIdByName(name)
        if partial then complete = false end
        if zone and zone > 0 then AddMap(maps, data.GetUiMapIdByAreaId(zone)) end
    end
    return complete
end

local function BuildCounts(quests, labels, dataReady)
    local counts, complete = {}, true
    for id, label in pairs(labels or quests) do
        -- Use the guarded label for a proxy's location fields only. Always
        -- resolve state from the source, never the journal's last render.
        local source = label
        if labels then source = label.source end
        local quest = source and getmetatable(source) == nil and source or label
        local state, verified = addon.GetAcceptedQuestState(id, source)
        if not verified then complete = false end
        if state ~= -1 then
            local ready = state == 1
            local maps = {}
            if ready then
                if dataReady then
                    local finishers, retry = data.GetQuestFinishers(id, quest)
                    if (finishers and not AddFinishers(maps, finishers)) or retry then complete = false end
                end
            else
                local rows, locations, retry, _, match = data.GetActiveObjectiveLocations(id, quest)
                local extra, special, retrySpecial = data.GetActiveSpecialLocations(id, quest, match)
                if retry or retrySpecial then complete = false end
                AddObjectives(maps, rows, locations)
                AddObjectives(maps, extra, special, true)
            end
            -- For database-unknown quests use the client's quest map. An active quest
            -- can also fall back to its log zone. A log header alone cannot locate a turn-in.
            if not next(maps) and GetQuestUiMapID then
                local ok, map = pcall(GetQuestUiMapID, id)
                if not ok or (issecretvalue and issecretvalue(map)) then complete = false
                else AddMap(maps, map) end
            end
            if not ready and not next(maps) and not AddQuestZone(maps, id, quest, label) then complete = false end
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
    local _, revision = addon.GetTrackerQuestSnapshot()
    local ready = data and (not data.IsReady or data.IsReady())
    local zonesReady = data.IsZoneDataReady()
    if not byMap or builtRevision ~= revision or builtReady ~= ready or builtZones ~= zonesReady
        or (retryAt and (not GetTime or GetTime() >= retryAt)) then
        local quests, current, labels, _, membership = addon.GetTrackerQuestSnapshot(true)
        local lines, complete = BuildCounts(quests, labels, ready)
        byMap, builtRevision, builtReady, builtZones = lines, current, ready, zonesReady
        -- Pan can request the same summary every frame. Retry partial reads
        -- only while the map is in use, without a recurring timer.
        retryAt = (not complete or membership == false) and (GetTime and GetTime() + 1 or 0) or nil
    end
    return byMap[mapID]
end
