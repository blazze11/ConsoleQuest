local _, addon = ...

local field = addon.FieldTracker
local questLog = C_QuestLog
local trackingSession
local confirmedWing
local refreshQueued
local loggingOut

function addon.GetDungeonTrackerSettings()
    if type(QuestieControllerDetailsDungeonTracker) ~= "table" then
        QuestieControllerDetailsDungeonTracker = {}
    end
    return QuestieControllerDetailsDungeonTracker
end

-- An incomplete objective list (missing DB or character data) must never be
-- treated as an empty dungeon and clear a saved filter.
local function DungeonDataReady()
    local data = addon.QuestData
    return data.IsReady() and (not data.IsZoneDataReady or data.IsZoneDataReady())
        and addon.IsDungeonCharacterReady()
end

local function CanTrackDungeonQuests()
    return field:IsAvailable() and questLog.GetInfo and addon.IsQuestieReady() and DungeonDataReady()
end

function addon.GetDungeonTrackingInfo(dungeon)
    if not dungeon or not CanTrackDungeonQuests() then return end
    local active = trackingSession and (trackingSession.area == dungeon.id
        or (dungeon.parent and trackingSession.area == dungeon.parent.id))
    local eligible, tracked, quests = 0, 0, {}
    local ids = addon.GetJournalQuestLogIDs(true)
    if not ids then return end
    for id in pairs(addon.GetDungeonObjectiveIDs(dungeon)) do
        if ids[id] then
            eligible = eligible + 1
            if active and field:IsWatched(id) then
                tracked = tracked + 1
                quests[id] = true
            end
        end
    end
    active = active and (eligible > 0 or trackingSession.area == dungeon.id)
    local action
    if active then
        action = "Restore tracker"
    elseif eligible > 0 then
        action = "Track quests"
    end
    return {active = active, eligible = eligible, tracked = tracked, quests = quests, action = action}
end

function addon.GetDungeonTrackingScope()
    return trackingSession and trackingSession.name
end

function addon.GetFieldDungeonQuestVisibility(id)
    if not trackingSession then return end
    local manual = trackingSession.quests[id]
    if manual ~= nil then return manual end
    return trackingSession.objectives[id] == true
end

function addon.SetFieldDungeonQuestVisibility(id, visible)
    if not trackingSession or InCombatLockdown() then return end
    trackingSession.quests[id] = visible
    return true
end

local function GetCurrentDungeonObjectives(dungeon, exact)
    if not dungeon then
        confirmedWing = nil
        return
    end
    if exact then
        confirmedWing = dungeon.parent and dungeon or nil
        return dungeon, addon.GetDungeonObjectiveIDs(dungeon)
    end
    local family = dungeon.parent
    if not family then return end
    if confirmedWing and confirmedWing.parent.id == family.id then
        return confirmedWing, addon.GetDungeonObjectiveIDs(confirmedWing)
    end
    confirmedWing = nil
    local ids = {}
    for _, wing in ipairs(addon.GetDungeonCatalogue()) do
        if wing.parent and wing.parent.id == family.id then
            for id in pairs(addon.GetDungeonObjectiveIDs(wing)) do ids[id] = true end
        end
    end
    return family, ids
end

-- A rebuilding log can lose rows and lower both counts together. Check only
-- before discarding a filter or a manual choice, never during normal display.
local function MayStillBeActive(id)
    if questLog.IsOnQuest or questLog.GetLogIndexForQuestID then
        return addon.IsQuestInLog(id, true) ~= false
    end
end

local function UpdateDungeonTracking()
    if not CanTrackDungeonQuests() then return end
    local settings = QuestieControllerDetailsSettings
    local autoTrack = type(settings) ~= "table" or settings.trackCurrentDungeonQuests ~= false
    local saved = addon.GetDungeonTrackerSettings()
    if not (autoTrack or saved.dungeon or saved.pausedInstance or trackingSession) then return end

    local dungeon, exact = addon.GetCurrentDungeon()
    local instance = dungeon and (dungeon.parent or dungeon).id
    if saved.pausedInstance ~= instance then saved.pausedInstance = nil end
    local manual
    if saved.dungeon then
        local _, dungeons = addon.GetDungeonCatalogue()
        manual = dungeons[saved.dungeon]
        if not manual or (saved.instance and saved.instance ~= instance)
            or (not saved.instance and instance and (manual.parent or manual).id ~= instance) then
            saved.dungeon, saved.instance, manual = nil, nil, nil
        else
            saved.instance = instance
        end
    end

    local scope, objectives
    if manual then
        scope, objectives = manual, addon.GetDungeonObjectiveIDs(manual)
    elseif autoTrack and not saved.pausedInstance then
        scope, objectives = GetCurrentDungeonObjectives(dungeon, exact)
    end
    if not dungeon or (confirmedWing and confirmedWing.parent.id ~= instance) then confirmedWing = nil end
    if not (scope or trackingSession) then return end

    local previousSession = trackingSession
    local accepted = addon.GetJournalQuestLogIDs(true)
    if scope and not accepted then return end
    local found = false
    for id in pairs(objectives or {}) do
        if accepted[id] then found = true break end
    end
    if found then
        if not trackingSession or trackingSession.area ~= scope.id then
            trackingSession = {area = scope.id, name = scope.name, quests = {}}
        end
        trackingSession.objectives = objectives
        for id in pairs(trackingSession.quests) do
            if not accepted[id] and not MayStillBeActive(id) then trackingSession.quests[id] = nil end
        end
    else
        if manual or (scope and trackingSession and trackingSession.area == scope.id) then
            for id in pairs(objectives) do
                if MayStillBeActive(id) then return end
            end
        end
        trackingSession = nil
        if manual then saved.dungeon, saved.instance = nil, nil end
    end
    field:QueueRefresh()
    if previousSession ~= trackingSession then
        if addon.RefreshDungeonTrackerMenu then addon.RefreshDungeonTrackerMenu() end
        local details = addon.QuestDetails
        if details and details:IsShown() and details:GetSummaryDungeon() then details:Refresh() end
    end
end

function addon.RestoreDungeonTracking()
    if InCombatLockdown() then return false, "Restore the tracker after combat." end
    local saved = addon.GetDungeonTrackerSettings()
    if not (field:IsAvailable() and (trackingSession or saved.dungeon)) then
        return false, "No dungeon filter is active."
    end
    if not addon.IsQuestieReady() then return false, "Questie is still loading." end
    if not DungeonDataReady() then
        return false, "Dungeon quest data is unavailable."
    end
    local current = addon.GetCurrentDungeon()
    saved.dungeon, saved.instance = nil, nil
    saved.pausedInstance = current and (current.parent or current).id
    UpdateDungeonTracking()
    return true, "Quest tracker restored."
end

function addon.ToggleDungeonTracking(dungeon)
    if InCombatLockdown() then return end
    local status = addon.GetDungeonTrackingInfo(dungeon)
    if not (status and status.action) then return end
    if status.active then
        addon.RestoreDungeonTracking()
        return
    end
    local saved = addon.GetDungeonTrackerSettings()
    local current = addon.GetCurrentDungeon()
    local instance = current and (current.parent or current).id
    saved.dungeon, saved.instance, saved.pausedInstance = dungeon.id, instance, nil
    UpdateDungeonTracking()
end

function addon.QueueDungeonTracking()
    if refreshQueued or loggingOut or not field:IsAvailable() or not questLog.GetInfo then return end
    refreshQueued = true
    C_Timer.After(0, function()
        refreshQueued = nil
        if not loggingOut then UpdateDungeonTracking() end
    end)
end

local events = addon.CreateFrame("Frame", "DungeonTrackingEvents")
for _, event in ipairs({"PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS",
    "QUEST_ACCEPTED", "QUEST_LOG_UPDATE", "QUEST_REMOVED", "QUEST_TURNED_IN", "PLAYER_REGEN_ENABLED", "PLAYER_LOGOUT"}) do
    events:RegisterEvent(event)
end
pcall(events.RegisterEvent, events, "QUEST_WATCH_LIST_CHANGED")
events:SetScript("OnEvent", function(_, event, id)
    if event == "PLAYER_LOGOUT" then
        loggingOut = true
    else
        if (event == "QUEST_REMOVED" or event == "QUEST_TURNED_IN") and trackingSession
            and type(id) == "number" and not (issecretvalue and issecretvalue(id)) then
            trackingSession.quests[id] = nil
        end
        addon.QueueDungeonTracking()
    end
end)

local api = Questie.API
if api and api.RegisterOnReady then api.RegisterOnReady(addon.QueueDungeonTracking) end
local questUpdates = api and api.Enums and api.Enums.QuestUpdateTriggerReason
if api and api.RegisterForQuestUpdates and questUpdates then
    api.RegisterForQuestUpdates(function(_, _, reason)
        if reason and (reason == questUpdates.QUEST_ACCEPTED or reason == questUpdates.QUEST_TURNED_IN) then
            addon.QueueDungeonTracking()
        end
    end)
end
