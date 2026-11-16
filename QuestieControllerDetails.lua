local function RefreshFocusedTooltip()
    local map = WorldMapFrame
    local tooltip = GameTooltip
    if not (map and map:IsShown() and tooltip and tooltip:IsShown()
        and tooltip.ShownAsMapIcon and type(tooltip._Rebuild) == "function") then
        return
    end

    local pin = tooltip:GetOwner()
    if not (pin and pin == tooltip._owner and pin.miniMapIcon == false and pin.data
        and (not tooltip._showData or pin.data == tooltip._showData)
        and ConsolePort:IsCursorNode(pin)) then
        return
    end

    -- Questie's renderer reads the real Shift state. Keep the current owner and anchor.
    tooltip:ClearLines()
    tooltip:_Rebuild()
    tooltip:Show()
end

local listener = CreateFrame("Frame")
listener:RegisterEvent("MODIFIER_STATE_CHANGED")
listener:SetScript("OnEvent", function(_, _, key)
    if key == "LSHIFT" or key == "RSHIFT" then
        -- Let the client and Questie's mouse-hover handler process the event first.
        C_Timer.After(0, RefreshFocusedTooltip)
    end
end)
