local addonName, addon = ...
local map = WorldMapFrame
local cursorAPI = ConsolePort and ConsolePort.GetCursorNode and ConsolePort.SetCursorNodeIfActive
    and ConsolePort.IsCursorActive and ConsolePort
if not map then return end
local readouts = addon.MapReadouts
local colors = addon.JournalColors
local journalTitles = addon.JournalTitles
local QuestieIcons = {}
local questiePinTemplate
-- No public API exposes the pins under our crosshair. Discover each optional
-- capability once. A blocked field must not disable the native map controls.
do
    local ok, pins = pcall(function()
        if QuestieLoader then return QuestieLoader:ImportModule("HBDPins") end
    end)
    local function ReadField(key, kind)
        local readable, value = pcall(function() return pins[key] end)
        if readable and not (issecretvalue and issecretvalue(value)) and type(value) == kind then return value end
    end
    if ok and not (issecretvalue and issecretvalue(pins)) and type(pins) == "table"
        and not (issecrettable and issecrettable(pins)) then
        local template = ReadField("worldmapPinTemplate", "string")
        if template and template ~= "" then
            questiePinTemplate = template
            if addon.InitializeObjectiveFilter then addon.InitializeObjectiveFilter(template) end
        end
        QuestieIcons.placed = ReadField("EnumerateWorldMapIcons", "function")
        QuestieIcons.registered = ReadField("EnumerateRegisteredWorldMapIcons", "function")
        if not QuestieIcons.registered then QuestieIcons.legacy = ReadField("worldmapPins", "table") end
        -- The index must hook the original module. The restricted loader
        -- offers only the iterators, so it must always use the live scan.
        if QuestieIcons.placed and QuestieIcons.registered then
            QuestieIcons.indexSource = pins
            QuestieIcons.scanViewport = not ReadField("AddWorldMapIconMap", "function")
        end
    end
end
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
    return cursorAPI and not InCombatLockdown() and map:IsShown() and cursorAPI:IsCursorActive()
        and not (GameMenuFrame and GameMenuFrame:IsShown())
end

if cursorAPI and EventRegistry then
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

local padPan
local padQuest = {}

function padQuest:Clear()
    self.id, self.point, self.offer = nil, nil, nil
    if self.marker then self.marker:Hide() end
end

function QuestieIcons.LiveIndex()
    local read, icons = QuestieIcons.placed
    if padPan then read, icons = QuestieIcons.registered, QuestieIcons.legacy end
    if read then
        -- The iterator's state is Questie's live, read-only index.
        local ok, _, index = pcall(read)
        if not ok then return end
        icons = index
    end
    if not (issecretvalue and issecretvalue(icons)) and type(icons) == "table"
        and not (issecrettable and issecrettable(icons)) then return icons end
end

function QuestieIcons.IsVisible(icon)
    if not (icon and icon.miniMapIcon == false and icon.data and not icon.hidden and icon:IsVisible()) then return false end
    -- Questie can fade the texture out without hiding the button.
    return not icon.texture or select(4, icon.texture:GetVertexColor()) ~= 0
end

function QuestieIcons.IsMapIcon(icon, index)
    if not QuestieIcons.IsVisible(icon) then return false end
    if padPan or not questiePinTemplate then
        if index == nil then index = QuestieIcons.LiveIndex() end
        -- Only accept actual entries in the index, never proxy defaults.
        local entry = index and rawget(index, icon)
        if (issecretvalue and issecretvalue(entry)) or not entry then return false end
        return (padPan or entry == icon:GetParent()) and IsWithin(icon, map)
    end
    local parent = icon:GetParent()
    return questiePinTemplate and parent and parent.pinTemplate == questiePinTemplate and parent:GetMap() == map
        and (parent.icon == icon or QuestieIcons.placed ~= nil)
end

local function VisitQuestieIcons(visit)
    if padPan then
        -- OpenMap detaches these buttons from the Blizzard canvas while its pad view is up.
        local icons = QuestieIcons.LiveIndex()
        if not icons then return end
        for icon in pairs(icons) do
            if QuestieIcons.IsVisible(icon) and IsWithin(icon, map) then visit(icon) end
        end
    elseif QuestieIcons.placed then
        -- Questie 12.21 shares one canvas-sized pin among all placed icons.
        for icon in QuestieIcons.placed() do
            if QuestieIcons.IsVisible(icon) then visit(icon) end
        end
    elseif questiePinTemplate and map.EnumeratePinsByTemplate then
        for pin in map:EnumeratePinsByTemplate(questiePinTemplate) do
            if QuestieIcons.IsVisible(pin.icon) then visit(pin.icon) end
        end
    end
end

function QuestieIcons.ForEach(visit)
    -- Either creating or advancing a restricted iterator can fail. Protect
    -- the traversal once, not every icon, and retry on the next live scan.
    pcall(VisitQuestieIcons, visit)
end

local function GetOpenMapQuestPinKind(pin)
    if not (OpenMapAPI and pin.data) then return end
    if pin.questMark then return "log" end
    if not (pin.u and pin.v) then return end
    -- Available quests have no questMark. Other OpenMap layers also use numeric IDs.
    local stitch = OpenMap and OpenMap.MapStitch
    local offers = stitch and stitch.GetPinSet and stitch.GetPinSet("questoffers")
    if offers and offers.frame and IsWithin(pin, offers.frame) then return "offer" end
end

local function GetPinQuest(node)
    if not node or not node:IsVisible() then return end
    if node == padQuest.marker and padQuest.id then
        return padQuest.id, nil, nil, node, nil, padQuest.offer
    end
    local pin = node
    while pin and pin ~= map do
        local id, name, questiePin, openMapKind, nativeOffer
        if pin.pinTemplate == "QuestPinTemplate" and pin.GetQuestID and pin:GetMap() == map then
            id = pin:GetQuestID()
        elseif (pin.pinTemplate == "QuestOfferPinTemplate" or pin.pinTemplate == "StorylineQuestPinTemplate")
            and pin:GetMap() == map then
            id, nativeOffer = pin.questID, true
        elseif questiePinTemplate and pin.pinTemplate == questiePinTemplate then
            -- Only the older per-icon wrapper identifies a quest on its own.
            if pin == node and pin.icon then return GetPinQuest(pin.icon) end
            return
        elseif QuestieIcons.IsMapIcon(pin) then
            local quest = pin.data.QuestData
            if quest then id, name, questiePin = pin.data.Id, quest.name, true end
        else
            openMapKind = GetOpenMapQuestPinKind(pin)
            if openMapKind and IsWithin(pin, map) then id, name = pin.data.id, pin.data.name end
        end
        if issecretvalue and issecretvalue(id) then return end
        if type(id) == "number" and id > 0 then return id, name, questiePin, pin, openMapKind, nativeOffer end
        pin = pin:GetParent()
    end
end

local function GetPinDungeons(node)
    if not (OpenMapAPI and node and node:IsVisible() and map.ScrollContainer) then return end
    local pin = node
    while pin and pin ~= map.ScrollContainer and pin ~= map do
        if pin.instances and pin.OnClick and IsWithin(pin, padPan and map or map.ScrollContainer) then
            return addon.GetDungeonEntranceChoices(pin.instances)
        end
        pin = pin:GetParent()
    end
end

local function GetQuestFocusState(id, nativeOnly)
    if (issecretvalue and issecretvalue(id)) or type(id) ~= "number" or id <= 0 or id % 1 ~= 0
        or not (C_QuestLog and C_QuestLog.IsOnQuest) then return end
    local ok, active = pcall(C_QuestLog.IsOnQuest, id)
    if not ok or (issecretvalue and issecretvalue(active)) or active ~= true then return end
    local questieFocused
    if not nativeOnly and addon.GetQuestieFocusState and addon.ToggleQuestieFocus then
        questieFocused = addon.GetQuestieFocusState(id)
        if questieFocused then return true, true end
    end
    local superTracking = C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID and C_SuperTrack.SetSuperTrackedQuestID
    if superTracking then
        local readable, focusedId = pcall(C_SuperTrack.GetSuperTrackedQuestID)
        if not readable or (issecretvalue and issecretvalue(focusedId)) then return end
        if focusedId ~= nil and (type(focusedId) ~= "number" or focusedId < 0 or focusedId % 1 ~= 0) then return end
        if focusedId == id then return true end
    end
    if questieFocused == false then return false, true end
    if superTracking then return false end
end

local function ToggleQuestFocus(id, focused, useQuestie)
    if focused == nil or InCombatLockdown() then return end
    addon.CancelCenteredQuestPin()
    if useQuestie then return addon.ToggleQuestieFocus(id, focused) end
    local current, questie = GetQuestFocusState(id)
    if current ~= focused or questie or InCombatLockdown() then return end
    -- Match the quest pin's focus without running its native mouse or quest-log handlers.
    local ok, result = pcall(C_SuperTrack.SetSuperTrackedQuestID, focused and 0 or id)
    if not ok or (issecretvalue and issecretvalue(result)) or result == false
        or GetQuestFocusState(id, true) ~= (not focused) then return end
    if addon.CancelPendingAutoFocus then addon.CancelPendingAutoFocus() end
    if focused or InCombatLockdown() or not (C_QuestLog.AddQuestWatch and C_QuestLog.GetQuestWatchType) then return end
    -- Watch only after Blizzard confirms the new target. Watch callbacks
    -- may change focus again, and must not be overwritten by this action.
    local readable, watch = pcall(C_QuestLog.GetQuestWatchType, id)
    if readable and not (issecretvalue and issecretvalue(watch)) and watch == nil
        and GetQuestFocusState(id, true) and not InCombatLockdown() then
        pcall(C_QuestLog.AddQuestWatch, id)
    end
end

local function QuestFocusLabel(focused)
    return focused and "Unfocus" or "Focus"
end

local panInput = addon.CreateFrame("Frame", "MapPanInput", map)
panInput:SetFrameStrata("DIALOG")
panInput:Hide()

function addon.IsMapPanning()
    return panInput:IsShown()
end

local panMedia = "Interface\\AddOns\\" .. addonName .. "\\Media\\"
local panTarget = addon.CreateFrame("Frame", "MapPanTarget", panInput)
local targetGlow = panTarget:CreateTexture(nil, "BACKGROUND")
targetGlow:SetAllPoints()
targetGlow:SetTexture(panMedia .. "PanTargetGlow.tga")
panTarget:Hide()

local panCrosshair = addon.CreateFrame("Frame", "MapPanReticle", panInput)
panCrosshair:SetFrameStrata("FULLSCREEN_DIALOG")
panCrosshair:SetSize(32, 32)
panCrosshair:SetPoint("CENTER", map.ScrollContainer or map, "CENTER")
local reticle = panCrosshair:CreateTexture(nil, "ARTWORK")
reticle:SetAllPoints()
reticle:SetTexture(panMedia .. "PanReticle.tga")

local coordinateCanvas, coordinateInset = map.ScrollContainer or map, 44
local panZoneLabel = readouts.CreateBanner(map, panMedia .. "PanReticle.tga")
local playerCoordinates, diamondCoordinates = panZoneLabel.player, panZoneLabel.cursor

local function IsMapValue(value, expectedType)
    return not (issecretvalue and issecretvalue(value)) and type(value) == expectedType
end

local function IsNormalizedMapPoint(mapX, mapY)
    return IsMapValue(mapX, "number") and IsMapValue(mapY, "number")
        and mapX >= 0 and mapX <= 1 and mapY >= 0 and mapY <= 1
end

local function GetPanPlayerPosition()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return end
    local mapID = C_Map.GetBestMapForUnit("player")
    if not IsMapValue(mapID, "number") then return end
    local playerPosition = C_Map.GetPlayerMapPosition(mapID, "player")
    if (issecretvalue and issecretvalue(playerPosition)) or not playerPosition then return end
    local mapX, mapY = playerPosition:GetXY()
    if IsNormalizedMapPoint(mapX, mapY) then
        return mapID, mapX, mapY
    end
end

local function WriteCoordinates(field, mapX, mapY)
    local values = "--"
    if IsNormalizedMapPoint(mapX, mapY) then
        values = ("%.1f, %.1f"):format(mapX * 100, mapY * 100)
    end
    if field.values:GetText() ~= values then field.values:SetText(values) end
end

local function ZoneTitle(view, mapID, mapX, mapY)
    if not IsMapValue(mapID, "number") then return end
    if view and view.PlaceLabel then
        -- Use the same whole-zone label and level range in cursor and pan modes.
        local ok, zoneText = pcall(view.PlaceLabel, mapID, mapX, mapY, true)
        if ok and IsMapValue(zoneText, "string") and zoneText ~= "" then return zoneText end
    end
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
    if IsMapValue(info, "table") and IsMapValue(info.name, "string") then return info.name end
end

local function ReadPanZone(view, worldX, worldY)
    local mapID = worldX and worldY and OpenMapAPI.MapAt and OpenMapAPI.MapAt(worldX, worldY)
    local mapX, mapY
    if IsMapValue(mapID, "number") and OpenMapAPI.MapFromWorld then
        mapX, mapY = OpenMapAPI.MapFromWorld(mapID, worldX, worldY)
    end
    return {x = mapX, y = mapY, title = ZoneTitle(view, mapID, mapX, mapY), mapID = mapID}
end

local function GetPanPosition()
    if padPan then return padPan.x, padPan.y, padPan.zoom end
    return OpenMapAPI.GetView()
end

local LayoutMapHeader
local function ShowZone(title, mapID)
    local zone = readouts.Visible("mapZoneText") and IsMapValue(title, "string") and title ~= ""
    local name, summary = panZoneLabel.title, panZoneLabel.summary
    local counts = readouts.Visible("mapQuestCounts") and IsMapValue(mapID, "number") and addon.GetZoneQuestText(mapID, true)
    if zone and name:GetText() ~= title then name:SetText(title) end
    if counts and summary:GetText() ~= counts then summary:SetText(counts) end
    name:SetShown(zone)
    summary:SetShown(not not counts)
    local showZone = zone or summary:IsShown()
    readouts.SuppressZoneHover(map, showZone)
    panZoneLabel:SetShown(showZone or playerCoordinates:IsShown() or diamondCoordinates:IsShown())
    LayoutMapHeader()
end

local panZoneInfo
local function UpdatePanMapInfo(view)
    local worldX, worldY = GetPanPosition()
    worldX, worldY = IsMapValue(worldX, "number") and worldX or nil, IsMapValue(worldY, "number") and worldY or nil
    local now = GetTime()
    local freshZone
    if not panZoneInfo or panZoneInfo.view ~= view or panZoneInfo.worldX ~= worldX or panZoneInfo.worldY ~= worldY
        or now >= panZoneInfo.retryAt then
        panZoneInfo = ReadPanZone(view, worldX, worldY)
        panZoneInfo.view, panZoneInfo.worldX, panZoneInfo.worldY = view, worldX, worldY
        panZoneInfo.retryAt = now + 0.8
        freshZone = panZoneInfo
    end
    local cursor = readouts.Visible("cursorMapCoords")
    diamondCoordinates:SetShown(cursor)
    if cursor then WriteCoordinates(diamondCoordinates, panZoneInfo.x, panZoneInfo.y) end
    ShowZone(panZoneInfo.title, panZoneInfo.mapID)
    -- The host map can change while stationary. Only share this refresh's lookup.
    return freshZone
end

local panShortcut = addon.CreateFrame("Frame", "MapPanShortcut", map)
panShortcut:SetFrameStrata("DIALOG")
panShortcut:Hide()
local mapBackKey = "PAD2"
local questDetailsKey = "PAD1"
local questActionsKey = "PADRSHOULDER"
local questFocusKey = "PAD3"
local questRowMenuKey = "PADLSHOULDER"
local panKey = "PADRSTICK"
local panCenterKey = "PAD4"
local panMarkerKey = "PADLSTICK"
local panClearKey = "PADLSHOULDER"
local panTooltipKey = "PADLTRIGGER"
local panExpandedTooltipKey = "PADRTRIGGER"
local panQuestKeys = {[questFocusKey] = true, [questActionsKey] = true, [questDetailsKey] = true}
local panButtonDown, panEnteredOnPress

local panButton = addon.CreateFrame("Button", "MapPanButton", map)
panButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
panButton:SetSize(32, 32)
panButton:SetFrameStrata("HIGH")
panButton:SetFrameLevel(map:GetFrameLevel() + 5)
local panButtonBackground = panButton:CreateTexture(nil, "BACKGROUND")
panButtonBackground:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
panButtonBackground:SetPoint("TOPLEFT", 2, -4)
panButtonBackground:SetSize(25, 25)
local panButtonIcon = panButton:CreateTexture(nil, "ARTWORK")
panButtonIcon:SetTexture(C_AddOns.GetAddOnMetadata(addonName, "IconTexture"))
panButtonIcon:SetPoint("CENTER", panButtonBackground, "CENTER")
panButtonIcon:SetSize(22, 22)
addon.SnapJournalTexture(panButtonIcon)
local panButtonBorder = panButton:CreateTexture(nil, "OVERLAY", nil, 1)
panButtonBorder:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
panButtonBorder:SetPoint("TOPLEFT")
panButtonBorder:SetSize(54, 54)
panButton:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
panButton:Hide()

-- Forever stacks 32px buttons directly on the map, anchored to its canvas.
-- Cache candidates across hint updates, including buttons currently hidden.
local panButtonPeers, occupiedSlots = {}, {}
local function ButtonSize(size)
    return IsMapValue(size, "number") and math.abs(size - 32) < 0.5
end

local function IsMapButton(child)
    return IsMapValue(child, "table") and child ~= panButton and not (issecrettable and issecrettable(child))
        and not child:IsForbidden() and child:IsObjectType("Button")
end

local function MapButtonSlot(button, canvas)
    if button:IsForbidden() or not button:IsShown() or button:GetParent() ~= map
        or not ButtonSize(button:GetWidth()) or not ButtonSize(button:GetHeight()) then return end
    local point, relative, corner, x, y = button:GetPoint(1)
    if point == "TOPLEFT" and relative == canvas and corner == "TOPLEFT"
        and IsMapValue(x, "number") and math.abs(x - 3) < 0.5 and IsMapValue(y, "number") then
        local slot = math.floor(y / 32 + 0.5) * 32
        if math.abs(y - slot) < 0.5 then return slot end
    end
end

local function AnchorPanButton()
    local canvas = (map.GetCanvasContainer and map:GetCanvasContainer()) or map.ScrollContainer or map
    local count = map.GetNumChildren and map:GetNumChildren()
    if count ~= panButtonPeers.count then
        panButtonPeers = {count = count, anchor = panButtonPeers.anchor, y = panButtonPeers.y}
        for _, child in ipairs({map:GetChildren()}) do
            local ok, eligible = pcall(IsMapButton, child)
            if ok and eligible then panButtonPeers[#panButtonPeers + 1] = child end
        end
    end
    for slot in pairs(occupiedSlots) do occupiedSlots[slot] = nil end
    for _, button in ipairs(panButtonPeers) do
        local ok, y = pcall(MapButtonSlot, button, canvas)
        if ok and y then occupiedSlots[y] = true end
    end
    local y = -32
    while occupiedSlots[y] do y = y - 32 end
    if panButtonPeers.anchor == canvas and panButtonPeers.y == y then return end
    panButtonPeers.anchor, panButtonPeers.y = canvas, y
    panButton:ClearAllPoints()
    panButton:SetPoint("TOPLEFT", canvas, "TOPLEFT", 3, y)
end

local function CanOpenPanSettings()
    return addon.PopulateMapSettingsMenu and Menu and Menu.GetManager and Menu.PopulateDescription
        and MenuUtil and MenuUtil.CreateRootMenuDescription and MenuVariants and MenuVariants.GetDefaultContextMenuMixin
        and CreateAnchor and MenuResponse
end

function panInput:UsesNativePad()
    return not ConsolePort and not cursorAPI and map.IsCanvasGamepadFocus
        and InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled()
end

function panInput:HasPadCanvasFocus()
    -- Select leaves Blizzard's currentFocus on MAP_FOCUS for the next visit.
    -- EndFocus and ClearBindings release the window and canvas independently.
    return map:IsCanvasGamepadFocus() and map.isFocused ~= false
        and not (map.ScrollContainer and map.ScrollContainer.gamepadCursorLinesActive == false)
end

function panInput:HasPadFilter()
    local filter = map.WorldMapTrackingOptionsButton
    return self:UsesNativePad() and filter and filter.IsMenuOpen and filter:IsMenuOpen()
        and addon.GetOpenMapDisplay(OpenMapAPI) == "pad"
end

-- OpenMap keeps drawing its copy of SoftCursor while menus own focus.
-- Follow the lifetime of the controller canvas, independent of pan input.
function panInput:UpdatePadPointer(reset)
    local canvas = not reset and self:UsesNativePad() and OpenMapAPI and OpenMapAPI.GetPadMap
        and addon.GetOpenMapDisplay(OpenMapAPI) == "pad" and OpenMapAPI.GetPadMap() or nil
    if canvas ~= self.padPointerCanvas then
        self.padPointerCanvas = canvas
        readouts.SuppressPadPointer(map, canvas ~= nil)
    end
end

local function ShowPanButtonTooltip(self)
    if InCombatLockdown() or not GameTooltip or GameTooltip:IsForbidden() then return end
    local active = panInput:IsShown()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine("Map panning")
    if not (panInput:UsesNativePad() and addon.GetOpenMapDisplay(OpenMapAPI) == "pad") then
        GameTooltip:AddLine(addon.ControlPrompt(panKey, "R3", active and "Exit pan" or "Pan mode"), 1, 1, 1)
    end
    if CanOpenPanSettings() then GameTooltip:AddLine("Right-click for " .. journalTitles.settings, 1, 1, 1) end
    GameTooltip:Show()
end

local function HidePanButtonTooltip(self)
    if GameTooltip and not GameTooltip:IsForbidden() and GameTooltip:GetOwner() == self then GameTooltip:Hide() end
end

local function UpdatePanButton()
    if panInput:IsShown() then
        panButtonBorder:SetVertexColor(0.55, 0.87, 1)
    else
        panButtonBorder:SetVertexColor(1, 1, 1)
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
    if InCombatLockdown() or not map:IsShown() or not (OpenMap and OpenMap.GetModule and OpenMapAPI)
        or (GameMenuFrame and GameMenuFrame:IsShown()) then return end
    local display = addon.GetOpenMapDisplay(OpenMapAPI)
    if display ~= "stitched" and (cursorAPI or display ~= "pad") then return end
    local view = OpenMap:GetModule("worldmap")
    if not (view and view.ShowNow and view.ViewHalfExtents) or (view.DungeonViewShown and view.DungeonViewShown())
        or (not cursorAPI and view.MenuShown and view.MenuShown()) then return end
    if display == "pad" and view.ViewNow then return view, display end
    if display == "stitched" and view.PanTo and OpenMapAPI.GetView then return view, display end
end

local function IsWaypointPoint(mapID, mapX, mapY)
    return IsMapValue(mapID, "number") and mapID > 0
        and IsNormalizedMapPoint(mapX, mapY)
end

local function GetOpenMapPinWaypoint(pin)
    local mapID = pin.data.map
    if OpenMapAPI.MapFromWorld and mapID and pin.u and pin.v then
        local x, y = OpenMapAPI.MapFromWorld(mapID, pin.u, pin.v)
        if IsWaypointPoint(mapID, x, y) then return {mapID = mapID, x = x, y = y} end
    end
end

local function GetPinWaypoint(node)
    if node and node == padQuest.marker then return padQuest.point end
    local _, _, questiePin, pin, openMapKind = GetPinQuest(node)
    if not pin then return end
    local mapID, mapX, mapY
    local api = OpenMapAPI
    if questiePin then
        mapID = pin.UiMapID
        if IsMapValue(pin.x, "number") and IsMapValue(pin.y, "number") then mapX, mapY = pin.x / 100, pin.y / 100 end
    elseif openMapKind then
        return GetOpenMapPinWaypoint(pin)
    elseif pin.GetPosition then
        mapID = map:GetMapID()
        mapX, mapY = pin:GetPosition()
        -- Pins on the continent canvas can be navigated to using their own zone coordinates.
        if IsWaypointPoint(mapID, mapX, mapY) and addon.GetOpenMapDisplay(api) == "stitched"
            and api.WorldFromMap and api.MapAt and api.MapFromWorld then
            local worldX, worldY = api.WorldFromMap(mapID, mapX, mapY)
            local zone = worldX and worldY and api.MapAt(worldX, worldY)
            if zone and zone ~= mapID and zone ~= (OpenMap and OpenMap.MapStitch and OpenMap.MapStitch.WORLD) then
                local zoneX, zoneY = api.MapFromWorld(zone, worldX, worldY)
                if IsWaypointPoint(zone, zoneX, zoneY) then mapID, mapX, mapY = zone, zoneX, zoneY end
            end
        end
    end
    if IsWaypointPoint(mapID, mapX, mapY) then return {mapID = mapID, x = mapX, y = mapY} end
end

local function CanOpenPinQuestPanel(id)
    return id and addon.IsQuestieReady() and addon.OpenWorldMapQuestDetails
end

local function SameQuestLocation(x, y, otherX, otherY)
    return IsMapValue(x, "number") and IsMapValue(y, "number")
        and IsMapValue(otherX, "number") and IsMapValue(otherY, "number")
        and math.abs(x - otherX) <= 0.0001 and math.abs(y - otherY) <= 0.0001
end

local function GetQuestsAtOffer(node, id, name, waypoint)
    local _, _, questiePin, pin, openMapKind, nativeOffer = GetPinQuest(node)
    if not pin then return end
    local quests, seen = {}, {}
    local function Add(questID, questName, point)
        if not IsMapValue(questID, "number") or questID <= 0 or seen[questID] then return end
        seen[questID] = true
        quests[#quests + 1] = {id = questID, text = questName, waypoint = point or waypoint, fromPin = true}
    end
    Add(id, name, waypoint)
    if questiePin and pin.data.Type == "available" and waypoint then
        QuestieIcons.ForEach(function(icon)
            local info = icon.data
            if info.Type == "available" and info.QuestData and icon.UiMapID == waypoint.mapID then
                local point = GetPinWaypoint(icon)
                if point and SameQuestLocation(point.x, point.y, waypoint.x, waypoint.y) then
                    Add(info.Id, info.QuestData.name, point)
                end
            end
        end)
    elseif openMapKind == "offer" then
        local set = OpenMap.MapStitch.GetPinSet("questoffers")
        for _, candidate in ipairs(set and set.pins or {}) do
            local info = candidate.data
            -- Declutter can hide the other offers at this exact location.
            if info and info.map == pin.data.map and (candidate:IsVisible()
                or candidate.omClut and candidate:GetParent():IsVisible())
                and SameQuestLocation(candidate.u, candidate.v, pin.u, pin.v) then
                Add(info.id, info.name, GetOpenMapPinWaypoint(candidate))
            end
        end
    elseif nativeOffer and pin.GetPosition and C_QuestLine and C_QuestLine.GetAvailableQuestLines then
        local x, y = pin:GetPosition()
        local sameFloor = Enum and Enum.QuestLineFloorLocation and Enum.QuestLineFloorLocation.Same or 2
        local lines = C_QuestLine.GetAvailableQuestLines(map:GetMapID())
        if IsMapValue(lines, "table") and not (issecrettable and issecrettable(lines)) then
            for _, line in ipairs(lines) do
                if not line.isHidden and not line.inProgress and (not line.floorLocation or line.floorLocation == sameFloor)
                    and SameQuestLocation(line.x, line.y, x, y) then
                    Add(line.questID, line.questName)
                end
            end
        end
    end
    return #quests > 1 and quests or nil
end

local function OpenPinQuestPanel(node, id, name, onClose, actions)
    local waypoint = GetPinWaypoint(node)
    local quests = addon.OpenWorldMapQuestChoices and GetQuestsAtOffer(node, id, name, waypoint)
    if quests then return addon.OpenWorldMapQuestChoices(quests, onClose, actions) end
    return addon.OpenWorldMapQuestDetails(id, name, onClose, true, actions, waypoint)
end

local function IsPanMarkerUnderReticle(view, worldX, worldY, zoom, marker)
    local scroll = map.ScrollContainer
    if not (scroll and zoom and OpenMapAPI.WorldFromMap) then return false end
    local markerWorldX, markerWorldY = OpenMapAPI.WorldFromMap(marker.mapID, marker.x, marker.y)
    if not (markerWorldX and markerWorldY) then return false end
    local halfWidth, halfHeight = view.ViewHalfExtents(zoom)
    local width, height = scroll:GetWidth(), scroll:GetHeight()
    if halfWidth <= 0 or halfHeight <= 0 or width <= 0 or height <= 0 then return false end
    -- Compare in viewport units so the hit area follows the drawn marker at any zoom.
    local offsetX = (markerWorldX - worldX) * width / (2 * halfWidth)
    local offsetY = (markerWorldY - worldY) * height / (2 * halfHeight)
    local radius = 14 * (view.db and view.db.iconScale or 1)
    return offsetX * offsetX + offsetY * offsetY <= radius * radius
end

local function GetPanMarkerAction(view, freshZone)
    if not (view and OpenMapAPI.MapAt and OpenMapAPI.MapFromWorld) then return end
    local worldX, worldY, zoom = GetPanPosition()
    if not (IsMapValue(worldX, "number") and IsMapValue(worldY, "number")) then return end
    local marker = addon.GetQuestWaypoint()
    if marker and IsPanMarkerUnderReticle(view, worldX, worldY, zoom, marker) then return marker, true end
    if freshZone and (freshZone.worldX ~= worldX or freshZone.worldY ~= worldY) then freshZone = nil end
    local point = freshZone or {mapID = OpenMapAPI.MapAt(worldX, worldY)}
    local worldMapID = OpenMap.MapStitch and OpenMap.MapStitch.WORLD
    if not IsMapValue(point.mapID, "number") or point.mapID == worldMapID then return end
    if not freshZone then point.x, point.y = OpenMapAPI.MapFromWorld(point.mapID, worldX, worldY) end
    if addon.CanSetQuestWaypoint(point) then return point end
end

local function TogglePanMarker()
    if GetOpenMenu() or GetCurrentKeyBoardFocus() then return end
    local view = GetPanView()
    local point, remove = GetPanMarkerAction(view)
    if remove then
        addon.ClearQuestWaypoint()
    elseif point then
        local zone = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(point.mapID)
        addon.SetQuestWaypoint(point, IsMapValue(zone, "table") and zone.name or "Map marker")
    end
end

local panCursor, panNode, panStickX, panStickY
local panHadCursor, restoreFreeCursor
local panSettings, panStartedMoving
local SelectPanExitNode, panFocusRequest, UpdatePanPreview, ClearPanPreview, TogglePanTooltip, OpenPanPanel
local panTargetNode
local panDestinationQuest
local panQuestPresses = {}
local clearHold
local panQuestPanel
local zoomTilt, zoomLimit = 0, nil
local zoomRate = 1.8
local closePanSettings
local panHover, nextPanPreview, lastPanScan
local panQuestieTooltip, panLogTooltip
local centeredPinRequest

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
    local nodeCenterX, nodeCenterY = node:GetCenter()
    local left, bottom, width, height = scroll:GetRect()
    if not (nodeCenterX and nodeCenterY and left and bottom and width and height) then return false end
    local scale = node:GetEffectiveScale() / scroll:GetEffectiveScale()
    nodeCenterX, nodeCenterY = nodeCenterX * scale, nodeCenterY * scale
    return nodeCenterX >= left and nodeCenterX <= left + width and nodeCenterY >= bottom and nodeCenterY <= bottom + height
end

local function BeginPanMovement(view, worldX, worldY, zoom)
    if panStartedMoving then return end
    -- Cancel any outstanding glide and let OpenMap know the view was moved.
    view.ShowNow(worldX, worldY, zoom)
    panStartedMoving = true
end

local function CenterPanOnNode(view, node, instant)
    local scroll = map.ScrollContainer
    if not (scroll and node and node ~= scroll and IsWithin(node, padPan and map or scroll)
        and CanRestorePanNode(node, not instant)) then return end
    local worldX, worldY, zoom = GetPanPosition()
    local centerX, centerY = scroll:GetCenter()
    local nodeCenterX, nodeCenterY = node:GetCenter()
    local width, height = scroll:GetWidth(), scroll:GetHeight()
    if not (worldX and worldY and zoom and centerX and centerY and nodeCenterX and nodeCenterY)
        or width <= 0 or height <= 0 then return end
    local halfWidth, halfHeight = view.ViewHalfExtents(zoom)
    if halfWidth <= 0 or halfHeight <= 0 then return end
    local scale = node:GetEffectiveScale() / scroll:GetEffectiveScale()
    local targetWorldX = worldX + (nodeCenterX * scale - centerX) * 2 * halfWidth / width
    local targetWorldY = worldY - (nodeCenterY * scale - centerY) * 2 * halfHeight / height
    if lastPanScan and lastPanScan.focusId and node == panTargetNode then
        panTarget:SetPoint("CENTER", node, "CENTER")
        lastPanScan.focusId = nil
    end
    panStickX, panStickY, zoomTilt, zoomLimit = nil, nil, 0, nil
    if instant or padPan then
        view.ShowNow(targetWorldX, targetWorldY, zoom)
        if padPan then padPan.x, padPan.y, padPan.zoom = view.ViewNow() end
        panStartedMoving = true
    else
        BeginPanMovement(view, worldX, worldY, zoom)
        view.PanTo(targetWorldX, targetWorldY)
    end
    return true
end

local function CenterPanTarget()
    local view = GetPanView()
    if view then UpdatePanPreview(true) end
    if view and not GetOpenMenu() and not GetCurrentKeyBoardFocus() then
        return CenterPanOnNode(view, panTargetNode)
    end
end

local function SetPanButtonsEnabled(enabled)
    if not enabled then clearHold:Reset() end
    if not enabled and panButtonDown then panButtonDown, panEnteredOnPress = nil, nil end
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
    local native = padPan and padPan.native
    if native then
        padQuest:Clear()
        -- Either update script can see the dropdown first. Save the last
        -- pan position before releasing the buttons and both sticks.
        if panInput:HasPadFilter() then panInput.filterView = padPan end
    end
    padPan = nil
    panZoneInfo = nil
    diamondCoordinates:Hide()
    panInput:EnableGamePadStick(false)
    SetPanButtonsEnabled(false)
    ClearPanPreview()
    panInput:Hide()
    panZoneLabel:Hide()
    local followZone = panSettings and panStartedMoving
    panStickX, panStickY, panStartedMoving = nil, nil, nil
    panQuestPresses = {}
    panQuestPanel = nil
    zoomTilt, zoomLimit = 0, nil
    if panSettings then
        panSettings.autoSwitch = true
        panSettings = nil
    end
    if not InCombatLockdown() then UpdatePanButton() end
    if restoreFreeCursor then
        restoreFreeCursor = nil
        SetGamePadCursorControl(true)
    end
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
    local db = cursorAPI and cursorAPI.GetData and cursorAPI:GetData()
    local mouse = db and db.Mouse
    if mouse and mouse.SetCameraControl then
        mouse:SetCameraControl()
    else
        SetGamePadCursorControl(false)
        if cursorAPI then
            if SetGamePadFreeLook then SetGamePadFreeLook(true) end
        else
            restoreFreeCursor = true
        end
    end
end

local function CenterPanOnPlayer(view)
    if not OpenMapAPI.WorldFromMap then return end
    local mapID, mapX, mapY = GetPanPlayerPosition()
    if not mapID then return end
    local worldX, worldY = OpenMapAPI.WorldFromMap(mapID, mapX, mapY)
    local _, _, zoom = GetPanPosition()
    if not (IsMapValue(worldX, "number") and IsMapValue(worldY, "number") and IsMapValue(zoom, "number")) then return end
    view.ShowNow(worldX, worldY, zoom)
    panStartedMoving = true
end

local function GetMapPinNode(node, scroll, canvas)
    local pin, child = node
    while pin and pin ~= scroll and pin ~= map do
        if pin == canvas then
            -- Addons can draw their own markers directly on the moving canvas.
            if node ~= canvas then return node end
            return
        end
        if not questiePinTemplate and child and pin.pinTemplate and QuestieIcons.IsMapIcon(child) then
            return child
        end
        if questiePinTemplate and pin.pinTemplate == questiePinTemplate then
            local icon = pin.icon or child
            if QuestieIcons.IsMapIcon(icon) then return icon end
            return
        end
        -- OpenMap positions its stitched pins in a separate layer of the viewport.
        if pin.pinTemplate or (pin.look and IsMapValue(pin.u, "number") and IsMapValue(pin.v, "number")) then return pin end
        child, pin = pin, pin:GetParent()
    end
end

local function GetSelectedMapPin(view, display)
    if not cursorAPI then
        local stitch = OpenMap.MapStitch
        if not (stitch and stitch.PinAt) then return end
        local x, y
        if display == "pad" and view.PadCursorXY then
            x, y = view.PadCursorXY()
        elseif map:IsMouseOver() then
            x, y = GetCursorPosition()
        end
        if x and y then return stitch.PinAt(x, y, 12) end
        return
    end
    if not CanUseCursor() then return end
    return GetMapPinNode(ConsolePort:GetCursorNode(), map.ScrollContainer, map:GetCanvas())
end

local SetMapCursorBindings
local function StartMapPan(useStartMode, held)
    local view, display = GetPanView()
    if not view or GetOpenMenu() or GetCurrentKeyBoardFocus() then return end
    if panInput:IsShown() then return true end
    local mode = useStartMode and not padQuest.id and not addon.IsQuestMapCenterPending() and addon.GetPanStartMode()
    local selectedPin = mode == "pin" and GetSelectedMapPin(view, display)
    if display == "pad" then
        if held then panInput:ApplyPadView(view, held.x, held.y, held.zoom) end
        local x, y, zoom = view.ViewNow()
        if not (x and y and zoom) then return end
        padPan = {x = x, y = y, zoom = zoom, native = panInput:UsesNativePad()}
        if held then padPan.waitForNeutral = true end
    elseif view.db and view.db.autoSwitch == true then
        -- Keep the host map and quest list stable until panning stops.
        panSettings = view.db
        panSettings.autoSwitch = false
    end
    addon.CancelCenteredQuestPin()
    SetMapCursorBindings(nil)
    local cursor = ConsolePortCursor
    if cursorAPI and cursorAPI.SetCursorObstructor and cursor and cursor.SetEnabled then
        panCursor = cursor
        panHadCursor = ConsolePort:IsCursorActive()
        panNode = panHadCursor and ConsolePort:GetCursorNode() or nil
        ConsolePort:SetCursorObstructor(panInput, true)
        if ConsolePort:IsCursorActive() then cursor:SetEnabled(false) end
    end
    if HasFreeMapCursor() then ReleaseFreeMapCursor() end
    panInput:EnableGamePadStick(true)
    SetPanButtonsEnabled(true)
    panShortcut:Hide()
    panInput:Show()
    -- The pointer may already be over a pin when X or R3 starts panning.
    if addon.HideMapTooltip then addon.HideMapTooltip(true) end
    QuestieIcons.HidePadTooltip()
    UpdatePanButton()
    if mode == "player" then
        CenterPanOnPlayer(view)
    elseif selectedPin then
        CenterPanOnNode(view, selectedPin, true)
    end
    if padPan then padPan.x, padPan.y, padPan.zoom = view.ViewNow() end
    UpdatePanMapInfo(view)
    UpdatePanPreview()
    return true
end

local function ToggleMapPan()
    if InCombatLockdown() or panQuestPanel then return end
    if padPan and padPan.native then return end
    if panInput:IsShown() then return StopMapPan(true) end
    StartMapPan(true)
end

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
    local view, display = GetPanView()
    if panInput:IsShown() or not view or GetOpenMenu() or GetCurrentKeyBoardFocus() then return end
    if display == "pad" and panInput:UsesNativePad() then return end
    if not cursorAPI then
        return display ~= "pad" or not map.IsCanvasGamepadFocus or map:IsCanvasGamepadFocus()
            or (HasFreeMapCursor() and map.ScrollContainer and map.ScrollContainer:IsMouseOver())
    end
    if HasFreeMapCursor() and map:IsMouseOver() then return true end
    if not cursorAPI:IsCursorActive() then
        return map.IsCanvasMouseFocusOrPinFocus and map:IsCanvasMouseFocusOrPinFocus()
    end
    local node = cursorAPI:GetCursorNode()
    return node and node:IsVisible() and IsWithin(node, map)
end

local function ReadPanButton()
    if not (C_GamePad and C_GamePad.ButtonBindingToIndex and C_GamePad.GetDeviceMappedState) then return end
    local index = C_GamePad.ButtonBindingToIndex(panKey)
    local state = index and index >= 0 and C_GamePad.GetDeviceMappedState()
    if IsMapValue(state, "table") and IsMapValue(state.buttons, "table") then
        local down = state.buttons[index + 1]
        if IsMapValue(down, "boolean") then return down end
    end
end

-- Mouse emulation can consume either gamepad event. Share the press state with
-- device polling so switching input frames cannot turn one R3 click into two.
local function UpdatePanButtonState(down, fromEvent)
    if down == nil or down == panButtonDown then return end
    if down and panButtonDown == nil and not fromEvent then return end
    local wasDown = panButtonDown
    panButtonDown = down
    if down then
        if not panInput:IsShown() and HasFreeMapCursor() then
            panEnteredOnPress = StartMapPan(true)
        end
    elseif wasDown then
        if not panEnteredOnPress then ToggleMapPan() end
        panEnteredOnPress = nil
    end
end

local function PollPanButton()
    if (padPan and padPan.native) or panQuestPanel or GetOpenMenu() or GetCurrentKeyBoardFocus()
        or not (panInput:IsShown() or CanUsePanShortcut()) then
        panButtonDown, panEnteredOnPress = nil, nil
        return
    end
    UpdatePanButtonState(ReadPanButton())
end

panShortcut:EnableGamePadButton(true)
panShortcut:SetPropagateKeyboardInput(true)
local function HandlePanShortcut(self, key, down)
    if InCombatLockdown() then return end
    -- The release may still go to the shortcut that received the initial press.
    local handled = key == panKey and (CanUsePanShortcut() or (not down and panEnteredOnPress))
    self:SetPropagateKeyboardInput(not handled)
    if handled then UpdatePanButtonState(down, true) end
end
panShortcut:SetScript("OnGamePadButtonDown", function(self, key) HandlePanShortcut(self, key, true) end)
panShortcut:SetScript("OnGamePadButtonUp", function(self, key) HandlePanShortcut(self, key, false) end)

local function UpdatePanStick(stick, stickX, stickY, length)
    local deadzone = 0.18
    if stick == "Left" then
        local strength = length > deadzone and (length - deadzone) / ((1 - deadzone) * length) or 0
        panStickX, panStickY = stickX * strength, stickY * strength
    elseif stick == "Right" then
        local magnitude = math.min(1, math.abs(stickY))
        local tilt = magnitude > deadzone and ((magnitude - deadzone) / (1 - deadzone)) ^ 1.8 or 0
        if stickY < 0 then tilt = -tilt end
        if tilt == 0 or tilt * zoomTilt < 0 then
            zoomLimit = nil
        end
        zoomTilt = tilt
    end
end

panInput:SetScript("OnGamePadStick", function(self, stick, stickX, stickY, length)
    if InCombatLockdown() then return end
    self:SetPropagateKeyboardInput(false)
    if panQuestPanel then return end
    UpdatePanStick(stick, stickX, stickY, length)
end)

local function ReadPadViewSticks()
    if not (C_GamePad and C_GamePad.GetDeviceMappedState and C_GamePad.StickIndexToConfigName) then return end
    local state = C_GamePad.GetDeviceMappedState()
    if not (IsMapValue(state, "table") and IsMapValue(state.sticks, "table") and IsMapValue(state.stickCount, "number")) then return end
    for i = 1, state.stickCount do
        local name, stick = C_GamePad.StickIndexToConfigName(i - 1), state.sticks[i]
        if (name == "Movement" or name == "Camera") and IsMapValue(stick, "table")
            and IsMapValue(stick.x, "number") and IsMapValue(stick.y, "number") then
            local x, y = stick.x, stick.y
            UpdatePanStick(name == "Movement" and "Left" or "Right", x, y, math.sqrt(x * x + y * y))
        end
    end
end

local function ZoomPanView(view, worldX, worldY, zoom, elapsed)
    -- OpenMap clamps zoom by location. Wait for the center or zoom to change
    -- before retrying a direction that already reached its limit.
    if zoomLimit and math.abs(zoomLimit.worldX - worldX) < 1e-6 and math.abs(zoomLimit.worldY - worldY) < 1e-6
        and math.abs(zoomLimit.zoom - zoom) < 1e-6 then return worldX, worldY, zoom end
    zoomLimit = nil
    -- Scale at the render frame rate, with small changes near the stick deadzone.
    local targetZoom = zoom * math.exp(zoomTilt * zoomRate * math.min(elapsed, 0.05))
    if math.abs(targetZoom - zoom) < 1e-6 then return worldX, worldY, zoom end
    -- Use the same zoom activity marker as OpenMap's native stick control.
    view.padZoomAt = GetTime()
    view.ShowNow(worldX, worldY, targetZoom)
    panStartedMoving = true
    local newWorldX, newWorldY, newZoom = GetPanPosition()
    if not (newWorldX and newWorldY and newZoom) then return worldX, worldY, zoom end
    if panTargetNode and panTargetNode:IsVisible() then ResizePanTargetGlow(panTargetNode, newZoom) end
    if math.abs(newZoom - zoom) < 1e-6 then
        zoomLimit = {worldX = newWorldX, worldY = newWorldY, zoom = newZoom}
    end
    return newWorldX, newWorldY, newZoom
end

-- OpenMap polls the physical sticks independently of our input frame. Keep
-- the same center and zoom while a panel owns the controls, even on Back.
function panInput:ApplyPadView(view, x, y, zoom)
    local currentX, currentY, currentZoom = view.ViewNow()
    if x ~= currentX or y ~= currentY or zoom ~= currentZoom then
        view.ShowNow(x, y, zoom)
        if padPan then padPan.x, padPan.y, padPan.zoom = view.ViewNow() end
    end
end

panInput:SetScript("OnUpdate", function(self, elapsed)
    if panQuestPanel then
        if padPan and padPan.native and self:UsesNativePad() then
            local view, display = GetPanView()
            if display == "pad" then self:ApplyPadView(view, padPan.x, padPan.y, padPan.zoom) end
        end
        return
    end
    local view, display = GetPanView()
    if not view or (display == "pad") ~= (padPan ~= nil) or GetOpenMenu() or GetCurrentKeyBoardFocus()
        or (padPan and padPan.native and (not self:UsesNativePad() or not self:HasPadCanvasFocus())) then
        return StopMapPan(false)
    end
    if clearHold.readyAt and not clearHold.complete then clearHold:Update(GetTime()) end
    UpdatePanPreview()
    if padPan then ReadPadViewSticks() end
    local moving = panStickX and (panStickX ~= 0 or panStickY ~= 0)
    if padPan then
        -- OpenMap also polls the native sticks. Keep the reticle's center and zoom
        -- between frames so native edge scrolling and zoom are not applied twice.
        local x, y, zoom = padPan.x, padPan.y, padPan.zoom
        if padPan.waitForNeutral then
            if not moving and zoomTilt == 0 then padPan.waitForNeutral = nil end
            return self:ApplyPadView(view, x, y, zoom)
        end
        if padQuest.id and moving then
            padQuest:Clear()
            UpdatePanPreview(true)
        end
        local dt = math.min(elapsed, 0.05)
        if moving then
            local halfWidth, halfHeight = view.ViewHalfExtents(zoom)
            x = math.max(0, math.min(1, x + panStickX * halfWidth * dt))
            y = math.max(0, math.min(1, y - panStickY * halfHeight * dt))
        end
        zoom = zoom * math.exp(zoomTilt * zoomRate * dt)
        return self:ApplyPadView(view, x, y, zoom)
    end
    if not moving and zoomTilt == 0 then return end
    if panDestinationQuest then
        panDestinationQuest, panStartedMoving = nil, nil
        addon.CancelCenteredQuestPin()
        UpdatePanPreview(true)
    end
    local worldX, worldY, zoom = GetPanPosition()
    if not (worldX and worldY and zoom) then return StopMapPan(false) end
    if zoomTilt ~= 0 then
        worldX, worldY, zoom = ZoomPanView(view, worldX, worldY, zoom, elapsed)
    end
    if not moving then return end
    BeginPanMovement(view, worldX, worldY, zoom)
    local halfWidth, halfHeight = view.ViewHalfExtents(zoom)
    -- Give Blizzard's scroll easing a nearby target without changing canvas scale.
    local lookAhead = 0.12
    view.PanTo(worldX + panStickX * halfWidth * lookAhead, worldY - panStickY * halfHeight * lookAhead)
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

-- Keep the glow in the same map layer while super tracking recycles the badge.
-- Its parent (the canvas or OpenMap's pin cell) survives the redraw.
local function AnchorQuestGlow(node)
    if not (node.pinTemplate == "QuestPinTemplate" or node.questMark) then return end
    local parent = panTarget:GetParent()
    local x, y = node:GetCenter()
    local cx, cy = parent:GetCenter()
    if not (x and y and cx and cy) then return end
    local scale, parentScale = node:GetEffectiveScale(), parent:GetEffectiveScale()
    local glowScale = panTarget:GetEffectiveScale()
    local dx, dy = (x * scale - cx * parentScale) / glowScale, (y * scale - cy * parentScale) / glowScale
    local _, relative, _, oldX, oldY = panTarget:GetPoint(1)
    if relative ~= parent or dx ~= oldX or dy ~= oldY then
        panTarget:SetPoint("CENTER", parent, "CENTER", dx, dy)
    end
    return true
end

local function GetPanQuestTarget(key)
    if not GetPanView() or GetOpenMenu() or GetCurrentKeyBoardFocus() then return end
    local id, name = GetPinQuest(panTargetNode)
    if key == questFocusKey then
        local focused, useQuestie = GetQuestFocusState(id)
        if focused ~= nil then return id, name, focused, useQuestie end
    elseif CanOpenPinQuestPanel(id) then
        return id, name
    elseif key == questDetailsKey and addon.IsQuestieReady() and GetPinDungeons(panTargetNode) then
        return panTargetNode
    end
end

panInput:SetScript("OnGamePadButtonDown", function(self, key)
    if InCombatLockdown() or panQuestPanel then return end
    if padPan and padPan.native and (key == mapBackKey or key == panKey or key == panCenterKey) then
        return self:SetPropagateKeyboardInput(true)
    end
    if key == panClearKey then
        self:SetPropagateKeyboardInput(false)
        if not GetOpenMenu() and not GetCurrentKeyBoardFocus() then
            clearHold:Begin()
        end
        return
    elseif key == panKey then
        UpdatePanButtonState(true, true)
    end
    if panQuestKeys[key] then
        if key == questActionsKey and padPan and padPan.native then
            panQuestPresses[key] = self:HasNativeMapFocus() and {journal = true} or nil
            return PanCancelDown(self, true)
        end
        UpdatePanPreview(true)
        -- A progress update can change Focus to Unfocus or switch the
        -- provider while X is held, even when the pin itself stays put.
        local id, _, focused, useQuestie = GetPanQuestTarget(key)
        panQuestPresses[key] = id and {id = id, focused = focused, useQuestie = useQuestie}
        return PanCancelDown(self, true)
    end
    PanCancelDown(self, key == mapBackKey or key == panKey or key == panMarkerKey
        or key == panCenterKey or key == panTooltipKey or key == panExpandedTooltipKey)
end)
panInput:SetScript("OnGamePadButtonUp", function(self, key)
    if InCombatLockdown() or panQuestPanel then return end
    if padPan and padPan.native and (key == mapBackKey or key == panKey or key == panCenterKey) then
        return self:SetPropagateKeyboardInput(true)
    end
    if key == panClearKey then
        self:SetPropagateKeyboardInput(false)
        local readyAt = clearHold.readyAt
        clearHold:Reset()
        local view, display = GetPanView()
        if readyAt and GetTime() >= readyAt and view and (display == "pad") == (padPan ~= nil)
            and not GetOpenMenu() and not GetCurrentKeyBoardFocus() then
            addon.ClearAllMapWaypoints(view)
        end
    elseif key == panMarkerKey then
        self:SetPropagateKeyboardInput(false)
        TogglePanMarker()
    elseif key == panCenterKey then
        self:SetPropagateKeyboardInput(false)
        CenterPanTarget()
    elseif key == panTooltipKey or key == panExpandedTooltipKey then
        self:SetPropagateKeyboardInput(false)
        TogglePanTooltip(key == panExpandedTooltipKey and "expanded" or "normal")
    elseif panQuestKeys[key] then
        local pressed = panQuestPresses[key]
        panQuestPresses[key] = nil
        self:SetPropagateKeyboardInput(false)
        if not pressed then return end
        if pressed.journal then
            if not self:HasNativeMapFocus() then return end
            return OpenPanPanel(function(onClose)
                if self:HasNativeMapFocus() then return addon.OpenWorldMapJournal(onClose) end
            end)
        end
        local id, name, focused, useQuestie = GetPanQuestTarget(key)
        if id ~= pressed.id or focused ~= pressed.focused or useQuestie ~= pressed.useQuestie then return end
        if key == questFocusKey then
            if lastPanScan and (lastPanScan.focusId == id or AnchorQuestGlow(panTargetNode)) then
                lastPanScan.focusId, lastPanScan.focusUntil = id, GetTime() + 0.8
            end
            ToggleQuestFocus(id, focused, useQuestie)
        elseif id == panTargetNode then
            OpenPanPanel(function(onClose)
                if panTargetNode == id then
                    return addon.OpenWorldMapDungeonQuests(GetPinDungeons(id), onClose)
                end
            end)
        else
            local actions = key == questActionsKey
            OpenPanPanel(function(onClose)
                if GetPinQuest(panTargetNode) == id and CanOpenPinQuestPanel(id) then
                    return OpenPinQuestPanel(panTargetNode, id, name, onClose, actions)
                end
            end)
        end
    elseif key == panKey then
        self:SetPropagateKeyboardInput(false)
        UpdatePanButtonState(false, true)
    else
        PanCancelUp(self, key == mapBackKey)
    end
end)
panInput:SetScript("OnKeyDown", function(self, key)
    PanCancelDown(self, key == "ESCAPE" and not (padPan and padPan.native))
end)
panInput:SetScript("OnKeyUp", function(self, key)
    PanCancelUp(self, key == "ESCAPE" and not (padPan and padPan.native))
end)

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
            table.sort(ids, function(firstQuestID, secondQuestID)
                if firstQuestID == hovered then return secondQuestID ~= hovered end
                if secondQuestID == hovered then return false end
                return firstQuestID < secondQuestID
            end)
            return ids, hovered
        end
    end
    local id = GetPinQuest(owner)
    if not id and IsQuestRow(owner, GetQuestList()) then id = owner.questID end
    if id then return {id} end
end

local function IsPanTooltipOwner(owner, node)
    return owner and (IsWithin(owner, node) or owner == node:GetParent())
end

if GameTooltip then
    local tooltip = GameTooltip
    local mapOwner, processed, refreshing, cursorHover
    tooltip:HookScript("OnTooltipCleared", function()
        if not refreshing then mapOwner, processed, cursorHover = nil, nil, nil end
    end)
    local function IsMapOwner(owner)
        if not IsMapValue(owner, "table") or (owner.IsForbidden and owner:IsForbidden()) then return false end
        if owner == mapOwner then return true end
        -- GameTooltip is shared. An unrelated frame can have protected parents.
        local ok, within = pcall(IsWithin, owner, map)
        return ok and within
    end
    local function IsAutomaticPin(owner)
        -- LT on a non-quest marker delegates to that provider's normal OnEnter.
        if panHover and not panHover.tooltip and IsPanTooltipOwner(owner, panHover.node) then return false end
        return (tooltip.ShownAsMapIcon and tooltip._owner == owner)
            or GetMapPinNode(owner, map.ScrollContainer, map.GetCanvas and map:GetCanvas())
            or GetOpenMapQuestPinKind(owner) or (padPan and QuestieIcons.IsMapIcon(owner))
    end
    -- X can place a pin under the cursor while pan mode owns input. Its
    -- normal tooltip then has no matching cursor leave on map close. A
    -- released icon may already have been detached from the map.
    function addon.HideMapTooltip(pinsOnly)
        if tooltip:IsForbidden() or not tooltip:IsShown() then return end
        local owner = tooltip:GetOwner()
        if issecretvalue and issecretvalue(owner) then return end
        if not owner and tooltip.ShownAsMapIcon and tooltip._owner == mapOwner then owner = mapOwner end
        if not IsMapOwner(owner) then return end
        if pinsOnly then
            local ok, pin = pcall(IsAutomaticPin, owner)
            if not ok or not pin then return end
        end
        -- A native pin can take over before Questie's OnLeave runs. Keep
        -- Shift from redrawing that previous map icon on the shared tooltip.
        if tooltip.ShownAsMapIcon and (tooltip._owner == owner or IsMapOwner(tooltip._owner)) then
            tooltip._Rebuild, tooltip.ShownAsMapIcon = nil, false
        end
        mapOwner, processed, cursorHover = nil, nil, nil
        tooltip:Hide()
        return true
    end

    local function CursorRows(owner, previous)
        if not addon.GetMapCursorRows or not addon.QuestData.IsReady() then return end
        local mode = IsShiftKeyDown() and "expanded" or "normal"
        local hover = QuestieIcons.PrepareMapHover(owner, mode, true, previous)
        if not hover or hover.mixed then return end
        if previous then
            if hover.id ~= previous.id or hover.pin ~= previous.pin or hover.questie ~= previous.questie
                or hover.source ~= previous.source or hover.openMapKind ~= previous.openMapKind then return end
            hover.footer = previous.footer
        elseif not addon.CheckMapCursorLines(hover, tooltip) then
            return
        end
        -- The provider's original list is only current on its initial Show.
        -- Nearby pins can disappear while the selected quest remains active.
        if hover.questie and not previous then
            local ids, hovered = GetTooltipQuests(tooltip, owner)
            if not hovered or hovered ~= hover.id then return end
            hover.expected = ids
        end
        return addon.GetMapCursorRows(hover, tooltip), hover
    end

    local function DrawCursor(owner, previous)
        local ok, rows, hover = pcall(CursorRows, owner, previous)
        if not ok or rows == nil or not tooltip:IsShown() then return end
        local current = tooltip:GetOwner()
        if not IsMapValue(current, "table") or current ~= owner then return end
        if rows == false then
            cursorHover = hover
            return true
        end
        refreshing = true
        tooltip:ClearLines()
        for _, row in ipairs(rows) do
            if row.double then tooltip:AddDoubleLine(unpack(row)) else tooltip:AddLine(unpack(row)) end
        end
        if hover.footer then tooltip:AddLine(hover.footer, 0.6, 0.6, 0.6) end
        cursorHover = hover
        tooltip:Show()
        refreshing = nil
        return true
    end

    -- Coalesce log and party events. A fresh provider Show, leave, R3 or
    -- recycled pin invalidates the queued redraw before it can touch another tip.
    function addon.RefreshMapCursorRows(invalidate)
        local hover = cursorHover
        if not hover or not map:IsShown() or tooltip:IsForbidden() or not tooltip:IsShown() then return end
        if invalidate then hover.key = nil end
        if not hover.queued then
            hover.queued = true
            C_Timer.After(0, function()
                hover.queued = nil
                if cursorHover ~= hover or not map:IsShown() or InCombatLockdown() or addon.IsMapPanning()
                    or (GameMenuFrame and GameMenuFrame:IsShown()) or tooltip:IsForbidden() or not tooltip:IsShown()
                    or not addon.IsQuestieReady() then return end
                local owner = tooltip:GetOwner()
                if not IsMapOwner(owner) or owner ~= hover.node then return end
                -- Native log rows can briefly disappear while WoW updates.
                -- Retry on the next event without losing the current anchor.
                if not DrawCursor(owner, hover) and hover.questie and addon.RefreshCursorQuestTooltip then
                    cursorHover = nil
                    addon.RefreshCursorQuestTooltip()
                end
            end)
        end
        return true
    end

    hooksecurefunc(tooltip, "Show", function(self)
        if refreshing or not map:IsShown() or self:IsForbidden() or not self:IsShown() then return end
        local owner = self:GetOwner()
        if not IsMapOwner(owner) then return end
        if mapOwner ~= owner then mapOwner, processed, cursorHover = owner, nil, nil end
        if GameMenuFrame and GameMenuFrame:IsShown() then return addon.HideMapTooltip() end
        if addon.IsMapPanning() and addon.HideMapTooltip(true) then return end
        if processed or InCombatLockdown() or not addon.IsQuestieReady() then return end
        processed = true
        local dungeons = GetPinDungeons(owner)
        local added
        if dungeons and cursorAPI then
            AddDungeonTooltipProgress(self, dungeons)
            added = true
        elseif not addon.IsMapPanning() and DrawCursor(owner) then
            return
        elseif cursorAPI then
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

-- Native gamepad hover can also use a separate tooltip. Questie creates
-- it on first hover, so discover it during the existing map update.
function QuestieIcons.IsPadTooltipOwner(tooltip, owner)
    if IsWithin(owner, map) then return true end
    -- Unloading can detach the icon before the map closes, then clear both
    -- miniMapIcon and data. Only trust the original icon on this tooltip.
    if not tooltip.ShownAsMapIcon or tooltip._owner ~= owner then return false end
    return owner.miniMapIcon == false or (owner.miniMapIcon == nil and not owner.data
        and not owner:IsShown() and IsMapValue(tooltip._showData, "table"))
end

function QuestieIcons.HidePadTooltip()
    local tooltip = QuestieGamepadMapTooltip
    if not IsMapValue(tooltip, "table") or not tooltip.HookScript or tooltip:IsForbidden() then return end
    if QuestieIcons.padTooltip ~= tooltip then
        QuestieIcons.padTooltip = tooltip
        tooltip:HookScript("OnShow", function()
            if panInput:IsShown() or not map:IsShown() or (GameMenuFrame and GameMenuFrame:IsShown()) then
                QuestieIcons.HidePadTooltip()
            end
        end)
    end
    if not tooltip:IsShown() then return end
    local owner = tooltip:GetOwner()
    if issecretvalue and issecretvalue(owner) then return end
    if not owner and tooltip.ShownAsMapIcon then owner = tooltip._owner end
    if not IsMapValue(owner, "table") or (owner.IsForbidden and owner:IsForbidden()) then return end
    local ok, owned = pcall(QuestieIcons.IsPadTooltipOwner, tooltip, owner)
    if ok and owned then tooltip:Hide() end
end

function QuestieIcons.ScanOtherMapLayers(scroll, canvas, pinRoot, art)
    -- ConsolePort recursively collects and sorts hit rectangles for every descendant.
    -- Give it the remaining roots together so it still resolves overlapping controls,
    -- without processing Questie's entire layer a second time on each pan update.
    local roots = {}
    local layer
    if not questiePinTemplate then
        local index = QuestieIcons.LiveIndex()
        if index then layer = select(2, next(index)) end
        if issecretvalue and issecretvalue(layer) then layer = nil end
    end
    for _, child in ipairs({scroll:GetChildren()}) do
        if child ~= canvas and child ~= pinRoot then roots[#roots + 1] = child end
    end
    for _, child in ipairs({canvas:GetChildren()}) do
        if child ~= art and child ~= layer and not child:IsForbidden()
            and (not questiePinTemplate or child.pinTemplate ~= questiePinTemplate) and child:IsVisible() then
            roots[#roots + 1] = child
        end
    end
    return cursorNodes(unpack(roots))
end

-- The shared layer fills the canvas. Check both rectangles in screen pixels
-- before using its live projections, since a resize can still be in progress.
local function ScreenRect(frame)
    local left, bottom, width, height = frame:GetRect()
    local scale = frame:GetEffectiveScale()
    if not (IsMapValue(left, "number") and IsMapValue(bottom, "number") and IsMapValue(width, "number")
        and IsMapValue(height, "number") and IsMapValue(scale, "number") and width > 0 and height > 0 and scale > 0) then return end
    local x, y, w, h = left * scale, (bottom + height) * scale, width * scale, height * scale
    if math.abs(x) < math.huge and math.abs(y) < math.huge and w > 0 and w < math.huge
        and h > 0 and h < math.huge then return x, y, w, h, scale end
end

local function LayerBounds(layer, minX, minY, maxX, maxY)
    if not IsMapValue(layer, "table") or (issecrettable and issecrettable(layer))
        or layer.pinTemplate ~= questiePinTemplate or layer:GetMap() ~= map then return end
    local x, y, w, h, scale = ScreenRect(layer)
    local cx, cy, cw, ch, canvasScale = ScreenRect(map:GetCanvas())
    if not (x and cx and scale == canvasScale and math.abs(x - cx) <= 1 and math.abs(y - cy) <= 1
        and math.abs(w - cw) <= 1 and math.abs(h - ch) <= 1) then return end
    -- When the whole map fits there's little to gain from projecting each pin.
    if x >= minX and x + w <= maxX and y <= maxY and y - h >= minY then return end
    -- HBD anchors centers from the top left. Leave a few pixels for rounding.
    return (minX - x - 4) / w, (maxX - x + 4) / w, (y - maxY - 4) / h, (y - minY + 4) / h
end

local function OutsideView(data, left, right, top, bottom)
    if type(data) ~= "table" or (issecretvalue and issecretvalue(data)) or (issecrettable and issecrettable(data))
        or getmetatable(data) ~= nil then return false end
    local x, y = data.layerX, data.layerY
    return type(x) == "number" and type(y) == "number" and not (issecretvalue and (issecretvalue(x) or issecretvalue(y)))
        and math.abs(x) < math.huge and math.abs(y) < math.huge
        and (x < left or x > right or y < top or y > bottom)
end

-- Without registration hooks a persistent grid can miss recycled pins.
-- Visit in placement order and only discard centers AddNode would clip.
local function VisitPanIcons(visit, minX, minY, maxX, maxY)
    local iterate, registered = QuestieIcons.registered()
    if not IsMapValue(iterate, "function") or not IsMapValue(registered, "table")
        or (issecrettable and issecrettable(registered)) then return VisitQuestieIcons(visit) end
    local source, left, right, top, bottom
    for icon, layer in QuestieIcons.placed() do
        if not icon.hidden then
            if issecretvalue and issecretvalue(layer) then layer = nil end
            if layer and not source then
                source = layer
                left, right, top, bottom = LayerBounds(layer, minX, minY, maxX, maxY)
            end
            local outside = left and layer == source and OutsideView(rawget(registered, icon), left, right, top, bottom)
            if (not outside or icon:GetParent() ~= source) and QuestieIcons.IsVisible(icon) then visit(icon) end
        end
    end
end

local function GetMapCandidates(scroll, targetX, targetY, radiusSquared, questId, inPan)
    local viewLeft, viewBottom, viewWidth, viewHeight = scroll:GetRect()
    if not (viewLeft and viewBottom and viewWidth and viewHeight) or viewWidth <= 0 or viewHeight <= 0 then return end
    local viewScale = scroll:GetEffectiveScale()
    local minX, minY = viewLeft * viewScale, viewBottom * viewScale
    local maxX, maxY = minX + viewWidth * viewScale, minY + viewHeight * viewScale
    targetX, targetY = targetX or (minX + maxX) / 2, targetY or (minY + maxY) / 2
    local candidates, seen = {}, {}
    local sharedPan = inPan and QuestieIcons.placed ~= nil

    local function AddNode(node, sharedIcon)
        if not sharedIcon and seen[node] then return end
        local left, bottom, width, height, nodeCenterX, nodeCenterY
        if sharedIcon then
            -- One scaled rectangle gives both the button center and its hit area.
            left, bottom, width, height = node:GetRect()
            if not (left and bottom and width and height) then return end
            nodeCenterX, nodeCenterY = left + width / 2, bottom + height / 2
        else
            nodeCenterX, nodeCenterY = node:GetCenter()
            if not (nodeCenterX and nodeCenterY) then return end
        end
        local scale = node:GetEffectiveScale()
        nodeCenterX, nodeCenterY = nodeCenterX * scale, nodeCenterY * scale
        if nodeCenterX < minX or nodeCenterX > maxX or nodeCenterY < minY or nodeCenterY > maxY then return end
        local distance = (nodeCenterX - targetX) ^ 2 + (nodeCenterY - targetY) ^ 2
        if radiusSquared and distance > radiusSquared then return end
        local hit = false
        if not questId then
            if not sharedIcon then left, bottom, width, height = node:GetRect() end
            if left and bottom and width and height then
                hit = targetX >= left * scale and targetX <= (left + width) * scale
                    and targetY >= bottom * scale and targetY <= (bottom + height) * scale
            end
        end
        if not sharedIcon then seen[node] = true end
        local best = inPan and candidates[1]
        if best and ((best.hit and not hit) or (hit == best.hit and distance >= best.distance)) then return end
        -- Only ask about cursor exclusions for icons that can win.
        if sharedIcon and (node:GetAttribute("nodeignore") or node:GetParent():GetAttribute("nodeignore")) then return end
        if best then
            best.node, best.distance, best.hit = node, distance, hit
        else
            candidates[#candidates + 1] = {node = node, distance = distance, hit = hit}
        end
    end

    local function AddQuestPins(template)
        if not (template and map.EnumeratePinsByTemplate) then return end
        for node in map:EnumeratePinsByTemplate(template) do
            local id = GetPinQuest(node)
            if id and (not questId or id == questId) and CanRestorePanNode(node, inPan) then
                AddNode(node)
            end
        end
    end

    local function AddQuestieIcon(icon)
        if questId then
            -- The live scan already checked registration and ancestry.
            -- Avoid re-reading the registration table for every candidate.
            if padPan or not questiePinTemplate then
                if not icon.data.QuestData or not IsMapValue(icon.data.Id, "number") or icon.data.Id ~= questId then return end
            elseif GetPinQuest(icon) ~= questId then return end
        end
        if sharedPan then
            -- The iterator already checked visibility. AddNode clips to this viewport.
            AddNode(icon, true)
        elseif CanRestorePanNode(icon, inPan) then
            AddNode(icon)
        end
    end

    -- Blizzard's canvas is transparent underneath OpenMap's controller view.
    if (questId or inPan) and not padPan then
        AddQuestPins("QuestPinTemplate")
        if inPan and not questId then
            AddQuestPins("QuestOfferPinTemplate")
            AddQuestPins("StorylineQuestPinTemplate")
        end
    end
    local pinRoot, art
    if sharedPan and QuestieIcons.indexSource and addon.MapPanIndex then
        local nearest, reach = nil, (24 * viewScale) ^ 2
        local function Visit(icon, questie, near)
            if questie then
                if QuestieIcons.IsVisible(icon) and (not padPan or IsWithin(icon, map)) then AddQuestieIcon(icon) end
            elseif (cursorAPI or near) and icon:IsVisible() and icon:IsMouseEnabled() then
                if cursorAPI then
                    if not icon:GetAttribute("nodeignore") and (not questId or GetPinQuest(icon) == questId) then
                        AddNode(icon)
                    end
                else
                    -- Match OpenMap's PinAt reach and nearest-center rule without its full scan.
                    local x, y = icon:GetCenter()
                    if x and y then
                        local scale = icon:GetEffectiveScale()
                        local distance = (x * scale - targetX) ^ 2 + (y * scale - targetY) ^ 2
                        if distance < reach then nearest, reach = icon, distance end
                    end
                end
            end
        end
        pinRoot, art = addon.MapPanIndex.Search(QuestieIcons.indexSource, padPan ~= nil, targetX, targetY,
            (maxX - minX) / 2, (maxY - minY) / 2, viewScale, candidates, Visit)
        if nearest and (not questId or GetPinQuest(nearest) == questId) then AddNode(nearest) end
    end
    if not pinRoot and (questId or inPan) then
        if inPan and not cursorAPI then
            local stitch = OpenMap and OpenMap.MapStitch
            local pin = stitch and stitch.PinAt and stitch.PinAt(targetX, targetY, 24 * viewScale)
            if pin and (not questId or GetPinQuest(pin) == questId) then AddNode(pin) end
        end
        local clipped = sharedPan and not padPan and questiePinTemplate and QuestieIcons.scanViewport
            and pcall(VisitPanIcons, AddQuestieIcon, minX, minY, maxX, maxY)
        if not clipped then QuestieIcons.ForEach(AddQuestieIcon) end
    end
    if inPan and padPan then return candidates end
    if cursorNodes and (inPan or not questId or #candidates == 0) then
        local canvas = map:GetCanvas()
        -- Scan the viewport for pin layers, but leave fixed map controls to the UI cursor.
        -- Copy candidates before setting focus, which runs a new scan and replaces this cache.
        local nodes = sharedPan and QuestieIcons.ScanOtherMapLayers(scroll, canvas, pinRoot, art) or cursorNodes(scroll)
        for _, candidate in ipairs(nodes) do
            local node = candidate.node
            if not seen[node] and GetMapPinNode(node, scroll, canvas) then
                if questId or inPan then
                    local id, _, _, pin = GetPinQuest(node)
                    if inPan and pin then node = pin end
                    if (not questId or id == questId) and not seen[node] and CanRestorePanNode(node, inPan) then
                        AddNode(node)
                    end
                else
                    AddNode(node)
                end
            end
        end
    end
    -- A box that contains the crosshair has zero distance to the point.
    if not inPan then
        table.sort(candidates, function(firstCandidate, secondCandidate)
            if firstCandidate.hit ~= secondCandidate.hit then return firstCandidate.hit end
            return firstCandidate.distance < secondCandidate.distance
        end)
    end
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

local function CreatePanTooltip(role)
    local tooltip = addon.CreateFrame("GameTooltip", role, panInput, "GameTooltipTemplate")
    tooltip:SetClampedToScreen(true)
    tooltip:EnableMouse(false)
    tooltip:Hide()
    return tooltip
end

panQuestieTooltip = CreatePanTooltip("MapPanTooltip")
panLogTooltip = CreatePanTooltip("MapPanQuestLogTooltip")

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

-- Group only for display. The selected pin still owns the tooltip, glow
-- and all actions. Questie uses area coordinates (0 to 100), not pixels.
local function UpdatePanPins(hover, now)
    local pin = hover.pin
    local native = not hover.questie
    if native and hover.mode ~= "expanded" then return end
    local settings = QuestieControllerDetailsSettings
    local grouped = not settings or settings.panGroupPins ~= false
    local point
    if native and grouped then
        local ok, location = pcall(GetPinWaypoint, hover.node)
        if ok then point = location end
    end
    -- A mixed cursor tooltip can include manual markers like a mailbox.
    -- Check for those even with quest grouping off before replacing its rows.
    if (not grouped and (native or not hover.cursor)) or (native and not point) then
        local changed = hover.match ~= nil or (hover.pins and #hover.pins > 0)
        hover.pins = native and {} or {pin.data}
        -- Positions may load after the badge. Keep the usual late-pin retry.
        hover.match, hover.nearby, hover.scanAt = nil, nil, grouped and now + 2 or nil
        return changed
    end
    -- Native and OpenMap pins have a UI map and normalized position, but
    -- no Questie area ID. Never compare coordinates from different maps.
    local x, y, area = pin.x, pin.y, pin.AreaID
    if native then
        x, y, area = point.x * 100, point.y * 100, point.mapID
        if x ~= hover.x or y ~= hover.y or area ~= hover.area then
            hover.x, hover.y, hover.area, hover.nearby = x, y, area, nil
        end
    end
    if not (IsMapValue(x, "number") and IsMapValue(y, "number") and IsMapValue(area, "number")) then
        hover.pins = {pin.data}
        return
    end
    local mapID = map:GetMapID()
    local info = IsMapValue(mapID, "number") and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
    local kind = info and info.mapType
    local range = (kind == 0 or kind == 1) and 6 or kind == 2 and 4 or 1
    local function Near(other)
        local sameMap = native and other.UiMapID == area or not native and other.AreaID == area
        return other ~= pin and sameMap and not (other.texture and other.texture.a == 0)
            and IsMapValue(other.x, "number")
            and IsMapValue(other.y, "number") and math.abs(other.x - x) < range
            and math.abs(other.y - y) < range
    end

    -- Only scan while a tooltip is open. Revalidate the few nearby buttons
    -- on progress refreshes in between scans, as Questie pools them.
    if not hover.nearby or now >= hover.scanAt or hover.range ~= range then
        hover.nearby, hover.scanAt, hover.range = {}, now + 2, range
        QuestieIcons.ForEach(function(other)
            if Near(other) then hover.nearby[#hover.nearby + 1] = other end
        end)
    end
    local pins = native and {} or {pin.data}
    local match, distance
    local index
    if padPan or not questiePinTemplate then index = QuestieIcons.LiveIndex() or false end
    for _, other in ipairs(hover.nearby) do
        if QuestieIcons.IsMapIcon(other, index) and Near(other) then
            local data = other.data
            if hover.cursor and not native and not data.QuestData then hover.mixed = true end
            if grouped and data.QuestData and IsMapValue(data.Id, "number") and data.Id > 0 then
                if native and data.Id == hover.id and (data.Type == "available" or data.Type == "complete") then
                    -- Keep the native quest once, with its closest matching giver.
                    if data.Type == (hover.offer and "available" or "complete") then
                        local d = (other.x - x)^2 + (other.y - y)^2
                        if not distance or d < distance then match, distance = data, d end
                    end
                else
                    pins[#pins + 1] = data
                end
            end
        end
    end
    local old, previous = hover.pins, hover.match
    hover.pins, hover.match = pins, match
    if not old or #old ~= #pins or match ~= previous then return true end
    for i, data in ipairs(pins) do
        if old[i] ~= data then return true end
    end
end

function QuestieIcons.PrepareMapHover(node, mode, cursor, previous)
    local id, name, questie, pin, openMapKind, nativeOffer = GetPinQuest(node)
    local row = cursor and not id and IsQuestRow(node, GetQuestList())
    if row then id, pin = node.questID, node end
    if not id then return end
    local hover = {node = node, mode = mode, id = id, pin = pin, questie = questie,
        cursor = cursor, openMapKind = openMapKind, offer = nativeOffer or openMapKind == "offer"}
    if cursor and (questie or openMapKind) then hover.source = pin.data end
    hover.name = IsMapValue(name, "string") and name or nil
    if openMapKind == "offer" and IsMapValue(pin.data.line, "string") and pin.data.line ~= hover.name then
        hover.target = pin.data.line
    end
    if previous and previous.id == id and previous.pin == pin and previous.mode == mode then
        hover.key = previous.key
        hover.nearby, hover.scanAt, hover.range = previous.nearby, previous.scanAt, previous.range
        hover.x, hover.y, hover.area = previous.x, previous.y, previous.area
    end
    if not row then UpdatePanPins(hover, GetTime()) end
    return hover
end

-- OpenMap's controller view uses the stitched pin buttons for its own hover.
-- Limit LT to those buttons. Quest pins have a separate renderer above.
local function GetPadPinEnter(node)
    if not (node and node.look and IsMapValue(node.u, "number") and IsMapValue(node.v, "number")
        and not node:IsForbidden() and node:IsVisible() and node:IsMouseEnabled() and IsWithin(node, map)
        and GameTooltip and not GameTooltip:IsForbidden()) then return end
    return node:GetScript("OnEnter")
end

local function OwnsPadTooltip(node)
    return GameTooltip and not GameTooltip:IsForbidden() and GameTooltip:IsShown() and GameTooltip:IsOwned(node)
end

local function SetPanHover(node, mode)
    local cursor = ConsolePortCursor
    local old = panHover
    panHover = nil
    if old then
        if old.tooltip then
            if old.node ~= node or InCombatLockdown() then old.tooltip:Hide() end
        elseif old.padEnter then
            -- OpenMap's non-quest leave handlers hide the shared tooltip.
            -- Never dismiss one that has since moved to another owner.
            if OwnsPadTooltip(old.node) then GameTooltip:Hide() end
        elseif InCombatLockdown() then
            -- Do not run a map provider's hover scripts in combat.
            local tooltip = GameTooltip
            if tooltip and not tooltip:IsForbidden() and IsPanTooltipOwner(tooltip:GetOwner(), old.node) then
                tooltip:Hide()
            end
        elseif cursor and cursor.OnLeaveNode then
            cursor:OnLeaveNode(old.node)
        end
    end
    if not node or InCombatLockdown() then return end

    local hover = QuestieIcons.PrepareMapHover(node, mode)
    if hover then
        hover.tooltip = hover.questie and panQuestieTooltip or panLogTooltip
        hover.anchor = panCrosshair
        addon.ShowPanQuestTooltip(hover)
    elseif padPan and padPan.native then
        local enter = GetPadPinEnter(node)
        if not enter or not panInput:HasNativeMapFocus() then return end
        -- Mark this as explicit before OnEnter calls GameTooltip:Show().
        hover = {node = node, mode = mode, padEnter = enter, anchor = node.anchor}
        panHover = hover
        if not pcall(enter, node, false) or not OwnsPadTooltip(node) then
            return SetPanHover(nil)
        end
    elseif cursor and cursor.OnEnterNode then
        hover = {node = node, mode = mode}
        panHover = hover
        cursor:OnEnterNode(node)
        AnchorPanTooltip(node)
    else
        return
    end
    panHover = hover
end

local function RefreshPanHover(now)
    local hover = panHover
    if not hover then return end
    if hover.padEnter then
        -- A pooled OpenMap button can be reused even when both pins lack data.
        if not OwnsPadTooltip(hover.node) or hover.node.anchor ~= hover.anchor
            or GetPadPinEnter(hover.node) ~= hover.padEnter then SetPanHover(nil) end
    elseif not hover.tooltip then
        AnchorPanTooltip(hover.node)
    elseif GetPinQuest(hover.node) ~= hover.id then
        -- A pooled button can be reassigned without replacing its data table.
        SetPanHover(nil)
    elseif hover.dirty or (hover.scanAt and now >= hover.scanAt) then
        -- Questie can add nearby pins silently. A membership check alone
        -- should not re-read progress, party data or rewards.
        local changed = UpdatePanPins(hover, now)
        if hover.dirty or changed then
            hover.dirty = nil
            addon.ShowPanQuestTooltip(hover)
        end
    end
end

function addon.RefreshPanQuestProgress()
    if panHover and panHover.tooltip then panHover.dirty = true end
end

-- Settings, tags, requirements and follow-ups are outside the progress key.
function addon.InvalidatePanQuestTooltip()
    if addon.RefreshMapCursorRows then addon.RefreshMapCursorRows(true) end
    if panHover and panHover.tooltip then
        panHover.key, panHover.dirty = nil, true
    end
end

local function HidePanTarget()
    panTarget:Hide()
    if InCombatLockdown() then return end
    panTarget:ClearAllPoints()
    panTarget:SetParent(panInput)
end

local function PositionPanTarget(node, changed, heldQuest, focusUntil)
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
    if heldQuest and AnchorQuestGlow(node) then
        lastPanScan.focusId, lastPanScan.focusUntil = heldQuest, focusUntil
    elseif changed then
        panTarget:ClearAllPoints()
        panTarget:SetPoint("CENTER", node, "CENTER")
    end
    local strata, level = node:GetFrameStrata(), math.max(0, node:GetFrameLevel() - 1)
    if panTarget:GetFrameStrata() ~= strata then panTarget:SetFrameStrata(strata) end
    if panTarget:GetFrameLevel() ~= level then panTarget:SetFrameLevel(level) end
    local _, _, zoom = GetPanPosition()
    ResizePanTargetGlow(node, zoom)
    if not panTarget:IsShown() then panTarget:Show() end
end

ClearPanPreview = function()
    if addon.MapPanIndex then addon.MapPanIndex.Reset() end
    SetPanHover(nil)
    HidePanTarget()
    panTargetNode, nextPanPreview, lastPanScan = nil, nil, nil
end

function panCrosshair:OutsideTooltipRange(pin)
    local px, py = pin:GetCenter()
    local cx, cy = self:GetCenter()
    if not (px and py and cx and cy) then return end
    local pinScale, crosshairScale = pin:GetEffectiveScale(), self:GetEffectiveScale()
    local dx, dy = px * pinScale - cx * crosshairScale, py * pinScale - cy * crosshairScale
    return dx * dx + dy * dy > 20 * 20
end

UpdatePanPreview = function(force)
    if not (padPan or (OpenMapAPI and OpenMapAPI.GetView)) then return end
    local now = GetTime()
    local last = lastPanScan
    local heldQuest = last and last.focusId
    local moving = panStickX and (panStickX ~= 0 or panStickY ~= 0)
    if panHover then
        -- Follow pan easing after stick release, but ignore zoom-only motion.
        -- Check just the open pin between full scans.
        local x, y, zoom = GetPanPosition()
        local moved = x ~= panHover.viewX or y ~= panHover.viewY
        local zooming = zoomTilt ~= 0 or zoom ~= panHover.viewZoom
        panHover.viewX, panHover.viewY, panHover.viewZoom = x, y, zoom
        if moved and (moving or not zooming) and panCrosshair:OutsideTooltipRange(panHover.node) then
            SetPanHover(nil)
        end
    end
    if heldQuest and (zoomTilt ~= 0 or moving) then
        heldQuest, force = nil, true
    elseif heldQuest and not panTargetNode and now >= last.focusUntil then
        force = true
    end
    if not force and nextPanPreview and now < nextPanPreview then return end
    nextPanPreview = now + 0.18
    local scroll = map.ScrollContainer
    local worldX, worldY, zoom = GetPanPosition()
    local mapId = map:GetMapID()
    local viewportLeft, viewportBottom, width, height
    if scroll then viewportLeft, viewportBottom, width, height = scroll:GetRect() end
    local stationary = last and last.scroll == scroll and last.mapId == mapId
        and last.worldX == worldX and last.worldY == worldY and last.zoom == zoom
        and last.viewportLeft == viewportLeft and last.viewportBottom == viewportBottom
        and last.width == width and last.height == height and last.quest == panDestinationQuest
    if not stationary then heldQuest = nil end
    if not force and stationary and now < last.retryAt and (not heldQuest or GetPinQuest(panTargetNode) == heldQuest)
        and (not panTargetNode or (panTargetNode:IsVisible() and panTargetNode.data == last.data)) then
        RefreshPanHover(now)
        return
    end
    -- Pool changes from other addons can happen even when the view does not move.
    local candidates = scroll and GetMapCandidates(scroll, nil, nil, nil, panDestinationQuest, true)
    local candidate = candidates and candidates[1]
    local node = candidate and candidate.node
    if padQuest.point and padPan and padPan.native then
        -- OpenMap draws badges asynchronously. Prefer the selected quest's
        -- real pin when it arrives, never a different quest next to it.
        local matched = GetPinQuest(node) == padQuest.id and not panCrosshair:OutsideTooltipRange(node)
        padQuest.marker:SetShown(not matched)
        if not matched then node = padQuest.marker end
    end
    -- Multiple redraws can replace the same quest even after the next idle scan.
    -- Only a missing badge has a deadline. Rescans never extend it.
    if heldQuest and GetPinQuest(node) ~= heldQuest then
        if now < last.focusUntil then
            -- A gap in the redraw must not redirect a button press to a nearby quest.
            SetPanHover(nil)
            panTargetNode = nil
            return
        end
        heldQuest = nil
    end
    lastPanScan = {retryAt = now + 0.8, scroll = scroll, mapId = mapId, worldX = worldX, worldY = worldY, zoom = zoom,
        viewportLeft = viewportLeft, viewportBottom = viewportBottom, width = width, height = height, quest = panDestinationQuest}
    -- Questie can assign a new quest to the same button between scans.
    lastPanScan.data = node and node.data
    local changed = panTargetNode ~= node or (last and last.data ~= lastPanScan.data)
    if changed then
        SetPanHover(nil)
        panTargetNode = node
    else
        RefreshPanHover(now)
    end
    PositionPanTarget(node, changed or (last and last.focusId), heldQuest, last and last.focusUntil)
end

TogglePanTooltip = function(mode)
    if not GetPanView() or GetOpenMenu() or GetCurrentKeyBoardFocus() then return end
    UpdatePanPreview(true)
    if mode == "expanded" and not GetPinQuest(panTargetNode) then return end
    if panHover and mode == panHover.mode then
        SetPanHover(nil)
    else
        SetPanHover(panTargetNode, mode)
        if panHover then panHover.viewX, panHover.viewY, panHover.viewZoom = GetPanPosition() end
    end
end

OpenPanPanel = function(open)
    local request = {}
    panQuestPanel = request
    panQuestPresses = {}
    panStickX, panStickY, zoomTilt, zoomLimit = nil, nil, 0, nil
    -- Hand buttons to the journal but keep the sticks captured until pan ends.
    SetPanButtonsEnabled(false)
    SetPanHover(nil)

    local function ResumePan(leavingForAction)
        -- The quest panel releases its own controls as it closes.
        C_Timer.After(0, function()
            if panQuestPanel ~= request then return end
            if leavingForAction or not GetPanView() or GetOpenMenu() or GetCurrentKeyBoardFocus()
                or (padPan and padPan.native and (not panInput:UsesNativePad() or not panInput:HasPadCanvasFocus())) then
                return StopMapPan(false)
            end
            panQuestPanel = nil
            if padPan and padPan.native then padPan.waitForNeutral = true end
            SetPanButtonsEnabled(true)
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

local function SelectQuestPin(id, api, worldX, worldY)
    if not CanUseCursor() then return end
    local canvas, scroll = map:GetCanvas(), map.ScrollContainer
    local mapId = map:GetMapID()
    if not (canvas and scroll and mapId) then return end
    local mapX, mapY = api.MapFromWorld(mapId, worldX, worldY)
    local left, bottom, width, height = canvas:GetRect()
    if not (mapX and mapY and left) then return end
    local scale = canvas:GetEffectiveScale()
    return SelectClosestMapNode(scroll, (left + mapX * width) * scale, (bottom + (1 - mapY) * height) * scale,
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

function addon.CancelCenteredQuestPin()
    centeredPinRequest = nil
    panFocusRequest = nil
end

function addon.FollowCenteredQuestPin(id, api, worldX, worldY, inPan)
    if not cursorAPI or InCombatLockdown() or not (api.GetView and (inPan or api.MapFromWorld)) then return end
    local request = {}
    centeredPinRequest = request
    local lastWorldX, lastWorldY, lastZoom
    local stableSamples, attempts = 0, 0
    local function TrySelect()
        if centeredPinRequest ~= request then return end
        if InCombatLockdown() or addon.GetOpenMapDisplay(api) ~= "stitched" or GetOpenMenu()
            or (GameMenuFrame and GameMenuFrame:IsShown()) then
            addon.CancelCenteredQuestPin()
            return
        end
        local viewWorldX, viewWorldY, zoom = api.GetView()
        if viewWorldX and viewWorldY and zoom and lastWorldX and lastWorldY and lastZoom
            and math.abs(viewWorldX - lastWorldX) < 0.000001 and math.abs(viewWorldY - lastWorldY) < 0.000001
            and math.abs(zoom - lastZoom) < 0.0001 then
            stableSamples = stableSamples + 1
        else
            stableSamples = 0
        end
        lastWorldX, lastWorldY, lastZoom = viewWorldX, viewWorldY, zoom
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
                selected = SelectQuestPin(id, api, worldX, worldY)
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

function addon.ShowQuestInMapPan(id, api, worldX, worldY)
    if not cursorAPI or not StartMapPan() then return end
    ClearPanPreview()
    panDestinationQuest = id
    panStickX, panStickY, panStartedMoving, zoomTilt, zoomLimit = nil, nil, nil, 0, nil
    if worldX and worldY then api.ShowWorld(worldX, worldY) end
    if not panQuestPanel then UpdatePanPreview(true) end
    if id then addon.FollowCenteredQuestPin(id, api, worldX, worldY, true) end
    return true
end

-- Show on map in OpenMap's controller view. Blizzard's map and its quest
-- detail bindings stay under Blizzard's control. No user waypoint is set.
do
    local function WorldPoint(api, mapID, x, y)
        if not IsWaypointPoint(mapID, x, y) then return end
        local u, v = api.WorldFromMap(mapID, x, y)
        if IsNormalizedMapPoint(u, v) then return {mapID = mapID, x = x, y = y, u = u, v = v} end
    end

    local function Objective(api, id, mapID)
        if not (mapID and C_QuestLog and C_QuestLog.GetQuestsOnMap) then return end
        local pins = C_QuestLog.GetQuestsOnMap(mapID)
        if not IsMapValue(pins, "table") or (issecrettable and issecrettable(pins)) then return end
        for _, pin in ipairs(pins) do
            if IsMapValue(pin, "table") and IsMapValue(pin.questID, "number") and pin.questID == id
                and not (issecretvalue and issecretvalue(pin.isMapIndicatorQuest)) and not pin.isMapIndicatorQuest then
                local point = WorldPoint(api, mapID, pin.x, pin.y)
                if point then return point end
            end
        end
    end

    local function Destination(request, active, ready)
        local api, id, mapID, spawn = request.api, request.id, request.mapId, request.spawn
        local known
        if spawn and IsMapValue(spawn[1], "number") and IsMapValue(spawn[2], "number") then
            known = WorldPoint(api, mapID, spawn[1] / 100, spawn[2] / 100)
        end
        -- Keep a known turn-in or starter distinct from the last objective.
        if not active or (ready and known) then return known end
        local function Find(mapID)
            local ok, point = pcall(Objective, api, id, mapID)
            if ok and point then return point end
        end
        local point = Find(mapID)
        if point then return point end
        local zone = addon.QuestData.GetQuestUiMapID(id)
        if zone and zone ~= mapID then point = Find(zone) end
        if point or known then return point or known end
        if C_QuestLog and C_QuestLog.GetNextWaypointForMap then
            local ok, x, y = pcall(C_QuestLog.GetNextWaypointForMap, id, mapID)
            if ok then point = WorldPoint(api, mapID, x, y) end
            if point then return point end
        end
        if C_QuestLog and C_QuestLog.GetNextWaypoint then
            local ok, route, x, y = pcall(C_QuestLog.GetNextWaypoint, id)
            if ok then return WorldPoint(api, route, x, y) end
        end
    end

    function addon.ShowPadQuestOnMap(request)
        if not panInput:UsesNativePad() or request.api ~= OpenMapAPI then return end
        local view, display = GetPanView()
        if display ~= "pad" or GetOpenMenu() or GetCurrentKeyBoardFocus() or map.isFocused == false then return end
        padQuest:Clear()
        local active = addon.IsQuestInLog(request.id)
        local ready = active and addon.IsQuestReadyForTurnIn(request.id)
        local point = Destination(request, active, ready)
        local target = point or WorldPoint(request.api, request.mapId, .5, .5)
        if not target then return end
        local _, _, zoom = view.ViewNow()
        local fit = view.FitZoom and view.FitZoom(target.mapID)
        if IsMapValue(fit, "number") and fit > 0 then zoom = fit end
        if not IsMapValue(zoom, "number") then return end

        view.ShowNow(target.u, target.v, zoom)
        padQuest.id, padQuest.offer = request.id, not active
        if padPan and padPan.native then
            padPan.x, padPan.y, padPan.zoom = view.ViewNow()
            ClearPanPreview()
        end
        -- A zone center is useful for framing, never an objective marker.
        local canvas = point and request.api.GetPadMap and request.api.GetPadMap()
        if canvas then
            if not padQuest.marker then
                local marker = addon.CreateFrame("Frame", "MapQuestDestination", canvas)
                marker:EnableMouse(false)
                marker.icon = marker:CreateTexture(nil, "ARTWORK")
                marker.icon:SetAllPoints()
                padQuest.marker = marker
            end
            local marker = padQuest.marker
            marker:SetParent(canvas)
            marker:SetFrameLevel(canvas:GetFrameLevel() + 100)
            marker:ClearAllPoints()
            marker:SetPoint("CENTER", canvas, "TOPLEFT", point.u * canvas:GetWidth(), -point.v * canvas:GetHeight())
            local symbol = ready and "ready" or active and "active" or "available"
            addon.SetJournalIconTexture(marker.icon, addon.GetJournalIcon(symbol), request.id)
            padQuest.point = point
            marker:Show()
        end
        if padPan and not panQuestPanel then UpdatePanPreview(true) end
    end
end

local hint = addon.CreateFrame("Frame", "MapCommandBanner", map, "BackdropTemplate")
hint:EnableMouse(false)
hint:SetHeight(32)
hint.panel = addon.CreateFrame("Frame", "MapLegendBackdrop", hint, "BackdropTemplate")
hint.panel:SetAllPoints(hint)
addon.StyleQuestPanel(hint.panel, 28)
function hint:SetPadStyle(enabled)
    if enabled and not self.padBase then
        -- Keep the translucent slot artwork readable over the map.
        self.padBase = self:CreateTexture(nil, "BACKGROUND")
        self.padBase:SetAllPoints()
        self.padBase:SetColorTexture(0.09, 0.075, 0.065, 1)
        self.padSlot = self:CreateTexture(nil, "BORDER")
        self.padSlot:SetAllPoints()
        self.padSlot:SetAtlas("gamepad-footer-slot-bg")
        self.padBorder = self:CreateTexture(nil, "ARTWORK")
        self.padBorder:SetAllPoints()
        self.padBorder:SetAtlas("gamepad-footer-slot-frameneutral")
    end
    if self.padBase then
        self.padBase:SetShown(enabled)
        self.padSlot:SetShown(enabled)
        self.padBorder:SetShown(enabled)
        self.panel:SetShown(not enabled)
    end
end
local mapFooter = addon.CreateMapFooter(hint)
mapFooter:SetFrameLevel(hint.panel:GetFrameLevel() + 1)

-- The ring follows the LB glyph when the footer scales or changes layout.
clearHold = addon.CreateFrame("Frame", "MapClearHold", mapFooter, "ConsoleQuestMapHoldRingTemplate")
clearHold.Track:SetVertexColor(0.35, 0.28, 0.17)
do
    local duration = 1

    function clearHold:Begin()
        if self.readyAt then return end
        self.readyAt = GetTime() + duration
        self.Fill:SetVertexColor(unpack(colors.ready))
        self.Fill:SetRadialProgressBarPercent(0)
        self:Show()
    end

    function clearHold:Update(now)
        if now >= self.readyAt then
            self.complete = true
            self.Fill:SetVertexColor(unpack(colors.completed))
            self.Fill:SetRadialProgressBarPercent(1)
        else
            self.Fill:SetRadialProgressBarPercent(1 - (self.readyAt - now) / duration)
        end
    end

    function clearHold:Reset()
        self.readyAt, self.complete = nil, nil
        self:Hide()
    end
end

local function UpdatePlayerReadout()
    local visible = readouts.Visible("playerMapCoords")
    if visible then
        local ok, _, x, y = pcall(GetPanPlayerPosition)
        if not ok then x, y = nil, nil end
        WriteCoordinates(playerCoordinates, x, y)
    end
    playerCoordinates:SetShown(visible)
end
local islandNotice = hint.panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
islandNotice:SetPoint("CENTER")
islandNotice:SetJustifyH("CENTER")
islandNotice:SetText("Pan mode is unavailable on Zephras Isle.")
islandNotice:Hide()
hint:Hide()

local mapPromptSignature
local mapDragging = false
-- OpenMap can place its quest list beside or over the canvas. Compare frame
-- edges in the banner's units so differing effective scales don't shift it.
local function VisibleCanvasWidth()
    local scale = hint:GetEffectiveScale()
    local canvasScale = coordinateCanvas:GetEffectiveScale()
    local fullWidth = coordinateCanvas:GetWidth() * canvasScale / scale
    local edge = fullWidth
    local log = GetQuestLog()
    if log and log:IsVisible() then
        local left, logLeft = coordinateCanvas:GetLeft(), log:GetLeft()
        if IsMapValue(left, "number") and IsMapValue(logLeft, "number") then
            local boundary = (logLeft * log:GetEffectiveScale() - left * canvasScale) / scale
            if boundary > 0 then edge = math.min(edge, boundary) end
        end
    end
    return edge, fullWidth
end

local function AnchorMapFrame(frame, point, relative, to, x, y)
    local p, r, a, dx, dy = frame:GetPoint(1)
    if p == point and r == relative and a == to and dx == x and dy == y then return end
    frame:ClearAllPoints()
    frame:SetPoint(point, relative, to, x, y)
end

LayoutMapHeader = function()
    if not panZoneLabel:IsShown() then
        panZoneLabel.headerDepth = 0
        panZoneLabel.room = nil
        return
    end
    local edge, fullWidth = VisibleCanvasWidth()
    local scale = panZoneLabel:Layout(math.max(1, edge - 2 * coordinateInset), coordinateCanvas)
    if edge == fullWidth then
        AnchorMapFrame(panZoneLabel, "TOP", coordinateCanvas, "TOP", 0, -8 / scale)
    else
        AnchorMapFrame(panZoneLabel, "TOP", coordinateCanvas, "TOPLEFT", edge / (2 * scale), -8 / scale)
    end
end

hint:SetFrameStrata("DIALOG")
hint:SetFrameLevel(map:GetFrameLevel() + 5)

hooksecurefunc(map, "StartMoving", function() mapDragging = true end)
hooksecurefunc(map, "StopMovingOrSizing", function() mapDragging = false end)

local function SetMapPrompts(prompts, layout)
    hint.prompts, hint.promptLayout = prompts, layout
    local scale = hint:GetEffectiveScale()
    local width = map:GetWidth() * map:GetEffectiveScale() / scale
    local bottom, screenBottom = map:GetBottom(), UIParent:GetBottom()
    local room = bottom and screenBottom
        and (bottom * map:GetEffectiveScale() - screenBottom * UIParent:GetEffectiveScale()) / scale
    local edge = VisibleCanvasWidth()
    local canvasHeight = coordinateCanvas:GetHeight() * coordinateCanvas:GetEffectiveScale() / scale
    local availableHeight = math.max(1, canvasHeight - (panZoneLabel.headerDepth or 0) - 6)
    local fields = {width, edge, availableHeight, room or "unknown", layout}
    local pad = layout == "padPan"
    local fullscreen, legend, legendWidth, legendHeight
    if pad then
        fullscreen = map.IsMaximized and map:IsMaximized()
        legend = map.worldMapFooter and map.worldMapFooter.inputLegend
        local legendScale = legend and legend:GetEffectiveScale() / scale or 1
        legendWidth = legend and legend:GetWidth() * legendScale or 0
        -- Reserve a standard 24-unit icon plus padding while Blizzard builds its legend.
        legendHeight = math.max(44, legend and legend:GetHeight() or 0) * legendScale
        fields[#fields + 1] = fullscreen and "full" or "window"
        fields[#fields + 1] = legendWidth
        fields[#fields + 1] = legendHeight
    end
    for _, prompt in ipairs(prompts) do
        fields[#fields + 1] = table.concat({prompt[1], prompt[2], prompt[3], prompt.slot or "",
            prompt.disabled and "1" or "0", prompt.reserve or ""}, "\031")
    end
    local signature = table.concat(fields, "\030")
    if signature == mapPromptSignature and hint.padLegend == legend then return end
    mapPromptSignature = signature
    hint.padLegend = legend
    hint:SetPadStyle(pad)
    if pad then
        -- Stack our frame outside Blizzard's legend, which can move when clamped
        -- to the screen. Only change CQ anchors, never the active input legend.
        local rowsHeight, naturalWidth = mapFooter:SetPrompts(prompts, legendWidth, layout)
        local fit = math.min(1, math.max(1, width) / naturalWidth)
        local height = (rowsHeight + 7) * fit
        mapFooter:SetScale(fit)
        hint:SetSize(naturalWidth * fit, height)
        local gap = 6
        if not fullscreen and room and room >= legendHeight + gap + height then
            AnchorMapFrame(hint, "TOPLEFT", legend or map, "BOTTOMLEFT", 0, legend and -gap or -legendHeight - gap)
        elseif legend then
            AnchorMapFrame(hint, "BOTTOM", legend, "TOP", 0, gap)
        else
            local offset = fullscreen and 20 + legendHeight or math.max(0, legendHeight - (room or 0))
            AnchorMapFrame(hint, "BOTTOM", map, "BOTTOM", 0, offset + gap)
        end
        return
    end
    local height = mapFooter:SetPrompts(prompts, width, layout) + 7
    if not room or room >= height + 6 then
        mapFooter:SetScale(1)
        hint:SetHeight(height)
        -- Let the frame anchors track both map edges during the sidebar animation.
        local anchor, relative, _, _, offsetY = hint:GetPoint(1)
        if anchor ~= "TOPLEFT" or relative ~= map or offsetY ~= -6 then
            hint:ClearAllPoints()
            hint:SetPoint("TOPLEFT", map, "BOTTOMLEFT", 0, -6)
            hint:SetPoint("TOPRIGHT", map, "BOTTOMRIGHT", 0, -6)
        end
    else
        -- Keep the same layout at the canvas edge, clear of the quest list and corner buttons.
        local innerWidth = math.max(1, edge - 2 * coordinateInset)
        local layoutWidth = math.max(innerWidth, math.min(540, width))
        if layoutWidth ~= width then height = mapFooter:SetPrompts(prompts, layoutWidth, layout) + 7 end
        local fit = math.min(1, innerWidth / layoutWidth, availableHeight / height)
        mapFooter:SetScale(fit)
        hint:SetSize(layoutWidth * fit, height * fit)
        AnchorMapFrame(hint, "BOTTOM", coordinateCanvas, "BOTTOMLEFT", edge / 2, 0)
    end
end

local function UpdatePanHints(view, freshZone)
    local point, remove = GetPanMarkerAction(view, freshZone)
    local markerLabel = remove and "Remove marker" or "Place marker"
    local clearReady = clearHold.readyAt and GetTime() >= clearHold.readyAt
    local id = GetPinQuest(panTargetNode)
    local focused = GetQuestFocusState(id)
    local dungeon = not id and addon.IsQuestieReady() and GetPinDungeons(panTargetNode)
    local hasTarget = panTargetNode ~= nil
    local canTooltip = hasTarget and (id or not (padPan and padPan.native) or GetPadPinEnter(panTargetNode))
    local prompts = {
        {"PADLSTICKAXIS", "LS", "Pan"},
        {"PADRSTICKAXIS", "RS", "Zoom"},
        {panMarkerKey, "L3", markerLabel, reserve = "Remove marker", disabled = not point},
        {panKey, "R3", "Exit pan"},
        {panClearKey, "LB", clearReady and "Release to clear" or "Hold: clear all pins",
            indicator = clearHold, reserve = clearReady and "Hold: clear all pins" or "Release to clear"},
        padPan and padPan.native and {questActionsKey, "RB", "Console Quest"}
            or {questActionsKey, "RB", "Actions", disabled = not CanOpenPinQuestPanel(id)},
        {panTooltipKey, "LT", panHover and panHover.mode == "normal" and "Hide tooltip" or "Tooltip",
            reserve = "Hide tooltip", disabled = not canTooltip},
        {panExpandedTooltipKey, "RT", panHover and panHover.mode == "expanded" and "Hide expanded" or "Expanded tooltip",
            reserve = "Expanded tooltip", disabled = not id},
        {questDetailsKey, "A", dungeon and journalTitles.dungeons or "Details",
            reserve = journalTitles.dungeons, disabled = not (dungeon or CanOpenPinQuestPanel(id))},
        {questFocusKey, "X", QuestFocusLabel(focused), reserve = "Unfocus", disabled = focused == nil},
    }
    if padPan and padPan.native then
        table.remove(prompts, 4)
    else
        prompts[#prompts + 1] = {panCenterKey, "Y", "Center pin", disabled = not hasTarget}
    end
    prompts[#prompts + 1] = {mapBackKey, "B", "Back"}
    SetMapPrompts(prompts, padPan and padPan.native and "padPan" or "pan")
end

local function AddCursorPrompt(prompts, setting, defaultKey, fallback, label)
    local db = cursorAPI.GetData and cursorAPI:GetData()
    local key = defaultKey
    if db then key = db("Settings/" .. setting) end
    -- ConsolePort can bind a chord or another button already present on the map.
    -- Keep the action in its own cell while showing the configured binding.
    if key then prompts[#prompts + 1] = {key, key == defaultKey and fallback or key, label, slot = defaultKey} end
end

local cursor = ConsolePortCursor
local cursorState = {db = cursorAPI and cursorAPI.GetData and cursorAPI:GetData()}
local cursorLayers = cursorState.db and cursorState.db.Layers
local mapCursorBindings

-- Compare the visible icon rectangles in screen pixels. OpenMap can scale each
-- layer separately, and a grouped quest tooltip may include much farther pins.
function cursorState.FindEntrance(pin)
    local stitch = OpenMap and OpenMap.MapStitch
    local scroll = map.ScrollContainer
    if not (pin and scroll and OpenMapAPI and stitch and stitch.GetPinSet and addon.IsQuestieReady()) then return end
    local set = stitch.GetPinSet("dungeons")
    if not (set and type(set.pins) == "table" and set.frame and set.frame:IsVisible()) then return end
    local x, y, w, h = ScreenRect(pin)
    local sx, sy, sw, sh = ScreenRect(scroll)
    if not (x and sx) then return end
    local left, right = math.max(x, sx), math.min(x + w, sx + sw)
    local bottom, top = math.max(y - h, sy - sh), math.min(y, sy)
    if left >= right or bottom >= top then return end
    local nearest, best
    for _, entrance in ipairs(set.pins) do
        if entrance:IsVisible() and entrance:IsMouseEnabled() and entrance:GetEffectiveAlpha() > 0 then
            local ex, ey, ew, eh = ScreenRect(entrance)
            if ex and ex < right and ex + ew > left and ey > bottom and ey - eh < top then
                local distance = (ex + ew / 2 - x - w / 2)^2 + (ey - eh / 2 - y + h / 2)^2
                if (not best or distance < best) and GetPinDungeons(entrance) then
                    nearest, best = entrance, distance
                end
            end
        end
    end
    return nearest
end

function cursorState.ClearEntrance()
    local node = cursorState.overlapNode
    if node and node.OnSpecialClick == cursorState.OpenEntrance then node.OnSpecialClick = nil end
    cursorState.overlapNode, cursorState.entrance = nil, nil
end

local function BindMapCursorClick(key, button)
    local trigger = button == "MapTrigger"
    if cursorLayers then
        -- Above gameplay bindings, below ConsolePort's own cursor clicks and navigation.
        cursorLayers:Claim(mapCursorBindings, trigger and "OVERRIDE" or "MODAL", key, "click", mapCursorBindings, button)
    else
        local db = cursorState.db
        if trigger and CanUseCursor() and db and (db("Settings/UICursorLeftClick") == key
            or db("Settings/UICursorRightClick") == key or db("Settings/UICursorSpecial") == key
            or db("Settings/UICursorCancel") == key) then return end
        SetOverrideBindingClick(mapCursorBindings, not trigger, key, mapCursorBindings:GetName(), button)
    end
end

SetMapCursorBindings = function(mode)
    if mode ~= "pin" and cursorState.overlapNode then cursorState.ClearEntrance() end
    if not mapCursorBindings or mode == cursorState.mode or InCombatLockdown() then return end
    if cursorState.mode then
        if cursorLayers then
            cursorLayers:ReleaseAll(mapCursorBindings)
        else
            ClearOverrideBindings(mapCursorBindings)
        end
    end
    cursorState.mode = mode
    if not mode then return end
    -- A short tap of an emulated modifier can also fire Interact on release.
    -- Consume just that binding, leaving Shift tooltip updates and chords intact.
    for _, key in ipairs({panTooltipKey, panExpandedTooltipKey}) do
        if mode ~= "pointer" or not GetCVar or (GetCVar("GamePadCursorLeftClick") ~= key
            and GetCVar("GamePadCursorRightClick") ~= key) then
            BindMapCursorClick(key, "MapTrigger")
        end
    end
    if mode == "row" then
        BindMapCursorClick(questRowMenuKey, "RightButton")
        BindMapCursorClick(questFocusKey, "MiddleButton")
    elseif mode == "pin" then
        BindMapCursorClick(questDetailsKey, "LeftButton")
        BindMapCursorClick(questActionsKey, "RightButton")
        BindMapCursorClick(questFocusKey, "MiddleButton")
        if cursorLayers then
            cursorLayers:Claim(mapCursorBindings, "MODAL", mapBackKey, "binding", "TOGGLEWORLDMAP")
        else
            SetOverrideBinding(mapCursorBindings, true, mapBackKey, "TOGGLEWORLDMAP")
        end
    end
end

local function GetMapPointerMode()
    if not HasFreeMapCursor() then
        -- Forever leaves the soft cursor visible while focus is on the quest list.
        if SoftCursor and SoftCursor:IsShown() and InputUtil and InputUtil.IsGamepadUIEnabled
            and InputUtil.IsGamepadUIEnabled() and map.IsCanvasGamepadFocus and map:IsCanvasGamepadFocus() then
            if panInput:UsesNativePad() and not panInput:HasPadCanvasFocus() then return end
            return "soft"
        end
        return
    end
    -- A free pointer can be over a different window covering the map.
    if not map:IsMouseOver() then return end
    if GetMouseFoci then
        local ok, within = pcall(function() return IsWithin(GetMouseFoci()[1], map) end)
        if not ok or not within then return end
    end
    return "pointer"
end

local function GetMapCursorTarget(node)
    if not map:IsShown() or panInput:IsShown() or cursorState.panel or InCombatLockdown()
        or (GameMenuFrame and GameMenuFrame:IsShown()) or (SpellIsTargeting and SpellIsTargeting()) then return end
    local pointer
    if cursorAPI and cursorAPI:IsCursorActive() then
        if not node or ConsolePort:GetCursorNode() ~= node or not node:IsVisible() then return end
    else
        pointer = GetMapPointerMode()
        if not pointer then return end
    end
    local view = OpenMap and OpenMap.GetModule and OpenMap:GetModule("worldmap")
    if GetOpenMenu() or GetCurrentKeyBoardFocus() or (view and view.MenuShown and view.MenuShown()) then return end
    if pointer then return pointer end
    if not islandNotice:IsShown() then
        if node.Click and IsQuestRow(node, GetQuestList()) then return "row", node.questID end
        local id, name, _, pin = GetPinQuest(node)
        if id then return "pin", id, name, pin end
    end
    if IsWithin(node, map) then return "map" end
end

local function OpenControllerMapPanel(scope, validate, open, restore)
    if InCombatLockdown() or not scope then return end
    addon.CancelCenteredQuestPin()
    C_Timer.After(0, function()
        if InCombatLockdown() or not (map:IsShown() and scope:IsVisible()) or (validate and not validate()) then return end
        local cursor = ConsolePortCursor
        local hadCursor = ConsolePort:IsCursorActive() and cursor and cursor.SetEnabled
        local function ReleaseCursor(leavingForAction)
            cursorState.panel = nil
            if ConsolePort.SetCursorObstructor then ConsolePort:SetCursorObstructor(scope, false) end
            if InCombatLockdown() then return end
            C_Timer.After(0, function()
                if not map:IsShown() or InCombatLockdown() or (GameMenuFrame and GameMenuFrame:IsShown()) then return end
                if hadCursor then cursor:SetEnabled(true) end
                restore(leavingForAction)
            end)
        end
        if open(ReleaseCursor) then
            cursorState.panel = true
            SetMapCursorBindings(nil)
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

function cursorState.OpenEntrance(node)
    if node ~= cursorState.overlapNode then return end
    local entrance, questID = cursorState.entrance, GetPinQuest(node)
    local instances = entrance.instances
    OpenControllerMapPanel(map, function()
        -- Both pins can be recycled or move during the deferred panel open.
        local mode, id, _, pin = GetMapCursorTarget(node)
        return mode == "pin" and id == questID and node == cursorState.overlapNode
            and entrance.instances == instances and cursorState.FindEntrance(pin) == entrance
    end, function(onClose)
        return addon.OpenWorldMapDungeonQuests(GetPinDungeons(entrance), onClose)
    end, function(leavingForAction)
        if not leavingForAction and CanUseCursor() and not GetOpenMenu() and GetPinQuest(node) == questID then
            ConsolePort:SetCursorNodeIfActive(node, true)
        end
    end)
end

function cursorState.UpdateEntrance(node, pin)
    local entrance
    if pin and (not node.OnSpecialClick or node.OnSpecialClick == cursorState.OpenEntrance)
        and not node:GetAttribute("nodespecialclick") then
        entrance = cursorState.FindEntrance(pin)
    end
    if cursorState.overlapNode and (not entrance or node ~= cursorState.overlapNode) then
        cursorState.ClearEntrance()
    end
    if not entrance then return end
    if cursorState.overlapNode == node and cursorState.entrance == entrance
        and node.OnSpecialClick == cursorState.OpenEntrance then return true end
    cursorState.overlapNode, cursorState.entrance = node, entrance
    node.OnSpecialClick = cursorState.OpenEntrance
    return true
end

local function LayoutIslandNotice()
    local natural = math.ceil(islandNotice:GetUnboundedStringWidth())
    local edge = VisibleCanvasWidth()
    local room = math.max(1, edge - 2 * coordinateInset)
    local width = math.max(1, math.min(natural, room - 28))
    if not islandNotice:IsShown() or islandNotice:GetWidth() ~= width then
        hint:SetPadStyle(false)
        hint.panel:Show()
        mapFooter:Hide()
        islandNotice:SetWidth(width)
        islandNotice:Show()
        mapPromptSignature = nil
        hint:SetSize(math.min(room, width + 28), math.max(32, islandNotice:GetStringHeight() + 12))
    end
    local x = (edge - math.min(room, width + 28)) / 2
    AnchorMapFrame(hint, "BOTTOMLEFT", coordinateCanvas, "BOTTOMLEFT", x, 0)
end

-- Combat can refresh the map header without touching prompts, bindings or pan input.
local function UpdateMapReadouts(view)
    local mapID = map:GetMapID()
    UpdatePlayerReadout()
    if not (view and panInput:IsShown()) then
        diamondCoordinates:Hide()
        local title, zoneID
        local showName = readouts.Visible("mapZoneText")
        if showName or readouts.Visible("mapQuestCounts") then
            local display = addon.GetOpenMapDisplay(OpenMapAPI)
            local module = OpenMap and OpenMap.GetModule and OpenMap:GetModule("worldmap")
            local camera = display == "stitched" and OpenMapAPI.GetView or display == "pad" and module and module.ViewNow
            zoneID = mapID
            if camera and OpenMapAPI.MapAt then
                local x, y = camera()
                if IsMapValue(x, "number") and IsMapValue(y, "number") then
                    local centerID = OpenMapAPI.MapAt(x, y)
                    if IsMapValue(centerID, "number") then zoneID = centerID end
                end
            end
            if showName then title = ZoneTitle(camera and module, zoneID) end
        end
        ShowZone(title, zoneID)
    end
    return mapID
end

local function UpdateHint()
    if mapDragging then return end
    readouts.SuppressOpenMap(readouts.Enabled("mapZoneBanner"))
    if InCombatLockdown() then return UpdateMapReadouts(nil) end
    local view, display = GetPanView()
    if view then AnchorPanButton() end
    panButton:SetShown(view ~= nil and not panQuestPanel)
    local panAvailable = not not CanUsePanShortcut()
    panShortcut:SetShown(panAvailable)
    if panQuestPanel then
        SetMapCursorBindings(nil)
        panZoneLabel:Hide()
        playerCoordinates:Hide()
        hint:Hide()
        return
    end

    local mapID = UpdateMapReadouts(view)
    if IsMapValue(mapID, "number") and mapID == 2521 and not addon.GetOpenMapDisplay(OpenMapAPI) then
        LayoutIslandNotice()
        SetMapCursorBindings(GetMapCursorTarget(CanUseCursor() and ConsolePort:GetCursorNode()))
        hint:Show()
        return
    elseif islandNotice:IsShown() then
        islandNotice:Hide()
        mapFooter:Show()
    end
    if panInput:IsShown() and view then
        SetMapCursorBindings(nil)
        local freshZone = UpdatePanMapInfo(view)
        mapFooter:Show()
        UpdatePanHints(view, freshZone)
        hint:Show()
        return
    end

    local prompts = {}
    local node = CanUseCursor() and not GetOpenMenu() and ConsolePort:GetCursorNode()
    local mode, id, _, pin = GetMapCursorTarget(node)
    SetMapCursorBindings(mode)
    if mode == "row" then
        local focused = GetQuestFocusState(id)
        prompts[#prompts + 1] = {questRowMenuKey, "LB", "Quest menu"}
        prompts[#prompts + 1] = {questFocusKey, "X", QuestFocusLabel(focused), disabled = focused == nil}
        AddCursorPrompt(prompts, "UICursorSpecial", "PAD4", "Y", "Details")
    elseif mode == "pin" then
        if CanOpenPinQuestPanel(id) then
            prompts[#prompts + 1] = {questDetailsKey, "A", "Details"}
            prompts[#prompts + 1] = {questActionsKey, "RB", "Actions"}
        end
        local focused = GetQuestFocusState(id)
        if focused ~= nil then prompts[#prompts + 1] = {questFocusKey, "X", QuestFocusLabel(focused)} end
        if cursorState.UpdateEntrance(node, pin) then
            AddCursorPrompt(prompts, "UICursorSpecial", "PAD4", "Y", journalTitles.dungeons)
        end
        prompts[#prompts + 1] = {mapBackKey, "B", "Back"}
    elseif node then
        if node == panButton and CanOpenPanSettings() then
            AddCursorPrompt(prompts, "UICursorRightClick", "PAD3", "X", journalTitles.settings)
        elseif node.OnSpecialClick == OpenPinDungeonQuests and addon.IsQuestieReady() and GetPinDungeons(node) then
            AddCursorPrompt(prompts, "UICursorSpecial", "PAD4", "Y", journalTitles.dungeons)
        end
    end
    if panAvailable or (view and #prompts == 0 and not (display == "pad" and panInput:UsesNativePad())) then
        prompts[#prompts + 1] = {panKey, "R3", "Pan mode", disabled = not panAvailable}
    end
    local show = #prompts > 0
    mapFooter:SetShown(show)
    if show then SetMapPrompts(prompts, "compact") end
    hint:SetShown(not not show)
end

-- Resize notifications can arrive in batches before the map and its canvas finish layout.
local resizePending = false
local function QueueMapLayout()
    resizePending = true
    panButtonPeers.count = nil
end
map:HookScript("OnSizeChanged", QueueMapLayout)
if coordinateCanvas ~= map then coordinateCanvas:HookScript("OnSizeChanged", QueueMapLayout) end
do
    local log = GetQuestLog()
    if log then
        log:HookScript("OnShow", QueueMapLayout)
        log:HookScript("OnHide", QueueMapLayout)
        log:HookScript("OnSizeChanged", QueueMapLayout)
    end
end

-- OpenMap glides to its entrance pin. On the plain Blizzard map, mark the
-- same point on the canvas without replacing a user's waypoint or focus.
do
    local entrancePoint, entranceMarker
    function addon.MarkDungeonEntrance(point)
        if entranceMarker then entranceMarker:Hide() end
        entrancePoint = point and {mapID = point.mapID, x = point.x, y = point.y}
        if entrancePoint then
            local request = entrancePoint
            -- The map can open asynchronously. Do not mark an unrelated later visit.
            C_Timer.After(1, function()
                if entrancePoint == request and not (entranceMarker and entranceMarker:IsShown()) then
                    entrancePoint = nil
                end
            end)
        end
    end

    function addon.UpdateDungeonEntrance()
        local point = entrancePoint
        if not point then return end
        if InCombatLockdown() or addon.GetOpenMapDisplay(OpenMapAPI) or not map.GetCanvas then
            return addon.MarkDungeonEntrance(nil)
        end
        local id = map:GetMapID()
        if not IsMapValue(id, "number") or id ~= point.mapID then
            if entranceMarker and entranceMarker:IsShown() then addon.MarkDungeonEntrance(nil) end
            return
        end
        local canvas = map:GetCanvas()
        if not canvas then return end
        local width, height = canvas:GetWidth(), canvas:GetHeight()
        if not IsMapValue(width, "number") or not IsMapValue(height, "number") or width <= 0 or height <= 0 then return end
        if not entranceMarker then
            entranceMarker = addon.CreateFrame("Frame", "DungeonEntrance", canvas)
            entranceMarker:EnableMouse(false)
            entranceMarker:SetFrameLevel(canvas:GetFrameLevel() + 20)
            local icon = entranceMarker:CreateTexture(nil, "OVERLAY")
            icon:SetAllPoints()
            addon.SetJournalIconTexture(icon, addon.GetJournalIcon("dungeon"))
        end
        local scale, canvasScale = map:GetEffectiveScale(), canvas:GetEffectiveScale()
        if not IsMapValue(scale, "number") or not IsMapValue(canvasScale, "number") or canvasScale <= 0 then return end
        local size = 28 * scale / canvasScale
        if entranceMarker:IsShown() and point.width == width and point.height == height and point.size == size then return end
        point.width, point.height, point.size = width, height, size
        entranceMarker:SetSize(size, size)
        entranceMarker:ClearAllPoints()
        entranceMarker:SetPoint("CENTER", canvas, "TOPLEFT", width * point.x, -height * point.y)
        entranceMarker:Show()
    end
end

local hintElapsed = 0
-- Match the lifetime of the controller cursor. Blizzard handles Back and
-- focus changes. A journal opened from a pin keeps its own Back action.
function panInput:HasNativeMapFocus()
    return self:UsesNativePad() and self:HasPadCanvasFocus()
        and (not SoftCursor or SoftCursor:IsShown()) and not HasFreeMapCursor()
        and not (map.IsQuestFocused and map:IsQuestFocused()) and not (map.IsQuestDetailsFocused and map:IsQuestDetailsFocused())
        and not (SpellIsTargeting and SpellIsTargeting()) and not GetCurrentKeyBoardFocus() and not GetOpenMenu()
        and not cursorState.panel and select(2, GetPanView()) == "pad"
end

function panInput:UpdatePadFocus()
    if padQuest.id then
        if not self:UsesNativePad() or map.isFocused == false or addon.GetOpenMapDisplay(OpenMapAPI) ~= "pad" then
            padQuest:Clear()
        elseif padQuest.point then
            local marker = padQuest.marker
            -- Blizzard's quest list can move the view to another quest before
            -- D-pad Left. Never select a marker left behind off the reticle.
            local _, _, x, y = OpenMapAPI.GetPadMap()
            if not padPan and IsNormalizedMapPoint(x, y)
                and not SameQuestLocation(x, y, padQuest.point.u, padQuest.point.v) then
                padQuest:Clear()
            elseif marker:IsShown() then
                local size = 24 * map:GetEffectiveScale() / marker:GetEffectiveScale()
                if math.abs(marker:GetWidth() - size) > 0.1 then marker:SetSize(size, size) end
            end
        end
    end
    if panQuestPanel then return end
    -- OpenMap polls the right stick even with pan off. Hold the view from
    -- the map's update script so Blizzard keeps exclusive menu navigation.
    if self:HasPadFilter() then
        if padPan and padPan.native then StopMapPan(false) end
        local view, display = GetPanView()
        if display ~= "pad" then
            self.filterView = nil
            return
        end
        if not self.filterView then
            local x, y, zoom = view.ViewNow()
            if not (x and y and zoom) then return end
            self.filterView = {x = x, y = y, zoom = zoom}
        end
        local held = self.filterView
        return self:ApplyPadView(view, held.x, held.y, held.zoom)
    end
    local held = self.filterView
    self.filterView = nil
    if not self:HasNativeMapFocus() then
        if padPan and padPan.native then StopMapPan(false) end
        return
    end
    if not self:IsShown() and StartMapPan(not held, held) then UpdateHint() end
end

map:HookScript("OnUpdate", function(_, elapsed)
    panInput:UpdatePadPointer()
    -- Native hover can start with the journal or menu covering the map.
    if QuestieGamepadMapTooltip ~= QuestieIcons.padTooltip
        and (panInput:IsShown() or (GameMenuFrame and GameMenuFrame:IsShown())) then
        QuestieIcons.HidePadTooltip()
    end
    local combat = InCombatLockdown()
    if combat then
        panButtonDown, panEnteredOnPress = nil, nil
    elseif resizePending then
        resizePending = false
        if not panQuestPanel then LayoutMapHeader() end
        if hint:IsShown() then
            if islandNotice:IsShown() then
                LayoutIslandNotice()
            elseif hint.prompts then
                SetMapPrompts(hint.prompts, hint.promptLayout)
            end
        end
    end
    if mapDragging then return end
    if not combat then
        panInput:UpdatePadFocus()
        if panInput.listInput then panInput.listInput:UpdateFocus() end
        PollPanButton()
    end
    hintElapsed = hintElapsed + elapsed
    if hintElapsed < 0.1 then return end
    hintElapsed = 0
    addon.UpdateDungeonEntrance()
    if not combat then RefreshPanExitNode() end
    UpdateHint()
end)
map:HookScript("OnShow", function()
    panInput:UpdatePadPointer()
    UpdateHint()
end)
local function CloseMapTooltip()
    QuestieIcons.HidePadTooltip()
    if not addon.HideMapTooltip then return end
    addon.HideMapTooltip()
    -- Cursor restoration can show a tooltip later in the same frame.
    C_Timer.After(0, function()
        if not map:IsShown() or (GameMenuFrame and GameMenuFrame:IsShown()) then
            QuestieIcons.HidePadTooltip()
            addon.HideMapTooltip()
        end
    end)
end
if GameMenuFrame then
    GameMenuFrame:HookScript("OnShow", function()
        if map:IsShown() then
            SetMapCursorBindings(nil)
            if panHover and panHover.tooltip then SetPanHover(nil) end
            CloseMapTooltip()
        end
    end)
end
if InputDeviceIconSetManager and InputDeviceIconSetManager.RegisterActiveInputDeviceIconSetUpdatedCallback then
    InputDeviceIconSetManager:RegisterActiveInputDeviceIconSetUpdatedCallback(function()
        mapPromptSignature = nil
        if map:IsShown() then UpdateHint() end
    end)
end
map:HookScript("OnHide", function()
    if panInput.listInput then panInput.listInput:Hide() end
    padQuest:Clear()
    addon.MarkDungeonEntrance(nil)
    panButtonPeers.count = nil
    readouts.SuppressOpenMap(false)
    playerCoordinates:Hide()
    panZoneLabel:Hide()
    mapDragging = false
    panButtonDown, panEnteredOnPress = nil, nil
    SetMapCursorBindings(nil)
    StopMapPan(false)
    panInput.filterView = nil
    panInput:UpdatePadPointer(true)
    panButton:Hide()
    panShortcut:Hide()
    hint:Hide()
    addon.CancelCenteredQuestPin()
    CloseMapTooltip()
end)

local SetupQuestDetails
panInput:RegisterEvent("PLAYER_REGEN_DISABLED")
panInput:RegisterEvent("PLAYER_REGEN_ENABLED")
panInput:RegisterEvent("PLAYER_LOGOUT")
panInput:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        if InCombatLockdown() then return end
        if panTarget:GetParent() ~= panInput then HidePanTarget() end
        UpdatePanButton()
        for frame, cancel in pairs(deferredMenuResets) do
            if frame.OnCancelClick == cancel then frame.OnCancelClick = nil end
            deferredMenuResets[frame] = nil
        end
        if map:IsShown() then
            if SetupQuestDetails then SetupQuestDetails() end
            UpdateHint()
        end
        return
    end
    if panInput.listInput then panInput.listInput:Hide() end
    padQuest:Clear()
    panButtonDown, panEnteredOnPress = nil, nil
    StopMapPan(false)
    panInput.filterView = nil
    if event == "PLAYER_LOGOUT" then panInput:UpdatePadPointer(true) end
    panShortcut:Hide()
    panButton:Hide()
    hint:Hide()
    addon.CancelCenteredQuestPin()
    if event == "PLAYER_REGEN_DISABLED" and map:IsShown() then
        UpdateMapReadouts(nil)
    else
        readouts.SuppressOpenMap(false)
        playerCoordinates:Hide()
        panZoneLabel:Hide()
    end
end)

-- Own the temporary bindings so ConsolePort's cursor bindings can resume when focus leaves a quest row or pin.
mapCursorBindings = addon.CreateFrame("Button", "MapCursorBindings", UIParent,
    "SecureHandlerStateTemplate")
mapCursorBindings:Hide()
mapCursorBindings:RegisterForClicks("AnyUp")
if cursorLayers then mapCursorBindings:SetFrameRef("layers", cursorLayers) end
function mapCursorBindings:ForgetBindings()
    cursorState.ClearEntrance()
    cursorState.mode = nil
end
mapCursorBindings:SetAttribute("_onstate-combat", [[
    if newstate == "combat" then
        local layers = self:GetFrameRef("layers")
        if layers then
            layers:RunAttribute("ReleaseAll", self:GetName())
        else
            self:ClearBindings()
        end
        self:CallMethod("ForgetBindings")
    end
]])
RegisterStateDriver(mapCursorBindings, "combat", "[combat] combat; nocombat")

if not cursorAPI then
    if ConsolePort then return end

    -- Keep Blizzard's focus on the list or canvas. Consume a button only
    -- when our panel opens, without changing native clicks or bindings.
    local input = addon.CreateFrame("Frame", "MapQuestListInput", map)
    panInput.listInput = input
    input:Hide()
    input:SetFrameStrata("HIGH")
    input:EnableGamePadButton(true)
    input:SetPropagateKeyboardInput(true)

    function input:MapFocus()
        if InCombatLockdown() or not panInput:UsesNativePad() or not map:IsShown() or map.isFocused == false
            or panInput:IsShown() or panQuestPanel or cursorState.panel or GetCurrentKeyBoardFocus() or GetOpenMenu()
            or (GameMenuFrame and GameMenuFrame:IsShown()) or HasFreeMapCursor()
            or (SpellIsTargeting and SpellIsTargeting()) then return end
        if not (map.IsQuestFocused and SmartNavigation and SmartNavigation.GetCurrentButton
            and SmartNavigation.GetActiveFrame and SmartNavigation:GetActiveFrame() == map) then return end
        if map:IsQuestFocused() then return "list" end
        local log = GetQuestLog()
        if map.GetHoveredPin and panInput:HasPadCanvasFocus() and (not SoftCursor or SoftCursor:IsShown())
            and not (map.IsQuestDetailsFocused and map:IsQuestDetailsFocused())
            and not (log and log.DetailsFrame and log.DetailsFrame:IsShown())
            and not addon.GetOpenMapDisplay(OpenMapAPI) then
            -- Match Blizzard's GamepadMapUp target exactly. X on other pins
            -- or empty space keeps its waypoint and map navigation actions.
            local pin = map:GetHoveredPin()
            if pin and pin.pinTemplate == "QuestPinTemplate" then return "pin", pin end
        end
    end

    function input:QuestRow(id)
        if not (IsMapValue(id, "number") and id > 0 and QuestLogQuests_GetQuestButton) then return end
        local row = QuestLogQuests_GetQuestButton(id)
        if IsQuestRow(row, GetQuestList()) and row.questID == id then return row end
    end

    function input:HeaderTitle(row, list)
        if row and row.buttonContext == "ButtonContext_QuestLogHeader" and row:IsVisible()
            and list and IsWithin(row, list) then
            local title = row:GetText()
            if IsMapValue(title, "string") and title ~= "" then return title end
        end
    end

    function input:HeaderRow(title)
        local list = GetQuestList()
        local pool = list and list.headerFramePool
        if not pool then return end
        for row in pool:EnumerateActive() do
            if self:HeaderTitle(row, list) == title then return row end
        end
    end

    function input:SelectedRow()
        if SmartNavigation_IsCurrentButtonClickable and not SmartNavigation_IsCurrentButtonClickable() then return end
        local row = SmartNavigation:GetCurrentButton()
        local list = GetQuestList()
        if IsQuestRow(row, list) then return row end
        local title = self:HeaderTitle(row, list)
        if title then return row, title end
    end

    function input:OpenPanel(journal)
        local selected, title = self:SelectedRow()
        if not selected or (title and not journal) then return end
        local id = selected.questID
        if not title and (selected ~= self:QuestRow(id) or not addon.IsQuestInLog(id)) then return end
        local function OnClose(leavingForAction)
            cursorState.panel = nil
            if leavingForAction then return end
            -- The list can recycle buttons while a panel is open.
            C_Timer.After(0, function()
                if self:MapFocus() ~= "list" then return end
                local row
                if title then row = self:HeaderRow(title) else row = self:QuestRow(id) end
                if row and row ~= SmartNavigation:GetCurrentButton() and SmartNavigation.SetTargetButtonForFrame then
                    SmartNavigation:SetTargetButtonForFrame(map, row)
                end
            end)
        end
        if journal then
            if not addon.OpenWorldMapJournal(OnClose) then return end
        elseif not addon.OpenWorldMapQuestDetails(id, nil, OnClose, false) then
            return
        end
        cursorState.panel = true
        if GameTooltip and not GameTooltip:IsForbidden() and GameTooltip:IsOwned(selected) then
            GameTooltip:Hide()
        end
        return true
    end

    function input:OpenHoveredQuest(pin)
        local id = GetPinQuest(pin)
        if not id then return end
        local function OnClose()
            cursorState.panel = nil
        end
        -- Use logged-quest details so a stale pin cannot open an offer.
        if not addon.OpenWorldMapQuestDetails(id, nil, OnClose, false) then return end
        cursorState.panel = true
        if GameTooltip and not GameTooltip:IsForbidden() and GameTooltip:IsOwned(pin) then
            GameTooltip:Hide()
        end
        return true
    end

    -- A separate visual legend follows Blizzard's footer without registering
    -- bindings or changing the buttons SmartNavigation visits.
    function input:UpdateJournalPrompt(onList)
        local footer = map.questLogFooter and map.questLogFooter.inputLegend
        local legend = self.journalLegend
        if not (onList and footer and footer:IsVisible() and self:SelectedRow()) then
            if legend and legend:IsShown() then legend:Hide() end
            return
        end
        if not legend then
            if not (InputPromptLegends and InputPromptLegends.CreateInputLegend) then return end
            legend = InputPromptLegends.CreateInputLegend(self, "journalLegend", false)
            local prompt = legend:GetOrCreatePromptFrameUsingTemplateAndInputs("StandardOneIcon", {questActionsKey})
            prompt:SetPromptText("Console Quest")
            prompt:EnablePrompt()
            prompt:Show()
            legend:InitializePrompts()
        end
        if self.journalAnchor ~= footer then
            legend:ClearAllPoints()
            legend:SetPoint("RIGHT", footer, "LEFT", -4, 0)
            -- The default legend level puts its top edge behind the map border.
            -- Match the visible slots, which Blizzard layers above the focus glow.
            local slot, native = legend.promptContainerFrame, footer.promptContainerFrame
            if slot and native then
                slot:SetFrameStrata(native:GetFrameStrata())
                slot:SetFrameLevel(native:GetFrameLevel())
            end
            self.journalAnchor = footer
        end
        if not legend:IsShown() then legend:Show() end
    end

    input:SetScript("OnGamePadButtonDown", function(self, key)
        if InCombatLockdown() then return end
        self:SetPropagateKeyboardInput(true)
        if key ~= questDetailsKey and key ~= questActionsKey and key ~= questFocusKey then return end
        if IsShiftKeyDown() or IsControlKeyDown() or IsAltKeyDown() then return end
        local focus, pin = self:MapFocus()
        if focus == "pin" and key == questFocusKey then
            if self:OpenHoveredQuest(pin) then self:SetPropagateKeyboardInput(false) end
        elseif focus == "list" and key ~= questFocusKey then
            if self:OpenPanel(key == questActionsKey) then self:SetPropagateKeyboardInput(false) end
        end
    end)
    function input:UpdateFocus()
        local focus = self:MapFocus()
        if focus then
            if not self:IsShown() then
                self:SetPropagateKeyboardInput(true)
                self:Show()
            end
            self:UpdateJournalPrompt(focus == "list")
        elseif self:IsShown() then
            self:Hide()
        end
    end
    return
end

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
        if pin then return OpenPinQuestPanel(pin, questId, name, onClose, actions) end
        return addon.OpenWorldMapQuestDetails(questId, name, onClose, false, actions)
    end, function()
        if pin and CanUseCursor() and not GetOpenMenu() and GetPinQuest(pin) == questId then
            ConsolePort:SetCursorNodeIfActive(pin, true)
        else
            RestoreQuestCursor(list, questId)
        end
    end)
end

mapCursorBindings:SetScript("OnClick", function(_, button)
    if button == "MapTrigger" then return end
    local node = ConsolePort:GetCursorNode()
    local mode, id, name = GetMapCursorTarget(node)
    if not mode or mode ~= cursorState.mode then return end
    if button == "MiddleButton" then
        local focused, useQuestie = GetQuestFocusState(id)
        if focused ~= nil then ToggleQuestFocus(id, focused, useQuestie) end
    elseif mode == "row" then
        if button ~= "RightButton" then return end
        if C_QuestLog.IsQuestDisabledForSession and C_QuestLog.IsQuestDisabledForSession(id) then return end
        -- A shoulder button can also emulate Shift. Open the menu without invoking shift-click tracking.
        if QuestMapLogTitleButton_CreateContextMenu then
            QuestMapLogTitleButton_CreateContextMenu(node)
        else
            node:Click("RightButton")
        end
    else
        local actions = button == "RightButton"
        if CanOpenPinQuestPanel(id) then
            OpenControllerQuestDetails(GetQuestList(), id, name, node, actions)
        end
    end
end)

if cursor and cursor.Navigate then
    hooksecurefunc(cursor, "Navigate", addon.CancelCenteredQuestPin)
end
if cursor then
    cursor:HookScript("OnHide", function() SetMapCursorBindings(nil) end)
end
if cursor and cursor.SetClickButtonsForNode then
    hooksecurefunc(cursor, "SetClickButtonsForNode", function(_, node)
        local mode, _, _, pin = GetMapCursorTarget(node)
        SetMapCursorBindings(mode)
        if not CanUseCursor() then return end
        if mode == "pin" then return cursorState.UpdateEntrance(node, pin) end
        if GetPinDungeons(node) then
            if not (node.OnSpecialClick or node:GetAttribute("nodespecialclick")) then
                node.OnSpecialClick = OpenPinDungeonQuests
            end
            return
        elseif node and node.OnSpecialClick == OpenPinDungeonQuests then
            node.OnSpecialClick = nil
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
SetupQuestDetails = function()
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
        if addon.GetQuestWaypoint() then
            description:CreateButton("Clear Waypoint", function()
                if addon.ClearQuestWaypoint() then RestoreQuestCursor(list, questId) end
            end)
        end
        description:CreateButton("Quest Details (Journal)", function()
            OpenControllerQuestDetails(list, questId, name)
        end)
        AddMapMenuCancel(description, function() RestoreQuestCursor(list, questId) end)
    end)
end
