local _, addon = ...
local map = WorldMapFrame
if not (map and ConsolePort and ConsolePort.GetCursorNode and ConsolePort.SetCursorNodeIfActive) then return end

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
end

local questContextMenu
local hint = CreateFrame("Frame", nil, map, "BackdropTemplate")
hint:SetPoint("TOPRIGHT", map, "BOTTOMRIGHT", 0, -6)
hint:SetClampedToScreen(true)
hint:SetFrameLevel(map:GetFrameLevel() + 5)
addon.StyleQuestPanel(hint, 28)
local hintText = hint:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
hintText:SetPoint("CENTER")
hint:Hide()

local function GetCursorHint(setting, defaultKey, fallback, label)
    local db = ConsolePort.GetData and ConsolePort:GetData()
    local key = defaultKey
    if db then key = db("Settings/" .. setting) end
    if not key then return end
    return addon.ControlPrompt(key, key == defaultKey and fallback or key, label)
end

local function UpdateHint()
    local text
    local log = GetQuestLog()
    if CanUseCursor() and log and log:IsVisible() and not (GameMenuFrame and GameMenuFrame:IsShown()) then
        local list = GetQuestList()
        local openMenu = Menu and Menu.GetManager and Menu.GetManager():GetOpenMenu()
        local details = log.DetailsFrame
        if openMenu then
            if openMenu == questContextMenu then
                text = GetCursorHint("UICursorCancel", "PAD2", "B", "Back to quest list")
            end
        elseif details and details:IsVisible() and IsWithin(ConsolePort:GetCursorNode(), details) then
            text = GetCursorHint("UICursorCancel", "PAD2", "B", "Back to quest list")
        elseif list and list:IsVisible() then
            local shortcut = GetCursorHint("UICursorSpecial", "PAD4", "Y", "Controller Quest Details")
            local menu = GetCursorHint("UICursorRightClick", "PAD3", "X", "Quest menu")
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
map:HookScript("OnHide", function() hint:Hide() end)

local function RestoreQuestCursor(list, questId)
    if not questId then return end
    C_Timer.After(0, function()
        if not (CanUseCursor() and list:IsVisible() and list.titleFramePool) then return end
        if Menu and Menu.GetManager and Menu.GetManager():GetOpenMenu() then return end
        -- The quest log can redraw and recycle the originating button while it is hidden.
        for row in list.titleFramePool:EnumerateActive() do
            if row.questID == questId and row:IsVisible() then
                ConsolePort:SetCursorNodeIfActive(row, true)
                return
            end
        end
    end)
end

local function OpenControllerQuestDetails(list, questId, name)
    C_Timer.After(0, function()
        if not (map:IsShown() and list:IsVisible() and not InCombatLockdown()) then return end
        local cursor = ConsolePortCursor
        local hadCursor = ConsolePort:IsCursorActive() and cursor and cursor.SetEnabled
        local function ReleaseCursor()
            if ConsolePort.SetCursorObstructor then ConsolePort:SetCursorObstructor(list, false) end
            C_Timer.After(0, function()
                if not (map:IsShown() and not InCombatLockdown()
                    and not (GameMenuFrame and GameMenuFrame:IsShown())) then return end
                if hadCursor then cursor:SetEnabled(true) end
                RestoreQuestCursor(list, questId)
            end)
        end
        if addon.OpenWorldMapQuestDetails and addon.OpenWorldMapQuestDetails(questId, name, ReleaseCursor) then
            if ConsolePort.SetCursorObstructor then ConsolePort:SetCursorObstructor(list, true) end
            if hadCursor and ConsolePort:IsCursorActive() then cursor:SetEnabled(false) end
        end
    end)
end

local function OpenSelectedQuestDetails(row)
    local list = GetQuestList()
    if not (CanUseCursor() and list and row.questID and row:IsVisible() and IsWithin(row, list)) then return end
    if Menu and Menu.GetManager and Menu.GetManager():GetOpenMenu() then return end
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
        if not (list and owner and owner.questID and IsWithin(owner, list)) then return end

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
            questContextMenu = frame
            Attach(frame)
        end)
        description:AddMenuReleasedCallback(function(frame)
            Detach(frame)
            if questContextMenu == frame then questContextMenu = nil end
            contextMenu = nil
        end)
    end)
end
