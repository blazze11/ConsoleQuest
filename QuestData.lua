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
