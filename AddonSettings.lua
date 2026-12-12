local addonName, addon = ...

EventUtil.ContinueOnAddOnLoaded("Blizzard_Minimap", function()
    if not AddonCompartmentFrame then return end
    AddonCompartmentFrame:RegisterAddon({
        text = BINDING_HEADER_QUESTIE_CONTROLLER_DETAILS,
        icon = C_AddOns.GetAddOnMetadata(addonName, "IconTexture"),
        func = function(_, input)
            if input.buttonName == "LeftButton" then addon.OpenAddonSettings() end
        end,
    })
end)

ConsoleQuestSettingsTextMixin = {}

function ConsoleQuestSettingsTextMixin:Init(initializer)
    local data = initializer:GetData()
    self.getText = data.getText
    if self.getText then
        self:RefreshText()
        self:RegisterEvent("ADDON_LOADED")
    else
        self.Text:SetText(data.name)
    end
end

function ConsoleQuestSettingsTextMixin:RefreshText()
    self.Text:SetText(self.getText())
end

function ConsoleQuestSettingsTextMixin:Release()
    self:UnregisterEvent("ADDON_LOADED")
    self.getText = nil
end

local function AddText(layout, text, getText)
    layout:AddInitializer(Settings.CreateElementInitializer("ConsoleQuestSettingsTextTemplate", {
        name = text,
        getText = getText,
    }))
end

local function AddDependencies(layout, dependencies, kind)
    for _, name in ipairs(dependencies) do
        AddText(layout, name, function()
            local _, loaded = C_AddOns.IsAddOnLoaded(name)
            return ("%s (%s)  %s"):format(name, kind, loaded and "Loaded" or "Not loaded")
        end)
    end
end

local function OpenAddonSettings()
    if InCombatLockdown() then return end
    SettingsPanel:Close(true)
    if not SettingsPanel:IsShown() then addon.OpenAddonSettings() end
end

local function HideCategoryDefaults(category)
    local button = SettingsPanel:GetSettingsList().Header.DefaultsButton
    local restore
    local function HideIfSelected()
        if SettingsPanel:GetCurrentCategory() == category and button:IsShown() then
            restore = true
            button:Hide()
        end
    end
    -- Clearing the settings search can show the shared button again.
    button:HookScript("OnShow", HideIfSelected)
    EventRegistry:RegisterCallback("Settings.CategoryChanged", function(_, selected)
        if selected == category then
            HideIfSelected()
        elseif restore then
            restore = nil
            button:Show()
        end
    end, category)
    HideIfSelected()
end

local function RegisterSettings()
    local category, layout = Settings.RegisterVerticalLayoutCategory(BINDING_HEADER_QUESTIE_CONTROLLER_DETAILS)

    AddText(layout, "Console Quest adds controller-friendly quest browsing, tracking, and map controls to Questie.")
    AddText(layout, "Version " .. (C_AddOns.GetAddOnMetadata(addonName, "Version") or "unavailable"))
    layout:AddInitializer(CreateSettingsButtonInitializer("", "Open Addon Settings", OpenAddonSettings,
        "Open Console Quest's settings in the Field Journal.", true))

    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Keybinds"))
    for _, action in ipairs({"QUESTIE_CONTROLLER_TRACKER", "QUESTIE_CONTROLLER_JOURNAL"}) do
        local bindingIndex = C_KeyBindings.GetBindingIndex(action)
        if bindingIndex then
            local initializer = CreateKeybindingEntryInitializer(bindingIndex, true)
            initializer:AddSearchTags(GetBindingName(action))
            layout:AddInitializer(initializer)
        end
    end

    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Slash commands"))
    AddText(layout, "/cq or /qct — Open the Field Journal")
    AddText(layout, "/cq dungeon — Open Dungeon Overview")
    AddText(layout, "/cq position — Move the tracker controls beside or below the tracker")
    AddText(layout, "/cq reset — Reset window positions")

    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Dependencies"))
    AddDependencies(layout, {C_AddOns.GetAddOnDependencies(addonName)}, "required")
    -- Questie loads QuestieDB as an optional dependency, then requires it during startup.
    AddDependencies(layout, {"QuestieDB"}, "required by Questie")
    AddDependencies(layout, {C_AddOns.GetAddOnOptionalDependencies(addonName)}, "optional")

    Settings.RegisterAddOnCategory(category)
    HideCategoryDefaults(category)
end

EventUtil.ContinueOnPlayerLogin(RegisterSettings)
