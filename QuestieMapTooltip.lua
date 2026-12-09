local _, addon = ...

local function RebuildQuestieMapTooltip(tooltip)
    tooltip:ClearLines()
    tooltip:_Rebuild()
    tooltip:Show()
end

function addon.RefreshQuestieMapTooltip(pin, shift, tooltip)
    if InCombatLockdown() then return end
    local map = WorldMapFrame
    tooltip = tooltip or GameTooltip
    if not (map and map:IsShown() and tooltip and not tooltip:IsForbidden() and tooltip:IsShown()
        and tooltip.ShownAsMapIcon and type(tooltip._Rebuild) == "function") then
        return
    end

    if not (pin and tooltip:GetOwner() == pin and pin == tooltip._owner and pin.miniMapIcon == false
        and pin.data and (not tooltip._showData or pin.data == tooltip._showData)) then
        return
    end

    if shift == nil then
        RebuildQuestieMapTooltip(tooltip)
        return true
    end

    -- Override Shift only inside this Questie tooltip renderer. Leave the
    -- client's modifier state and other addons' input handling alone.
    if not (getfenv and setfenv) then return end
    local rebuildTooltip = tooltip._Rebuild
    local originalEnvironment = getfenv(rebuildTooltip)
    local tooltipEnvironment = setmetatable({IsShiftKeyDown = function() return shift end}, {__index = originalEnvironment})
    if not pcall(setfenv, rebuildTooltip, tooltipEnvironment) then return end
    local ok, tooltipError = pcall(RebuildQuestieMapTooltip, tooltip)
    setfenv(rebuildTooltip, originalEnvironment)
    if not ok then
        geterrorhandler()(tooltipError)
        return
    end
    return true
end

if not (ConsolePort and ConsolePort.GetCursorNode and ConsolePort.IsCursorNode) then return end

local function CanRefreshFocusedTooltip()
    return not InCombatLockdown() and not (addon.IsMapPanning and addon.IsMapPanning())
end

local function RefreshFocusedTooltip()
    if not CanRefreshFocusedTooltip() then return end
    local pin = ConsolePort:GetCursorNode()
    if pin and ConsolePort:IsCursorNode(pin) then addon.RefreshQuestieMapTooltip(pin) end
end

local listener = addon.CreateFrame("Frame", "MapTooltipEvents")
listener:RegisterEvent("MODIFIER_STATE_CHANGED")
listener:SetScript("OnEvent", function(_, _, key)
    if (key == "LSHIFT" or key == "RSHIFT") and CanRefreshFocusedTooltip() then
        -- Let the client and Questie's mouse-hover handler process the event first.
        C_Timer.After(0, RefreshFocusedTooltip)
    end
end)
