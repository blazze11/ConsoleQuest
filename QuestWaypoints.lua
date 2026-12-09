local addonName, addon = ...

local providers = {"Both", "Blizzard", "TomTom"}
local waypoint, updatingWaypoint
local hookedTomTom = setmetatable({}, {__mode = "k"})

local function IsPublicValue(value, expectedType)
    return not (issecretvalue and issecretvalue(value)) and type(value) == expectedType
end

local function IsValidMapPoint(mapID, mapX, mapY)
    return IsPublicValue(mapID, "number") and mapID > 0
        and IsPublicValue(mapX, "number") and IsPublicValue(mapY, "number") and mapX >= 0 and mapX <= 1 and mapY >= 0 and mapY <= 1
end

local function GetMapCoordinates(point)
    if IsPublicValue(point, "table") then
        local mapID, mapX, mapY = point.mapID or point.map, point.x, point.y
        if IsValidMapPoint(mapID, mapX, mapY) then return mapID, mapX, mapY end
    end
end

local function GetProviderIndex()
    local settings = QuestieControllerDetailsSettings
    local saved = type(settings) == "table" and settings.waypointProvider
    for index, provider in ipairs(providers) do
        if saved == provider then return index end
    end
    return 1
end

local function CanUseNative(mapID)
    return C_Map and C_Map.GetUserWaypoint and C_Map.SetUserWaypoint and C_Map.ClearUserWaypoint
        and UiMapPoint and UiMapPoint.CreateFromCoordinates
        and (not C_Map.CanSetUserWaypointOnMap or C_Map.CanSetUserWaypointOnMap(mapID))
end

local function GetAvailableProviders(mapID)
    local rule = Enum and Enum.GameRule and Enum.GameRule.WorldMapTrackingPinDisabled
    if InCombatLockdown() or (rule and C_GameRules and C_GameRules.IsGameRuleActive
        and C_GameRules.IsGameRuleActive(rule)) then return end
    local provider = providers[GetProviderIndex()]
    local native = provider ~= "TomTom" and CanUseNative(mapID)
    local tomTom = provider ~= "Blizzard" and TomTom and TomTom.AddWaypoint and TomTom.RemoveWaypoint and TomTom
    return native, tomTom
end

function addon.CanSetQuestWaypoint(point)
    local mapID = GetMapCoordinates(point)
    if not mapID then return false end
    local native, tomTom = GetAvailableProviders(mapID)
    return not not (native or tomTom)
end

local function IsNativeWaypoint(point)
    if not (C_Map and C_Map.GetUserWaypoint) then return false end
    local pin = C_Map.GetUserWaypoint()
    local position = IsPublicValue(pin, "table") and pin.position
    if not IsPublicValue(position, "table") then return false end
    local mapID, mapX, mapY = pin.uiMapID, position.x, position.y
    return IsValidMapPoint(mapID, mapX, mapY) and mapID == point.mapID
        and math.abs(mapX - point.x) < 0.00001 and math.abs(mapY - point.y) < 0.00001
end

local function RemoveTomTomMarker(tomTom, uid)
    if not tomTom.IsValidWaypoint or tomTom:IsValidWaypoint(uid) then
        pcall(tomTom.RemoveWaypoint, tomTom, uid)
    end
end

local function RemoveMarkers(previous, replacement)
    if not previous then return end
    if previous.native and not (replacement and replacement.native)
        and C_Map and C_Map.ClearUserWaypoint and IsNativeWaypoint(previous) then
        pcall(C_Map.ClearUserWaypoint)
    end
    local tomTom, uid = previous.tomTom, previous.uid
    if uid and not previous.removed and not (replacement and replacement.tomTom == tomTom and replacement.uid == uid) then
        RemoveTomTomMarker(tomTom, uid)
    end
end

function addon.ClearQuestWaypoint()
    if InCombatLockdown() or not waypoint then return end
    local previous = waypoint
    waypoint = nil
    RemoveMarkers(previous)
    return true
end

function addon.ClearAllMapWaypoints(view)
    if InCombatLockdown() then return end
    -- Let OpenMap clear its followed point and any native waypoint queued for map close.
    if view.ClearPin then
        view.ClearPin()
    elseif C_Map and C_Map.ClearUserWaypoint then
        C_Map.ClearUserWaypoint()
    end

    -- Use each provider's "remove all" action so saved pins, notes and routes
    -- are removed with the visible markers. The pan-mode hold confirms both.
    local pins = StaticPopupDialogs and StaticPopupDialogs.OPENMAP_PINS_CLEAR
    if pins then pins.OnAccept() end
    local routes = TomTom and StaticPopupDialogs and StaticPopupDialogs.TOMTOM_REMOVE_ALL_CONFIRM
    if routes then
        routes.OnAccept()
    elseif waypoint and waypoint.uid and not waypoint.removed then
        RemoveTomTomMarker(waypoint.tomTom, waypoint.uid)
    end
    waypoint = nil
end

local function SyncWaypoint()
    if updatingWaypoint or InCombatLockdown() or not waypoint then return end
    if (waypoint.native and not IsNativeWaypoint(waypoint)) or waypoint.removed or waypoint.arrowCleared
        or (waypoint.uid and waypoint.tomTom.IsValidWaypoint and not waypoint.tomTom:IsValidWaypoint(waypoint.uid)) then
        addon.ClearQuestWaypoint()
    elseif waypoint.native and not waypoint.uid and C_SuperTrack and C_SuperTrack.IsSuperTrackingUserWaypoint then
        local tracked = C_SuperTrack.IsSuperTrackingUserWaypoint()
        if IsPublicValue(tracked, "boolean") then
            if waypoint.nativeTracked and not tracked then
                addon.ClearQuestWaypoint()
            else
                waypoint.nativeTracked = tracked
            end
        end
    end
end

local function WatchTomTom(tomTom)
    if hookedTomTom[tomTom] then return end
    hookedTomTom[tomTom] = true
    local function OnRemoved(self, uid)
        if not updatingWaypoint and waypoint and waypoint.tomTom == self and waypoint.uid == uid and not waypoint.removed then
            waypoint.removed = true
            C_Timer.After(0, SyncWaypoint)
        end
    end
    hooksecurefunc(tomTom, "RemoveWaypoint", OnRemoved)
    if tomTom.ClearWaypoint then hooksecurefunc(tomTom, "ClearWaypoint", OnRemoved) end

    local function OnArrowTargetChanged(self, uid)
        if not (waypoint and waypoint.native and waypoint.tomTom == self) then return end
        if uid == waypoint.uid then
            waypoint.arrowActive, waypoint.arrowCleared = true, nil
        elseif not updatingWaypoint and waypoint.arrowActive then
            waypoint.arrowActive, waypoint.arrowCleared = nil, true
            C_Timer.After(0, SyncWaypoint)
        end
    end
    if tomTom.SetCrazyArrow then hooksecurefunc(tomTom, "SetCrazyArrow", OnArrowTargetChanged) end
    if tomTom.ClearCrazyArrowPoint and tomTom.IsCrazyArrowEmpty then
        hooksecurefunc(tomTom, "ClearCrazyArrowPoint", function(self, remove)
            if not remove and self:IsCrazyArrowEmpty() then OnArrowTargetChanged(self) end
        end)
    end
end

function addon.GetQuestWaypoint()
    SyncWaypoint()
    return waypoint
end

function addon.SetQuestWaypoint(point, title)
    local mapID, mapX, mapY = GetMapCoordinates(point)
    if not mapID then return end
    local native, tomTom = GetAvailableProviders(mapID)
    if not (native or tomTom) then return end
    SyncWaypoint()
    if not IsPublicValue(title, "string") or title == "" then title = "Quest waypoint" end
    local nextWaypoint = {mapID = mapID, x = mapX, y = mapY, title = title, native = false}

    updatingWaypoint = true
    if native then
        local ok, placed = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(mapID, mapX, mapY))
        nextWaypoint.native = ok and placed ~= false and IsNativeWaypoint(nextWaypoint)
    end
    if tomTom then
        local options = {title = title, from = addonName, persistent = false, crazy = not tomTom.SetCrazyArrow}
        if nextWaypoint.native then options.world, options.minimap = false, false end
        -- Change TomTom's pin visibility when switching between Both and TomTom.
        if waypoint and waypoint.uid and waypoint.tomTom == tomTom and waypoint.title == title
            and waypoint.mapID == mapID and waypoint.x == mapX and waypoint.y == mapY
            and waypoint.native ~= nextWaypoint.native then
            RemoveTomTomMarker(tomTom, waypoint.uid)
            waypoint.uid = nil
        end
        local ok, uid = pcall(tomTom.AddWaypoint, tomTom, mapID, mapX, mapY, options)
        if ok and type(uid) == "table" and uid.from ~= addonName then
            -- TomTom deduplicates by position and title. Keep unrelated waypoints independent.
            options.title = title .. " (Quest Journal)"
            ok, uid = pcall(tomTom.AddWaypoint, tomTom, mapID, mapX, mapY, options)
        end
        if ok and type(uid) == "table" and uid.from == addonName then
            nextWaypoint.tomTom, nextWaypoint.uid = tomTom, uid
            WatchTomTom(tomTom)
        end
    end
    local uid = nextWaypoint.uid
    if nextWaypoint.native or uid then
        local previous = waypoint
        waypoint = nextWaypoint
        RemoveMarkers(previous, nextWaypoint)
        if nextWaypoint.native and C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
            pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
        end
        if uid and tomTom.SetCrazyArrow then
            local arrival = tomTom.profile and tomTom.profile.arrow and tomTom.profile.arrow.arrival
            pcall(tomTom.SetCrazyArrow, tomTom, uid, uid.arrivaldistance or arrival or 15, title)
        end
    end
    updatingWaypoint = false
    SyncWaypoint()
    return nextWaypoint.native or uid ~= nil
end

function addon.AdjustWaypointProvider(direction)
    local index = GetProviderIndex()
    if direction then
        local settings = QuestieControllerDetailsSettings
        if type(settings) ~= "table" then
            settings = {}
            QuestieControllerDetailsSettings = settings
        end
        index = (index - 1 + direction) % #providers + 1
        settings.waypointProvider = providers[index]
        local current = addon.GetQuestWaypoint()
        if current and not addon.SetQuestWaypoint(current, current.title) then
            addon.ClearQuestWaypoint()
        end
    end
    return providers[index]
end

local events = addon.CreateFrame("Frame", "WaypointEvents")
if C_Map and C_Map.GetUserWaypoint then events:RegisterEvent("USER_WAYPOINT_UPDATED") end
if C_SuperTrack and C_SuperTrack.IsSuperTrackingUserWaypoint then events:RegisterEvent("SUPER_TRACKING_CHANGED") end
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", SyncWaypoint)
