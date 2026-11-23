local _, addon = ...

local tracker = QuestieLoader:ImportModule("QuestieTracker")
local data = QuestieLoader:ImportModule("TrackerData")
local utils = QuestieLoader:ImportModule("TrackerUtils")
local log = C_QuestLog
local session
local confirmedWing
local queued
local loggingOut
local scopeNotice

function addon.GetDungeonTrackerSettings()
    if type(QuestieControllerDetailsDungeonTracker) ~= "table" then
        QuestieControllerDetailsDungeonTracker = {}
    end
    return QuestieControllerDetailsDungeonTracker
end

local function TrackerEnabled()
    local profile, char = Questie.db.profile, Questie.db.char
    local flags = char[profile.autoTrackQuests and "AutoUntrackedQuests" or "TrackedQuests"]
    return profile.trackerEnabled and tracker.started and not tracker.disableHooks and flags and char.collapsedZones
end

local function GetLogIDs()
    local ids, index = {}, 1
    while true do
        local info = log.GetInfo(index)
        if not info then return ids end
        if not info.isHeader and info.questID and info.questID > 0 then ids[info.questID] = true end
        index = index + 1
    end
end

function addon.GetDungeonTrackingInfo(dungeon)
    if not (dungeon and Questie.IsForever and log and log.GetInfo and addon.IsQuestieReady()) then return end
    local active = session and (session.area == dungeon.id or (dungeon.parent and session.area == dungeon.parent.id))
    local eligible, tracked, quests = 0, 0, {}
    local ids = GetLogIDs()
    for id in pairs(addon.GetDungeonObjectiveIDs(dungeon)) do
        if ids[id] then
            eligible = eligible + 1
            if active and tracker.IsTrackedByQuestie(id) then
                tracked = tracked + 1
                quests[id] = true
            end
        end
    end
    active = active and (eligible > 0 or session.area == dungeon.id)
    local action
    if active then
        action = "Restore quest tracker"
    elseif eligible > 0 and TrackerEnabled() then
        action = "Track dungeon quests"
    end
    local hidden = Questie_BaseFrame and not Questie_BaseFrame:IsShown()
    return {active = active, eligible = eligible, tracked = tracked, quests = quests, action = action, hidden = hidden}
end

function addon.GetDungeonTrackingScope()
    return session and session.name
end

function addon.GetDungeonScopeAnchor()
    if scopeNotice and scopeNotice:IsVisible() then return scopeNotice end
end

local function AnchorTrackerExtras()
    if addon.AnchorDungeonRun then addon.AnchorDungeonRun() end
    addon.AnchorChainTracker()
end

local function UpdateScopeNotice()
    if not (session and Questie_BaseFrame) then
        if scopeNotice then scopeNotice:Hide() end
        return
    end
    if not scopeNotice then
        scopeNotice = CreateFrame("Frame", nil, Questie_BaseFrame)
        scopeNotice:Hide()
        scopeNotice:SetPoint("TOPLEFT", Questie_BaseFrame, "BOTTOMLEFT", 0, -6)
        scopeNotice:SetSize(300, 16)
        scopeNotice.label = scopeNotice:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        scopeNotice.label:SetAllPoints()
        scopeNotice.label:SetJustifyH("LEFT")
        scopeNotice.label:SetMaxLines(1)
        scopeNotice.label:SetTextColor(0.54, 0.87, 1)
        scopeNotice:SetScript("OnShow", AnchorTrackerExtras)
        scopeNotice:SetScript("OnHide", AnchorTrackerExtras)
    end
    scopeNotice.label:SetText("Dungeon filter  ·  " .. session.name)
    scopeNotice:Show()
end

local function ApplyOverrides(flags, changes, targets)
    local changed
    for key, record in pairs(changes) do
        if targets[key] == nil then
            if not record.manual and flags[key] == record.applied and flags[key] ~= record.original then
                flags[key] = record.original
                changed = true
            end
            changes[key] = nil
        elseif flags[key] ~= record.applied then
            record.manual = true
        end
    end
    for key, desired in pairs(targets) do
        if not changes[key] then
            local applied = desired and true or nil
            changes[key] = {original = flags[key], applied = applied}
            if flags[key] ~= applied then
                flags[key] = applied
                changed = true
            end
        end
    end
    return changed
end

local function Restore(accepted)
    if not session then return end
    if accepted then
        for id in pairs(session.quests) do
            if accepted[id] == nil then session.quests[id] = nil end
        end
    end
    local changed = ApplyOverrides(session.flags, session.quests, {})
    local zonesChanged = ApplyOverrides(session.zones, session.groups, {})
    session = nil
    return changed or zonesChanged
end

local function CurrentObjectives(dungeon, exact)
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

local function Update()
    if InCombatLockdown() or not addon.IsQuestieReady() then return end
    local settings = QuestieControllerDetailsSettings
    local profile, char = Questie.db.profile, Questie.db.char
    local autoTrack = type(settings) ~= "table" or settings.trackCurrentDungeonQuests ~= false
    local saved = addon.GetDungeonTrackerSettings()
    if not (autoTrack or saved.dungeon or saved.pausedInstance or session) then return end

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
    if TrackerEnabled() then
        if manual then
            scope, objectives = manual, addon.GetDungeonObjectiveIDs(manual)
        elseif autoTrack and not saved.pausedInstance then
            scope, objectives = CurrentObjectives(dungeon, exact)
        end
    end
    if not dungeon or (confirmedWing and confirmedWing.parent.id ~= instance) then confirmedWing = nil end
    if not (scope or session) then return end
    local previousSession = session
    local accepted, groups, found = {}, {}, false
    local auto = not not profile.autoTrackQuests
    local flags = char[auto and "AutoUntrackedQuests" or "TrackedQuests"]
    local zones = char.collapsedZones
    for id in pairs(GetLogIDs()) do
        local matches = objectives and objectives[id] == true or false
        accepted[id] = matches ~= auto
        if matches then
            found = true
            local quest = data.GetQuest(id)
            local group = quest and utils.GetQuestGroupName and utils.GetQuestGroupName(quest)
            if group then groups[group] = false end
        end
    end

    local changed
    if session and (not found or session.area ~= scope.id or session.flags ~= flags or session.zones ~= zones) then
        changed = Restore(accepted)
    end
    if manual and scope and not found then saved.dungeon, saved.instance = nil, nil end
    if found and flags and zones then
        session = session or {area = scope.id, name = scope.name, flags = flags, zones = zones, quests = {}, groups = {}}
        -- Questie clears its own tracking entries on turn-in and abandonment.
        for id in pairs(session.quests) do
            if accepted[id] == nil then session.quests[id] = nil end
        end
        local questsChanged = ApplyOverrides(flags, session.quests, accepted)
        local groupsChanged = ApplyOverrides(zones, session.groups, groups)
        changed = changed or questsChanged or groupsChanged
    end
    if changed then tracker:Update() end
    UpdateScopeNotice()
    if previousSession ~= session and addon.RefreshDungeonTrackerMenu then addon.RefreshDungeonTrackerMenu() end
    local details = addon.QuestDetails
    if (changed or previousSession ~= session) and details and details.dungeon and details:IsShown() then details:Refresh() end
end

function addon.RestoreDungeonTracking()
    if InCombatLockdown() then return false, "Restore the tracker after combat." end
    local saved = addon.GetDungeonTrackerSettings()
    if not (Questie.IsForever and (session or saved.dungeon)) then
        return false, "No dungeon filter is active."
    end
    if not addon.IsQuestieReady() then return false, "Questie is still loading." end
    local current = addon.GetCurrentDungeon()
    saved.dungeon, saved.instance = nil, nil
    saved.pausedInstance = current and (current.parent or current).id
    Update()
    return true, "Questie tracker restored."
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
    Update()
    if session then
        if status.hidden and tracker.Show then tracker:Show() end
        if tracker.Expand then tracker:Expand() end
    end
end

function addon.QueueDungeonTracking()
    if queued or loggingOut or not Questie.IsForever or not (log and log.GetInfo) then return end
    queued = true
    C_Timer.After(0, function()
        queued = nil
        if not loggingOut then Update() end
    end)
end

-- Keep Questie's normal layout and controls. Only override its tracker flags,
-- independent of the Blizzard quest watches.
local events = CreateFrame("Frame")
for _, event in ipairs({"PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS",
    "QUEST_LOG_UPDATE", "QUEST_REMOVED", "PLAYER_REGEN_ENABLED", "PLAYER_LOGOUT"}) do
    events:RegisterEvent(event)
end
pcall(events.RegisterEvent, events, "QUEST_WATCH_LIST_CHANGED")
events:SetScript("OnEvent", function(_, event, id)
    if event == "PLAYER_LOGOUT" then
        loggingOut = true
        -- Restore the temporary Questie flags before SavedVariables are written.
        -- No quest-watch APIs or tracker updates run during logout.
        Restore()
    else
        if event == "QUEST_REMOVED" and session and id then session.quests[id] = nil end
        addon.QueueDungeonTracking()
    end
end)

hooksecurefunc(tracker, "Update", function()
    if session then addon.QueueDungeonTracking() end
end)
if Questie.API and Questie.API.RegisterOnReady then Questie.API.RegisterOnReady(addon.QueueDungeonTracking) end
