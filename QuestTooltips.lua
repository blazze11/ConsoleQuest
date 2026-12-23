local _, addon = ...

local colors, colorCodes = addon.JournalColors, addon.JournalColorCodes

local function IsSecret(value)
    return issecretvalue and issecretvalue(value)
end

local function IsPublicTable(value)
    return not IsSecret(value) and type(value) == "table" and not (issecrettable and issecrettable(value))
end

local colorCode = "|c%x%x%x%x%x%x%x%x"
local levelPrefix = "%[%-?%d[%d%a+%-\128-\255]*%]"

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

local function PrintedState(title)
    local color = title:match(" |cFF(%x%x%x%x%x%x)[^|]+|r|r$")
    return color == "00ff00" and 1 or color == "ff0000" and -1 or 0
end

local function GetNPCId(tooltip, data)
    local guid = data.guid
    if IsSecret(guid) then return end
    if not guid and not InCombatLockdown() and not IsInInstance() and tooltip.GetUnit and UnitGUID then
        local _, unit = tooltip:GetUnit()
        if IsSecret(unit) or not unit then return end
        guid = UnitGUID(unit)
    end
    if IsSecret(guid) or type(guid) ~= "string" then return end
    local kind, id = guid:match("^(%a+)%-[^-]+%-[^-]+%-[^-]+%-[^-]+%-(%d+)%-")
    if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
end

local function GetTooltipQuestTitle(id, profile, state)
    return addon.GetDatabaseQuestTitle(id, profile.enableTooltipsQuestLevel, profile.tooltipQuestIDs, state)
end

-- Look up a printed quest title, including localized ID brackets. Check the
-- complete formatted string against each candidate before changing any line.
local function PrintedQuestIDs(title, profile)
    if PrintedState(title) ~= 0 then title = title:gsub(" |cFF%x%x%x%x%x%x[^|]+|r|r$", "") end
    local text = title:gsub(colorCode, ""):gsub("|r", "")
    if profile.tooltipQuestIDs then
        local id = text:match(" %D*(%d+)%D*$")
        return id and {tonumber(id)}
    end
    if profile.enableTooltipsQuestLevel then text = text:gsub("^%b[] ", "") end
    return addon.QuestData.GetQuestIDsByName(text)
end

local function DropsQuestItem(npc, id)
    local starts = addon.QuestData.Quest(id, "startedBy")
    for _, item in ipairs(starts and starts[3] or {}) do
        for _, source in ipairs(addon.QuestData.Item(item, "npcDrops") or {}) do
            if source == npc then return true end
        end
    end
end

-- A party member's objective can look identical to a quest in our log.
-- Keep their IDs for disambiguation. Only nil permits the log-only fallback.
local function NativeQuestIDs(data)
    local kind = Enum.TooltipDataLineType and Enum.TooltipDataLineType.QuestTitle
    if not kind or (not IsSecret(data.lines) and data.lines == nil) then return end
    if not IsPublicTable(data.lines) then return {} end
    local ids
    for _, line in ipairs(data.lines) do
        if not IsPublicTable(line) or IsSecret(line.type) then return {} end
        if line.type == kind then
            if IsSecret(line.id) or type(line.id) ~= "number" or line.id <= 0 then return {} end
            ids = ids or {}
            ids[line.id] = true
        end
    end
    return ids
end

local function NPCQuestMatcher(npc, data, profile, settings)
    local active
    return function(icon, title)
        -- Match the actual status printed on the tooltip. Source-item deliveries
        -- and the first frame after a kill can precede the native log update.
        local state = PrintedState(title)
        local match, preferred
        local function Consider(id)
            local name = addon.QuestData.Quest(id, "name")
            if not name or not title:find(name, 1, true) or GetTooltipQuestTitle(id, profile, state) ~= title then return end
            if match == nil or match == id then match = id return end
            -- Only read the log when identical titles need disambiguation.
            if match and addon.GetQuestLogState(match) == state then preferred = match end
            match = false
            if addon.GetQuestLogState(id) == state then
                if preferred == nil then preferred = id elseif preferred ~= id then preferred = false end
            end
        end
        if not icon then
            if settings.npcObjectives == false or not title:match("^" .. colorCode) then return end
            if profile.enableTooltipsQuestLevel and not title:match("^" .. colorCode .. "%[") then return end
            if not active then
                active = NativeQuestIDs(data) or (npc and addon.GetJournalQuestLogIDs()) or {}
            end
            for id in pairs(active) do Consider(id) end
            match = preferred or match
            if match and not addon.IsQuestInLog(match) then return end
        elseif npc and profile.showQuestsInNpcTooltip then
            if icon == "tooltip_complete.png" and settings.npcTurnIns ~= false then
                for _, id in ipairs(addon.QuestData.Npc(npc, "questEnds") or {}) do
                    if addon.IsQuestInLog(id) then Consider(id) end
                end
            elseif (icon == "tooltip_available.png" or icon == "available_mobdrop.png") and settings.npcOffers ~= false then
                for _, id in ipairs(addon.QuestData.Npc(npc, "questStarts") or {}) do Consider(id) end
                if match == nil then
                    for _, id in ipairs(PrintedQuestIDs(title, profile) or {}) do
                        if DropsQuestItem(npc, id) then Consider(id) end
                    end
                end
            end
        end
        return preferred or match
    end
end

-- A failed read must reject the entire title match. Skipping a malformed
-- candidate could make a second quest with the same name look unique.
local function SourceList(value)
    if not IsSecret(value) and value == nil then return {} end
    assert(IsPublicTable(value))
    return value
end

local function SourceID(value, objective)
    if objective then
        assert(IsPublicTable(value))
        value = value[1]
    end
    assert(not IsSecret(value) and type(value) == "number" and value > 0 and value % 1 == 0)
    return value
end

-- The provider has already filtered objects by zone and proximity. Never
-- select another spawn or add quests based on a shared object name.
local function ObjectSource(name, id, role)
    local function Matches(object)
        local caption = addon.QuestData.Object(object, "name")
        assert(not IsSecret(caption) and type(caption) == "string")
        return caption == name
    end
    local function Drops(item)
        for _, object in ipairs(SourceList(addon.QuestData.Item(item, "objectDrops"))) do
            if Matches(SourceID(object)) then return true end
        end
    end
    local groups = SourceList(addon.QuestData.Quest(id, role))
    local objective = role == "objectives"
    for _, entry in ipairs(SourceList(groups[2])) do
        if Matches(SourceID(entry, objective)) then return true end
    end
    for _, entry in ipairs(SourceList(groups[3])) do
        if Drops(SourceID(entry, objective)) then return true end
    end
end

local function SourceQuestMatcher(data, profile, settings, source, matches)
    local native = data and NativeQuestIDs(data)
    local function Match(icon, title)
        if not title:match("^" .. colorCode) then return end
        local role
        if not icon then
            if settings.npcObjectives == false then return end
            role = "objectives"
        elseif profile.showQuestsInNpcTooltip then
            if icon == "tooltip_complete.png" and settings.npcTurnIns ~= false then role = "finishedBy"
            elseif icon == "tooltip_available.png" and settings.npcOffers ~= false then role = "startedBy" end
        end
        if not role then return end
        local state, match = PrintedState(title)
        local function Consider(id)
            if GetTooltipQuestTitle(id, profile, state) ~= title then return end
            if match == nil then match = id elseif match ~= id then match = false end
        end
        if not icon and native then
            -- WoW may identify objectives that have no static source record.
            for id in pairs(native) do Consider(id) end
        else
            for _, candidate in ipairs(SourceList(PrintedQuestIDs(title, profile))) do
                local id = SourceID(candidate)
                if matches(source, id, role) then Consider(id) end
            end
        end
        if match and (role == "startedBy" or addon.IsQuestInLog(match)) then return match end
    end
    return function(icon, title)
        local ok, id = pcall(Match, icon, title)
        if ok then return id end
    end
end

-- Match Questie's original markers before styling the lines we annotate.
-- Leave special markers such as quest-starting item drops intact.
local questIcons = {
    ["tooltip_available.png"] = "available",
    ["tooltip_complete.png"] = "ready",
}

-- A fixed-width spacer keeps wrapped lines and nested quests aligned across fonts.
local function TooltipIndent(width)
    return "|TInterface\\Minimap\\UI-bonusobjectiveblob-inside.blp:1:" .. width .. "|t"
end

local function WithReward(text, reward)
    return text .. "  " .. colorCodes.heading .. "· " .. reward .. "|r"
end

-- Match the 16px state icon and the space before the level above it.
local objectiveInset = TooltipIndent(16) .. " "
local function ObjectiveLine(text)
    -- Keep the displayed precision, player names and progress colors. Leave
    -- unknown formats (including extra debug textures) to the original owner.
    local body, rate = text:match("^   (.-) +|c[fF][fF]999999%[(%d+[.,]?%d*%%)%]|r$")
    if not body and not text:find("|T", 1, true) then
        body = text:match("^   (" .. colorCode .. ".*%d+/%d+.*)$")
    end
    if not body or body == "" then return end
    local tint = body:sub(1, 10):lower()
    if tint == "|cffededed" or tint == "|cffeeeeee" or tint == "|cffefefef" then
        body = colorCodes.questTitle .. body:sub(11)
    end
    return objectiveInset .. (rate and WithReward(body .. "|r", rate) or body)
end

local function HasRightText(tooltip, i)
    local right = tooltip.GetRightLine and tooltip:GetRightLine(i)
    if not right or (right.IsShown and not right:IsShown()) then return false end
    local value = right:GetText()
    return IsSecret(value) or (value ~= nil and value ~= "")
end

local function FindQuestTitleRows(tooltip, byTitle, matchQuest, firstItemLine)
    local rows, ids, seen = {}, {}, {}
    if not (tooltip.GetLeftLine and (matchQuest or next(byTitle))) then return rows, ids end
    local inObjectives
    for i = firstItemLine or (matchQuest and 2 or 1), tooltip:NumLines() do
        local row = tooltip:GetLeftLine(i)
        local text = row and row:GetText()
        if IsSecret(text) or type(text) ~= "string" or (firstItemLine and HasRightText(tooltip, i)) then
            inObjectives = false
        elseif inObjectives and text:sub(1, 3) == "   " then
            local styled = ObjectiveLine(text)
            if styled then
                local heading = rows[#rows]
                heading[#heading + 1] = {font = row, text = styled}
            end
        else
            local prefix, title, id, marker
            if matchQuest then
                -- Questie uses different icons on offers, turn-ins and item drops.
                local icon
                prefix, icon, title = text:match("^(|TInterface\\Addons\\Questie\\Icons\\([^:]+):[^|]*|t)(.*)$")
                id = matchQuest(icon, title or text)
                marker = id and questIcons[icon]
                inObjectives = id and not icon
                if inObjectives then
                    -- Objective titles have no leading texture. Keep the
                    -- state Questie printed, even before the next log event.
                    local state = PrintedState(text)
                    marker = state == -1 and "locked" or state == 1 and "ready" or "active"
                end
                if marker then prefix = addon.JournalIconMarkup(marker, 16, id) .. " " end
            else
                -- Questie may indent giver lines with spaces or a reputation texture.
                prefix, title = text:match("^(%s*|T[^|]*|t%s*)(.*)$")
                if not prefix then prefix, title = text:match("^(%s*)(.*)$") end
                id = byTitle[MapTitleKey(title, tooltip.ShownAsMapIcon)]
                -- A delivery can be rendered complete before WoW confirms it.
                -- Only fall back to an unambiguous title and a known state label.
                if id == nil and PrintedState(title) ~= 0 then
                    local plain = title:gsub(" |cFF%x%x%x%x%x%x[^|]+|r|r$", "|r")
                    local candidate = byTitle[MapTitleKey(plain, tooltip.ShownAsMapIcon)]
                    if candidate and GetTooltipQuestTitle(candidate, addon.QuestieDisplayOptions, PrintedState(title)) == title then
                        id = candidate
                    end
                end
            end
            if id then
                rows[#rows + 1] = {font = row, prefix = prefix or "", title = title or text, id = id,
                    map = not matchQuest, offer = marker == "available"}
                if not seen[id] then
                    ids[#ids + 1], seen[id] = id, true
                end
            end
        end
    end
    return rows, ids
end

local function AnnotatedTitle(title, xp)
    if xp then title = WithReward(title, xp) end
    return title
end

local function WithLabel(title, label)
    return label and (title .. "  " .. label) or title
end

local function CompactTitle(id, name, profile, detail, repeatOffer, level)
    local title, levelShown = addon.GetQuestTooltipTitle(id, name, profile.enableTooltipsQuestLevel,
        profile.tooltipQuestIDs, level)
    if repeatOffer then
        -- A same-name terminal repeat is a separate offer, even with tags hidden.
        local kind, tint = addon.GetQuestDisplayType(id)
        return WithLabel(title, addon.FormatCompactQuestLabel(kind, tint))
    end
    return WithLabel(title, addon.GetQuestStyleLabel(id, detail, true, levelShown))
end
addon.CompactQuestTooltipTitle = CompactTitle

local function UpdateQuestTitles(rows, details, addXP, showTags)
    local added
    for _, row in ipairs(rows) do
        local detail = details[row.id]
        local xp = addXP and addon.GetQuestRewardXPText(row.id)
        local name = addon.QuestData.Quest(row.id, "name")
        if not IsSecret(name) and type(name) == "string" and name ~= "" then
            local title = CompactTitle(row.id, name, addon.QuestieDisplayOptions, showTags ~= false and detail)
            local prefix = row.prefix
            if row.map then
                local state = PrintedState(row.title)
                if state == 0 then state = addon.GetQuestLogState(row.id) end
                local marker = state == -1 and "locked" or state == 1 and "ready"
                    or addon.IsQuestInLog(row.id) and "active" or detail and detail.state == "locked" and "locked"
                    or "available"
                prefix = prefix .. addon.JournalIconMarkup(marker, 16, row.id) .. " "
            end
            row.font:SetText(prefix .. AnnotatedTitle(title, xp))
            for _, line in ipairs(row) do line.font:SetText(line.text) end
            added = true
        end
    end
    return added
end

local function AddColoredLine(tooltip, text, color)
    tooltip:AddLine(text, color[1], color[2], color[3], true)
end

-- Profession notes may repeat the lock with only a different prefix or period.
local function RequirementKey(text)
    return text:gsub("^Requires ", ""):gsub("%.$", "")
end

-- Only a single-quest tooltip has an unambiguous place for extra requirements.
local function AddQuestRequirements(tooltip, quest)
    if not quest then return end
    local restriction = quest.state == "locked" and quest.status
    if not (restriction or quest.missing or quest.requirement) then return end
    tooltip:AddLine(" ")
    if restriction then AddColoredLine(tooltip, restriction, colors.locked) end
    if quest.missing then AddColoredLine(tooltip, quest.missing, colors.locked) end
    local note = quest.requirement
    if note and (not restriction or RequirementKey(note) ~= RequirementKey(restriction)) then
        AddColoredLine(tooltip, note, colors.secondary)
    end
    return true
end

function addon.AddQuestTooltipDetails(tooltip, ids)
    local settings = QuestieControllerDetailsSettings or {}
    local single = #ids == 1
    local details = addon.GetQuestTooltipDetails(ids, single)
    local profile = addon.QuestieDisplayOptions
    local byTitle = {}
    for id, quest in pairs(details) do
        if not tooltip.ShownAsMapIcon then
            AddTitleLookup(byTitle, quest.name, id)
            local log = C_QuestLog
            local title = log and log.GetTitleForQuestID and log.GetTitleForQuestID(id)
            if not IsSecret(title) and type(title) == "string" then AddTitleLookup(byTitle, title, id) end
        end
        local title = GetTooltipQuestTitle(id, profile)
        AddTitleLookup(byTitle, MapTitleKey(title, tooltip.ShownAsMapIcon), id)
        local state = addon.GetQuestLogState(id)
        if state ~= 0 then
            local labeled = GetTooltipQuestTitle(id, profile, state)
            AddTitleLookup(byTitle, MapTitleKey(labeled, tooltip.ShownAsMapIcon), id)
        end
    end
    local rows = FindQuestTitleRows(tooltip, byTitle)
    if #rows == 0 then return end
    local added = UpdateQuestTitles(rows, details, false, settings.mapQuestTags)
    return AddQuestRequirements(tooltip, single and details[ids[1]]) or added
end

local function PublicText(value)
    if not IsSecret(value) and type(value) == "string" and value ~= "" then return value end
end

local function PublicNumber(value)
    if not IsSecret(value) and type(value) == "number" then return value end
end

local function PanTarget(name, npc)
    local read = addon.QuestData.Npc
    -- Object IDs and NPC IDs overlap. Require the corrected NPC name as well.
    if not npc or npc <= 0 or read(npc, "name") ~= name then return name end
    local low, high = read(npc, "minLevel"), read(npc, "maxLevel")
    if not low or low <= 0 then return name end
    local levels = high and high > low and (low .. "-" .. high) or tostring(low)
    return name .. " (" .. levels .. (read(npc, "rank") == 1 and "+" or "") .. ")"
end

local function PanEntries(hover, showParty)
    local entries, groups, inLog = {}, {}, {}
    local function Add(id, name, giver, offer, turnIn)
        local group = giver or ""
        groups[group] = groups[group] or {}
        local entry = groups[group][id]
        if not entry then
            entry = {id = id, name = name, giver = giver, offer = offer, turnIn = turnIn,
                level = addon.QuestData.Quest(id, "questLevel") or 0, indices = {}, targets = {}}
            groups[group][id] = entry
            entries[#entries + 1] = entry
        end
        return entry
    end
    local selected
    if not hover.questie then
        -- LT has no nearby pin match. Read readiness independently of the
        -- giver so both modes agree even before WoW's completion flag updates.
        local ready = not hover.offer and addon.IsQuestInLog(hover.id)
            and addon.IsQuestReadyForTurnIn(hover.id)
        local turnIn = hover.match and ready
        local giver = (hover.offer or turnIn) and hover.match and PublicText(hover.match.Name)
        selected = Add(hover.id, hover.name, giver or hover.target, hover.offer, turnIn)
        selected.native = true
        selected.ready = ready
        if not hover.pins or #hover.pins == 0 then return entries end
    end
    for i, data in ipairs(hover.pins) do
        local id, target = data.Id, PublicText(data.Name)
        local offer, turnIn = data.Type == "available", data.Type == "complete"
        local objective = data.ObjectiveData
        local remote = objective and objective.IsPartyObjective
        if not (offer or turnIn) and inLog[id] == nil then inLog[id] = addon.IsQuestInLog(id) end
        -- A native log pin represents the whole quest. Merge its nearby
        -- objective names without adding a second copy beside a giver.
        local stale = selected and selected.id == id and (selected.offer or selected.turnIn)
        local include = (hover.questie and i == 1) or offer or turnIn or (remote and showParty) or inLog[id]
        if include and not stale then
            local giver = (offer or turnIn) and target or nil
            local entry = Add(id, data.QuestData.name, giver, offer, turnIn)
            if not (offer or turnIn) then
                local index = PublicNumber(data.ObjectiveIndex)
                if remote then entry.remote = true end
                if objective and (objective.IsSourceItem or objective.IsRequiredSourceItem) then
                    index = nil
                elseif objective and PublicNumber(objective.RealObjectiveIndex) and objective.RealObjectiveIndex > 0 then
                    index = objective.RealObjectiveIndex
                end
                if index and index <= 0 then index = nil end
                local description = objective and (not remote or showParty) and PublicText(objective.Description)
                local slot = index or 0
                local names
                -- Special objectives and source items have no native counter.
                -- Keep their instructions and targets together in pin order.
                if (index and index > 64) or (not index and description) then
                    entry.extras = entry.extras or {}
                    local key = slot .. "\t" .. (description or "")
                    if not entry.extras[key] then
                        local extra = {description = description, targets = {}}
                        entry.extras[key] = extra
                        entry.extras[#entry.extras + 1] = extra
                    end
                    names = entry.extras[key].targets
                else
                    if index then entry.indices[index] = true end
                    if remote and description then
                        entry.remoteText = entry.remoteText or {}
                        entry.remoteText[slot] = entry.remoteText[slot] or description
                    end
                    if target then
                        names = entry.targets[slot] or {}
                        entry.targets[slot] = names
                    end
                end
                if target then
                    local npc = data.Type ~= "object" and PublicNumber(data.ObjectiveTargetId)
                    names[target] = npc or false
                end
            end
        end
    end
    table.sort(entries, function(a, b)
        if a.giver ~= b.giver then return a.giver and (not b.giver or a.giver < b.giver) or false end
        if a.level ~= b.level then return a.level < b.level end
        return a.id < b.id
    end)
    return entries
end

local function PanTargetText(targets)
    local names = {}
    for name, npc in pairs(targets) do names[#names + 1] = PanTarget(name, npc) end
    table.sort(names)
    return table.concat(names, "\n")
end

local inset, targetInset, progressInset = TooltipIndent(10), TooltipIndent(14), TooltipIndent(21)
local iconGap, linkInset = TooltipIndent(4), TooltipIndent(10 + 16 + 4)

local function IndentLines(prefix, text)
    return prefix .. text:gsub("\n", "\n" .. prefix)
end

-- Native word wrap drops the indent after the first line. Measure only when
-- rebuilding an expanded tooltip, using the same body font as GameTooltip.
local panMeasure
local function PanWidth(text)
    if not panMeasure then
        panMeasure = UIParent:CreateFontString(nil, "ARTWORK", "GameTooltipText")
        panMeasure:SetWordWrap(false)
        panMeasure:Hide()
    end
    panMeasure:SetText(text)
    return panMeasure:GetUnboundedStringWidth()
end

local function PanBodyWidth(tooltip)
    local screen = UIParent:GetWidth() * UIParent:GetEffectiveScale() / tooltip:GetEffectiveScale()
    return math.min(400, screen - 50)
end

local function AddPanDescription(tooltip, text)
    local width = PanBodyWidth(tooltip)
    for paragraph in text:gmatch("[^\r\n]+") do
        local line, size = paragraph, PanWidth(paragraph)
        -- Leave inline markup and unbroken words intact for the client's wrapper.
        if size > width and not paragraph:find("|", 1, true) then
            line = ""
            for word in paragraph:gmatch("%S+") do
                local candidate = line == "" and word or (line .. " " .. word)
                local length = PanWidth(candidate)
                if line ~= "" and length > width then
                    tooltip:AddLine(inset .. line, 0.9, 0.9, 0.9, size > width)
                    line, size = word, PanWidth(word)
                else
                    line, size = candidate, length
                end
            end
        end
        tooltip:AddLine(inset .. line, 0.9, 0.9, 0.9, size > width)
    end
end

local function PanObjectiveText(entry, expanded, useWaypoint, objectives)
    local id, log = entry.id, C_QuestLog
    if useWaypoint and log.GetNextWaypointText then
        local tracked = C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID and C_SuperTrack.GetSuperTrackedQuestID()
        local focused = QuestMapFrame_GetFocusedQuestID and QuestMapFrame_GetFocusedQuestID()
        if PublicNumber(tracked) == id or PublicNumber(focused) == id then
            local waypoint = PublicText(log.GetNextWaypointText(id))
            if waypoint then return (QUEST_DASH or "- ") .. waypoint end
        end
    end
    if not objectives then return end
    local lines, seen = {}, {}
    for index, row in ipairs(objectives) do
        local names = entry.names[index]
        local text = IsPublicTable(row) and PublicText(row.text)
        local key = text and ((names or "") .. "\t" .. text)
        if (entry.native or not next(entry.indices) or entry.indices[index]) and not (entry.party and entry.party.playerIndices[index])
            and key and not IsSecret(row.finished)
            and (row.finished == false or (expanded and row.finished == true)) then
            entry.covered[index] = "native"
            if not seen[key] then
                local done, total = PublicNumber(row.numFulfilled), PublicNumber(row.numRequired)
                local color = row.finished and colorCodes.completed or "|cffeeeeee"
                if done and total and total > 0 and addon.IsQuestieReady() then
                    color = addon.GetObjectiveCountColor(done, total)
                end
                if names then lines[#lines + 1] = "|cffdddddd" .. IndentLines(targetInset, names) .. "|r" end
                local line = expanded and IndentLines(names and progressInset or targetInset, text)
                    or (QUEST_DASH or "- ") .. text
                lines[#lines + 1] = color .. line .. "|r"
                seen[key] = true
            end
        end
    end
    if #lines > 0 then return table.concat(lines, "\n") end
end

local function AddPanPartyRows(tooltip, entry, expanded)
    local progress, indices = entry.party, entry.indices
    local remaining = math.max(3, math.floor(UIParent:GetHeight() * UIParent:GetEffectiveScale()
        / tooltip:GetEffectiveScale() / 18) - 12)
    for i, group in ipairs(progress) do
        if entry.native or not group.index or not next(indices) or indices[group.index] then
            local needed = #group + (group.title and 1 or 0)
            if needed > remaining then
                AddColoredLine(tooltip, addon.FieldTracker:PartyOverflowText(progress, i), colors.secondary)
                break
            end
            local names = entry.covered[group.index] ~= "native" and entry.names[group.index]
            if names then tooltip:AddLine(IndentLines(targetInset, names), 0.87, 0.87, 0.87, true) end
            local prefix = expanded and (names and progressInset or targetInset) or ""
            if group.title then AddColoredLine(tooltip, prefix .. group.title, colors.questTitle) end
            for _, row in ipairs(group) do
                tooltip:AddDoubleLine(prefix .. "   " .. row.name, row.value or "", 1, 1, 1, 1, 1, 1)
            end
            remaining = remaining - needed
        end
    end
end

local function PanTitle(entry, expanded, profile, detail, showTag)
    local id = entry.id
    local marker = entry.marker
    if marker == "available" and detail and detail.state == "locked" then marker = "locked" end
    local prefix = addon.JournalIconMarkup(marker, 16, profile and id) .. " "
    local name = PublicText(addon.QuestData.Quest(id, "name"))
    if profile and name then
        return CompactTitle(id, name, profile, showTag and detail), prefix
    end
    -- Retain the native title while quest data is loading.
    local log = C_QuestLog
    local title = PublicText(log and log.GetTitleForQuestID and log.GetTitleForQuestID(id))
    if title and entry.native and not expanded then
        local decorated = SetQuestTitleLevelAndDifficultyColor and SetQuestTitleLevelAndDifficultyColor(id, title)
        title = PublicText(decorated) or title
    end
    title = title or PublicText(entry.name) or name
    if title and showTag and detail and detail.tag then title = FormatTaggedTitle(title, detail.tag) end
    return title, prefix
end

local function AddPanTitle(tooltip, title, xp, money, prefix)
    local reward = {}
    if xp then
        local color = title:match("^" .. colorCode) or colorCodes.ready
        reward[#reward + 1] = color .. "(" .. xp .. ")|r"
    end
    if money then reward[#reward + 1] = "|cffffffff(" .. money .. ")|r" end
    if prefix then title = prefix .. title end
    if #reward == 0 then
        -- Size the tooltip to the header so the chain step stays beside the name.
        tooltip:AddLine(title, colors.heading[1], colors.heading[2], colors.heading[3], false)
    else
        tooltip:AddDoubleLine(title, table.concat(reward, "  "), 1, 1, 1, 1, 1, 0)
    end
end

local panIcons = {
    reputation = addon.JournalIconMarkup("reputation", 16) .. iconGap,
    chain = addon.JournalIconMarkup("nextQuest", 16) .. iconGap,
    breadcrumb = addon.JournalIconMarkup("breadcrumb", 16) .. iconGap,
}

local function AddPanReputation(tooltip, text, rewards)
    if not text then return end
    local prefix = inset .. panIcons.reputation
    local width = PanBodyWidth(tooltip) - 20
    if PanWidth(text) <= width then
        tooltip:AddLine(prefix .. text, 0.58, 0.75, 1)
        return
    end
    -- Pack whole faction amounts onto each line. Only a single oversized
    -- reward needs the client's word wrap.
    local line
    for _, reward in ipairs(rewards) do
        local candidate = line and (line .. " / " .. reward) or reward
        if line and PanWidth(candidate) > width then
            tooltip:AddLine(prefix .. line, 0.58, 0.75, 1, PanWidth(line) > width)
            prefix, line = linkInset, reward
        else
            line = candidate
        end
    end
    if line then tooltip:AddLine(prefix .. line, 0.58, 0.75, 1, PanWidth(line) > width) end
end

local function PanRewards(id, settings)
    local xp, money
    if settings.panXP ~= false then xp = addon.GetQuestRewardXPText(id) end
    if settings.panMoney ~= false then money = addon.GetPanMoneyText(id) end
    return xp, money
end

local function AddLinkHeading(tooltip, label)
    tooltip:AddLine(inset .. label .. ":", 0.86, 0.86, 0.86)
end

local function AddPanLinks(tooltip, label, ids, profile, settings, repeatID)
    if #ids == 0 then return end
    AddLinkHeading(tooltip, label)
    local details = settings.mapQuestTags ~= false and addon.GetQuestTooltipDetails(ids) or {}
    for _, id in ipairs(ids) do
        local name = PublicText(addon.QuestData.Quest(id, "name"))
        local title = name and CompactTitle(id, name, profile, details[id], id == repeatID)
            or GetTooltipQuestTitle(id, profile)
        local xp, money = PanRewards(id, settings)
        AddPanTitle(tooltip, title, xp, money, linkInset)
    end
end

local function UsePanOption(value, questieDefault)
    if value == nil then return questieDefault end
    return value
end

local function AddPanSummary(tooltip, entry, profile, detail, settings)
    local id = entry.id
    local instance = addon.GetPanInstanceName(id)
    if instance then tooltip:AddLine(inset .. "Instance: " .. instance, 0.7, 0.7, 0.7) end
    if entry.offer or entry.turnIn or entry.native then
        local text = settings.panDescriptions ~= false and addon.QuestData.Quest(id, "objectivesText")
        if PublicText(text) then text = {text} end
        if IsPublicTable(text) then
            for _, line in ipairs(text) do
                if PublicText(line) then AddPanDescription(tooltip, line) end
            end
        end
        local minimum = addon.QuestData.Quest(id, "requiredLevel")
        if type(minimum) == "number" and minimum > 1 and addon.GetPlayerLevel() < minimum then
            local label = "Requires level " .. minimum
            if not detail or detail.status ~= label then AddColoredLine(tooltip, inset .. label, colors.muted) end
        end
        if settings.panReputation ~= false then AddPanReputation(tooltip, addon.GetPanReputationText(id)) end
    end
    if entry.breadcrumbs then
        AddPanLinks(tooltip, panIcons.breadcrumb .. "Breadcrumb Quests", addon.GetPanBreadcrumbs(id), profile, settings)
    end
    if entry.followUps then
        local ids = addon.GetPanFollowUps(id)
        local last = ids[#ids]
        local repeatID = last and addon.GetRepeatablePredecessor(last) and last
        local label = repeatID and "Follow-up quests" or "Next in chain"
        AddPanLinks(tooltip, panIcons.chain .. label, ids, profile, settings, repeatID)
    end
end

-- Avoid rebuilding chain and reputation lines when a quest event
-- leaves the visible progress unchanged.
local function ReadPanEntry(entry, expanded, questie, profile, settings, showParty)
    local id = entry.id
    local active = addon.IsQuestInLog(id)
    local state = active and addon.GetQuestLogState(id)
    entry.complete = state ~= -1 and (entry.turnIn or entry.ready or state == 1)
    entry.marker = state == -1 and "locked" or entry.complete and "ready" or entry.offer and "available" or "active"
    if profile then entry.kind = addon.GetQuestDisplayType(id) end
    local counters = entry.native or not entry.extras or next(entry.indices)
    local showProgress = settings.panProgress ~= false and not entry.complete
    local rows = counters and active and showProgress and C_QuestLog.GetQuestObjectives and C_QuestLog.GetQuestObjectives(id)
    if not IsPublicTable(rows) then rows = nil end
    entry.party = counters and (active or entry.remote) and showParty
        and addon.FieldTracker:GetPartyProgress(id, true, rows)
    -- Keep each creature list beside the matching objective in multi-target quests.
    entry.names, entry.covered = {}, {}
    for _, group in ipairs(entry.party or {}) do
        if group.index then entry.covered[group.index] = "party" end
    end
    local targets = {}
    if expanded and settings.panTargets ~= false then
        for index, values in pairs(entry.targets) do
            local names = PanTargetText(values)
            entry.names[index] = names
            targets[#targets + 1] = index .. ":" .. names
        end
        table.sort(targets)
    end
    local extras = {}
    for _, extra in ipairs(entry.extras or {}) do
        if expanded and settings.panTargets ~= false then extra.names = PublicText(PanTargetText(extra.targets)) end
        if not showProgress then extra.description = nil end
        extras[#extras + 1] = (extra.names or "") .. "\t" .. (extra.description or "")
    end
    if counters and showProgress then
        local useWaypoint = not questie and not expanded and not (entry.party and entry.party.hasPlayerObjectives)
        entry.objectives = active and PanObjectiveText(entry, expanded, useWaypoint, rows)
    end
    entry.missingProgress = counters and showProgress and not entry.offer and not entry.objectives
        and not entry.party and not entry.remote and not entry.extras
    if expanded and profile then
        entry.xp, entry.money = PanRewards(id, settings)
        local giver = entry.offer or entry.turnIn
        entry.breadcrumbs = giver and UsePanOption(settings.panBreadcrumbs, profile.enableTooltipsBreadcrumbQuests)
        local followUps = profile.enableTooltipsNextInChain and (giver or profile.enableTooltipsNextInChainOnActiveQuests)
        entry.followUps = UsePanOption(settings.panFollowUps, followUps)
    end
    local indices = {}
    for index in pairs(entry.indices) do indices[#indices + 1] = index end
    table.sort(indices)
    entry.targetText = entry.names[0]
    -- A teammate's tooltip may cover just one of several nearby objectives.
    for _, index in ipairs(indices) do
        if not entry.covered[index] then
            if questie and showProgress and not entry.remote then
                local row = rows and rows[index]
                if not IsPublicTable(row) or IsSecret(row.finished) or not row.finished then entry.missingProgress = true end
            end
            local names = entry.names[index]
            local description = showProgress and entry.remoteText and entry.remoteText[index]
            if names or description then
                entry.extras = entry.extras or {}
                entry.extras[#entry.extras + 1] = {names = names, description = description}
                extras[#extras + 1] = (names or "") .. "\t" .. (description or "")
            end
        end
    end
    return table.concat({id, entry.giver or "", tostring(entry.offer), tostring(entry.turnIn), tostring(active), tostring(entry.complete),
        table.concat(targets, "\n"), entry.objectives or "", entry.party and entry.party.key or "", table.concat(indices, ","),
        table.concat(extras, "\n"), entry.xp or "", entry.money or "", entry.marker, entry.kind or "",
        entry.breadcrumbs and "1" or "", entry.followUps and "1" or ""}, "\t")
end

local function DrawMapQuestRows(hover, tooltip)
    local expanded = hover.mode == "expanded"
    local profile = addon.IsQuestieReady() and addon.QuestieDisplayOptions
    local settings = QuestieControllerDetailsSettings or {}
    local showParty = profile and settings.panProgress ~= false
        and UsePanOption(settings.panParty, profile.showPartyQuestObjectives)
    local entries, ids, keys = PanEntries(hover, showParty), {}, {profile and "ready" or "waiting"}
    -- A profile can become readable while the same pin and counters stay visible.
    if profile then
        keys[#keys + 1] = profile.enableTooltipsQuestLevel and "level" or ""
        keys[#keys + 1] = profile.tooltipQuestIDs and "id" or ""
    end
    for _, entry in ipairs(entries) do
        ids[#ids + 1] = entry.id
        keys[#keys + 1] = ReadPanEntry(entry, expanded, hover.questie, profile, settings, showParty)
    end
    if hover.cursor then
        -- If the provider knows more quests than the current pin scan, leave
        -- its rows alone. Grouping off deliberately shows only the selected pin.
        local found = {}
        for _, entry in ipairs(entries) do
            if entry.missingProgress or not PublicText(addon.QuestData.Quest(entry.id, "name")) then return end
            found[entry.id] = true
        end
        if not found[hover.id] then return end
        if settings.panGroupPins ~= false then
            if not showParty then
                -- Nearby party-only pins are intentionally filtered from PanEntries.
                for _, pin in ipairs(hover.pins or {}) do
                    if pin.ObjectiveData and pin.ObjectiveData.IsPartyObjective then found[pin.Id] = true end
                end
            end
            for _, id in ipairs(hover.expected or {}) do
                if not found[id] then return end
            end
        end
    end
    local key = table.concat(keys, "\n")
    if hover.cursor then
        if key == hover.key then return false end
        hover.key = key
    else
        if key == hover.key and tooltip:IsShown() then return end
        hover.key = key
        if not tooltip:IsShown() then
            -- Keep the pin as owner, but avoid following its fractional movement during zoom.
            tooltip:SetOwner(hover.node, "ANCHOR_NONE")
            tooltip:ClearAllPoints()
            tooltip:SetPoint("BOTTOMLEFT", hover.anchor, "TOPRIGHT", 8, 0)
        end
        tooltip:ClearLines()
    end
    local details = profile and (#ids == 1 or settings.mapQuestTags ~= false)
        and addon.GetQuestTooltipDetails(ids, #ids == 1) or {}
    local giver
    for i, entry in ipairs(entries) do
        if i > 1 and (giver ~= entry.giver or (expanded and not giver)) then tooltip:AddLine(" ") end
        if settings.panGivers ~= false and entry.giver and entry.giver ~= giver then
            tooltip:AddLine(entry.giver, 0.2, 1, 0.2)
        end
        giver = entry.giver
        local detail = details[entry.id]
        local showTag = settings.mapQuestTags ~= false
        local title, prefix = PanTitle(entry, expanded, profile, detail, showTag)
        if not title then
            hover.key = nil
            title = "Quest #" .. entry.id
        end
        AddPanTitle(tooltip, title, entry.xp, entry.money, prefix)
        for _, extra in ipairs(entry.extras or {}) do
            if extra.names then tooltip:AddLine(IndentLines(targetInset, extra.names), 0.87, 0.87, 0.87, true) end
            if extra.description then
                if expanded then AddPanDescription(tooltip, extra.description)
                else AddColoredLine(tooltip, extra.description, colors.questTitle) end
            end
        end
        if PublicText(entry.targetText) then tooltip:AddLine(IndentLines(targetInset, entry.targetText), 0.87, 0.87, 0.87, true) end
        if entry.complete and not entry.turnIn then
            AddColoredLine(tooltip, (expanded and targetInset or "") .. (QUEST_WATCH_QUEST_READY or "Ready for turn-in"), colors.ready)
        elseif entry.objectives then
            AddColoredLine(tooltip, entry.objectives, colors.questTitle)
        end
        if entry.party then AddPanPartyRows(tooltip, entry, expanded) end
        if expanded and profile then AddPanSummary(tooltip, entry, profile, detail, settings) end
    end
    if #ids == 1 then AddQuestRequirements(tooltip, details[ids[1]]) end
    return true
end

function addon.ShowPanQuestTooltip(hover)
    if DrawMapQuestRows(hover, hover.tooltip) then hover.tooltip:Show() end
end

-- Stage cursor rows before clearing the provider's tooltip. Keep its owner,
-- anchor and normal OnLeave behavior. A partial read must not leave a blank box.
local cursorRows = {}
function cursorRows:AddLine(...)
    self[#self + 1] = {...}
end
function cursorRows:AddDoubleLine(...)
    self[#self + 1] = {double = true, ...}
end
function cursorRows:GetEffectiveScale()
    return self.scale
end

function addon.GetMapCursorRows(hover, tooltip)
    local rows = setmetatable({scale = tooltip:GetEffectiveScale()}, {__index = cursorRows})
    local drawn = DrawMapQuestRows(hover, rows)
    if drawn == false then return false end
    if drawn and #rows > 0 then return rows end
end

-- Only replace known native quest rows. Extra rewards, action hints and
-- other providers' data stay in place when we cannot account for them.
function addon.CheckMapCursorLines(hover, tooltip)
    local count, id = tooltip:NumLines(), hover.id
    if count == 0 then return end
    local log = C_QuestLog
    local objectives
    for i = 1, count do
        local left = tooltip:GetLeftLine(i)
        local right = tooltip.GetRightLine and tooltip:GetRightLine(i)
        local text, value = left and left:GetText(), right and right:GetText()
        if IsSecret(text) or IsSecret(value) then return end
        if not hover.questie then
            if PublicText(value) or not PublicText(text) then return end
            if i == 1 then
                local title = MapTitleKey(text, false)
                if title ~= PublicText(addon.QuestData.Quest(id, "name"))
                    and title ~= PublicText(log and log.GetTitleForQuestID and log.GetTitleForQuestID(id)) then return end
            elseif hover.openMapKind == "log" and i == count
                and (text:match("^|cffffd100.-|r:") or text:match("^|cffffd100.-|r：")) then
                hover.footer = text
            elseif text ~= hover.target and text ~= QUEST_WATCH_QUEST_READY then
                if not objectives then
                    objectives = {}
                    local rows = log and log.GetQuestObjectives and log.GetQuestObjectives(id)
                    for _, row in ipairs(IsPublicTable(rows) and rows or {}) do
                        local label = IsPublicTable(row) and PublicText(row.text)
                        if label then objectives[label] = true end
                    end
                    local waypoint = PublicText(log and log.GetNextWaypointText and log.GetNextWaypointText(id))
                    if waypoint then objectives[waypoint] = true end
                end
                local label, dash = text:gsub(colorCode, ""):gsub("|r", ""), QUEST_DASH or "- "
                if label:sub(1, #dash) == dash then label = label:sub(#dash + 1) end
                if not objectives[label] then return end
            end
        end
    end
    return true
end

local function NPCDetailsEnabled(settings, combat, instance)
    return (settings.npcQuestXP ~= false or settings.npcQuestTags ~= false)
        and (not combat or settings.npcInCombat ~= false)
        and (not instance or settings.npcInInstances)
end

-- Settings examples use fixed data so they work without a target, map or party.
-- Reuse the live row formatters, but never touch GameTooltip or the quest log.
local function PreviewHeading(tooltip, context)
    tooltip:AddDoubleLine("Preview", context, 1, 0.85, 0.61, 0.77, 0.72, 0.65)
    tooltip:AddLine(" ")
end

local samples = {
    [784] = {"|cffff8040[7]", "Vanquish the Betrayers", "QC 1/2"},
    [825] = {"|cffff4040[8]", "From The Wreckage....", "QC 2/2"},
    [443] = {"|cffffff00[17]", "Rot Hide Ichor", "QC 4/8"},
    [4402] = {"|cffffff00[3]", "Galgar's Cactus Apple Surprise"},
    [361] = {"|cffffff00[7]", "A Letter Undelivered"},
    [805] = {"|cffffff00[5]", "Report to Sen'jin Village"},
    [792] = {"|cffffff00[4]", "Vile Familiars"},
}
local function PreviewCompactTitle(id, tags)
    local sample, profile = samples[id], addon.QuestieDisplayOptions
    local title = addon.FormatQuestStyleTitle(sample[2], profile.tooltipQuestIDs and id,
        profile.enableTooltipsQuestLevel and sample[1], sample[1]:sub(1, 10))
    return WithLabel(title, tags ~= false and addon.FormatCompactQuestLabel(sample[3]))
end

local function PreviewOriginalTitle(id)
    local sample, profile = samples[id], addon.QuestieDisplayOptions
    local prefix = profile.enableTooltipsQuestLevel and (sample[1] .. " ") or sample[1]:sub(1, 10)
    return prefix .. addon.FormatQuestName(sample[2], profile.tooltipQuestIDs and id) .. "|r"
end

function addon.PreviewNPCTooltip(tooltip, key, settings)
    local combat, instance = key == "npcInCombat", key == "npcInInstances"
    local enabled = NPCDetailsEnabled(settings, combat, instance)
    local function QuestLine(marker, visible, id, reward)
        local done = marker == "ready"
        if not enabled or visible == false then
            if done then return "|cffffff00?|r " .. PreviewOriginalTitle(825) .. " |cff40ff40(Complete)|r" end
            return "|cffff8040!|r " .. PreviewOriginalTitle(id)
        end
        local title = PreviewCompactTitle(id, settings.npcQuestTags)
        local xp = settings.npcQuestXP ~= false and reward
        return addon.JournalIconMarkup(marker, 16) .. " " .. AnnotatedTitle(title, xp)
    end
    PreviewHeading(tooltip, combat and "In combat" or instance and "In an instance" or
        key == "npcObjectives" and "NPC and object" or key == "npcOffers" and "NPC and item" or "World NPC")
    local noGiverDetails = settings.npcOffers == false and settings.npcTurnIns == false
    local useObjective = key == "npcObjectives" or (key ~= "npcOffers" and key ~= "npcTurnIns"
        and (noGiverDetails or ((combat or instance) and settings.npcObjectives ~= false)))
    if useObjective then
        local function Objective(id, reward, progress)
            local title = PreviewOriginalTitle(id)
            if enabled and settings.npcObjectives ~= false then
                title = PreviewCompactTitle(id, settings.npcQuestTags)
                title = addon.JournalIconMarkup("active", 16) .. " " .. AnnotatedTitle(title, settings.npcQuestXP ~= false and reward)
                progress = ObjectiveLine(progress)
            end
            tooltip:AddLine(title)
            tooltip:AddLine(progress)
        end
        tooltip:AddLine("Rot Hide Plague Weaver", 1, 0.35, 0.3)
        Objective(443, "1,250 XP", "   |cFFEEEEEE7/8 Rot Hide Ichor  |cFF999999[30%]|r")
        if key == "npcObjectives" then
            tooltip:AddLine(" ")
            tooltip:AddLine("Cactus Apple", 1, 1, 1)
            Objective(4402, "380 XP", "   |cFFEEEEEE4/10 Cactus Apple")
        end
    else
        tooltip:AddLine("Gar'Thok", 0.2, 1, 0.2)
        tooltip:AddLine(QuestLine("available", settings.npcOffers, 784, "625 XP"))
        tooltip:AddLine(QuestLine("ready", settings.npcTurnIns, 825, "700 XP"))
        if key == "npcOffers" then
            tooltip:AddLine(" ")
            tooltip:AddLine("A Letter to Yvette", 1, 1, 1)
            tooltip:AddLine(QuestLine("available", settings.npcOffers, 361, "475 XP"))
        end
    end
    if settings.npcQuestXP == false and settings.npcQuestTags == false then
        AddColoredLine(tooltip, "Enable quest XP or tags to see added details.", colors.muted)
    elseif noGiverDetails and settings.npcObjectives == false then
        AddColoredLine(tooltip, "Enable at least one quest type to see added details.", colors.muted)
    end
end

local function PreviewMapOffer(tooltip, settings, profile)
    if settings.panGivers ~= false then tooltip:AddLine("Gar'Thok", 0.2, 1, 0.2) end
    local coins = GetCoinTextureString or (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString)
    local money = settings.panMoney ~= false and (coins and coins(175) or "1s 75c")
    local xp = settings.panXP ~= false
    local title = PreviewCompactTitle(784, settings.mapQuestTags)
    AddPanTitle(tooltip, title, xp and "625 XP", money, addon.JournalIconMarkup("available", 16) .. " ")
    if settings.panDescriptions ~= false then
        AddPanDescription(tooltip, "Defeat the Kul Tiras troops and return to Gar'Thok in Razor Hill.")
    end
    if settings.panReputation ~= false then
        AddPanReputation(tooltip, "+100 Orgrimmar / +100 Darkspear Trolls", {"+100 Orgrimmar", "+100 Darkspear Trolls"})
    end
    if UsePanOption(settings.panBreadcrumbs, profile.enableTooltipsBreadcrumbQuests) then
        AddLinkHeading(tooltip, panIcons.breadcrumb .. "Breadcrumb Quests")
        AddPanTitle(tooltip, PreviewCompactTitle(805, settings.mapQuestTags), xp and "450 XP", nil, linkInset)
    end
    if UsePanOption(settings.panFollowUps, profile.enableTooltipsNextInChain) then
        AddLinkHeading(tooltip, panIcons.chain .. "Next in chain")
        AddPanTitle(tooltip, PreviewCompactTitle(825, settings.mapQuestTags), xp and "700 XP", nil, linkInset)
    end
end

local function PreviewMapObjective(tooltip, settings, profile)
    AddPanTitle(tooltip, PreviewCompactTitle(792, settings.mapQuestTags),
        settings.panXP ~= false and "360 XP", nil, addon.JournalIconMarkup("active", 16) .. " ")
    local target = settings.panTargets ~= false and "Vile Familiar (3-4)"
    if settings.panProgress ~= false and UsePanOption(settings.panParty, profile.showPartyQuestObjectives) then
        local party = {{index = 1, title = "Vile Familiar slain", {name = "You", value = "4/12"},
            {name = "|cff69ccf0Tala|r", value = "7/12"}}}
        AddPanPartyRows(tooltip, {party = party, names = {target}, indices = {}, covered = {}}, true)
        return
    end
    if target then tooltip:AddLine(targetInset .. target, 0.87, 0.87, 0.87) end
    if settings.panProgress ~= false then
        AddColoredLine(tooltip, (target and progressInset or targetInset) .. "4/12 Vile Familiar slain", colors.questTitle)
    end
end

function addon.PreviewMapTooltip(tooltip, key, settings)
    local profile = addon.QuestieDisplayOptions
    local objective = key == "panParty" or key == "panTargets" or key == "panProgress"
    local grouped = settings.panGroupPins ~= false
    PreviewHeading(tooltip, grouped and "Expanded · Nearby pins" or "Expanded · Single pin")
    if grouped or not objective then PreviewMapOffer(tooltip, settings, profile) end
    if grouped then tooltip:AddLine(" ") end
    if grouped or objective then PreviewMapObjective(tooltip, settings, profile) end
    if key == "panParty" and settings.panProgress == false then
        AddColoredLine(tooltip, "Enable objective progress to see party counts.", colors.muted)
    end
end

-- Questie adds quest lines to bag, tracker and clicked item links. Match
-- only quests that actually use this item, including quest-provided tools.
local function ItemSource(item, id, role)
    if role == "startedBy" then return PublicNumber(addon.QuestData.Item(item, "startQuest")) == id end
    if role ~= "objectives" then return end
    local read = addon.QuestData.Quest
    if PublicNumber(read(id, "sourceItemId")) == item then return true end
    for _, value in ipairs(SourceList(read(id, "requiredSourceItems"))) do
        if SourceID(value) == item then return true end
    end
    local groups = SourceList(read(id, "objectives"))
    for _, entry in ipairs(SourceList(groups[3])) do
        if SourceID(entry, true) == item then return true end
    end
    for _, spell in ipairs(SourceList(groups[6])) do
        if IsPublicTable(spell) and PublicNumber(spell[3]) == item then return true end
    end
end

local function DisplayedItem(tooltip, data)
    if tooltip:IsForbidden() or tooltip.ShownAsMapIcon or not IsPublicTable(data)
        or not IsPublicTable(data.lines) or IsSecret(data.id) then return end
    local primary = tooltip:GetPrimaryTooltipData()
    if not IsPublicTable(primary) or primary ~= data then return end
    local _, link = tooltip:GetItem()
    if IsSecret(link) then return end
    local linked = type(link) == "string" and tonumber(link:match("item:(%d+)"))
    if link and (not linked or (data.id and data.id ~= linked)) then return end
    local item = PublicNumber(data.id) or linked
    if item and item > 0 then return item end
end

-- WoW records the rendered index on each native line. Keep all stats,
-- comparison text and objective textures. Only a typed quest heading with
-- a confirmed identity may change inside the native part of the tooltip.
local function ItemQuestRows(tooltip, data, item, profile)
    local types = Enum.TooltipDataLineType
    local native, last = {}, math.max(1, #data.lines)
    for _, line in ipairs(data.lines) do
        if not IsPublicTable(line) or IsSecret(line.lineIndex) or IsSecret(line.type) then return end
        local index = PublicNumber(line.lineIndex)
        if index then
            last = math.max(last, index)
            if index > 1 and types and types.QuestTitle and line.type == types.QuestTitle then
                local font, id = tooltip:GetLeftLine(index), PublicNumber(line.id)
                local title = font and PublicText(font:GetText())
                if id and id > 0 and title and title == PublicText(line.leftText) and not HasRightText(tooltip, index)
                    and title == PublicText(addon.QuestData.Quest(id, "name")) then
                    local marker
                    if addon.IsQuestInLog(id) then
                        local state = addon.GetQuestLogState(id)
                        marker = state == -1 and "locked" or state == 1 and "ready" or "active"
                    elseif ItemSource(item, id, "startedBy") then
                        marker = "available"
                    end
                    if marker then
                        native[#native + 1] = {font = font, id = id, offer = marker == "available",
                            prefix = addon.JournalIconMarkup(marker, 16, id) .. " "}
                    end
                end
            end
        end
    end
    if #native == 0 and last >= tooltip:NumLines() then return end
    local match = SourceQuestMatcher(nil, profile, {}, item, ItemSource)
    local rows, ids = FindQuestTitleRows(tooltip, nil, match, last + 1)
    for _, row in ipairs(native) do
        rows[#rows + 1], ids[#ids + 1] = row, row.id
    end
    return rows, ids
end

local itemHovers = {}

local function RegisterItemTooltips()
    local kind = Enum.TooltipDataType.Item
    if not kind then return end
    local function Watch(tooltip)
        if not (tooltip and tooltip.HookScript and tooltip.GetLeftLine and tooltip.GetPrimaryTooltipData
            and tooltip.GetItem and tooltip.RebuildFromTooltipInfo) then return end
        local state = {}
        itemHovers[tooltip] = state
        local function Clear()
            state.data, state.pending = nil, nil
        end
        tooltip:HookScript("OnTooltipCleared", Clear)
        tooltip:HookScript("OnHide", Clear)
    end
    Watch(GameTooltip)
    Watch(ItemRefTooltip)
    Watch(addon.JournalRewardTooltip)
    TooltipDataProcessor.AddTooltipPostCall(kind, function(tooltip, data)
        local state = itemHovers[tooltip]
        if not state or state.data or not addon.QuestData.IsReady() then return end
        local profile, settings = addon.QuestieDisplayOptions, QuestieControllerDetailsSettings or {}
        if not profile.enableTooltips or GetNumGroupMembers() > 6 then return end
        local ok, item = pcall(DisplayedItem, tooltip, data)
        if not ok or not item then return end
        local enabled = NPCDetailsEnabled(settings, InCombatLockdown(), IsInInstance())
        local read, rows, ids = pcall(ItemQuestRows, tooltip, data, item, profile)
        if not read or not ids or #ids == 0 then return end
        state.data, state.item, state.count = data, item, tooltip:NumLines()
        if enabled then
            for i = #rows, 1, -1 do
                if settings[rows[i].offer and "npcOffers" or "npcObjectives"] == false then table.remove(rows, i) end
            end
            if #rows == 0 then return end
            local details = settings.npcQuestTags ~= false and addon.GetQuestTooltipDetails(ids) or {}
            UpdateQuestTitles(rows, details, settings.npcQuestXP ~= false)
        end
    end)
end

-- An item and a world tooltip can both be open. A synchronous quest event
-- during either rebuild must not start another refresh on the other frame.
local rebuilding
local function RedrawTooltip(redraw, tooltip)
    rebuilding = true
    local ok, err = pcall(redraw, tooltip)
    rebuilding = nil
    if not ok then geterrorhandler()(err) end
end

local function QueueItemRefresh(tooltip, state)
    -- Questie counts GameTooltip lines even for clicked links. Forcing a
    -- link rebuild can silently discard its quest rows and item ID.
    if tooltip == ItemRefTooltip or not state.data or state.pending or tooltip:IsForbidden() or not tooltip:IsShown() then return end
    local owner = tooltip:GetOwner()
    if IsSecret(owner) or not owner then return end
    local function Refresh()
        if state.pending ~= Refresh then return end
        state.pending = nil
        if tooltip:IsForbidden() or not tooltip:IsShown() then return end
        local current = tooltip:GetOwner()
        if IsSecret(current) or current ~= owner then return end
        local ok, item = pcall(DisplayedItem, tooltip, state.data)
        if not ok or item ~= state.item then return end
        if tooltip == addon.JournalRewardTooltip then
            -- The journal appends exactly one vendor price line.
            if tooltip:NumLines() == state.count + 1 then RedrawTooltip(addon.RefreshJournalRewardTooltip, tooltip) end
        elseif tooltip:NumLines() == state.count then
            RedrawTooltip(tooltip.RebuildFromTooltipInfo, tooltip)
        end
    end
    state.pending = Refresh
    C_Timer.After(0.1, Refresh)
end

-- Ask the client to fetch the same tooltip again. Reusing the rendered
-- lines would keep Questie's old counts and could append a second XP tag.
local function WorldTooltipData()
    local tooltip = GameTooltip
    if tooltip:IsForbidden() or not tooltip:IsShown() or tooltip.ShownAsMapIcon then return end
    local data = tooltip:GetPrimaryTooltipData()
    if not IsPublicTable(data) or IsSecret(data.type) then return end
    local types = Enum.TooltipDataType
    if types.Object and data.type == types.Object then return data end
    if data.type ~= types.Unit then return end
    local guid = data.guid
    if IsSecret(guid) or not guid or (type(guid) == "string" and
        (guid:match("^Creature%-") or guid:match("^Vehicle%-"))) then return data end
end

local function RegisterWorldTooltipRefresh()
    if not GameTooltip.RebuildFromTooltipInfo then return end
    local pending
    local function Cancel()
        pending = nil
    end
    local function QueueRefresh()
        if rebuilding then return end
        for tooltip, state in pairs(itemHovers) do QueueItemRefresh(tooltip, state) end
        if pending then return end
        local data = WorldTooltipData()
        if not data then return end
        local owner = GameTooltip:GetOwner()
        if IsSecret(owner) or not owner then return end
        local function Refresh()
            if pending ~= Refresh then return end
            pending = nil
            if WorldTooltipData() ~= data then return end
            local current = GameTooltip:GetOwner()
            if IsSecret(current) or current ~= owner then return end
            RedrawTooltip(GameTooltip.RebuildFromTooltipInfo, GameTooltip)
        end
        -- One kill can update several objectives and emit several events.
        pending = Refresh
        C_Timer.After(0.1, Refresh)
    end
    GameTooltip:HookScript("OnTooltipCleared", Cancel)
    GameTooltip:HookScript("OnHide", Cancel)
    local events = addon.CreateFrame("Frame", "WorldTooltipEvents")
    for _, event in ipairs({"QUEST_WATCH_UPDATE", "UNIT_QUEST_LOG_CHANGED", "QUEST_LOG_UPDATE",
        "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED"}) do
        events:RegisterEvent(event)
    end
    events:SetScript("OnEvent", QueueRefresh)
    if Questie.API.RegisterForQuestUpdates then Questie.API.RegisterForQuestUpdates(QueueRefresh) end
    addon.RefreshNPCTooltip = QueueRefresh
end

local function RegisterWorldQuestTooltips()
    local unitType = Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit
    if not (unitType and TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
        and GameTooltip and GameTooltip.GetPrimaryTooltipData and GameTooltip.GetLeftLine
        and addon.GetDatabaseQuestTitle) then return end
    RegisterItemTooltips()
    RegisterWorldTooltipRefresh()
    local added
    GameTooltip:HookScript("OnTooltipCleared", function() added = nil end)
    local function StyleWorldQuestLines(tooltip, data, object)
        if tooltip ~= GameTooltip or added or tooltip:IsForbidden() or tooltip.ShownAsMapIcon
            or not addon.QuestData.IsReady() or not IsPublicTable(data) then return end
        local settings = QuestieControllerDetailsSettings or {}
        local xp, tags = settings.npcQuestXP ~= false, settings.npcQuestTags ~= false
        if not NPCDetailsEnabled(settings, InCombatLockdown(), IsInInstance()) then return end
        local profile = addon.QuestieDisplayOptions
        if not (profile and profile.enableTooltips) or GetNumGroupMembers() > 6 then return end
        local primary = tooltip:GetPrimaryTooltipData()
        if not IsPublicTable(primary) or data ~= primary then return end
        local match
        if object then
            local first = IsPublicTable(data.lines) and data.lines[1]
            if not IsPublicTable(first) then return end
            local name = PublicText(first.leftText)
            if not name then return end
            match = SourceQuestMatcher(data, profile, settings, name, ObjectSource)
        else
            local npc = GetNPCId(tooltip, data)
            if not npc and not IsSecret(data.guid) and data.guid then return end
            match = NPCQuestMatcher(npc, data, profile, settings)
        end
        local rows, ids = FindQuestTitleRows(tooltip, nil, match)
        if #ids == 0 then return end
        -- The native tooltip resizes after this pass.
        added = UpdateQuestTitles(rows, tags and addon.GetQuestTooltipDetails(ids) or {}, xp)
    end
    TooltipDataProcessor.AddTooltipPostCall(unitType, function(tooltip, data)
        StyleWorldQuestLines(tooltip, data, false)
    end)
    local objectType = Enum.TooltipDataType.Object
    if objectType then
        TooltipDataProcessor.AddTooltipPostCall(objectType, function(tooltip, data)
            StyleWorldQuestLines(tooltip, data, true)
        end)
    end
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
if questieAPI and questieAPI.RegisterOnReady then questieAPI.RegisterOnReady(RegisterWorldQuestTooltips) end
RegisterImmersionQuestTitles()
