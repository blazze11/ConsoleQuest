local _, addon = ...

local colors, colorCodes = addon.JournalColors, addon.JournalColorCodes
local questLib = QuestieLoader:ImportModule("QuestieLib")

local function IsSecret(value)
    return issecretvalue and issecretvalue(value)
end

local function IsPublicTable(value)
    return not IsSecret(value) and type(value) == "table" and not (issecrettable and issecrettable(value))
end

local colorCode = "|c%x%x%x%x%x%x%x%x"
local levelPrefix = "%[%-?%d[%d%a+%-]*%]"

local function FormatTaggedTitle(title, tag)
    local color, name = title:match("^(" .. colorCode .. ")(.*)$")
    name = name or title
    local level, rest = name:match("^(" .. levelPrefix .. ")%s+(.*)$")
    return (color or "") .. (level or "") .. tag .. " " .. (rest or name)
end

local function MapTitleKey(title, isQuestie)
    title = title:gsub(colorCode, ""):gsub("|r", "")
    if not isQuestie then title = title:gsub("^" .. levelPrefix .. "%s+", "") end
    return title
end

local function AddTitleLookup(byTitle, title, id)
    local previous = byTitle[title]
    byTitle[title] = (previous == nil or previous == id) and id or false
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
    itemFromObject = "available_mobdrop.png", Object = "available_object.png",
}

local function GetTooltipQuestTitle(id, profile, showState)
    local ids = profile.showQuestIDs
    return questLib:GetColoredQuestName(id, profile.enableTooltipsQuestLevel, showState, type(ids) == "table" and ids.tooltip)
end

local function GetNPCQuests(records, profile)
    local byTitle = {}
    for _, record in pairs(records) do
        local id = record.questId
        if type(id) == "number" and id > 0 then
            local finisher = record.type == "Finisher"
            local icon = profile.showQuestsInNpcTooltip and record.name and questIcons[record.type]
            local named = icon and (not finisher or addon.IsQuestInLog(id))
            local objective = not record.name and record.objective and not record.objective.IsPartyObjective
                and addon.IsQuestInLog(id)
            if named or objective then
                local title = GetTooltipQuestTitle(id, profile, true)
                AddTitleLookup(byTitle, (icon or "") .. title, id)
            end
        end
    end
    return byTitle
end

local function FindQuestTitleRows(tooltip, byTitle, isNPC)
    local rows, ids, seen = {}, {}, {}
    if not (tooltip.GetLeftLine and next(byTitle)) then return rows, ids end
    for i = isNPC and 2 or 1, tooltip:NumLines() do
        local row = tooltip:GetLeftLine(i)
        local text = row and row:GetText()
        if not IsSecret(text) and type(text) == "string" then
            local prefix, title, key
            if isNPC then
                -- Questie uses different icons on offers, turn-ins and item drops.
                local icon
                prefix, icon, title = text:match("^(|TInterface\\Addons\\Questie\\Icons\\([^:]+):[^|]*|t)(.*)$")
                key = icon and (icon .. title) or text
            else
                -- Questie may indent giver lines with spaces or a reputation texture.
                prefix, title = text:match("^(%s*|T[^|]*|t%s*)(.*)$")
                if not prefix then prefix, title = text:match("^(%s*)(.*)$") end
                key = MapTitleKey(title, tooltip.ShownAsMapIcon)
            end
            local id = byTitle[key]
            if id then
                rows[#rows + 1] = {font = row, prefix = prefix or "", title = title or text, id = id}
                if not seen[id] then
                    ids[#ids + 1], seen[id] = id, true
                end
            end
        end
    end
    return rows, ids
end

local function UpdateQuestTitles(rows, details, addXP)
    local added
    for _, row in ipairs(rows) do
        local detail = details[row.id]
        local tag = detail and detail.tag
        local xp = addXP and addon.GetQuestRewardXPText(row.id)
        if tag or xp then
            local title = tag and FormatTaggedTitle(row.title, tag) or row.title
            local reward = xp and ("  " .. colorCodes.heading .. "· " .. xp .. "|r") or ""
            row.font:SetText(row.prefix .. title .. reward)
            added = true
        end
    end
    return added
end

local function AddColoredLine(tooltip, text, color)
    tooltip:AddLine(text, color[1], color[2], color[3], true)
end

function addon.AddQuestTooltipDetails(tooltip, ids)
    local single = #ids == 1
    local details = addon.GetQuestTooltipDetails(ids, single)
    local profile = Questie.db.profile
    local byTitle = {}
    for id, quest in pairs(details) do
        if not tooltip.ShownAsMapIcon then
            AddTitleLookup(byTitle, quest.name, id)
            local log = C_QuestLog
            local title = log and log.GetTitleForQuestID and log.GetTitleForQuestID(id)
            if not IsSecret(title) and type(title) == "string" then AddTitleLookup(byTitle, title, id) end
        end
        for _, showState in ipairs({true, false}) do
            local title = GetTooltipQuestTitle(id, profile, showState)
            AddTitleLookup(byTitle, MapTitleKey(title, tooltip.ShownAsMapIcon), id)
        end
    end
    local rows = FindQuestTitleRows(tooltip, byTitle)
    local added = UpdateQuestTitles(rows, details)

    -- Only a single-quest tooltip has an unambiguous place for extra requirements.
    local quest = single and details[ids[1]]
    if not quest then return added end
    local journal = not (#rows > 0 and quest.journal == quest.name) and quest.journal
    local chainName = quest.chainName ~= quest.name and quest.chainName ~= quest.journal and quest.chainName
    local color = colors[quest.state]
    local requirements = addon.GetQuestClassRequirements(quest.classes, true)
    if not (journal or chainName or quest.optional or (quest.journal and color) or requirements or quest.missing or quest.requirement
        or quest.state == "locked") then return added end
    tooltip:AddLine(" ")
    if journal then
        local label = journal
        if quest.optional then
            label = label .. "  ·  Optional step"
        elseif quest.tag and not added then
            label = label .. "  ·  " .. quest.tag
        end
        AddColoredLine(tooltip, label, colors.heading)
    elseif quest.optional then
        AddColoredLine(tooltip, "Optional step", colors.heading)
    end
    if chainName then AddColoredLine(tooltip, chainName, colors.secondary) end
    if color then AddColoredLine(tooltip, quest.status, color) end
    if requirements then AddColoredLine(tooltip, requirements, colors.secondary) end
    if quest.missing then AddColoredLine(tooltip, quest.missing, colors.locked) end
    if quest.requirement then AddColoredLine(tooltip, quest.requirement, colors.secondary) end
    return true
end

local function PublicText(value)
    if not IsSecret(value) and type(value) == "string" and value ~= "" then return value end
end

local function PanObjectiveText(id, expanded, useWaypoint)
    local log = C_QuestLog
    if useWaypoint and log.GetNextWaypointText then
        local tracked = C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID and C_SuperTrack.GetSuperTrackedQuestID()
        local focused = QuestMapFrame_GetFocusedQuestID and QuestMapFrame_GetFocusedQuestID()
        if (not IsSecret(tracked) and tracked == id) or (not IsSecret(focused) and focused == id) then
            local waypoint = PublicText(log.GetNextWaypointText(id))
            if waypoint then return (QUEST_DASH or "- ") .. waypoint end
        end
    end
    local objectives = log.GetQuestObjectives and log.GetQuestObjectives(id)
    if not IsPublicTable(objectives) then return end
    local lines = {}
    for _, row in ipairs(objectives) do
        if IsPublicTable(row) and PublicText(row.text) and not IsSecret(row.finished)
            and (row.finished == false or (expanded and row.finished == true)) then
            local text = (QUEST_DASH or "- ") .. row.text
            lines[#lines + 1] = row.finished and (colorCodes.completed .. text .. "|r") or text
        end
    end
    if #lines > 0 then return table.concat(lines, "\n") end
end

local function AddPanPartyRows(tooltip, progress)
    local remaining = math.max(3, math.floor(UIParent:GetHeight() * UIParent:GetEffectiveScale()
        / tooltip:GetEffectiveScale() / 18) - 12)
    for i, group in ipairs(progress) do
        local needed = #group + (group.title and 1 or 0)
        if needed > remaining then
            AddColoredLine(tooltip, addon.FieldTracker:PartyOverflowText(progress, i), colors.secondary)
            break
        end
        if group.title then AddColoredLine(tooltip, group.title, colors.questTitle) end
        for _, row in ipairs(group) do
            tooltip:AddDoubleLine("   " .. row.name, row.value or "", 1, 1, 1, 1, 1, 1)
        end
        remaining = remaining - needed
    end
end

local function PanTitle(hover, profile)
    local id = hover.id
    local log = C_QuestLog
    local title = PublicText(log and log.GetTitleForQuestID and log.GetTitleForQuestID(id))
    if title and not hover.questie then
        local decorated = SetQuestTitleLevelAndDifficultyColor and SetQuestTitleLevelAndDifficultyColor(id, title)
        return PublicText(decorated) or title
    end
    local name = addon.QuestData.Quest(id, "name")
    if name and profile then return GetTooltipQuestTitle(id, profile, false) end
    return title or PublicText(hover.name) or name
end

local function AddPanQuestSummary(tooltip, id, xp)
    local text = addon.QuestData.Quest(id, "objectivesText")
    if PublicText(text) then
        AddColoredLine(tooltip, text, colors.muted)
    elseif IsPublicTable(text) then
        for _, line in ipairs(text) do
            if PublicText(line) then AddColoredLine(tooltip, line, colors.muted) end
        end
    end
    local minimum = addon.QuestData.Quest(id, "requiredLevel")
    local facts = {}
    if type(minimum) == "number" and minimum > 1 then facts[#facts + 1] = "Requires level " .. minimum end
    if xp then facts[#facts + 1] = xp end
    if #facts > 0 then
        AddColoredLine(tooltip, table.concat(facts, "  ·  "), colors.ready)
    elseif not PublicText(text) and not (IsPublicTable(text) and #text > 0) then
        AddColoredLine(tooltip, "Quest #" .. id, colors.muted)
    end
end

-- Pan always describes the selected quest. Nearby icons may belong to a
-- different quest, even if they share a title, an NPC or a map layer.
function addon.ShowPanQuestTooltip(hover)
    local id, tooltip, expanded = hover.id, hover.tooltip, hover.mode == "expanded"
    local ready = addon.IsQuestieReady()
    local profile = Questie.db and Questie.db.profile
    local active = addon.IsQuestInLog(id)
    local complete = active and C_QuestLog.IsComplete and C_QuestLog.IsComplete(id)
    complete = not IsSecret(complete) and complete == true
    local party = active and profile and profile.showPartyQuestObjectives ~= false
        and addon.FieldTracker:GetPartyProgress(id)
    local objectives = active and not complete and not (party and party.hasPlayerObjectives)
        and PanObjectiveText(id, expanded, not hover.questie and not expanded)
    local xp = expanded and ready and addon.GetQuestRewardXPText(id)
    local key = table.concat({tostring(ready), tostring(active), tostring(complete), objectives or "",
        party and party.key or "", xp or ""}, "\t")
    if key == hover.key and tooltip:IsShown() then return end
    local title = PanTitle(hover, ready and profile)
    -- Retry uncached titles while the pin is still selected.
    hover.key = title and key
    if not tooltip:IsShown() then tooltip:SetOwner(hover.node, "ANCHOR_RIGHT", 8, 0) end
    tooltip:ClearLines()
    AddColoredLine(tooltip, title or ("Quest #" .. id), colors.heading)
    if hover.target and (expanded or hover.offer or complete) then
        AddColoredLine(tooltip, hover.target, colors.secondary)
    end
    if complete then
        AddColoredLine(tooltip, QUEST_WATCH_QUEST_READY or "Ready for turn-in", colors.ready)
    elseif objectives then
        AddColoredLine(tooltip, objectives, colors.questTitle)
    end
    if party then AddPanPartyRows(tooltip, party) end
    if expanded and title then AddPanQuestSummary(tooltip, id, xp) end
    if ready and profile then addon.AddQuestTooltipDetails(tooltip, {id}) end
    tooltip:Show()
end

local function RegisterNPCQuestTooltips()
    local unitType = Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit
    if not (unitType and TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
        and GameTooltip and GameTooltip.GetPrimaryTooltipData and GameTooltip.GetLeftLine
        and questLib.GetColoredQuestName) then return end
    local questieTooltips = QuestieLoader:ImportModule("QuestieTooltips")
    if not questieTooltips then return end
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
        local rows, ids = FindQuestTitleRows(tooltip, GetNPCQuests(records, profile), true)
        if #ids == 0 then return end
        -- The native tooltip resizes after this pass.
        added = UpdateQuestTitles(rows, addon.GetQuestTooltipDetails(ids), true)
    end)
end

local function RegisterImmersionQuestTitles()
    local frame = ImmersionFrame
    local title = frame and frame.TalkBox and frame.TalkBox.NameFrame and frame.TalkBox.NameFrame.Name
    if not (title and GetQuestID and GetTitleText) then return end
    local function AddTag()
        if InCombatLockdown() or not addon.IsQuestieReady() then return end
        local id, name = GetQuestID(), GetTitleText()
        if IsSecret(id) or type(id) ~= "number" or id <= 0 or IsSecret(name) or type(name) ~= "string" then return end
        local displayed = title:GetText()
        if IsSecret(displayed) or displayed ~= name then return end
        local detail = addon.GetQuestTooltipDetails({id})[id]
        if detail and detail.tag then title:SetText(FormatTaggedTitle(name, detail.tag)) end
    end
    for _, event in ipairs({"QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE"}) do
        if type(frame[event]) == "function" then hooksecurefunc(frame, event, AddTag) end
    end
end

local questieAPI = Questie.API
if questieAPI and questieAPI.RegisterOnReady then questieAPI.RegisterOnReady(RegisterNPCQuestTooltips) end
RegisterImmersionQuestTitles()
