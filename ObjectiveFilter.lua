local addonName = ...
local map = WorldMapFrame
local mapButtons = LibStub and LibStub("Krowi_WorldMapButtons-1.4", true)
local pins = QuestieLoader and QuestieLoader:ImportModule("HBDPins")
local template = pins and pins.worldmapPinTemplate
if not (map and mapButtons and template) then
    return
end

local objectiveTypes = {monster = true, object = true, event = true, item = true}
local ignoredPins = {}
local skipObjectives = false
local settings

local function IsObjective(icon)
    return icon and icon.miniMapIcon == false and icon.data and objectiveTypes[icon.data.Type]
end

local function RestorePin(pin)
    if ignoredPins[pin] then
        pin:SetAttribute("nodeignore", nil)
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
        local pin = icon:GetParent()
        -- Acquisition can reuse a wrapper that previously held an objective.
        if pin and pin.icon == icon then
            UpdatePin(pin)
        end
    end
end)

local button = mapButtons:Add("UIPanelButtonTemplate", "Button")
if not mapButtons.HasNoOverlay then
    button:SetFrameStrata("HIGH")
end
button:SetSize(30, 28)
button:SetText("!?")
button.Refresh = function() end

local function ShowFilterTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Skip Questie objective pins")
    GameTooltip:AddLine(skipObjectives and "On" or "Off", 1, 1, 1)
    GameTooltip:AddLine("Applies to the ConsolePort cursor. Objective pins stay visible.", 1, 1, 1, true)
    GameTooltip:Show()
end

local function ApplyFilter(enabled)
    skipObjectives = enabled
    if skipObjectives then
        for pin in map:EnumeratePinsByTemplate(template) do
            UpdatePin(pin)
        end
        button:LockHighlight()
        if IsObjective(ConsolePort:GetCursorNode()) then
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
loader:SetScript("OnEvent", function(self, _, name)
    if name ~= addonName then
        return
    end

    self:UnregisterEvent("ADDON_LOADED")
    if type(QuestieControllerDetailsSettings) ~= "table" then
        QuestieControllerDetailsSettings = {}
    end
    settings = QuestieControllerDetailsSettings
    ApplyFilter(settings.skipObjectives == true)
end)

button:SetScript("OnEnter", ShowFilterTooltip)
button:SetScript("OnLeave", GameTooltip_Hide)
button:SetScript("OnClick", function(self)
    settings.skipObjectives = not skipObjectives
    ApplyFilter(settings.skipObjectives)
    if GameTooltip:GetOwner() == self then
        ShowFilterTooltip(self)
    end
end)
