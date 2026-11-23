local _, addon = ...

local questLogCache = QuestieLoader:ImportModule("QuestLogCache")
local questLib = QuestieLoader:ImportModule("QuestieLib")

local function IsSecret(value)
    return issecretvalue and issecretvalue(value)
end

local function IsPublicTable(value)
    return not IsSecret(value) and type(value) == "table" and not (issecrettable and issecrettable(value))
end

local function GetNPCQuestProgress(id)
    local cached = questLogCache.TryGetQuest and questLogCache.TryGetQuest(id)
    local objectives = IsPublicTable(cached) and cached.objectives
    if IsPublicTable(objectives) then
        local done, count = 0, 0
        for _, objective in pairs(objectives) do
            if not IsPublicTable(objective) or IsSecret(objective.finished)
                or type(objective.finished) ~= "boolean" then return "In progress" end
            count = count + 1
            if objective.finished then done = done + 1 end
        end
        if count > 0 then
            return ("In progress  ·  %d/%d %s complete"):format(done, count, count == 1 and "objective" or "objectives")
        end
    end
    return "In progress"
end

function addon.AddQuestTooltipDetails(tooltip, ids, fromNPC)
    local colors = {
        completed = {0.36, 1, 0.56}, ready = {1, 0.82, 0}, active = {1, 0.93, 0.79}, locked = {1, 0.43, 0.41},
    }
    local details = addon.GetQuestTooltipDetails(ids, fromNPC)
    for _, quest in ipairs(details) do
        tooltip:AddLine(" ")
        if #ids > 1 then tooltip:AddLine(quest.name, 1, 0.82, 0, true) end
        if quest.journal then
            local label = quest.journal
            if quest.step then
                label = ("%s  ·  Step %d/%d"):format(label, quest.step, quest.stepCount)
            elseif quest.optional then
                label = label .. "  ·  Optional step"
            end
            tooltip:AddLine(label, 0.57, 0.84, 1, true)
            if quest.chainName then tooltip:AddLine(quest.chainName, 0.87, 0.87, 0.87, true) end
        end
        local status, color = quest.status, colors[quest.state]
        if fromNPC and quest.state == "active" then status = GetNPCQuestProgress(quest.id) end
        if color then tooltip:AddLine(status, color[1], color[2], color[3], true) end
        local requirements = addon.GetQuestClassRequirements(quest.classes, true)
        if quest.minimum and quest.minimum > 0 then
            local level = "Min. level " .. quest.minimum
            requirements = requirements and (level .. "  ·  " .. requirements) or level
        end
        if requirements then tooltip:AddLine(requirements, 0.92, 0.83, 0.68, true) end
        if quest.missing then tooltip:AddLine(quest.missing, 1, 0.43, 0.41, true) end
        if quest.requirement then tooltip:AddLine(quest.requirement, 0.92, 0.83, 0.68, true) end
    end
    return #details > 0
end

local function GetNPCId(tooltip, data)
    local guid = data.guid
    if IsSecret(guid) then return end
    if not guid and tooltip.GetUnit and UnitGUID then
        local _, unit = tooltip:GetUnit()
        if IsSecret(unit) or not unit then return end
        guid = UnitGUID(unit)
    end
    if IsSecret(guid) or type(guid) ~= "string" then return end
    local kind, id = guid:match("^(%a+)%-[^-]+%-[^-]+%-[^-]+%-[^-]+%-(%d+)%-")
    if kind == "Creature" or kind == "Vehicle" then return id end
end

local questIcons = {
    NPC = "tooltip_available.png", Finisher = "tooltip_complete.png", itemFromMonster = "available_mobdrop.png",
}

local function GetNPCQuests(records, profile)
    local givers, seen, byTitle = {}, {}, {}
    for _, record in pairs(records) do
        local id = record.questId
        if type(id) == "number" and id > 0 then
            local finisher = record.type == "Finisher"
            local icon = profile.showQuestsInNpcTooltip and record.name and questIcons[record.type]
            local named = icon and (not finisher or addon.IsQuestInLog(id))
            local objective = not record.name and record.objective and not record.objective.IsPartyObjective
                and addon.IsQuestInLog(id)
            if named or objective then
                local title = questLib:GetColoredQuestName(id, profile.enableTooltipsQuestLevel, true)
                local key = (icon or "") .. title
                local previous = byTitle[key]
                byTitle[key] = (previous == nil or previous == id) and id or false
            end
            if named and (record.type == "NPC" or finisher) and not seen[id] then
                givers[#givers + 1], seen[id] = id, true
            end
        end
    end
    table.sort(givers)
    return givers, byTitle
end

local function AddXPToQuestTitles(tooltip, byTitle)
    if not next(byTitle) then return end
    local added
    for i = 2, tooltip:NumLines() do
        local row = tooltip:GetLeftLine(i)
        local text = row and row:GetText()
        if not IsSecret(text) and type(text) == "string" then
            -- The icon distinguishes offers and turn-ins with the same formatted title.
            local icon, title = text:match("^|TInterface\\Addons\\Questie\\Icons\\([^:]+):[^|]*|t(.*)$")
            local id = byTitle[icon and (icon .. title) or text]
            local xp = id and addon.GetQuestRewardXPText(id)
            if xp then
                row:SetText(text .. "  |cffffe399· " .. xp .. "|r")
                added = true
            end
        end
    end
    return added
end

local function RegisterNPCQuestTooltips()
    local unitType = Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit
    if not (unitType and TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
        and GameTooltip and GameTooltip.GetPrimaryTooltipData and GameTooltip.GetLeftLine
        and questLib.GetColoredQuestName) then return end
    local questieTooltips = QuestieLoader:ImportModule("QuestieTooltips")
    local questiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
    local added
    GameTooltip:HookScript("OnTooltipCleared", function() added = nil end)
    TooltipDataProcessor.AddTooltipPostCall(unitType, function(tooltip, data)
        if tooltip ~= GameTooltip or added or InCombatLockdown() or IsInInstance() or tooltip:IsForbidden()
            or tooltip.ShownAsMapIcon or not addon.IsQuestieReady() then return end
        local profile = Questie.db and Questie.db.profile
        if not (profile and profile.enableTooltips) then return end
        -- Match the NPC quest rows Questie renders for the player.
        if (questiePlayer.numberOfGroupMembers or 0) > 6 then return end
        if not IsPublicTable(data) then return end
        local primary = tooltip:GetPrimaryTooltipData()
        if not IsPublicTable(primary) or data ~= primary then return end
        local id = GetNPCId(tooltip, data)
        local records = id and questieTooltips.lookupByKey and questieTooltips.lookupByKey["m_" .. id]
        if not records then return end
        local givers, byTitle = GetNPCQuests(records, profile)
        -- The native tooltip resizes after this pass.
        added = AddXPToQuestTitles(tooltip, byTitle)
        if #givers > 0 then
            local detailsAdded = addon.AddQuestTooltipDetails(tooltip, givers, true)
            added = added or detailsAdded
        end
    end)
end

local api = Questie.API
if api and api.RegisterOnReady then api.RegisterOnReady(RegisterNPCQuestTooltips) end
