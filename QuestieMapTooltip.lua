local _, addon = ...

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

local function ProgressChanged()
    if addon.RefreshPanQuestProgress then addon.RefreshPanQuestProgress() end
end

local listener = addon.CreateFrame("Frame", "MapTooltipEvents")
if ConsolePort and ConsolePort.GetCursorNode and ConsolePort.IsCursorNode then
    listener:RegisterEvent("MODIFIER_STATE_CHANGED")
end
for _, event in ipairs({"QUEST_WATCH_UPDATE", "QUEST_LOG_UPDATE", "UNIT_QUEST_LOG_CHANGED",
    "GROUP_ROSTER_UPDATE", "GROUP_LEFT", "QUEST_DATA_LOAD_RESULT", "SUPER_TRACKING_CHANGED",
    "PLAYER_LEVEL_UP", "UPDATE_FACTION"}) do
    listener:RegisterEvent(event)
end
listener:SetScript("OnEvent", function(_, event, key)
    if event ~= "MODIFIER_STATE_CHANGED" then
        ProgressChanged()
    elseif (key == "LSHIFT" or key == "RSHIFT") and CanRefreshFocusedTooltip() then
        -- Let the client and Questie's mouse-hover handler process the event first.
        C_Timer.After(0, RefreshFocusedTooltip)
    end
end)

local api = Questie.API
if api and api.RegisterForQuestUpdates then api.RegisterForQuestUpdates(ProgressChanged) end
if api and api.RegisterOnReady then api.RegisterOnReady(ProgressChanged) end
