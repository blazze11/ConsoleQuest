local _, addon = ...

-- ConsolePort can leave an icon one frame after Questie has pooled it.
-- Register once per shared handler, without changing the icon's mouse scripts.
local function IsQuestiePin(node)
    if not node or node:IsForbidden() then return false end
    local id = node.frameId
    return type(id) == "number" and not (issecretvalue and issecretvalue(id))
        and node:GetName() == "QuestieFrame" .. id
end

local function GuardCursorLeave()
    local cursor = ConsolePortCursor
    if not (cursor and cursor.SetClickButtonsForNode and cursor.ReplaceScript) then return end
    local guarded = {}
    hooksecurefunc(cursor, "SetClickButtonsForNode", function(_, node)
        if not IsQuestiePin(node) then return end
        local leave = node:GetScript("OnLeave")
        if type(leave) ~= "function" or guarded[leave] then return end
        ConsolePort:ReplaceCursorScript("OnLeave", leave, function(pin, ...)
            if not IsQuestiePin(pin) or pin.data ~= nil then return leave(pin, ...) end
            -- The pin is gone. Never close a tooltip another frame has claimed.
            local tip = GameTooltip
            if not tip or tip:IsForbidden() or not tip.ShownAsMapIcon or tip._owner ~= pin then return end
            local owner = tip:GetOwner()
            if owner and owner ~= pin then return end
            tip._Rebuild, tip.ShownAsMapIcon = nil, false
            tip:Hide()
        end)
        guarded[leave] = true
    end)
end

if ConsolePort and ConsolePort.ReplaceCursorScript then
    if ConsolePortCursor then
        GuardCursorLeave()
    elseif EventUtil and EventUtil.ContinueOnAddOnLoaded then
        EventUtil.ContinueOnAddOnLoaded("ConsolePort_Cursor", GuardCursorLeave)
    end
end

local function CanRefreshFocusedTooltip()
    return not InCombatLockdown() and not (addon.IsMapPanning and addon.IsMapPanning())
end

-- Only real modifier changes on the ordinary ConsolePort cursor belong to
-- Questie's mouse tooltip. Pan mode owns a separate tooltip and explicit modes.
local function RefreshFocusedTooltip()
    if not CanRefreshFocusedTooltip() then return end
    local pin = ConsolePort:GetCursorNode()
    local map, tooltip = WorldMapFrame, GameTooltip
    if not (pin and ConsolePort:IsCursorNode(pin) and map and map:IsShown()
        and tooltip and not tooltip:IsForbidden() and tooltip:IsShown()
        and tooltip.ShownAsMapIcon and type(tooltip._Rebuild) == "function"
        and tooltip:GetOwner() == pin and pin == tooltip._owner and pin.miniMapIcon == false
        and pin.data and (not tooltip._showData or pin.data == tooltip._showData)) then return end
    tooltip:ClearLines()
    tooltip:_Rebuild()
    tooltip:Show()
end

-- Shift changes only redraw saved lines. Progress needs the pin's normal
-- hover handler to collect fresh counts for every quest in the cluster.
local function CurrentMapIcon()
    local tooltip = GameTooltip
    if not (WorldMapFrame and WorldMapFrame:IsShown() and CanRefreshFocusedTooltip()
        and tooltip and not tooltip:IsForbidden() and tooltip:IsShown() and tooltip.ShownAsMapIcon) then return end
    local pin = tooltip._owner
    if pin and pin == tooltip:GetOwner() and pin.miniMapIcon == false and pin.data
        and pin.data == tooltip._showData and not pin.hidden and not pin:IsForbidden() and pin:IsVisible()
        and pin.GetScript and ((ConsolePort and ConsolePort.IsCursorNode and ConsolePort:IsCursorNode(pin))
            or pin:IsMouseOver()) then return pin end
end

local pending
function addon.RefreshCursorQuestTooltip(id)
    if addon.RefreshMapCursorRows and addon.RefreshMapCursorRows() then return end
    local pin = CurrentMapIcon()
    if not pin then return end
    local tooltip, data = GameTooltip, pin.data
    local quests = tooltip.questOrder
    if type(quests) ~= "table" or (not data.QuestData and not next(quests)) then return end
    if id and id ~= data.Id and not quests[id] then return end
    if pending == quests then return end
    local questID = data.Id
    pending = quests
    C_Timer.After(0.1, function()
        if pending ~= quests then return end
        pending = nil
        if CurrentMapIcon() ~= pin or pin.data ~= data or data.Id ~= questID
            or tooltip.questOrder ~= quests then return end
        local enter = pin:GetScript("OnEnter")
        if not enter then return end
        local anchor = tooltip:GetAnchorType()
        enter(pin)
        if anchor and CurrentMapIcon() == pin and tooltip:GetAnchorType() ~= anchor then
            tooltip:SetAnchorType(anchor)
            tooltip:Show()
        end
    end)
end

local function ProgressChanged(id)
    if addon.RefreshPanQuestProgress then addon.RefreshPanQuestProgress() end
    if addon.RefreshMapCursorRows and addon.RefreshMapCursorRows() then return end
    if not (issecretvalue and issecretvalue(id)) and type(id) == "number" then
        addon.RefreshCursorQuestTooltip(id)
    end
end

local listener = addon.CreateFrame("Frame", "MapTooltipEvents")
listener:RegisterEvent("MODIFIER_STATE_CHANGED")
for _, event in ipairs({"QUEST_WATCH_UPDATE", "QUEST_LOG_UPDATE", "UNIT_QUEST_LOG_CHANGED",
    "GROUP_ROSTER_UPDATE", "GROUP_LEFT", "QUEST_DATA_LOAD_RESULT", "SUPER_TRACKING_CHANGED",
    "PLAYER_LEVEL_UP", "UPDATE_FACTION"}) do
    listener:RegisterEvent(event)
end
listener:SetScript("OnEvent", function(_, event, key)
    if event == "PLAYER_LEVEL_UP" or event == "UPDATE_FACTION" then
        if addon.InvalidatePanQuestTooltip then addon.InvalidatePanQuestTooltip() end
    elseif event ~= "MODIFIER_STATE_CHANGED" then
        ProgressChanged()
        if event == "UNIT_QUEST_LOG_CHANGED" or event == "GROUP_ROSTER_UPDATE" or event == "GROUP_LEFT" then
            addon.RefreshCursorQuestTooltip()
        end
    elseif (key == "LSHIFT" or key == "RSHIFT") and CanRefreshFocusedTooltip() then
        -- Let the client and Questie's mouse-hover handler process the event first.
        if addon.RefreshMapCursorRows and addon.RefreshMapCursorRows() then return end
        if ConsolePort and ConsolePort.GetCursorNode and ConsolePort.IsCursorNode then
            C_Timer.After(0, RefreshFocusedTooltip)
        end
    end
end)

local api = Questie.API
if api and api.RegisterForQuestUpdates then api.RegisterForQuestUpdates(ProgressChanged) end
if api and api.RegisterOnReady then api.RegisterOnReady(ProgressChanged) end
