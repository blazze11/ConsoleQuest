local _, addon = ...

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
        label = route.area == "onyxia" and route.name or entry.name,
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
    elseif change == "untrack" then
        records[target.key] = nil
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

function addon.GetTrackedChainCount()
    if not addon.IsQuestieReady() then return end
    local count = 0
    for _, record in pairs(SavedChains()) do
        if IsTrackedChain(record, false) then count = count + 1 end
    end
    return count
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
            local cached = routes[area]
            if not cached and area ~= nil then
                local dungeon = areas[area]
                local route = area == "onyxia" and addon.GetRaidAttunement()
                    or dungeon and addon.GetDungeonRoute(dungeon)
                local groups
                if route then
                    local _, _, value = addon.GetDungeonChainSteps(route)
                    groups = value
                end
                cached = {route = route, groups = groups}
                routes[area] = cached
            end
            local group = cached and addon.FindDungeonQuestChainEntry(cached.groups, record.root, record.root)
            if group and group.id ~= record.root then group = nil end
            local item = {
                key = key, label = record.label or ("Quest #" .. tostring(record.root)), root = record.root,
                route = cached and cached.route, group = group, saved = record,
            }
            if group then
                item.current = group
                local completed = 0
                for _, step in ipairs(group.prerequisites) do
                    if step.id == group.currentStepId then item.current = step end
                    if not step.optional and step.state == "completed" then completed = completed + 1 end
                end
                item.progress = ("%d/%d done"):format(completed, group.stepCount)
                item.status = item.current.status
                if group.stepPosition then
                    item.status = group.stepPosition .. " · " .. item.status
                end
            else
                item.status = "Quest data unavailable"
            end
            list[#list + 1] = item
        end
    end
    table.sort(list, function(a, b)
        if a.label == b.label then return a.key < b.key end
        return a.label < b.label
    end)
    return list
end

local tracker = CreateFrame("Frame", nil, UIParent)
tracker:SetWidth(280)
tracker:SetClampedToScreen(true)
tracker:Hide()
local heading = tracker:CreateFontString(nil, "OVERLAY", "GameFontNormal")
heading:SetPoint("TOPLEFT")
heading:SetText("Tracked chains")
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

local stepColors = {
    completed = "|cff78e296",
    ready = "|cffffdc80",
    active = "|cff8adfff",
    locked = "|cffb2aaa0",
}

local function AddTrackerStep(lines, chain, step)
    local number = chain.group.stepNumbers[step.id]
    local prefix = number and (number .. ". ") or "Optional · "
    local current = step == chain.current
    local color = stepColors[step.state] or (current and "|cffffdc80" or "|cffffffff")
    local status = (step.state == "ready" or current) and "  ·  " .. step.status or ""
    lines[#lines + 1] = "   " .. addon.QuestStatusIconMarkup(step.state) .. " " .. color .. prefix .. step.name .. status .. "|r"
    if current and step.state == "active" then
        local objectives = addon.GetChainTrackerObjectives(step.id)
        if objectives then lines[#lines + 1] = "      " .. objectives:gsub("\n", "\n      ") end
    end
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
        local lines = {"|cffffdc80" .. label .. "|r"}
        local step = chain.current
        if chain.group and not chain.saved.collapsed then
            for _, prerequisite in ipairs(chain.group.prerequisites) do
                AddTrackerStep(lines, chain, prerequisite)
            end
            AddTrackerStep(lines, chain, chain.group)
        elseif step then
            lines[#lines + 1] = addon.QuestStatusIconMarkup(step.state) .. " " .. step.name .. "  ·  " .. step.status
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
