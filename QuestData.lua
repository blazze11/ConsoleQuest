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

local data = {unavailable = db == nil}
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

local function Restricted(value)
    return (issecretvalue and issecretvalue(value))
        or (type(value) == "table" and issecrettable and issecrettable(value))
end

local function ReadableTable(value)
    return type(value) == "table" and not Restricted(value)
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

local function ReadObjectiveTargets(id, forLocations)
    local groups = data.Quest(id, "objectives")
    -- In location lookups, false means there is no objective definition.
    -- Reserve nil for incomplete reads so the zone summary can retry.
    if issecretvalue and issecretvalue(groups) then return end
    if forLocations and groups == nil then return false end
    if not ReadableTable(groups) then return end
    local targets = {}
    local function Add(kind, target, text, key, location)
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
        local entry = {Type = kind, Id = target, Text = text}
        if forLocations then entry.Location = location end
        table.insert(targets, position, entry)
        return true
    end

    for index, kind in ipairs(objectiveTypes) do
        local rows = groups[index]
        if issecretvalue and issecretvalue(rows) then return end
        if rows ~= nil then
            if kind == "reputation" then
                if not ReadableTable(rows) or not Add(kind, rows[1]) then return end
            else
                if not ObjectiveList(rows) then return end
                for _, row in ipairs(rows) do
                    if kind == "killcredit" then
                        -- A credit group has multiple NPCs and no single target ID.
                        if not Add(kind, nil, row[3], firstKeys[kind], row[1]) then return end
                    elseif kind == "spell" then
                        if not Add(kind, row[1], row[2], firstKeys[kind], row[3]) then return end
                    elseif not Add(kind, row[1], row[2], firstKeys[kind]) then return end
                end
            end
        end
    end
    local event = data.Quest(id, "triggerEnd")
    if issecretvalue and issecretvalue(event) then return end
    if event ~= nil and (not ReadableTable(event) or not Add("event", nil, event[1], firstKeys.event, event[2])) then return end
    -- Extras normally annotate existing rows. Only the next consecutive
    -- index describes a missing row, and it always goes at the end.
    local extras = data.Quest(id, "extraObjectives")
    if issecretvalue and issecretvalue(extras) then return end
    if extras == nil then return targets end
    if not ObjectiveList(extras) then return end
    for _, row in ipairs(extras) do
        if (issecretvalue and issecretvalue(row[4])) or type(row[4]) ~= "number" then return end
        if row[4] == #targets + 1 then
            local refs = row[5]
            if issecretvalue and issecretvalue(refs) then return end
            if refs == nil then
                if not Add("event", nil, row[3]) then return end
            else
                if not ObjectiveList(refs) or not refs[1] then return end
                local kind = refs[1][1]
                if (issecretvalue and issecretvalue(kind))
                    or (kind ~= "object" and kind ~= "item" and kind ~= "monster") then return end
                if not Add(kind, refs[1][2], row[3]) then return end
            end
            if forLocations then targets[#targets].Extra = row end
        end
    end
    return targets, extras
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

-- Journal and saved route IDs differ from these Forever ZoneDB records.
local entranceAreas = {drowned = 16550, [1216] = 16554, alcaz = 16620, [17780] = 16842, [16985] = 16667}

function addon.GetDungeonEntrancePoint(dungeon)
    if not ReadableTable(dungeon) or not data.IsZoneDataReady() then return end
    local id = dungeon.id
    local area = dungeon.parent and dungeon.parent.id or entranceAreas[id] or id
    local row = dungeons[area]
    if not row or not ReadableTable(row[4]) then return end
    -- Other wings share the main approach. Stratholme has separate gates.
    local entrance = row[4][id == "stratholmeUndead" and 2 or 1]
    if not ReadableTable(entrance) or not Coordinate(entrance[1]) then return end
    local mapID, x, y = maps[entrance[1]], entrance[2], entrance[3]
    if mapID and mapID > 0 and Coordinate(x) and Coordinate(y)
        and x >= 0 and x <= 100 and y >= 0 and y <= 100 then
        return {mapID = mapID, x = x / 100, y = y / 100}
    end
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

-- Forever snapshot of QuestieNPCBlacklist, QuestieEvent and QuestieItemBlacklist
-- (Questie 12.22.0 contributors, GPLv3). Refresh with dev/refresh_forever_item_filters.lua.
local filteredNPCs = {
    [8001]=true, [9046]=true, [13151]=true, [13153]=true, [13154]=true, [13319]=true, [13320]=true,
    [13377]=true, [13446]=true, [13449]=true, [15799]=true, [21155]=true,
}
local seasonalNPCs = {
    [13418]=141, [13420]=141, [13429]=141, [13430]=141, [13431]=141, [13432]=141, [13433]=141,
    [13434]=141, [13435]=141, [13436]=141, [14480]=201, [14481]=201, [14844]=true, [14961]=141,
    [14962]=141, [14963]=141, [14964]=141, [15124]=141, [15125]=141, [15353]=324, [15354]=324,
    [15732]=141,
}
local filteredItems = {
    [765]=true, [774]=true, [783]=true, [785]=true, [929]=true, [1206]=true, [1210]=true,
    [1529]=true, [1705]=true, [2318]=true, [2319]=true, [2447]=true, [2449]=true, [2450]=true,
    [2452]=true, [2453]=true, [2455]=true, [2589]=true, [2592]=true, [2725]=true, [2728]=true,
    [2730]=true, [2732]=true, [2734]=true, [2735]=true, [2738]=true, [2740]=true, [2742]=true,
    [2744]=true, [2745]=true, [2748]=true, [2749]=true, [2750]=true, [2751]=true, [2842]=true,
    [2934]=true, [2997]=true, [3355]=true, [3356]=true, [3357]=true, [3358]=true, [3369]=true,
    [3818]=true, [3819]=true, [3820]=true, [3821]=true, [3864]=true, [3927]=true, [4232]=true,
    [4234]=true, [4235]=true, [4265]=true, [4304]=true, [4306]=true, [4338]=true, [4625]=true,
    [7079]=true, [7909]=true, [7910]=true, [8153]=true, [8169]=true, [8170]=true, [8171]=true,
    [8244]=true, [8831]=true, [8836]=true, [8838]=true, [8839]=true, [8845]=true, [8846]=true,
    [8956]=true, [9061]=true, [10561]=true, [10593]=true, [11178]=true, [12207]=true, [12361]=true,
    [12363]=true, [12364]=true, [12799]=true, [12800]=true, [12811]=true, [13422]=true, [13444]=true,
    [13446]=true, [13461]=true, [13463]=true, [13464]=true, [13465]=true, [13466]=true, [13467]=true,
    [13468]=true, [13757]=true, [14047]=true, [14048]=true, [14227]=true, [14344]=true, [14530]=true,
    [15417]=true, [15419]=true, [15422]=true, [15423]=true, [15564]=true, [15992]=true, [16645]=true,
    [16646]=true, [16647]=true, [16648]=true, [16649]=true, [16650]=true, [16651]=true, [16652]=true,
    [16653]=true, [16654]=true, [16655]=true, [16656]=true, [16671]=true, [16673]=true, [16680]=true,
    [16681]=true, [16683]=true, [16685]=true, [16696]=true, [16697]=true, [16702]=true, [16703]=true,
    [16705]=true, [16710]=true, [16713]=true, [16714]=true, [16716]=true, [16722]=true, [16723]=true,
    [16735]=true, [16736]=true, [17012]=true, [17057]=true, [17058]=true, [18335]=true, [19440]=true,
    [19698]=true, [19699]=true, [19700]=true, [19701]=true, [19702]=true, [19703]=true, [19704]=true,
    [19705]=true, [19706]=true, [19707]=true, [19708]=true, [19709]=true, [19710]=true, [19711]=true,
    [19712]=true, [19713]=true, [19714]=true, [19715]=true, [19767]=true, [19768]=true, [20452]=true,
    [20520]=true, [20858]=true, [20859]=true, [20860]=true, [20861]=true, [20862]=true, [20863]=true,
    [20864]=true, [20865]=true, [20866]=true, [20867]=true, [20868]=true, [20869]=true, [20870]=true,
    [20871]=true, [20872]=true, [20873]=true, [20874]=true, [20875]=true, [20876]=true, [20877]=true,
    [20878]=true, [20879]=true, [20889]=true, [21887]=true, [22445]=true, [22525]=true, [22526]=true,
    [22527]=true, [22528]=true, [22529]=true, [22572]=true, [22573]=true, [22574]=true, [22575]=true,
    [22576]=true, [22577]=true, [22578]=true, [22786]=true, [22790]=true, [22829]=true, [22832]=true,
    [23445]=true, [23793]=true, [24368]=true, [24401]=true, [26042]=true, [26043]=true, [29425]=true,
    [29426]=true, [29460]=true, [29739]=true, [29740]=true, [30809]=true, [30810]=true, [33470]=true,
    [42780]=true, [43013]=true, [231313]=true,
}

local function ValidSpawns(spawns)
    if not ReadableTable(spawns) then return false end
    for area, points in pairs(spawns) do
        if not PositiveInteger(area) or not ReadableTable(points) or not next(points) then return false end
        for _, point in pairs(points) do
            if not ReadableTable(point) or not Coordinate(point[1]) or not Coordinate(point[2]) then return false end
        end
    end
    return true
end

local function ReadSource(reader, id, itemId, suppressed)
    local name = reader(id, "name")
    if issecretvalue and issecretvalue(name) then return nil, true end
    if name == nil then return end
    local spawns = suppressed and {} or reader(id, "spawns")
    if issecretvalue and issecretvalue(spawns) then return nil, true end
    -- Named loot and kill-credit sources can have no coordinates. Keep their siblings.
    if spawns == nil then spawns = {} end
    if not HasText(name) or not ValidSpawns(spawns) then return nil, true end
    return {Id = id, Name = name, Spawns = spawns, ItemId = itemId}
end

-- Each provider read makes a fresh copy. A mining quest can reference
-- thousands of points. Share successful results within one tracker snapshot.
local itemLocations, missingDrops, activeLocations, vendorItems
function addon.ResetObjectiveLocationCache(progressOnly)
    if not progressOnly then itemLocations, missingDrops, vendorItems = {}, {}, nil end
    activeLocations = {}
end

function addon.RefreshVendorLocations()
    if not vendorItems then return end
    if itemLocations then
        for id in pairs(vendorItems) do itemLocations[id], missingDrops[id] = nil, nil end
    end
    activeLocations, vendorItems = {}, nil
    if addon.InvalidateZoneQuestText then addon.InvalidateZoneQuestText() end
    if addon.FieldTracker and addon.FieldTracker.QueueRefresh then addon.FieldTracker:QueueRefresh() end
end

local function AddItemSource(list, itemId, kind, id)
    local object, vendor = kind == "objectDrops", kind == "vendors"
    if vendor then
        local friendly = data.IsFriendlyNPC(id)
        if friendly == nil then return nil, true end
        if not friendly then return true end
    end
    -- Only named holiday vendors follow the calendar. Other event NPCs
    -- (including the rotating Darkmoon Faire) still require Questie.
    local holiday = not object and seasonalNPCs[id]
    local suppressed = not object and filteredNPCs[id]
    if holiday then
        if not vendor or type(holiday) ~= "number" or not addon.IsVendorHolidayActive then return end
        vendorItems = vendorItems or {}
        vendorItems[itemId] = true
        local active = addon.IsVendorHolidayActive(holiday)
        if Restricted(active) or type(active) ~= "boolean" then return end
        suppressed = suppressed or not active
    end
    local key = id
    if list[id] and object and list[id].TooltipKey == "m_" .. id then key = "o_" .. id end
    local previous = list[key]
    if previous then
        if not vendor or not previous.Hostile then return nil, true end
        -- Questie combines an NPC drop and sale into one non-hostile source,
        -- appending the same coordinates again. Keep provider rows untouched.
        local combined = {}
        for area, points in pairs(previous.Spawns) do
            local copy = {}
            for i = 1, 2 do
                for _, point in pairs(points) do copy[#copy + 1] = point end
            end
            combined[area] = copy
        end
        previous.Spawns, previous.Hostile = combined, nil
        return true
    end
    local source, retry = ReadSource(object and data.Object or data.Npc, id, itemId, suppressed)
    if not source and not retry and kind == "npcDrops" then
        -- Questie omits nameless drops. Only omit a confirmed absent NPC,
        -- never an existing record whose name may still be loading.
        if not data.IsReady() then return nil, true end
        local exists = db.Npc.Exists
        if Restricted(exists) then return nil, true end
        if type(exists) ~= "function" then return end
        local present = exists(id)
        if Restricted(present) or not data.IsReady() then return nil, true end
        if present ~= false then return end
        return true, nil, true
    end
    if not source then return nil, object or retry end
    source.TooltipKey = (object and "o_" or "m_") .. id
    if kind == "npcDrops" then source.Hostile = true end
    list[key] = source
    return true
end

-- Use Questie's insertion order and distinct NPC/object keys for equal distances.
local sourceFields = {"npcDrops", "vendors", "objectDrops"}
local function BuildItemLocations(id, native)
    if filteredItems[id] then
        if native then return {} end
        return
    end
    if itemLocations and itemLocations[id] ~= nil then return itemLocations[id] or nil, nil, missingDrops[id] end
    local list, found = {}, false
    local omitted
    for _, key in ipairs(sourceFields) do
        local sources = data.Item(id, key)
        if issecretvalue and issecretvalue(sources) then return nil, true end
        if sources ~= nil then
            if not ReadableTable(sources) then return nil, true end
            local count = 0
            for index, sourceId in pairs(sources) do
                count = count + 1
                if not PositiveInteger(index) or index ~= count or not PositiveInteger(sourceId) then return nil, true end
                found = true
                local ok, retry, absent = AddItemSource(list, id, key, sourceId)
                if not ok then
                    -- No partial lists. Avoid repeatedly expanding sources for
                    -- seasonal or unresolved sources in the same snapshot.
                    if not retry and itemLocations then itemLocations[id] = false end
                    return nil, retry
                end
                if absent then omitted = true end
            end
        end
    end
    if not found then
        if native and HasText(data.Item(id, "name")) then return {} end
        return
    end
    if omitted and not next(list) then
        if itemLocations then itemLocations[id] = false end
        return
    end
    if itemLocations then itemLocations[id], missingDrops[id] = list, omitted end
    return list, nil, omitted
end

local function ReadItemLocations(id, native, row)
    local list, retry, omitted = BuildItemLocations(id, native)
    if not list or not (omitted or vendorItems and vendorItems[id]) then return list, retry end
    -- Retain the tracker's whole list, including any extra locations or
    -- suppressions. Other quests sharing this item may have no list yet.
    local tracked = row.spawnList
    if Restricted(tracked) then return nil, true end
    if tracked ~= nil then
        if type(tracked) ~= "table" then return nil, true end
        if next(tracked) then return end
    end
    return list, nil, true
end

local function ReadGroupNPC(npc, tracked)
    if seasonalNPCs[npc] then return end
    if issecretvalue and issecretvalue(tracked) then return nil, true end
    if tracked ~= nil and not ReadableTable(tracked) then return nil, true end
    local entry = tracked and tracked[npc]
    local suppressed = filteredNPCs[npc]
    if issecretvalue and issecretvalue(entry) then return nil, true end
    if entry ~= nil then
        if not ReadableTable(entry) or (issecretvalue and issecretvalue(entry.Spawns)) then return nil, true end
        if entry.Spawns ~= nil then
            if not ReadableTable(entry.Spawns) then return nil, true end
            if not next(entry.Spawns) then
                if HasText(entry.Name) then return {Id = npc, Name = entry.Name, Spawns = {}} end
                suppressed = true
            end
        end
    end
    return ReadSource(data.Npc, npc, nil, suppressed)
end

local function ReadCreditLocations(ids, tracked)
    if not ReadableTable(ids) or not next(ids) then return nil, true end
    local sources, count = {}, 0
    for index, npc in pairs(ids) do
        count = count + 1
        if not PositiveInteger(index) or index ~= count or not PositiveInteger(npc) then return nil, true end
        local source, retry = ReadGroupNPC(npc, tracked)
        if not source then return nil, retry end
        sources[npc] = source
    end
    return sources
end

-- Extra objectives use references in preference to inline coordinates.
-- Rebuild the whole group or retain the tracker's existing list intact.
local function ReadExtraLocations(extra, row, native)
    local refs = extra[5]
    if issecretvalue and issecretvalue(refs) then return nil, true end
    if refs == nil then
        local spawns, name = extra[1], extra[3]
        if not ValidSpawns(spawns) or not next(spawns) or (issecretvalue and issecretvalue(name))
            or (name ~= nil and type(name) ~= "string") then return nil, true end
        return {{Name = name, Spawns = spawns}}
    end
    if not ObjectiveList(refs) or not refs[1] then return nil, true end
    local sources, omitted = {}
    for _, ref in pairs(refs) do
        local kind, id = ref[1], ref[2]
        if (issecretvalue and issecretvalue(kind)) or not PositiveInteger(id) then return nil, true end
        if kind == "object" then
            local source = ReadSource(data.Object, id)
            if not source or not next(source.Spawns) then return nil, true end
            sources[id] = source
        elseif kind == "monster" then
            local source, retry = ReadGroupNPC(id, row.spawnList)
            if not source then return nil, retry end
            sources[id] = source
        elseif kind == "item" then
            local list, retry, absent = ReadItemLocations(id, native, row)
            if not list then return nil, retry end
            if absent then omitted = true end
            for key, source in pairs(list) do sources[key] = source end
        else
            return nil, true
        end
    end
    return sources, nil, omitted
end

local function ReadMatchedGroup(target, row, native)
    local original = native and row or row.enrichment
    -- Without a complete native match, an absent ID alone cannot distinguish
    -- an event or credit group from a tracker row awaiting enrichment.
    if not native and (not ReadableTable(original) or not PositiveInteger(original.Index) or original.Index ~= row.NativeIndex
        or not PositiveInteger(original.questId) or original.questId ~= row.questId
        or (issecretvalue and (issecretvalue(original.Id) or issecretvalue(original.isSpecial)))
        or original.Id ~= target.Id or original.isSpecial) then return end
    if target.Extra then return ReadExtraLocations(target.Extra, row) end
    if target.Type == "killcredit" then return ReadCreditLocations(target.Location, row.spawnList) end
    local name = original.Description
    if issecretvalue and issecretvalue(name) then return nil, true end
    if name ~= nil and type(name) ~= "string" then return end
    if not ValidSpawns(target.Location) then return nil, true end
    return {{Id = 0, Name = name or "Event Trigger", Spawns = target.Location}}
end

local function ReadTargetLocation(target, row, native)
    local id, reader = target.Id, data.Object
    if target.Extra or target.Type == "event" or target.Type == "killcredit" then return ReadMatchedGroup(target, row, native) end
    if target.Type == "spell" then
        local item = target.Location
        if issecretvalue and issecretvalue(item) then return nil, true end
        if item == 0 then return {} end
        if not PositiveInteger(item) then return nil, true end
        return ReadItemLocations(item, native, row)
    end
    if target.Type == "item" then return ReadItemLocations(id, native, row) end
    if native and target.Type == "reputation" then return {} end
    if target.Type ~= "object" and target.Type ~= "monster" then return end
    if target.Type == "monster" then
        if seasonalNPCs[id] or (not native and filteredNPCs[id]) then return end
        reader = data.Npc
        -- An explicit empty Spawns table means Questie suppressed this NPC.
        -- An unpopulated list, on the other hand, has no target record yet.
        local list = row.spawnList
        if issecretvalue and issecretvalue(list) then return nil, true end
        if list ~= nil then
            if not ReadableTable(list) then return nil, true end
            local key, spawn = next(list)
            if key then
                if next(list, key) then return end
                if not ReadableTable(spawn) then return nil, Restricted(spawn) end
                local points = spawn.Spawns
                if not ReadableTable(points) then return nil, Restricted(points) end
                if not next(points) then return end
            end
        end
    end
    local source, retry = ReadSource(reader, id, nil, target.Type == "monster" and filteredNPCs[id])
    if source and (native or next(source.Spawns)) then return {source} end
    return nil, retry
end

local function RestrictedObjectiveIdentity(row)
    return issecretvalue and (issecretvalue(row.NativeIndex) or issecretvalue(row.questId)
        or issecretvalue(row.Id) or issecretvalue(row.isSpecial))
end

-- TrackerData sets Id only on matched rows. Its display index can differ
-- from the native slot and the live type can differ from the database type.
-- Leave unmatched rows, filtered NPCs and seasonal sources to Questie.
function data.GetObjectiveLocations(id, objectives)
    if not PositiveInteger(id) or not ReadableTable(objectives) or not next(objectives) or not data.IsReady() then return end
    local ok, targets = pcall(ReadObjectiveTargets, id, true)
    if not ok or targets == nil then return nil, true end
    if not targets then return end
    local lists, retry = {}, false
    for index, row in pairs(objectives) do
        if Restricted(row) or (type(row) == "table" and RestrictedObjectiveIdentity(row)) then
            retry = true
        elseif type(row) == "table" and PositiveInteger(row.NativeIndex) and row.questId == id and not row.isSpecial then
            local target = targets[row.NativeIndex]
            if target and target.Id == row.Id then
                local loaded, list, partial = pcall(ReadTargetLocation, target, row)
                if loaded then lists[index] = list end
                if not loaded or partial then retry = true end
            end
        end
    end
    return lists, retry
end

-- Corrected definitions use original log slots. Compact the visible rows
-- only after matching, so a blank slot never shifts a later target.
local function ReadNativeLocations(id, tracked)
    local live, slots, retry = addon.ReadLocationObjectives(id)
    if not live then return nil, retry end
    local targets, extras = ReadObjectiveTargets(id, true)
    if targets == nil then return nil, true end
    if not targets or #targets ~= slots then return end
    if tracked and not ObjectiveList(tracked) then return end
    local rows, lists, awaitingTracker = {}, {}
    for slot = 1, slots do
        local objective, target = live[slot], targets[slot]
        if objective then
            local kind, finished = objective.type, objective.finished
            local collected, needed = objective.numFulfilled, objective.numRequired
            if (issecretvalue and (issecretvalue(kind) or issecretvalue(finished))) or type(finished) ~= "boolean"
                or not Coordinate(collected) or not Coordinate(needed) or collected < 0 or needed < 0
                or collected % 1 ~= 0 or needed % 1 ~= 0 then return end
            if kind ~= target.Type and not (kind == "monster" and target.Type == "killcredit") then return end
            local index = #rows + 1
            -- The map uses the finished flag, while Nearest compares counters.
            -- They can disagree, e.g. unfinished 1/1 actions on Forever.
            local row = {NativeIndex = slot, Completed = finished, Needed = needed, Collected = collected}
            if target.Type == "event" then
                local text = objective.text
                row.Description = text:match("^%d+/%d+%s*(.*)$") or text:match("^(.*):%s*%d+/%d+$")
                    or text:match("^(.*)：%s*%d+/%d+$") or text
            end
            -- A tracker match is optional. Respect an explicit suppression
            -- and fall back if an existing row describes a different slot.
            local previous = tracked and tracked[index]
            if previous ~= nil then
                -- Retry a restricted match even if the fallback finds no targets.
                if RestrictedObjectiveIdentity(previous)
                    or (issecretvalue and issecretvalue(previous.Completed)) then return nil, true end
                if previous.NativeIndex ~= slot or previous.questId ~= id or previous.isSpecial
                    or (previous.Id ~= nil and previous.Id ~= target.Id) then return end
                -- During a zone transition the client can temporarily report
                -- earlier progress before the tracker confirms a real loss.
                if previous.Completed and not finished then return end
                row.spawnList = previous.spawnList
            end
            local list, partial, omitted = ReadTargetLocation(target, row, true)
            if not list then return nil, partial end
            -- Tracker rows can acquire a complete list in place after login.
            if omitted and tracked then awaitingTracker = true end
            row.spawnList = nil
            rows[index], lists[index] = row, list
        end
    end
    if tracked and next(tracked) and #tracked ~= #rows then return end
    return {rows = rows, lists = lists, targets = targets, extras = extras, awaitingTracker = awaitingTracker}
end

-- Only publish complete matches. Fall back for the entire quest when a
-- row is still loading or needs Questie's visibility or source policy.
function data.GetActiveObjectiveLocations(id, quest)
    if not ReadableTable(quest) then return end
    local tracked = quest.Objectives
    local retry = Restricted(tracked)
    if addon.ReadLocationObjectives and PositiveInteger(id) and PositiveInteger(quest.Id)
        and quest.Id == id and data.IsReady() and not retry and (tracked == nil or type(tracked) == "table") then
        local cached = activeLocations and activeLocations[id]
        if cached and cached.quest == quest and cached.tracked == tracked then
            return cached.rows, cached.lists, false, true, cached
        end
        local ok, match, partial = pcall(ReadNativeLocations, id, tracked)
        if ok and match then
            match.quest, match.tracked = quest, tracked
            if activeLocations and not match.awaitingTracker then activeLocations[id] = match end
            return match.rows, match.lists, false, true, match
        end
        retry = not ok or partial
    end
    local lists, partial = data.GetObjectiveLocations(id, tracked)
    return tracked, lists, retry or partial, false, false
end

local function SpecialIdentity(id, key, row)
    if Restricted(row) then return nil, true end
    if not PositiveInteger(key) or type(row) ~= "table" then return end
    if issecretvalue and (issecretvalue(row.isSpecial) or issecretvalue(row.questId)
        or issecretvalue(row.Index) or issecretvalue(row.RealObjectiveIndex)
        or issecretvalue(row.Type) or issecretvalue(row.Id)) then return nil, true end
    -- Questie assigns questId and Index after constructing the special rows.
    return row.isSpecial == true and (row.questId == nil or row.questId == id)
        and (row.Index == nil or row.Index == 64 + key)
end

local function ReadSpecialLocation(id, key, row)
    local valid, retry = SpecialIdentity(id, key, row)
    if not valid then return nil, retry end
    if row.RealObjectiveIndex == nil then
        -- Required sources are keyed by item ID, excluding ordinary item objectives.
        if row.Type ~= "item" or row.Id ~= key then return end
        local required = data.Quest(id, "requiredSourceItems")
        local groups = data.Quest(id, "objectives")
        if not ReadableTable(required) or not ReadableTable(groups) then return nil, true end
        local found = false
        for _, item in pairs(required) do
            if not PositiveInteger(item) then return nil, true end
            if item == key then found = true end
        end
        if not found then return end
        local items = groups[3]
        if issecretvalue and issecretvalue(items) then return nil, true end
        if items ~= nil then
            if not ObjectiveList(items) then return nil, true end
            for _, item in ipairs(items) do
                if not PositiveInteger(item[1]) then return nil, true end
                if item[1] == key then return end
            end
        end
        return ReadItemLocations(key, false, row)
    end
    -- Extra rows are keyed by their position in extraObjectives. The link
    -- to a normal objective is independent and can be zero.
    if row.RealObjectiveIndex ~= 0 and not PositiveInteger(row.RealObjectiveIndex) then return end
    local extras = data.Quest(id, "extraObjectives")
    if not ReadableTable(extras) then return nil, true end
    local extra = extras[key]
    if not ReadableTable(extra) or (issecretvalue and (issecretvalue(extra[4]) or issecretvalue(extra[5]))) then return nil, true end
    if extra[4] ~= row.RealObjectiveIndex then return end
    local refs = extra[5]
    if refs ~= nil then
        if not ReadableTable(refs) or not ReadableTable(refs[1]) then return nil, true end
        if issecretvalue and (issecretvalue(refs[1][1]) or issecretvalue(refs[1][2])) then return nil, true end
        if row.Type ~= refs[1][1] or row.Id ~= refs[1][2] then return end
    elseif row.Type ~= nil or row.Id ~= nil then return end
    return ReadExtraLocations(extra, row)
end

-- Only resolve the rows that Questie exposed. A promotion or an incomplete
-- native mapping can suppress some or all of a quest's special objectives.
function data.GetSpecialObjectiveLocations(id, objectives)
    if not PositiveInteger(id) or not ReadableTable(objectives) or not next(objectives) or not data.IsReady() then return end
    local lists, retry = {}, false
    for key, row in pairs(objectives) do
        local loaded, list, partial = pcall(ReadSpecialLocation, id, key, row)
        if loaded then lists[key] = list end
        if not loaded or partial then retry = true end
    end
    return lists, retry
end

-- Linked extras follow Questie's original objective counters. Unlike the
-- display rows, an unfinished 1/1 action is still outstanding on Forever.
local function LinkedCompletion(rows, slot, useFinished)
    for _, row in ipairs(rows) do
        if row.NativeIndex == slot then
            if useFinished or row.Needed == 0 then return row.Completed end
            return row.Collected == row.Needed and (row.Needed ~= 1 or row.Completed)
        end
    end
    -- X requires a visible, unfinished slot for a linked marker. A blank
    -- slot says nothing about whether that marker is still relevant.
    if useFinished and slot ~= 0 then return true end
end

local function ReadNativeSpecial(id, match, tracked, useFinished)
    local required = data.Quest(id, "requiredSourceItems")
    if issecretvalue and issecretvalue(required) then return nil, nil, true end
    if required ~= nil and not ReadableTable(required) then return nil, nil, true end
    local rows, lists = {}, {}
    if not (required and next(required)) and not (match.extras and next(match.extras)) then
        if not tracked then return rows, lists end
        return
    end
    if not next(match.rows) then
        -- With no visible rows a missing source item can replace all extras
        -- with a delivery counter. Require positive evidence before drawing.
        local item = data.Quest(id, "sourceItemId")
        if issecretvalue and issecretvalue(item) then return nil, nil, true end
        if item ~= nil and item ~= 0 then
            local read = C_Item and C_Item.GetItemCount or GetItemCount
            if not PositiveInteger(item) or not read then return end
            local count = read(item)
            if issecretvalue and issecretvalue(count) then return nil, nil, true end
            if count == 0 then return end
            if not PositiveInteger(count) then return nil, nil, true end
        end
    end
    local ordinary = {}
    for _, target in ipairs(match.targets) do
        if target.Type == "item" and not target.Extra then ordinary[target.Id] = true end
    end
    local count = 0
    for index, item in pairs(required or {}) do
        count = count + 1
        if not PositiveInteger(index) or index > #required or not PositiveInteger(item) then return nil, nil, true end
        if not ordinary[item] then rows[item] = {Id = item, Type = "item"} end
    end
    if required and count ~= #required then return nil, nil, true end
    for index, extra in ipairs(match.extras or {}) do
        local slot = extra[4]
        if slot ~= 0 and (not PositiveInteger(slot) or slot > #match.targets) then return end
        -- Only consecutive new log rows are promoted by ReadObjectiveTargets.
        if slot == 0 or match.targets[slot].Extra ~= extra then
            if rows[index] then return end
            local refs = extra[5]
            if issecretvalue and issecretvalue(refs) then return nil, nil, true end
            if refs ~= nil and (not ObjectiveList(refs) or not refs[1]) then return nil, nil, true end
            local first = refs and refs[1]
            if first and issecretvalue and (issecretvalue(first[1]) or issecretvalue(first[2])) then return nil, nil, true end
            rows[index] = {Id = first and first[2], Type = first and first[1],
                RealObjectiveIndex = slot, Completed = LinkedCompletion(match.rows, slot, useFinished)}
        end
    end
    if tracked then
        for key in pairs(tracked) do
            if not PositiveInteger(key) or not rows[key] then return end
        end
    end
    for key, row in pairs(rows) do
        row.isSpecial, row.questId, row.Index = true, id, key + 64
        if tracked then
            -- An explicit tracker set is a visibility constraint. Preserve the
            -- original spawns as a fallback for coordinates without a zone.
            local previous = tracked[key]
            local valid, retry = SpecialIdentity(id, key, previous)
            if not valid then return nil, nil, retry end
            if issecretvalue and (issecretvalue(previous.Completed) or issecretvalue(previous.Needed)
                or issecretvalue(previous.Collected) or issecretvalue(previous.spawnList)) then return nil, nil, true end
            if previous.spawnList ~= nil and not ReadableTable(previous.spawnList) then return nil, nil, true end
            if previous.Id ~= row.Id or previous.Type ~= row.Type or previous.RealObjectiveIndex ~= row.RealObjectiveIndex
                or (previous.Completed and not row.Completed) or previous.Needed ~= nil or previous.Collected ~= nil then return end
            row.spawnList = previous.spawnList
        end
        local list, retry, omitted
        if row.RealObjectiveIndex then
            list, retry, omitted = ReadExtraLocations(match.extras[key], row, true)
        else
            list, retry, omitted = ReadItemLocations(key, true, row)
        end
        if not list then return nil, nil, retry end
        if omitted and tracked then return end
        lists[key] = list
    end
    return rows, lists
end

function data.GetActiveSpecialLocations(id, quest, match)
    if not ReadableTable(quest) then return end
    local tracked = quest.SpecialObjectives
    local retry
    if match == nil then
        local _, _, partial, _, current = data.GetActiveObjectiveLocations(id, quest)
        match, retry = current, partial
    end
    if (issecretvalue and issecretvalue(tracked)) or (tracked ~= nil and not ReadableTable(tracked)) then
        if match then match.special = nil end
        return nil, nil, true, false
    end
    if tracked and not next(tracked) then
        if match then match.special = nil end
        return tracked, nil, false, false
    end
    if match then
        local cached = match.special
        if cached and cached.tracked == tracked then return cached.rows, cached.lists, false, true end
        match.special = nil
        local ok, rows, lists, partial = pcall(ReadNativeSpecial, id, match, tracked)
        if ok and rows then
            match.special = {rows = rows, lists = lists, tracked = tracked}
            return rows, lists, false, true
        end
        retry = not ok or partial
    end
    local lists, partial = data.GetSpecialObjectiveLocations(id, tracked)
    return tracked, lists, retry or partial, false
end

local function ScanObjectives(search, objectives, locations, useFinished)
    if not ReadableTable(objectives) then return end
    for index, objective in pairs(objectives) do
        local list = locations and locations[index] or (ReadableTable(objective) and objective.spawnList)
        if ReadableTable(list)
            and not (issecretvalue and (issecretvalue(objective.Needed) or issecretvalue(objective.Collected)))
            and ((useFinished and not objective.Completed)
                or (not useFinished and (not objective.Needed or objective.Needed ~= objective.Collected))) then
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

-- X checks live finished flags, including unfinished 1/1 actions. The
-- third result distinguishes a verified empty route from missing data.
function data.GetNearestLogObjective(id, quest, allowStandalone)
    if not PositiveInteger(id) or not data.IsReady() or not data.IsZoneDataReady()
        or not addon.IsActiveQuestForMap(id, quest) then return end
    local ok, match = pcall(ReadNativeLocations, id, quest and quest.Objectives)
    if not ok or not match then return end
    local active
    for _, row in ipairs(match.rows) do
        if not row.Completed then active = true break end
    end
    -- Standalone tracker markers can remain useful after the last visible
    -- slot. Do not invent a destination from an empty or blank log alone.
    if not active and not allowStandalone then return end
    local tracked = quest and quest.SpecialObjectives
    local search = NewSearch()
    ScanObjectives(search, match.rows, match.lists, true)
    local verified = ReadableTable(tracked) and not next(tracked)
    if not Restricted(tracked) and (tracked == nil or (type(tracked) == "table" and not verified)) then
        local loaded, extra, special = pcall(ReadNativeSpecial, id, match, tracked, true)
        if loaded and extra then
            ScanObjectives(search, extra, special, true)
            verified = true
        end
    end
    return search.point, search.area, verified
end

function data.GetNearestQuestLocation(quest, origin, state)
    if not ReadableTable(quest) or not data.IsReady() or not data.IsZoneDataReady() then return end
    -- Nearest already resolved the displayed state against WoW's quest log.
    -- Map actions still resolve their own target from the matched record.
    if state == nil then
        local ok
        ok, state = pcall(quest.IsComplete, quest)
        if not ok or (issecretvalue and (issecretvalue(state) or issecretvalue(quest.isComplete))) then return end
        if state ~= -1 and quest.isComplete then state = 1 end
        if addon.ResolveDeliveryState then state = addon.ResolveDeliveryState(quest.Id, quest, state) end
    end
    if state == 1 then
        return data.GetNearestEndpoint(data.GetQuestFinishers(quest.Id, quest), origin)
    end
    local search = NewSearch(origin)
    local rows, locations, _, _, match = data.GetActiveObjectiveLocations(quest.Id, quest)
    local extra, special = data.GetActiveSpecialLocations(quest.Id, quest, match)
    ScanObjectives(search, rows, locations)
    ScanObjectives(search, extra, special)
    return search.point, search.area, search.name, search.distance
end
