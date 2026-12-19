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
