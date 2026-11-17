local _, addon = ...
local map = WorldMapFrame
if not (map and ConsolePort and ConsolePort.GetCursorNode and ConsolePort.SetCursorNodeIfActive) then return end
local hbdPins = QuestieLoader and QuestieLoader:ImportModule("HBDPins")
local questiePinTemplate = hbdPins and hbdPins.worldmapPinTemplate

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
    return map:IsShown() and ConsolePort:IsCursorActive() and not InCombatLockdown()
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

local function IsQuestRow(row, list)
    if not (row and list and row:IsVisible() and IsWithin(row, list)) then return false end
    local id = row.questID
    return not (issecretvalue and issecretvalue(id)) and type(id) == "number" and id > 0
end

local function GetPinQuest(node)
    if not node or not node:IsVisible() then return end
    local pin = node
    while pin and pin ~= map do
        local id, name
        if pin.pinTemplate == "QuestPinTemplate" and pin.GetQuestID and pin:GetMap() == map then
            id = pin:GetQuestID()
        elseif questiePinTemplate and pin.pinTemplate == questiePinTemplate and pin:GetMap() == map then
            local icon = pin.icon
            local info = icon and icon:IsVisible() and not icon.hidden and icon.data
            local quest = info and info.QuestData
            if quest then id, name = info.Id, quest.name end
        end
        if issecretvalue and issecretvalue(id) then return end
        if type(id) == "number" and id > 0 then return id, name end
        pin = pin:GetParent()
    end
end

local function SelectQuestPin(id, api, u, v)
    if not CanUseCursor() then return end
    local canvas, scroll = map:GetCanvas(), map.ScrollContainer
    local mapId = map:GetMapID()
    if not (canvas and scroll and mapId) then return end
    local x, y = api.MapFromWorld(mapId, u, v)
    local left, bottom, width, height = canvas:GetRect()
    local viewLeft, viewBottom, viewWidth, viewHeight = scroll:GetRect()
    if not (x and y and left and viewLeft) then return end

    local canvasScale, viewScale = canvas:GetEffectiveScale(), scroll:GetEffectiveScale()
    local targetX, targetY = (left + x * width) * canvasScale, (bottom + (1 - y) * height) * canvasScale
    local minX, minY = viewLeft * viewScale, viewBottom * viewScale
    local maxX, maxY = minX + viewWidth * viewScale, minY + viewHeight * viewScale
    local radiusSquared = (64 * viewScale) ^ 2
    local candidates = {}

    local function AddPins(template, useIcon)
        if not template then return end
        for pin in map:EnumeratePinsByTemplate(template) do
            local node = useIcon and pin.icon or pin
            if GetPinQuest(node) == id and not pin:GetAttribute("nodeignore")
                and not node:GetAttribute("nodeignore") then
                local pinX, pinY = node:GetCenter()
                if pinX and pinY then
                    local scale = node:GetEffectiveScale()
                    pinX, pinY = pinX * scale, pinY * scale
                    local d = (pinX - targetX) ^ 2 + (pinY - targetY) ^ 2
                    if d <= radiusSquared and pinX >= minX and pinX <= maxX and pinY >= minY and pinY <= maxY then
                        candidates[#candidates + 1] = {node = node, distance = d}
                    end
                end
            end
        end
    end

    AddPins("QuestPinTemplate")
    AddPins(questiePinTemplate, true)
    table.sort(candidates, function(a, b) return a.distance < b.distance end)
    for _, pin in ipairs(candidates) do
        if ConsolePort:GetCursorNode() == pin.node or ConsolePort:SetCursorNodeIfActive(pin.node, true) then
            return true
        end
    end
end

local centeredPinRequest
function addon.CancelCenteredQuestPin()
    centeredPinRequest = nil
end

function addon.FollowCenteredQuestPin(id, api, u, v)
    if not (api.GetView and api.MapFromWorld and map.EnumeratePinsByTemplate) then return end
    local request = {}
    centeredPinRequest = request
    local lastU, lastV, lastZoom
    local stableSamples, attempts = 0, 0
    local function TrySelect()
        if centeredPinRequest ~= request then return end
        if not (map:IsShown() and api.IsStitched()) or GetOpenMenu() or InCombatLockdown()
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
        -- Wait for both the glide and any pin redraw after the final host-map change.
        if (stableSamples >= 2 and SelectQuestPin(id, api, u, v)) or attempts >= 12 then
            addon.CancelCenteredQuestPin()
        else
            C_Timer.After(0.08, TrySelect)
        end
    end
    C_Timer.After(0.20, TrySelect)
end

local hint = CreateFrame("Frame", nil, map, "BackdropTemplate")
hint:SetClampedToScreen(true)
addon.StyleQuestPanel(hint, 28)
local hintText = hint:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
hintText:SetPoint("CENTER")
hint:Hide()

local hintMaximized
local function UpdateHintPosition()
    local maximized = map.IsMaximized and map:IsMaximized() or false
    if hintMaximized == maximized then return end
    hintMaximized = maximized
    hint:ClearAllPoints()
    if maximized then
        -- A below-map anchor gets clamped into the bottom row of map controls.
        hint:SetPoint("BOTTOMRIGHT", map, "BOTTOMRIGHT", -54, 48)
        hint:SetFrameStrata("DIALOG")
    else
        hint:SetPoint("TOPRIGHT", map, "BOTTOMRIGHT", 0, -6)
        hint:SetFrameStrata(map:GetFrameStrata())
    end
    hint:SetFrameLevel(map:GetFrameLevel() + 5)
end

local function GetCursorHint(setting, defaultKey, fallback, label)
    local db = ConsolePort.GetData and ConsolePort:GetData()
    local key = defaultKey
    if db then key = db("Settings/" .. setting) end
    if not key then return end
    return addon.ControlPrompt(key, key == defaultKey and fallback or key, label)
end

local function UpdateHint()
    UpdateHintPosition()
    local text
    if CanUseCursor() and not GetOpenMenu() then
        local node = ConsolePort:GetCursorNode()
        local pinQuest = GetPinQuest(node)
        if pinQuest or IsQuestRow(node, GetQuestList()) then
            local shortcut = GetCursorHint("UICursorSpecial", "PAD4", "Y", "Controller Quest Details")
            local menu
            if not pinQuest or (addon.CanOpenWorldMapQuestActions and addon.CanOpenWorldMapQuestActions(pinQuest)
                and ConsolePortInputHandler and ConsolePortCursor and ConsolePortCursor.SetClickButtonsForNode) then
                menu = GetCursorHint("UICursorRightClick", "PAD3", "X", pinQuest and "Quest actions" or "Quest menu")
            end
            text = shortcut and menu and (shortcut .. "    " .. menu) or shortcut or menu
        end
    end
    if text and hintText:GetText() ~= text then
        hintText:SetText(text)
        hint:SetSize(math.ceil(hintText:GetStringWidth()) + 28, 32)
    end
    hint:SetShown(text ~= nil)
end

local hintElapsed = 0
map:HookScript("OnUpdate", function(_, elapsed)
    hintElapsed = hintElapsed + elapsed
    if hintElapsed < 0.1 then return end
    hintElapsed = 0
    UpdateHint()
end)
map:HookScript("OnShow", UpdateHint)
map:HookScript("OnHide", function()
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
    addon.CancelCenteredQuestPin()
    local scope = pin and map or list
    C_Timer.After(0, function()
        if not (map:IsShown() and scope:IsVisible() and not InCombatLockdown()) then return end
        if pin and (not CanUseCursor() or GetOpenMenu() or ConsolePort:GetCursorNode() ~= pin
            or GetPinQuest(pin) ~= questId) then return end
        local cursor = ConsolePortCursor
        local hadCursor = ConsolePort:IsCursorActive() and cursor and cursor.SetEnabled
        local function ReleaseCursor()
            if ConsolePort.SetCursorObstructor then ConsolePort:SetCursorObstructor(scope, false) end
            C_Timer.After(0, function()
                if not (map:IsShown() and not InCombatLockdown()
                    and not (GameMenuFrame and GameMenuFrame:IsShown())) then return end
                if hadCursor then cursor:SetEnabled(true) end
                if pin and CanUseCursor() and not GetOpenMenu() and GetPinQuest(pin) == questId then
                    ConsolePort:SetCursorNodeIfActive(pin, true)
                else
                    RestoreQuestCursor(list, questId)
                end
            end)
        end
        if addon.OpenWorldMapQuestDetails and addon.OpenWorldMapQuestDetails(questId, name, ReleaseCursor, pin ~= nil, actions) then
            if ConsolePort.SetCursorObstructor then ConsolePort:SetCursorObstructor(scope, true) end
            if hadCursor and ConsolePort:IsCursorActive() then cursor:SetEnabled(false) end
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

local cursor = ConsolePortCursor
local input = ConsolePortInputHandler
if cursor and cursor.Navigate then
    hooksecurefunc(cursor, "Navigate", addon.CancelCenteredQuestPin)
end
if cursor and cursor.SetClickButtonsForNode then
    hooksecurefunc(cursor, "SetClickButtonsForNode", function(self, node)
        if not CanUseCursor() then return end
        local id = GetPinQuest(node)
        if not id then return end
        if not (node.OnSpecialClick or node:GetAttribute("nodespecialclick")) then
            node.OnSpecialClick = OpenPinDetails
        end
        if not (input and addon.CanOpenWorldMapQuestActions and addon.CanOpenWorldMapQuestActions(id)) then return end
        local db = ConsolePort.GetData and ConsolePort:GetData()
        local key = db and db("Settings/UICursorRightClick")
        -- Replace only the interface cursor's right-click binding on quest pins.
        -- Questie pins deliberately let physical right-clicks pass through to the map.
        if key then input:SetCommand(key, self, true, "RightButton", "QCDQuestPinActions", OpenPinActions) end
    end)
end

local function OpenSelectedQuestDetails(row)
    local list = GetQuestList()
    if not CanUseCursor() or not IsQuestRow(row, list) then return end
    if GetOpenMenu() then return end
    OpenControllerQuestDetails(list, row.questID, row.info and row.info.title)
end

local function AddQuestRowShortcuts()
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
        local list = GetQuestList()
        if not IsQuestRow(owner, list) then return end

        local questId = owner.questID
        local name = owner.info and owner.info.title
        description:CreateButton("Controller Quest Details", function()
            OpenControllerQuestDetails(list, questId, name)
        end)
        local contextMenu
        local function Cancel()
            if CanUseCursor() and contextMenu and Menu.GetManager():GetOpenMenu() == contextMenu then
                contextMenu:Close()
                RestoreQuestCursor(list, questId)
            end
        end
        local function Attach(frame)
            if not frame.OnCancelClick then frame.OnCancelClick = Cancel end
        end
        local function Detach(frame)
            if frame.OnCancelClick == Cancel then frame.OnCancelClick = nil end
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
    end)
end
