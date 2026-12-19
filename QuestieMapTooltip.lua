local _, addon = ...

if not (ConsolePort and ConsolePort.GetCursorNode and ConsolePort.IsCursorNode) then return end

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

local listener = addon.CreateFrame("Frame", "MapTooltipEvents")
listener:RegisterEvent("MODIFIER_STATE_CHANGED")
listener:SetScript("OnEvent", function(_, _, key)
    if (key == "LSHIFT" or key == "RSHIFT") and CanRefreshFocusedTooltip() then
        -- Let the client and Questie's mouse-hover handler process the event first.
        C_Timer.After(0, RefreshFocusedTooltip)
    end
end)
