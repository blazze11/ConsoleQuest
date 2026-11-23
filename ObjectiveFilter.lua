local addonName, addon = ...
local map = WorldMapFrame
local pins = QuestieLoader and QuestieLoader:ImportModule("HBDPins")
local template = pins and pins.worldmapPinTemplate
if not (map and template) then
    return
end

local objectiveTypes = {monster = true, object = true, event = true, item = true}
local ignoredPins = {}
local skipObjectives = false
local refreshPending

local function IsObjective(icon)
    return icon and icon.miniMapIcon == false and icon.data and objectiveTypes[icon.data.Type]
end

function addon.IsSkippedObjectivePin(pin)
    return ignoredPins[pin] and IsObjective(pin.icon) and pin:GetAttribute("nodeignore") == true
end

local function RestorePin(pin)
    if ignoredPins[pin] then
        if pin:GetAttribute("nodeignore") == true then
            pin:SetAttribute("nodeignore", nil)
        end
        ignoredPins[pin] = nil
    end
end

local function UpdatePin(pin)
    -- The map wrapper belongs to this pin pool. Questie's icon can be recycled onto the minimap.
    if skipObjectives and IsObjective(pin.icon) then
        if pin:GetAttribute("nodeignore") == nil then
            pin:SetAttribute("nodeignore", true)
            ignoredPins[pin] = true
        end
    else
        RestorePin(pin)
    end
end

hooksecurefunc(map, "AcquirePin", function(_, pinTemplate, icon)
    if pinTemplate == template and skipObjectives and icon then
        if InCombatLockdown() then
            refreshPending = true
            return
        end
        local pin = icon:GetParent()
        -- Acquisition can reuse a wrapper that previously held an objective.
        if pin and pin.icon == icon then
            UpdatePin(pin)
        end
    end
end)

function addon.ApplyObjectiveFilter()
    if InCombatLockdown() then
        refreshPending = true
        return
    end
    refreshPending = nil
    local settings = QuestieControllerDetailsSettings
    skipObjectives = type(settings) == "table" and settings.skipObjectives == true
    if skipObjectives then
        -- Recheck the live pool after combat since Questie can recycle the wrappers.
        for pin in pairs(ignoredPins) do
            if not IsObjective(pin.icon) then RestorePin(pin) end
        end
        for pin in map:EnumeratePinsByTemplate(template) do
            UpdatePin(pin)
        end
    else
        for pin in pairs(ignoredPins) do
            RestorePin(pin)
        end
    end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_REGEN_DISABLED")
loader:RegisterEvent("PLAYER_REGEN_ENABLED")
loader:SetScript("OnEvent", function(self, event, name)
    if event == "PLAYER_REGEN_DISABLED" then
        refreshPending = refreshPending or skipObjectives
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then
        if refreshPending then addon.ApplyObjectiveFilter() end
        return
    end
    if name ~= addonName then
        return
    end

    self:UnregisterEvent("ADDON_LOADED")
    addon.ApplyObjectiveFilter()
end)
