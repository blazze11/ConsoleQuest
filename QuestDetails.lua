local addonName, addon = ...

local colors, colorCodes = addon.JournalColors, addon.JournalColorCodes
local questData = addon.QuestData
local weeklyQuests = addon.foreverDungeonWeeklies or {}
local questLog = C_QuestLog or {}
local rewardDataAvailable = HaveQuestRewardData or HaveQuestData or questLog.HaveQuestData
local coinText = GetCoinTextureString or (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString)
local itemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local instantItemInfo = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local itemIcon = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
local requestItem = C_Item and C_Item.RequestLoadItemDataByID
local requestedItems = {}

local function ReadAPIResult(api, ...)
    if api then
        local ok, value, texture, count, quality, _, itemId = pcall(api, ...)
        if ok and not (issecretvalue and issecretvalue(value)) then
            return value, texture, count, quality, itemId
        end
    end
end

local function RequestItem(id)
    if id and requestItem and not requestedItems[id] then
        requestedItems[id] = true
        pcall(requestItem, id)
    end
end

local function DescribeItem(item)
    if instantItemInfo and item.itemId then
        local ok, _, itemType, subtype, equipLoc, icon, class, subclass = pcall(instantItemInfo, item.itemId)
        if ok then
            local slot = equipLoc and _G[equipLoc]
            -- Miscellaneous armor includes rings and necklaces, which only need their slot name.
            local showSubtype = subtype and (class == 2 or (class == 4 and subclass ~= 0))
            item.slotName, item.subtype = slot, subtype
            item.typeText = slot or (subtype ~= "" and subtype) or itemType
            if slot and showSubtype and subtype ~= "" and subtype ~= slot then
                item.typeText = slot .. ", " .. subtype
            end
            item.icon = item.icon or icon
        end
    end
end

function addon.GetBossLootItem(id)
    local name, _, quality = ReadAPIResult(itemInfo, id)
    local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if not name then RequestItem(id) end
    local item = {itemId = id, name = name or ("Item #" .. id), icon = ReadAPIResult(itemIcon, id), cached = name ~= nil}
    DescribeItem(item)
    return item, color and color.hex and (color.hex .. item.name .. "|r") or item.name
end

function addon.GetFollowUps(questId)
    local query = questData.Quest
    if not query(questId, "name") then
        return {}
    end

    local list, seen = {}, {[questId] = true}
    local id = query(questId, "nextQuestInChain")
    while type(id) == "number" and id > 0 and not seen[id] do
        if addon.IsQuestSuggestionHidden(id) or not query(id, "name") then
            break
        end
        seen[id] = true
        list[#list + 1] = {id = id, text = addon.GetDatabaseQuestTitle(id, true)}
        id = query(id, "nextQuestInChain")
    end
    return list
end

local function ZoneName(id, quest)
    local header = ReadAPIResult(addon.GetCachedTrackerZone, id) or addon.GetTrackerDisplayField(quest, "zoneName")
    if not (issecretvalue and issecretvalue(header)) and type(header) == "string" and header ~= "" then
        return header
    end
    local zone = addon.GetTrackerDisplayField(quest, "zoneOrSort")
    if (issecretvalue and issecretvalue(zone)) or type(zone) ~= "number" then
        zone = ReadAPIResult(questData.Quest, id, "zoneOrSort")
    end
    local areaName = addon.GetQuestAreaName(zone)
    if areaName then return areaName end
    local mapId = ReadAPIResult(questData.GetQuestUiMapID, id)
    local map = mapId and ReadAPIResult(C_Map and C_Map.GetMapInfo, mapId)
    if type(map) == "table" and not (issecrettable and issecrettable(map)) then
        local name = map.name
        if not (issecretvalue and issecretvalue(name)) and type(name) == "string" and name ~= "" then return name end
    end
    if type(zone) == "number" and zone < 0 then
        local category = addon.foreverQuestCategories and addon.foreverQuestCategories[zone]
        if category then return ReadAPIResult(addon.TranslateQuestLabel, category) or category end
    end
end

local function PlainObjectiveText(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("%s+", " "):match("^ *(.-) *$"))
end

-- Capture the name in the client's own counter format, in either order.
-- Some locales use numbered placeholders or omit spaces between fields.
local function ObjectiveNamePattern(template)
    if type(template) ~= "string" then return end
    local pattern = template:gsub("%%%d+%$", "%%")
    if not pattern:find("%s", 1, true) or pattern:gsub("%%[sd]", ""):find("%", 1, true) then return end
    pattern = pattern:gsub("([%.%+%-%*%?%(%)%[%]%^%$])", "%%%1")
    pattern = pattern:gsub("%%d", "%%d+"):gsub("%%s%%d", "(.-)%%d")
    return (pattern:gsub("%%s", "(.+)"))
end

local objectiveNames = {
    monster = ObjectiveNamePattern(QUEST_MONSTERS_KILLED),
    item = ObjectiveNamePattern(QUEST_ITEMS_NEEDED),
    object = ObjectiveNamePattern(QUEST_OBJECTS_FOUND),
}

local function ObjectiveInstruction(text)
    local prefix, suffix = (OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION or ""):match("^(.-)%%s(.*)$")
    if prefix and #text >= #prefix + #suffix and text:sub(1, #prefix) == prefix
        and text:sub(#text - #suffix + 1) == suffix then
        return text:sub(#prefix + 1, #text - #suffix)
    end
    return text
end

local function ObjectiveReady(text, kind)
    if (issecretvalue and issecretvalue(text)) or type(text) ~= "string" then return false end
    if text == "" then return true end -- Permanent blank slots are skipped by the map loader.
    if (issecretvalue and issecretvalue(kind)) or type(kind) ~= "string" then return false end
    text = ObjectiveInstruction(text)
    -- Log instructions may legitimately include leading or trailing spaces.
    if kind ~= "log" and (text:byte(1) == 32 or text:byte(-1) == 32) then return false end
    if text:find("   ", 1, true) then return false end
    local pattern = objectiveNames[kind]
    if pattern then
        local name = text:match(pattern) or (kind == "monster" and text:match("^(.*)："))
            or text:match("^(.*):%s") or text:match("%s：(.*)$") or text:match("^(.*)：%s")
        if name then text = name end
    end
    return text:find("%S") ~= nil
end

local function HasObjectiveText(text, objectiveType)
    if (issecretvalue and issecretvalue(text)) or type(text) ~= "string" then return false end
    local plain = PlainObjectiveText(ObjectiveInstruction(text)):gsub("…", "")
    if not plain:find("[^%s%d/.:]") or plain:lower():match("^%d+%s*/%s*%d+%s+slain[%s.]*$") then return false end
    return not objectiveType or ObjectiveReady(text, objectiveType)
end

local function IsObjectiveTable(value)
    return not (issecretvalue and issecretvalue(value)) and type(value) == "table"
        and not (issecrettable and issecrettable(value))
end

-- Live membership decides whether to show player progress. The tracker's
-- existing display rows are optional when native text is incomplete.
local function DisplayQuest(id)
    local accepted = addon.IsQuestInLog(id, true)
    if not accepted then return nil, accepted end
    local quest = ReadAPIResult(addon.GetCachedTrackerQuest, id)
    if addon.GetTrackerDisplayField(quest, "Id") == id then return quest, true end
    return nil, true
end

function addon.ReadLoadedObjectives(id, forTurnIn)
    local ready = ReadAPIResult(HaveQuestData or questLog.HaveQuestData, id)
    -- Reading the rows also primes Blizzard's cache for unaccepted quests.
    local rows = ReadAPIResult(questLog.GetQuestObjectives, id)
    if ready ~= true or not IsObjectiveTable(rows) then return end
    local loaded, count, last = {}, 0, 0
    for index, row in pairs(rows) do
        if (issecretvalue and issecretvalue(index)) or type(index) ~= "number" or index < 1 or index % 1 ~= 0
            or not IsObjectiveTable(row) or (issecretvalue and issecretvalue(row.text)) then return end
        count = count + 1
        if index > last then last = index end
        if row.text ~= "" then
            -- The preview needs a visible name. Completion only needs a loaded row.
            if (issecretvalue and issecretvalue(row.type)) or not row.type then return end
            if forTurnIn then
                if not ObjectiveReady(row.text, row.type) then return end
            elseif not HasObjectiveText(row.text, row.type) then return end
            loaded[index] = row
        end
    end
    -- Preserve explicit blank slots. A missing slot is not proof of a blank.
    return loaded, count > 0, count == last and count or nil
end

function addon.ReadLocationObjectives(id)
    if not addon.IsQuestInLog(id) then return end
    -- A sequenced quest can reuse one native slot for different targets.
    if IsQuestSequenced and ReadAPIResult(IsQuestSequenced, id) ~= false then return end
    local rows, _, slots = addon.ReadLoadedObjectives(id)
    if not rows then return nil, nil, true end
    -- Some quests have only unlisted targets and no ordinary slots.
    if slots then return rows, slots end
end

function addon.GetLoadedMapObjectives(id)
    return (addon.ReadLoadedObjectives(id))
end

local function BlizzardQuestText(id)
    local index = ReadAPIResult(questLog.GetLogIndexForQuestID, id)
    local description, objectives
    if type(index) == "number" and index > 0 then
        -- Log indices can shift on acceptance, abandonment and category changes.
        local row = ReadAPIResult(questLog.GetInfo, index)
        if not IsObjectiveTable(row) or (issecretvalue and (issecretvalue(row.questID) or issecretvalue(row.isHeader)))
            or row.isHeader or row.questID ~= id then return end
        -- Either field can be restricted independently.
        if not GetQuestLogQuestText then return end
        local ok
        ok, description, objectives = pcall(GetQuestLogQuestText, index)
        if not ok then return end
        if issecretvalue and issecretvalue(description) then description = nil end
    elseif type(GetQuestID) == "function" and QuestFrame and QuestFrame:IsShown() and ReadAPIResult(GetQuestID) == id then
        description, objectives = ReadAPIResult(GetQuestText), ReadAPIResult(GetObjectiveText)
    end
    if issecretvalue and issecretvalue(objectives) then objectives = nil end
    description = type(description) == "string" and description:find("%S") and description or nil
    objectives = type(objectives) == "string" and objectives:find("%S") and objectives or nil
    return description, objectives
end

local function NativeObjectiveLines(id, quest, formatLine, colorMode)
    local native = ReadAPIResult(questLog.GetQuestObjectives, id)
    if not IsObjectiveTable(native) then return {} end
    local lines, allReadable = {}, true
    for _, objective in ipairs(native) do
        if not IsObjectiveTable(objective) then
            allReadable = false
        elseif (issecretvalue and issecretvalue(objective.text)) or objective.text ~= "" then
            -- The client leaves empty event slots in otherwise complete lists.
            local kind, finished = objective.type, objective.finished
            if issecretvalue and issecretvalue(kind) then kind, allReadable = nil, false end
            if (issecretvalue and issecretvalue(finished)) or type(finished) ~= "boolean" then finished = nil end
            -- Only a native confirmation can finish an event ahead of its own flag.
            if kind == "event" and finished == false then
                local _, confirmed = addon.GetQuestLogState(id, quest, true)
                if confirmed then finished = true end
            end
            if issecretvalue and (issecretvalue(objective.numRequired) or issecretvalue(objective.numFulfilled)) then
                allReadable = false
            elseif not finished and (type(objective.numRequired) == "number") ~= (type(objective.numFulfilled) == "number") then
                allReadable = false
            end
            if HasObjectiveText(objective.text, kind) then
                lines[#lines + 1] = formatLine(objective.text, finished, nil, objective, kind, colorMode)
            else
                allReadable = false
            end
            if type(kind) ~= "string" or type(finished) ~= "boolean" then allReadable = false end
        end
    end
    return lines, native, allReadable
end

-- Only replace an existing row if it is the synthetic delivery counter.
-- Keep ordinary objectives intact during a temporary gap in the live log.
local function IsDeliveryCounter(row)
    if not IsObjectiveTable(row) or (issecretvalue and (issecretvalue(row.NativeIndex)
        or issecretvalue(row.Type) or issecretvalue(row.Id) or issecretvalue(row.Completed)
        or issecretvalue(row.Collected) or issecretvalue(row.Needed))) then return false end
    return not row.NativeIndex and row.Type == "item" and row.Id and row.Completed == false
        and row.Collected == 0 and row.Needed == 1
end

local function DeliveryRows(id, rows, native)
    local cached = rows and next(rows) ~= nil
    if cached and (not IsDeliveryCounter(rows[1]) or next(rows, 1)) then return rows end
    local state, item = ReadAPIResult(addon.GetDeliveryState, id, native)
    if not cached and state ~= 0 then return rows end
    if not item then item = ReadAPIResult(questData.Quest, id, "sourceItemId") end
    if not item or (cached and rows[1].Id ~= item) then return rows end
    if state == 1 then return end
    local name = ReadAPIResult(questData.Item, item, "name")
    if not HasObjectiveText(name) then return rows end
    return {{Description = name .. ": 0/1", Type = "item", Id = item, Completed = false, Collected = 0, Needed = 1}}
end

-- A later stage can have fewer goals. Keep a longer cached list while any
-- of its steps are unfinished or the client is still loading quest data.
local function FinishedPreviousStage(id, rows)
    if ReadAPIResult(IsQuestSequenced, id) ~= true
        or ReadAPIResult(HaveQuestData or questLog.HaveQuestData, id) ~= true then return false end
    for _, row in ipairs(rows) do
        if not IsObjectiveTable(row) or (issecretvalue and issecretvalue(row.Completed))
            or row.Completed ~= true then return false end
    end
    return true
end

local function StoredObjectiveLines(id, formatLine, list)
    local stored = ReadAPIResult(questData.Quest, id, "objectivesText")
    if HasObjectiveText(stored) then
        list[1] = formatLine(stored, false)
    elseif IsObjectiveTable(stored) then
        for _, text in ipairs(stored) do
            if HasObjectiveText(text) then
                list[#list + 1] = formatLine(text, false)
            end
        end
    end
    local weekly = weeklyQuests[id]
    if #list == 0 and weekly then
        local _, dungeons = addon.GetDungeonCatalogue()
        local objectives = {}
        for area, objective in pairs(weekly.objectives or {}) do
            local dungeon = dungeons[area]
            objectives[#objectives + 1] = dungeon and (dungeon.name .. "  ·  " .. objective) or objective
        end
        table.sort(objectives)
        for _, objective in ipairs(objectives) do list[#list + 1] = formatLine(objective, false) end
    end
    return list
end

local function ObjectiveLines(id, quest, formatLine, preferNative, instructions, colorMode)
    local list = {}
    if not IsObjectiveTable(quest) then quest = nil end
    local rows = addon.GetTrackerDisplayField(quest, "Objectives")
    if not IsObjectiveTable(rows) then rows = nil end
    local nativeLines, native, allReadable
    if preferNative then
        nativeLines, native, allReadable = NativeObjectiveLines(id, quest, formatLine, colorMode)
        if allReadable and #nativeLines > 0 and (not rows or #nativeLines >= #rows or FinishedPreviousStage(id, rows)) then
            return nativeLines, native, "text"
        end
        rows = DeliveryRows(id, rows, native)
    end
    for _, objective in ipairs(rows or {}) do
        if IsObjectiveTable(objective) and not (issecretvalue and issecretvalue(objective.Type))
            and HasObjectiveText(objective.Description, objective.Type) then
            -- Keep readable labels aligned with their map targets even if completion is private.
            local completed = not (issecretvalue and issecretvalue(objective.Completed)) and objective.Completed == true
            local color = completed and colorCodes.completed or "|cfff2e8d5"
            list[#list + 1] = formatLine(color .. objective.Description .. "|r", completed, objective, nil, nil, colorMode)
        end
    end
    if #list > 0 then return list, rows, "Description" end

    if not preferNative then nativeLines, native = NativeObjectiveLines(id, quest, formatLine, colorMode) end
    if #nativeLines > 0 then return nativeLines, native, "text" end

    -- Deliveries can have instructions but no objective rows. The journal
    -- already read both text fields. Never substitute the quest story here.
    if preferNative and not weeklyQuests[id] then
        if instructions == nil then
            local _, text = BlizzardQuestText(id)
            instructions = text
        end
        if HasObjectiveText(instructions) then return {formatLine(instructions, false)} end
    end
    return StoredObjectiveLines(id, formatLine, list)
end

local missingObjectives = "No objective text available"

local function ObjectiveText(text)
    return text
end

local function RestoreMapObjectiveNames(id, lines, rows, textKey)
    local targets = ReadAPIResult(questData.GetObjectiveTargets, id)
    if not IsObjectiveTable(targets) or not IsObjectiveTable(rows) or #targets ~= #rows then return end

    local nameQuery = {monster = questData.Npc, item = questData.Item, object = questData.Object}
    local restored, readable = {}, 0
    for i = 1, #targets do
        local row, target = rows[i], targets[i]
        if not IsObjectiveTable(row) or not IsObjectiveTable(target) then return end
        local objectiveType = row.Type
        if issecretvalue and issecretvalue(objectiveType) then return end
        objectiveType = objectiveType or row.type
        if issecretvalue and (issecretvalue(objectiveType) or issecretvalue(row.NativeIndex)
            or issecretvalue(row.Id) or issecretvalue(row[textKey])) then return end
        if (row.NativeIndex and row.NativeIndex ~= i) or (objectiveType and objectiveType ~= target.Type) then return end
        if row.Id and target.Id and row.Id ~= target.Id then return end
        local name = ReadAPIResult(nameQuery[target.Type], target.Id, "name") or target.Text
        if not HasObjectiveText(name) then return end

        local text = row[textKey]
        if HasObjectiveText(text, objectiveType) then
            -- A visible target name confirms that the quest log and database use the same order.
            if not PlainObjectiveText(text):lower():find(name:lower(), 1, true) then return end
            readable = readable + 1
            if not lines[readable] then return end
            restored[i] = lines[readable]
        else
            local progress = type(text) == "string" and PlainObjectiveText(text):match("^(%d+%s*/%s*%d+)")
            restored[i] = progress and (progress .. " " .. name) or name
        end
    end
    if readable == #lines then return restored end
end

local function CompletedObjective(text)
    return colorCodes.completed .. text .. "|r"
end

local function JournalObjective(text, completed, _, native, _, chain)
    if not native then return text end
    -- A ready quest can still have an unfinished optional event.
    if completed and (native.finished or ObjectiveInstruction(text) == text) then return CompletedObjective(text) end
    return chain and text or ("|cfff2e8d5" .. text .. "|r")
end

local function TurnedInObjectives(id, override)
    local list = StoredObjectiveLines(id, ObjectiveText, {})
    if #list == 0 then
        local entry = addon.foreverDungeonQuestOverrides and addon.foreverDungeonQuestOverrides[id]
        list[1] = override or (entry and entry.objective)
    end
    if #list == 0 then
        -- WoW can return fresh 0/N counters after hand-in. Use only labels
        -- when the database has no written instructions for this quest.
        local rows = ReadAPIResult(questLog.GetQuestObjectives, id)
        for _, row in ipairs(IsObjectiveTable(rows) and rows or {}) do
            local text = addon.GetTrackerDisplayField(row, "text")
            if HasObjectiveText(text) then
                local label = ReadAPIResult(addon.SplitObjectiveCounter, text) or text
                if not label:find("%d+%s*/%s*%d+") then list[#list + 1] = label end
            end
        end
    end
    return list
end

local function DetailObjectiveLines(id, quest, accepted, credit, override, instructions, chain)
    local list = credit and TurnedInObjectives(id, override)
    if not list then
        local rows
        list, rows = ObjectiveLines(id, quest, JournalObjective, accepted, instructions, chain)
        -- Actual counters have their own completion flags. For instructions
        -- alone, require a confirmed turn-in or a verified delivery item.
        if rows then return list end
        if #list == 0 then list[1] = override or (HasObjectiveText(instructions) and instructions or nil) end
        if not accepted or #list == 0 or addon.GetQuestLogState(id) ~= 1 then return list end
    end
    for i, text in ipairs(list) do
        if ObjectiveInstruction(text) == text then list[i] = CompletedObjective(text) end
    end
    return list
end

local function Objectives(id, quest, override, instructions, credit)
    local accepted = not credit and (quest ~= nil or addon.IsQuestInLog(id, true))
    local list = DetailObjectiveLines(id, quest, accepted, credit, override, not override and instructions or false)
    if #list > 0 then return table.concat(list, "\n") end
    if not credit then return missingObjectives end
end

function addon.GetChainTrackerObjectives(id, includeUnlogged, stepName)
    local quest, accepted = DisplayQuest(id)
    if not (accepted or includeUnlogged) then return end

    local credit = accepted == false and addon.GetTurnedInQuestID and addon.GetTurnedInQuestID(id)
    local objectives = DetailObjectiveLines(id, quest, accepted, credit, nil, nil, true)
    if #objectives == 0 and not credit then return missingObjectives end
    local title = stepName and PlainObjectiveText(stepName)
    local visible = {}
    for _, text in ipairs(objectives) do
        if not title or PlainObjectiveText(text) ~= title then visible[#visible + 1] = text end
    end
    if #visible > 0 then return (table.concat(visible, "\n"):gsub("\n%s*\n", "\n")) end
end

local function PublicObjectiveCount(value)
    if type(value) == "number" and not (issecretvalue and issecretvalue(value)) then return value end
end

-- Supply only real objective rows to the party view, never the quest story
-- or generic delivery instructions. Keep the shared tracker rows untouched.
local function JournalPartyObjective(text, _, cached, native)
    local done, required
    if native then
        done, required = PublicObjectiveCount(native.numFulfilled), PublicObjectiveCount(native.numRequired)
    elseif cached then
        text = cached.Description
        done, required = PublicObjectiveCount(cached.Collected), PublicObjectiveCount(cached.Needed)
    end
    if done and required and required > 0 then return {text = text, fulfilled = done, required = required} end
    return {text = text}
end

local function JournalPartyObjectives(id, quest)
    local lines, rows, source = ObjectiveLines(id, quest, JournalPartyObjective, true, false)
    if rows then return lines, source == "text" end
end

local counterTypes = {monster = true, item = true, object = true, reputation = true, killcredit = true, spell = true}

-- The tracker, map and party views share the same 254-step palette.
local function ObjectiveColor(completed, amount, mode)
    if mode == nil then mode = addon.QuestieDisplayOptions.trackerColorObjectives end
    if not mode or mode == "minimal" or mode == "white" then return "|cFFEEEEEE" end
    if mode == "whiteAndGreen" then return completed and "|cFF28ff28" or "|cFFededed" end
    local r, g, b
    if mode == "whiteToGreen" then
        r, g = 0.937 - amount / 1.282, 0.937 + amount / 15.873
        b = r
    elseif amount <= 0.5 then
        r, g, b = 1, 2 * amount, 0
    else
        r, g, b = 1.843 - amount / 0.593, 1, (2 * amount - 1) * 0.157
    end
    return ("|cFF%02x%02x%02x"):format(r * 254, g * 254, b * 254)
end

-- Tooltip colors follow the displayed counts, even when the quest has
-- another requirement before it can be marked complete.
function addon.GetObjectiveCountColor(done, total)
    done, total = PublicObjectiveCount(done), PublicObjectiveCount(total)
    if not done or not total or total <= 0 then return "|cFFededed" end
    return ObjectiveColor(done == total, math.max(0, math.min(1, done / total)))
end

local function TrackerObjective(text, completed, objective, native, kind, colorMode)
    if issecretvalue and issecretvalue(completed) then completed = false end
    local collected, needed
    if native then
        collected, needed = PublicObjectiveCount(native.numFulfilled), PublicObjectiveCount(native.numRequired)
    elseif objective then
        collected, needed = PublicObjectiveCount(objective.Collected), PublicObjectiveCount(objective.Needed)
        kind = objective.Type
    end
    -- Some unfinished actions report 1/1. Only the completion flag earns full credit.
    local progress = completed and 1 or 0
    if not completed and needed and needed > 0 and collected and collected < needed then
        progress = math.max(0, collected / needed)
    end
    if objective or native then
        -- Events and unknown types change color only on confirmed completion.
        local amount = (completed or counterTypes[kind]) and progress or 0
        text = ObjectiveColor(completed, amount, colorMode) .. (objective and objective.Description or text)
    end
    return {text = text, completed = not not completed, progress = progress}
end

function addon.GetFieldQuestObjectives(id, quest, colorMode)
    if not IsObjectiveTable(quest) then
        local accepted
        quest, accepted = DisplayQuest(id)
        if not accepted then return end
    end
    -- Native progress can advance before Questie refreshes its cached objective rows.
    return ObjectiveLines(id, quest, TrackerObjective, true, nil, colorMode)
end

local function RewardItemCount(api, id)
    return tonumber((ReadAPIResult(api, id))) or 0
end

local function RewardValue(value)
    if not (issecretvalue and issecretvalue(value)) then return value end
    return nil
end

local function RewardTable(value)
    if type(RewardValue(value)) == "table" and not (issecrettable and issecrettable(value)) then return value end
end

local function RewardItemInfo(api, slot, id)
    if not api then return end
    local ok, name, icon, amount, quality, _, itemId = pcall(api, slot, id)
    if ok then
        return RewardValue(name), RewardValue(icon), RewardValue(amount), RewardValue(quality), RewardValue(itemId)
    end
end

local function ItemRewards(kind, countAPI, infoAPI, id, slots)
    local items = {}
    local count = RewardItemCount(countAPI, id)
    -- Quest data can be ready before the individual item slots. Keep readable
    -- slots through temporary gaps while these same quest details are open.
    if slots then
        if count == 0 then count = slots.count or 0 end
        slots.count = count
    end
    for i = 1, count do
        local name, icon, amount, quality, itemId = RewardItemInfo(infoAPI, i, id)
        itemId = type(itemId) == "number" and itemId > 0 and itemId or nil
        local item = slots and slots[i]
        if item and itemId then
            -- A partial refresh can still resolve the name by ID. Merge the
            -- other fields only when the slot still contains the same item.
            if itemId == item.itemId then
                icon, amount, quality = icon or item.icon, amount or item.amount, quality or item.quality
            else
                item = nil
            end
        end
        if (not name or name == "") and itemId then
            name = ReadAPIResult(C_Item and C_Item.GetItemNameByID, itemId)
            if not name or name == "" then
                if slots then RequestItem(itemId) end
                if not item then name = "Item #" .. itemId end
            end
        end
        if type(name) == "string" and name ~= "" then
            local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
            if color and color.hex then
                name = color.hex .. name .. "|r"
            end
            if type(amount) == "number" and amount > 1 then
                name = name .. "   ×" .. amount
            end
            item = {name = name, icon = icon, itemId = itemId, slot = i, kind = kind, amount = amount, quality = quality}
            if slots then slots[i] = item end
        end
        if item then items[#items + 1] = item end
    end
    return items, count
end

-- Temporary reward buffs are unavailable in Forever combat and instances.
-- Share the aura scan across the forecasts and tooltips drawn in one frame.
local auraTime, auraXP, auraRep
local function RewardBuffs()
    if not InCombatLockdown or not IsInInstance or InCombatLockdown() or IsInInstance()
        or (C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret()) then return 0, 0 end
    local now = GetTime and GetTime()
    if now and now == auraTime then return auraXP, auraRep end
    local xp, rep = 0, 0
    for i = 1, 40 do
        local spell, stacks
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            local aura = RewardTable(C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL"))
            if not aura then break end
            spell, stacks = RewardValue(aura.spellId), RewardValue(aura.applications)
        elseif UnitAura then
            local _, _, count, _, _, _, _, _, _, id = UnitAura("player", i, "HELPFUL")
            spell, stacks = RewardValue(id), RewardValue(count)
        end
        if not spell then break end
        if spell == 46668 or spell == 95987 or spell == 24705 then
            xp, rep = xp + 0.1, rep + 0.1
        elseif spell == 377749 then
            xp = xp + 0.5
        elseif spell == 429959 and type(stacks) == "number" then
            xp = xp + 0.01 * stacks
        end
    end
    auraTime, auraXP, auraRep = now, xp, rep
    return xp, rep
end

local function EstimatedQuestXP(id)
    local level, base = ReadAPIResult(questData.GetQuestXP, id)
    if type(level) ~= "number" or level <= 0 or type(RewardValue(base)) ~= "number" or base <= 0 then return end
    local player = ReadAPIResult(UnitLevel, "player")
    local maximum = ReadAPIResult(GetMaxPlayerLevel)
    if type(player) ~= "number" or player <= 0 or type(maximum) ~= "number" or player >= maximum then return end

    -- Forever's level penalty bottoms out at half XP. Round to the reward
    -- bracket before applying buffs, including the integer midpoint for 25.
    local tenths = math.max(5, math.min(10, 20 + 2 * (level - player)))
    local scaled = base * tenths / 10
    local step = scaled <= 100 and 5 or scaled <= 500 and 10 or scaled <= 1000 and 25 or 50
    local rounded = step * math.floor((scaled + math.floor(step / 2)) / step)
    return math.floor(rounded * (1 + (ReadAPIResult(RewardBuffs) or 0)))
end

function addon.GetQuestRewardXP(id, loaded)
    loaded = RewardValue(loaded)
    if loaded == nil then loaded = ReadAPIResult(rewardDataAvailable, id) == true end
    local xp = ReadAPIResult(GetQuestLogRewardXP, id)
    local needsData = not loaded and (xp == nil or xp == 0)
    local estimated
    if needsData or xp == nil then
        xp = EstimatedQuestXP(id)
        estimated = true
    end
    if type(xp) == "number" and xp > 0 then return xp, estimated, needsData end
    return 0, false, needsData
end

function addon.GetQuestRewardXPText(id, loaded)
    local xp, estimated = addon.GetQuestRewardXP(id, loaded)
    if xp > 0 then
        return (BreakUpLargeNumbers and BreakUpLargeNumbers(xp) or tostring(xp))
            .. (estimated and " XP (estimate)" or " XP")
    end
end

local function Rewards(id, loaded, slots)
    local fixed, fixedCount = ItemRewards("reward", GetNumQuestLogRewards, GetQuestLogRewardInfo, id, slots and slots.fixed)
    local choices, choiceCount = ItemRewards("choice", GetNumQuestLogChoices, GetQuestLogChoiceInfo, id, slots and slots.choices)
    if slots then slots.missing = #fixed < fixedCount or #choices < choiceCount end
    local currencyAPI = (C_QuestInfoSystem and C_QuestInfoSystem.GetQuestRewardCurrencies) or questLog.GetQuestRewardCurrencies
    local currencies = RewardTable(ReadAPIResult(currencyAPI, id))
    for _, row in ipairs(currencies or {}) do
        local currency = RewardTable(row)
        local name = currency and RewardValue(currency.name)
        local amount = currency and RewardValue(currency.totalRewardAmount)
        if type(name) == "string" and name ~= "" and type(amount) == "number" then
            fixed[#fixed + 1] = {name = name .. "   ×" .. amount, icon = RewardValue(currency.texture)}
            fixedCount = fixedCount + 1
        end
    end
    local xpText = addon.GetQuestRewardXPText(id, loaded)
    local money = ReadAPIResult(GetQuestLogRewardMoney, id)
    local summary = {}
    if xpText then summary[#summary + 1] = xpText end
    if type(money) == "number" and money > 0 and coinText then
        summary[#summary + 1] = coinText(money)
    end
    return summary, fixed, choices, fixedCount, choiceCount
end

local function LoadedMapObjectiveLines(rows)
    if not IsObjectiveTable(rows) then return end
    local indices = {}
    for index, row in pairs(rows) do
        if IsObjectiveTable(row) and not (issecretvalue and issecretvalue(row.type))
            and HasObjectiveText(row.text, row.type) then indices[#indices + 1] = index end
    end
    if #indices == 0 then return end
    table.sort(indices)
    local lines = {}
    for _, index in ipairs(indices) do lines[#lines + 1] = rows[index].text end
    return lines
end

function addon.GetMapQuestPreview(id, waypoint, loadedObjectives)
    local quest, accepted = DisplayQuest(id)
    local map = waypoint and C_Map and ReadAPIResult(C_Map.GetMapInfo, waypoint.mapID)
    local weekly = weeklyQuests[id]
    local zoneName = (type(map) == "table" and map.name) or ZoneName(id, quest) or (weekly and "Booty Bay")
    local override = addon.foreverDungeonQuestOverrides[id]
    local minimum = addon.GetQuestMinimumLevel(id)
    local questType = ReadAPIResult(addon.GetMapQuestTag, id)
    local facts = {}
    if zoneName and zoneName ~= "" then facts[#facts + 1] = zoneName end
    if weekly then facts[#facts + 1] = "Weekly"
    elseif addon.IsRepeatableQuest(id) then facts[#facts + 1] = "Repeatable" end
    if not (issecretvalue and issecretvalue(questType)) and type(questType) == "string" and questType ~= "" then
        facts[#facts + 1] = questType
    end
    if type(minimum) == "number" and minimum > 0 then facts[#facts + 1] = "Requires level " .. minimum end

    local objectives = LoadedMapObjectiveLines(loadedObjectives)
    if not objectives then
        local rows, textKey
        objectives, rows, textKey = ObjectiveLines(id, quest, ObjectiveText, accepted)
        if rows and #objectives < #rows then
            objectives = RestoreMapObjectiveNames(id, objectives, rows, textKey) or objectives
        end
    end
    if #objectives == 0 and override and override.objectiveNote then objectives[1] = override.objectiveNote end
    local loaded = ReadAPIResult(rewardDataAvailable, id) == true
    -- WoW can report every slot before it supplies any of the item names.
    local rewards, fixed, choices, fixedCount, choiceCount = Rewards(id, loaded)
    if fixed[1] then
        rewards[#rewards + 1] = fixed[1].name
        if fixedCount > 1 then rewards[#rewards + 1] = ("+%d more"):format(fixedCount - 1) end
    elseif fixedCount > 0 then
        rewards[#rewards + 1] = fixedCount == 1 and "1 guaranteed reward" or ("%d guaranteed rewards"):format(fixedCount)
    end
    if choiceCount == 1 then
        rewards[#rewards + 1] = choices[1] and choices[1].name or "1 reward choice"
    elseif choiceCount > 1 then
        rewards[#rewards + 1] = ("Choose 1 of %d rewards"):format(choiceCount)
    end
    return table.concat(facts, "  ·  "), table.concat(objectives, "\n"), table.concat(rewards, "  ·  "), not loaded
end

addon.QuestPanelWidth = 404
addon.JournalTitleFont = QuestFont_Huge and "QuestFont_Huge" or "GameFontNormalLarge"

local journalTitles = {
    questLog = "Quest Log",
    dungeons = "Dungeon Overview",
    questChains = "Quest Chains",
    settings = "Addon Settings",
}
addon.JournalTitles = journalTitles

local symbolSheet = "Interface\\AddOns\\" .. addonName .. "\\Media\\JournalSymbols.tga"
-- One 32px cell per small icon, in row order. Both textures and inline
-- tooltip markup use these coordinates.
local symbolSize, sheetWidth, sheetHeight = 32, 128, 256
local symbols = {}
for index, key in ipairs({
    "available", "ready", "active", "completed",
    "locked", "dungeon", "chain", "boss",
    "journal", "restore", "focus", "watch",
    "conceal", "weekly", "waypoint", "turnIn",
    "note", "send", "share", "abandon",
    "reputation", "nextQuest", "breadcrumb", "party",
}) do
    local offset = (index - 1) * symbolSize
    symbols[key] = {x = offset % sheetWidth, y = math.floor(offset / sheetWidth) * symbolSize}
end

-- The 64px boss portrait occupies the left half of the last two rows.
local repeatMarkers = {
    [symbols.available] = {x = 64, y = 192},
    [symbols.active] = {x = 96, y = 192},
    [symbols.ready] = {x = 64, y = 224},
}
local function MarkerStyle(symbol, id)
    if not id or not repeatMarkers[symbol] then return symbol end
    local kind = addon.GetQuestDisplayType(id)
    if kind == "Event" then return symbol, 90, 255, 65 end
    if kind == "PvP" then return symbol, 255, 115, 90 end
    if kind == "Repeatable" or kind == "Weekly" then return repeatMarkers[symbol] end
    return symbol
end

local function SymbolMarkup(symbol, size, id)
    local r, g, b
    symbol, r, g, b = MarkerStyle(symbol, id)
    local tint = r and (":%d:%d:%d"):format(r, g, b) or ""
    return ("|T%s:%d:%d:0:0:%d:%d:%d:%d:%d:%d%s|t"):format(symbolSheet, size, size, sheetWidth, sheetHeight,
        symbol.x, symbol.x + symbolSize, symbol.y, symbol.y + symbolSize, tint)
end

function addon.JournalIconMarkup(key, size, id)
    return SymbolMarkup(symbols[key], size, id)
end

function addon.SnapJournalTexture(texture)
    if texture.SetSnapToPixelGrid then texture:SetSnapToPixelGrid(true) end
    if texture.SetTexelSnappingBias then texture:SetTexelSnappingBias(0) end
end

function addon.CreateQuestSectionDivider(parent, width)
    local rule = parent:CreateTexture(nil, "ARTWORK")
    rule:SetSize(width, 1)
    rule:SetColorTexture(1, 1, 1)
    rule:SetGradient("HORIZONTAL", CreateColor(0.69, 0.47, 0.25, 0.56), CreateColor(0.69, 0.47, 0.25, 0.12))
    addon.SnapJournalTexture(rule)
    return rule
end

function addon.SetJournalIconTexture(texture, icon, id)
    local r, g, b
    icon, r, g, b = MarkerStyle(icon, id)
    if type(icon) == "table" then
        texture:SetTexture(symbolSheet)
        texture:SetTexCoord(icon.x / sheetWidth, (icon.x + symbolSize) / sheetWidth,
            icon.y / sheetHeight, (icon.y + symbolSize) / sheetHeight)
    else
        texture:SetTexture(icon or 134400)
        texture:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    end
    -- Rows are recycled across quests, rewards and defeated bosses.
    texture:SetDesaturated(false)
    if r then texture:SetVertexColor(r / 255, g / 255, b / 255)
    else texture:SetVertexColor(1, 1, 1) end
end

function addon.GetJournalIcon(key)
    return symbols[key] or symbols.note
end

function addon.StyleJournalChoice(row)
    local background = row:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    addon.CreateJournalSelection(row, background)
    if row.usesJournalCard then return end
    background:Hide()
    local rule = row:CreateTexture(nil, "BACKGROUND")
    rule:SetPoint("BOTTOMLEFT", 5, 0)
    rule:SetPoint("BOTTOMRIGHT", -5, 0)
    rule:SetHeight(1)
    rule:SetColorTexture(0.82, 0.62, 0.36, 0.22)
end

function addon.StyleQuestPanel(frame, headerHeight, footerHeight)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14,
        insets = {left = 3, right = 3, top = 3, bottom = 3},
    })
    frame:SetBackdropColor(0.065, 0.047, 0.03, 0.96)
    frame:SetBackdropBorderColor(0.62, 0.43, 0.24, 0.95)

    local header = frame:CreateTexture(nil, "BORDER")
    header:SetPoint("TOPLEFT", 4, -4)
    header:SetPoint("TOPRIGHT", -4, -4)
    header:SetHeight(headerHeight)
    header:SetColorTexture(1, 1, 1)
    header:SetGradient("VERTICAL", CreateColor(0.14, 0.09, 0.05, 0), CreateColor(0.24, 0.16, 0.09, 0.78))

    if not footerHeight then return end
    local footerRule = frame:CreateTexture(nil, "BORDER")
    footerRule:SetPoint("BOTTOMLEFT", 17, footerHeight)
    footerRule:SetPoint("BOTTOMRIGHT", -17, footerHeight)
    footerRule:SetHeight(1)
    footerRule:SetColorTexture(0.65, 0.48, 0.26, 0.42)
    return footerRule
end

function addon.CreateQuestPanelCloseButton(frame, onClick)
    local button = addon.CreateFrame("Button", "PanelCloseButton", frame, "UIPanelCloseButton")
    button:SetSize(22, 22)
    button:SetPoint("TOPRIGHT", -3, -2)
    button:SetScript("OnClick", onClick)
end

local function CreateBossPortraitBorder(anchor)
    local parent = anchor:GetParent()
    local edge = parent:CreateTexture(nil, "ARTWORK", nil, -2)
    edge:SetPoint("TOPLEFT", anchor, "TOPLEFT", -1, 1)
    edge:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 1, -1)
    edge:SetColorTexture(0.57, 0.40, 0.24, 0.95)
    addon.SnapJournalTexture(edge)
    local backing = parent:CreateTexture(nil, "ARTWORK", nil, -1)
    backing:SetAllPoints(anchor)
    backing:SetColorTexture(0.08, 0.055, 0.034, 1)
    edge:Hide()
    backing:Hide()
    return function(shown)
        edge:SetShown(shown)
        backing:SetShown(shown)
    end
end

local card = addon.CreateFrame("Frame", "QuestDetails", UIParent, "BackdropTemplate")
local journalMinHeight = 368
local detailTop, detailBottom, detailContentWidth = 87, 65, 351
local dungeonListTop, dungeonListHeight = 49, 500
local dungeonSummaryTop, dungeonFactsHeight = 42, 52
local dungeonBannerHeight, dungeonBannerGap = 120, 6
local dungeonThumbnailWidth, dungeonThumbnailHeight = 76, 40
local listHeight = addon.JournalRowSizes
local dungeonQuestHeight, dungeonOverviewHeight = 560, 680
local sectionGap = 13
addon.QuestDetails = card
card:SetSize(addon.QuestPanelWidth, journalMinHeight)
card:SetFrameStrata("FULLSCREEN_DIALOG")
card:SetClampedToScreen(true)
card:SetMovable(true)
card:EnableMouse(true)
local detailRule = addon.StyleQuestPanel(card, 82, 60)
local detailFooter = addon.CreateJournalFooter(card, detailRule)
card:Hide()

local nameText = card:CreateFontString(nil, "OVERLAY", addon.JournalTitleFont)
nameText:SetPoint("TOPLEFT", 20, -16)
nameText:SetPoint("TOPRIGHT", -34, -16)
nameText:SetJustifyH("LEFT")
nameText:SetMaxLines(2)
nameText:SetTextColor(unpack(colors.heading))
local questLogSummary = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
questLogSummary:SetPoint("RIGHT", nameText, "RIGHT", -2, 0)
questLogSummary:SetJustifyH("RIGHT")
questLogSummary:SetTextColor(unpack(colors.secondary))
questLogSummary:Hide()
local questLogStrip = addon.CreateFrame("Frame", "QuestLogStrip", card)
questLogStrip:SetPoint("TOPLEFT", 20, -44)
questLogStrip:SetSize(detailContentWidth, 31)
questLogStrip:Hide()
addon.CreateQuestSectionDivider(questLogStrip, detailContentWidth):SetPoint("TOPLEFT")
addon.CreateQuestSectionDivider(questLogStrip, detailContentWidth):SetPoint("BOTTOMLEFT")
questLogStrip.status = questLogStrip:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
questLogStrip.status:SetPoint("LEFT")
questLogStrip.status:SetTextColor(unpack(colors.secondary))
questLogStrip.hiddenCount = questLogStrip:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
questLogStrip.hiddenCount:SetPoint("RIGHT")
questLogStrip.hiddenCount:SetTextColor(unpack(colors.muted))
local bossHeaderPortrait = card:CreateTexture(nil, "ARTWORK")
bossHeaderPortrait:SetPoint("CENTER", card, "TOPRIGHT", -62, -57)
bossHeaderPortrait:SetSize(56, 56)
addon.SnapJournalTexture(bossHeaderPortrait)
-- Keep the 64px fallback for this larger portrait below the six icon rows.
bossHeaderPortrait:SetTexture(symbolSheet)
bossHeaderPortrait:SetTexCoord(0, 64 / sheetWidth, 192 / sheetHeight, 1)
bossHeaderPortrait:Hide()
local showBossHeaderBorder = CreateBossPortraitBorder(bossHeaderPortrait)
local zone = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
zone:SetPoint("TOPLEFT", 20, -58)
zone:SetWidth(238)
zone:SetJustifyH("LEFT")
zone:SetMaxLines(1)
zone:SetTextColor(unpack(colors.secondary))
local bossMeta = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
bossMeta:SetPoint("TOPLEFT", 20, -64)
bossMeta:SetPoint("TOPRIGHT", -103, -64)
bossMeta:SetJustifyH("LEFT")
bossMeta:SetSpacing(3)
local bossRule = card:CreateTexture(nil, "ARTWORK")
bossRule:SetPoint("TOPLEFT", 20, -98)
bossRule:SetPoint("TOPRIGHT", -33, -98)
bossRule:SetHeight(1)
bossRule:SetColorTexture(0.65, 0.48, 0.26, 0.42)

local dungeonSummary = addon.CreateFrame("Frame", "DungeonSummary", card)
dungeonSummary:SetPoint("TOPLEFT", 20, -dungeonSummaryTop)
dungeonSummary:SetSize(detailContentWidth, dungeonFactsHeight)
dungeonSummary:Hide()
local function CreateDungeonFact(x, y, width, align, color)
    local value = dungeonSummary:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    value:SetPoint("TOPLEFT", x, y)
    value:SetWidth(width)
    value:SetJustifyH(align)
    value:SetTextColor(unpack(color))
    value:SetMaxLines(1)
    return value
end
local dungeonLevels = dungeonSummary:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
dungeonLevels:SetPoint("TOPRIGHT", card, "TOPRIGHT", -34, -20)
local dungeonZone = CreateDungeonFact(0, 0, 235, "LEFT", colors.secondary)
local dungeonEncounters = CreateDungeonFact(239, 0, 112, "RIGHT", colors.secondary)
local dungeonQuestCount = CreateDungeonFact(0, -29, 216, "LEFT", colors.questTitle)
local dungeonFilterCount = CreateDungeonFact(220, -30, 131, "RIGHT", colors.active)
addon.CreateQuestSectionDivider(dungeonSummary, detailContentWidth):SetPoint("TOPLEFT", 0, -21)
addon.CreateQuestSectionDivider(dungeonSummary, detailContentWidth):SetPoint("TOPLEFT", 0, -dungeonFactsHeight)

addon.CreateQuestPanelCloseButton(card, function() card:Close() end)
local dragHeader = addon.CreateFrame("Frame", "QuestDetailsDragHeader", card)
dragHeader:SetPoint("TOPLEFT", 4, -4)
dragHeader:SetPoint("TOPRIGHT", -28, -4)
dragHeader:SetHeight(37)
addon.EnableJournalBack(dragHeader)
dragHeader:RegisterForDrag("LeftButton")
dragHeader:Hide()

local journalMargin = 12

local function GetJournalScreenHeight(frame)
    return UIParent:GetHeight() * UIParent:GetEffectiveScale() / frame:GetEffectiveScale()
end

function addon.GetJournalTopInset(frame, preferredInset)
    local lastInset = GetJournalScreenHeight(frame) - frame:GetHeight() - journalMargin
    return math.max(journalMargin, math.min(preferredInset, lastInset))
end

function addon.IsJournalPosition(position)
    return type(position) == "table" and type(position.x) == "number" and type(position.y) == "number"
        and position.x >= 0 and position.x <= 1 and position.y >= 0 and position.y <= 1
end

local function WindowPositionKey(card)
    return card.dungeonBrowser and "dungeonPanelPosition" or "questPanelPosition"
end

local function DetailAnchor(self)
    local settings = QuestieControllerDetailsSettings
    local position = not self.anchorToPreview and not self.movePreview
        and type(settings) == "table" and settings[WindowPositionKey(self)]
    if addon.IsJournalPosition(position) then
        return position, position.y * GetJournalScreenHeight(self)
    end
    local top, screenTop = self.preview and self.preview:GetTop(), UIParent:GetTop()
    if top and screenTop then
        return nil, (screenTop * UIParent:GetEffectiveScale() - top * self.preview:GetEffectiveScale())
            / self:GetEffectiveScale()
    end
    return nil, journalMargin
end

function card:UpdatePosition()
    if not self.preview or self.draggingWindow then return end
    local position, inset = DetailAnchor(self)
    -- Keep the preferred top until the bottom would leave the screen.
    local top = addon.GetJournalTopInset(self, inset)
    self:ClearAllPoints()
    if position then
        self:SetPoint("TOPLEFT", UIParent, "TOPLEFT",
            position.x * UIParent:GetWidth() * UIParent:GetEffectiveScale() / self:GetEffectiveScale(), -top)
    else
        self:SetPoint("TOPLEFT", self.preview, "TOPLEFT", 0, inset - top)
    end
end

local function FinishWindowDrag(self)
    if not self.draggingWindow then return end
    self.draggingWindow = nil
    self:StopMovingOrSizing()
    self:SetUserPlaced(false)
    local left, top = self:GetLeft(), self:GetTop()
    local rootLeft, rootTop = UIParent:GetLeft(), UIParent:GetTop()
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    if not (left and top and rootLeft and rootTop and width > 0 and height > 0) then return end
    local scale = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local position = {
        x = math.max(0, math.min(1, (left * scale - rootLeft) / width)),
        y = math.max(0, math.min(1, (rootTop - top * scale) / height)),
    }
    if self.movePreview then
        self.movePreview(position)
    else
        if type(QuestieControllerDetailsSettings) ~= "table" then QuestieControllerDetailsSettings = {} end
        QuestieControllerDetailsSettings[WindowPositionKey(self)] = position
    end
    self:UpdatePosition()
end

dragHeader:SetScript("OnDragStart", function()
    card.draggingWindow = true
    card:StartMoving()
end)
dragHeader:SetScript("OnDragStop", function()
    FinishWindowDrag(card)
    card:Refresh()
end)

function card:ResetPosition()
    FinishWindowDrag(self)
    local settings = QuestieControllerDetailsSettings
    if type(settings) == "table" then
        settings.dungeonPanelPosition, settings.questPanelPosition = nil, nil
    end
    self:Refresh()
end

local function CreateDetailScroll(parent)
    if ScrollUtil and ScrollUtil.InitScrollFrameWithScrollBar then
        local ok, bar = pcall(addon.CreateFrame, "EventFrame", "QuestDetailsScrollBar", parent, "MinimalScrollBar")
        if ok and bar then
            -- ScrollFrameTemplate adds its own scrollbar on some clients.
            local frame = addon.CreateFrame("ScrollFrame", "QuestDetailsScroll", parent)
            bar:SetPoint("TOPLEFT", frame, "TOPRIGHT", 8, -2)
            bar:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", 8, 2)
            if pcall(ScrollUtil.InitScrollFrameWithScrollBar, frame, bar) then
                addon.EnableJournalBack(frame)
                frame:EnableMouseWheel(true)
                if frame.SetPanExtent then frame:SetPanExtent(36) end
                bar:Hide()
                frame:HookScript("OnScrollRangeChanged", function(_, _, height)
                    bar:SetShown(frame:IsShown() and height > 0)
                end)
                return frame, bar
            end
            frame:Hide()
            bar:Hide()
        end
    end
    local frame = addon.CreateFrame("ScrollFrame", "QuestDetailsLegacyScroll", parent, "UIPanelScrollFrameTemplate")
    addon.EnableJournalBack(frame)
    return frame
end

local scroll, scrollBar = CreateDetailScroll(card)
scroll:SetPoint("TOPLEFT", 20, -detailTop)
scroll:SetPoint("BOTTOMRIGHT", -33, detailBottom)
local lootScrollSpeed = 540
local lootScroll = addon.CreateFrame("Frame", "QuestLootScroll", card)
lootScroll:Hide()
local content = addon.CreateFrame("Frame", "QuestDetailsContent", scroll)
content:SetSize(detailContentWidth, 1)
scroll:SetScrollChild(content)
local dungeonBanner = addon.CreateDungeonArtwork(content, detailContentWidth, dungeonBannerHeight)
dungeonBanner:SetPoint("TOPLEFT", 0, 0)

local reputationBlock
local function ReputationStandingText(progress)
    if not progress.target then return progress.standing end
    local requirement = progress.target .. " required"
    if progress.standing and progress.standing ~= progress.target then
        return progress.standing .. " · " .. requirement
    end
    return requirement
end

local function AddReputationProgress(rowOffset, progress)
    if not reputationBlock then
        local block = addon.CreateFrame("Frame", "QuestReputation", content)
        local width, barWidth = detailContentWidth, 160
        block:SetWidth(width)

        local bar = addon.CreateFrame("Frame", "QuestReputationBar", block, "ColoredProgressBarTemplate")
        bar:SetPoint("TOPRIGHT")
        bar:SetSize(barWidth, 29)
        block.bar = bar

        local faction = block:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        faction:SetPoint("TOPLEFT", 0, -3)
        faction:SetWidth(width - barWidth - 12)
        faction:SetJustifyH("LEFT")
        block.faction = faction

        local standing = block:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        standing:SetPoint("TOPLEFT", faction, "BOTTOMLEFT", 0, -4)
        standing:SetWidth(faction:GetWidth())
        standing:SetJustifyH("LEFT")
        standing:SetTextColor(unpack(colors.secondary))
        block.standing = standing

        reputationBlock = block
    end

    local block = reputationBlock
    block:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -rowOffset)
    block.faction:SetText(progress.name)
    block.standing:SetText(ReputationStandingText(progress))
    local reactionColor = FACTION_BAR_COLORS and FACTION_BAR_COLORS[progress.reaction]
    if reactionColor then
        block.bar.Fill:SetVertexColor(reactionColor:GetRGB())
    else
        block.bar.Fill:SetVertexColor(unpack(progress.met and colors.completed or colors.ready))
    end
    block.bar:SetFillPercent(progress.fraction)
    block.bar:SetText(progress.label)
    block:Show()
    local height = math.max(29, 7 + block.faction:GetStringHeight() + block.standing:GetStringHeight())
    block:SetHeight(height)
    local bottom = rowOffset + height
    return bottom + 5, bottom
end

local defaultRows, trackedChainRows = {}, {}
local rows, focusRows = defaultRows, {}
local rewardTooltip
local rewardTextSource

local activePortraits, freePortraits = {}, {}

local function ReleasePortrait(anchor, portrait)
    local texture = portrait.texture
    texture:Hide()
    texture:SetTexture(nil)
    texture:ClearAllPoints()
    texture:SetParent(UIParent)
    anchor:SetAlpha(1)
    freePortraits[#freePortraits + 1] = texture
    activePortraits[anchor] = nil
end

function addon.TrySetJournalBossPortrait(texture, displayID)
    if not (SetPortraitTextureFromCreatureDisplayID and displayID) then return false end
    texture:SetTexture(nil)
    texture:SetTexCoord(0, 1, 0, 1)
    local ok = pcall(SetPortraitTextureFromCreatureDisplayID, texture, displayID)
    local rendered = ok and texture:GetTexture()
    return rendered and rendered ~= 0 and rendered ~= ""
end

local function LoadBossPortrait(anchor, displayID)
    local parent = anchor:GetParent()
    local texture = table.remove(freePortraits) or parent:CreateTexture(nil, "ARTWORK", nil, 1)
    texture:SetParent(parent)
    texture:SetAllPoints(anchor)
    addon.SnapJournalTexture(texture)
    activePortraits[anchor] = {texture = texture, displayID = displayID}
    if not addon.TrySetJournalBossPortrait(texture, displayID) then
        texture:Hide()
        return
    end
    texture:Show()
    anchor:SetAlpha(0)
end

local function DungeonProgressText(progress)
    if not progress then
        return colorCodes.muted .. (questData.unavailable and "Unavailable" or "Loading…") .. "|r"
    end
    if progress.total == 0 then return colorCodes.muted .. "—|r" end
    local parts = {}
    for _, state in ipairs({"available", "active", "ready"}) do
        if progress[state] > 0 then
            parts[#parts + 1] = SymbolMarkup(symbols[state], 16) .. " " .. progress[state]
        end
    end
    local fraction = ("%d/%d"):format(progress.completed, progress.total)
    if progress.completed == progress.total then fraction = colorCodes.completed .. fraction .. "|r" end
    local divider = #parts > 0 and colorCodes.secondary .. "|| |r" or ""
    parts[#parts + 1] = divider .. SymbolMarkup(symbols.completed, 16) .. " " .. fraction
    return table.concat(parts, "   ")
end

local function UpdateVisibleDungeons(self)
    local browsing = self.dungeons and self:IsShown()
    if not (browsing or self.showingDungeonThumbnails) then return end
    self.showingDungeonThumbnails = browsing or nil
    local top = scroll:GetVerticalScroll()
    local bottom = top + scroll:GetHeight()
    for _, row in ipairs(defaultRows) do
        local entry = browsing and row.quest
        local visible = entry and entry.dungeon and row:IsShown() and row.y < bottom and row.y + row:GetHeight() > top
        -- Count current chain steps only for visible rows, once per list refresh.
        -- The entry is replaced on refresh even when the row frame is reused.
        if visible and not entry.progressText then
            entry.progressText = DungeonProgressText(addon.GetDungeonQuestSummary(entry.dungeon))
            row.progress:SetText(entry.progressText)
        end
        local dungeon = visible and row.dungeonArtwork
        if dungeon then
            if not row.thumbnail then
                row.thumbnail = addon.CreateDungeonArtwork(row, dungeonThumbnailWidth, dungeonThumbnailHeight)
                row.thumbnail:SetPoint("LEFT", 7, 0)
            end
            local loaded = addon.SetDungeonArtwork(row.thumbnail, dungeon)
            row.icon:SetShown(not loaded)
        elseif row.thumbnail and row.thumbnail:IsShown() then
            addon.SetDungeonArtwork(row.thumbnail, nil)
        end
    end
end

function card:UpdateVisibleArtwork()
    UpdateVisibleDungeons(self)
    if self.allLoot and self:IsShown() then self:RenderDungeonLoot() end
    if not SetPortraitTextureFromCreatureDisplayID or not (self.lootDungeon or next(activePortraits)) then return end
    local visible = {}
    if self:IsShown() and self.lootDungeon and not self.allLoot then
        if self.boss then
            visible[bossHeaderPortrait] = self.boss.displayID
        else
            local top = scroll:GetVerticalScroll()
            local bottom = top + scroll:GetHeight()
            for _, row in ipairs(focusRows) do
                if row.y < bottom and row.y + row:GetHeight() > top then
                    visible[row.icon] = row.quest.boss.displayID
                end
            end
        end
    end
    for anchor, portrait in pairs(activePortraits) do
        if visible[anchor] ~= portrait.displayID then ReleasePortrait(anchor, portrait) end
    end
    for anchor, displayID in pairs(visible) do
        if not activePortraits[anchor] then
            LoadBossPortrait(anchor, displayID)
        end
    end
end

local function HideReward()
    card.hoveredReward = nil
    if rewardTooltip then
        rewardTooltip:ClearLines()
        rewardTooltip:Hide()
    end
end

local function RewardTextSource()
    if not rewardTextSource then
        rewardTextSource = addon.CreateFrame("GameTooltip", "RewardTextSource", UIParent, "GameTooltipTemplate")
        rewardTextSource:SetAlpha(0)
        rewardTextSource:EnableMouse(false)
    end
    return rewardTextSource
end

local function ColorTooltipText(text, source)
    if text == "" then return text end
    local red, green, blue = ReadAPIResult(source.GetTextColor, source)
    if not red or (issecretvalue and (issecretvalue(green) or issecretvalue(blue))) or (red == 1 and green == 1 and blue == 1) then
        return text
    end
    return ("|cff%02x%02x%02x%s|r"):format(
        math.floor(red * 255 + 0.5), math.floor(green * 255 + 0.5), math.floor(blue * 255 + 0.5), text)
end

local function SetRewardTooltipItem(tip, item, questId)
    tip:ClearLines()
    if tip.SetQuestLogItem and item.slot then
        pcall(tip.SetQuestLogItem, tip, item.kind, item.slot, questId)
    end
    local _, link = tip:GetItem()
    if issecretvalue and issecretvalue(link) then link = nil end
    local linkedId = link and tonumber(link:match("item:(%d+)"))
    if item.itemId and linkedId ~= item.itemId and tip.SetItemByID then
        tip:ClearLines()
        pcall(tip.SetItemByID, tip, item.itemId)
        _, link = tip:GetItem()
        if issecretvalue and issecretvalue(link) then link = nil end
    end
    return link
end

local function ItemComparison(item, link)
    if not (C_TooltipComparison and C_TooltipComparison.GetItemComparisonDelta) then return end
    if not link and item.itemId then
        local _, cachedLink = ReadAPIResult(itemInfo, item.itemId)
        if not (issecretvalue and issecretvalue(cachedLink)) then link = cachedLink end
    end
    if not link then return end
    local reward = {hyperlink = link}
    local comparison = ReadAPIResult(C_TooltipComparison.GetItemComparisonInfo, reward)
    if type(comparison) ~= "table" or not comparison.item then return end
    local lines = {}
    local function EquippedName(equipped)
        return ReadAPIResult(C_Item and C_Item.GetItemNameByID, equipped.guid or equipped.hyperlink) or "equipped item"
    end

    local function AddEquipped(equipped, secondHand)
        local differences = ReadAPIResult(C_TooltipComparison.GetItemComparisonDelta, reward, equipped, secondHand, false)
        if type(differences) ~= "table" then return end
        local name = EquippedName(equipped)
        if secondHand then name = name .. " + " .. EquippedName(secondHand) end
        if #lines > 0 then lines[#lines + 1] = "" end
        lines[#lines + 1] = colorCodes.heading .. "Compared with " .. name .. "|r"
        if #differences == 0 then
            lines[#lines + 1] = "No stat changes"
        else
            for _, line in ipairs(differences) do
                if type(line) == "string" and not (issecretvalue and issecretvalue(line)) then
                    lines[#lines + 1] = line
                end
            end
        end
    end

    local methods = Enum and Enum.TooltipComparisonMethod
    local additional = comparison.additionalItems or {}
    local withBothHands = methods and comparison.method == methods.WithBothHands
    AddEquipped(comparison.item, withBothHands and additional[1] or nil)
    if methods and comparison.method == methods.Single then
        for _, other in ipairs(additional) do AddEquipped(other) end
    end
    if #lines > 0 then return table.concat(lines, "\n") end
end

local function ItemStats(item, questId, compare)
    if item.cached == false then return "Loading item stats…" end
    local tip = RewardTextSource()
    tip:SetOwner(UIParent, "ANCHOR_NONE")
    local link = SetRewardTooltipItem(tip, item, questId)
    item.itemId = item.itemId or link and tonumber(link:match("item:(%d+)"))
    local loading = item.slot and item.itemId and not ReadAPIResult(itemInfo, item.itemId)
    if loading then RequestItem(item.itemId) end
    local comparison = ItemComparison(item, link)
    if compare and comparison then
        tip:ClearLines()
        tip:Hide()
        return comparison, true
    end
    local lines, count, gap = {}, 0, false
    local rewardTextSourceName = tip:GetName()
    for i = 2, tip:NumLines() do
        local leftSource = _G[rewardTextSourceName .. "TextLeft" .. i]
        local rightSource = _G[rewardTextSourceName .. "TextRight" .. i]
        local left = leftSource and leftSource:IsShown() and ReadAPIResult(leftSource.GetText, leftSource) or ""
        local right = rightSource and rightSource:IsShown() and ReadAPIResult(rightSource.GetText, rightSource) or ""
        left, right = left:find("%S") and left or "", right:find("%S") and right or ""
        if left == "" and right == "" then
            gap = count > 0
        elseif left ~= item.slotName and (right == "" or right ~= item.subtype) then
            if gap then lines[#lines + 1] = "" end
            left, right = ColorTooltipText(left, leftSource), ColorTooltipText(right, rightSource)
            lines[#lines + 1] = left == "" and right or right == "" and left or left .. "   ·   " .. right
            count, gap = count + 1, false
        end
    end
    tip:ClearLines()
    tip:Hide()
    if #lines == 0 then lines[1] = loading and "Loading item stats…" or "Item stats unavailable" end
    return table.concat(lines, "\n"), comparison ~= nil
end

-- Make the tooltip available to skins that discover named frames at login.
rewardTooltip = addon.CreateFrame("GameTooltip", "RewardTooltip", UIParent, "GameTooltipTemplate")
addon.JournalRewardTooltip = rewardTooltip
rewardTooltip:SetClampedToScreen(true)
rewardTooltip:Hide()

local function PositionRewardTooltip(tip, row)
    local left, right = card:GetLeft(), card:GetRight()
    local rowLeft, rowRight = row:GetLeft(), row:GetRight()
    if not (left and right and rowLeft and rowRight) then
        HideReward()
        return
    end
    -- Measure the finished tooltip in its own UI units. Keep the preferred
    -- side when it fits, otherwise use the side with more room.
    local scale = tip:GetEffectiveScale()
    local panelScale = card:GetEffectiveScale() / scale
    local screenScale = UIParent:GetEffectiveScale() / scale
    left, right = left * panelScale, right * panelScale
    local before = left - UIParent:GetLeft() * screenScale
    local after = UIParent:GetRight() * screenScale - right
    local gap = 8
    local onRight = card.alignLeft
    if (onRight and after or before) < tip:GetWidth() + gap then
        onRight = after > before
    end

    -- Follow the hovered row vertically while clearing the panel border.
    local rowScale = row:GetEffectiveScale() / scale
    tip:ClearAllPoints()
    if onRight then
        tip:SetPoint("TOPLEFT", row, "TOPRIGHT", right - rowRight * rowScale + gap, 0)
    else
        tip:SetPoint("TOPRIGHT", row, "TOPLEFT", left - rowLeft * rowScale - gap, 0)
    end
end

local function ShowReward(row)
    local item = row.reward
    local tip = rewardTooltip
    tip:SetOwner(card, "ANCHOR_NONE")
    local link = SetRewardTooltipItem(tip, item, card.questId)
    if tip:NumLines() == 0 then tip:AddLine(item.name) end
    local price = itemInfo and (link or item.itemId) and select(12, pcall(itemInfo, link or item.itemId))
    if issecretvalue and issecretvalue(price) then price = nil end
    if type(price) == "number" and price > 0 and coinText then
        tip:AddLine("Vendor price (each)  " .. coinText(price), unpack(colors.heading))
    elseif price == 0 then
        tip:AddLine("No vendor sell price", unpack(colors.muted))
    else
        tip:AddLine("Vendor price unavailable", unpack(colors.muted))
    end
    tip:Show()
    PositionRewardTooltip(tip, row)
end

-- Reapply the vendor line when refreshing an open reward's quest text.
function addon.RefreshJournalRewardTooltip()
    local row = card.focused
    if card.hoveredReward and row and row.key == card.hoveredReward and row.reward
        and not card.refreshing and not card.expandedLootKey and rewardTooltip:IsShown() then
        ShowReward(row)
    end
end

local function QuestStatusIcon(state)
    return symbols[state] or symbols.available
end

function addon.QuestStatusIconMarkup(state, id)
    return SymbolMarkup(QuestStatusIcon(state), 16, id)
end

local trackedChainBadge = "  " .. SymbolMarkup(symbols.waypoint, 14)
local dungeonChainIcon = SymbolMarkup(symbols.chain, 18)
local dungeonPickupIcon = " " .. SymbolMarkup(symbols.dungeon, 18)
local dungeonStepIcon = SymbolMarkup(symbols.dungeon, 16)

-- Questie uses the client class ID minus one as the bit index.
local foreverClasses = {"Warrior", "Paladin", "Hunter", "Rogue", "Priest", false,
    "Shaman", "Mage", "Warlock", false, "Druid"}

local function ClassIcon(class, size)
    local groupFinder = "groupfinder-icon-class-" .. class:lower()
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(groupFinder) then
        return ("|A:%s:%d:%d|a"):format(groupFinder, size or 24, size or 24)
    end
    size = size or 17
    local atlas = "classicon-" .. class:lower()
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
        return ("|A:%s:%d:%d|a"):format(atlas, size, size)
    end
    local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class:upper()]
    if coords then
        return ("|TInterface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes:%d:%d:0:0:256:256:%d:%d:%d:%d|t")
            :format(size, size, coords[1] * 256, coords[2] * 256, coords[3] * 256, coords[4] * 256)
    end
    return ("|TInterface\\Icons\\ClassIcon_%s:%d:%d|t"):format(class, size, size)
end

function addon.GetQuestClassRequirements(mask, includeNames, separator, size)
    if not mask or mask == 0 then return end
    local classes = {}
    for id, class in ipairs(foreverClasses) do
        local flag = 2 ^ (id - 1)
        if class and mask % (flag * 2) >= flag then
            local icon = ClassIcon(class, size)
            local name = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class:upper()] or class
            classes[#classes + 1] = includeNames and (icon .. " " .. name) or icon
        end
    end
    if #classes > 0 then
        return table.concat(classes, separator or (includeNames and " or " or " ")), #classes
    end
end

local function DungeonLevelColor(dungeon)
    local level = UnitLevel and UnitLevel("player")
    if not level or level <= 0 then return unpack(colors.secondary) end
    if level < dungeon.low then return unpack(colors.warning) end
    if level > dungeon.high then return unpack(colors.muted) end
    return unpack(colors.completed)
end

function card:GetQuestChain()
    if not (self.questId and addon.GetDungeonChain) then return end
    for index = #(self.history or {}), 1, -1 do
        local previous = self.history[index]
        local route = previous.chain
        if route and addon.GetDungeonChain(self.questId, route) == route then
            return route, previous.chainRoot, index
        end
    end
    if self.questRoute then return self.questRoute, self.questChainRoot end
    return addon.GetDungeonChain(self.questId)
end

local function ChainFocusKey(id, rootId)
    if rootId and rootId ~= id then return "chain:" .. rootId .. ":" .. id end
    return "chain:" .. id
end

local SnapRowSize = PixelUtil and PixelUtil.GetNearestPixelSize or function(size) return size end

function card:IsQuestPage()
    return self.questId and not (self.chain or self.dungeons or self.trackShelf
        or self.lootDungeon or self.dungeonFilterMenu)
end

-- A holiday can end while the list is open or while it is in Back history.
function card:CloseEmptyFollowUps()
    if not self.followUpList or #self.followUps > 0 then return end
    self.followUpList = nil
    local parent = self.history and self.history[#self.history]
    if parent and parent.id == self.questId and not parent.followUpList then
        self.history[#self.history] = nil
        self:LoadQuest(parent.id, parent.name, parent)
        return true
    end
end

-- A calendar update can resolve after a quest has already been opened.
function addon.RefreshJournalFollowUps()
    if not card:IsShown() then return end
    if card.dungeon and card.chain and card.chain.zoneQuests then
        card.chain = addon.GetDungeonRoute(card.dungeon)
        card:Refresh()
    elseif card:IsQuestPage() and not card.questList then
        local previous = card.followUps or {}
        card.followUps = addon.GetFollowUps(card.questId)
        if #previous ~= #card.followUps and not card:CloseEmptyFollowUps() then
            card:Refresh()
        end
    end
end

local stepMeasure = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
stepMeasure:Hide()
local lootHeadingMeasure = content:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
lootHeadingMeasure:SetWidth(detailContentWidth - 8)
lootHeadingMeasure:Hide()

local function MeasureStepColumns(entry)
    local columns = {numbers = entry.stepNumbers, numberWidth = 0, levelWidth = 0}
    local function Measure(step)
        local number = entry.stepNumbers[step.id]
        if number and entry.expandable then
            stepMeasure:SetText(number .. ".")
            columns.numberWidth = math.max(columns.numberWidth, math.ceil(stepMeasure:GetUnboundedStringWidth()) + 2)
        end
        if step.levelText then
            stepMeasure:SetText(step.levelText)
            columns.levelWidth = math.max(columns.levelWidth, math.ceil(stepMeasure:GetUnboundedStringWidth()) + 2)
        end
    end
    Measure(entry)
    for _, step in ipairs(entry.prerequisites) do Measure(step) end
    return columns
end

local function LayoutStepColumns(row, columns, quest)
    if not columns then
        if row.stepNumber then
            row.stepNumber:Hide()
            row.stepLevel:Hide()
        end
        return 0
    end
    if not row.stepNumber then
        row.stepNumber = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        row.stepNumber:SetJustifyH("RIGHT")
        row.stepNumber:SetWordWrap(false)
        row.stepNumber:SetMaxLines(1)
        row.stepLevel = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        row.stepLevel:SetJustifyH("LEFT")
        row.stepLevel:SetWordWrap(false)
        row.stepLevel:SetMaxLines(1)
    end
    local levelSpace = columns.levelWidth > 0 and columns.levelWidth + 5 or 0
    local numberSpace = columns.numberWidth > 0 and columns.numberWidth + 5 or 0
    local number = columns.numbers[quest.id]
    row.stepNumber:SetShown(not not number)
    if number then
        row.stepNumber:SetText(number .. ".")
        row.stepNumber:SetWidth(columns.numberWidth)
        row.stepNumber:SetTextColor(unpack(quest.state == "completed" and colors.completed or colors.muted))
        row.stepNumber:SetPoint("TOPLEFT", row.text, "TOPLEFT", -levelSpace - numberSpace, 0)
    end
    row.stepLevel:SetShown(quest.levelText ~= nil)
    if quest.levelText then
        row.stepLevel:SetText(quest.levelText)
        row.stepLevel:SetWidth(columns.levelWidth)
        row.stepLevel:SetPoint("TOPLEFT", row.text, "TOPLEFT", -levelSpace, 0)
    end
    return numberSpace + levelSpace
end

local function SetRowBadges(row, badges, maxWidth)
    if not row.badges then
        row.badges = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        row.badges:SetJustifyH("RIGHT")
        row.badges:SetWordWrap(true)
    end
    row.badges:SetText(badges)
    local width = math.min(maxWidth, math.ceil(row.badges:GetUnboundedStringWidth()) + 1)
    row.badges:SetWidth(width)
    row.badges:ClearAllPoints()
    row.badges:Show()
    return width
end

-- Lay out a chain row using the strings at the active font and UI scale.
local function LayoutChainRow(row, width, prefixWidth, description, badges, prerequisite, color)
    local height = math.ceil(row.text:GetStringHeight())
    local hasDescription = description and description ~= ""
    row.description:SetShown(not not hasDescription)
    if hasDescription then
        row.description:ClearAllPoints()
        row.description:SetPoint("TOPLEFT", row.text, "BOTTOMLEFT", -prefixWidth, -2)
        row.description:SetJustifyH("LEFT")
        row.description:SetTextColor(unpack(color or colors.secondary))
        row.description:SetText(description)
        row.description:SetWidth(width)
    end
    local inlineBadge
    if badges then
        local badgeWidth = SetRowBadges(row, badges, width)
        row.badges:SetTextColor(unpack(colors.muted))
        local inline = hasDescription and row.description or row.text
        local available = width - badgeWidth - 8
        if (hasDescription or prerequisite) and available >= width / 2 then
            inline:SetWidth(available)
            if not hasDescription then height = math.ceil(row.text:GetStringHeight()) end
            inlineBadge = true
        end
    end
    -- Single-line steps share one height. WoW adds extra leading
    -- when measuring inline textures, even for a single small badge.
    if prerequisite and not hasDescription and (not badges or inlineBadge)
        and row.text:GetUnboundedStringWidth() <= row.text:GetWidth() then
        if badges then row.badges:SetPoint("RIGHT", row, "RIGHT", -8, 0) end
        return height, true
    end
    if hasDescription then height = height + 2 + math.ceil(row.description:GetStringHeight()) end
    if badges then
        if inlineBadge and not hasDescription then
            row.badges:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -4)
        elseif inlineBadge then
            row.badges:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -8, 3)
        else
            row.badges:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -5 - height)
            height = height + 2 + math.ceil(row.badges:GetStringHeight())
        end
    end
    return height
end

local function CreateReputationLine(row)
    local function Column(align)
        local text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        text:SetJustifyH(align)
        text:SetJustifyV("TOP")
        text:SetTextColor(unpack(colors.questTitle))
        return text
    end
    local line = {
        name = Column("RIGHT"), sign = Column("CENTER"), whole = Column("RIGHT"),
        fraction = Column("LEFT"), unit = Column("RIGHT"),
    }
    line.name:SetSpacing(3)
    line.unit:SetText("rep")
    return line
end

local function LayoutReputationRewards(row, rewards, width, inset, top)
    local lines = row.reputationLines or {}
    row.reputationLines = lines
    local signWidth, wholeWidth, fractionWidth = 0, 0, 0
    for i, reward in ipairs(rewards) do
        local line = lines[i] or CreateReputationLine(row)
        lines[i] = line
        line.name:SetText(reward.name)
        line.sign:SetText(reward.sign)
        line.whole:SetText(reward.whole)
        line.fraction:SetText(reward.fraction)
        signWidth = math.max(signWidth, math.ceil(line.sign:GetUnboundedStringWidth()))
        wholeWidth = math.max(wholeWidth, math.ceil(line.whole:GetUnboundedStringWidth()))
        fractionWidth = math.max(fractionWidth, math.ceil(line.fraction:GetUnboundedStringWidth()))
    end

    -- Anchor both halves of every amount to the same decimal point, even in proportional fonts.
    local decimalInset = inset + math.ceil(lines[1].unit:GetUnboundedStringWidth()) + 5 + fractionWidth
    local signInset = decimalInset + wholeWidth + 2
    local nameInset = signInset + signWidth + 7
    for i = 1, #rewards do
        local line = lines[i]
        for _, text in pairs(line) do text:Show() end
        line.name:SetWidth(width - (nameInset - inset))
        line.name:SetPoint("TOPRIGHT", row, "TOPRIGHT", -nameInset, -top)
        line.sign:SetPoint("TOP", row, "TOPRIGHT", -signInset - signWidth / 2, -top)
        line.whole:SetPoint("TOPRIGHT", row, "TOPRIGHT", -decimalInset, -top)
        line.fraction:SetPoint("TOPLEFT", row, "TOPRIGHT", -decimalInset, -top)
        line.unit:SetPoint("TOPRIGHT", row, "TOPRIGHT", -inset, -top)
        top = top + math.ceil(line.name:GetStringHeight()) + 3
    end
    return top - 3
end

local function AddRow(index, rowOffset, text, style, icon, key, reward, quest, description, badges, stepColumns, chainProgress)
    local row = rows[index]
    if not row then
        row = addon.CreateFrame("Button", "QuestDetailsRow", content)
        row:SetWidth(detailContentWidth)
        row.text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        row.text:SetJustifyH("LEFT")
        row.text:SetJustifyV("TOP")
        row.description = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        row.description:SetJustifyV("TOP")
        row.levels = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        row.progress = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        row.progress:SetJustifyH("RIGHT")
        row.icon = row:CreateTexture(nil, "ARTWORK")
        addon.SnapJournalTexture(row.icon)
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        addon.CreateJournalSelection(row, row.bg)
        row:RegisterForClicks("LeftButtonUp")
        addon.EnableJournalBack(row)
        row:SetScript("OnClick", function(self)
            if not InCombatLockdown() and (self.reward or self.quest) then
                if self.key == card.expandedLootKey and (self.lootEntry or self).canCompare and IsShiftKeyDown() then
                    card:ToggleRewardComparison()
                else
                    card:SelectRow(self)
                    card:Activate()
                end
            end
        end)
        row:SetScript("OnMouseWheel", function(self, delta)
            if not InCombatLockdown() and self.key == card.expandedLootKey then
                card:BrowseItem(delta > 0 and -1 or 1)
            end
        end)
        row:EnableMouseWheel(false)
        addon.HookJournalRowHover(row, function(self)
            if card.refreshing or card.expandedLootKey or not (self.reward or self.quest) then return end
            local key = self.key
            if (self.lootEntry or self) ~= card.focused then card:SelectRow(self) end
            if card.boss or card.allLoot then return end
            local selected = card.focused
            if selected and selected.key == key and selected.reward and key ~= card.hoveredReward then
                card.hoveredReward = key
                ShowReward(selected)
            end
        end)
        row:SetScript("OnLeave", function()
            HideReward()
        end)
        rows[index] = row
    end
    local scale = row:GetEffectiveScale()
    rowOffset = SnapRowSize(rowOffset, scale)
    row.key, row.y, row.style, row.reward, row.quest = key, rowOffset, style, reward, quest
    row.guideBottom = nil
    row.lootEntry = nil
    row:EnableMouse(reward ~= nil or quest ~= nil)
    row.text:Show()
    local prerequisite = style == "prerequisite"
    local tile = style == "item" or style == "quest" or prerequisite
    local reading = card:IsQuestPage()
    local rewardHeading = style == "rewardHeading"
    local groupHeading = style == "group"
    local section = style == "heading" or rewardHeading or groupHeading
    local fact = style == "fact"
    local detailValue = style == "detailValue" or style == "partyStatus"
    local paired = (section or detailValue) and description ~= nil
    local divider = reading and section
    local headingInset = divider and 9 or 0
    if (divider or groupHeading) and not row.sectionRule then
        row.sectionRule = addon.CreateQuestSectionDivider(row, detailContentWidth)
    end
    if row.sectionRule then
        row.sectionRule:SetShown(not not (divider or groupHeading))
        row.sectionRule:ClearAllPoints()
        row.sectionRule:SetPoint(groupHeading and "BOTTOMLEFT" or "TOPLEFT", 0, 0)
    end
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -rowOffset)
    row.bg:ClearAllPoints()
    row.bg:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.bg:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    if not row.usesJournalCard then
        row.bg:SetColorTexture(0.23, 0.16, 0.08, 0.55)
    end
    -- Recycled steps keep the same rounded bounds as their full-strength selector.
    row.bg:SetAlpha(prerequisite and 0.6 or 1)
    row.bg:SetShown(tile)
    local filterRow = quest and quest.dungeonFilter
    local dungeon = quest and quest.dungeon
    local levelRange = dungeon or (quest and quest.accessLevelRange)
    local boss = quest and quest.boss
    local lootItem = style == "item" and card.lootDungeon
    local bossDescription = boss and description and description ~= ""
    if boss and not row.showBossBorder then row.showBossBorder = CreateBossPortraitBorder(row.icon) end
    if row.showBossBorder then row.showBossBorder(not not boss) end
    local hasArtwork = dungeon and addon.HasDungeonArtwork(dungeon)
    row.dungeonArtwork = hasArtwork and dungeon or nil
    local showIcon = tile and not filterRow and (not prerequisite or icon ~= nil)
    if reward and reward.slot then
        DescribeItem(reward)
        description = reward.typeText
        icon = reward.icon
    end
    local dungeonComplete = dungeon and quest.complete
    local logIcon = style == "quest" and card.questList == true
    row.icon:SetShown(showIcon and not hasArtwork)
    if showIcon then
        local size = prerequisite and 14 or logIcon and 20 or 24
        row.icon:SetSize(size, size)
        addon.SetJournalIconTexture(row.icon, icon, quest and quest.id)
    end
    -- Detail prose spans the same edges as the header and cards. Tiles keep their internal padding.
    local edgeInset = (reading and not tile or style == "accessNote") and 0 or 4
    local inset = hasArtwork and dungeonThumbnailWidth + 17 or filterRow and 10 or tile and 35 or edgeInset
    inset = inset + LayoutStepColumns(row, stepColumns, quest)
    local grouped = quest and quest.grouped
    local questRow = grouped or (style == "quest" and quest and quest.status)
    local width = detailContentWidth - inset - edgeInset
    local reserve = dungeon and (hasArtwork and 62 or 90) or levelRange and 62 or boss and 68 or filterRow and 45 or 0
    if row.badges then row.badges:Hide() end
    local compactQuest = (card.dungeon or card.accessTop) and style == "quest" and questRow and not description
    -- Reserve the top right for progress. Extra icons can share a short
    -- title, otherwise they flow with the hint below the full quest name.
    if chainProgress then
        width = detailContentWidth - inset - 8
        row.progress:ClearAllPoints()
        row.progress:SetWordWrap(false)
        row.progress:SetJustifyH("RIGHT")
        row.progress:SetTextColor(unpack(colors.heading))
        row.progress:SetText(chainProgress)
        row.progress:SetWidth(math.max(62, math.ceil(row.progress:GetUnboundedStringWidth()) + 2))
        reserve = row.progress:GetWidth() + 8
        if compactQuest and badges then
            row.text:SetFontObject(GameFontHighlight)
            row.text:SetText(text)
            local badgeWidth = SetRowBadges(row, badges, width)
            if row.text:GetUnboundedStringWidth() + badgeWidth + reserve + 8 > width then
                compactQuest = false
            end
        end
    end
    local chainLayout = not compactQuest and (grouped or prerequisite or (badges and card.chain))
    if chainLayout then
        width = detailContentWidth - inset - 8
        if badges and quest and quest.chainHeader then
            width = width - SetRowBadges(row, badges, width / 2) - 8
            row.badges:SetTextColor(unpack(colors.secondary))
            row.badges:SetPoint("RIGHT", row, "RIGHT", -8, 0)
            badges = nil
        end
    elseif badges then
        local right = chainProgress and reserve or 0
        reserve = chainProgress and right + row.badges:GetWidth() + 8
            or SetRowBadges(row, badges, math.floor(width / 2)) + 12
        if compactQuest then row.badges:SetTextColor(unpack(colors.muted)) end
        row.badges:SetPoint("RIGHT", row, "RIGHT", -8 - right, 0)
    end
    row.text:ClearAllPoints()
    -- Both the quest log and the map's list of offers have title-only rows.
    local titleOnlyList = style == "quest" and (card.questList or card.followUpList)
    if compactQuest or titleOnlyList or filterRow or (boss and not bossDescription) or (style == "item" and not description)
        or (quest and quest.followUps) then
        row.text:SetPoint("LEFT", row, "LEFT", inset, 0)
    else
        row.text:SetPoint("TOPLEFT", row, "TOPLEFT", inset, tile and -3 or -headingInset)
    end
    local factLabelWidth = 96
    local columnWidth = math.floor((width - 16) / 2)
    row.text:SetWidth(groupHeading and width - 40 or paired and columnWidth or fact and factLabelWidth or width - reserve)
    -- Reserve one line for the slot when known. Expanded items show the full name.
    row.text:SetMaxLines(boss and 1 or lootItem and (description and 1 or 2) or 0)
    row.text:SetFontObject(groupHeading and GameFontNormal or section and GameFontNormalLarge or GameFontHighlight)
    row.text:SetSpacing((reading or style == "accessNote") and 3 or 0)
    local state
    if questRow then
        state = quest.state
        if grouped and not prerequisite and not quest.optional then state = quest.listState end
    end
    local color = colors[state]
    if dungeonComplete or state == "completed" then
        row.text:SetTextColor(unpack(colors.completed))
    elseif questRow or (quest and quest.id) or detailValue then
        row.text:SetTextColor(unpack(quest and quest.isFocused and colors.active or colors.questTitle))
    elseif section or (quest and quest.followUps) then
        row.text:SetTextColor(unpack(colors.heading))
    elseif fact then
        row.text:SetTextColor(unpack(colors.secondary))
    else
        row.text:SetTextColor(1, 1, 1)
    end
    row.text:SetText(text)
    row:Show()
    local wrapsTitle = style == "quest" and questRow and row.text:GetUnboundedStringWidth() > row.text:GetWidth()
    local prefixWidth = 0
    if row.titleLevel then row.titleLevel:Hide() end
    local prefix = wrapsTitle and quest.levelText and quest.levelText .. " "
    if prefix and text:sub(1, #prefix) == prefix then
        -- Keep continuation lines aligned with the quest name in the left column.
        if not row.titleLevel then row.titleLevel = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight") end
        row.titleLevel:SetText(quest.levelText)
        row.titleLevel:SetPoint("TOPLEFT", row, "TOPLEFT", inset, -3)
        row.titleLevel:Show()
        prefixWidth = math.ceil(row.titleLevel:GetUnboundedStringWidth()) + 5
        row.text:SetWidth(width - reserve - prefixWidth)
        if compactQuest then row.text:ClearAllPoints() end
        row.text:SetPoint("TOPLEFT", row, "TOPLEFT", inset + prefixWidth, -3)
        row.text:SetText(text:sub(#prefix + 1))
    end
    local height = math.ceil(row.text:GetStringHeight()) + headingInset
    local reputation = rewardHeading and description.reputation
    if row.reputationLines then
        local used = reputation and #reputation or 0
        for i = used + 1, #row.reputationLines do
            for _, text in pairs(row.reputationLines[i]) do text:Hide() end
        end
    end
    if paired then
        if not row.rightText then
            row.rightText = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            row.rightText:SetJustifyH("RIGHT")
            row.rightText:SetJustifyV("TOP")
        end
        local rightWidth = groupHeading and 32 or columnWidth
        if rewardHeading then
            local labelWidth = math.min(columnWidth, math.ceil(row.text:GetUnboundedStringWidth()) + 1)
            row.text:SetWidth(labelWidth)
            rightWidth = width - labelWidth - 16
        end
        local rightInset = headingInset + (rewardHeading and 2 or 0)
        local rightHeading = section and not rewardHeading and not groupHeading
        row.rightText:SetPoint("TOPRIGHT", row, "TOPRIGHT", -edgeInset, -rightInset)
        row.rightText:SetWidth(rightWidth)
        row.rightText:SetFontObject(rightHeading and GameFontNormalLarge or GameFontHighlight)
        row.rightText:SetSpacing(3)
        row.rightText:SetTextColor(unpack(groupHeading and colors.muted or rightHeading and colors.heading or colors.questTitle))
        local summary = rewardHeading and description.summary or description
        row.rightText:SetText(summary)
        row.rightText:SetShown(summary ~= "")
        local bottom = rightInset
        if summary ~= "" then bottom = bottom + math.ceil(row.rightText:GetStringHeight()) end
        if reputation and #reputation > 0 then
            if summary ~= "" then bottom = bottom + 3 end
            bottom = LayoutReputationRewards(row, reputation, rightWidth, edgeInset, bottom)
        end
        height = math.max(height, bottom)
    elseif row.rightText then
        row.rightText:Hide()
    end
    row.levels:SetShown(not not (levelRange or quest and quest.filterState))
    if levelRange or filterRow then
        row.levels:ClearAllPoints()
        if dungeon then row.levels:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -5)
        else row.levels:SetPoint("RIGHT", row, "RIGHT", -8, 0) end
    end
    if levelRange then
        row.levels:SetTextColor(DungeonLevelColor(levelRange))
        row.levels:SetText(levelRange.levels)
    end
    row.progress:SetShown(not not (chainProgress or dungeon or boss and not boss.lootUnavailable))
    if chainProgress then
        if compactQuest and not wrapsTitle then
            row.progress:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        else
            row.progress:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -6)
        end
    elseif boss then
        row.progress:ClearAllPoints()
        row.progress:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        row.progress:SetWidth(reserve - 8)
        row.progress:SetWordWrap(false)
        row.progress:SetJustifyH("RIGHT")
    end
    row.description:SetShown(not not (fact or dungeon or bossDescription or (questRow and not prerequisite) or description and reward))
    row.description:SetMaxLines((boss or lootItem) and 1 or 0)
    local centeredStep
    row.canCompare = nil
    if fact then
        local columnGap = 8
        row.description:ClearAllPoints()
        row.description:SetPoint("TOPLEFT", row.text, "TOPRIGHT", columnGap, 0)
        row.description:SetWidth(width - factLabelWidth - columnGap)
        row.description:SetJustifyH("LEFT")
        row.description:SetTextColor(unpack(colors.questTitle))
        row.description:SetText(description)
        height = math.max(height, headingInset + math.ceil(row.description:GetStringHeight()))
    elseif quest and quest.filterState then
        row.levels:SetText(quest.filterState)
        if quest.filterState == "On" then
            row.levels:SetTextColor(unpack(colors.completed))
        else
            row.levels:SetTextColor(unpack(colors.muted))
        end
    elseif dungeon then
        row.description:ClearAllPoints()
        row.description:SetPoint("TOPLEFT", row.text, "BOTTOMLEFT", 0, -2)
        row.description:SetJustifyH("LEFT")
        row.description:SetTextColor(unpack(colors.secondary))
        row.description:SetText(dungeon.zone)
        local metadataWidth = detailContentWidth - inset - 8
        row.description:SetWidth(metadataWidth)
        row.progress:SetText("")
        row.progress:SetTextColor(unpack(colors.questTitle))
        row.progress:SetWordWrap(false)
        row.progress:ClearAllPoints()
        row.progress:SetWidth(metadataWidth)
        row.progress:SetJustifyH("LEFT")
        row.progress:SetPoint("TOPLEFT", row.description, "BOTTOMLEFT", 0, -2)
        height = math.max(height + 4 + math.ceil(row.description:GetStringHeight()) + 16, dungeonThumbnailHeight)
    elseif compactQuest then
        row.description:Hide()
        if badges and row.badges:GetUnboundedStringWidth() > row.badges:GetWidth() then
            height = math.max(height, math.ceil(row.badges:GetStringHeight()))
        end
    elseif chainLayout then
        height, centeredStep = LayoutChainRow(row, width, prefixWidth, description, badges, prerequisite, not prerequisite and color)
        if centeredStep then
            row.text:ClearAllPoints()
            row.text:SetPoint("LEFT", row, "LEFT", inset, 0)
        end
    elseif boss or questRow then
        local statusGap = 2
        row.description:ClearAllPoints()
        row.description:SetPoint("TOPLEFT", row.text, "BOTTOMLEFT", -prefixWidth, -statusGap)
        row.description:SetWidth(width - reserve)
        row.description:SetJustifyH("LEFT")
        if color then
            row.description:SetTextColor(unpack(color))
        else
            row.description:SetTextColor(unpack(colors.secondary))
        end
        row.description:SetText(description or "")
        if boss then
            row.progress:SetText(("%d drops"):format(#(boss.loot or {}) + #(boss.shared or {})))
            row.progress:SetTextColor(unpack(colors.secondary))
        end
        height = height + statusGap + math.ceil(row.description:GetStringHeight())
    elseif reward then
        row.description:ClearAllPoints()
        row.description:SetPoint("TOPLEFT", row.text, "BOTTOMLEFT", 0, -2)
        row.description:SetWidth(width)
        row.description:SetJustifyH("LEFT")
        row.description:SetTextColor(unpack(colors.secondary))
        row.description:SetText(description or "")
        if description then height = height + 2 + math.ceil(row.description:GetStringHeight()) end
    end
    local double = tile and description and description ~= ""
    local rowHeight = (boss or lootItem) and listHeight.double
        or dungeon and math.max(listHeight.art, height + 4)
        or prerequisite and math.max(listHeight.step, height + 6)
        or tile and math.max(double and listHeight.double or listHeight.single, height + 6)
        or groupHeading and math.max(20, height + 4) or math.max(14, height)
    rowHeight = SnapRowSize(rowHeight, scale)
    row:SetHeight(rowHeight)
    if dungeon or double then
        local padding = math.max(2, (rowHeight - height) / 2)
        row.text:SetPoint("TOPLEFT", row, "TOPLEFT", inset + prefixWidth, -padding)
        if prefixWidth > 0 then row.titleLevel:SetPoint("TOPLEFT", row, "TOPLEFT", inset, -padding) end
    end
    if showIcon then
        row.icon:ClearAllPoints()
        local iconLeft = hasArtwork and 7 + (dungeonThumbnailWidth - 24) / 2
            or prerequisite and 10 or logIcon and 7 or 5
        if prerequisite and not centeredStep then
            row.icon:SetPoint("TOPLEFT", row, "TOPLEFT", iconLeft, -4)
        else
            row.icon:SetPoint("LEFT", row, "LEFT", iconLeft, 0)
        end
    end
    if not card.allLoot and (reward or quest) then focusRows[#focusRows + 1] = row end
    -- Round height and spacing separately so consecutive cards have the same edges at fractional UI scales.
    local gap = section and not groupHeading and (reading and 5 or 7) or listHeight.gap
    local bottom = rowOffset + rowHeight
    return bottom + SnapRowSize(gap, scale, 1), bottom
end

local function BossSummary(boss)
    local facts = {}
    if boss.level then facts[#facts + 1] = "Level " .. boss.level end
    if boss.tag then facts[#facts + 1] = boss.tag end
    if boss.faction then facts[#facts + 1] = boss.faction .. " only" end
    if boss.lootUnavailable then facts[#facts + 1] = "Loot temporarily unavailable" end
    return table.concat(facts, "  ·  ")
end

local dungeonFilterOptions = {
    {"low", "Hide low-level dungeons"},
    {"high", "Hide high-level dungeons"},
    {"completed", "Hide completed dungeons"},
    {"empty", "Hide dungeons with no quests"},
}

local function GetDungeonFilters()
    local settings = QuestieControllerDetailsSettings
    return type(settings) == "table" and type(settings.dungeonFilters) == "table" and settings.dungeonFilters or nil
end

function card:GetDungeonFilterCount()
    local filters, count = GetDungeonFilters(), 0
    if filters then
        for _, option in ipairs(dungeonFilterOptions) do
            if filters[option[1]] then count = count + 1 end
        end
    end
    return count
end

local function DungeonListEntry(dungeon, filters, level)
    if filters and level and level > 0 then
        if filters.low and dungeon.high and level > dungeon.high then return end
        if filters.high and dungeon.low and level < dungeon.low then return end
    end
    local completed, total, inLog = addon.GetDungeonQuestProgress(dungeon)
    local complete = total and total > 0 and completed == total
    if filters and total then
        if filters.empty and total == 0 then return end
        if filters.completed and complete and (inLog or 0) == 0 then return end
    end
    return {dungeon = dungeon, complete = complete}
end

function card:GetSummaryDungeon()
    return self.dungeon or (not self.boss and not self.allLoot and self.lootDungeon)
end

local function AddBossLootRows(boss, dungeon, addRow)
    zone:SetText(dungeon.name)
    local facts = BossSummary(boss)
    local dropCount = #(boss.loot or {}) + #(boss.shared or {})
    if dropCount > 0 and not boss.lootUnavailable then
        local countText = dropCount == 1 and "1 listed drop" or ("%d listed drops"):format(dropCount)
        facts = (facts ~= "" and facts .. "  ·  " or "") .. countText
    end
    bossMeta:SetText(facts)

    local function AddDrops(heading, items)
        if not items or #items == 0 then return end
        addRow(heading, "heading")
        for _, itemId in ipairs(items) do
            local item, text = addon.GetBossLootItem(itemId)
            addRow(text, "item", item.icon, "loot:" .. itemId, item, nil, item.typeText)
        end
    end
    AddDrops("Boss drops", boss.loot)
    AddDrops("Shared drops", boss.shared)
    if dropCount == 0 and not boss.lootUnavailable then
        addRow("No drops listed for this boss.")
    end
end

-- The full catalogue can contain over 250 drops. Only bind frames and
-- request item data around the viewport. Focus belongs to the entry, not
-- the recycled button. Reserve room for two lines even before names load.
local function LootEntryHeight(entry)
    return entry.height
end

local function DungeonLootEntries(roster)
    local entries = {groups = {}}
    for _, encounter in ipairs(roster) do
        local boss = encounter.boss
        local group
        local function Drops(items, shared)
            for _, id in ipairs(items or {}) do
                if not group then
                    entries[#entries + 1] = {boss = boss}
                    group = #entries.groups + 1
                    entries.groups[group] = #entries
                end
                entries[#entries + 1] = {boss = boss, group = group, shared = shared, reward = {itemId = id},
                    key = "loot:" .. encounter.index .. ":" .. id, GetHeight = LootEntryHeight}
            end
        end
        Drops(boss.loot)
        Drops(boss.shared, true)
    end
    return entries
end

local function BindDungeonLoot(index, entry)
    if entry.reward then
        local item, text = addon.GetBossLootItem(entry.reward.itemId)
        entry.reward = item
        local kind = item.typeText
        if entry.shared then kind = kind and ("Shared · " .. kind) or "Shared drop" end
        AddRow(index, entry.y, text, "item", item.icon, entry.key, item, nil, kind)
    else
        AddRow(index, entry.y, entry.boss.name, "heading")
    end
    local row = rows[index]
    row.lootEntry = entry
    row:SetHeight(entry.height)
    addon.SetJournalSelected(row, entry == card.focused)
    return row
end

function card:RenderDungeonLoot()
    local top = scroll:GetVerticalScroll()
    local bottom = top + scroll:GetHeight()
    -- Keep the expanded item in slot one. Only bind newly visible rows.
    local index = self.itemExtra and 2 or 1
    local refreshing = self.refreshing
    self.refreshing = true
    for i = index, #rows do
        local row = rows[i]
        local entry = row.lootEntry
        if entry and (entry.y + entry.height <= top or entry.y > bottom) then
            entry.bound = nil
            row.lootEntry = nil
            row:Hide()
        end
    end
    for _, entry in ipairs(self.allLoot) do
        if entry.y > bottom then break end
        if entry.y + entry.height > top and not entry.bound and (not self.itemExtra or entry ~= self.focused) then
            while rows[index] and rows[index].lootEntry do index = index + 1 end
            BindDungeonLoot(index, entry)
            entry.bound = true
        end
    end
    self.refreshing = refreshing
end

local function AddQuestLogRows(addRow)
    local quests, zones = {}, {}
    local _, _, labels = addon.GetTrackerQuestSnapshot(true)
    for _, label in pairs(labels) do
        quests[#quests + 1] = label
        local category = label.zoneName or "Other quests"
        zones[category] = (zones[category] or 0) + 1
    end
    table.sort(quests, function(firstQuest, secondQuest)
        local firstZone, secondZone = firstQuest.zoneName or "Other quests", secondQuest.zoneName or "Other quests"
        if firstZone ~= secondZone then return firstZone < secondZone end
        if firstQuest.name ~= secondQuest.name then return firstQuest.name < secondQuest.name end
        return firstQuest.Id < secondQuest.Id
    end)
    local previousZone, ready, hidden, failed = nil, 0, 0, 0
    local focusedId = addon.GetDisplayedTrackerFocusID()
    for _, quest in ipairs(quests) do
        local category = quest.zoneName or "Other quests"
        local zoneHeading
        if category ~= previousZone then
            zoneHeading = addRow(category, "group", nil, nil, nil, nil, tostring(zones[category]))
            previousZone = category
        end
        local tracked = addon.IsControllerQuestTracked(quest.Id)
        if not tracked then hidden = hidden + 1 end
        local status = tracked and colorCodes.active .. "Shown|r" or colorCodes.muted .. "Hidden|r"
        local complete = addon.UpdateQuestLogLabelState(quest)
        local state = "active"
        if complete == -1 then
            state = "locked"
            failed = failed + 1
        elseif complete == 1 then
            state = "ready"
            ready = ready + 1
        end
        local text = addon.GetQuestLogTitle(quest, true, nil, true)
        addRow(text, "quest", QuestStatusIcon(state), quest.Id, nil,
            {id = quest.Id, text = text, zoneName = category, zoneHeading = zoneHeading, isFocused = quest.Id == focusedId}, nil, status)
    end
    if #quests == 0 then addRow("No quests in your quest log.") end
    return #quests, ready, hidden, failed
end

local function UpdateQuestLogSummary(rowCount, readyCount, hiddenCount, failedCount)
    -- The second return value counts quests even when a native log category is collapsed.
    local _, count = ReadAPIResult(questLog.GetNumQuestLogEntries)
    if (issecretvalue and issecretvalue(count)) or type(count) ~= "number" then count = rowCount end
    local limit = Constants and Constants.QuestLogConsts and Constants.QuestLogConsts.MAXIMUM_NUM_QUESTS_LOG_CAN_ACCEPT
    limit = limit or ReadAPIResult(questLog.GetMaxNumQuestsCanAccept) or MAX_QUESTLOG_QUESTS
    local total = type(limit) == "number" and limit > 0 and ("%d / %d"):format(count, limit) or tostring(count)
    questLogSummary:SetText(total)
    local status = ("%s %d active    %s %d ready"):format(
        SymbolMarkup(symbols.active, 16), rowCount - readyCount - failedCount, SymbolMarkup(symbols.ready, 16), readyCount)
    if failedCount > 0 then
        status = status .. ("    %s %d failed"):format(SymbolMarkup(symbols.locked, 16), failedCount)
    end
    questLogStrip.status:SetText(status)
    questLogStrip.hiddenCount:SetText(("%d hidden"):format(hiddenCount))
end

-- In Forever, Diplomat is a Legacy talent available to all races. Resolve
-- its node once per configuration, but always read the current rank.
local diplomatConfig, diplomatNode
local function DiplomatRanks()
    local traits = C_Traits
    if not traits then return end
    local config = ReadAPIResult(traits.GetConfigIDBySystemID, 45)
    if not config then return end
    if config == diplomatConfig then
        local node = RewardTable(ReadAPIResult(traits.GetNodeInfo, config, diplomatNode))
        if node then return RewardValue(node.currentRank) end
    end
    local info = RewardTable(ReadAPIResult(traits.GetConfigInfo, config))
    for _, tree in ipairs(info and RewardTable(info.treeIDs) or {}) do
        local nodes = RewardTable(ReadAPIResult(traits.GetTreeNodes, tree))
        for _, nodeID in ipairs(nodes or {}) do
            local node = RewardTable(ReadAPIResult(traits.GetNodeInfo, config, nodeID))
            for _, entryID in ipairs(node and RewardTable(node.entryIDs) or {}) do
                local entry = RewardTable(ReadAPIResult(traits.GetEntryInfo, config, entryID))
                local definition = entry and RewardValue(entry.definitionID)
                local spell = definition and RewardTable(ReadAPIResult(traits.GetDefinitionInfo, definition))
                if spell and RewardValue(spell.spellID) == 1225485 then
                    diplomatConfig, diplomatNode = config, nodeID
                    return RewardValue(node.currentRank)
                end
            end
        end
    end
end

local function ReputationMultiplier()
    local _, buff = ReadAPIResult(RewardBuffs)
    local ranks = DiplomatRanks()
    local multiplier = 1 + (buff or 0) + (type(ranks) == "number" and ranks * 0.02 or 0)
    local known = (C_SpellBook and C_SpellBook.IsSpellKnown) or IsPlayerSpell
    if ReadAPIResult(known, 78635) then return multiplier + 0.1 end
    if ReadAPIResult(known, 78634) then return multiplier + 0.05 end
    return multiplier
end

local function RewardFaction(id)
    local friend = RewardTable(ReadAPIResult(C_GossipInfo and C_GossipInfo.GetFriendshipReputation, id))
    local faction = RewardTable(ReadAPIResult(C_Reputation and C_Reputation.GetFactionDataByID, id))
    local name, bonus
    if faction then
        name, bonus = RewardValue(faction.name), RewardValue(faction.hasBonusRepGain)
    elseif GetFactionInfoByID then
        local values = {pcall(GetFactionInfoByID, id)}
        if values[1] then name, bonus = RewardValue(values[2]), RewardValue(values[16]) end
    end
    local friendName = friend and RewardValue(friend.name)
    if type(friendName) == "string" and friendName ~= "" then name = friendName end
    -- WoW may not name undiscovered factions. Keep the same language as
    -- other quest labels when falling back to the local Forever names.
    if type(name) ~= "string" or name == "" then
        local names = addon.foreverFactionNames and addon.foreverFactionNames[id]
        if names then
            local locale = ReadAPIResult(addon.GetQuestLabelLocale) or ReadAPIResult(GetLocale)
            name = names[locale] or names.enUS
        end
    end
    return type(name) == "string" and name ~= "" and name or ("Faction #" .. id), bonus == true
end

local function QuestRewardTotals(id, summary)
    local reputation, precision = {}, 0
    local multiplier
    local rewards = RewardTable(ReadAPIResult(questData.Quest, id, "reputationReward"))
    for _, pair in ipairs(rewards or {}) do
        local entry = RewardTable(pair)
        local factionId, amount = entry and RewardValue(entry[1]), entry and RewardValue(entry[2])
        if type(factionId) == "number" and type(amount) == "number" and amount ~= 0 then
            local name, bonus = RewardFaction(factionId)
            if amount > 0 then
                multiplier = multiplier or ReputationMultiplier()
                amount = amount * multiplier
            end
            if bonus then amount = amount * 2 end
            local sign = amount > 0 and "+" or "-"
            -- Keep fractional rewards while removing floating-point noise from bonuses.
            local thousandths = math.floor(math.abs(amount) * 1000 + 0.5)
            local whole = (BreakUpLargeNumbers or tostring)(math.floor(thousandths / 1000))
            local fraction = ("%03d"):format(thousandths % 1000):gsub("0+$", "")
            precision = math.max(precision, #fraction)
            reputation[#reputation + 1] = {name = name, sign = sign, whole = whole, fraction = fraction}
        end
    end
    if #summary == 0 and #reputation == 0 then return end
    if precision > 0 then
        for _, reward in ipairs(reputation) do
            reward.fraction = "." .. reward.fraction .. string.rep("0", precision - #reward.fraction)
        end
    end
    return {summary = table.concat(summary, "  ·  "), reputation = reputation}
end

-- Share the journal's character-adjusted amounts, localized names and
-- fractional reputation formatting with the map.
function addon.GetPanReputationText(id)
    local totals = QuestRewardTotals(id, {})
    if not totals then return end
    local lines = {}
    for _, reward in ipairs(totals.reputation) do
        lines[#lines + 1] = reward.sign .. reward.whole .. reward.fraction .. " " .. reward.name
    end
    return table.concat(lines, " / "), lines
end

function addon.GetPanMoneyText(id)
    local money = ReadAPIResult(GetQuestLogRewardMoney, id)
    if type(money) == "number" and money > 0 and coinText then return coinText(money) end
end

local function AddQuestRewardRows(addRow, totals, fixed, choices, status)
    if totals then
        addRow("Rewards", "rewardHeading", nil, nil, nil, nil, totals)
    elseif #fixed > 0 or #choices > 0 or status then
        addRow("Rewards", "heading")
    else
        return
    end
    if #fixed > 0 and #choices > 0 then
        addRow(colorCodes.secondary .. "Guaranteed" .. "|r")
    end
    for _, item in ipairs(fixed) do
        local key = item.slot and "reward:" .. item.slot
        addRow(item.name, "item", item.icon, key, item.slot and item or nil)
    end
    if #choices > 0 then
        addRow(colorCodes.secondary .. "Choose one reward" .. "|r")
        for _, item in ipairs(choices) do
            addRow(item.name, "item", item.icon, "choice:" .. item.slot, item)
        end
    end
    if status then addRow(status) end
end

local function RewardStatus(self, id, slots)
    -- One final read covers late items even if no item event arrives. XP-only
    -- quests should neither show a loading message nor rebuild the page needlessly.
    local empty = slots.fixed.count == 0 and slots.choices.count == 0
    if slots.waiting == nil and (self.pending or slots.missing or empty) then
        slots.waiting = true
        C_Timer.After(3, function()
            if self.rewardSlots ~= slots then return end
            slots.waiting = false
            if not self.pending and not slots.missing then
                if self.itemCount > 0 or self.showQuestText or not self:IsShown() then return end
                if RewardItemCount(GetNumQuestLogRewards, id) == 0
                    and RewardItemCount(GetNumQuestLogChoices, id) == 0 then return end
            end
            self.pending = false
            self:Refresh()
        end)
    end
    -- Requesting quest data alone doesn't mean there are rewards. Only add
    -- a loading row when WoW has reported an item slot we can't display yet.
    if slots.missing then
        return slots.waiting and "Loading rewards…" or "Item reward data unavailable"
    end
end

-- Questie locations usually read "contact, place". Keep free-form directions and coordinates intact.
local function LocationText(location, dungeon)
    local contact, place
    if location then contact, place = location:match("^([^,(\n]+), (.+)$") end
    contact = contact or location
    if dungeon then
        local dungeonText = SymbolMarkup(symbols.dungeon, 18) .. " " .. dungeon.name
        place = place and (place .. " · " .. dungeonText) or dungeonText
    end
    if place then place = colorCodes.secondary .. place .. "|r" end
    return contact, place
end

local function AddQuestLocations(preview, addRow)
    local pickup, pickupPlace = LocationText(preview.pickup, preview.pickupDungeon)
    local turnIn, turnInPlace = LocationText(preview.turnIn)
    if not (pickup or pickupPlace or turnIn) then return end
    local shared = preview.pickup and preview.pickup == preview.turnIn
    if (pickup or pickupPlace) and turnIn and not shared then
        addRow("Pickup", "heading", nil, nil, nil, nil, "Turn in")
        local function LocationColumn(contact, place)
            return contact and place and (contact .. "\n" .. place) or contact or place
        end
        addRow(LocationColumn(pickup, pickupPlace), "detailValue", nil, nil, nil, nil, LocationColumn(turnIn, turnInPlace))
    else
        local heading = shared and "Pickup & turn-in" or (pickup or pickupPlace) and "Pickup" or "Turn in"
        local contact, place = pickup or turnIn, pickupPlace or turnInPlace
        addRow(heading, "heading")
        addRow(contact or place, "detailValue", nil, nil, nil, nil, contact and place)
    end
end

local function WatchQuestParty(self, id)
    if not id then
        if self.partyTicker then self.partyTicker:Cancel() end
        self.partyTicker, self.partyProgress = nil, nil
        return
    end
    self.partyProgress = addon.FieldTracker:GetPartyProgress(id, false, nil, JournalPartyObjectives)
    if not self.partyTicker then
        self.partyTicker = C_Timer.NewTicker(0.5, function()
            local progress = addon.FieldTracker:GetPartyProgress(self.questId, false, nil, JournalPartyObjectives)
            if (progress and progress.key) ~= (self.partyProgress and self.partyProgress.key) then self:Refresh() end
        end)
    end
end

-- The log's localized status belongs to the row. The page has a live icon.
local function WithoutLogStatus(name)
    local translate = addon.TranslateQuestLabel
    for _, state in ipairs({"Complete", "Failed"}) do
        local suffix = " " .. translate("(") .. translate(state) .. translate(")")
        if name:sub(-#suffix) == suffix then return name:sub(1, -#suffix - 1) end
        suffix = " (" .. state .. ")"
        if name:sub(-#suffix) == suffix then return name:sub(1, -#suffix - 1) end
    end
    return name
end

local function PreviewStatus(id)
    if not questData.IsReady() or not addon.IsDungeonCharacterReady() then return end
    local name = questData.Quest(id, "name")
    if (issecretvalue and issecretvalue(name)) or type(name) ~= "string" or name == "" then return end
    local state = addon.GetQuestListState(id)
    if not state then return "available" end
    if state == "locked" then return state end
end

-- The native ready flag can lag behind the last objective. A cached turn-in
-- alone cannot promote a partial list or an intermediate quest stage.
local function FinishedLogObjectives(id)
    if ReadAPIResult(questLog.IsFailed, id) ~= false then return end
    local rows, slots = addon.ReadLocationObjectives(id)
    if not rows or slots == 0 then return end
    for i = 1, slots do
        local row = rows[i]
        if not row or (issecretvalue and (issecretvalue(row.finished) or issecretvalue(row.numFulfilled)
            or issecretvalue(row.numRequired))) or row.finished ~= true then return end
        if (row.numFulfilled ~= nil or row.numRequired ~= nil)
            and (type(row.numFulfilled) ~= "number" or type(row.numRequired) ~= "number") then return end
    end
    return addon.IsQuestReadyForTurnIn(id)
end

local function QuestPageTitle(name, id, quest, accepted, credit)
    name = addon.GetQuestStyleTitle(id, name, true, false, true, accepted and addon.displayedQuestFocus == id)
    local state
    if accepted then
        local status = addon.GetQuestLogState(id, quest, true)
        if status == 0 and ReadAPIResult(FinishedLogObjectives, id) then status = 1 end
        state = status == -1 and "locked" or status == 1 and "ready" or "active"
    elseif credit then
        state = "completed"
    elseif accepted == false then
        state = ReadAPIResult(PreviewStatus, id)
    end
    if not state then return name end
    local icon = SymbolMarkup(QuestStatusIcon(state), 18, id)
    if credit and credit ~= id then icon = icon .. addon.QuestStatusIconMarkup("chain") end
    return icon .. " " .. name
end

local function AddQuestDetailRows(self, id, addRow, addReputationBar)
    local quest, accepted = DisplayQuest(id)
    -- Never label an active repeat or an unreadable log as a past hand-in.
    local credit = accepted == false and addon.GetTurnedInQuestID(id)
    local title = QuestPageTitle(self.plainName, id, quest, accepted, credit)
    if title and nameText:GetText() ~= title then nameText:SetText(title) end
    local dungeonRoute, chainRoot = self:GetQuestChain()
    local minimumLevel = addon.GetQuestMinimumLevel(id, dungeonRoute)
    local levelRequirement = minimumLevel and minimumLevel > 0 and ("Requires level " .. minimumLevel)
    local zoneName = ZoneName(id, quest)
    local weekly = weeklyQuests[id]
    if weekly and not zoneName then zoneName = "Booty Bay" end
    local details = ReadAPIResult(addon.GetQuestTooltipDetails, {id})
    local label = addon.GetQuestStyleLabel(id, details and details[id])
    if label then zoneName = zoneName and (zoneName .. "  ·  " .. label) or label end
    local zoneWidth = detailContentWidth
    zone:SetWidth(zoneWidth)
    zone:SetMaxLines(0)
    if zoneName and levelRequirement then
        zone:SetText(zoneName .. "  ·  " .. levelRequirement)
        if zone:GetUnboundedStringWidth() > zoneWidth then
            zone:SetText(zoneName .. "\n" .. levelRequirement)
        end
    else
        zone:SetText(zoneName or levelRequirement or "Zone unavailable")
    end
    self.loaded = self.loaded or ReadAPIResult(rewardDataAvailable, id) == true
    if self.followUpList then
        WatchQuestParty(self, nil)
        addRow("Follow-up quests", "heading")
        for _, nextQuest in ipairs(self.followUps) do
            addRow(nextQuest.text, "quest", QuestStatusIcon(addon.GetQuestListState(nextQuest.id)),
                "quest:" .. nextQuest.id, nil, nextQuest)
        end
        return
    end
    local description, objectives = BlizzardQuestText(id)
    self.hasQuestText = description ~= nil
    if not self.hasQuestText then self.showQuestText = false end
    WatchQuestParty(self, accepted and not self.showQuestText and id)
    if self.showQuestText then
        addRow("Quest text", "heading")
        addRow(description)
        return
    end

    local preview = dungeonRoute and addon.GetDungeonQuestPreview(dungeonRoute, id, chainRoot)
    local override = addon.foreverDungeonQuestOverrides[id]
    local objectiveNote = preview and preview.objectiveNote or override and override.objectiveNote
    -- Completion and party-only rows can omit the player's actual quest instructions.
    local progress = self.partyProgress
    local text
    if not (progress and progress.hasPlayerObjectives) then
        text = Objectives(id, quest, preview and preview.objective, objectives, credit)
    end
    if text or progress or objectiveNote then addRow("Objectives", "heading") end
    if text and (not progress or text ~= missingObjectives) then addRow(text) end
    for i, group in ipairs(progress or {}) do
        if group.title then addRow(group.title, i > 1 and "partyObjective" or nil) end
        for j, row in ipairs(group) do
            local style = not group.title and j == 1 and "partyStatus" or "detailValue"
            addRow("   " .. row.name, style, nil, nil, nil, nil, row.value)
        end
    end
    if objectiveNote then addRow(objectiveNote) end
    if weekly then
        addRow("Pickup & turn-in", "heading")
        addRow("Pix Xizzix, Booty Bay")
    end
    local pickupReminder = preview and preview.pickupReminder or addon.GetDungeonPickupReminder(id)
    if pickupReminder then addRow(pickupReminder) end
    if preview then
        AddQuestLocations(preview, addRow)
        if preview.position then
            addRow("Quest chain", "heading")
            if preview.chainName then
                addRow(preview.chainName, "detailValue", nil, nil, nil, nil, colorCodes.secondary .. preview.position .. "|r")
            else
                addRow(preview.position)
            end
            if preview.progress and preview.progress ~= levelRequirement then addRow(preview.progress) end
        end
    end

    local requirement = preview and preview.requirement or override and override.requirement
    local prerequisite = preview and preview.prerequisite
    local reputation = addon.GetQuestReputationProgress(id)
    local requiredClasses, classCount
    if preview then requiredClasses, classCount = addon.GetQuestClassRequirements(preview.requiredClasses, true, "\n") end
    if requiredClasses or prerequisite or requirement or (reputation and reputation.name) then
        addRow("Requirements", "heading")
        local function AddFact(label, value)
            addRow(label, "fact", nil, nil, nil, nil, value)
        end
        if requiredClasses then AddFact(classCount == 1 and "Class" or "Classes", requiredClasses) end
        if prerequisite and prerequisite ~= requirement then AddFact("Prerequisite", prerequisite) end
        if reputation and reputation.name then
            if reputation.fraction and reputation.label and ColoredProgressBarMixin then
                addReputationBar(reputation)
            else
                local text = {reputation.name}
                text[#text + 1] = ReputationStandingText(reputation)
                text[#text + 1] = reputation.label
                AddFact("Reputation", table.concat(text, " · "))
            end
        elseif requirement then
            addRow(requirement)
        end
    end

    self.rewardSlots = self.rewardSlots or {fixed = {}, choices = {}}
    local slots = self.rewardSlots
    local summary, fixed, choices = Rewards(id, self.loaded, slots)
    AddQuestRewardRows(addRow, QuestRewardTotals(id, summary), fixed, choices, RewardStatus(self, id, slots))
    if #self.followUps > 0 then
        addRow("Follow-up quests", "quest", symbols.chain, "followUps", nil, {followUps = true}, nil,
            colorCodes.heading .. #self.followUps .. "  ›|r")
    end
end

-- The expanded content lives in the selected row, inside its normal gold selector.
-- Reuse one body so two items can never be expanded together.
local function CreateItemBody()
    local padding = 9
    local body = addon.CreateFrame("Frame", "QuestItemBody", content)
    local icon = body:CreateTexture(nil, "ARTWORK")
    addon.SnapJournalTexture(icon)
    icon:SetSize(32, 32)
    icon:SetPoint("TOPLEFT")
    local function Label()
        local label = body:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        label:SetJustifyH("LEFT")
        label:SetJustifyV("TOP")
        return label
    end
    local name, kind, index = Label(), Label(), Label()
    name:SetPoint("TOPLEFT", 40, 0)
    kind:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -3)
    kind:SetTextColor(unpack(colors.secondary))
    index:SetPoint("TOPRIGHT")
    index:SetTextColor(unpack(colors.muted))
    local stats, left, right, tail = Label(), Label(), Label(), Label()

    -- Only split a complete list of set pieces. Preserve set bonuses, colors
    -- and all other tooltip lines at full width.
    local function SplitSet(text)
        local lines = {}
        for line in text:gmatch("[^\n]+") do lines[#lines + 1] = line end
        for i, line in ipairs(lines) do
            local count = tonumber(line:gsub("|r", ""):match("%(%d+/(%d+)%)%s*$"))
            if count and count >= 4 and i + count <= #lines then
                local mid = i + math.ceil(count / 2)
                return table.concat(lines, "\n", 1, i), table.concat(lines, "\n", i + 1, mid),
                    table.concat(lines, "\n", mid + 1, i + count), table.concat(lines, "\n", i + count + 1)
            end
        end
        return table.concat(lines, "\n")
    end

    local function Block(label, text, x, y, width, spacing)
        if not text or text == "" then label:Hide() return 0 end
        label:SetPoint("TOPLEFT", x, -y)
        label:SetWidth(width)
        label:SetSpacing(spacing)
        label:SetText(text)
        label:Show()
        return math.ceil(label:GetStringHeight())
    end

    function body:Display(row, number, text, room)
        self:ClearAllPoints()
        self:SetParent(row)
        self:SetPoint("CENTER")
        room = math.max(1, room - 2 * padding)
        addon.SetJournalIconTexture(icon, row.reward.icon)
        name:SetText(row.text:GetText())
        kind:SetText(row.reward.typeText or "")
        index:SetText(card.itemCount > 1 and ("%d / %d"):format(number, card.itemCount) or "")
        local function Layout(scale, compact)
            body:SetScale(scale)
            local width = math.floor((detailContentWidth - 2 * padding) / scale)
            body:SetWidth(width)
            name:SetWidth(width - (card.itemCount > 1 and 102 or 40))
            kind:SetWidth(width - 40)
            local header = math.ceil(name:GetStringHeight())
            if row.reward.typeText then header = header + 3 + math.ceil(kind:GetStringHeight()) end
            local y = math.max(32, header) + (compact and 6 or 12)
            local before, first, second, after = text
            if compact then before, first, second, after = SplitSet(text) end
            y = y + Block(stats, before, 0, y, width, compact and 0 or 2)
            local column = math.floor((width - 10) / 2)
            local a = Block(left, first, 0, y, column, 0)
            local b = Block(right, second, column + 10, y, column, 0)
            y = y + math.max(a, b)
            y = y + Block(tail, after, 0, y, width, 0)
            body:SetHeight(y)
            return y
        end
        local height = Layout(1, false)
        if height > room then height = Layout(1, true) end
        if height > room then
            -- Reflow at the wider logical width before settling on a scale.
            local scale = math.sqrt(room / height)
            height = Layout(scale, true)
            if height * scale > room then body:SetScale(room / height) end
        end
        row.text:Hide()
        row.icon:Hide()
        row.description:Hide()
        row:EnableMouseWheel(true)
        self:Show()
        return math.ceil(height * body:GetScale()) + 2 * padding
    end
    return body
end

function card:UpdateChainViews()
    local current = self.trackShelf == "current"
    questLogSummary:SetText((current and colorCodes.heading or colorCodes.muted) .. "In Progress|r  ·  "
        .. (current and colorCodes.muted or colorCodes.heading) .. "Tracked|r")
end

do -- Keep the row and header helpers local to Refresh.
-- The marker already conveys the state. Preserve any repeat or pickup hint
-- that follows it, and leave the full status available to other views.
local function DungeonQuestHint(summary)
    if not summary or summary == "" then return end
    local status, hint = summary:match("^([^\n]-) · (.+)$")
    if not status then status, hint = summary:match("^(.-)\n(.+)$") end
    status = status or summary
    if status == "Available" or status == "In progress" or status == "Ready to turn in" or status == "Turned in" then
        return hint
    end
    return summary
end

local function AccessStepCount(quest)
    if not quest.expandable then return end
    local position = quest.state == "completed" and quest.stepCount or quest.stepNumbers[quest.currentStepId]
    if position then return ("%d / %d"):format(position, quest.stepCount) end
end

local function LayoutAccessHeader(self, item, quest)
    local header = self.accessHeader
    if not header then
        header = addon.CreateFrame("Frame", "QuestAccessHeader", self)
        self.accessHeader = header
        header:SetPoint("TOPLEFT", 20, -16)
        header:SetWidth(detailContentWidth)
        header.range = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        header.progress = header:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        header.place = header:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        header.place:SetJustifyH("LEFT")
        header.place:SetTextColor(unpack(colors.secondary))
        header.rule = addon.CreateQuestSectionDivider(header, detailContentWidth)
        header.usage = header:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        header.usage:SetPoint("TOPLEFT", header.rule, "BOTTOMLEFT", 0, -7)
        header.usage:SetWidth(detailContentWidth)
        header.usage:SetJustifyH("LEFT")
        header.usage:SetTextColor(unpack(colors.questTitle))
    end
    header:Show()
    local _, areas = addon.GetDungeonCatalogue()
    local range = item.raid or areas[item.areas[1]]
    header.range:SetText(range and range.levels or "")
    if range then header.range:SetTextColor(DungeonLevelColor(range)) end
    nameText:SetPoint("TOPRIGHT", -34 - math.ceil(header.range:GetUnboundedStringWidth()) - 8, -16)
    local titleHeight = math.ceil(nameText:GetStringHeight())
    header.range:SetPoint("RIGHT", header, "TOPRIGHT", 0, -titleHeight / 2)

    local expanded = quest and quest.expandable and self.expandedQuest == quest.id
    local count = expanded and AccessStepCount(quest)
    local progress = expanded and (quest.state == "completed" and "Turned in" or count and "Step " .. count)
    header.progress:SetText(progress or "")
    header.progress:SetShown(not not progress)
    if progress then header.progress:SetTextColor(unpack(colors[quest.listState] or colors.secondary)) end
    local place = item.place
    if item.raid then place = ("%s  ·  %s  ·  Level %d+"):format(place, self.chain.faction, self.chain.minimum) end
    header.place:SetText(place)
    local reserve = progress and math.ceil(header.progress:GetUnboundedStringWidth()) + 8 or 0
    header.place:SetWidth(detailContentWidth - reserve)
    header.place:SetPoint("TOPLEFT", 0, -titleHeight - 7)
    header.progress:SetPoint("TOPRIGHT", 0, -titleHeight - 7)
    local ruleTop = titleHeight + 14 + math.ceil(header.place:GetStringHeight())
    header.rule:SetPoint("TOPLEFT", 0, -ruleTop)
    header.usage:SetText(self.chain.access or item.use)
    local height = ruleTop + 8 + math.ceil(header.usage:GetStringHeight())
    header:SetHeight(height)
    self.accessTop = 16 + height + 8
end

-- Only move the button's anchor. Its original y remains the address for
-- controller navigation, Back, and recalculating the artwork inset.
function card:PositionDungeonChain(top)
    local header = self.chainHeader
    if not header then return end
    local height = header:GetHeight()
    local y = header.y
    if height + self.tallestStep <= scroll:GetHeight() then
        y = math.max(y, math.min(top, self.chainLast.y - height))
    end
    if self.chainTop ~= y then
        self.chainTop = y
        header:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        -- Avoid text fragments and mouse targets behind the pinned title.
        local edge = y + height
        for i = self.firstStepIndex, self.lastStepIndex do
            local step = rows[i]
            step:SetShown(step.y >= edge - 0.01)
        end
    end
end

function card:Refresh(resetScroll, restoredPosition, revealSelection)
    local id = self.questId
    -- Reflow quest text only while its scroll content is visible.
    if not (id or self.chain or self.dungeons or self.lootDungeon or self.trackShelf or self.questList or self.dungeonFilterMenu)
        or not self:IsShown() then return end
    self.refreshing = true
    if self.chainHeader then
        self.chainHeader:SetFrameLevel(self.chainLevel)
        self.chainHeader, self.chainLast, self.chainTop = nil, nil, nil
    end
    if self.trackShelf then self:UpdateChainViews() end
    local accessIndex = self.chain and self.chain.accessIndex
    local accessItem = self.chain and self.chain.accessItem
    if self.chain and self.chain.area == "onyxia" then
        for _, item in ipairs(addon.dungeonAccessItems) do
            if item.raid then accessItem = item break end
        end
    end
    self.accessTop = nil
    if self.accessHeader then self.accessHeader:Hide() end
    questLogStrip:SetShown(self.questList == true)
    questLogSummary:SetShown(self.questList == true or self.trackShelf ~= nil or accessIndex ~= nil)
    questLogSummary:SetTextColor(unpack(colors.secondary))
    local rowPool = self.trackShelf == "tracked" and trackedChainRows or defaultRows
    if rows ~= rowPool then
        for _, row in ipairs(rows) do row:Hide() end
        rows = rowPool
    end
    content:Show()
    scroll:Show()
    if self.itemBody then
        self.itemBody:GetParent():EnableMouseWheel(false)
        self.itemBody:Hide()
    end
    self.itemExtra = nil
    zone:SetMaxLines(1)
    if reputationBlock then reputationBlock:Hide() end
    local position = restoredPosition or resetScroll and 0 or scroll:GetVerticalScroll()
    local focused = self.focused
    local keepVisible = not resetScroll and focused and (focused.reward or focused.quest)
        and (restoredPosition ~= nil
            or (focused.y >= position and focused.y + focused:GetHeight() <= position + scroll:GetHeight()))
    local rowOffset, index, lastBottom = 0, 0
    local expandedHeader, lastExpandedStep
    local settings = QuestieControllerDetailsSettings
    local hideCompleted = self.dungeon and type(settings) == "table" and settings.hideCompletedDungeonQuests == true
    local summaryDungeon = self:GetSummaryDungeon()
    self.dungeonTracking = summaryDungeon and addon.GetDungeonTrackingInfo and addon.GetDungeonTrackingInfo(summaryDungeon)
    local reading = self:IsQuestPage()
    if not reading or self.questList then WatchQuestParty(self, nil) end
    wipe(focusRows)
    self.itemCount = 0
    local function Add(text, style, icon, key, reward, nextQuest, description, badges, stepColumns, chainProgress)
        if style == "prerequisite" and lastBottom and rows[index].style ~= "heading" then
            rowOffset = lastBottom + listHeight.stepGap
        elseif index > 0 and style == "group" then
            rowOffset = rowOffset + 8
        elseif index > 0 and (style == "heading" or style == "rewardHeading"
            or style == "partyObjective" or style == "partyStatus") then
            rowOffset = rowOffset + (reading and 8 or sectionGap)
        end
        if reward then self.itemCount = self.itemCount + 1 end
        index = index + 1
        rowOffset, lastBottom = AddRow(index, rowOffset, text, style, icon, key, reward, nextQuest,
            description, badges, stepColumns, chainProgress)
        return rows[index]
    end
    local function AddAccessItem(item, area, levelRange, heading)
        local usage = item.wingUse and item.wingUse[area] or item.use
        local title, subtitle = area and item.name or item.place, area and usage or item.name
        Add(title, "quest", ReadAPIResult(itemIcon, item.item), "access:" .. item.item,
            nil, {accessItem = item, accessLevelRange = levelRange, status = subtitle, zoneHeading = heading}, subtitle)
    end
    local measuredEntry, stepColumns
    local function AddChainStep(step, style, entry, tracked)
        local text = step.text
        local badges = {}
        local chainProgress
        local summary = step.summary or step.status
        if style == "prerequisite" then
            if entry ~= measuredEntry then
                stepColumns = MeasureStepColumns(entry)
                measuredEntry = entry
            end
            text = step.name
            summary = nil
        elseif accessItem then
            -- The expanded heading carries the current position. Finished chains
            -- still show their length next to the final quest.
            if not entry or step.state == "completed" then chainProgress = AccessStepCount(step) end
            if entry and step.listState ~= "locked" then summary = nil end
            -- The key and both quests can share a name (Seal of Ascension).
            -- Keep the actual quests selectable and distinguish the final hand-in.
            if entry and step.name == accessItem.name then
                for _, required in ipairs(step.prerequisites) do
                    if required.name == step.name then
                        text = (step.levelText and step.levelText .. " " or "") .. "Final step"
                        break
                    end
                end
            end
        elseif self.dungeon and step.expandable and not step.optional then
            -- A turned-in chain no longer has a current step. Keep it
            -- identifiable without replacing the state or pickup icons.
            local position = step.state == "completed" and step.stepCount
                or step.stepPosition and step.stepNumbers[step.currentStepId]
            local count = position and ("%d/%d"):format(position, step.stepCount)
            chainProgress = not count and dungeonChainIcon
                or step.listState == "chain" and count or dungeonChainIcon .. " " .. count
        elseif step.stepPosition then
            badges[#badges + 1] = ("%d/%d"):format(step.stepNumbers[step.currentStepId], step.stepCount)
        end
        local classSize = style == "prerequisite" and 16 or 18
        badges[#badges + 1] = addon.GetQuestClassRequirements(step.requiredClasses, false, nil, classSize)
        local accessParent = accessItem and style == "quest"
        local namedPickup = accessItem and style == "prerequisite" and step.pickupDungeon and step.objectiveDungeon
            and step.pickupDungeon.name == step.objectiveDungeon and entry.pickupDungeon == step.pickupDungeon
        if not namedPickup and (step.pickupDungeon or (style == "quest" and step.chainPickup)) then
            badges[#badges + 1] = style == "prerequisite" and dungeonStepIcon or dungeonPickupIcon
        end
        local guide = accessParent and not entry
        local notes = guide and {}
        if guide then summary = DungeonQuestHint(summary) end
        if namedPickup then
            text = text .. colorCodes.muted .. "  ·  " .. step.objectiveDungeon .. "|r"
        elseif step.objectiveDungeon and (not self.dungeon or step.objectiveDungeon ~= self.dungeon.name)
            and not (accessParent and entry) then
            local requirement = "Requires " .. step.objectiveDungeon
            if accessItem then requirement = colorCodes.questTitle .. requirement .. "|r" end
            if guide then
                notes[#notes + 1] = requirement
            else
                summary = summary and (summary .. "\n" .. requirement) or requirement
            end
        end
        local current = accessItem and (entry or step).currentStepId
        if current and (not entry or step.id == current) then
            local field = (accessParent and step.listState or step.state) == "ready" and "finishedBy" or "startedBy"
            local location = addon.GetQuestLocation(current, field)
            if location and accessParent then location = colorCodes.secondary .. location .. "|r" end
            if location and guide then
                notes[#notes + 1] = location
            elseif location then
                summary = summary and (summary .. "\n" .. location) or location
            end
        end
        if self.dungeon then summary = DungeonQuestHint(summary) end
        if step.optional then
            if entry.expandable then
                text = "Optional · " .. text
            elseif self.dungeon then
                summary = "Leads to " .. entry.name .. (summary and "\n" .. summary or "")
            else
                text = text .. "  ·  Leads to " .. entry.name
            end
        end
        local state = style == "quest" and step.grouped and not step.optional and (step.listState or "available") or step.state
        if style == "quest" and step.expandable then
            local target = addon.GetChainTrackTarget(self.chain, step)
            if target and addon.GetChainTracking(target.key) then badges[#badges + 1] = trackedChainBadge end
        end
        local key = tracked and (tracked.key .. ":" .. step.id) or ChainFocusKey(step.id, entry and entry.id)
        local rowQuest = tracked and {id = step.id, text = step.text, levelText = step.levelText, state = step.state, grouped = true, track = tracked} or step
        local icon = QuestStatusIcon(state)
        if step.optional and (not state or state == "available") then
            icon = self.dungeon and symbols.breadcrumb or symbols.note
        end
        local badgeText = #badges > 0 and table.concat(badges, "  ") or nil
        local row = Add(text, style, icon, key, nil, rowQuest, summary, badgeText,
            style == "prerequisite" and stepColumns or nil, chainProgress)
        if guide then
            -- Keep prose outside the clickable card. Scroll both as one reading area.
            if not accessItem.raid then notes[#notes + 1] = colorCodes.questTitle .. accessItem.source .. "|r" end
            for _, note in ipairs(notes) do
                rowOffset = rowOffset + 5
                Add(note, "accessNote")
                row.guideBottom = lastBottom
            end
        end
    end
    if self.allLoot then
        zone:SetText(self.lootDungeon.name)
        local scale = content:GetEffectiveScale()
        for _, entry in ipairs(self.allLoot) do
            entry.y = rowOffset
            entry.bound = nil
            local height = listHeight.double
            if not entry.reward then
                lootHeadingMeasure:SetText(entry.boss.name)
                height = math.max(listHeight.lootHeading, math.ceil(lootHeadingMeasure:GetStringHeight()))
            end
            entry.height = SnapRowSize(height, scale)
            rowOffset = rowOffset + entry.height + SnapRowSize(listHeight.gap, scale, 1)
            if entry.reward then
                focusRows[#focusRows + 1] = entry
                entry.canCompare = nil
            end
        end
        self.itemCount = #focusRows
    elseif self.boss then
        AddBossLootRows(self.boss, self.lootDungeon, Add)
    elseif self.lootDungeon then
        self.dungeonProgress = addon.GetDungeonQuestSummary(summaryDungeon)
        local roster = addon.GetDungeonBossRows(self.lootDungeon, self.dungeonProgress)
        self.bossRows, self.hasDungeonLoot = roster, false
        if #roster == 0 then Add("No bosses listed.") end
        for _, encounter in ipairs(roster) do
            local boss, index = encounter.boss, encounter.index
            if #(boss.loot or {}) + #(boss.shared or {}) > 0 then self.hasDungeonLoot = true end
            local facts = BossSummary(boss)
            if encounter.priority then facts = SymbolMarkup(symbols[encounter.priority], 14) .. " " .. facts end
            Add(boss.name, "quest", symbols.boss, "boss:" .. index, nil, {boss = boss, bossIndex = index}, facts)
        end
        revealSelection = true
    elseif type(self.questList) == "table" then
        for _, quest in ipairs(self.questList) do
            Add(quest.label, "quest", symbols.available, quest.id, nil, quest)
        end
    elseif self.questList then
        UpdateQuestLogSummary(AddQuestLogRows(Add))
    elseif self.trackShelf then
        local current = self.trackShelf == "current"
        local chains = current and addon.GetCurrentChains() or addon.GetTrackedChains()
        if #chains == 0 then
            Add(current and "No quest chains in your log."
                or "To track a chain, select it in In Progress and press Y.")
        end
        for _, chain in ipairs(chains) do
            local step = chain.current
            local tracked = chain.saved or addon.GetChainTracking(chain.key)
            local badges = chain.stepPosition
            if tracked then badges = (badges or "") .. trackedChainBadge end
            local state = step and step.state
            if step and not state and step.id ~= chain.root then state = "chain" end
            local expanded = self:IsShelfChainExpanded(chain) and chain.group
            local status = chain.status
            if expanded and chain.route and chain.route.area ~= "onyxia" and chain.route.area ~= "quest" then
                status = status .. "\n" .. colorCodes.secondary .. chain.route.name .. "|r"
            end
            Add(chain.label, "quest", step and QuestStatusIcon(state) or symbols.chain,
                chain.key, nil, {
                id = step and step.id or chain.root, text = step and (step.text or step.name) or chain.label, track = chain,
                chainHeader = true, grouped = true, listState = step and step.state,
            }, status, badges)
            if expanded then
                local header = rows[index]
                for _, required in ipairs(chain.group.prerequisites) do
                    AddChainStep(required, "prerequisite", chain.group, chain)
                end
                AddChainStep(chain.group, "prerequisite", chain.group, chain)
                if current then expandedHeader, lastExpandedStep = header, rows[index] end
            end
        end
    elseif self.dungeonFilterMenu then
        zone:SetText("")
        local filters = GetDungeonFilters()
        for _, option in ipairs(dungeonFilterOptions) do
            local key, label = option[1], option[2]
            Add(label, "quest", nil, "dungeonFilter:" .. key, nil, {
                dungeonFilter = key, filterState = filters and filters[key] and "On" or "Off",
            })
        end
        if self:GetDungeonFilterCount() > 0 then
            Add("Clear all filters", "quest", nil, "dungeonFilter:clear", nil,
                {dungeonFilter = "clear"})
        end
    elseif self.dungeons then
        local filters = self.filterDungeonList and GetDungeonFilters()
        local level = filters and UnitLevel and UnitLevel("player")
        for _, dungeon in ipairs(self.dungeons) do
            local entry = DungeonListEntry(dungeon, filters, level)
            if entry then Add(dungeon.name, "quest", symbols.dungeon, "dungeon:" .. dungeon.id, nil, entry) end
        end
        if index == 0 then
            Add("No dungeons match your filters.")
        end
    elseif accessIndex then
        local _, areas = addon.GetDungeonCatalogue()
        questLogSummary:SetText(#accessIndex .. (#accessIndex == 1 and " destination" or " destinations"))
        for _, raid in ipairs({false, true}) do
            local items = {}
            for _, item in ipairs(accessIndex) do
                if (item.raid ~= nil) == raid then items[#items + 1] = item end
            end
            if #items > 0 then
                local heading = Add(raid and "Raid access" or "Dungeon access", "group", nil, nil, nil, nil, tostring(#items))
                for i, item in ipairs(items) do
                    AddAccessItem(item, nil, item.raid or areas[item.areas[1]], i == 1 and heading or nil)
                end
            end
        end
    elseif self.chain and self.chain.sourceGuide then
        local item = self.chain.sourceGuide
        Add(self.chain.usage)
        Add(item.source)
    elseif self.chain then
        if self.dungeon and not self.chain.grouped then self.chain = addon.GetDungeonRoute(self.dungeon) end
        local steps, _, groups = addon.GetDungeonChainSteps(self.chain)
        self.dungeonProgress = groups
        if accessItem then
            LayoutAccessHeader(self, accessItem, groups and groups.quests[1])
        elseif self.chain.faction then
            zone:SetText(("%s  ·  Starts at level %d"):format(self.chain.faction, self.chain.minimum))
        elseif self.chain.area ~= "quest" then
            zone:SetText(groups and ("Dungeon quests · %d"):format(groups.total or #groups.quests)
                or "Unverified Questie zone list")
        end
        if self.dungeon then
            for _, item in ipairs(addon.GetDungeonAccessItems(self.dungeon.id) or {}) do
                AddAccessItem(item, self.dungeon.id)
            end
            for _, weekly in ipairs(addon.GetDungeonWeeklyQuests(self.dungeon.id)) do
                local state = "available"
                if addon.IsQuestInLog(weekly.id) then
                    local status = addon.GetQuestLogState(weekly.id)
                    state = status == -1 and "locked" or status == 1 and "ready" or "active"
                end
                Add(weekly.text, "quest", QuestStatusIcon(state), weekly.id, nil, weekly, "Weekly  ·  Collect " .. weekly.objective)
            end
        end
        local beforeQuests = index
        if groups then
            local expandedQuest
            for _, quest in ipairs(groups.quests) do
                if not hideCompleted or quest.state ~= "completed" then
                    local expanded = quest.expandable and self.expandedQuest == quest.id
                    AddChainStep(quest, "quest", expanded and quest or nil)
                    if expanded then
                        expandedHeader = rows[index]
                        expandedQuest = quest.id
                        local firstStep = index + 1
                        self.tallestStep = 0
                        for _, step in ipairs(quest.prerequisites) do
                            AddChainStep(step, "prerequisite", quest)
                            lastExpandedStep = rows[index]
                            if self.dungeon then
                                self.tallestStep = math.max(self.tallestStep, lastExpandedStep:GetHeight())
                            end
                        end
                        if self.dungeon and lastExpandedStep then
                            self.chainLevel = expandedHeader:GetFrameLevel()
                            expandedHeader:SetFrameLevel(self.chainLevel + 1)
                            self.firstStepIndex, self.lastStepIndex = firstStep, index
                            self.chainHeader, self.chainLast = expandedHeader, lastExpandedStep
                        end
                    end
                end
            end
            self.expandedQuest = expandedQuest
            local headingAdded
            for _, quest in ipairs(groups.quests) do
                if not quest.expandable and (not hideCompleted or quest.state ~= "completed") then
                    for _, breadcrumb in ipairs(quest.prerequisites) do
                        if not headingAdded then
                            Add(self.dungeon and "Optional quests" or "Optional breadcrumbs", "heading")
                            headingAdded = true
                        end
                        AddChainStep(breadcrumb, self.dungeon and "quest" or "prerequisite", quest)
                    end
                end
            end
        else
            for _, step in ipairs(steps) do
                if not hideCompleted or step.state ~= "completed" then AddChainStep(step, "quest") end
            end
        end
        if index == beforeQuests then
            local hasQuests = groups and #groups.quests > 0 or not groups and #steps > 0
            Add(hasQuests and "All dungeon quests turned in." or self.dungeon and not groups
                and (questData.unavailable and "Quest data unavailable." or "Loading quests…")
                or "No quests listed for your character")
        end
    else
        AddQuestDetailRows(self, id, Add, function(reputation)
            rowOffset, lastBottom = AddReputationProgress(rowOffset, reputation)
        end)
    end
    for i = index + 1, #rows do
        rows[i].lootEntry = nil
        rows[i]:Hide()
    end
    -- Keep the final gap when sizing the panel, but stop scrolling at the last quest row.
    local contentHeight = (reading or summaryDungeon or self.accessTop) and lastBottom or rowOffset
    self.bottomPadding = rowOffset - contentHeight
    if not summaryDungeon and self.dungeonRowCount then addon.SetDungeonArtwork(dungeonBanner, nil) end
    self.dungeonRowCount, self.dungeonRowInset = summaryDungeon and index or nil, 0
    content:SetHeight(math.max(1, contentHeight))
    local selected
    for i, row in ipairs(focusRows) do
        if row.key == self.focusKey then
            selected = row
            if row.reward and row.key == self.expandedLootKey then
                local tile = self.allLoot and BindDungeonLoot(1, row) or row
                local text, canCompare = ItemStats(row.reward, self.questId, self.compareKey == row.key)
                row.canCompare = not not canCompare
                if not canCompare then self.compareKey = nil end
                -- Measure the collapsed list with its actual header and footer first.
                self:SelectRow(row)
                self:FitToContent()
                local room = self:GetAvailableHeight() - self.contentTop - detailBottom - 6
                self.itemBody = self.itemBody or CreateItemBody()
                local height = SnapRowSize(self.itemBody:Display(tile, i, text, room), tile:GetEffectiveScale())
                self.itemExtra = height - row:GetHeight()
                tile:SetHeight(height)
                if self.allLoot then row.height = height end
                local list = self.allLoot or rows
                for j = 1, self.allLoot and #list or index do
                    local following = list[j]
                    if following.y > row.y then
                        following.y = following.y + self.itemExtra
                        if not self.allLoot then following:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -following.y) end
                    end
                end
                content:SetHeight(contentHeight + self.itemExtra)
                revealSelection = true
            end
            break
        end
    end
    if not self.itemExtra then self.expandedLootKey, self.compareKey = nil, nil end
    self:FitToContent()
    scroll:UpdateScrollChildRect()
    self:SetScroll(position)
    if not selected and hideCompleted and self.focusKey then
        local top = scroll:GetVerticalScroll()
        for _, row in ipairs(focusRows) do
            if row.y + row:GetHeight() > top then
                selected = row
                break
            end
        end
    end
    if not selected then
        if self.lootDungeon or self.dungeonFilterMenu
            or (self.filterDungeonList and (self.focusKey or resetScroll)) then
            selected = focusRows[1]
            revealSelection = true
        elseif self.trackShelf or self.questList or (resetScroll and scroll:GetVerticalScrollRange() == 0) then
            selected = focusRows[1]
        elseif reading and resetScroll and not restoredPosition then
            -- Start at the objectives even if the first reward is far below them.
            local first = focusRows[1]
            if first and first.y + first:GetHeight() <= scroll:GetHeight() then selected = first end
        end
    end
    self:SelectRow(selected)
    if selected and (keepVisible or revealSelection or resetScroll and self.boss) then
        local lastStep = revealSelection and selected == expandedHeader and lastExpandedStep
        self:ScrollToRow(selected, lastStep)
    end
    self.refreshing = false
    self:PositionDungeonChain(scroll:GetVerticalScroll())
    if not resetScroll then
        self:ClearFocusOutsideView(scroll:GetVerticalScroll())
    end
    self:UpdateVisibleArtwork()
end

end

function card:UsesCompactHeader()
    return self.trackShelf or self.questList or self.dungeonFilterMenu
        or self.chain and self.chain.area == "quest" and not self.chain.accessItem
end

function card:UpdateKeyHint()
    local dungeon = self:GetSummaryDungeon()
    local reading = self:IsQuestPage()
    zone:SetShown(not (self.dungeons or dungeon or self.accessTop or self:UsesCompactHeader()))
    if reading then
        zone:SetPoint("TOPLEFT", nameText, "BOTTOMLEFT", 0, -9)
    else
        zone:SetPoint("TOPLEFT", 20, self.lootDungeon and -49 or -58)
    end
    zone:SetWidth(self.boss and 270 or (reading or self.lootDungeon) and detailContentWidth or 238)
    local showBoss = self.boss ~= nil
    bossMeta:SetShown(showBoss or self.allLoot ~= nil)
    bossRule:SetShown(showBoss or self.allLoot ~= nil)
    dragHeader:SetShown(not self.anchorToPreview)
    bossHeaderPortrait:SetShown(showBoss)
    showBossHeaderBorder(showBoss)
    dungeonSummary:SetShown(not not dungeon)
    local canScroll = scroll:GetVerticalScrollRange() > 0
    if scrollBar then scrollBar:SetShown(canScroll) end
    local destination = reading and self.hasQuestText and (self.showQuestText and "Hide quest text" or "Quest text")
    if self.hint then
        local row = self.focused
        local action = row and (row.reward and (self.expandedLootKey == row.key and "Collapse item" or "Expand item")
            or row.quest and (row.quest.boss and "Loot" or row.quest.followUps and "Open" or "Details"))
        -- A single row can still be activated, but once focused it has no neighbour.
        local canSelect = #focusRows > 1 or (#focusRows == 1 and not row)
        local guide = self.accessTop and #focusRows == 1 and row
        local guideHeight = guide and (guide.guideBottom and guide.guideBottom - guide.y or guide:GetHeight())
        if guide then canSelect = guideHeight > scroll:GetHeight() end
        if self.expandedLootKey then canSelect = self.itemCount > 1 end
        local bottom = detailFooter:SetPrompts(self.hint(action, destination, canScroll, canSelect)) + 10
        if bottom ~= detailBottom then
            detailBottom = bottom
            local refreshing = self.refreshing
            self.refreshing = true
            self:FitToContent()
            scroll:UpdateScrollChildRect()
            local nowScrollable = scroll:GetVerticalScrollRange() > 0
            if scrollBar then scrollBar:SetShown(nowScrollable) end
            if nowScrollable ~= canScroll or guide then
                -- Entering from a shorter footer can make the first page scrollable.
                if guide then canSelect = guideHeight > scroll:GetHeight() end
                detailFooter:SetPrompts(self.hint(action, destination, nowScrollable, canSelect))
            end
            self.refreshing = refreshing
        end
    end
end

-- Give WoW a head start on the highlighted quest without requesting every
-- row passed during a scroll. Rebuilding the same list keeps its request.
local function PrefetchRewards(self, row)
    if not questLog.RequestLoadQuestByID or not rewardDataAvailable then return end
    local id = row and row.quest and row.quest.id
    if issecretvalue and issecretvalue(id) then id = nil end
    if self.rewardPrefetch and self.rewardPrefetch.id == id then return end
    self.rewardPrefetch = nil
    if type(id) ~= "number" or id <= 0 then return end
    local request = {id = id}
    self.rewardPrefetch = request
    C_Timer.After(0.15, function()
        if self.rewardPrefetch ~= request or not self:IsShown() then return end
        if ReadAPIResult(rewardDataAvailable, id) ~= false then return end
        request.sent = GetTime()
        if not pcall(questLog.RequestLoadQuestByID, id) then request.sent = nil end
    end)
end

function card:SelectRow(row, revealSelection)
    if self.allLoot then
        row = row and (row.lootEntry or row)
        bossMeta:SetText(row and row.boss.name or "")
    end
    if self.focusKey ~= (row and row.key) then HideReward() end
    self.focused, self.focusKey = row, row and row.key
    if self.followUpList then
        local id = row and row.quest and row.quest.id
        self.hasQuestText = id ~= nil and BlizzardQuestText(id) ~= nil
    end
    PrefetchRewards(self, row)
    for _, tile in ipairs(rows) do
        addon.SetJournalSelected(tile, (tile.lootEntry or tile) == row)
    end
    self:UpdateKeyHint()
    if revealSelection and row then self:ScrollToRow(row, nil, self.boss ~= nil) end
end

local function ClampDetailScroll(position)
    return math.max(0, math.min(position, scroll:GetVerticalScrollRange()))
end

lootScroll:SetScript("OnUpdate", function(self, elapsed)
    local top = scroll:GetVerticalScroll()
    local distance = self.target - top
    local remaining = math.abs(distance)
    local amount = math.min(remaining, self.speed * elapsed)
    self.updating = true
    scroll:SetVerticalScroll(amount == remaining and self.target
        or top + (distance < 0 and -amount or amount))
    self.updating = false
    if amount == remaining then self:Hide() end
end)

function card:SetScroll(position, smooth)
    local target = ClampDetailScroll(position)
    local distance = math.abs(target - scroll:GetVerticalScroll())
    if smooth and distance > 0 then
        lootScroll.target = target
        lootScroll.speed = math.max(lootScrollSpeed, distance * 5)
        lootScroll:Show()
    else
        lootScroll:Hide()
        scroll:SetVerticalScroll(target)
    end
end

function card:ClearFocusOutsideView(top)
    local row = self.focused
    local bottom = top + scroll:GetHeight()
    if self.boss or self.expandedLootKey then return end
    local function Visible(tile)
        local y = tile == self.chainHeader and self.chainTop or tile.y
        if self.chainHeader and tile.style == "prerequisite" and not tile:IsShown() then return false end
        return y < bottom and (tile.guideBottom or y + tile:GetHeight()) > top
    end
    if row and Visible(row) then return end
    if self.dungeons or self.dungeon or self.lootDungeon or self.trackShelf or self.questList or self.dungeonFilterMenu
        or (self.chain and self.chain.accessIndex) then
        local step = row and row.y >= bottom and -1 or 1
        local first, last = 1, #focusRows
        if step < 0 then first, last = last, first end
        for index = first, last, step do
            local visible = focusRows[index]
            if Visible(visible) then
                self:SelectRow(visible)
                return
            end
        end
    end
    if row then self:SelectRow(nil) end
end

scroll:HookScript("OnVerticalScroll", function(_, offset)
    if not lootScroll.updating then lootScroll:Hide() end
    if card:IsShown() and not card.refreshing then
        card:PositionDungeonChain(offset)
        card:ClearFocusOutsideView(offset)
        card:UpdateVisibleArtwork()
    end
end)

function card:ScrollBy(step)
    local position = scroll:GetVerticalScroll()
    self:SetScroll(position + step)
    return scroll:GetVerticalScroll() ~= position
end

function card:ScrollToRow(row, lastRow, smooth)
    local top, height = scroll:GetVerticalScroll(), scroll:GetHeight()
    if row.quest and row.quest.zoneHeading then
        lastRow, row = row, row.quest.zoneHeading
    end
    local bottomRow = lastRow or row
    local bottom = bottomRow.guideBottom or bottomRow.y + bottomRow:GetHeight()
    if lastRow then
        -- Reveal both rows, keeping the heading visible if the span exceeds the viewport.
        self:SetScroll(math.min(row.y, math.max(top, bottom - height)))
    elseif self.chainHeader and row.style == "prerequisite" and self.chainHeader:GetHeight() + self.tallestStep <= height
        and row.y < top + self.chainHeader:GetHeight() then
        self:SetScroll(row.y - self.chainHeader:GetHeight())
    elseif self.accessTop and row.y <= top and bottom >= top + height then
        -- Back already restored the reading position inside this guide.
        return
    elseif bottom - row.y > height or row.y < top then
        self:SetScroll(row.y, smooth)
    elseif bottom > top + height then
        self:SetScroll(bottom - height, smooth)
    end
end

local function SelectionTarget(current, step)
    if current then
        for i, row in ipairs(focusRows) do
            if row == current then
                return focusRows[i + step]
            end
        end
        return
    end

    local top = scroll:GetVerticalScroll()
    local bottom = top + scroll:GetHeight()
    local first, last = 1, #focusRows
    if step < 0 then first, last = last, first end
    for i = first, last, step do
        local row = focusRows[i]
        if (step > 0 and row.y + row:GetHeight() > top) or (step < 0 and row.y < bottom) then
            return row
        end
    end
end

function card:MoveSelection(step)
    -- Read the remainder of an oversized key guide before leaving its row.
    local row = self.accessTop and self.focused
    local bottom = row and (row.guideBottom or row.y + row:GetHeight())
    if row and bottom - row.y > scroll:GetHeight() then
        local top = scroll:GetVerticalScroll()
        local last = bottom - scroll:GetHeight()
        local distance = math.min(42, scroll:GetHeight() * 0.75)
        if step > 0 and top < last - 0.5 then
            self:SetScroll(math.min(last, top + distance))
            return
        elseif step < 0 and top > row.y + 0.5 then
            self:SetScroll(math.max(row.y, top - distance))
            return
        end
    end
    local target = SelectionTarget(self.focused, step)
    -- Up can reveal the banner even after a wheel scroll within the first
    -- row. Refreshes and Back should keep the saved scroll position.
    local first = focusRows[1]
    if self.dungeonRowCount and step < 0 and first and (target == first or self.focused == first)
        and first.y + first:GetHeight() <= scroll:GetHeight() then
        self:SelectRow(first)
        self:SetScroll(0)
    elseif target then
        self:SelectRow(target, true)
    end
end

function card:GetAdjacentQuestLogZones()
    if self.questList ~= true or not self.focused then return end
    local selectedZone = self.focused.quest.zoneName
    local zoneStarts, selectedIndex = {}, nil
    local lastZone
    for _, row in ipairs(focusRows) do
        local zoneName = row.quest.zoneName
        if zoneName ~= lastZone then
            zoneStarts[#zoneStarts + 1] = row
            if zoneName == selectedZone then selectedIndex = #zoneStarts end
            lastZone = zoneName
        end
    end
    if selectedIndex and #zoneStarts > 1 then
        return zoneStarts[selectedIndex - 1] or zoneStarts[#zoneStarts], zoneStarts[selectedIndex + 1] or zoneStarts[1]
    end
end

function card:MoveDungeonPage(direction)
    local current = self.focused
    if not (self.dungeons and current) then return end
    local target = current.y + direction * scroll:GetHeight()
    local best, distance
    for _, row in ipairs(focusRows) do
        local candidate = math.abs(row.y - target)
        if not distance or candidate < distance then best, distance = row, candidate end
    end
    if best then
        self:SelectRow(best)
        self:ScrollToRow(best)
    end
end

function card:BrowseVertically(step)
    local target = SelectionTarget(self.focused, step)
    local top = scroll:GetVerticalScroll()
    -- Focus a visible action. Otherwise, keep reading toward the next action.
    if target and target.y < top + scroll:GetHeight() and target.y + target:GetHeight() > top then
        self:SelectRow(target, true)
        return false
    end
    return self:ScrollBy(step * 42)
end

function card:BrowseItem(step)
    if not self.expandedLootKey then return end
    local target = SelectionTarget(self.focused, step)
    if target and target.reward then
        self.focusKey, self.expandedLootKey, self.compareKey = target.key, target.key, nil
        self:Refresh()
    end
end

function card:LoadQuest(id, name, previous)
    FinishWindowDrag(self)
    local prefetch = self.rewardPrefetch
    self.rewardPrefetch = nil
    self.rewardSlots, self.itemRefreshPending = nil, nil
    self.compareKey = previous and previous.compareKey
    self.questId = id
    self.questName = name
    self.chain = previous and previous.chain
    self.expandedQuest = previous and previous.expandedQuest
    self.dungeons = previous and previous.dungeons
    self.filterDungeonList = previous and previous.filterDungeonList
    self.dungeonFilterMenu = previous and previous.dungeonFilterMenu
    self.dungeon = previous and previous.dungeon
    self.otherDungeonTab = previous and previous.otherDungeonTab
    self.lootDungeon = previous and previous.lootDungeon
    self.allLoot = previous and previous.allLoot
    self.bossRows, self.hasDungeonLoot = nil, nil
    self.boss = previous and previous.boss
    self.bossIndex = previous and previous.bossIndex
    self.expandedLootKey = previous and previous.expandedLootKey
    self.trackShelf = previous and previous.trackShelf
    self.questList = previous and previous.questList
    self.questOrder = previous and previous.questOrder
    self.pinQuest, self.pinQuestActions = previous and previous.pinQuest, previous and previous.pinQuestActions
    self.returnToPinActions = previous and previous.returnToPinActions
    self.currentChainExpanded = previous and previous.currentChainExpanded
    self.questRoute = previous and previous.questRoute
    self.questChainRoot = previous and previous.questChainRoot
    self.dungeonBrowser = self.dungeons or self.dungeon or self.lootDungeon or self.trackShelf or self.dungeonFilterMenu
        or self.chain and self.chain.faction or self.history[1] and self.history[1].dungeons
    self:UpdatePosition()
    self.showQuestText = previous and previous.showQuestText
    self.followUpList = previous and previous.followUpList
    self.textReturn = previous and previous.textReturn
    self.focusKey = previous and previous.focus
    self.pending = false
    if not (self.chain or self.dungeons or self.lootDungeon or self.trackShelf or self.questList or self.dungeonFilterMenu) then
        self.followUps = addon.GetFollowUps(id)
        if self:CloseEmptyFollowUps() then return end
        self.loaded = ReadAPIResult(rewardDataAvailable, id) == true
        self.pending = not self.loaded and questLog.RequestLoadQuestByID ~= nil
    end
    self.plainName = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    if self:IsQuestPage() and not self.questList then self.plainName = WithoutLogStatus(self.plainName) end
    nameText:SetPoint("TOPRIGHT", self.boss and -103 or self:GetSummaryDungeon() and -94 or self:IsQuestPage() and -33 or -34, -16)
    -- Reserve a wrapped boss title on both tabs, even when the shorter name fits.
    self.bossTitleHeight = nil
    if self.dungeon then
        nameText:SetText(self.dungeon.name .. " · Bosses")
        self.bossTitleHeight = nameText:GetStringHeight()
    end
    local accessItem = self.chain and self.chain.accessItem
    nameText:SetText(accessItem and accessItem.name or self.chain and self.chain.name or self.plainName)
    self:Show()
    self:Refresh(true)
    if previous then
        self.refreshing = true
        self:SetScroll(previous.scroll)
        if self.focused then self:ScrollToRow(self.focused) end
        self.refreshing = false
        self:PositionDungeonChain(scroll:GetVerticalScroll())
        self:UpdateVisibleArtwork()
    end
    -- An outstanding request will deliver the same QUEST_DATA_LOAD_RESULT.
    -- Retry normally if it already failed or has gone unanswered.
    local inFlight = prefetch and prefetch.id == id and prefetch.sent and GetTime() - prefetch.sent < 3
    if self.pending and not inFlight and not pcall(questLog.RequestLoadQuestByID, id) then
        self.pending = false
        self:Refresh()
    end
end

function card:GetAvailableHeight()
    -- Size against the whole screen before adjusting the window position.
    return GetJournalScreenHeight(self) - 2 * journalMargin
end

function card:FitToHeight(desired, top)
    local room = self:GetAvailableHeight()
    local minimum = top + detailBottom + 16
    self:SetHeight(math.min(desired, math.max(minimum, room)))
    self:UpdatePosition()
end

local function FitDungeonRows(self, dungeon, room)
    -- The footer can trigger a second fit. Measure from the start of the list
    -- each time, including the actual gaps after wrapped rows and chain steps.
    local previous = self.dungeonRowInset
    local total = content:GetHeight() - previous
    local padded = total + self.bottomPadding
    local function FitRows(space, trim)
        if total <= space then return math.min(space, padded + 4) end
        for i = self.dungeonRowCount, 1, -1 do
            local edge = i == self.dungeonRowCount and padded or rows[i + 1].y - previous
            if i == 1 or (edge <= space + trim and rows[i].style ~= "heading") then
                -- A row that already fits does not need a shorter banner for its gap.
                if rows[i].y - previous + rows[i]:GetHeight() <= space then return math.min(space, edge) end
                return edge
            end
        end
    end

    -- Trim the artwork only to gain a complete row. On very short screens
    -- prioritize the first row, dropping the banner if it would be a sliver.
    local scale = content:GetEffectiveScale()
    local full = SnapRowSize(dungeonBannerHeight + dungeonBannerGap + 10, scale)
    local need = FitRows(room - full, 32)
    local trim = math.max(0, need - (room - full))
    local height = dungeonBannerHeight - trim
    local inset = 0
    if height >= 24 then dungeonBanner:SetHeight(height) end
    if height >= 24 and addon.SetDungeonArtwork(dungeonBanner, dungeon) then
        inset = SnapRowSize(full - trim, scale)
    else
        dungeonBanner:Hide()
        need = FitRows(room, 0)
    end
    if inset ~= previous then
        self.dungeonRowInset = inset
        self.chainTop = nil
        for i = 1, self.dungeonRowCount do
            local row = rows[i]
            row.y = row.y - previous + inset
            row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -row.y)
        end
        content:SetHeight(total + inset)
    end
    return math.min(room, need + inset)
end

function card:FitToContent()
    local dungeon = self:GetSummaryDungeon()
    local cap = (self.dungeons or (self.chain and self.chain.accessIndex)) and dungeonListHeight
        or dungeon and math.min(dungeonOverviewHeight, GetJournalScreenHeight(self) * 0.89, self:GetAvailableHeight())
        or dungeonQuestHeight
    local summaryTop = dungeonSummaryTop
    if dungeon then
        dungeonLevels:SetText(dungeon.levels)
        dungeonLevels:SetTextColor(DungeonLevelColor(dungeon))
        local side = dungeon.faction
        local territory = (side == "Horde" or side == "Alliance") and (" · " .. side .. " territory") or ""
        dungeonZone:SetText(dungeon.zone .. territory)
        dungeonEncounters:SetText(dungeon.encounters .. (dungeon.encounters == 1 and " encounter" or " encounters"))
        dungeonQuestCount:SetText(DungeonProgressText(self.dungeonProgress))
        local tracking = self.dungeonTracking
        dungeonFilterCount:SetText(tracking and tracking.active and ("Filtered · %d shown"):format(tracking.tracked) or "")
        local titleHeight = math.max(self.bossTitleHeight or 0, nameText:GetStringHeight())
        summaryTop = math.max(summaryTop, 24 + math.ceil(titleHeight))
        dungeonSummary:SetPoint("TOPLEFT", 20, -summaryTop)
    end
    local top = self.dungeons and dungeonListTop or dungeon and (summaryTop + dungeonFactsHeight + dungeonBannerGap)
        or self.lootDungeon and 108 or self:UsesCompactHeader() and 48 or detailTop
    if self.boss or self.allLoot then
        bossMeta:SetPoint("TOPRIGHT", self.boss and -103 or -33, -64)
        local ruleTop = self.allLoot and 103 or math.max(98, 64 + math.ceil(bossMeta:GetStringHeight()) + 8)
        bossRule:SetPoint("TOPLEFT", 20, -ruleTop)
        bossRule:SetPoint("TOPRIGHT", -33, -ruleTop)
        top = ruleTop + 10
    elseif self.questList == true then
        top = 84
    elseif self.accessTop then
        top = self.accessTop
    elseif self:IsQuestPage() then
        top = 36 + math.ceil(nameText:GetStringHeight()) + math.ceil(zone:GetStringHeight())
    end
    self.contentTop = top
    scroll:SetPoint("TOPLEFT", 20, -top)
    local required = content:GetHeight() + top + detailBottom
    local desired = required + (self.bottomPadding or 0) + 4
    if dungeon then
        desired = top + detailBottom + FitDungeonRows(self, dungeon, cap - top - detailBottom)
    elseif self.itemExtra then
        -- A long list can still scroll, but the selected item always fits as a unit.
        cap = math.max(dungeonOverviewHeight, self.focused:GetHeight() + top + detailBottom + 6)
    elseif not self.boss and not self:IsQuestPage() and not self.dungeons
        and (not self.trackShelf or #focusRows > 0) then
        desired = math.max(journalMinHeight, desired)
    end
    self:FitToHeight(math.min(cap, desired), top)
    -- The footer divider sits six units below the viewport. For a near fit,
    -- use four of those units so the last row stays fully visible without scrolling.
    local bottom = detailBottom
    if self:IsQuestPage() then
        local overflow = required - self:GetHeight()
        if overflow >= 0 and overflow <= 4 then bottom = bottom - 4 end
    end
    scroll:SetPoint("BOTTOMRIGHT", -33, bottom)
end

function card:Open(id, name, preview, alignLeft, hint, state, movePreview, anchorToPreview)
    FinishWindowDrag(self)
    if self:IsShown() then
        self.focused = nil
        HideReward()
    end
    self.history, self.hint, self.alignLeft = state and state.history or {}, hint, alignLeft
    self.preview, self.movePreview, self.anchorToPreview = preview, movePreview, anchorToPreview
    self:LoadQuest(id, name, state)
end

local function RowChainRoot(self, row)
    return self.chain and row and row.quest
        and (row.quest.breadcrumbFor or (row.style == "prerequisite" and self.expandedQuest) or row.quest.id)
end

local function CaptureNavigation(self)
    return {
        id = self.questId, name = self.questName, dungeons = self.dungeons,
        filterDungeonList = self.filterDungeonList, dungeonFilterMenu = self.dungeonFilterMenu,
        focus = self.focusKey, scroll = scroll:GetVerticalScroll(),
        followUpList = self.followUpList, textReturn = self.textReturn,
        showQuestText = self.showQuestText, chain = self.chain,
        expandedQuest = self.expandedQuest, dungeon = self.dungeon, chainRoot = RowChainRoot(self, self.focused),
        otherDungeonTab = self.otherDungeonTab,
        questOrder = self.questOrder,
        lootDungeon = self.lootDungeon, allLoot = self.allLoot, boss = self.boss, bossIndex = self.bossIndex,
        expandedLootKey = self.expandedLootKey, compareKey = self.compareKey,
        trackShelf = self.trackShelf, questRoute = self.questRoute, questChainRoot = self.questChainRoot,
        currentChainExpanded = self.currentChainExpanded, questList = self.questList,
        pinQuest = self.pinQuest, pinQuestActions = self.pinQuestActions,
        returnToPinActions = self.returnToPinActions,
    }
end

-- Rows are reused when Details opens. Keep just the visible quests and their return keys.
local function QuestOrder(self)
    local order, seen = {}, {}
    for _, row in ipairs(focusRows) do
        local quest = row.quest
        local tracked = quest and quest.track
        if quest and quest.id and quest.text and not seen[quest.id]
            and (not self.trackShelf or tracked and tracked.group)
            and (quest.id ~= self.focused.quest.id or row == self.focused) then
            seen[quest.id] = true
            order[#order + 1] = {
                id = quest.id, text = quest.text, key = row.key, chainRoot = RowChainRoot(self, row),
                route = tracked and tracked.route, root = tracked and tracked.root,
                pinQuest = quest.fromPin and quest or nil,
            }
        end
    end
    return order
end

function card:CanBrowseQuests()
    return self:IsQuestPage() and not self.followUpList and self.questOrder and #self.questOrder > 1
end

function card:BrowseQuests(direction)
    if not self:CanBrowseQuests() then return end
    local order = self.questOrder
    for i, quest in ipairs(order) do
        if quest.id == self.questId then
            local target = order[(i - 1 + direction) % #order + 1]
            local parent = self.history[#self.history]
            if parent then parent.focus, parent.chainRoot = target.key, target.chainRoot end
            HideReward()
            self:LoadQuest(target.id, target.text, {
                questOrder = order, questRoute = target.route, questChainRoot = target.root,
                pinQuest = target.pinQuest, returnToPinActions = self.returnToPinActions, scroll = 0,
            })
            if not parent then return target.key end
            return
        end
    end
end

function card:GetNavigationState()
    local state = CaptureNavigation(self)
    state.history = self.history
    return state
end

local function RestoreNavigation(self, index)
    local previous = self.history[index]
    if not previous then return end
    for i = #self.history, index, -1 do self.history[i] = nil end
    self:LoadQuest(previous.id, previous.name, previous)
    return true
end

function card:ToggleQuestText()
    if not self:IsQuestPage() or not self.hasQuestText then return end
    HideReward()
    if self.followUpList then
        local quest = self.focused and self.focused.quest
        if not (quest and quest.id and BlizzardQuestText(quest.id)) then return end
        self.history[#self.history + 1] = CaptureNavigation(self)
        self:LoadQuest(quest.id, quest.text, {showQuestText = true, scroll = 0})
    elseif self.showQuestText then
        local saved = self.textReturn
        -- Direct text opens from Follow-up quests have no intermediate Details page.
        if not saved then return RestoreNavigation(self, #self.history) end
        self.showQuestText, self.textReturn = false, nil
        self.focusKey = saved.focus
        self.expandedLootKey, self.compareKey = saved.expanded, saved.compare
        self:Refresh(true, saved.scroll)
    else
        self.textReturn = {focus = self.focusKey, scroll = scroll:GetVerticalScroll(),
            expanded = self.expandedLootKey, compare = self.compareKey}
        self.showQuestText = true
        self.focusKey, self.expandedLootKey, self.compareKey = nil, nil, nil
        self:Refresh(true)
    end
end

function card:OpenDungeonFilters()
    if not self.filterDungeonList then return end
    self.history[#self.history + 1] = CaptureNavigation(self)
    self:LoadQuest(nil, "Dungeon filters", {dungeonFilterMenu = true, focus = "dungeonFilter:low", scroll = 0})
end

function card:OpenQuestChain()
    if self.chain or self.dungeons or not addon.GetDungeonChain then return end
    local route, preferredId, existingIndex = self:GetQuestChain()
    if not route then return end
    local id = self.questId
    local _, _, groups = addon.GetDungeonChainSteps(route)
    local entry = addon.FindDungeonQuestChainEntry(groups, id, preferredId)
    local rootId = entry and entry.id
    local expandedQuest = entry and entry.expandable and rootId or nil
    local focus = ChainFocusKey(id, rootId)
    if existingIndex then
        local previous = self.history[existingIndex]
        if previous.focus ~= focus then
            previous.focus = focus
            previous.expandedQuest = expandedQuest
        end
        RestoreNavigation(self, existingIndex)
        return
    end
    self.history[#self.history + 1] = CaptureNavigation(self)
    self:LoadQuest(id, self.questName, {chain = route, focus = focus, scroll = 0, expandedQuest = expandedQuest})
end

function card:GetEntranceDungeon()
    if self.filterDungeonList then
        local row = self.focused
        return row and row.quest and row.quest.dungeon
    end
    if not (self.boss or self.allLoot) then return self.lootDungeon end
end

function card:GetBossDungeon()
    local dungeon = self.dungeon or self:GetEntranceDungeon()
    if dungeon and addon.ForeverDungeonLoot[dungeon.id] then return dungeon end
end

-- A tab change replaces the current view. Only opening a row pushes history,
-- so Back always leads to the parent list, including a wing picker.
function card:SwitchDungeonTab()
    local dungeon = self:GetSummaryDungeon()
    if not dungeon or InCombatLockdown() then return end
    local view
    if self.lootDungeon then
        view = addon.GetDungeonQuestView(dungeon)
    elseif self:GetBossDungeon() then
        view = {name = dungeon.name .. " · Bosses", lootDungeon = dungeon, scroll = 0}
    else
        return
    end
    local other = self.otherDungeonTab
    if other then view.focus, view.scroll, view.expandedQuest = other.focus, other.scroll, other.expandedQuest end
    view.otherDungeonTab = {focus = self.focusKey, scroll = scroll:GetVerticalScroll(), expandedQuest = self.expandedQuest}
    self:LoadQuest(view.id, view.name, view)
end

function card:OpenDungeonBosses()
    local dungeon = self:GetBossDungeon()
    if not self.filterDungeonList or not dungeon or InCombatLockdown() then return end
    self.history[#self.history + 1] = CaptureNavigation(self)
    self:LoadQuest(nil, dungeon.name .. " · Bosses", {lootDungeon = dungeon, scroll = 0})
end

function card:CycleBossSort()
    if not self.bossRows or InCombatLockdown() then return end
    addon.CycleBossSort()
    self:Refresh(false, nil, true)
end

function card:OpenAllDungeonLoot()
    if not self.hasDungeonLoot or InCombatLockdown() then return end
    self.history[#self.history + 1] = CaptureNavigation(self)
    self:LoadQuest(nil, "All dungeon loot", {lootDungeon = self.lootDungeon,
        allLoot = DungeonLootEntries(self.bossRows), scroll = 0})
end

local function AccessQuestID(item)
    return item.quest or item[UnitFactionGroup("player")]
end

function addon.GetAccessIndexView()
    local items = {}
    for _, item in ipairs(addon.dungeonAccessItems) do
        if item.raid or AccessQuestID(item) then items[#items + 1] = item end
    end
    local name = "Keys & Attunements"
    return {name = name, chain = {name = name, area = "quest", accessIndex = items},
        focus = items[1] and "access:" .. items[1].item, scroll = 0}
end

local function GetAccessItemView(item, area)
    local quest = AccessQuestID(item)
    local route = item.raid and addon.GetRaidAttunement() or quest and addon.GetAccessQuestRoute(quest)
    if route then
        local _, _, groups = addon.GetDungeonChainSteps(route)
        local entry = groups and groups.quests[1]
        if entry then
            return {id = entry.id, name = route.name, chain = route, focus = ChainFocusKey(entry.id), scroll = 0}
        end
    end
    local usage = item.wingUse and item.wingUse[area] or item.use
    return {name = item.name, chain = {name = item.name, area = "quest", sourceGuide = item, usage = usage}, scroll = 0}
end

function card:SwitchChainView()
    local view = self.trackShelf == "current" and "tracked" or "current"
    self:LoadQuest(nil, journalTitles.questChains, {trackShelf = view, scroll = 0})
end

function card:IsShelfChainExpanded(chain)
    if self.trackShelf == "current" then return self.currentChainExpanded == chain.key end
    return chain.saved and not chain.saved.collapsed
end

function card:GetChainTrackTarget()
    local quest = self.focused and self.focused.quest
    if not quest then return end
    if self.trackShelf then return quest.track end
    if self.chain then
        local entry = addon.FindDungeonQuestChainEntry(self.dungeonProgress, quest.id, self.expandedQuest)
        return addon.GetChainTrackTarget(self.chain, entry)
    end
end

function card:ChangeTrackedChain(change)
    local target = self:GetChainTrackTarget()
    if not (self.trackShelf and target) then return end
    if change == "expansion" and not target.group then return end
    if self.trackShelf == "current" and change == "expansion" then
        self.currentChainExpanded = self.currentChainExpanded ~= target.key and target.key or nil
        self.focusKey = target.key
        return self:Refresh(false, nil, true)
    end
    if change == "tracking" then
        change = (self.trackShelf == "tracked" or addon.GetChainTracking(target.key)) and "untrack" or "track"
    end
    addon.UpdateChainTracking(target, change)
    if change == "expansion" then self.focusKey = target.key end
    self:Refresh(true)
    if self.focused then self:ScrollToRow(self.focused) end
end

function addon.GetDungeonBossLootView(dungeon, index)
    local roster = addon.ForeverDungeonLoot[dungeon.id]
    local boss = roster and roster[index]
    if not boss then return end
    local first = boss.loot and boss.loot[1] or boss.shared and boss.shared[1]
    return {name = boss.name, lootDungeon = dungeon, boss = boss, bossIndex = index,
        focus = first and "loot:" .. first, scroll = 0}
end

local function LoadBossLoot(self, index)
    local view = addon.GetDungeonBossLootView(self.lootDungeon, index)
    if view then self:LoadQuest(nil, view.name, view) end
end

local function AdjacentDungeon(dungeons, current, direction, filtered)
    local filters = filtered and GetDungeonFilters()
    local level = filters and UnitLevel and UnitLevel("player")
    for index, dungeon in ipairs(dungeons) do
        if dungeon.id == current.id then
            for nextIndex = index + direction, direction > 0 and #dungeons or 1, direction do
                local candidate = dungeons[nextIndex]
                if not filters or DungeonListEntry(candidate, filters, level) then return candidate end
            end
            return
        end
    end
end

function card:BrowseBossPages(direction)
    local dungeon = self.lootDungeon
    if not dungeon then return end
    if self.allLoot then
        if self.expandedLootKey or not self.focused then return end
        local heading = self.allLoot.groups[self.focused.group + direction]
        if heading then
            local target = self.allLoot[heading + 1]
            self:SelectRow(target)
            self:SetScroll(math.max(self.allLoot[heading].y, target.y + target.height - scroll:GetHeight()))
        end
        return
    end
    local parent = self.history[#self.history]
    if self.boss then
        local roster = addon.GetDungeonBossRows(dungeon)
        for i, encounter in ipairs(roster) do
            if encounter.index == self.bossIndex then
                local nextBoss = roster[i + direction]
                if nextBoss then
                    if parent then parent.focus = "boss:" .. nextBoss.index end
                    HideReward()
                    LoadBossLoot(self, nextBoss.index)
                end
                break
            end
        end
        return
    end
    local dungeons = parent and parent.dungeons or addon.GetDungeonCatalogue()
    local nextDungeon = AdjacentDungeon(dungeons, dungeon, direction, parent and parent.filterDungeonList)
    if nextDungeon and addon.ForeverDungeonLoot[nextDungeon.id] then
        if parent and parent.dungeons then parent.focus = "dungeon:" .. nextDungeon.id end
        self:LoadQuest(nil, nextDungeon.name .. " · Bosses", {lootDungeon = nextDungeon, scroll = 0})
    end
end

function card:CanExpandQuest(row)
    return self.chain and row and row.style == "quest" and row.quest and row.quest.expandable
end

function card:CollapseDungeonChain()
    if not (self.dungeon and self.expandedQuest) then return end
    self.focusKey = ChainFocusKey(self.expandedQuest)
    self.expandedQuest = nil
    self:Refresh(false, nil, true)
    return true
end

function card:CanJumpToChainStep()
    local row = self.focused
    return self:CanExpandQuest(row) and row.quest.currentStepId and row.quest.currentStepId ~= row.quest.id
end

function card:JumpToChainStep()
    if not self:CanJumpToChainStep() then return end
    local quest = self.focused.quest
    self.expandedQuest = quest.id
    self.focusKey = ChainFocusKey(quest.currentStepId, quest.id)
    self:Refresh(true)
    if self.focused then self:ScrollToRow(self.focused) end
end

function addon.GetDungeonQuestView(dungeon)
    local route = addon.GetDungeonRoute(dungeon)
    local _, selected, groups = addon.GetDungeonChainSteps(route)
    if groups then selected = groups.quests[1] and groups.quests[1].id end
    local access = addon.GetDungeonAccessItems(dungeon.id)
    return {
        id = selected, name = route.name, chain = route, dungeon = dungeon,
        focus = access and "access:" .. access[1].item or selected and "chain:" .. selected, scroll = 0,
    }
end

local function LoadDungeon(self, dungeon)
    local view = addon.GetDungeonQuestView(dungeon)
    self:LoadQuest(view.id, view.name, view)
end

function card:OpenCurrentDungeon()
    if not (self.dungeons and addon.GetCurrentDungeon) then return end
    local dungeon, exact = addon.GetCurrentDungeon()
    if not dungeon then return end
    local matched
    for _, row in ipairs(focusRows) do
        local listed = row.quest and row.quest.dungeon
        if listed and listed.id == dungeon.id then
            self:SelectRow(row)
            self:ScrollToRow(row)
            matched = true
            break
        end
    end
    -- Catalogue filters apply when browsing back, even if they hide the current dungeon.
    if exact and (matched or self.filterDungeonList) then
        self.history[#self.history + 1] = CaptureNavigation(self)
        LoadDungeon(self, dungeon)
    end
end

function card:BrowseDungeons(direction)
    if not self.dungeon then return end
    local parent = self.history and self.history[#self.history]
    local dungeons = parent and parent.dungeons or addon.GetDungeonCatalogue()
    local nextDungeon = AdjacentDungeon(dungeons, self.dungeon, direction, parent and parent.filterDungeonList)
    if nextDungeon then
        if parent and parent.dungeons then parent.focus = "dungeon:" .. nextDungeon.id end
        LoadDungeon(self, nextDungeon)
    end
end

function card:CanCompareReward()
    local row = self.focused
    return row and row.reward and row.key == self.expandedLootKey and row.canCompare
end

function card:ToggleRewardComparison()
    if not self:CanCompareReward() then return end
    HideReward()
    self.compareKey = self.compareKey ~= self.expandedLootKey and self.expandedLootKey or nil
    self:Refresh(false, nil, true)
end

function card:Activate(openDetails)
    local row = self.focused
    if not row then return end
    if self.dungeonFilterMenu then
        local key = row.quest.dungeonFilter
        if type(QuestieControllerDetailsSettings) ~= "table" then QuestieControllerDetailsSettings = {} end
        local settings = QuestieControllerDetailsSettings
        if key == "clear" then
            settings.dungeonFilters = nil
        else
            local filters = GetDungeonFilters() or {}
            filters[key] = not filters[key] or nil
            settings.dungeonFilters = filters
        end
        self:Refresh()
        return
    end
    if self:CanExpandQuest(row) and not openDetails then
        local id = row.quest.id
        self.expandedQuest = self.expandedQuest ~= id and id or nil
        self:Refresh(false, nil, true)
        return
    end
    if row.reward then
        HideReward()
        lootScroll:Hide()
        self.expandedLootKey = self.expandedLootKey ~= row.key and row.key or nil
        self.compareKey = nil
        self:Refresh(false, nil, true)
    elseif row.quest then
        if row.quest.accessItem then
            local view = GetAccessItemView(row.quest.accessItem, self.dungeon and self.dungeon.id)
            self.history[#self.history + 1] = CaptureNavigation(self)
            self:LoadQuest(view.id, view.name, view)
            return
        end
        if self.pinQuestActions and row.quest.fromPin and not openDetails then
            return addon.OpenMapQuestActions(row.quest)
        end
        local tracked = row.quest.track
        if self.trackShelf and not (tracked and tracked.group) then return end
        local previous = self.history[#self.history]
        if self.chain and previous and not (previous.chain or previous.dungeons) and previous.id == row.quest.id then
            RestoreNavigation(self, #self.history)
            return
        end
        self.history[#self.history + 1] = CaptureNavigation(self)
        HideReward()
        if row.quest.followUps then
            self:LoadQuest(self.questId, self.questName, {followUpList = true, scroll = 0})
        elseif row.quest.boss then
            LoadBossLoot(self, row.quest.bossIndex)
        elseif row.quest.dungeon then
            LoadDungeon(self, row.quest.dungeon)
        else
            self:LoadQuest(row.quest.id, row.quest.text, {
                questOrder = QuestOrder(self), questRoute = tracked and tracked.route,
                questChainRoot = tracked and tracked.root, pinQuest = row.quest.fromPin and row.quest or nil, scroll = 0,
                returnToPinActions = row.quest.fromPin and openDetails,
            })
        end
    end
end

function card:Back()
    if self.expandedLootKey then return self:Activate() end
    if self.showQuestText then return self:ToggleQuestText() end
    local pin = self.returnToPinActions and self.pinQuest
    local restored = RestoreNavigation(self, #self.history)
    if pin then
        -- Grouped pins keep their picker underneath Actions. For a single
        -- pin, release the detail card without closing the map's panel.
        if not restored then
            self:Suspend()
            self:Close()
        end
        addon.OpenMapQuestActions(pin, not restored)
    elseif not restored and self.questOrder and self.questOrder.fromActions then
        self:BackToTrackerActions()
    elseif not restored then
        self:Hide()
    end
end

local function ResetQuestDetails(self)
    self.questId, self.pending = nil, false
    self.rewardSlots, self.itemRefreshPending = nil, nil
    self.itemExtra = nil
    self.followUpList, self.textReturn = nil, nil
    self.compareKey, self.focused, self.history = nil, nil, nil
    self.chain, self.dungeons, self.expandedQuest = nil, nil, nil
    self.filterDungeonList, self.dungeonFilterMenu = nil, nil
    self.dungeon, self.dungeonProgress, self.dungeonBrowser, self.preview = nil, nil, nil, nil
    self.dungeonTracking = nil
    self.otherDungeonTab = nil
    self.movePreview, self.anchorToPreview = nil, nil
    self.lootDungeon, self.boss, self.bossIndex, self.expandedLootKey = nil, nil, nil, nil
    self.allLoot, self.bossRows, self.hasDungeonLoot = nil, nil, nil
    self.trackShelf, self.questRoute, self.questChainRoot = nil, nil, nil
    self.questList, self.pinQuest, self.pinQuestActions = nil, nil, nil
    self.returnToPinActions = nil
    self.questOrder = nil
    self.currentChainExpanded = nil
    HideReward()
end

function card:Suspend()
    self.suspended = true
    self:Hide()
end

function card:Resume()
    self.suspended = nil
    self:Show()
    if self.followUpList then
        self.followUps = addon.GetFollowUps(self.questId)
        if self:CloseEmptyFollowUps() then return end
    end
    self:Refresh()
end

function card:Close()
    if self.suspended then
        self.suspended = nil
        ResetQuestDetails(self)
    else
        self:Hide()
    end
end

card:SetScript("OnHide", function(self)
    self.rewardPrefetch = nil
    WatchQuestParty(self, nil)
    lootScroll:Hide()
    FinishWindowDrag(self)
    self:UpdateVisibleArtwork()
    if self.suspended then
        HideReward()
    else
        ResetQuestDetails(self)
    end
end)
if questLog.RequestLoadQuestByID then
    card:RegisterEvent("QUEST_DATA_LOAD_RESULT")
end
card:RegisterEvent("GET_ITEM_INFO_RECEIVED")
card:RegisterEvent("QUEST_ITEM_UPDATE")
card:RegisterEvent("BAG_UPDATE_DELAYED")
card:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
card:RegisterEvent("QUEST_LOG_UPDATE")
card:RegisterEvent("QUEST_TURNED_IN")
card:RegisterEvent("PLAYER_LEVEL_UP")
card:RegisterEvent("UPDATE_FACTION")
card:RegisterEvent("UI_SCALE_CHANGED")
card:RegisterEvent("DISPLAY_SIZE_CHANGED")
card:SetScript("OnEvent", function(self, event, id, success)
    if event == "QUEST_DATA_LOAD_RESULT" then
        if self.rewardPrefetch and self.rewardPrefetch.id == id then self.rewardPrefetch.sent = nil end
        if self.questId ~= id or not self:IsQuestPage() or self.questList then return end
        self.pending = false
        self.loaded = self.loaded or (success == true and (not HaveQuestRewardData or ReadAPIResult(HaveQuestRewardData, id) == true))
        self:Refresh()
    elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
        self:Refresh()
    elseif event == "UPDATE_FACTION" then
        if self.dungeons or self.trackShelf or self.chain or self.bossRows or self:IsQuestPage() then
            self:Refresh()
        end
    elseif event == "QUEST_LOG_UPDATE" or event == "QUEST_TURNED_IN" or event == "PLAYER_LEVEL_UP" then
        if event == "QUEST_TURNED_IN" and not (issecretvalue and issecretvalue(id))
            and type(id) == "number" and id > 0 and self.OnQuestTurnedIn and self:OnQuestTurnedIn(id) then return end
        if self:IsShown() and not self.questList and (self.dungeons or self.trackShelf or self.chain
            or self.bossRows or self:IsQuestPage()) then
            self:Refresh()
        end
    elseif event == "BAG_UPDATE_DELAYED" then
        if self:IsShown() and self:IsQuestPage() and not self.questList and self.questId
            and not self.showQuestText and not self.followUpList then
            local item = ReadAPIResult(questData.Quest, self.questId, "sourceItemId")
            if type(item) == "number" and item > 0 then self:Refresh() end
        end
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        if self:IsShown() and self.expandedLootKey then
            self:Refresh()
        end
    elseif event == "QUEST_ITEM_UPDATE" or (event == "GET_ITEM_INFO_RECEIVED" and success) then
        if not self:IsShown() or self.itemRefreshPending then return end
        -- QUEST_ITEM_UPDATE has no slot ID and can be the first indication of any rewards.
        local slots = not self.showQuestText and not self.followUpList and self.rewardSlots
        local relevant = slots and (event == "QUEST_ITEM_UPDATE" or slots.missing and slots.waiting)
        if event == "QUEST_ITEM_UPDATE" and not relevant then return end
        relevant = relevant or self.boss and requestedItems[id]
        if not relevant then
            for _, row in ipairs(self.allLoot and rows or focusRows) do
                if row.reward and row.reward.itemId == id and (not self.allLoot or row.lootEntry and not row.reward.cached) then
                    relevant = true
                    break
                end
            end
        end
        if not relevant then return end
        local update = {}
        self.itemRefreshPending = update
        C_Timer.After(0, function()
            if self.itemRefreshPending ~= update then return end
            self.itemRefreshPending = nil
            if self:IsShown() then self:Refresh() end
        end)
    end
end)
