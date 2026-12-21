local _, addon = ...

local refreshQueued

function addon.IsQuestieReady()
    local api = Questie.API
    if type(api) == "table" then
        local ready = api.isReady
        if ready ~= nil or api.RegisterOnReady ~= nil then return ready == true end
    end
    -- Only older builds without either public readiness field need this fallback.
    return Questie.started == true
end

local cleanedRecords, migratedRecords
local function GetSavedChains()
    if type(QuestieControllerDetailsTrackedChains) ~= "table" then
        QuestieControllerDetailsTrackedChains = {}
    end
    local records = QuestieControllerDetailsTrackedChains
    if cleanedRecords ~= records then
        -- Previously hidden chains stay off the tracker when the Hidden view is removed.
        for key, record in pairs(records) do
            if type(record) == "table" and record.hidden == true then records[key] = nil end
        end
        cleanedRecords = records
    end
    if migratedRecords ~= records and addon.QuestData and addon.QuestData.IsReady()
        and addon.IsDungeonCharacterReady() then
        -- Old saves used the repeat offer as the final step. Preserve the
        -- tracked label and expansion state under the one-time quest's ID.
        local moved = {}
        for key, record in pairs(records) do
            if type(record) == "table" and record.area == "quest" and type(record.root) == "number"
                and key == "quest:" .. record.root then
                local previous = addon.GetRepeatablePredecessor(record.root)
                if previous and not addon.GetAccessQuestRoute(record.root) then
                    records[key] = nil
                    -- A single quest followed only by its repeat has no chain left to track.
                    if addon.GetLinearQuestRoute(previous) then
                        record.root = previous
                        moved["quest:" .. previous] = record
                    end
                end
            end
        end
        for key, record in pairs(moved) do records[key] = records[key] or record end
        migratedRecords = records
    end
    return records
end

local function IsChainFinished(record)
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
    return GetSavedChains()[key]
end

function addon.UpdateChainTracking(target, change)
    if InCombatLockdown() then return end
    local records = GetSavedChains()
    local record = records[target.key]
    if change == "track" then
        if record or IsChainFinished(target) then return end
        records[target.key] = {area = target.area, root = target.root, label = target.label}
    elseif change == "untrack" then
        records[target.key] = nil
    elseif record and change == "expansion" then
        record.collapsed = not record.collapsed or nil
    end
    addon.RefreshChainTracker(true, change == "track" and target or nil)
end

local function SortChains(list)
    table.sort(list, function(firstChain, secondChain)
        if firstChain.label == secondChain.label then return firstChain.key < secondChain.key end
        return firstChain.label < secondChain.label
    end)
    return list
end

local function BuildChainItem(key, route, group, record, logIDs)
    local completed = 0
    local current = not logIDs and group.currentStepId == group.id and group
        or logIDs and logIDs[group.id] and group
    for _, step in ipairs(group.prerequisites) do
        if not step.optional then
            if step.state == "completed" then completed = completed + 1 end
            if not current and (logIDs and logIDs[step.id] or not logIDs and step.id == group.currentStepId) then
                current = step
            end
        end
    end
    if group.state == "completed" then completed = completed + 1 end
    current = current or group
    local label = record and record.label or (route.area == "onyxia" or route.area == "quest") and route.name or group.name
    local stepPosition = ("%d/%d"):format(group.stepNumbers[current.id], group.stepCount)
    return {
        key = key, area = route.area, root = group.id, route = route, group = group, current = current, saved = record,
        label = label, status = addon.GetJournalStepAction(label, current),
        completed = completed, stepPosition = stepPosition,
    }
end

local function GetTrackedRoute(record, areas, routeCache)
    -- Dungeon chains share a route. Each ordinary quest chain has its own root.
    local area = record.area
    local cacheKey = area == "quest" and ("quest:" .. record.root) or area
    if routeCache[cacheKey] then return routeCache[cacheKey] end

    local dungeon = areas[area]
    local route = area == "onyxia" and addon.GetRaidAttunement()
        or area == "quest" and (addon.GetAccessQuestRoute(record.root) or addon.GetLinearQuestRoute(record.root))
        or dungeon and addon.GetDungeonRoute(dungeon)
    local groups
    if route then
        local _, _, chainGroups = addon.GetDungeonChainSteps(route)
        groups = chainGroups
    end
    local result = {route = route, groups = groups}
    routeCache[cacheKey] = result
    return result
end

function addon.GetTrackedChains()
    local chains = {}
    if not addon.IsQuestieReady() then return chains end
    local records = GetSavedChains()
    if next(records) == nil then return chains end

    local _, areas = addon.GetDungeonCatalogue()
    local routeCache = {}
    for key, record in pairs(records) do
        if type(record) == "table" and record.area and record.root and record.area ~= "special" and not IsChainFinished(record) then
            local cached = GetTrackedRoute(record, areas, routeCache)
            local group = addon.FindDungeonQuestChainEntry(cached.groups, record.root, record.root)
            if group and group.id == record.root then
                chains[#chains + 1] = BuildChainItem(key, cached.route, group, record)
            else
                chains[#chains + 1] = {
                    key = key, area = record.area, root = record.root, saved = record,
                    label = record.label or ("Quest #" .. tostring(record.root)), status = "Quest data unavailable",
                }
            end
        end
    end
    return SortChains(chains)
end

function addon.GetCurrentChains()
    local list = {}
    if not addon.IsQuestieReady() then return list end
    local logIDs = addon.GetJournalQuestLogIDs()
    if not logIDs or next(logIDs) == nil then return list end
    local added, groupsByRoute = {}, {}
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
            if group.expandable and group.stepNumbers[id] then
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
        if not Add(addon.GetDungeonChain(id, onyxia), id) then
            Add(addon.GetLinearQuestRoute(id), id)
        end
    end
    return SortChains(list)
end

function addon.RefreshChainTracker(changed, newChain)
    if addon.IsQuestieReady() then
        local records = GetSavedChains()
        for key, record in pairs(records) do
            if type(record) == "table" and (record.area == "special" or IsChainFinished(record)) then
                records[key] = nil
                changed = true
            end
        end
    end
    local field = addon.FieldTracker
    if changed and field and field:IsAvailable() then
        field:InvalidateChains()
        if newChain then field:RevealChain(newChain) end
        field:QueueRefresh()
    end
end

function addon.QueueChainTrackerRefresh()
    if refreshQueued or not addon.IsQuestieReady() or next(GetSavedChains()) == nil then return end
    refreshQueued = true
    C_Timer.After(0, function()
        refreshQueued = false
        addon.RefreshChainTracker()
    end)
end

local events = addon.CreateFrame("Frame", "ChainTrackingEvents")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("QUEST_LOG_UPDATE")
events:RegisterEvent("QUEST_TURNED_IN")
events:RegisterEvent("PLAYER_LEVEL_UP")
events:SetScript("OnEvent", addon.QueueChainTrackerRefresh)

local api = Questie.API
if type(api) == "table" and type(api.RegisterOnReady) == "function" then
    api.RegisterOnReady(addon.QueueChainTrackerRefresh)
end
