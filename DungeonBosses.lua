local _, addon = ...
local data = addon.QuestData
local modes = {"Default", "Quest priority", "Name", "Level"}

local function ModeIndex()
    local settings = QuestieControllerDetailsSettings
    local saved = type(settings) == "table" and settings.bossSort
    for i, mode in ipairs(modes) do
        if mode == saved then return i end
    end
    return 1
end

function addon.GetBossSortMode()
    return modes[ModeIndex()]
end

function addon.CycleBossSort()
    if type(QuestieControllerDetailsSettings) ~= "table" then QuestieControllerDetailsSettings = {} end
    QuestieControllerDetailsSettings.bossSort = modes[ModeIndex() % #modes + 1]
end

-- Map a quest item only when a single source is known. A boss that happens
-- to drop the same supplies as ordinary creatures isn't a required kill.
local otherSources = {"objectDrops", "itemDrops", "vendors", "questRewards"}
local function SoleDropSource(item)
    local sources = data.Item(item, "npcDrops")
    if type(sources) ~= "table" or next(sources) ~= 1 or next(sources, 1) then return end
    for _, key in ipairs(otherSources) do
        local other = data.Item(item, key)
        if other ~= nil and (type(other) ~= "table" or next(other)) then return end
    end
    if type(sources[1]) == "number" then return sources[1] end
end

local function MarkQuest(byNpc, id, active)
    local targets = data.GetObjectiveTargets(id)
    if not targets or #targets == 0 then return end
    -- Check static identities first so unrelated log entries need no live reads.
    local matches
    for slot, target in ipairs(targets) do
        local npc
        if target.Type == "monster" then
            npc = target.Id
        elseif target.Type == "item" then
            local ok, source = pcall(SoleDropSource, target.Id)
            if ok then npc = source end
        end
        if byNpc[npc] then
            matches = matches or {}
            matches[slot] = byNpc[npc]
        end
    end
    if not matches then return end
    local live
    if active then
        local state, verified = addon.GetAcceptedQuestState(id)
        if not verified or state ~= 0 or addon.IsQuestReadyForTurnIn(id) then return end
        local slots
        live, slots = addon.ReadLocationObjectives(id)
        if not live or slots ~= #targets then return end
        -- Check every occupied slot before marking anything. Empty log slots
        -- must not shift a later objective onto a different boss.
        for slot, row in pairs(live) do
            local target = targets[slot]
            if not target or (issecretvalue and (issecretvalue(row.type) or issecretvalue(row.finished)))
                or (target.Type ~= row.type and not (target.Type == "killcredit" and row.type == "monster")) then return end
        end
    end
    for slot, row in pairs(matches) do
        if active and live[slot] and live[slot].finished == false then
            row.priority = "active"
        elseif not active and not row.priority then
            row.priority = "available"
        end
    end
end

local function MarkQuestBosses(dungeon, rows, summary)
    if not data.IsReady() or not addon.IsDungeonCharacterReady() then return end
    local byNpc = {}
    local ids = addon.ForeverDungeonBossIDs[dungeon.id] or {}
    for _, row in ipairs(rows) do
        local boss = ids[row.boss.name]
        if boss then
            for _, member in ipairs(boss.members or {boss}) do
                for _, npc in ipairs(member.npcs or {}) do byNpc[npc] = row end
            end
        end
    end
    summary = summary or addon.GetDungeonQuestSummary(dungeon)
    local available = summary and summary.availableIds or {}
    local weekly = addon.GetDungeonWeeklyQuests(dungeon.id)[1]
    -- Journal offers and accepted gear quests can require a boss drop
    -- outside the catalogue. Keep these additions local to boss sorting.
    local candidates = addon.GetDungeonObjectiveIDs(dungeon)
    for id in pairs(available) do candidates[id] = true end
    for id in pairs(addon.GetJournalQuestLogIDs() or {}) do candidates[id] = true end
    for id in pairs(candidates) do
        local active = addon.IsQuestInLog(id, true)
        if active or (active == false and (available[id] or (weekly and weekly.id == id))) then
            MarkQuest(byNpc, id, active)
        end
    end
end

local priority = {active = 1, available = 2}

-- Never reorder the roster. Run tracking, loot and navigation all use its indices.
function addon.GetDungeonBossRows(dungeon, summary)
    local rows = {}
    for index, boss in ipairs(addon.ForeverDungeonLoot[dungeon.id] or {}) do
        rows[index] = {boss = boss, index = index}
    end
    local mode = addon.GetBossSortMode()
    if mode == "Default" then return rows end
    if mode == "Quest priority" then MarkQuestBosses(dungeon, rows, summary) end
    for _, row in ipairs(rows) do
        if mode == "Level" then
            row.order = tonumber(tostring(row.boss.level):match("^%d+")) or math.huge
        elseif mode == "Name" then
            row.order = row.boss.name:lower()
        else
            row.order = priority[row.priority] or 3
        end
    end
    table.sort(rows, function(a, b)
        if a.order == b.order then return a.index < b.index end
        return a.order < b.order
    end)
    return rows
end
