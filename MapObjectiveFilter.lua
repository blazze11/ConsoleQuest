local addonName, addon = ...
local map = WorldMapFrame
if not (ConsolePort and map) then
    return
end

local objectiveTypes = {monster = true, object = true, event = true, item = true}
local ignoredPins = {}
local skipObjectives = false
local refreshPending, questiePinTemplate

local function IsQuestObjectiveIcon(icon)
    return icon and icon.miniMapIcon == false and icon.data and objectiveTypes[icon.data.Type]
end

function addon.IsSkippedObjectivePin(pin)
    return ignoredPins[pin] and IsQuestObjectiveIcon(pin.icon) and pin:GetAttribute("nodeignore") == true
end

local function RestorePin(pin)
    if ignoredPins[pin] then
        if pin:GetAttribute("nodeignore") == true then
            pin:SetAttribute("nodeignore", nil)
        end
        ignoredPins[pin] = nil
    end
end

local function ApplyPinFilter(pin)
    -- The map wrapper belongs to this pin pool. Questie's icon can be recycled onto the minimap.
    if skipObjectives and IsQuestObjectiveIcon(pin.icon) then
        if pin:GetAttribute("nodeignore") == nil then
            pin:SetAttribute("nodeignore", true)
            ignoredPins[pin] = true
        end
    else
        RestorePin(pin)
    end
end

local function OnAcquirePin(_, pinTemplate, icon)
    if pinTemplate == questiePinTemplate and skipObjectives and icon then
        if InCombatLockdown() then
            refreshPending = true
            return
        end
        local pin = icon:GetParent()
        -- Acquisition can reuse a wrapper that previously held an objective.
        if pin and pin.icon == icon then
            ApplyPinFilter(pin)
        end
    end
end

local function ApplyObjectiveFilter()
    if InCombatLockdown() then
        refreshPending = true
        return
    end
    refreshPending = nil
    local settings = QuestieControllerDetailsSettings
    skipObjectives = type(settings) ~= "table" or settings.skipObjectives ~= false
    if skipObjectives then
        -- Recheck the live pool after combat since Questie can recycle the wrappers.
        for pin in pairs(ignoredPins) do
            if not IsQuestObjectiveIcon(pin.icon) then RestorePin(pin) end
        end
        for pin in map:EnumeratePinsByTemplate(questiePinTemplate) do
            ApplyPinFilter(pin)
        end
    else
        for pin in pairs(ignoredPins) do
            RestorePin(pin)
        end
    end
end

local function OnEvent(self, event, name)
    if event == "PLAYER_REGEN_DISABLED" then
        refreshPending = refreshPending or skipObjectives
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then
        if refreshPending then ApplyObjectiveFilter() end
        return
    end
    if name ~= addonName then
        return
    end

    self:UnregisterEvent("ADDON_LOADED")
    ApplyObjectiveFilter()
end

-- WorldMapQuestControls identifies the wrapper template before ADDON_LOADED.
function addon.InitializeObjectiveFilter(template)
    if questiePinTemplate or not (map.AcquirePin and map.EnumeratePinsByTemplate) then return end
    questiePinTemplate = template
    addon.ApplyObjectiveFilter = ApplyObjectiveFilter
    hooksecurefunc(map, "AcquirePin", OnAcquirePin)
    local loader = addon.CreateFrame("Frame", "MapObjectiveFilterEvents")
    loader:RegisterEvent("ADDON_LOADED")
    loader:RegisterEvent("PLAYER_REGEN_DISABLED")
    loader:RegisterEvent("PLAYER_REGEN_ENABLED")
    loader:SetScript("OnEvent", OnEvent)
end
