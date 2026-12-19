local _, addon = ...
local log = C_QuestLog or {}

local function IsSecret(value)
    return issecretvalue and issecretvalue(value)
end

local function IsReadableTable(value)
    return not IsSecret(value) and type(value) == "table" and not (issecrettable and issecrettable(value))
end

local function IsQuestID(id)
    return not IsSecret(id) and type(id) == "number" and id > 0
end

-- Actions must check live membership, even before the next tracker refresh.
function addon.IsQuestInLog(id)
    if not IsQuestID(id) then return false end
    if log.GetLogIndexForQuestID then
        local ok, index = pcall(log.GetLogIndexForQuestID, id)
        if ok and not IsSecret(index) and type(index) == "number" and index > 0 then return true end
    end
    if log.IsOnQuest then
        local ok, active = pcall(log.IsOnQuest, id)
        return ok and not IsSecret(active) and active == true
    end
    return false
end

-- The visible entry count can exclude collapsed rows. Walk to the first
-- absent entry and use the total only to detect an incomplete result.
local function ReadQuestIDs()
    local ids, count, index = {}, 0, 1
    while true do
        local row = log.GetInfo(index)
        if IsSecret(row) then return end
        if not row then break end
        if not IsReadableTable(row) or IsSecret(row.isHeader) then return end
        if not row.isHeader then
            local id = row.questID
            if not IsQuestID(id) then return end
            if not ids[id] then
                ids[id] = true
                count = count + 1
            end
        end
        index = index + 1
    end
    if log.GetNumQuestLogEntries then
        local _, total = log.GetNumQuestLogEntries()
        if IsSecret(total) or (type(total) == "number" and count < total) then return end
    end
    return ids
end

-- Nil means unavailable. Only a successful empty read can retire saved state.
function addon.GetJournalQuestLogIDs()
    if log.GetInfo then
        local ok, ids = pcall(ReadQuestIDs)
        if ok then return ids end
    end
end
