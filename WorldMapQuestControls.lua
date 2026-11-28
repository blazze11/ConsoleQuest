local _, addon = ...
local map = WorldMapFrame
if not (map and ConsolePort and ConsolePort.GetCursorNode and ConsolePort.SetCursorNodeIfActive) then return end
local colors = addon.JournalColors
local hbdPins = QuestieLoader and QuestieLoader:ImportModule("HBDPins")
local questiePinTemplate = hbdPins and hbdPins.worldmapPinTemplate
local questieMapTooltip = QuestieLoader and QuestieLoader:ImportModule("MapIconTooltip")
local questieFrame = QuestieLoader and QuestieLoader:ImportModule("QuestieFrame")
local cursorNodes = LibStub and LibStub("ConsolePortNode", true)

local function GetQuestLog()
    return map.QuestLog or QuestMapFrame
end

local function GetQuestList()
    local log = GetQuestLog()
    return log and log.QuestsFrame and log.QuestsFrame.ScrollFrame
end

local function IsWithin(frame, ancestor)
    while frame do
        if frame == ancestor then return true end
        frame = frame:GetParent()
    end
    return false
end

local function CanUseCursor()
    return not InCombatLockdown() and map:IsShown() and ConsolePort:IsCursorActive()
        and not (GameMenuFrame and GameMenuFrame:IsShown())
end

if EventRegistry then
    EventRegistry:RegisterCallback("MapCanvas.QuestPin.OnEnter", function(_, pin)
        local tooltip = GameTooltip
        if not (CanUseCursor() and pin:GetMap() == map and IsWithin(ConsolePort:GetCursorNode(), pin)
            and tooltip and not tooltip:IsForbidden() and tooltip:IsShown() and tooltip:GetOwner() == pin
            and tooltip:GetAnchorType() == "ANCHOR_CURSOR_RIGHT") then return end

        -- The ConsolePort cursor sits on the selected pin, even in mouse and keyboard UI mode.
        tooltip:SetAnchorType("ANCHOR_RIGHT", 5, 2)
        tooltip:Show()
    end, addon)
end

local function GetOpenMenu()
    return Menu and Menu.GetManager and Menu.GetManager():GetOpenMenu()
end

local deferredMenuResets = setmetatable({}, {__mode = "k"})
local function AddMapMenuCancel(description, restoreCursor)
    local contextMenu
    local function CloseMenu()
        if contextMenu and GetOpenMenu() == contextMenu then
            contextMenu:Close()
            return true
        end
    end
    local function Cancel()
        if CanUseCursor() and CloseMenu() then restoreCursor() end
    end
    local function Attach(frame)
        if not InCombatLockdown() and not frame.OnCancelClick then frame.OnCancelClick = Cancel end
    end
    local function Detach(frame)
        if frame.OnCancelClick ~= Cancel then return end
        if InCombatLockdown() then
            deferredMenuResets[frame] = Cancel
        else
            frame.OnCancelClick = nil
        end
    end
    for _, element in description:EnumerateElementDescriptions() do
        element:AddInitializer(Attach)
        element:AddResetter(Detach)
    end
    description:AddMenuAcquiredCallback(function(frame)
        contextMenu = frame
        Attach(frame)
    end)
    description:AddMenuReleasedCallback(function(frame)
        Detach(frame)
        contextMenu = nil
    end)
    return CloseMenu
end

local function GetPinQuest(node)
    if not node or not node:IsVisible() then return end
    local pin = node
    while pin and pin ~= map do
        local id, name, questiePin
        if pin.pinTemplate == "QuestPinTemplate" and pin.GetQuestID and pin:GetMap() == map then
            id = pin:GetQuestID()
        elseif questiePinTemplate and pin.pinTemplate == questiePinTemplate and pin:GetMap() == map then
            local icon = pin.icon
            local info = icon and icon:IsVisible() and not icon.hidden and icon.data
            local quest = info and info.QuestData
            if quest then id, name, questiePin = info.Id, quest.name, true end
        elseif OpenMapAPI and pin.questMark and pin.data and IsWithin(pin, map) then
            -- OpenMap redraws Blizzard's active quest POIs outside the current zone.
            id = pin.data.id
        end
        if issecretvalue and issecretvalue(id) then return end
        if type(id) == "number" and id > 0 then return id, name, questiePin, pin end
        pin = pin:GetParent()
    end
end

local function GetPinDungeons(node)
    if not (OpenMapAPI and node and node:IsVisible() and map.ScrollContainer) then return end
    local pin = node
    while pin and pin ~= map.ScrollContainer and pin ~= map do
        if pin.instances and pin.OnClick and IsWithin(pin, map.ScrollContainer) then
            return addon.GetDungeonEntranceChoices(pin.instances)
        end
        pin = pin:GetParent()
    end
end

local function GetQuestFocusState(id, questiePin)
    if not (id and C_QuestLog and C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(id)) then return end
    local questieFocused
    if questiePin and addon.GetQuestieFocusState and addon.ToggleQuestieFocus then
        questieFocused = addon.GetQuestieFocusState(id)
        if questieFocused then return true, true end
    end
    local superTracking = C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID and C_SuperTrack.SetSuperTrackedQuestID
    if superTracking then
        local focusedId = C_SuperTrack.GetSuperTrackedQuestID()
        if issecretvalue and issecretvalue(focusedId) then return end
        if focusedId == id then return true end
    end
    if questieFocused == false then return false, true end
    if superTracking then return false end
end

local function GetPinFocusTarget(node)
    local id, _, questiePin = GetPinQuest(node)
    local focused, useQuestie = GetQuestFocusState(id, questiePin)
    if focused ~= nil then return id, focused, useQuestie end
end

local function ToggleQuestFocus(id, focused, useQuestie)
    if InCombatLockdown() then return end
    addon.CancelCenteredQuestPin()
    if useQuestie then return addon.ToggleQuestieFocus(id) end
    if not focused and C_QuestLog.AddQuestWatch and C_QuestLog.GetQuestWatchType
        and C_QuestLog.GetQuestWatchType(id) == nil then
        C_QuestLog.AddQuestWatch(id)
    end
    -- Match the quest pin's focus without running its native mouse or quest-log handlers.
    C_SuperTrack.SetSuperTrackedQuestID(focused and 0 or id)
end

local function QuestFocusLabel(focused)
    return focused and "Unfocus" or "Focus"
end

local panInput = CreateFrame("Frame", nil, map)
panInput:SetFrameStrata("DIALOG")
panInput:Hide()

function addon.IsMapPanning()
    return panInput:IsShown()
end

local panMedia = "Interface\\AddOns\\QuestieControllerDetails\\Media\\"
local panTarget = CreateFrame("Frame", nil, panInput)
local targetGlow = panTarget:CreateTexture(nil, "BACKGROUND")
targetGlow:SetAllPoints()
targetGlow:SetTexture(panMedia .. "PanTargetGlow.tga")
panTarget:Hide()

local panCrosshair = CreateFrame("Frame", nil, panInput)
panCrosshair:SetFrameStrata("FULLSCREEN_DIALOG")
panCrosshair:SetSize(32, 32)
panCrosshair:SetPoint("CENTER", map.ScrollContainer or map, "CENTER")
local reticle = panCrosshair:CreateTexture(nil, "ARTWORK")
reticle:SetAllPoints()
reticle:SetTexture(panMedia .. "PanReticle.tga")

local function CreatePanCoordinatePill()
    local pill = CreateFrame("Frame", nil, panInput, "BackdropTemplate")
    pill:SetFrameStrata("FULLSCREEN_DIALOG")
    pill:SetHeight(24)
    addon.StyleQuestPanel(pill, 12)
    pill.label = pill:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    pill.label:SetPoint("LEFT", 9, 0)
    pill.label:SetWordWrap(false)
    pill.values = pill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pill.values:SetPoint("RIGHT", -9, 0)
    pill.values:SetWidth(76)
    pill.values:SetJustifyH("RIGHT")
    return pill
end

local diamondCoordinates = CreatePanCoordinatePill()
diamondCoordinates:SetPoint("BOTTOMLEFT", map.ScrollContainer or map, "BOTTOMLEFT", 12, 8)
local playerCoordinates = CreatePanCoordinatePill()
playerCoordinates:SetPoint("LEFT", diamondCoordinates, "RIGHT", 5, 0)

local panZoneLabel = CreateFrame("Frame", nil, panInput, "BackdropTemplate")
panZoneLabel:SetFrameStrata("FULLSCREEN_DIALOG")
panZoneLabel:SetPoint("TOP", map.ScrollContainer or map, "TOP", 0, -8)
panZoneLabel:SetSize(320, 34)
addon.StyleQuestPanel(panZoneLabel, 18)
local panZoneName = panZoneLabel:CreateFontString(nil, "OVERLAY", GameFontNormalHuge and "GameFontNormalHuge" or "GameFontNormalLarge")
panZoneName:SetPoint("TOP", 0, -8)
panZoneName:SetWidth(298)
panZoneName:SetWordWrap(false)
panZoneName:SetTextColor(unpack(colors.heading))
local panFishing = panZoneLabel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
panFishing:SetPoint("TOP", panZoneName, "BOTTOM", 0, -4)
panZoneLabel:Hide()

local function IsMapValue(value, expectedType)
    return not (issecretvalue and issecretvalue(value)) and type(value) == expectedType
end

local function GetPanPlayerPosition()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return end
    local mapID = C_Map.GetBestMapForUnit("player")
    if not IsMapValue(mapID, "number") then return end
    local pos = C_Map.GetPlayerMapPosition(mapID, "player")
    if (issecretvalue and issecretvalue(pos)) or not pos then return end
    local x, y = pos:GetXY()
    if IsMapValue(x, "number") and IsMapValue(y, "number") and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
        return mapID, x, y
    end
end

local function WritePanCoordinates(pill, label, x, y)
    if pill.label:GetText() ~= label then
        pill.label:SetText(label)
        pill:SetWidth(math.ceil(pill.label:GetStringWidth()) + 102)
    end
    local values = "--"
    if IsMapValue(x, "number") and IsMapValue(y, "number") and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
        values = ("%.1f, %.1f"):format(x * 100, y * 100)
    end
    if pill.values:GetText() ~= values then pill.values:SetText(values) end
end

local function UpdatePanMapInfo(view)
    local u, v = OpenMapAPI.GetView()
    local mapID = IsMapValue(u, "number") and IsMapValue(v, "number") and OpenMapAPI.MapAt and OpenMapAPI.MapAt(u, v)
    local name, x, y
    if IsMapValue(mapID, "number") then
        if OpenMapAPI.MapFromWorld then x, y = OpenMapAPI.MapFromWorld(mapID, u, v) end
        local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
        if IsMapValue(info, "table") and IsMapValue(info.name, "string") then name = info.name end
    end
    WritePanCoordinates(diamondCoordinates, name or "Diamond", x, y)

    local title, fishing = name
    if IsMapValue(mapID, "number") and view.PlaceLabel then
        -- Use OpenMap's hover formatting and fishing data for the whole zone.
        local ok, zoneText, fishingText = pcall(view.PlaceLabel, mapID, x, y, true)
        if ok then title, fishing = zoneText, fishingText end
    end
    if IsMapValue(title, "string") and title ~= "" then
        local showFishing = IsMapValue(fishing, "string") and fishing ~= ""
        if panZoneName:GetText() ~= title then panZoneName:SetText(title) end
        if showFishing and panFishing:GetText() ~= fishing then panFishing:SetText(fishing) end
        panFishing:SetShown(showFishing)
        local height = showFishing and 54 or 34
        if panZoneLabel:GetHeight() ~= height then panZoneLabel:SetHeight(height) end
        panZoneLabel:Show()
    else
        panZoneLabel:Hide()
    end

    local _, playerX, playerY = GetPanPlayerPosition()
    WritePanCoordinates(playerCoordinates, PLAYER or "Player", playerX, playerY)
end

local panShortcut = CreateFrame("Frame", nil, map)
panShortcut:SetFrameStrata("DIALOG")
panShortcut:Hide()
local panKey = "PADRSTICK"
local panCenterKey = "PAD1"
local panMarkerKey = "PADLSTICK"
local panTooltipKey = "PAD3"
local panShiftTooltipKey = "PAD4"
local panQuestFocusKey = "PADRSHOULDER"
local panQuestActionsKey = "PADLTRIGGER"
local panQuestDetailsKey = "PADRTRIGGER"
local panQuestKeys = {[panQuestFocusKey] = true, [panQuestActionsKey] = true, [panQuestDetailsKey] = true}
local panKeyDown, panExitKeyDown

local panButton = CreateFrame("Button", nil, map)
panButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
panButton:SetSize(32, 32)
panButton:SetFrameStrata("HIGH")
panButton:SetFrameLevel(map:GetFrameLevel() + 5)
local panButtonBackground = panButton:CreateTexture(nil, "BACKGROUND")
panButtonBackground:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
panButtonBackground:SetPoint("TOPLEFT", 2, -4)
panButtonBackground:SetSize(25, 25)
local panButtonIcon = panButton:CreateTexture(nil, "ARTWORK")
panButtonIcon:SetTexture("Interface\\AddOns\\QuestieControllerDetails\\Media\\Gamepad.tga")
panButtonIcon:SetPoint("CENTER", panButtonBackground, "CENTER")
panButtonIcon:SetSize(22, 22)
addon.SnapJournalTexture(panButtonIcon)
local panButtonBorder = panButton:CreateTexture(nil, "OVERLAY", nil, 1)
panButtonBorder:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
panButtonBorder:SetPoint("TOPLEFT")
panButtonBorder:SetSize(54, 54)
panButton:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
panButton:Hide()

local panButtonAnchor
local function AnchorPanButton()
    local questieButton = Questie and Questie.WorldMap and Questie.WorldMap.Button
    local belowQuestie = questieButton and questieButton:IsShown()
    local anchor = belowQuestie and questieButton
        or (map.GetCanvasContainer and map:GetCanvasContainer()) or map.ScrollContainer or map
    if anchor == panButtonAnchor then return end
    panButtonAnchor = anchor
    panButton:ClearAllPoints()
    if belowQuestie then
        panButton:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT")
    else
        panButton:SetPoint("TOPLEFT", anchor, "TOPLEFT", 3, -32)
    end
end

local function CanOpenPanSettings()
    return addon.PopulateMapSettingsMenu and Menu and Menu.GetManager and Menu.PopulateDescription
        and MenuUtil and MenuUtil.CreateRootMenuDescription and MenuVariants and MenuVariants.GetDefaultContextMenuMixin
        and CreateAnchor and MenuResponse
end

local function ShowPanButtonTooltip(self)
    if InCombatLockdown() or not GameTooltip or GameTooltip:IsForbidden() then return end
    local active = panInput:IsShown()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine("Map panning")
    GameTooltip:AddLine(addon.ControlPrompt(panKey, "R3", active and "Exit pan" or "Pan mode"), 1, 1, 1)
    if CanOpenPanSettings() then GameTooltip:AddLine("Right-click for journal settings", 1, 1, 1) end
    GameTooltip:Show()
end

local function HidePanButtonTooltip(self)
    if GameTooltip and not GameTooltip:IsForbidden() and GameTooltip:GetOwner() == self then GameTooltip:Hide() end
end

local function UpdatePanButton()
    if panInput:IsShown() then
        panButtonIcon:SetVertexColor(0.55, 0.87, 1)
    else
        panButtonIcon:SetVertexColor(1, 0.92, 0.74)
    end
    if GameTooltip and not GameTooltip:IsForbidden() and GameTooltip:IsShown() and GameTooltip:GetOwner() == panButton then
        ShowPanButtonTooltip(panButton)
    end
end

panButton:SetScript("OnEnter", ShowPanButtonTooltip)
panButton:SetScript("OnLeave", HidePanButtonTooltip)
panButton:SetScript("OnHide", HidePanButtonTooltip)
UpdatePanButton()

local function GetPanView()
    if InCombatLockdown() or not (map:IsShown() and OpenMapAPI and OpenMapAPI.IsStitched and OpenMapAPI.IsStitched()
        and OpenMapAPI.GetView and OpenMap and OpenMap.GetModule)
        or (GameMenuFrame and GameMenuFrame:IsShown()) then return end
    local view = OpenMap:GetModule("worldmap")
    if view and view.PanTo and view.ShowNow and view.ViewHalfExtents
        and not (view.DungeonViewShown and view.DungeonViewShown()) then return view end
end

local function CanSetMapWaypoint()
    local rule = Enum and Enum.GameRule and Enum.GameRule.WorldMapTrackingPinDisabled
    return not InCombatLockdown()
        and not (rule and C_GameRules and C_GameRules.IsGameRuleActive and C_GameRules.IsGameRuleActive(rule))
end

local function CanPlacePanMarker(view)
    return view and view.TrackPoint and OpenMapAPI.MapAt and OpenMapAPI.MapFromWorld and CanSetMapWaypoint()
end

local function IsWaypointPoint(mapID, x, y)
    return IsMapValue(mapID, "number") and mapID > 0
        and IsMapValue(x, "number") and IsMapValue(y, "number") and x >= 0 and x <= 1 and y >= 0 and y <= 1
end

local function GetPinWaypoint(node)
    local _, _, questiePin, pin = GetPinQuest(node)
    if not pin then return end
    local mapID, x, y
    local api = OpenMapAPI
    if questiePin then
        local icon = pin.icon
        mapID = icon.UiMapID
        if IsMapValue(icon.x, "number") and IsMapValue(icon.y, "number") then x, y = icon.x / 100, icon.y / 100 end
    elseif pin.questMark and api and api.MapFromWorld then
        mapID = pin.data.map
        if mapID and pin.u and pin.v then x, y = api.MapFromWorld(mapID, pin.u, pin.v) end
    elseif pin.GetPosition then
        mapID = map:GetMapID()
        x, y = pin:GetPosition()
        -- Pins on the continent canvas can be navigated to using their own zone coordinates.
        if IsWaypointPoint(mapID, x, y) and api and api.IsStitched and api.IsStitched()
            and api.WorldFromMap and api.MapAt and api.MapFromWorld then
            local u, v = api.WorldFromMap(mapID, x, y)
            local zone = u and v and api.MapAt(u, v)
            if zone and zone ~= mapID and zone ~= (OpenMap and OpenMap.MapStitch and OpenMap.MapStitch.WORLD) then
                local zx, zy = api.MapFromWorld(zone, u, v)
                if IsWaypointPoint(zone, zx, zy) then mapID, x, y = zone, zx, zy end
            end
        end
    end
    if IsWaypointPoint(mapID, x, y) then return {mapID = mapID, x = x, y = y} end
end

local function CanSetNativeWaypoint(mapID)
    return C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates
        and (not C_Map.CanSetUserWaypointOnMap or C_Map.CanSetUserWaypointOnMap(mapID))
end

function addon.CanSetQuestWaypoint(point)
    if not (point and IsWaypointPoint(point.mapID, point.x, point.y) and CanSetMapWaypoint()) then return false end
    local view = GetPanView()
    return not not (CanSetNativeWaypoint(point.mapID) or view and view.TrackPoint or TomTom and TomTom.AddWaypoint)
end

local tomTomQuestWaypoint, tomTomFollowsMapPin
local waypointOwner = "QuestieControllerDetails"

local function ReplaceTomTomQuestWaypoint(waypoint, mapPin)
    local previous = tomTomQuestWaypoint
    tomTomQuestWaypoint = waypoint and waypoint.from == waypointOwner and waypoint or nil
    tomTomFollowsMapPin = tomTomQuestWaypoint and mapPin
    if previous and previous ~= waypoint and TomTom and TomTom.RemoveWaypoint
        and (not TomTom.IsValidWaypoint or TomTom:IsValidWaypoint(previous)) then
        TomTom:RemoveWaypoint(previous)
    end
end

local function TrackQuestWithTomTom(mapID, x, y, title, mapPin)
    if not (TomTom and TomTom.AddWaypoint) then return end
    local options = {title = title, from = waypointOwner, persistent = false, crazy = not TomTom.SetCrazyArrow}
    if mapPin then options.world, options.minimap = false, false end
    local ok, waypoint = pcall(TomTom.AddWaypoint, TomTom, mapID, x, y, options)
    if not (ok and waypoint) then return end
    ReplaceTomTomQuestWaypoint(waypoint, mapPin)
    if TomTom.SetCrazyArrow then
        -- TomTom returns an existing waypoint without activating its arrow.
        local arrival = TomTom.profile and TomTom.profile.arrow and TomTom.profile.arrow.arrival
        pcall(TomTom.SetCrazyArrow, TomTom, waypoint, waypoint.arrivaldistance or arrival or 15, title)
    end
    return true
end

local function ClearTomTomAfterMapPinRemoved()
    if tomTomFollowsMapPin and not InCombatLockdown() and C_Map and C_Map.HasUserWaypoint
        and not C_Map.HasUserWaypoint() then
        ReplaceTomTomQuestWaypoint()
    end
end

function addon.SetQuestWaypoint(point, title)
    if not (point and IsWaypointPoint(point.mapID, point.x, point.y) and CanSetMapWaypoint()) then return end
    if not IsMapValue(title, "string") or title == "" then title = "Quest waypoint" end
    local mapID, x, y = point.mapID, point.x, point.y
    if CanSetNativeWaypoint(mapID) then
        local ok, placed = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(mapID, x, y))
        if ok and placed then
            if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
            end
            TrackQuestWithTomTom(mapID, x, y, title, true)
            return true
        end
    end
    if TrackQuestWithTomTom(mapID, x, y, title) then return true end
    local view = GetPanView()
    if view and view.TrackPoint and pcall(view.TrackPoint, mapID, x, y, title) then
        ReplaceTomTomQuestWaypoint()
        return true
    end
end

local function CanOpenPinQuestActions(id, node)
    return addon.CanOpenWorldMapQuestActions and (addon.CanOpenWorldMapQuestActions(id)
        or addon.CanOpenWorldMapQuestActions(id, GetPinWaypoint(node)))
end

local function IsPanMarkerUnderReticle(view, u, v, zoom)
    local scroll = map.ScrollContainer
    if not (scroll and u and v and zoom and view.WaypointPoint and view.ClearPin
        and OpenMapAPI.WorldFromMap) then return false end
    local mapID, x, y = view.WaypointPoint()
    if not (mapID and x and y) then return false end
    local markerU, markerV = OpenMapAPI.WorldFromMap(mapID, x, y)
    if not (markerU and markerV) then return false end
    local halfWidth, halfHeight = view.ViewHalfExtents(zoom)
    local width, height = scroll:GetWidth(), scroll:GetHeight()
    if halfWidth <= 0 or halfHeight <= 0 or width <= 0 or height <= 0 then return false end
    -- Compare in viewport units so the hit area follows the drawn marker at any zoom.
    local dx = (markerU - u) * width / (2 * halfWidth)
    local dy = (markerV - v) * height / (2 * halfHeight)
    local radius = 14 * (view.db and view.db.iconScale or 1)
    return dx * dx + dy * dy <= radius * radius
end

local function TogglePanMarker()
    local view = GetPanView()
    if not CanPlacePanMarker(view) or GetOpenMenu() or GetCurrentKeyBoardFocus() then return end
    local u, v, zoom = OpenMapAPI.GetView()
    if not (u and v) then return end
    if IsPanMarkerUnderReticle(view, u, v, zoom) then
        view.ClearPin()
        return
    end
    local mapID = OpenMapAPI.MapAt(u, v)
    local worldMapID = OpenMap.MapStitch and OpenMap.MapStitch.WORLD
    if not mapID or mapID == worldMapID then return end
    local x, y = OpenMapAPI.MapFromWorld(mapID, u, v)
    if x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
        -- Follow a waypoint without entering OpenMap's saved-pin editor.
        view.TrackPoint(mapID, x, y)
    end
end

local panCursor, panNode, panX, panY
local panHadCursor
local panSettings, panStartedMoving
local SelectPanExitNode, panFocusRequest, UpdatePanPreview, ClearPanPreview, TogglePanTooltip, OpenPanPanel
local panTargetNode
local panDestinationQuest
local panQuestPresses = {}
local panQuestPanel
local zoomTilt, zoomLimit = 0, nil
local zoomRate = 1.8

local function ResizePanTargetGlow(node, zoom)
    local mapScale = map:GetEffectiveScale()
    local iconSize = math.max(node:GetWidth(), node:GetHeight()) * node:GetEffectiveScale() / mapScale
    local zoomProgress = math.max(0, math.min(1, ((zoom or 10) - 2) / 8))
    local size = math.max(39, math.min(80, iconSize * 2.65)) * (0.56 + 0.44 * zoomProgress)
        * mapScale / panTarget:GetEffectiveScale()
    if math.abs(panTarget:GetWidth() - size) > 0.1 then panTarget:SetSize(size, size) end
end

local function CanRestorePanNode(node, allowSkippedObjective)
    if not (node and node:IsVisible() and IsWithin(node, map)) or node:GetAttribute("nodeignore") then
        return false
    end
    local parent = node:GetParent()
    if questiePinTemplate and parent and parent.pinTemplate == questiePinTemplate
        and (node.hidden or (parent:GetAttribute("nodeignore") and not (allowSkippedObjective
            and addon.IsSkippedObjectivePin and addon.IsSkippedObjectivePin(parent)))) then return false end
    local scroll = map.ScrollContainer
    if not scroll or not IsWithin(node, scroll) then return true end
    -- A pin can still be shown even after panning has moved it outside the canvas.
    local x, y = node:GetCenter()
    local left, bottom, width, height = scroll:GetRect()
    if not (x and y and left and bottom and width and height) then return false end
    local scale = node:GetEffectiveScale() / scroll:GetEffectiveScale()
    x, y = x * scale, y * scale
    return x >= left and x <= left + width and y >= bottom and y <= bottom + height
end

local function BeginPanMovement(view, u, v, zoom)
    if panStartedMoving then return end
    -- Cancel any outstanding glide and let OpenMap know the view was moved.
    view.ShowNow(u, v, zoom)
    panStartedMoving = true
end

local function CenterPanTarget()
    local view = GetPanView()
    local scroll, node = map.ScrollContainer, panTargetNode
    if not (view and scroll and node and IsWithin(node, scroll) and CanRestorePanNode(node, panDestinationQuest ~= nil))
        or GetOpenMenu() or GetCurrentKeyBoardFocus() then return end
    local u, v, zoom = OpenMapAPI.GetView()
    local centerX, centerY = scroll:GetCenter()
    local x, y = node:GetCenter()
    local width, height = scroll:GetWidth(), scroll:GetHeight()
    if not (u and v and zoom and centerX and centerY and x and y) or width <= 0 or height <= 0 then return end
    local halfWidth, halfHeight = view.ViewHalfExtents(zoom)
    if halfWidth <= 0 or halfHeight <= 0 then return end
    local scale = node:GetEffectiveScale() / scroll:GetEffectiveScale()
    BeginPanMovement(view, u, v, zoom)
    panX, panY, zoomTilt, zoomLimit = nil, nil, 0, nil
    view.PanTo(u + (x * scale - centerX) * 2 * halfWidth / width,
        v - (y * scale - centerY) * 2 * halfHeight / height)
    return true
end

local function SetPanControlsEnabled(enabled)
    if not enabled then panExitKeyDown = nil end
    panInput:EnableGamePadStick(enabled)
    panInput:EnableGamePadButton(enabled)
    panInput:EnableKeyboard(enabled)
    if enabled then panInput:SetPropagateKeyboardInput(false) end
end

local function StopMapPan(restoreCursor)
    if not panInput:IsShown() then return end
    local preferred = restoreCursor and panDestinationQuest and GetPinQuest(panTargetNode) == panDestinationQuest
        and panTargetNode
    if panDestinationQuest then addon.CancelCenteredQuestPin() end
    panDestinationQuest = nil
    SetPanControlsEnabled(false)
    ClearPanPreview()
    panInput:Hide()
    local followZone = panSettings and panStartedMoving
    panX, panY, panStartedMoving = nil, nil, nil
    panQuestPresses = {}
    panQuestPanel = nil
    zoomTilt, zoomLimit = 0, nil
    if panSettings then
        panSettings.autoSwitch = true
        panSettings = nil
    end
    if not InCombatLockdown() then UpdatePanButton() end
    if panCursor then
        local cursor, node, hadCursor = panCursor, panNode, panHadCursor
        panCursor, panNode, panHadCursor = nil, nil, nil
        ConsolePort:SetCursorObstructor(panInput, false)
        if restoreCursor and GetPanView() then
            if hadCursor and not ConsolePort:IsCursorActive() then cursor:SetEnabled(true) end
            SelectPanExitNode(node, followZone, preferred)
        end
    end
end

local function HasFreeMapCursor()
    return IsGamePadCursorControlEnabled and SetGamePadCursorControl
        and IsGamePadCursorControlEnabled() and not (SpellIsTargeting and SpellIsTargeting())
end

local function ReleaseFreeMapCursor()
    local db = ConsolePort.GetData and ConsolePort:GetData()
    local mouse = db and db.Mouse
    if mouse and mouse.SetCameraControl then
        mouse:SetCameraControl()
    else
        SetGamePadCursorControl(false)
        if SetGamePadFreeLook then SetGamePadFreeLook(true) end
    end
end

local function CenterPanOnPlayer(view)
    if not OpenMapAPI.WorldFromMap then return end
    local mapID, x, y = GetPanPlayerPosition()
    if not mapID then return end
    local u, v = OpenMapAPI.WorldFromMap(mapID, x, y)
    local _, _, zoom = OpenMapAPI.GetView()
    if not (IsMapValue(u, "number") and IsMapValue(v, "number") and IsMapValue(zoom, "number")) then return end
    view.ShowNow(u, v, zoom)
    panStartedMoving = true
end

local function StartMapPan(centerOnPlayer)
    local view = GetPanView()
    if not view or GetOpenMenu() or GetCurrentKeyBoardFocus() then return end
    if panInput:IsShown() then return true end
    -- OpenMap can reload the host map and its quest list when its scroll settles.
    -- Hold the host map until pan mode ends, even when pausing at a map edge.
    if view.db and view.db.autoSwitch == true then
        panSettings = view.db
        panSettings.autoSwitch = false
    end
    addon.CancelCenteredQuestPin()
    local cursor = ConsolePortCursor
    if ConsolePort.SetCursorObstructor and cursor and cursor.SetEnabled then
        panCursor = cursor
        panHadCursor = ConsolePort:IsCursorActive()
        panNode = panHadCursor and ConsolePort:GetCursorNode() or nil
        ConsolePort:SetCursorObstructor(panInput, true)
        if ConsolePort:IsCursorActive() then cursor:SetEnabled(false) end
    end
    if HasFreeMapCursor() then ReleaseFreeMapCursor() end
    SetPanControlsEnabled(true)
    panShortcut:Hide()
    panInput:Show()
    local tooltip = GameTooltip
    if tooltip and not tooltip:IsForbidden() and addon.IsGuideMapPin(tooltip:GetOwner()) then tooltip:Hide() end
    UpdatePanButton()
    if centerOnPlayer and not addon.IsQuestMapCenterPending() then CenterPanOnPlayer(view) end
    UpdatePanMapInfo(view)
    UpdatePanPreview()
    return true
end

local function ToggleMapPan()
    if InCombatLockdown() or panQuestPanel then return end
    if panInput:IsShown() then return StopMapPan(true) end
    StartMapPan(true)
end

local closePanSettings
local function OpenPanSettings(button)
    if InCombatLockdown() or panQuestPanel or GetOpenMenu() or not CanOpenPanSettings() then return end
    if panInput:IsShown() then StopMapPan(true) end
    HidePanButtonTooltip(button)
    local description = MenuUtil.CreateRootMenuDescription(MenuVariants.GetDefaultContextMenuMixin())
    Menu.PopulateDescription(function(_, root) addon.PopulateMapSettingsMenu(root) end, button, description)
    closePanSettings = AddMapMenuCancel(description, function()
        C_Timer.After(0, function()
            if CanUseCursor() and button:IsVisible() and not GetOpenMenu() then ConsolePort:SetCursorNodeIfActive(button, true) end
        end)
    end)
    Menu.GetManager():OpenMenu(button, description, CreateAnchor("TOPLEFT", button, "TOPRIGHT", 3, 0))
end

panButton:SetScript("OnClick", function(self, button)
    if button == "RightButton" then OpenPanSettings(self) else ToggleMapPan() end
end)
panButton:HookScript("OnHide", function()
    if closePanSettings then
        closePanSettings()
        closePanSettings = nil
    end
end)

local function CanUsePanShortcut()
    if panInput:IsShown() or not GetPanView() or GetOpenMenu() or GetCurrentKeyBoardFocus() then return end
    if HasFreeMapCursor() and map:IsMouseOver() then return true end
    local node = CanUseCursor() and ConsolePort:GetCursorNode()
    return node and node:IsVisible() and IsWithin(node, map)
end

local emulatedStickDown
local function CheckEmulatedPanShortcut()
    local getCVar = (C_CVar and C_CVar.GetCVar) or GetCVar
    if not (HasFreeMapCursor() and CanUsePanShortcut() and getCVar and C_GamePad
        and C_GamePad.ButtonBindingToIndex and C_GamePad.GetDeviceMappedState and C_GamePad.GetActiveDeviceID)
        or (getCVar("GamePadCursorRightClick") ~= panKey and getCVar("GamePadCursorLeftClick") ~= panKey) then
        emulatedStickDown = nil
        return
    end
    -- Mouse emulation can consume the gamepad event for this stick click.
    local index = C_GamePad.ButtonBindingToIndex(panKey)
    local state = index and C_GamePad.GetDeviceMappedState(C_GamePad.GetActiveDeviceID())
    local down = state and state.buttons and state.buttons[index + 1] == true
    local pressed = down and emulatedStickDown == false
    emulatedStickDown = down
    if pressed then StartMapPan(true) end
end

panShortcut:EnableGamePadButton(true)
panShortcut:SetPropagateKeyboardInput(true)
panShortcut:SetScript("OnHide", function()
    panKeyDown, emulatedStickDown = nil, nil
end)
panShortcut:SetScript("OnGamePadButtonDown", function(self, key)
    if InCombatLockdown() then return end
    if key ~= panKey then return self:SetPropagateKeyboardInput(true) end
    panKeyDown = CanUsePanShortcut() and true or nil
    self:SetPropagateKeyboardInput(not panKeyDown)
end)
panShortcut:SetScript("OnGamePadButtonUp", function(self, key)
    if InCombatLockdown() then return end
    if key ~= panKey then return self:SetPropagateKeyboardInput(true) end
    local pressed = panKeyDown
    panKeyDown = nil
    self:SetPropagateKeyboardInput(not pressed)
    if pressed and CanUsePanShortcut() then ToggleMapPan() end
end)

panInput:SetScript("OnGamePadStick", function(self, stick, x, y, length)
    if InCombatLockdown() or panQuestPanel then return end
    self:SetPropagateKeyboardInput(false)
    local deadzone = 0.18
    if stick == "Left" then
        local strength = length > deadzone and (length - deadzone) / ((1 - deadzone) * length) or 0
        panX, panY = x * strength, y * strength
    elseif stick == "Right" then
        local magnitude = math.min(1, math.abs(y))
        local tilt = magnitude > deadzone and ((magnitude - deadzone) / (1 - deadzone)) ^ 1.8 or 0
        if y < 0 then tilt = -tilt end
        if tilt == 0 or tilt * zoomTilt < 0 then
            zoomLimit = nil
        end
        zoomTilt = tilt
    end
end)

local function ZoomPanView(view, u, v, zoom, elapsed)
    -- OpenMap clamps zoom by location. Wait for the center or zoom to change
    -- before retrying a direction that already reached its limit.
    if zoomLimit and math.abs(zoomLimit.u - u) < 1e-6 and math.abs(zoomLimit.v - v) < 1e-6
        and math.abs(zoomLimit.zoom - zoom) < 1e-6 then return u, v, zoom end
    zoomLimit = nil
    -- Scale at the render frame rate, with small changes near the stick deadzone.
    local targetZoom = zoom * math.exp(zoomTilt * zoomRate * math.min(elapsed, 0.05))
    if math.abs(targetZoom - zoom) < 1e-6 then return u, v, zoom end
    -- Use the same zoom activity marker as OpenMap's native stick control.
    view.padZoomAt = GetTime()
    view.ShowNow(u, v, targetZoom)
    panStartedMoving = true
    local newU, newV, newZoom = OpenMapAPI.GetView()
    if not (newU and newV and newZoom) then return u, v, zoom end
    if panTargetNode and panTargetNode:IsVisible() then ResizePanTargetGlow(panTargetNode, newZoom) end
    if math.abs(newZoom - zoom) < 1e-6 then
        zoomLimit = {u = newU, v = newV, zoom = newZoom}
    end
    return newU, newV, newZoom
end

panInput:SetScript("OnUpdate", function(_, elapsed)
    if panQuestPanel then return end
    local view = GetPanView()
    if not view or GetOpenMenu() or GetCurrentKeyBoardFocus() then return StopMapPan(false) end
    UpdatePanPreview()
    local moving = panX and (panX ~= 0 or panY ~= 0)
    if not moving and zoomTilt == 0 then return end
    if panDestinationQuest then
        panDestinationQuest, panStartedMoving = nil, nil
        addon.CancelCenteredQuestPin()
        UpdatePanPreview(true)
    end
    local u, v, zoom = OpenMapAPI.GetView()
    if not (u and v and zoom) then return StopMapPan(false) end
    if zoomTilt ~= 0 then
        u, v, zoom = ZoomPanView(view, u, v, zoom, elapsed)
    end
    if not moving then return end
    BeginPanMovement(view, u, v, zoom)
    local halfWidth, halfHeight = view.ViewHalfExtents(zoom)
    -- Give Blizzard's scroll easing a nearby target without changing canvas scale.
    local lookAhead = 0.12
    view.PanTo(u + panX * halfWidth * lookAhead, v - panY * halfHeight * lookAhead)
end)

local function PanCancelDown(self, cancel)
    if InCombatLockdown() or panQuestPanel then return end
    self:SetPropagateKeyboardInput(not cancel)
end
local function PanCancelUp(self, cancel)
    if InCombatLockdown() or panQuestPanel then return end
    self:SetPropagateKeyboardInput(not cancel)
    if cancel then StopMapPan(true) end
end
local function CanOpenPanQuestPanel(id, actions)
    return id and addon.OpenWorldMapQuestDetails and (not actions
        or CanOpenPinQuestActions(id, panTargetNode))
end

local function GetPanQuestTarget(key)
    if not GetPanView() or GetOpenMenu() or GetCurrentKeyBoardFocus() then return end
    local id, name, questiePin = GetPinQuest(panTargetNode)
    if key == panQuestFocusKey then
        local focused, useQuestie = GetQuestFocusState(id, questiePin)
        if focused ~= nil then return id, name, focused, useQuestie end
    elseif CanOpenPanQuestPanel(id, key == panQuestActionsKey) then
        return id, name
    elseif key == panQuestDetailsKey and addon.IsQuestieReady() and GetPinDungeons(panTargetNode) then
        return panTargetNode
    end
end

panInput:SetScript("OnGamePadButtonDown", function(self, key)
    if InCombatLockdown() or panQuestPanel then return end
    if key == panKey then panExitKeyDown = true end
    if panQuestKeys[key] then
        panQuestPresses[key] = GetPanQuestTarget(key)
        return PanCancelDown(self, panQuestPresses[key] ~= nil)
    end
    PanCancelDown(self, key == "PAD2" or key == panKey or key == panMarkerKey
        or key == panCenterKey or key == panTooltipKey or key == panShiftTooltipKey)
end)
panInput:SetScript("OnGamePadButtonUp", function(self, key)
    if InCombatLockdown() or panQuestPanel then return end
    if key == panMarkerKey then
        self:SetPropagateKeyboardInput(false)
        TogglePanMarker()
    elseif key == panCenterKey then
        self:SetPropagateKeyboardInput(false)
        CenterPanTarget()
    elseif key == panTooltipKey or key == panShiftTooltipKey then
        self:SetPropagateKeyboardInput(false)
        TogglePanTooltip(key == panShiftTooltipKey and "shift" or "normal")
    elseif panQuestKeys[key] then
        local pressed = panQuestPresses[key]
        panQuestPresses[key] = nil
        self:SetPropagateKeyboardInput(pressed == nil)
        if not pressed then return end
        local id, name, focused, useQuestie = GetPanQuestTarget(key)
        if id ~= pressed then return end
        if key == panQuestFocusKey then
            ToggleQuestFocus(id, focused, useQuestie)
        elseif id == panTargetNode then
            OpenPanPanel(function(onClose)
                if panTargetNode == id then
                    return addon.OpenWorldMapDungeonQuests(GetPinDungeons(id), onClose)
                end
            end)
        else
            local actions = key == panQuestActionsKey
            OpenPanPanel(function(onClose)
                if GetPinQuest(panTargetNode) == id and CanOpenPanQuestPanel(id, actions) then
                    return addon.OpenWorldMapQuestDetails(id, name, onClose, true, actions,
                        actions and GetPinWaypoint(panTargetNode))
                end
            end)
        end
    elseif key == panKey then
        -- The emulated mouse press can start pan before its gamepad release arrives.
        self:SetPropagateKeyboardInput(false)
        if panExitKeyDown then
            panExitKeyDown = nil
            StopMapPan(true)
        end
    else
        PanCancelUp(self, key == "PAD2")
    end
end)
panInput:SetScript("OnKeyDown", function(self, key) PanCancelDown(self, key == "ESCAPE") end)
panInput:SetScript("OnKeyUp", function(self, key) PanCancelUp(self, key == "ESCAPE") end)

local function IsQuestRow(row, list)
    if not (row and list and row:IsVisible() and IsWithin(row, list)) then return false end
    local id = row.questID
    return not (issecretvalue and issecretvalue(id)) and type(id) == "number" and id > 0
end

local function AddDungeonTooltipProgress(tooltip, dungeons)
    tooltip:AddLine(" ")
    tooltip:AddLine("Dungeon quest progress", unpack(colors.heading))
    for _, dungeon in ipairs(dungeons) do
        local done, total, inLog = addon.GetDungeonQuestProgress(dungeon)
        local progress = total == 0 and "No quests" or total and ("%d/%d done"):format(done, total) or "Unverified"
        if inLog and inLog > 0 then progress = progress .. ("  ·  %d in log"):format(inLog) end
        local color = total and done == total and colors.completed or (inLog or 0) > 0 and colors.active
            or colors.secondary
        if #dungeons == 1 then
            tooltip:AddLine(progress, unpack(color))
        else
            local secondary = colors.secondary
            tooltip:AddDoubleLine(dungeon.name, progress, secondary[1], secondary[2], secondary[3], unpack(color))
        end
    end
end

local function GetTooltipQuests(tooltip, owner)
    if tooltip.ShownAsMapIcon and tooltip._owner == owner and owner.miniMapIcon == false
        and owner.data and owner.data == tooltip._showData then
        local ids, seen = {}, {}
        local function Add(id)
            if IsMapValue(id, "number") and id > 0 and not seen[id] then
                ids[#ids + 1], seen[id] = id, true
            end
        end
        local hovered = owner.data.QuestData and owner.data.Id
        if not IsMapValue(hovered, "number") then hovered = nil end
        Add(hovered)
        for id in pairs(tooltip.questOrder or {}) do Add(id) end
        for _, giver in pairs(tooltip.npcAndObjectOrder or {}) do
            for _, quest in pairs(giver) do Add(quest.questId) end
        end
        if #ids > 0 then
            table.sort(ids, function(a, b)
                if a == hovered then return b ~= hovered end
                if b == hovered then return false end
                return a < b
            end)
            return ids
        end
    end
    local id = GetPinQuest(owner)
    if not id and IsQuestRow(owner, GetQuestList()) then id = owner.questID end
    if id then return {id} end
end

local function HookMapTooltip(tooltip)
    local processedOwner, refreshing
    tooltip:HookScript("OnTooltipCleared", function() processedOwner = nil end)
    hooksecurefunc(tooltip, "Show", function(self)
        if refreshing or not map:IsShown() or InCombatLockdown() or self:IsForbidden()
            or not self:IsShown() or not addon.IsQuestieReady() then return end
        local owner = self:GetOwner()
        if not owner or owner == processedOwner or not IsWithin(owner, map) then return end
        processedOwner = owner
        local dungeons = GetPinDungeons(owner)
        local added
        if dungeons then
            AddDungeonTooltipProgress(self, dungeons)
            added = true
        else
            local ids = GetTooltipQuests(self, owner)
            added = ids and addon.AddQuestTooltipDetails(self, ids)
        end
        if added then
            refreshing = true
            self:Show()
            refreshing = nil
        end
    end)
end

if GameTooltip then HookMapTooltip(GameTooltip) end

local function GetMapCandidates(scroll, targetX, targetY, radiusSquared, questId, allowSkippedObjective)
    local viewLeft, viewBottom, viewWidth, viewHeight = scroll:GetRect()
    if not (viewLeft and viewBottom and viewWidth and viewHeight) or viewWidth <= 0 or viewHeight <= 0 then return end
    local viewScale = scroll:GetEffectiveScale()
    local minX, minY = viewLeft * viewScale, viewBottom * viewScale
    local maxX, maxY = minX + viewWidth * viewScale, minY + viewHeight * viewScale
    targetX, targetY = targetX or (minX + maxX) / 2, targetY or (minY + maxY) / 2
    local candidates, seen = {}, {}

    local function AddNode(node)
        if seen[node] then return end
        local x, y = node:GetCenter()
        if not (x and y) then return end
        local scale = node:GetEffectiveScale()
        x, y = x * scale, y * scale
        if x < minX or x > maxX or y < minY or y > maxY then return end
        local distance = (x - targetX) ^ 2 + (y - targetY) ^ 2
        if radiusSquared and distance > radiusSquared then return end
        local hit = false
        if not questId then
            local left, bottom, width, height = node:GetRect()
            if left and bottom and width and height then
                hit = targetX >= left * scale and targetX <= (left + width) * scale
                    and targetY >= bottom * scale and targetY <= (bottom + height) * scale
            end
        end
        seen[node] = true
        candidates[#candidates + 1] = {node = node, distance = distance, hit = hit}
    end

    local function AddQuestPins(template, useIcon)
        if not (template and map.EnumeratePinsByTemplate) then return end
        for pin in map:EnumeratePinsByTemplate(template) do
            local node = useIcon and pin.icon or pin
            if GetPinQuest(node) == questId and CanRestorePanNode(node, allowSkippedObjective) then
                AddNode(node)
            end
        end
    end

    if questId then
        AddQuestPins("QuestPinTemplate")
        AddQuestPins(questiePinTemplate, true)
    end
    if cursorNodes and (not questId or #candidates == 0) then
        local canvas = map:GetCanvas()
        -- Scan the viewport so custom overlay objects are included alongside Blizzard's pins.
        -- Copy candidates before setting focus, which runs a new scan and replaces this cache.
        for _, candidate in ipairs(cursorNodes(scroll)) do
            local node = candidate.node
            if node ~= scroll and node ~= canvas and (not questId
                or (GetPinQuest(node) == questId and CanRestorePanNode(node))) then
                AddNode(node)
            end
        end
    end
    -- A box that contains the crosshair has zero distance to the point.
    table.sort(candidates, function(a, b)
        if a.hit ~= b.hit then return a.hit end
        return a.distance < b.distance
    end)
    return candidates
end

local function SelectClosestMapNode(scroll, targetX, targetY, radiusSquared, questId)
    for _, candidate in ipairs(GetMapCandidates(scroll, targetX, targetY, radiusSquared, questId) or {}) do
        local node = candidate.node
        if ConsolePort:GetCursorNode() == node or ConsolePort:SetCursorNodeIfActive(node, true) then
            return true
        end
    end
end

local panHoverNode, panTooltipMode, nextPanPreview
local panQuestieTooltip, panLogTooltip, panGuideTooltip, panHoverKind
local function HasPanShiftTooltip(node)
    if not (node and node.miniMapIcon == false and node.data and questiePinTemplate
        and questieMapTooltip and questieMapTooltip.ShowOnTooltip and questieFrame and questieFrame.ResetHoverHighlights) then
        return
    end
    local parent = node:GetParent()
    return parent and parent.pinTemplate == questiePinTemplate and parent.icon == node
end

local function CreatePanTooltip(name)
    local tooltip = CreateFrame("GameTooltip", name, panInput, "GameTooltipTemplate")
    tooltip:SetClampedToScreen(true)
    tooltip:EnableMouse(false)
    tooltip:Hide()
    HookMapTooltip(tooltip)
    return tooltip
end

local function ShowPanQuestieTooltip(node)
    -- Questie's modifier event rebuilds the shared GameTooltip.
    panQuestieTooltip = panQuestieTooltip or CreatePanTooltip("QuestieControllerDetailsPanTooltip")
    questieMapTooltip.ShowOnTooltip(node, panQuestieTooltip)
    if panQuestieTooltip:IsShown() then panQuestieTooltip:SetAnchorType("ANCHOR_RIGHT", 8, 0) end
end

local function ShowPanQuestLogTooltip(node, id)
    local log = C_QuestLog
    local title = log and log.GetTitleForQuestID and log.GetTitleForQuestID(id)
    if not IsMapValue(title, "string") or title == "" then return end
    -- Native hover handlers own GameTooltip and may also refresh the quest pins.
    -- Use a separate tooltip so mouse hover cannot move or dismiss this one.
    panLogTooltip = panLogTooltip or CreatePanTooltip("QuestieControllerDetailsPanQuestLogTooltip")
    panLogTooltip:SetOwner(node, "ANCHOR_RIGHT", 8, 0)
    panLogTooltip:ClearLines()
    local decorated = SetQuestTitleLevelAndDifficultyColor and SetQuestTitleLevelAndDifficultyColor(id, title)
    panLogTooltip:AddLine(IsMapValue(decorated, "string") and decorated or title, unpack(colors.heading))
    local complete = log.IsComplete and log.IsComplete(id)
    local tracked = C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID and C_SuperTrack.GetSuperTrackedQuestID()
    local focused = QuestMapFrame_GetFocusedQuestID and QuestMapFrame_GetFocusedQuestID()
    local waypoint = log.GetNextWaypointText and
        ((IsMapValue(tracked, "number") and tracked == id) or (IsMapValue(focused, "number") and focused == id))
        and log.GetNextWaypointText(id)
    if IsMapValue(complete, "boolean") and complete then
        panLogTooltip:AddLine(QUEST_WATCH_QUEST_READY or "Ready for turn-in", unpack(colors.ready))
    elseif IsMapValue(waypoint, "string") and waypoint ~= "" then
        panLogTooltip:AddLine((QUEST_DASH or "- ") .. waypoint, 1, 1, 1, true)
    else
        local objectives = log.GetQuestObjectives and log.GetQuestObjectives(id)
        if IsMapValue(objectives, "table") and not (issecrettable and issecrettable(objectives)) then
            for _, objective in ipairs(objectives) do
                if IsMapValue(objective, "table") and not (issecrettable and issecrettable(objective))
                    and IsMapValue(objective.text, "string") and objective.text ~= ""
                    and IsMapValue(objective.finished, "boolean") and not objective.finished then
                    panLogTooltip:AddLine((QUEST_DASH or "- ") .. objective.text, 1, 1, 1, true)
                end
            end
        end
    end
    panLogTooltip:Show()
    return true
end

local function HidePanQuestieTooltip()
    local node = panQuestieTooltip and panQuestieTooltip._owner
    if not node then return end
    panQuestieTooltip:Hide()
    if InCombatLockdown() then return end
    -- The physical mouse may now be showing this pin's regular tooltip.
    local usingSharedTooltip = GameTooltip and not GameTooltip:IsForbidden() and GameTooltip:IsShown()
        and GameTooltip:GetOwner() == node
    if node.data and node.data == panQuestieTooltip._showData and not usingSharedTooltip then
        questieFrame.ResetHoverHighlights(node)
    end
    panQuestieTooltip._owner, panQuestieTooltip._showData, panQuestieTooltip._Rebuild = nil, nil, nil
end

local function IsPanTooltipOwner(owner, node)
    return owner and (IsWithin(owner, node) or owner == node:GetParent())
end

local function AnchorPanTooltip(node)
    -- Some map tooltips use the physical mouse as their anchor. Keep the owner
    -- so the provider can still update it, but place the tooltip by the icon.
    local tooltip = GameTooltip
    if node and tooltip and not tooltip:IsForbidden() and tooltip:IsShown() then
        local owner, anchor = tooltip:GetOwner(), tooltip:GetAnchorType()
        if IsPanTooltipOwner(owner, node)
            and type(anchor) == "string" and anchor:match("^ANCHOR_CURSOR") then
            tooltip:SetAnchorType("ANCHOR_RIGHT", 8, 0)
            tooltip:Show()
        end
    end
end

local function SetPanHover(node, mode)
    if InCombatLockdown() then
        -- Calling a pin's hover script can run arbitrary map-provider code.
        local tooltip = GameTooltip
        if panHoverKind == "questie" then
            HidePanQuestieTooltip()
        elseif panHoverKind == "questLog" then
            panLogTooltip:Hide()
        elseif panHoverKind == "guide" then
            panGuideTooltip:Hide()
        elseif panHoverNode and tooltip and not tooltip:IsForbidden()
            and IsPanTooltipOwner(tooltip:GetOwner(), panHoverNode) then
            tooltip:Hide()
        end
        panHoverNode, panTooltipMode, panHoverKind = nil, nil, nil
        return
    end
    local cursor = ConsolePortCursor
    panTooltipMode = node and mode or nil
    if node ~= panHoverNode then
        if panHoverKind == "questie" then
            HidePanQuestieTooltip()
        elseif panHoverKind == "questLog" then
            panLogTooltip:Hide()
        elseif panHoverKind == "guide" then
            panGuideTooltip:Hide()
        elseif panHoverNode and cursor and cursor.OnLeaveNode then
            cursor:OnLeaveNode(panHoverNode)
        end
        panHoverNode, panHoverKind = node, nil
        local id, _, questiePin = GetPinQuest(node)
        if HasPanShiftTooltip(node) then
            panHoverKind = "questie"
            ShowPanQuestieTooltip(node)
        elseif id and not questiePin and ShowPanQuestLogTooltip(node, id) then
            panHoverKind = "questLog"
        elseif addon.IsGuideMapPin(node) then
            panGuideTooltip = panGuideTooltip or CreatePanTooltip("QuestieControllerDetailsPanGuideTooltip")
            if addon.ShowGuideMapTooltip(node, panGuideTooltip) then panHoverKind = "guide" end
        elseif node and cursor and cursor.OnEnterNode then
            cursor:OnEnterNode(node)
        end
    end
    if panHoverKind == "questie" then
        addon.RefreshQuestieMapTooltip(node, mode == "shift", panQuestieTooltip)
    elseif not panHoverKind then
        AnchorPanTooltip(node)
    end
end

local function HidePanTarget()
    panTarget:Hide()
    if InCombatLockdown() then return end
    panTarget:ClearAllPoints()
    panTarget:SetParent(panInput)
end

local function PositionPanTarget(node, changed)
    if not node then
        if changed then HidePanTarget() end
        return
    end
    -- Put the glow in the pin's own layer stack, one level behind its art.
    local parent = node:GetParent() or map
    if panTarget:GetParent() ~= parent then
        panTarget:SetParent(parent)
        changed = true
    end
    if changed then
        panTarget:ClearAllPoints()
        panTarget:SetPoint("CENTER", node, "CENTER")
    end
    local strata, level = node:GetFrameStrata(), math.max(0, node:GetFrameLevel() - 1)
    if panTarget:GetFrameStrata() ~= strata then panTarget:SetFrameStrata(strata) end
    if panTarget:GetFrameLevel() ~= level then panTarget:SetFrameLevel(level) end
    local _, _, zoom = OpenMapAPI.GetView()
    ResizePanTargetGlow(node, zoom)
    if not panTarget:IsShown() then panTarget:Show() end
end

ClearPanPreview = function()
    SetPanHover(nil)
    HidePanTarget()
    panTargetNode, nextPanPreview = nil, nil
end

UpdatePanPreview = function(force)
    local now = GetTime()
    if not force and nextPanPreview and now < nextPanPreview then return end
    nextPanPreview = now + 0.18
    local scroll = map.ScrollContainer
    local candidates = scroll and GetMapCandidates(scroll, nil, nil, nil, panDestinationQuest, true)
    local candidate = candidates and candidates[1]
    local node = candidate and candidate.node
    local changed = panTargetNode ~= node
    if changed then
        SetPanHover(nil)
        panTargetNode = node
    elseif panHoverNode and not panHoverKind then
        AnchorPanTooltip(panHoverNode)
    end
    PositionPanTarget(node, changed)
end

TogglePanTooltip = function(mode)
    if not GetPanView() or GetOpenMenu() or GetCurrentKeyBoardFocus() then return end
    UpdatePanPreview(true)
    if mode == "shift" and not HasPanShiftTooltip(panTargetNode) then return end
    if panHoverNode and mode == panTooltipMode then
        SetPanHover(nil)
    else
        SetPanHover(panTargetNode, mode)
    end
end

OpenPanPanel = function(open)
    local request = {}
    panQuestPanel = request
    panQuestPresses = {}
    panX, panY, zoomTilt, zoomLimit = nil, nil, 0, nil
    SetPanControlsEnabled(false)
    SetPanHover(nil)

    local function ResumePan(leavingForAction)
        -- The quest panel releases its own controls as it closes.
        C_Timer.After(0, function()
            if panQuestPanel ~= request then return end
            if leavingForAction or not GetPanView() or GetOpenMenu() or GetCurrentKeyBoardFocus() then
                return StopMapPan(false)
            end
            panQuestPanel = nil
            SetPanControlsEnabled(true)
            UpdatePanPreview(true)
        end)
    end

    C_Timer.After(0, function()
        if panQuestPanel ~= request then return end
        if not GetPanView() or GetOpenMenu() or GetCurrentKeyBoardFocus()
            or not open(ResumePan) then
            ResumePan()
        end
    end)
end

local function SelectQuestPin(id, api, u, v)
    if not CanUseCursor() then return end
    local canvas, scroll = map:GetCanvas(), map.ScrollContainer
    local mapId = map:GetMapID()
    if not (canvas and scroll and mapId) then return end
    local x, y = api.MapFromWorld(mapId, u, v)
    local left, bottom, width, height = canvas:GetRect()
    if not (x and y and left) then return end
    local scale = canvas:GetEffectiveScale()
    return SelectClosestMapNode(scroll, (left + x * width) * scale, (bottom + (1 - y) * height) * scale,
        (64 * scroll:GetEffectiveScale()) ^ 2, id)
end

SelectPanExitNode = function(previous, followZone, preferred)
    if not CanUseCursor() then return end
    local scroll = map.ScrollContainer
    local selected = CanRestorePanNode(preferred) and ConsolePort:SetCursorNodeIfActive(preferred, true)
    if not selected and not (scroll and SelectClosestMapNode(scroll))
        and CanRestorePanNode(previous) then
        ConsolePort:SetCursorNodeIfActive(previous, true)
    end
    if followZone and scroll and cursorNodes then
        panFocusRequest = {mapId = map:GetMapID(), deadline = GetTime() + 2}
    end
end

local function RefreshPanExitNode()
    local request = panFocusRequest
    if not request then return end
    if GetTime() >= request.deadline or not map.ScrollContainer or not CanUseCursor()
        or not GetPanView() or GetOpenMenu() then
        panFocusRequest = nil
    elseif map:GetMapID() ~= request.mapId and SelectClosestMapNode(map.ScrollContainer) then
        -- Auto-switch can redraw the objects on the map after panning ends.
        panFocusRequest = nil
    end
end

local centeredPinRequest
function addon.CancelCenteredQuestPin()
    centeredPinRequest = nil
    panFocusRequest = nil
end

function addon.FollowCenteredQuestPin(id, api, u, v, inPan)
    if InCombatLockdown() or not (api.GetView and (inPan or api.MapFromWorld)) then return end
    local request = {}
    centeredPinRequest = request
    local lastU, lastV, lastZoom
    local stableSamples, attempts = 0, 0
    local function TrySelect()
        if centeredPinRequest ~= request then return end
        if InCombatLockdown() or not (map:IsShown() and api.IsStitched()) or GetOpenMenu()
            or (GameMenuFrame and GameMenuFrame:IsShown()) then
            addon.CancelCenteredQuestPin()
            return
        end
        local viewU, viewV, zoom = api.GetView()
        if viewU and viewV and zoom and lastU and lastV and lastZoom
            and math.abs(viewU - lastU) < 0.000001 and math.abs(viewV - lastV) < 0.000001
            and math.abs(zoom - lastZoom) < 0.0001 then
            stableSamples = stableSamples + 1
        else
            stableSamples = 0
        end
        lastU, lastV, lastZoom = viewU, viewV, zoom
        attempts = attempts + 1
        -- Let the glide and pin redraw settle before choosing the icon.
        local selected
        if stableSamples >= 2 then
            if inPan then
                if panDestinationQuest == id and not panQuestPanel then
                    UpdatePanPreview(true)
                    if panTargetNode then selected = CenterPanTarget() end
                end
            else
                selected = SelectQuestPin(id, api, u, v)
            end
        end
        if selected or attempts >= 12 then
            addon.CancelCenteredQuestPin()
        else
            C_Timer.After(0.08, TrySelect)
        end
    end
    C_Timer.After(0.20, TrySelect)
end

function addon.ShowQuestInMapPan(id, api, u, v)
    if not StartMapPan() then return end
    ClearPanPreview()
    panDestinationQuest = id
    panX, panY, panStartedMoving, zoomTilt, zoomLimit = nil, nil, nil, 0, nil
    if u and v then api.ShowWorld(u, v) end
    if not panQuestPanel then UpdatePanPreview(true) end
    if id then addon.FollowCenteredQuestPin(id, api, u, v, true) end
    return true
end

local hint = CreateFrame("Frame", nil, map, "BackdropTemplate")
hint:SetClampedToScreen(true)
hint:SetHeight(32)
addon.StyleQuestPanel(hint, 28)
local mapFooter = addon.CreatePromptFooter(hint, 14)
hint:Hide()

local function UpdatePanHints(view)
    local canMark = CanPlacePanMarker(view)
    local markerLabel = "Place marker"
    if canMark then
        local u, v, zoom = OpenMapAPI.GetView()
        if IsPanMarkerUnderReticle(view, u, v, zoom) then markerLabel = "Remove marker" end
    end
    local id, _, questiePin = GetPinQuest(panTargetNode)
    local focused = GetQuestFocusState(id, questiePin)
    local dungeon = not id and addon.IsQuestieReady() and GetPinDungeons(panTargetNode)
    local hasTarget = panTargetNode ~= nil
    local height = mapFooter:SetPrompts({
        {"PADLSTICKAXIS", "Left stick", "Pan"},
        {"PADRSTICKAXIS", "Right stick", "Zoom"},
        {panMarkerKey, "L3", markerLabel, order = 9, reserve = "Remove marker", disabled = not canMark},
        {panQuestActionsKey, "LT", "Actions", disabled = not CanOpenPanQuestPanel(id, true)},
        {panQuestFocusKey, "RB", QuestFocusLabel(focused), reserve = "Unfocus", disabled = focused == nil},
        {panQuestDetailsKey, "RT", dungeon and "Dungeon Quests" or "Details",
            reserve = "Dungeon Quests", disabled = not (dungeon or CanOpenPanQuestPanel(id))},
        {panCenterKey, "A", "Center pin", disabled = not hasTarget},
        {panTooltipKey, "X", panTooltipMode == "normal" and "Hide tooltip" or "Tooltip",
            reserve = "Hide tooltip", disabled = not hasTarget},
        {panShiftTooltipKey, "Y", panTooltipMode == "shift" and "Hide expanded" or "Expanded tooltip",
            reserve = "Expanded tooltip", disabled = not HasPanShiftTooltip(panTargetNode)},
        {"PAD2", "B", "Exit pan"},
    }, map:GetWidth(), nil, true)
    hint:SetHeight(height + 7)
end

local hintMaximized
local function UpdateHintPosition()
    local maximized = map.IsMaximized and map:IsMaximized() or false
    if hintMaximized == maximized then return end
    hintMaximized = maximized
    hint:ClearAllPoints()
    if maximized then
        -- Full screen has no room below the map, so place the strip above its bottom controls.
        hint:SetPoint("BOTTOMLEFT", map, "BOTTOMLEFT", 0, 68)
        hint:SetPoint("BOTTOMRIGHT", map, "BOTTOMRIGHT", 0, 68)
        hint:SetFrameStrata("DIALOG")
    else
        hint:SetPoint("TOPLEFT", map, "BOTTOMLEFT", 0, -6)
        hint:SetPoint("TOPRIGHT", map, "BOTTOMRIGHT", 0, -6)
        hint:SetFrameStrata(map:GetFrameStrata())
    end
    hint:SetFrameLevel(map:GetFrameLevel() + 5)
end

local function AddCursorPrompt(prompts, setting, defaultKey, fallback, label)
    local db = ConsolePort.GetData and ConsolePort:GetData()
    local key = defaultKey
    if db then key = db("Settings/" .. setting) end
    if key then prompts[#prompts + 1] = {key, key == defaultKey and fallback or key, label} end
end

local function OpenControllerMapPanel(scope, validate, open, restore)
    if InCombatLockdown() or not scope then return end
    addon.CancelCenteredQuestPin()
    C_Timer.After(0, function()
        if InCombatLockdown() or not (map:IsShown() and scope:IsVisible()) or (validate and not validate()) then return end
        local cursor = ConsolePortCursor
        local hadCursor = ConsolePort:IsCursorActive() and cursor and cursor.SetEnabled
        local function ReleaseCursor(leavingForAction)
            if ConsolePort.SetCursorObstructor then ConsolePort:SetCursorObstructor(scope, false) end
            if InCombatLockdown() then return end
            C_Timer.After(0, function()
                if not map:IsShown() or InCombatLockdown() or (GameMenuFrame and GameMenuFrame:IsShown()) then return end
                if hadCursor then cursor:SetEnabled(true) end
                restore(leavingForAction)
            end)
        end
        if open(ReleaseCursor) then
            if ConsolePort.SetCursorObstructor then ConsolePort:SetCursorObstructor(scope, true) end
            if hadCursor and ConsolePort:IsCursorActive() then cursor:SetEnabled(false) end
        end
    end)
end

local function OpenPinDungeonQuests(node)
    OpenControllerMapPanel(map, function()
        return CanUseCursor() and not GetOpenMenu() and ConsolePort:GetCursorNode() == node
    end, function(onClose)
        return addon.OpenWorldMapDungeonQuests(GetPinDungeons(node), onClose)
    end, function(leavingForAction)
        if not leavingForAction and CanUseCursor() and not GetOpenMenu() and GetPinDungeons(node) then
            ConsolePort:SetCursorNodeIfActive(node, true)
        end
    end)
end

local function UpdateHint()
    if InCombatLockdown() then return end
    UpdateHintPosition()
    local view = GetPanView()
    if view then AnchorPanButton() end
    panButton:SetShown(view ~= nil and not panQuestPanel)
    local panAvailable = not not CanUsePanShortcut()
    panShortcut:SetShown(panAvailable)
    if panQuestPanel then
        panZoneLabel:Hide()
        hint:Hide()
        return
    elseif panInput:IsShown() and view then
        UpdatePanMapInfo(view)
        UpdatePanHints(view)
        hint:Show()
        return
    end

    local prompts = {}
    if CanUseCursor() and not GetOpenMenu() then
        local node = ConsolePort:GetCursorNode()
        local pinQuest, _, questiePin = GetPinQuest(node)
        if node == panButton and CanOpenPanSettings() then
            AddCursorPrompt(prompts, "UICursorRightClick", "PAD3", "X", "Settings")
        elseif node and node.OnSpecialClick == OpenPinDungeonQuests and addon.IsQuestieReady() and GetPinDungeons(node) then
            AddCursorPrompt(prompts, "UICursorSpecial", "PAD4", "Y", "Dungeon Quests")
        elseif pinQuest or IsQuestRow(node, GetQuestList()) then
            AddCursorPrompt(prompts, "UICursorSpecial", "PAD4", "Y", "Details")
            if not pinQuest or (CanOpenPinQuestActions(pinQuest, node)
                and ConsolePortInputHandler and ConsolePortCursor and ConsolePortCursor.SetClickButtonsForNode) then
                AddCursorPrompt(prompts, "UICursorRightClick", "PAD3", "X", pinQuest and "Actions" or "Quest menu")
            end
            local focused = GetQuestFocusState(pinQuest, questiePin)
            if focused ~= nil and ConsolePortInputHandler and ConsolePortCursor and ConsolePortCursor.SetClickButtonsForNode then
                AddCursorPrompt(prompts, "UICursorLeftClick", "PAD1", "A", QuestFocusLabel(focused))
            end
        end
    end
    if panAvailable then prompts[#prompts + 1] = {panKey, "R3", "Pan mode"} end
    if #prompts > 0 then hint:SetHeight(mapFooter:SetPrompts(prompts, map:GetWidth()) + 7) end
    hint:SetShown(#prompts > 0)
end

local hintElapsed = 0
map:HookScript("OnUpdate", function(_, elapsed)
    if InCombatLockdown() then
        emulatedStickDown = nil
        return
    end
    CheckEmulatedPanShortcut()
    hintElapsed = hintElapsed + elapsed
    if hintElapsed < 0.1 then return end
    hintElapsed = 0
    RefreshPanExitNode()
    UpdateHint()
end)
map:HookScript("OnShow", UpdateHint)
map:HookScript("OnHide", function()
    StopMapPan(false)
    panButton:Hide()
    panShortcut:Hide()
    hint:Hide()
    addon.CancelCenteredQuestPin()
end)

local function RestoreQuestCursor(list, questId)
    if not (list and questId) then return end
    C_Timer.After(0, function()
        if not (CanUseCursor() and list:IsVisible() and list.titleFramePool) then return end
        if GetOpenMenu() then return end
        -- The quest log can redraw and recycle the originating button while it is hidden.
        for row in list.titleFramePool:EnumerateActive() do
            if row.questID == questId and row:IsVisible() then
                ConsolePort:SetCursorNodeIfActive(row, true)
                return
            end
        end
    end)
end

local function OpenControllerQuestDetails(list, questId, name, pin, actions)
    local scope = pin and map or list
    OpenControllerMapPanel(scope, function()
        return not pin or (CanUseCursor() and not GetOpenMenu() and ConsolePort:GetCursorNode() == pin
            and GetPinQuest(pin) == questId)
    end, function(onClose)
        return addon.OpenWorldMapQuestDetails(questId, name, onClose, pin ~= nil, actions, actions and GetPinWaypoint(pin))
    end, function()
        if pin and CanUseCursor() and not GetOpenMenu() and GetPinQuest(pin) == questId then
            ConsolePort:SetCursorNodeIfActive(pin, true)
        else
            RestoreQuestCursor(list, questId)
        end
    end)
end

local function OpenPinQuest(node, actions)
    if not CanUseCursor() or GetOpenMenu() or ConsolePort:GetCursorNode() ~= node then return end
    local id, name = GetPinQuest(node)
    if id then OpenControllerQuestDetails(GetQuestList(), id, name, node, actions) end
end

local function OpenPinDetails(node)
    OpenPinQuest(node)
end

local function OpenPinActions(_, down)
    if down == false then OpenPinQuest(ConsolePort:GetCursorNode(), true) end
end

local function FocusCursorQuest(_, down)
    if down ~= false or not CanUseCursor() or GetOpenMenu() or GetCurrentKeyBoardFocus() then return end
    local id, focused, useQuestie = GetPinFocusTarget(ConsolePort:GetCursorNode())
    if id then ToggleQuestFocus(id, focused, useQuestie) end
end

local cursor = ConsolePortCursor
local input = ConsolePortInputHandler
if cursor and cursor.Navigate then
    hooksecurefunc(cursor, "Navigate", addon.CancelCenteredQuestPin)
end
if cursor and cursor.SetClickButtonsForNode then
    hooksecurefunc(cursor, "SetClickButtonsForNode", function(self, node)
        if not CanUseCursor() then return end
        if GetPinDungeons(node) then
            if not (node.OnSpecialClick or node:GetAttribute("nodespecialclick")) then
                node.OnSpecialClick = OpenPinDungeonQuests
            end
            return
        elseif node and node.OnSpecialClick == OpenPinDungeonQuests then
            node.OnSpecialClick = nil
        end
        local id, _, questiePin = GetPinQuest(node)
        if not id then return end
        if not (node.OnSpecialClick or node:GetAttribute("nodespecialclick")) then
            node.OnSpecialClick = OpenPinDetails
        end
        if not input then return end
        local db = ConsolePort.GetData and ConsolePort:GetData()
        local left = db and db("Settings/UICursorLeftClick")
        if left and GetQuestFocusState(id, questiePin) ~= nil then
            input:SetCommand(left, self, true, "LeftButton", "QCDQuestPinFocus", FocusCursorQuest)
        end
        local right = db and db("Settings/UICursorRightClick")
        -- Questie pins deliberately let physical right-clicks pass through to the map.
        if right and CanOpenPinQuestActions(id, node) then
            input:SetCommand(right, self, true, "RightButton", "QCDQuestPinActions", OpenPinActions)
        end
    end)
end

local function OpenSelectedQuestDetails(row)
    local list = GetQuestList()
    if not CanUseCursor() or not IsQuestRow(row, list) then return end
    if GetOpenMenu() then return end
    OpenControllerQuestDetails(list, row.questID, row.info and row.info.title)
end

local function AddQuestRowShortcuts()
    if InCombatLockdown() or not map:IsShown() then return end
    local list = GetQuestList()
    if not (list and list.titleFramePool) then return end
    for row in list.titleFramePool:EnumerateActive() do
        if not (row.OnSpecialClick or row:GetAttribute("nodespecialclick")) then
            row.OnSpecialClick = OpenSelectedQuestDetails
        end
    end
end

local configuredDetails
local hookedQuestList
local function SetupQuestDetails()
    if InCombatLockdown() or not map:IsShown() then return end
    if not hookedQuestList and type(QuestLogQuests_Update) == "function" then
        hooksecurefunc("QuestLogQuests_Update", AddQuestRowShortcuts)
        hookedQuestList = true
    end
    AddQuestRowShortcuts()

    local log = GetQuestLog()
    local list = GetQuestList()
    local details = log and log.DetailsFrame
    local back = details and details.BackFrame and details.BackFrame.BackButton
    if not (list and back) or configuredDetails == details then return end
    configuredDetails = details

    -- ConsolePort binds its cancel button to the nearest ancestor's CloseButton.
    -- Use the native Back button so ConsolePort can click it through its usual secure binding.
    if not details.CloseButton then details.CloseButton = back end
    details:HookScript("OnShow", function(self)
        local node = ConsolePort:GetCursorNode()
        if not (CanUseCursor() and IsWithin(node, list)) then return end
        local questId = self.questID
        C_Timer.After(0, function()
            if CanUseCursor() and self:IsVisible() and self.questID == questId
                and not IsWithin(ConsolePort:GetCursorNode(), self) then
                ConsolePort:SetCursorNodeIfActive(back, true)
            end
        end)
    end)
    details:HookScript("OnHide", function(self)
        if CanUseCursor() and IsWithin(ConsolePort:GetCursorNode(), self) then
            RestoreQuestCursor(list, self.questID)
        end
    end)
end

map:HookScript("OnShow", SetupQuestDetails)
SetupQuestDetails()

if Menu and Menu.ModifyMenu and Menu.GetManager then
    Menu.ModifyMenu("MENU_QUEST_MAP_LOG_TITLE", function(owner, description)
        if InCombatLockdown() then return end
        local list = GetQuestList()
        if not IsQuestRow(owner, list) then return end

        local questId = owner.questID
        local name = owner.info and owner.info.title
        local waypoint = addon.GetWorldMapQuestPoint(questId)
        if addon.CanSetQuestWaypoint(waypoint) then
            description:CreateButton("Set Waypoint", function()
                if addon.SetQuestWaypoint(waypoint, name) then RestoreQuestCursor(list, questId) end
            end)
        end
        description:CreateButton("Quest Details (Journal)", function()
            OpenControllerQuestDetails(list, questId, name)
        end)
        AddMapMenuCancel(description, function() RestoreQuestCursor(list, questId) end)
    end)
end

panInput:RegisterEvent("PLAYER_REGEN_DISABLED")
panInput:RegisterEvent("PLAYER_REGEN_ENABLED")
panInput:RegisterEvent("PLAYER_LOGOUT")
panInput:RegisterEvent("USER_WAYPOINT_UPDATED")
panInput:SetScript("OnEvent", function(_, event)
    if event == "USER_WAYPOINT_UPDATED" then
        ClearTomTomAfterMapPinRemoved()
        return
    elseif event == "PLAYER_REGEN_ENABLED" then
        if InCombatLockdown() then return end
        ClearTomTomAfterMapPinRemoved()
        HidePanQuestieTooltip()
        if panTarget:GetParent() ~= panInput then HidePanTarget() end
        UpdatePanButton()
        for frame, cancel in pairs(deferredMenuResets) do
            if frame.OnCancelClick == cancel then frame.OnCancelClick = nil end
            deferredMenuResets[frame] = nil
        end
        if map:IsShown() then
            SetupQuestDetails()
            UpdateHint()
        end
        return
    end
    StopMapPan(false)
    panShortcut:Hide()
    panButton:Hide()
    hint:Hide()
    addon.CancelCenteredQuestPin()
end)
