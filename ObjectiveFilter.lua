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
local settings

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

local button = addon.CreateMapControl(map, "Skip objectives")
button:SetPoint("BOTTOMLEFT", map.ScrollContainer or map, "BOTTOMLEFT", 12, 36)
addon.ObjectiveFilterButton = button

local function ShowFilterTooltip(self)
    if InCombatLockdown() or GameTooltip:IsForbidden() then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Skip Questie objective pins")
    GameTooltip:AddLine(skipObjectives and "On" or "Off", 1, 1, 1)
    GameTooltip:AddLine("Applies to the ConsolePort cursor. Objective pins stay visible.", 1, 1, 1, true)
    GameTooltip:Show()
end

local function HideFilterTooltip(self)
    if not GameTooltip:IsForbidden() and GameTooltip:GetOwner() == self then GameTooltip:Hide() end
end

local function ApplyFilter()
    if InCombatLockdown() then
        refreshPending = true
        return
    end
    refreshPending = nil
    local wasEnabled = skipObjectives
    skipObjectives = settings.skipObjectives == true
    if skipObjectives then
        -- Recheck the live pool after combat since Questie can recycle the wrappers.
        for pin in pairs(ignoredPins) do
            if not IsObjective(pin.icon) then RestorePin(pin) end
        end
        for pin in map:EnumeratePinsByTemplate(template) do
            UpdatePin(pin)
        end
        button:LockHighlight()
        if not wasEnabled and IsObjective(ConsolePort:GetCursorNode()) then
            ConsolePort:SetCursorNodeIfActive(button)
        end
    else
        for pin in pairs(ignoredPins) do
            RestorePin(pin)
        end
        button:UnlockHighlight()
    end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_REGEN_DISABLED")
loader:RegisterEvent("PLAYER_REGEN_ENABLED")
loader:SetScript("OnEvent", function(self, event, name)
    if event == "PLAYER_REGEN_DISABLED" then
        refreshPending = refreshPending or skipObjectives
        HideFilterTooltip(button)
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then
        if refreshPending then ApplyFilter() end
        return
    end
    if name ~= addonName then
        return
    end

    self:UnregisterEvent("ADDON_LOADED")
    if type(QuestieControllerDetailsSettings) ~= "table" then
        QuestieControllerDetailsSettings = {}
    end
    settings = QuestieControllerDetailsSettings
    ApplyFilter()
end)

button:SetScript("OnEnter", ShowFilterTooltip)
button:SetScript("OnLeave", HideFilterTooltip)
button:SetScript("OnClick", function(self)
    if not settings then return end
    settings.skipObjectives = settings.skipObjectives ~= true
    ApplyFilter()
    if InCombatLockdown() or GameTooltip:IsForbidden() then return end
    if GameTooltip:GetOwner() == self then
        ShowFilterTooltip(self)
    end
end)
