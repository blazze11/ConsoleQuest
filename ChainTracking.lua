local _, addon = ...

local colors, colorCodes = addon.JournalColors, addon.JournalColorCodes
local questieAPI = Questie.API

function addon.IsQuestieReady()
    if questieAPI and questieAPI.RegisterOnReady then return questieAPI.isReady == true end
    return Questie.started == true
end

local function SavedChains()
    if type(QuestieControllerDetailsTrackedChains) ~= "table" then
        QuestieControllerDetailsTrackedChains = {}
    end
    return QuestieControllerDetailsTrackedChains
end

local function IsFinished(record)
    return type(record.root) == "number" and addon.IsDungeonQuestTurnedIn(record.root)
end

function addon.GetChainTrackTarget(route, entry)
    if not (route and route.area and entry and entry.expandable and entry.state ~= "completed") then return end
    return {
        key = route.area .. ":" .. entry.id, area = route.area, root = entry.id,
        label = (route.area == "onyxia" or route.area == "quest") and route.name or entry.name,
    }
end

function addon.GetChainTracking(key)
    return SavedChains()[key]
end

function addon.UpdateChainTracking(target, change)
    if InCombatLockdown() then return end
    local records = SavedChains()
    local record = records[target.key]
    if change == "track" then
        if record or IsFinished(target) then return end
        records[target.key] = {area = target.area, root = target.root, label = target.label}
    elseif change == "openGuide" then
        if IsFinished(target) then return end
        record = record or {area = target.area, root = target.root, label = target.label}
        record.hidden, record.collapsed = nil, nil
        records[target.key] = record
    elseif change == "untrack" then
        records[target.key] = nil
        if target.area == "special" then addon.StopGuideRoute(target.key) end
    elseif record and change == "visibility" then
        record.hidden = not record.hidden or nil
    elseif record and change == "expansion" then
        record.collapsed = not record.collapsed or nil
    end
    addon.RefreshChainTracker()
end

local function IsTrackedChain(record, hidden)
    return type(record) == "table" and (record.hidden == true) == hidden and not IsFinished(record)
end

function addon.GetJournalQuestLogIDs()
    local ids = {}
    local log = C_QuestLog
    if not (log and log.GetInfo) then return ids end
    local index = 1
    while true do
        local info = log.GetInfo(index)
        if not info then return ids end
        if not info.isHeader and info.questID and info.questID > 0 then ids[info.questID] = true end
        index = index + 1
    end
end

local function SortChains(list)
    table.sort(list, function(a, b)
        if a.label == b.label then return a.key < b.key end
        return a.label < b.label
    end)
    return list
end

local function BuildGuideItem(key, guide, record, step)
    return {
        key = key, label = guide.label, area = "special", root = guide.target.root, saved = record,
        guide = guide, current = step, status = step and step.status,
        progress = ("%d/%d done"):format(guide.completed, guide.count),
    }
end

local function BuildChainItem(key, route, group, record, logIDs)
    local completed = 0
    local current = not logIDs and group.currentStepId == group.id and group
        or logIDs and logIDs[group.id] and group
    for _, step in ipairs(group.prerequisites) do
        if not step.optional and step.state == "completed" then completed = completed + 1 end
        if not current and (logIDs and logIDs[step.id] or not logIDs and step.id == group.currentStepId) then
            current = step
        end
    end
    if group.state == "completed" then completed = completed + 1 end
    current = current or group
    local status = current.status
    if logIDs then
        local position = group.stepNumbers[current.id]
        status = position and ("Step %d of %d · %s"):format(position, group.stepCount, status)
            or ("Optional step · " .. status)
    elseif group.stepPosition then
        status = group.stepPosition .. " · " .. status
    end
    return {
        key = key, area = route.area, root = group.id, route = route, group = group, current = current, saved = record,
        label = record and record.label or (route.area == "onyxia" or route.area == "quest") and route.name or group.name,
        status = status, progress = ("%d/%d done"):format(completed, group.stepCount),
    }
end

function addon.GetTrackedChains(hidden)
    local list, routes = {}, {}
    if not addon.IsQuestieReady() then return list end
    local records = SavedChains()
    if next(records) == nil then return list end
    local _, areas = addon.GetDungeonCatalogue()
    for key, record in pairs(records) do
        if IsTrackedChain(record, hidden) then
            local area = record.area
            if area == "special" then
                local guide = addon.GetSpecialGuide(key)
                if guide then list[#list + 1] = BuildGuideItem(key, guide, record, guide.current) end
            elseif area and record.root then
                local cacheKey = area == "quest" and ("quest:" .. record.root) or area
                local cached = routes[cacheKey]
                if not cached then
                    local dungeon = areas[area]
                    local route = area == "onyxia" and addon.GetRaidAttunement()
                        or area == "quest" and addon.GetLinearQuestRoute(record.root)
                        or dungeon and addon.GetDungeonRoute(dungeon)
                    local groups
                    if route then
                        local _, _, value = addon.GetDungeonChainSteps(route)
                        groups = value
                    end
                    cached = {route = route, groups = groups}
                    routes[cacheKey] = cached
                end
                local group = addon.FindDungeonQuestChainEntry(cached.groups, record.root, record.root)
                if group and group.id == record.root then
                    list[#list + 1] = BuildChainItem(key, cached.route, group, record)
                else
                    list[#list + 1] = {
                        key = key, area = area, root = record.root, saved = record,
                        label = record.label or ("Quest #" .. tostring(record.root)), status = "Quest data unavailable",
                    }
                end
            end
        end
    end
    return SortChains(list)
end

function addon.GetCurrentChains()
    local list = {}
    if not addon.IsQuestieReady() then return list end
    local logIDs = addon.GetJournalQuestLogIDs()
    if next(logIDs) == nil then return list end
    local added, guideQuests, groupsByRoute = {}, {}, {}
    for _, definition in ipairs(addon.SpecialQuestGuides) do
        local guide = addon.GetSpecialGuide(definition.key)
        if guide and not guide.finished then
            local current
            for _, step in ipairs(guide.steps) do
                if step.id and logIDs[step.id] then
                    guideQuests[step.id] = true
                    if not current or current.optional then current = step end
                end
            end
            if current then
                list[#list + 1] = BuildGuideItem(guide.key, guide, nil, current)
            end
        end
    end
    local function Add(route, id)
        if not route then return end
        local groups = groupsByRoute[route]
        if groups == nil then
            local _, _, value = addon.GetDungeonChainSteps(route)
            groups = value or false
            groupsByRoute[route] = groups
        end
        local matched
        for _, group in ipairs(groups and groups.quests or {}) do
            if group.expandable and group.stepNumbers[id] ~= nil then
                local key = route.area .. ":" .. group.id
                if not added[key] then
                    list[#list + 1] = BuildChainItem(key, route, group, nil, logIDs)
                    added[key] = true
                end
                matched = true
            end
        end
        return matched
    end
    local onyxia = addon.GetRaidAttunement()
    for id in pairs(logIDs) do
        if not guideQuests[id] and not Add(addon.GetDungeonChain(id, onyxia), id) then
            Add(addon.GetLinearQuestRoute(id), id)
        end
    end
    return SortChains(list)
end

local tracker = CreateFrame("Frame", nil, UIParent)
tracker:SetWidth(280)
tracker:SetClampedToScreen(true)
tracker:Hide()
local heading = tracker:CreateFontString(nil, "OVERLAY", "GameFontNormal")
heading:SetPoint("TOPLEFT")
heading:SetText("Tracked chains")
heading:SetTextColor(unpack(colors.heading))
local rows = {}

function addon.AnchorChainTracker()
    if not tracker:IsShown() then return end
    local questie = Questie_BaseFrame
    if questie and not questie:IsShown() then questie = nil end
    local run, runBelowQuestie
    if addon.GetVisibleDungeonRunTracker then run, runBelowQuestie = addon.GetVisibleDungeonRunTracker() end
    local scope = addon.GetDungeonScopeAnchor and addon.GetDungeonScopeAnchor()
    local anchor = run or scope or questie
    tracker:ClearAllPoints()
    if anchor then
        local scale = anchor:GetEffectiveScale() / tracker:GetEffectiveScale()
        if (anchor:GetBottom() or 0) * scale > tracker:GetHeight() + 20 then
            tracker:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -8)
        else
            local side = (runBelowQuestie or (not run and scope)) and questie or anchor
            tracker:SetPoint("TOPRIGHT", side, "TOPLEFT", -12, 0)
        end
    else
        tracker:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -36, -260)
    end
end

local function AddTrackerStep(lines, chain, step)
    local number = chain.group.stepNumbers[step.id]
    local prefix = number and (number .. ". ") or "Optional · "
    local current = step == chain.current
    local color = (step.state == "locked" and colorCodes.muted) or colorCodes[step.state]
        or (current and colorCodes.heading or "|cffffffff")
    local status = current and step.state ~= "ready" and "  ·  " .. step.status or ""
    lines[#lines + 1] = "   " .. addon.QuestStatusIconMarkup(step.state) .. " " .. color .. prefix .. step.name .. status .. "|r"
    if current and step.state == "active" then
        local objectives = addon.GetChainTrackerObjectives(step.id)
        if objectives then lines[#lines + 1] = "      " .. objectives:gsub("\n", "\n      ") end
    end
end

local function AddGuideTrackerStep(lines, step)
    if not step then return end
    local prefix = step.number and step.number .. ". " or ""
    local color = colorCodes[step.state] or colorCodes.secondary
    local status = step.state ~= "ready" and " · " .. step.status or ""
    lines[#lines + 1] = addon.QuestStatusIconMarkup(step.state) .. " " .. color .. prefix .. step.name .. status .. "|r"
end

function addon.RefreshChainTracker()
    if addon.IsQuestieReady() then
        local records = SavedChains()
        for key, record in pairs(records) do
            if type(record) == "table" and IsFinished(record) then records[key] = nil end
        end
    end
    local chains = addon.GetTrackedChains(false)
    if #chains == 0 then tracker:Hide() return end
    local y = 22
    for index, chain in ipairs(chains) do
        local row = rows[index]
        if not row then
            row = tracker:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row:SetWidth(tracker:GetWidth())
            row:SetJustifyH("LEFT")
            row:SetSpacing(2)
            rows[index] = row
        end
        local label = chain.label
        if chain.progress then label = label .. "  ·  " .. chain.progress end
        local lines = {colorCodes.heading .. label .. "|r"}
        local step = chain.current
        if chain.guide then
            if chain.saved.collapsed then
                AddGuideTrackerStep(lines, step)
            else
                for _, guideStep in ipairs(chain.guide.steps) do
                    AddGuideTrackerStep(lines, guideStep)
                    if guideStep == step then lines[#lines + 1] = "   " .. guideStep.objective end
                end
            end
        elseif chain.group and not chain.saved.collapsed then
            for _, prerequisite in ipairs(chain.group.prerequisites) do
                AddTrackerStep(lines, chain, prerequisite)
            end
            AddTrackerStep(lines, chain, chain.group)
        elseif step then
            local color = step.state == "locked" and colorCodes.muted or colorCodes[step.state] or colorCodes.heading
            local status = step.state ~= "ready" and "  ·  " .. step.status or ""
            lines[#lines + 1] = addon.QuestStatusIconMarkup(step.state) .. " " .. color .. step.name
                .. status .. "|r"
        end
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetText(table.concat(lines, "\n"))
        row:Show()
        y = y + math.ceil(row:GetStringHeight()) + 6
    end
    for index = #chains + 1, #rows do rows[index]:Hide() end
    tracker:SetHeight(y)
    tracker:Show()
    addon.AnchorChainTracker()
end

local queued
function addon.QueueChainTrackerRefresh()
    if queued or not addon.IsQuestieReady() or next(SavedChains()) == nil then return end
    queued = true
    C_Timer.After(0, function()
        queued = false
        addon.RefreshChainTracker()
    end)
end

tracker:RegisterEvent("PLAYER_ENTERING_WORLD")
tracker:RegisterEvent("QUEST_LOG_UPDATE")
tracker:RegisterEvent("QUEST_TURNED_IN")
tracker:RegisterEvent("PLAYER_LEVEL_UP")
tracker:SetScript("OnEvent", addon.QueueChainTrackerRefresh)

if questieAPI and questieAPI.RegisterOnReady then
    questieAPI.RegisterOnReady(addon.QueueChainTrackerRefresh)
end
