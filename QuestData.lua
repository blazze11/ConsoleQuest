local addonName, addon = ...

-- Questie applies its locale and policy corrections during login. Bind the
-- contract now, but defer all reads of the composed data until it is ready.
local function AcquireDatabase()
    if type(GetLibQuestieDB) ~= "function" then return end
    local ok, db, reason = pcall(GetLibQuestieDB, 6, addonName)
    if not ok then return end
    if type(db) ~= "table" then return nil, reason end
    for _, key in ipairs({"Quest", "Npc", "Object", "Item"}) do
        if type(db[key]) ~= "table" or type(db[key].Get) ~= "function" then return end
    end
    if type(db.Quest.GetAllIds) == "function" then return db end
end

local db, reason = AcquireDatabase()
if not db then
    print("Console Quest: " .. (reason or "Quest data unavailable. Update QuestieDB for contract 6."))
end

local data = {}
addon.QuestData = data

function data.IsReady()
    return db ~= nil and Questie.API and Questie.API.isReady == true
end

local function Reader(entity)
    return function(id, field)
        if data.IsReady() then return db[entity].Get(id, field) end
    end
end

data.Quest = Reader("Quest")
data.Npc = Reader("Npc")
data.Item = Reader("Item")
data.Object = Reader("Object")

-- Forever's race IDs are not bit positions. Use the active provider's encoding.
function data.GetRaceMask(id)
    if data.IsReady() and db.Enum and db.Enum.raceMaskById then return db.Enum.raceMaskById[id] end
end

function data.GetQuestIDs()
    if data.IsReady() then return db.Quest.GetAllIds(true) end
end

function data.GetQuestIDsByName(name)
    if data.IsReady() and db.Quest.IdsByName then return db.Quest.IdsByName(name) end
end

-- The support table includes Forever's XP corrections. Keep the shared
-- records private and let the display layer adjust them for the player.
function data.GetQuestXP(id)
    if not (data.IsReady() and db.Support and db.Support.Get) then return end
    local support = db.Support.Get("QuestXP")
    local rows = type(support) == "table" and support.db
    local row = type(rows) == "table" and rows[id]
    if type(row) == "table" then return row[1], row[2] end
end

-- Contract 6 publishes the area maps as strings. Accept only the numeric
-- entries and line comments used by Forever, never execute provider text.
local function ReadAreaMap(source, maps)
    if type(source) ~= "string" or (issecretvalue and issecretvalue(source)) then return end
    local entries = source:gsub("%-%-[^\n]*", ""):match("^%s*return%s*{%s*(.*)}%s*$")
    if not entries or entries == "" then return end
    local pos = 1
    while pos <= #entries do
        local _, last, area, map, comma = entries:find("^%[(%d+)%]%s*=%s*(%d+)%s*(,?)%s*", pos)
        if not last or (last < #entries and comma ~= ",") then return end
        area, map = tonumber(area), tonumber(map)
        if area >= math.huge or map >= math.huge then return end
        maps[area] = map
        pos = last + 1
    end
    return true
end

local function ReadableTable(value)
    return type(value) == "table" and not (issecretvalue and issecretvalue(value))
        and not (issecrettable and issecrettable(value))
end

local function HasText(value)
    return not (issecretvalue and issecretvalue(value)) and type(value) == "string" and value ~= ""
end

-- Questie forwards its selected UI language to the contract 6 provider
-- during startup. Read the active locale without changing the shared DB.
function addon.GetQuestLabelLocale()
    local localization = data.IsReady() and db.l10n
    local locale = ReadableTable(localization) and localization.currentLocale
    if HasText(locale) then return locale end
    return GetLocale and GetLocale() or "enUS"
end

function addon.TranslateQuestLabel(key)
    local labels = addon.foreverQuestLabels
    local entry = labels and labels[key]
    if not entry then return key end
    local locale = addon.GetQuestLabelLocale()
    -- External language packs supply UI labels separately from entity names.
    local pack = QUESTIE_LOCALES_OVERRIDE
    if ReadableTable(pack) and HasText(pack.locale) and pack.locale == locale and ReadableTable(pack.translations) then
        local text = pack.translations[key]
        if not HasText(text) then return key end
        local ok, formatted = pcall(string.format, text)
        if ok and HasText(formatted) then return formatted end
        return key
    end
    return entry[locale] or key
end

function addon.TranslateZoneName(area, name)
    local fallback = addon.foreverAreaNames
    return addon.TranslateQuestLabel(name or (fallback and fallback[area]) or "Unknown Zone")
end

function data.GetProfessionKeys()
    if not data.IsReady() or not ReadableTable(db.Enum) then return end
    local professions, specs = db.Enum.professionKeys, db.Enum.specializationKeys
    if ReadableTable(professions) and ReadableTable(specs) then return professions, specs end
end

-- The public groups may be absent, but the rows inside each group are
-- ordered. Skipping an unreadable or missing row would shift later names.
local function ObjectiveList(rows)
    if not ReadableTable(rows) then return false end
    local count, size = 0, #rows
    for index, row in pairs(rows) do
        if type(index) ~= "number" or index < 1 or index > size or index % 1 ~= 0 or not ReadableTable(row) then
            return false
        end
        count = count + 1
    end
    return count == size
end

local objectiveTypes = {"monster", "object", "item", "reputation", "killcredit", "spell"}
local firstKeys = {object = "objectObjectiveFirst", item = "itemObjectiveFirst",
    killcredit = "killCreditObjectiveFirst", spell = "spellObjectiveFirst", event = "eventObjectiveFirst"}

local function ReadObjectiveTargets(id, directOnly)
    local groups = data.Quest(id, "objectives")
    -- In location lookups, false means there are no direct NPCs or objects.
    -- Reserve nil for incomplete reads so the zone summary can retry.
    if issecretvalue and issecretvalue(groups) then return end
    if directOnly and groups == nil then return false end
    if not ReadableTable(groups) then return end
    if directOnly then
        if issecretvalue and (issecretvalue(groups[1]) or issecretvalue(groups[2])) then return end
        if groups[1] == nil and groups[2] == nil then return false end
    end
    local targets = {}
    local function Add(kind, target, text, key)
        if issecretvalue and (issecretvalue(target) or issecretvalue(text)) then return end
        if kind ~= "killcredit" and kind ~= "event"
            and (type(target) ~= "number" or target <= 0 or target % 1 ~= 0) then return end
        if text ~= nil and type(text) ~= "string" then return end
        local position = #targets + 1
        if key and position > 1 then
            if not ReadableTable(db.ObjectiveFirst) then return end
            local hints = db.ObjectiveFirst[key]
            if not ReadableTable(hints) then return end
            local first = hints[id]
            if (issecretvalue and issecretvalue(first)) or (first ~= nil and type(first) ~= "boolean") then return end
            -- Each corrected row is inserted at the front, even within a group.
            if first then position = 1 end
        end
        table.insert(targets, position, {Type = kind, Id = target, Text = text})
        return true
    end

    for index, kind in ipairs(objectiveTypes) do
        local rows = groups[index]
        if rows ~= nil then
            if kind == "reputation" then
                if not ReadableTable(rows) or not Add(kind, rows[1]) then return end
            else
                if not ObjectiveList(rows) then return end
                for _, row in ipairs(rows) do
                    if kind == "killcredit" then
                        -- A credit group has multiple NPCs and no single target ID.
                        if not Add(kind, nil, row[3], firstKeys[kind]) then return end
                    elseif not Add(kind, row[1], row[2], firstKeys[kind]) then return end
                end
            end
        end
    end
    local event = data.Quest(id, "triggerEnd")
    if event ~= nil and (not ReadableTable(event) or not Add("event", nil, event[1], firstKeys.event)) then return end
    -- Promoted extras can combine several targets under a single object ID.
    if directOnly then return targets end

    -- Extras normally annotate existing rows. Only the next consecutive
    -- index describes a missing row, and it always goes at the end.
    local extras = data.Quest(id, "extraObjectives")
    if extras == nil then return targets end
    if not ObjectiveList(extras) then return end
    for _, row in ipairs(extras) do
        if (issecretvalue and issecretvalue(row[4])) or type(row[4]) ~= "number" then return end
        if row[4] == #targets + 1 then
            local refs = row[5]
            if refs == nil then
                if not Add("event", nil, row[3]) then return end
            else
                if not ObjectiveList(refs) or not refs[1] then return end
                local kind = refs[1][1]
                if (issecretvalue and issecretvalue(kind))
                    or (kind ~= "object" and kind ~= "item" and kind ~= "monster") then return end
                if not Add(kind, refs[1][2], row[3]) then return end
            end
        end
    end
    return targets
end

function data.GetObjectiveTargets(id)
    if not data.IsReady() then return end
    local ok, targets = pcall(ReadObjectiveTargets, id)
    if ok then return targets end
end

local maps, dungeons, aliases, retryZonesAt
local function ReadZones()
    -- "private" is the documented field inside the public support record.
    -- Keep dungeon records read-only and apply map overrides to our own copy.
    local support = db.Support.Get("ZoneDB")
    local zones = ReadableTable(support) and support.private
    if not ReadableTable(zones) or not ReadableTable(zones.dungeons) or not next(zones.dungeons) then return end
    for _, area in ipairs(addon.requiredDungeonAreas or {}) do
        if not zones.dungeons[area] then return end
    end
    local byArea, byAlias = {}, {}
    for area, row in pairs(zones.dungeons) do
        if type(area) ~= "number" or not ReadableTable(row) or type(row[1]) ~= "string"
            or (issecretvalue and issecretvalue(row[1])) or row[1] == ""
            or (row[2] ~= nil and not ReadableTable(row[2])) then return end
        for _, alias in ipairs(row[2] or {}) do
            if type(alias) ~= "number" or (issecretvalue and issecretvalue(alias)) then return end
            byAlias[alias] = area
        end
    end
    if not ReadAreaMap(zones.areaIdToUiMapId, byArea)
        or not ReadAreaMap(zones.areaIdToUiMapIdOverride, byArea) then return end
    maps, dungeons, aliases = byArea, zones.dungeons, byAlias
end

function data.IsZoneDataReady()
    if maps then return true end
    if not data.IsReady() or not ReadableTable(db.Support) or type(db.Support.Get) ~= "function" then return false end
    if retryZonesAt and GetTime() < retryZonesAt then return false end
    pcall(ReadZones)
    if not maps and GetTime then retryZonesAt = GetTime() + 1 end
    return maps ~= nil
end

function data.GetDungeons()
    if data.IsZoneDataReady() then return dungeons end
end

function data.GetUiMapIdByAreaId(area)
    if data.IsZoneDataReady() then return maps[area] end
end

local function QuestMapId(api, id)
    if not api then return end
    local ok, map = pcall(api, id)
    if ok and not (issecretvalue and issecretvalue(map)) and type(map) == "number"
        and map > 0 and map % 1 == 0 then return map end
end

-- A waypoint can point to the next zone on the route. Prefer the actual
-- quest map whenever the client has it, even while the database loads.
function data.GetQuestUiMapID(id)
    if (issecretvalue and issecretvalue(id)) or type(id) ~= "number" or id <= 0 or id % 1 ~= 0 then return end
    return QuestMapId(GetQuestUiMapID, id) or QuestMapId(C_QuestLog and C_QuestLog.GetNextWaypoint, id)
end

local function AreaName(area)
    if not (C_Map and C_Map.GetAreaInfo) then return nil, true end
    local ok, name = pcall(C_Map.GetAreaInfo, area)
    if not ok or (issecretvalue and issecretvalue(name)) then return nil, true end
    if type(name) == "string" and name ~= "" then return name end
end

local byName, retryNamesAt

-- A loading screen can leave some area names temporarily blank. Discard
-- that index on world entry and only rebuild if a log header needs it.
function data.ResetAreaNames()
    byName, retryNamesAt = nil, nil
end

function data.GetAreaIdByName(name)
    if not data.IsZoneDataReady() then return end
    if not byName then
        if not (C_Map and C_Map.GetAreaInfo) or (retryNamesAt and GetTime() < retryNamesAt) then return nil, true end
        local names = {}
        for area in pairs(maps) do
            local label, unreadable = AreaName(area)
            if unreadable then
                if GetTime then retryNamesAt = GetTime() + 1 end
                return nil, true
            end
            -- Subzones can share the zone name. The lower ID wins.
            if label and (not names[label] or area < names[label]) then names[label] = area end
        end
        if not next(names) then
            if GetTime then retryNamesAt = GetTime() + 1 end
            return nil, true
        end
        byName = names
    end
    return byName[name]
end

function data.GetLocalizedDungeonName(area)
    if not data.IsZoneDataReady() then return end
    local id = dungeons[area] and area or aliases[area]
    if not id then return end
    local name = dungeons[id][1]
    return AreaName(id) or (addon.TranslateZoneName and addon.TranslateZoneName(id, name)) or name
end

function data.GetZoneName(area)
    if type(area) ~= "number" or area <= 0 then return end
    return AreaName(area) or data.GetLocalizedDungeonName(area)
        or (addon.TranslateZoneName and addon.TranslateZoneName(area))
end

-- A successful nil faction is allowed on both sides. A failed or restricted
-- read is different: skip this NPC until eligibility can be confirmed.
function data.IsFriendlyNPC(id)
    local ok, flag = pcall(data.Npc, id, "friendlyToFaction")
    if not ok or (issecretvalue and issecretvalue(flag)) then return end
    if flag == nil or flag == "AH" then return true end
    if type(flag) ~= "string" then return end
    if flag ~= "A" and flag ~= "H" then return false end
    local known, side = pcall(UnitFactionGroup, "player")
    if not known or (issecretvalue and issecretvalue(side)) or (side ~= "Horde" and side ~= "Alliance") then return end
    return (flag == "A") == (side == "Alliance")
end

local function Coordinate(value)
    return not (issecretvalue and issecretvalue(value)) and type(value) == "number"
        and value > -math.huge and value < math.huge
end

-- Map positions are percentages east and south. UnitPosition and the world
-- vector give yards north and west. Measure each map once, never per spawn.
local mapBounds = {}
local function MeasureMap(map)
    local instance, center = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(0.5, 0.5))
    if not Coordinate(instance) or not ReadableTable(center) then return end
    local north, west = center:GetXY()
    if not Coordinate(north) or not Coordinate(west) then return end
    local width, height
    if C_Map.GetMapWorldSize then
        width, height = C_Map.GetMapWorldSize(map)
    else
        local _, corner = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(0, 0))
        if not ReadableTable(corner) then return end
        local top, left = corner:GetXY()
        if not Coordinate(top) or not Coordinate(left) then return end
        width, height = (left - west) * 2, (top - north) * 2
    end
    if not Coordinate(width) or not Coordinate(height) or width == 0 or height == 0 then return end
    return {instance = instance, width = width, height = height, top = north + height / 2, left = west + width / 2}
end

local function Bounds(search, map)
    if not map or map <= 0 then return end
    if mapBounds[map] then return mapBounds[map] end
    if search.missing and search.missing[map] then return end
    local ok, bounds = pcall(MeasureMap, map)
    if ok and bounds then
        mapBounds[map] = bounds
        return bounds
    end
    -- Loading screens can temporarily leave maps unreadable. Retry next search.
    search.missing = search.missing or {}
    search.missing[map] = true
end

function data.GetPlayerWorldPosition()
    local ok, north, west, _, instance = pcall(UnitPosition, "player")
    local position = {north = 0, west = 0}
    if not ok then return position end
    if Coordinate(instance) then position.instance = instance end
    if Coordinate(north) and Coordinate(west) then position.north, position.west = north, west end
    -- Player and zone instance IDs can differ on a phased map.
    if position.instance and position.instance >= 0 then
        local map = QuestMapId(C_Map and C_Map.GetBestMapForUnit, "player")
        local bounds = Bounds(position, map)
        if bounds then position.instance = bounds.instance end
    end
    return position
end

local function NewSearch(origin)
    if not origin then origin = data.GetPlayerWorldPosition() end
    return {north = origin.north, west = origin.west, instance = origin.instance, distance = 999999999,
        missing = origin.missing}
end

local function Consider(search, area, bounds, point, x, y)
    local north, west, instance = 0, 0
    if bounds then
        north = bounds.top - bounds.height * (y / 100)
        west = bounds.left - bounds.width * (x / 100)
        instance = bounds.instance
    end
    -- Preserve the previous zero-origin fallback and cross-instance ordering.
    local dx, dy = search.west - west, search.north - north
    local distance = math.sqrt(dx * dx + dy * dy)
    if instance ~= search.instance then distance = 500000 + distance * 100 end
    if distance < search.distance then
        search.distance, search.area, search.point = distance, area, point or {x, y}
    end
end

local function ScanSpawns(search, spawns)
    if not ReadableTable(spawns) then return end
    for area, points in pairs(spawns) do
        if Coordinate(area) and ReadableTable(points) then
            local bounds = Bounds(search, maps[area])
            local checkedEntrance
            for _, point in pairs(points) do
                if ReadableTable(point) and Coordinate(point[1]) and Coordinate(point[2]) then
                    if point[1] == -1 or point[2] == -1 then
                        -- A dungeon marker has no coordinates of its own.
                        local dungeon = dungeons[area] or dungeons[aliases[area]]
                        if not checkedEntrance and dungeon and ReadableTable(dungeon[4]) then
                            checkedEntrance = true
                            for _, entrance in pairs(dungeon[4]) do
                                if ReadableTable(entrance) and Coordinate(entrance[1])
                                    and Coordinate(entrance[2]) and Coordinate(entrance[3]) then
                                    Consider(search, entrance[1], Bounds(search, maps[entrance[1]]),
                                        nil, entrance[2], entrance[3])
                                end
                            end
                        end
                    else
                        Consider(search, area, bounds, point, point[1], point[2])
                    end
                end
            end
        end
    end
end

local function ScanEndpoints(search, ids, read, friendlyOnly)
    if not ReadableTable(ids) then return end
    for _, id in pairs(ids) do
        if Coordinate(id) and id > 0 and (not friendlyOnly or data.IsFriendlyNPC(id)) then
            local ok, spawns = pcall(read, id, "spawns")
            if ok then
                local previous = search.distance
                ScanSpawns(search, spawns)
                if search.distance < previous then search.reader, search.id = read, id end
            end
        end
    end
end

function data.GetNearestEndpoint(endpoints, origin)
    if not ReadableTable(endpoints) or not data.IsReady() or not data.IsZoneDataReady() then return end
    local search = NewSearch(origin)
    ScanEndpoints(search, endpoints.NPC, data.Npc, true)
    ScanEndpoints(search, endpoints.GameObject, data.Object)
    local name
    if search.reader then
        local ok, value = pcall(search.reader, search.id, "name")
        if ok and HasText(value) then name = value end
    end
    return search.point, search.area, name, search.distance
end

local function PositiveInteger(value)
    return not (issecretvalue and issecretvalue(value)) and type(value) == "number"
        and value > 0 and value % 1 == 0
end

local function ValidFinishers(rows, npcKey, objectKey)
    if not ReadableTable(rows) then return false end
    for key, ids in pairs(rows) do
        if (issecretvalue and issecretvalue(key)) or (key ~= npcKey and key ~= objectKey)
            or not ReadableTable(ids) then return false end
        for index, id in pairs(ids) do
            if not PositiveInteger(index) or not PositiveInteger(id) then return false end
        end
    end
    return true
end

-- Contract 6 returns an empty table for a known quest with no finishers.
-- Only fall back to the same tracker record when the definition is missing
-- or unreadable. Flag failed reads for the zone summary's throttled retry.
function data.GetQuestFinishers(id, quest)
    if not data.IsReady() or not PositiveInteger(id) then return end
    local ok, rows = pcall(data.Quest, id, "finishedBy")
    if ok and ValidFinishers(rows, 1, 2) then
        return {NPC = rows[1], GameObject = rows[2]}
    end
    local retry = not ok or (issecretvalue and issecretvalue(rows)) or rows ~= nil
    if ReadableTable(quest) and not (issecretvalue and issecretvalue(quest.Id)) and quest.Id == id then
        local fallback = quest.Finisher
        if ValidFinishers(fallback, "NPC", "GameObject") then return fallback, retry end
    end
    return nil, retry
end

-- Brotherly Love (7281/7282) is the only direct NPC objective pair affected
-- by Questie's Forever NPC filters in 12.21.0. Leave visibility to Questie.
local filteredNPCs = {[13320] = true, [13154] = true}

local function ReadTargetLocation(target, list)
    local id, reader = target.Id, data.Object
    if target.Type == "monster" then
        if filteredNPCs[id] then return end
        reader = data.Npc
        -- An explicit empty Spawns table means Questie suppressed this NPC.
        -- An unpopulated list, on the other hand, has no target record yet.
        if issecretvalue and issecretvalue(list) then return nil, true end
        if list ~= nil then
            if not ReadableTable(list) then return nil, true end
            local key, spawn = next(list)
            if key then
                if next(list, key) or not ReadableTable(spawn) then return end
                if not ReadableTable(spawn.Spawns) or not next(spawn.Spawns) then return end
            end
        end
    end
    local name, spawns = reader(id, "name"), reader(id, "spawns")
    if issecretvalue and (issecretvalue(name) or issecretvalue(spawns)) then return nil, true end
    if name == nil or spawns == nil then return end
    if not HasText(name) or not ReadableTable(spawns) then return nil, true end
    if not next(spawns) then return end
    for area, points in pairs(spawns) do
        if not PositiveInteger(area) or not ReadableTable(points) or not next(points) then return nil, true end
        for _, point in pairs(points) do
            if not ReadableTable(point) or not Coordinate(point[1]) or not Coordinate(point[2]) then return nil, true end
        end
    end
    return {{Name = name, Spawns = spawns}}
end

-- TrackerData sets Id only on matched rows. Its display index can differ
-- from the native slot and the live type can differ from the database type.
-- Keep Questie's lists for filtered NPCs, item sources and special targets.
function data.GetObjectiveLocations(id, objectives)
    if not PositiveInteger(id) or not ReadableTable(objectives) or not next(objectives) or not data.IsReady() then return end
    local ok, targets = pcall(ReadObjectiveTargets, id, true)
    if not ok or targets == nil then return nil, true end
    if not targets then return end
    local lists, retry = {}, false
    for index, row in pairs(objectives) do
        if ReadableTable(row) and not (issecretvalue and issecretvalue(row.isSpecial))
            and PositiveInteger(row.NativeIndex) and PositiveInteger(row.Id)
            and PositiveInteger(row.questId) and row.questId == id and not row.isSpecial then
            local target = targets[row.NativeIndex]
            if target and (target.Type == "object" or target.Type == "monster") and target.Id == row.Id then
                local loaded, list, partial = pcall(ReadTargetLocation, target, row.spawnList)
                if loaded then lists[index] = list end
                if not loaded or partial then retry = true end
            end
        end
    end
    return lists, retry
end

local function ScanObjectives(search, objectives, locations)
    if not ReadableTable(objectives) then return end
    for index, objective in pairs(objectives) do
        local list = locations and locations[index] or (ReadableTable(objective) and objective.spawnList)
        if ReadableTable(list)
            and not (issecretvalue and (issecretvalue(objective.Needed) or issecretvalue(objective.Collected)))
            and (not objective.Needed or objective.Needed ~= objective.Collected) then
            for _, target in pairs(list) do
                if ReadableTable(target) then
                    local previous = search.distance
                    ScanSpawns(search, target.Spawns)
                    if search.distance < previous then
                        local name = target.Name
                        search.name = not (issecretvalue and issecretvalue(name)) and type(name) == "string" and name or nil
                    end
                end
            end
        end
    end
end

function data.GetNearestQuestLocation(quest, origin)
    if not ReadableTable(quest) or not data.IsReady() or not data.IsZoneDataReady() then return end
    local ok, state = pcall(quest.IsComplete, quest)
    if not ok or (issecretvalue and (issecretvalue(state) or issecretvalue(quest.isComplete))) then return end
    if state ~= -1 and quest.isComplete then state = 1 end
    if addon.ResolveDeliveryState then state = addon.ResolveDeliveryState(quest.Id, quest, state) end
    if state == 1 then
        return data.GetNearestEndpoint(data.GetQuestFinishers(quest.Id, quest), origin)
    end
    local search = NewSearch(origin)
    ScanObjectives(search, quest.Objectives, data.GetObjectiveLocations(quest.Id, quest.Objectives))
    ScanObjectives(search, quest.SpecialObjectives)
    return search.point, search.area, search.name, search.distance
end
