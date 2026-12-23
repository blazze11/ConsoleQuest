local _, addon = ...
local details = addon.QuestDetails
local colors, colorCodes = addon.JournalColors, addon.JournalColorCodes
local journalTitles = addon.JournalTitles
local field = addon.FieldTracker

BINDING_HEADER_QUESTIE_CONTROLLER_DETAILS = "Console Quest"
BINDING_NAME_QUESTIE_CONTROLLER_TRACKER = "Tracker"
BINDING_NAME_QUESTIE_CONTROLLER_JOURNAL = "Open Field Journal"

-- Each compatibility module can be withheld independently of the public API.
local function OptionalTrackerModule(import)
    if not QuestieLoader then return end
    local ok, module = pcall(import)
    if ok and type(module) == "table" and not (issecretvalue and issecretvalue(module))
        and not (issecrettable and issecrettable(module)) then return module end
end

local trackerMenu = OptionalTrackerModule(function() return QuestieLoader:ImportModule("TrackerMenu") end)
local questData = addon.QuestData
local trackerUtils = OptionalTrackerModule(function() return QuestieLoader:ImportModule("TrackerUtils") end)
local questieAPI = Questie.API

local sorts = {
    {"byZone", "Zone"},
    {"byLevel", "Level"},
    {"byComplete", "Progress"},
    {"byProximity", "Nearest"},
}

local panel = addon.CreateFrame("Frame", "FieldJournal", UIParent)
local baseHeight = 112
local panelWidth = addon.QuestPanelWidth
panel:SetSize(panelWidth, baseHeight)
panel:SetFrameStrata("DIALOG")
panel:SetClampedToScreen(true)
panel:SetMovable(true)
panel:Hide()

local chrome = addon.CreateFrame("Frame", "FieldJournalChrome", panel, "BackdropTemplate")
chrome:SetAllPoints()
local controlsRule = addon.StyleQuestPanel(chrome, 58, 65)
local controlsFooter = addon.CreateJournalFooter(chrome, controlsRule)

local title = chrome:CreateFontString(nil, "ARTWORK", addon.JournalTitleFont)
local headerInset, titleTop, titleGap = 18, 12, 8
title:SetPoint("TOPLEFT", headerInset, -titleTop)
title:SetWidth(panelWidth - 162)
title:SetJustifyH("LEFT")
title:SetMaxLines(1)
title:SetTextColor(unpack(colors.heading))
title:SetText("Tracker controls")
local selection = addon.CreateFrame("Button", "TrackerSummary", chrome)
do
    local width = panelWidth - 2 * headerInset
    local sizes = addon.JournalRowSizes
    local function Label(parent, align, color)
        local text = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        text:SetJustifyH(align)
        text:SetMaxLines(1)
        text:SetTextColor(unpack(color))
        return text
    end

    local position = Label(chrome, "RIGHT", colors.secondary)
    position:SetPoint("TOPRIGHT", -34, -16)
    position:SetWidth(104)
    local strip = addon.CreateFrame("Frame", "TrackerContext", chrome)
    strip:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -titleGap)
    strip:SetSize(width, sizes.step)
    for _, edge in ipairs({"TOP", "BOTTOM"}) do
        addon.CreateQuestSectionDivider(strip, width):SetPoint(edge)
    end
    local mode, zone = Label(strip, "LEFT", colors.secondary), Label(strip, "RIGHT", colors.secondary)
    mode:SetPoint("LEFT")
    zone:SetPoint("LEFT", mode, "RIGHT", 12, 0)
    zone:SetPoint("RIGHT")

    selection:SetPoint("TOPLEFT", strip, "BOTTOMLEFT", 0, -sizes.gap)
    selection:SetWidth(width)
    addon.CreateJournalSelection(selection)
    selection:RegisterForClicks("LeftButtonUp")
    addon.EnableJournalBack(selection)
    selection:SetScript("OnClick", function(self)
        if self:IsVisible() then addon.ActivateJournalPrompt("PAD1") end
    end)
    local icon = selection:CreateTexture(nil, "ARTWORK")
    icon:SetSize(22, 22)
    addon.SnapJournalTexture(icon)
    local name = Label(selection, "LEFT", colors.questTitle)
    local hint = Label(selection, "LEFT", colors.secondary)
    name:SetWidth(width - 44)
    name:SetMaxLines(2)
    hint:SetWidth(width - 44)
    hint:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -2)

    local function Summary(entry)
        if entry.id then
            if entry.state == "ready" then return "ready", "Ready to turn in" end
            if entry.state == "locked" then return "locked", "Failed" end
            for _, objective in ipairs(entry.objectives or {}) do
                if not objective.completed and objective.text then return "active", objective.text end
            end
            return "active", "In progress"
        elseif entry.bossDungeon then
            if entry.state == "completed" then return "completed", "Defeated" end
            return "boss", entry.spotted and "Spotted alive" or entry.possible and "Possible sighting" or "Not defeated"
        elseif entry.chain then
            local current = entry.chain.current
            return "chain", current and current.name or entry.chain.status
        end
        return entry.runAreas and "dungeon" or "journal", entry.body or (entry.isCollapsed and "Collapsed")
    end

    function selection:Update(entry, sort, entries, questCount)
        local boss = entry and entry.bossDungeon
        local run = boss or entry and (entry.runAreas or entry.key == "field:run")
        mode:SetText(run and "Dungeon Run" or "Sort · " .. sort)
        zone:SetText(boss and boss.name or entry and entry.groupName or "")
        local index, total = entry and entry.questPosition, questCount
        if boss then
            total = 0
            for _, other in ipairs(entries) do
                if other.bossDungeon then total = total + 1 end
                if other == entry then index = total end
            end
        end
        position:SetText(index and ("%d / %d"):format(index, total) or entry and (entry.stepProgress or entry.count) or "")
        addon.SetJournalSelected(self, entry ~= nil)
        local marker, detail
        if entry then marker, detail = Summary(entry) end
        icon:SetShown(entry ~= nil)
        if marker then
            local art = self.headerIcons[entry.key] or (entry.heading and entry.depth == 1 and self.headerIcons.zone)
            icon:SetPoint("LEFT", 6 + (art and art.offset or 0), 0)
            if art then
                -- A reused quest icon can still have a PvP or event tint.
                icon:SetVertexColor(1, 1, 1)
                icon:SetTexture(art.path)
                icon:SetTexCoord(unpack(art.coords))
            else
                addon.SetJournalIconTexture(icon, addon.GetJournalIcon(marker), entry.id)
            end
        end
        name:SetText(entry and entry.text or "No tracked quests")
        hint:SetText(detail or "")
        hint:SetShown(not not detail)
        local height = math.ceil(name:GetStringHeight()) + (detail and math.ceil(hint:GetStringHeight()) + 2 or 0)
        local rowHeight = math.max(sizes.double, height + 8)
        name:SetPoint("TOPLEFT", self, "TOPLEFT", entry and 34 or 0, -math.floor((rowHeight - height) / 2))
        self:SetHeight(rowHeight)
        return sizes.step + sizes.gap + rowHeight
    end
end

local Render
local lootPreview = addon.CreateFrame("Frame", "JournalLootPreview", chrome)
do
    local maxRows, rowHeight, headingHeight, gap = 4, addon.JournalRowSizes.step, 19, 8
    local stride = rowHeight + addon.JournalRowSizes.gap
    local width = panelWidth - 2 * headerInset
    lootPreview:SetPoint("TOPLEFT", selection, "BOTTOMLEFT", 0, -gap)
    lootPreview:SetWidth(width)
    lootPreview:Hide()
    addon.EnableJournalBack(lootPreview)

    local heading = lootPreview:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    heading:SetPoint("TOPLEFT")
    heading:SetTextColor(unpack(colors.heading))
    local rows = {}

    local function HideItemTooltip(row)
        if GameTooltip and not GameTooltip:IsForbidden() and GameTooltip:IsOwned(row) then GameTooltip:Hide() end
    end

    local function OnLootMouseWheel(_, delta)
        if delta ~= 0 and lootPreview:ChangePage(delta > 0 and -1 or 1) then Render(false) end
    end

    lootPreview:EnableMouseWheel(true)
    lootPreview:SetScript("OnMouseWheel", OnLootMouseWheel)
    for i = 1, maxRows do
        local row = addon.CreateFrame("Frame", "JournalLootRow", lootPreview)
        row:SetPoint("TOPLEFT", 0, -headingHeight - (i - 1) * stride)
        row:SetSize(width, rowHeight)
        addon.EnableJournalBack(row)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetPoint("LEFT")
        row.icon:SetSize(18, 18)
        addon.SnapJournalTexture(row.icon)
        row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        row.label:SetPoint("LEFT", 24, 0)
        row.slot = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        row.slot:SetPoint("RIGHT")
        row.slot:SetTextColor(unpack(colors.secondary))
        row.slot:SetJustifyH("RIGHT")
        row.slot:SetMaxLines(1)
        row.slot:SetWidth(math.floor(width * 0.32))
        row.label:SetPoint("RIGHT", row.slot, "LEFT", -8, 0)
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
        row.label:SetMaxLines(1)
        row:SetScript("OnEnter", function(self)
            if not (self.itemID and GameTooltip and not GameTooltip:IsForbidden()) then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetHyperlink("item:" .. self.itemID)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", HideItemTooltip)
        row:SetScript("OnHide", HideItemTooltip)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", OnLootMouseWheel)
        rows[i] = row
    end

    local function CollectDrops(entry)
        local roster = addon.ForeverDungeonLoot[entry.bossDungeon.id]
        local items, seen, unavailable = {}, {}
        local function AddBoss(index)
            local boss = roster and roster[index]
            if not boss then return end
            unavailable = unavailable or boss.lootUnavailable
            for _, drops in ipairs({boss.loot or {}, boss.shared or {}}) do
                for _, id in ipairs(drops) do
                    if not seen[id] then
                        seen[id] = true
                        items[#items + 1] = id
                    end
                end
            end
        end
        if entry.bossIndex then
            AddBoss(entry.bossIndex)
        else
            for _, member in ipairs(entry.lootMembers or {}) do AddBoss(member.bossIndex) end
        end
        return items, unavailable and "Loot temporarily unavailable" or "No drops listed"
    end

    local function SetItem(row, id)
        if row.itemID ~= id then HideItemTooltip(row) end
        row.itemID = id
        row:SetShown(id ~= nil)
        if not id then return end
        local item, name = addon.GetBossLootItem(id)
        row.icon:SetTexture(item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        row.label:SetText(name)
        row.slot:SetText(item.typeText or "")
    end

    function lootPreview:Update(entry, room)
        if not (entry and entry.bossDungeon) then
            self.entryKey = nil
            self:Hide()
            return 0
        end
        if entry.key ~= self.entryKey then
            self.entryKey, self.page = entry.key, 1
            self.items, self.emptyText = CollectDrops(entry)
        end
        local pageSize = math.max(1, math.min(maxRows, math.floor((room - gap - headingHeight) / stride)))
        if self.pageSize ~= pageSize then
            local first = (self.page - 1) * (self.pageSize or maxRows)
            self.page, self.pageSize = math.floor(first / pageSize) + 1, pageSize
        end
        local total = #self.items
        local offset = math.min((self.page - 1) * pageSize, math.max(0, total - pageSize))
        heading:SetText(total == 0 and self.emptyText or total > pageSize
            and ("Loot %d–%d of %d"):format(offset + 1, math.min(total, offset + pageSize), total) or "Loot")
        for i, row in ipairs(rows) do SetItem(row, i <= pageSize and self.items[offset + i] or nil) end
        local height = headingHeight + math.min(pageSize, total - offset) * stride
        self:SetHeight(height)
        self:Show()
        return height + gap
    end

    function lootPreview:CanPage(direction)
        return self:IsShown() and (direction < 0 and self.page > 1
            or direction > 0 and self.page * self.pageSize < #self.items)
    end

    function lootPreview:ChangePage(direction)
        if not self:CanPage(direction) then return end
        self.page = self.page + direction
        return true
    end

    lootPreview:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    lootPreview:SetScript("OnEvent", function(self, _, id, success)
        if not (success and self:IsVisible()) then return end
        for _, row in ipairs(rows) do
            if row.itemID == id then SetItem(row, id) end
        end
    end)
end

addon.CreateQuestPanelCloseButton(chrome, function() panel:Hide() end)
local dragHeader = addon.CreateFrame("Frame", "FieldJournalDragHeader", chrome)
dragHeader:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -4)
dragHeader:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -28, -4)
dragHeader:SetHeight(40)
addon.EnableJournalBack(dragHeader)
dragHeader:RegisterForDrag("LeftButton")
details:HookScript("OnShow", function() chrome:Hide() end)
details:HookScript("OnHide", function()
    if not details.suspended and not panel.closeWithDetails then chrome:Show() end
end)

local entries, index, questCount = {}, 1, 0
local pendingRefresh, closeOnRelease, menuKey, pendingMapAction
local restoreOnRelease
local resumeState, resumeTimer
local mapReturn
local mapCenterRequest
local actionReturn
local wowhead
local OpenTracker, ShowControllerPanel
local closeMapDetails
local dungeonGroupSearch
local leavingMapForAction
local questActions
local dragging
local detailScrollKey
local pendingAutoFocus, autoFocusScheduled

local mainMenu, settingsMenu, dungeonRunMenu, activeMenu, ApplyTrackerSetting, GetJournalSettings, GetSettingValue, TrackerSort
local panStartModes = {
    {"player", "Player"},
    {"current", "Current view"},
    {"pin", "Selected pin"},
}

local function GetPanStartIndex()
    local mode = GetJournalSettings().panStartMode
    for index, option in ipairs(panStartModes) do
        if option[1] == mode then return index end
    end
    return 2 -- Current view
end

local function SetPanStartIndex(index)
    if not InCombatLockdown() then GetJournalSettings().panStartMode = panStartModes[index][1] end
end

function addon.GetPanStartMode()
    return panStartModes[GetPanStartIndex()][1]
end

local panStartChoice = {"Start at", action = "Next start point", group = "Pan mode",
    value = function() return panStartModes[GetPanStartIndex()][2] end,
    adjust = function(direction) SetPanStartIndex((GetPanStartIndex() - 1 + direction) % #panStartModes + 1) end}

local xpOptions = {
    {"Show XP tracker", "xptracker", "showXPTracker"},
    {"Show rested XP", "xprested", "showRestedXP"},
    {"Show quest XP forecasts", "xpquests", "showQuestXPForecasts"},
    {"Show XP/hour", "xprate", "showXPRate"},
    {"Show time to level", "xptime", "showXPTimeToLevel"},
}
local xpCommands, xpDefaultsOn = {}, {}
for _, choice in ipairs(xpOptions) do
    xpCommands[choice[2]], xpDefaultsOn[choice[3]] = choice, true
end

-- Tooltip choices are menu callbacks, shared by the journal and map menus.
local tooltipDefaults = {}
local function TooltipMode(label, key)
    local options = {"Questie", "On", "Off"}
    local function Index()
        local value = GetJournalSettings()[key]
        return value == nil and 1 or value and 2 or 3
    end
    local function Select(index)
        if InCombatLockdown() or not options[index] then return end
        local settings = GetJournalSettings()
        if index == 1 then settings[key] = nil else settings[key] = index == 2 end
        if addon.InvalidatePanQuestTooltip then addon.InvalidatePanQuestTooltip() end
    end
    return {label, key = key, action = "Next mode", modes = options, selectMode = Select,
        value = function() return options[Index()] end,
        adjust = function(direction) Select((Index() - 1 + direction) % #options + 1) end}
end

local function TooltipCategory(title, preview, choices)
    local keys = {}
    local function Refresh(key)
        if preview == addon.PreviewNPCTooltip then
            if addon.RefreshNPCTooltip then addon.RefreshNPCTooltip() end
        else
            if addon.InvalidatePanQuestTooltip then addon.InvalidatePanQuestTooltip() end
            if (not key or key == "mapQuestTags") and addon.RefreshCursorQuestTooltip then
                addon.RefreshCursorQuestTooltip()
            end
        end
    end
    for _, choice in ipairs(choices) do
        local key = choice[3]
        keys[#keys + 1] = key or choice.key
        if key then
            tooltipDefaults[key] = choice.default ~= false
            choice[2] = function(settings)
                settings[key] = not GetSettingValue(key)
                Refresh(key)
            end
        end
    end
    local function Reset(settings)
        for _, key in ipairs(keys) do settings[key] = nil end
        Refresh()
    end
    return {title = title, choices = choices, reset = Reset, preview = preview}
end

local function FieldSettingChoice(title, key, group, previewBackdrop)
    return {title, action = "Adjust", group = group, previewBackdrop = previewBackdrop,
        value = function() return field:GetSetting(key) end,
        adjust = function(direction) field:AdjustSetting(key, direction) end}
end

local minimizeChoice = FieldSettingChoice("Minimize section", "combatSection")
minimizeChoice.hideWhenEmpty = true

local nameplateChoices = {
    {"Show nameplates", "objectplates", "showQuestObjectNameplates"},
}
if addon.QuestObjectNameplateText then
    local nameplateText = addon.QuestObjectNameplateText
    local function AddTextChoice(title, key, action, group)
        nameplateChoices[#nameplateChoices + 1] = {title, action = action, group = group,
            value = function() return nameplateText:GetSetting(key) end,
            adjust = function(direction) nameplateText:AdjustSetting(key, direction) end}
    end
    AddTextChoice("Object name", "showName", "Toggle", "Text")
    AddTextChoice("Object name size", "nameSize", "Adjust")
    AddTextChoice("Quest details", "details", "Next format")
    AddTextChoice("Quest details size", "detailsSize", "Adjust")
    AddTextChoice("Out-of-range opacity", "outOfRangeOpacity", "Adjust")
    AddTextChoice("Show progress bar", "showCastBar", "Toggle", "Progress Bar")
    AddTextChoice("Show countdown", "showTimer", "Toggle")
    AddTextChoice("Countdown text size", "timerSize", "Adjust")
end

local function ToggleTrackerPartyTooltips(settings)
    settings.showTrackerPartyTooltips = not GetSettingValue("showTrackerPartyTooltips")
    if not settings.showTrackerPartyTooltips then field:HidePartyTooltip() end
end

local function QuestStatusChoice()
    local modes = {"Off", "Completion only", "Compact", "All"}
    local keys = {"off", "completion", "compact", "all"}
    local function Index()
        local mode = GetJournalSettings().questStatusText
        for i, key in ipairs(keys) do
            if mode == key then return i end
        end
        return 3 -- Compact
    end
    local function Select(index)
        if InCombatLockdown() or not keys[index] then return end
        GetJournalSettings().questStatusText = keys[index]
        field:Refresh()
    end
    return {"Quest status text", action = "Next mode", modes = modes, selectMode = Select,
        value = function() return modes[Index()] end,
        adjust = function(direction) Select((Index() - 1 + direction) % #modes + 1) end}
end

local categories = {
    {title = "Tracker", reset = "resettracker", choices = {
        {"Sort quests by", action = "Next sort", value = function() return TrackerSort() end,
            adjust = function(direction) TrackerSort(direction) end},
        QuestStatusChoice(),
        {"Auto-focus on quest progress", "autofocus", "autoFocusOnProgress"},
        {"Auto-collapse completed quests", "autocollapse", "autoCollapseCompletedQuests"},
        {"Show party progress tooltips", ToggleTrackerPartyTooltips, "showTrackerPartyTooltips"},
        FieldSettingChoice("In combat", "combatMode", "Combat"),
        minimizeChoice,
    }},
    {title = "Mouse Bindings", reset = "resetmouse"},
    {title = "Dungeons", reset = "resetdungeons", choices = {
        {"Auto-select current dungeon", "autodungeon", "autoSelectDungeon", group = "Dungeon Quests"},
        {"Track current dungeon quests", "trackdungeon", "trackCurrentDungeonQuests"},
        {"Hide completed dungeon quests", "hidecompleted", "hideCompletedDungeonQuests"},
        {"Show dungeon run tracker", "runtracker", "showDungeonRun", group = "Dungeon Run"},
    }},
    {title = "Journal & Map", reset = "resetjournalmap", choices = {
        {"Reopen journal after combat", "resume", "resumeAfterCombat", group = "Journal"},
        {"Skip Questie objectives with map cursor", "skipobjectives", "skipObjectives", group = "Map Cursor"},
        panStartChoice,
        addon.MapReadouts.Choice("Zone banner", "mapZoneBanner", "Map display"),
        addon.MapReadouts.Choice("Zone text", "mapZoneText"),
        addon.MapReadouts.Choice("Quest counts", "mapQuestCounts"),
        addon.MapReadouts.Choice("Player coordinates", "playerMapCoords"),
        addon.MapReadouts.Choice("Cursor coordinates", "cursorMapCoords"),
        {"Waypoint provider", action = "Next provider", group = "Waypoints",
            value = function() return addon.AdjustWaypointProvider() end,
            adjust = function(direction) addon.AdjustWaypointProvider(direction) end},
    }},
    TooltipCategory("NPC Tooltips", addon.PreviewNPCTooltip, {
        {"Quest XP", nil, "npcQuestXP"},
        {"Chain and dungeon tags", nil, "npcQuestTags"},
        {"Show in combat", nil, "npcInCombat", group = "Visibility"},
        {"Show in instances", nil, "npcInInstances", default = false},
        {"Quest offers", nil, "npcOffers", group = "Add details to"},
        {"Turn-ins", nil, "npcTurnIns"},
        {"Active objectives", nil, "npcObjectives"},
    }),
    TooltipCategory("Map Tooltips", addon.PreviewMapTooltip, {
        {"Chain and dungeon tags", nil, "mapQuestTags", group = "Cursor and pan"},
        {"Group nearby pins", nil, "panGroupPins"},
        {"Quest giver names", nil, "panGivers"},
        {"Objective progress", nil, "panProgress"},
        TooltipMode("Party progress", "panParty"),
        {"Quest descriptions", nil, "panDescriptions", group = "Expanded tooltip"},
        {"Targets and levels", nil, "panTargets"},
        {"Quest XP", nil, "panXP"},
        {"Money", nil, "panMoney"},
        {"Reputation", nil, "panReputation"},
        TooltipMode("Next in chain", "panFollowUps"),
        TooltipMode("Breadcrumb quests", "panBreadcrumbs"),
    }),
    {title = "Quest Object Nameplates", reset = "resetnameplates", choices = nameplateChoices},
    {title = "XP Tracker", reset = "resetxp", choices = xpOptions},
}

local mouse = {
    quests = {title = "Quest Rows", settingsKey = "trackerMouseBindings", actions = {
        {"details", "Open Quest Details", "LeftButton", group = "Quest Windows"},
        {"actions", "Open Quest Actions", "RightButton"},
        {"objectives", "Toggle objectives", "Shift-LeftButton", group = "Tracker Actions"},
        {"map", "Show on map", "MiddleButton"},
        {"focus", "Toggle quest focus", "Shift-MiddleButton"},
        {"hide", "Hide quest", "Shift-RightButton"},
    }},
    headers = {title = "Tracker Headers", settingsKey = "trackerHeaderMouseBindings", actions = {
        {"toggle", "Expand / collapse", "LeftButton"},
        {"journal", "Open Field Journal", "RightButton"},
    }},
    bindings = {{"none", "Unassigned"}},
    labels = {none = "Unassigned"},
}

do
    for _, modifier in ipairs({{"", ""}, {"Shift-", "Shift + "}, {"Ctrl-", "Ctrl + "}, {"Alt-", "Alt + "}}) do
        for _, button in ipairs({{"LeftButton", "Left-click"}, {"RightButton", "Right-click"}, {"MiddleButton", "Middle-click"}}) do
            local key, label = modifier[1] .. button[1], modifier[2] .. button[2]
            mouse.bindings[#mouse.bindings + 1] = {key, label}
            mouse.labels[key] = label
        end
    end
end

function mouse.GetActionBinding(scope, action)
    local bindings = GetJournalSettings()[scope.settingsKey]
    local value = type(bindings) == "table" and bindings[action[1]]
    if value and mouse.labels[value] then return value end
    local default = action[3]
    -- An existing custom binding takes precedence over a newly introduced default.
    if default and type(bindings) == "table" then
        for _, other in ipairs(scope.actions) do
            if bindings[other[1]] == default then return "none" end
        end
    end
    return default or "none"
end

function mouse.FindBoundAction(scope, binding)
    if not binding or binding == "none" then return end
    for _, action in ipairs(scope.actions) do
        if mouse.GetActionBinding(scope, action) == binding then return action end
    end
end

function mouse.SetActionBinding(scope, action, binding)
    local settings = GetJournalSettings()
    local key = scope.settingsKey
    if type(settings[key]) ~= "table" then settings[key] = {} end
    local other = mouse.FindBoundAction(scope, binding)
    if other and other ~= action then settings[key][other[1]] = "none" end
    settings[key][action[1]] = binding
end

function mouse.GetClickBinding(button)
    if not mouse.labels[button] then return end
    local shift = IsShiftKeyDown and IsShiftKeyDown()
    local ctrl = IsControlKeyDown and IsControlKeyDown()
    local alt = IsAltKeyDown and IsAltKeyDown()
    if (shift and (ctrl or alt)) or (ctrl and alt) then return end
    return (shift and "Shift-" or ctrl and "Ctrl-" or alt and "Alt-" or "") .. button
end

local function GetActiveMenu()
    if activeMenu and activeMenu:IsShown() then return activeMenu end
end

local function HideActiveMenu()
    if not activeMenu then return end
    activeMenu:Hide()
    dragHeader:SetParent(chrome)
    activeMenu = nil
end

local function ShowPanelMenu(menu)
    if InCombatLockdown() then return end
    restoreOnRelease = nil
    panel.directJournal, panel.returnToMenu, panel.closeWithDetails = nil, nil, nil
    panel.fieldTracking = nil
    field:Select(nil)
    chrome:Hide()
    if activeMenu ~= menu then HideActiveMenu() end
    activeMenu = menu
    dragHeader:SetParent(menu)
    menu:Show()
    menu:UpdateValues(menu == mainMenu and addon.GetDungeonTrackingScope() ~= nil)
    ShowControllerPanel()
end

local function ShowMainMenu()
    ShowPanelMenu(mainMenu)
end

local function UpdateDungeonRunTarget()
    dungeonRunMenu.target = select(3, addon.GetDungeonRunStatus())
end

local function OpenDungeonRunMenu(entry)
    UpdateDungeonRunTarget()
    dungeonRunMenu.returnState = entry and {key = entry.key, index = index, returnToMenu = panel.returnToMenu}
    ShowPanelMenu(dungeonRunMenu)
end

local function HasDungeonRunActions(entry)
    return entry and (entry.runAreas or entry.key == "field:run") and addon.GetDungeonRunStatus() ~= nil
end

local function RestoreDungeonTracker()
    local restored, message = addon.RestoreDungeonTracking()
    print("Console Quest: " .. message)
    if restored and mainMenu:IsShown() then panel:Hide() end
end

local function GetCurrentDungeonName()
    local dungeon = addon.GetCurrentDungeon()
    return dungeon and dungeon.name
end

-- Keep the heading, help text and prompts fixed when a menu outgrows the screen.
local function CreateMenuList(menu)
    local scroll = addon.CreateFrame("ScrollFrame", "JournalMenuScroll", menu)
    local list = addon.CreateFrame("Frame", "JournalMenuList", scroll)
    local width = panelWidth - 34
    list:SetWidth(width)
    scroll:SetScrollChild(list)
    scroll:SetScript("OnMouseWheel", function(_, delta)
        if delta ~= 0 then addon.ActivateJournalPrompt(delta > 0 and "PADDUP" or "PADDDOWN") end
    end)

    function list:Reveal(row)
        if not self.overflow then return end
        local offset = scroll:GetVerticalScroll()
        local bottom = row.listTop + row:GetHeight() + addon.JournalRowSizes.gap
        local target = math.max(bottom - scroll:GetHeight(), math.min(row.revealTop, offset))
        target = math.max(0, math.min(target, self:GetHeight() - scroll:GetHeight()))
        if offset ~= target then scroll:SetVerticalScroll(target) end
    end

    function list:Fit(top, height, bottom)
        local screenHeight = UIParent:GetHeight() * UIParent:GetEffectiveScale() / menu:GetEffectiveScale()
        local available = math.floor(screenHeight - 24 - top - bottom)
        local visible = math.min(height, math.max(addon.JournalRowSizes.single + addon.JournalRowSizes.gap, available))
        if self.viewTop == top and scroll:GetHeight() == visible and self:GetHeight() == height then
            return top + visible
        end
        self.viewTop, self.overflow = top, visible < height
        scroll:SetPoint("TOPLEFT", 17, -top)
        scroll:SetSize(width, visible)
        self:SetHeight(height)
        scroll:UpdateScrollChildRect()
        scroll:EnableMouseWheel(self.overflow)
        if not self.overflow then scroll:SetVerticalScroll(0) end
        return top + visible
    end
    return list
end

do
    local function PositionPreview(menu)
        local tip = menu.preview
        local left, right = menu:GetLeft(), menu:GetRight()
        if not (tip and tip:IsShown() and left and right) then return end
        local scale = UIParent:GetEffectiveScale() / menu:GetEffectiveScale()
        local before, after = left - UIParent:GetLeft() * scale, UIParent:GetRight() * scale - right
        local width, height = tip:GetSize()
        if width <= 0 or height <= 0 then return end
        local fit = math.min(1, (math.max(before, after) - 20) / width, (UIParent:GetHeight() * scale - 20) / height)
        tip:SetScale(math.max(0.5, fit))
        tip:ClearAllPoints()
        if before > after then
            tip:SetPoint("TOPRIGHT", menu, "TOPLEFT", -12, 0)
        else
            tip:SetPoint("TOPLEFT", menu, "TOPRIGHT", 12, 0)
        end
    end

    local function DrawPreview(menu)
        local choice = menu.previewChoice
        if not choice or not menu:IsVisible() then return end
        local tip = menu.preview
        if not tip then
            tip = addon.CreateFrame("GameTooltip", "SettingsPreview", menu, "GameTooltipTemplate")
            tip:SetFrameStrata("TOOLTIP")
            tip:SetClampedToScreen(true)
            tip:EnableMouse(false)
            menu.preview = tip
        end
        tip:SetOwner(menu, "ANCHOR_NONE")
        tip:ClearLines()
        menu.drawPreview(tip, choice[3] or choice.key, GetJournalSettings())
        tip:Show()
        PositionPreview(menu)
    end

    local function CreatePanelMenu(title, choices, onChoose, close, backLabel, layout)
        local menuRole = "JournalMenu" .. title:gsub("[^%w]", "")
        local menu = addon.CreateFrame("Frame", menuRole, panel, "BackdropTemplate")
        menu:SetAllPoints()
        menu:Hide()
        local divider = addon.StyleQuestPanel(menu, 54, 41)
        local footer = addon.CreateJournalFooter(menu, divider)
        addon.CreateQuestPanelCloseButton(menu, close)
        local heading = menu:CreateFontString(nil, "ARTWORK", addon.JournalTitleFont)
        heading:SetPoint("TOP", 0, -11)
        heading:SetTextColor(unpack(colors.heading))
        heading:SetText(title)
        menu.heading, menu.back = heading, close
        local rows, visibleRows = {}, {}
        local selected = 1
        local sizes = addon.JournalRowSizes
        local list = CreateMenuList(menu)
        menu.list = list
        local singleLineLabels = layout == "singleLine"
        local hintAction, hintAdjust, hintRestore, hintHeight
        local actionLabels, hasAdjust

        function menu:UpdateHint(fromHover)
            local row = visibleRows[selected]
            local choice = row.choice
            local noteHeight = 0
            if self.note then
                local text = addon.GetSettingDescription(choice, row.settingValue)
                if self.note:GetText() ~= text then self.note:SetText(text) end
                noteHeight = math.max(self.noteMinHeight, math.ceil(self.note:GetStringHeight())) + 8
            end
            if self.previewAppearance then field:SetAppearanceOutlineShown(not choice.previewBackdrop) end
            local action = row.action
            local adjust = not not choice.adjust
            local restore = self == mainMenu and choice[2] ~= "restore" and not not addon.GetDungeonTrackingScope()
            if not fromHover or action ~= hintAction or adjust ~= hintAdjust or restore ~= hintRestore then
                local prompts = {
                    {"DIRPADVERTICAL", "↑↓", "Select", disabled = #visibleRows < 2},
                    {"PAD1", "A", action, reserve = actionLabels, disabled = row.unavailable},
                    {"PAD2", "B", backLabel},
                }
                if self == mainMenu then
                    prompts[#prompts + 1] = {"PADRTRIGGER", "RT", "Clear filter", disabled = not restore}
                elseif hasAdjust then
                    prompts[#prompts + 1] = {"DIRPADHORIZONTAL", "←→", "Adjust", disabled = not adjust}
                end
                hintHeight = footer:SetPrompts(prompts, self == mainMenu and "mainMenu" or "menu")
                hintAction, hintAdjust, hintRestore = action, adjust, restore
            end
            local bottom = noteHeight + 11 + hintHeight
            local rowsBottom = list:Fit(45, self.rowsHeight, bottom)
            if self.note then self.note:SetPoint("TOPLEFT", menu, "TOPLEFT", 20, -rowsBottom - 5) end
            local height = rowsBottom + bottom
            if self:IsShown() and panel:GetHeight() ~= height then
                panel:SetHeight(height)
            end
            list:Reveal(row)
            if self.drawPreview then
                self.previewChoice = choice
                DrawPreview(self)
            end
        end

        function menu:MoveSelection(step, fromHover)
            selected = (selected - 1 + step) % #visibleRows + 1
            for i, row in ipairs(visibleRows) do
                addon.SetJournalSelected(row, i == selected)
            end
            self:UpdateHint(fromHover)
        end

        function menu:OpenSelection()
            if InCombatLockdown() or visibleRows[selected].unavailable then return end
            local choice = visibleRows[selected].choice
            if choice.adjust then self:AdjustSelection(1) else onChoose(choice[2]) end
        end

        function menu:AdjustSelection(direction)
            local choice = visibleRows[selected].choice
            if choice.adjust and not InCombatLockdown() then
                choice.adjust(direction)
                self:UpdateValues()
            end
        end

        function menu:UpdateValues(preferFirst)
            local previous = not preferFirst and visibleRows[selected]
            visibleRows, selected = {}, 1
            -- Reserve the distinct captions on this page so selection keeps the same grid.
            local seen = {}
            actionLabels, hasAdjust = {}, false
            local function ReserveAction(text)
                if seen[text] then return end
                seen[text] = true
                actionLabels[#actionLabels + 1] = text
            end
            local rowOffset = 0
            for _, row in ipairs(rows) do
                local choice = row.choice
                local value = choice.value and choice.value()
                local show = not choice.hideWhenEmpty or value ~= nil
                row:SetShown(show)
                if row.groupLabel then row.groupLabel:SetShown(show) end
                if show then
                    row.revealTop = rowOffset
                    if choice.xpForecastAbove and self.xpForecast:IsShown() then
                        self.xpForecast:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -rowOffset)
                        rowOffset = rowOffset + self.xpForecast:GetHeight() + 8
                    end
                    local index = #visibleRows + 1
                    visibleRows[index], row.index = row, index
                    if row.groupLabel then
                        if index > 1 then rowOffset = rowOffset + 8 end
                        row.groupLabel:SetPoint("TOPLEFT", list, "TOPLEFT", 3, -rowOffset)
                        rowOffset = rowOffset + 19
                    elseif choice.gapBefore then
                        rowOffset = rowOffset + 8
                    end
                    row.listTop = rowOffset
                    row:SetPoint("TOPLEFT", 0, -rowOffset)
                    rowOffset = rowOffset + sizes.single + sizes.gap
                    if row == previous then selected = index end
                    if choice.label then row.label:SetText(choice.label()) end
                    row.settingValue = value
                    row.action = choice.action or "Open"
                    if choice[3] then
                        local enabled = self:GetValue(choice[3])
                        row.settingValue = enabled
                        row.unavailable = enabled == nil or (choice.canToggle ~= nil and not choice.canToggle())
                        row.action = row.unavailable and "Unavailable" or (enabled and "Turn off" or "Turn on")
                        ReserveAction("Turn on")
                        ReserveAction("Turn off")
                        value = enabled == nil and "Unavailable" or (enabled and colorCodes.completed .. "On|r" or "Off")
                        if choice.canToggle then
                            local shade = row.unavailable and 0.55 or 1
                            row.label:SetTextColor(shade, shade, shade)
                            row.value:SetTextColor(shade, shade, shade)
                            if row.unavailable and enabled then value = "On" end
                        end
                    end
                    ReserveAction(row.action)
                    if choice.adjust then hasAdjust = true end
                    if row.value then
                        row.value:SetText(value or "")
                        if choice.value then
                            local labelSpace = row:GetWidth() - row.labelInset - row.rightInset
                            local valueWidth = value and value ~= "" and math.floor(math.min(
                                math.ceil(row.value:GetUnboundedStringWidth()),
                                (panelWidth - 62) * 0.50,
                                labelSpace - math.ceil(row.label:GetUnboundedStringWidth()) - 8)) or 0
                            row.value:SetShown(valueWidth > 0)
                            row.label:ClearAllPoints()
                            row.label:SetPoint("LEFT", row.labelInset, 0)
                            if valueWidth > 0 then
                                row.value:SetWidth(valueWidth)
                                row.label:SetPoint("RIGHT", row.value, "LEFT", -8, 0)
                            else
                                row.label:SetPoint("RIGHT", -row.rightInset, 0)
                            end
                        end
                    end
                end
            end
            self.rowsHeight = rowOffset
            self:MoveSelection(0)
        end

        for i, choice in ipairs(choices) do
            local row = addon.CreateFrame("Button", "JournalMenuRow", list)
            row.choice = choice
            row:SetSize(panelWidth - 34, sizes.single)
            row:RegisterForClicks("LeftButtonUp")
            addon.EnableJournalBack(row)
            addon.StyleJournalChoice(row)
            if choice.group then
                row.groupLabel = list:CreateFontString(nil, "ARTWORK", "GameFontNormal")
                row.groupLabel:SetText(choice.group)
                row.groupLabel:SetTextColor(unpack(colors.heading))
            end
            local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            row.labelInset = 10
            local art = choice.icon
            if art then
                local icon = row:CreateTexture(nil, "ARTWORK")
                icon:SetSize(22, 22)
                icon:SetPoint("LEFT", 13 + (art.offset or 0), 0)
                if art.symbol then
                    addon.SetJournalIconTexture(icon, addon.GetJournalIcon(art.symbol))
                else
                    icon:SetTexture(art.path)
                    if art.coords then icon:SetTexCoord(unpack(art.coords)) end
                end
                addon.SnapJournalTexture(icon)
                row.labelInset = 46
            end
            label:SetPoint("LEFT", row.labelInset, 0)
            label:SetJustifyH("LEFT")
            label:SetMaxLines(singleLineLabels and 1 or 2)
            if singleLineLabels then label:SetWordWrap(false) end
            label:SetText(choice[1])
            row.label = label
            row.rightInset = 14
            if choice.opensPage then
                -- Keep the arrow in its own column even when a dungeon name is truncated.
                row.arrow = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                row.arrow:SetPoint("RIGHT", -row.rightInset, 0)
                row.arrow:SetText("|TInterface\\ChatFrame\\ChatFrameExpandArrow:12:12|t")
                row.rightInset = row.rightInset + 12 + 8
            end
            if choice[3] or choice.value then
                row.value = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                row.value:SetPoint("RIGHT", -row.rightInset, 0)
                row.value:SetJustifyH("RIGHT")
                row.value:SetMaxLines(1)
                row.value:SetWordWrap(false)
                row.value:SetWidth(choice.value and (panelWidth - 62) * 0.50 or 76)
                label:SetPoint("RIGHT", row.value, "LEFT", -8, 0)
                if choice.value then
                    row.value:SetTextColor(unpack(colors.secondary))
                end
            else
                label:SetPoint("RIGHT", -row.rightInset, 0)
            end
            row:SetScript("OnClick", function()
                if not row:IsShown() then return end
                menu:MoveSelection(row.index - selected)
                menu:OpenSelection()
            end)
            addon.HookJournalRowHover(row, function()
                if row.index ~= selected and visibleRows[row.index] == row then
                    menu:MoveSelection(row.index - selected, true)
                end
            end)
            rows[i] = row
        end
        return menu
    end

    local function BackFromDungeonRun()
        local state = dungeonRunMenu.returnState
        dungeonRunMenu.returnState, dungeonRunMenu.target = nil, nil
        if state then OpenTracker(state) else ShowMainMenu() end
    end

    local function BackFromRunReset()
        UpdateDungeonRunTarget()
        ShowPanelMenu(dungeonRunMenu)
    end

    local resetRunMenu = CreatePanelMenu("Reset tracked run?", {
        {"Keep current run", "keep"},
        {"Reset all run progress", "reset"},
    }, function(choice)
        if choice == "reset" then
            addon.ApplyDungeonRunAction("reset", dungeonRunMenu.target)
            BackFromDungeonRun()
        else
            BackFromRunReset()
        end
    end, BackFromRunReset, "Back", "singleLine")

    dungeonRunMenu = CreatePanelMenu("Dungeon Run", {
        {"Reset tracked run", "reset", hideWhenEmpty = true, value = function()
            if dungeonRunMenu.target then return "" end
        end},
        {"Stop run", "close", hideWhenEmpty = true, value = function()
            if dungeonRunMenu.target and not dungeonRunMenu.target.closed then return "" end
        end},
        {"Show dungeon run tracker", "runtracker", "showDungeonRun"},
    }, function(choice)
        if choice == "reset" then
            ShowPanelMenu(resetRunMenu)
            resetRunMenu:UpdateValues(true)
        elseif choice == "close" then
            addon.ApplyDungeonRunAction("close", dungeonRunMenu.target)
            BackFromDungeonRun()
        else
            ApplyTrackerSetting(choice)
        end
    end, BackFromDungeonRun, "Back", "singleLine")
    dungeonRunMenu.GetValue = function(_, key) return GetSettingValue(key) end

    -- Sample the 32-pixel artwork inside the sheet's one-pixel gutters.
    -- Directions and EngineerSkin live outside Interface\Cursor\Crosshair.
    local crosshair = "Interface\\Cursor\\Crosshair\\"
    local function JournalSprite(path, x, y, offset, height)
        height = height or 256
        -- Center asymmetric artwork by shifting the texture, not the crop.
        return {path = path, offset = offset, coords = {x / 512, (x + 32) / 512, y / height, (y + 32) / height}}
    end
    local trackerIcon = JournalSprite(crosshair .. "UICampaignQuestCrosshair2x", 135, 363, 0, 512)
    local mapIcon = JournalSprite("Interface\\Crosshair\\UIDirectionsCrosshair2x", 261, 67)
    local headerIcons = {
        ["field:all"] = trackerIcon,
        ["field:quests"] = JournalSprite(crosshair .. "UICrosshairWorkOrders2x", 261, 101, -2),
        ["field:scope"] = JournalSprite(crosshair .. "UIBuyCrosshair2x", 261, 67, -2),
        ["field:run"] = JournalSprite(crosshair .. "UIAttackCrosshair2x", 261, 67),
        ["field:chains"] = mapIcon,
        ["field:attunements"] = JournalSprite(crosshair .. "UILockCrosshair2x", 261, 67, -2),
        zone = {path = crosshair .. "MapPinCursor", coords = {0, 1, 0, 1}},
    }
    selection.headerIcons = headerIcons
    mainMenu = CreatePanelMenu("Field Journal", {
        {"Restore quest tracker", "restore", value = addon.GetDungeonTrackingScope,
            hideWhenEmpty = true, action = "Confirm"},
        {BINDING_NAME_QUESTIE_CONTROLLER_TRACKER, opensPage = true, xpForecastAbove = true, icon = trackerIcon},
        {journalTitles.questLog, "quests", opensPage = true, icon = headerIcons["field:quests"]},
        {journalTitles.dungeons, "dungeon", opensPage = true, value = GetCurrentDungeonName,
            icon = headerIcons["field:scope"]},
        {"Dungeon Run", "run", opensPage = true,
            icon = headerIcons["field:run"],
            value = function() return addon.GetDungeonRunStatus() or "No tracked run" end},
        {journalTitles.questChains, "chains", opensPage = true, icon = mapIcon},
        {"Keys & Attunements", "attunements", opensPage = true, icon = headerIcons["field:attunements"]},
        {journalTitles.settings, "settings", opensPage = true,
            icon = JournalSprite("Interface\\UICrosshairEngineerSkin2x\\UICrosshairEngineerSkin2x", 261, 67)},
    }, function(choice)
        if choice == "restore" then
            RestoreDungeonTracker()
        elseif choice == "run" then
            OpenDungeonRunMenu()
        elseif choice == "settings" then
            ShowPanelMenu(settingsMenu)
        else
            OpenTracker(nil, choice, true)
        end
    end, function() panel:Hide() end, "Close", "singleLine")
    mainMenu.xpForecast = addon.CreateQuestXPForecast(mainMenu, panelWidth - 34, function() return GetJournalSettings() end)
    mainMenu.xpForecast:SetParent(mainMenu.list)

    local function CreateSettingsMenu(...)
        local menu = CreatePanelMenu(...)
        local note = menu:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        note:SetWidth(panelWidth - 40)
        note:SetJustifyH("LEFT")
        note:SetWordWrap(true)
        note:SetTextColor(unpack(colors.secondary))
        -- Reserve two lines at the current font size so ordinary wrapping doesn't move the footer.
        note:SetText("Ag\nAg")
        menu.noteMinHeight = math.ceil(note:GetStringHeight())
        note:SetText("")
        menu.note = note
        return menu
    end

    local function SettingsPageChoice(page, icon)
        return {page.title, page, opensPage = true, icon = icon}
    end

    local trackerCategory, mouseCategory = categories[1], categories[2]
    local appearance = {title = "Appearance & Layout", reset = "resetappearance", choices = {}}
    local function ChooseSetting(choice)
        if type(choice) == "table" then ShowPanelMenu(choice.menu)
        else ApplyTrackerSetting(choice) end
    end
    local function BackToAppearance() ShowPanelMenu(appearance.menu) end
    local function HeaderChoice(title, key)
        return {title, function() field:ToggleHeaderSetting(key) end, key}
    end
    local appearancePages = {
        {title = "Size & Text", reset = "resetsizetext", choices = {
            FieldSettingChoice("Width", "width", "Size"),
            FieldSettingChoice("Max height", "height"),
            FieldSettingChoice("Header", "headerFont", "Text size"),
            FieldSettingChoice("Category headings", "categoryHeadingFont"),
            FieldSettingChoice("Quest names", "questNameFont"),
            FieldSettingChoice("Objectives", "objectiveFont"),
        }},
        {title = "Headers", reset = function() field:ResetAppearance("headers") end, choices = {
            HeaderChoice("Show All Objectives header", "showAllObjectives"),
            HeaderChoice("Show header when empty", "showEmptyHeader"),
            HeaderChoice("Show category headers", "showCategoryHeaders"),
            HeaderChoice("Show header artwork", "showHeaderArt"),
            HeaderChoice("Show category counts", "showCategoryCounts"),
            HeaderChoice("Show expand/collapse icons", "showExpandIcons"),
        }},
        {title = "Position", choices = {
            {"Lock tracker position", "trackerlock", "positionLocked"},
            FieldSettingChoice("Anchor corner", "position"),
            FieldSettingChoice("Horizontal offset", "offsetX"),
            FieldSettingChoice("Vertical offset", "offsetY"),
            {"Reset tracker position", "resettrackerposition", action = "Reset position", gapBefore = true},
        }},
        {title = "Background & Border", reset = "resetbackdrop", choices = {
            {"Show background", "trackerbackground", "background", previewBackdrop = true},
            FieldSettingChoice("Background opacity", "backgroundOpacity", nil, true),
            {"Show border", "trackerborder", "border", previewBackdrop = true},
        }},
    }
    local function AddCategoryReset(page)
        if page.reset then
            page.choices[#page.choices + 1] = {"Reset " .. page.title, page.reset,
                action = "Reset", gapBefore = true, previewBackdrop = page.reset == "resetbackdrop"}
        end
    end

    for _, page in ipairs(appearancePages) do
        AddCategoryReset(page)
        page.menu = CreateSettingsMenu(page.title, page.choices, function(choice) ApplyTrackerSetting(choice) end,
            BackToAppearance, "Back")
        page.menu.previewAppearance = true
        page.menu.GetValue = function(_, key) return field:GetSetting(key) end
        page.menu:HookScript("OnHide", function() field:SetAppearanceOutlineShown(false) end)
        appearance.choices[#appearance.choices + 1] = SettingsPageChoice(page)
    end

    AddCategoryReset(appearance)
    appearance.menu = CreateSettingsMenu(appearance.title, appearance.choices, ChooseSetting,
        function() ShowPanelMenu(trackerCategory.menu) end, "Back")
    table.insert(trackerCategory.choices, 1, SettingsPageChoice(appearance))

    local bindingScope, bindingAction, bindingMenu
    local function BackToSettings() ShowPanelMenu(settingsMenu) end
    local function BackToMouse() ShowPanelMenu(mouseCategory.menu) end
    local function BackToBindingScope() ShowPanelMenu(bindingScope.menu) end
    local bindingChoices = {}
    for _, binding in ipairs(mouse.bindings) do
        bindingChoices[#bindingChoices + 1] = {binding[2], binding[1], action = "Assign", description = function()
            local key = binding[1]
            if key == "none" then return "Leave this action without a mouse shortcut." end
            if bindingScope == mouse.quests and key == "Shift-LeftButton" then
                return "With chat open, this click inserts the quest link."
            end
            local other = mouse.FindBoundAction(bindingScope, key)
            if other == bindingAction then return "This click is already assigned to this action." end
            if other then return "Assigning this click removes it from “" .. other[2] .. "”." end
            return "Assign " .. binding[2] .. " to “" .. bindingAction[2] .. "”."
        end, value = function()
            if mouse.GetActionBinding(bindingScope, bindingAction) == binding[1] then return "Assigned" end
            local other = mouse.FindBoundAction(bindingScope, binding[1])
            if other then return "Replaces " .. other[2]:gsub("^Open ", ""):gsub("^Toggle quest focus$", "Quest focus") end
        end}
    end
    bindingMenu = CreateSettingsMenu("Mouse Bindings", bindingChoices, function(binding)
        mouse.SetActionBinding(bindingScope, bindingAction, binding)
        BackToBindingScope()
    end, BackToBindingScope, "Back")

    local dropdownAtlas = "common-dropdown-c-button-hover-arrow"
    local dropdownArrow = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(dropdownAtlas)
        and ("|A:%s:12:12|a"):format(dropdownAtlas) or "|TInterface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up:12:12|t"
    mouseCategory.choices = {}
    for _, scope in ipairs({mouse.quests, mouse.headers}) do
        local choices = {}
        for _, action in ipairs(scope.actions) do
            choices[#choices + 1] = {action[2], action, action = "Choose binding", group = action.group,
                value = function() return mouse.labels[mouse.GetActionBinding(scope, action)] .. "  " .. dropdownArrow end}
        end
        choices[#choices + 1] = {"Reset bindings", "reset", action = "Reset bindings", gapBefore = true,
            description = scope == mouse.quests and "Restore the default clicks for quest rows."
                or "Restore the default clicks for tracker headers."}
        scope.menu = CreateSettingsMenu(scope.title, choices, function(choice)
            if choice == "reset" then
                GetJournalSettings()[scope.settingsKey] = nil
                scope.menu:UpdateValues()
            else
                bindingScope, bindingAction = scope, choice
                bindingMenu.heading:SetText(choice[2])
                ShowPanelMenu(bindingMenu)
            end
        end, BackToMouse, "Back")
        mouseCategory.choices[#mouseCategory.choices + 1] = SettingsPageChoice(scope)
    end

    local categoryIcons = {
        ["Tracker"] = trackerIcon,
        ["Mouse Bindings"] = {path = crosshair .. "Point"},
        ["Dungeons"] = {symbol = "dungeon"},
        ["Journal & Map"] = mapIcon,
        ["NPC Tooltips"] = {path = crosshair .. "Speak"},
        ["Map Tooltips"] = headerIcons.zone,
        ["Quest Object Nameplates"] = JournalSprite(crosshair .. "UIInspectCrosshair2x", 261, 67),
        ["XP Tracker"] = {path = "Interface\\Icons\\Garr_CurrencyIcon-Xp"},
    }
    local categoryChoices = {}
    for _, category in ipairs(categories) do
        AddCategoryReset(category)
        category.menu = CreateSettingsMenu(category.title, category.choices, ChooseSetting, BackToSettings, "Back")
        category.menu.GetValue = function(_, key) return GetSettingValue(key) end
        if category.preview then
            local menu = category.menu
            menu.drawPreview, menu.PositionPreview = category.preview, PositionPreview
            menu:HookScript("OnShow", DrawPreview)
            menu:HookScript("OnHide", function(self)
                self.previewChoice = nil
                if self.preview then self.preview:Hide() end
            end)
        end
        categoryChoices[#categoryChoices + 1] = SettingsPageChoice(category, categoryIcons[category.title])
    end
    categoryChoices[#categoryChoices + 1] = {
        "Reset all window positions", "reset", action = "Reset positions", gapBefore = true,
    }
    settingsMenu = CreateSettingsMenu(journalTitles.settings, categoryChoices, ChooseSetting, ShowMainMenu, "Back")
end

function addon.RefreshDungeonTrackerMenu()
    if mainMenu:IsVisible() then
        mainMenu:UpdateValues()
    elseif dungeonRunMenu:IsVisible() then
        UpdateDungeonRunTarget()
        dungeonRunMenu:UpdateValues()
    end
end

-- Questie has public focus commands but no focused-ID getter. Blizzard
-- supertracking can point at a different quest and must never authorize a clear.
local function ReadFocusField(source, key)
    return source[key]
end

local function FocusField(source, key)
    if (issecretvalue and issecretvalue(source)) or type(source) ~= "table"
        or (issecrettable and issecrettable(source)) then return end
    local ok, value = pcall(ReadFocusField, source, key)
    if ok and not (issecretvalue and issecretvalue(value)) then return value, true end
end

local function ValidFocusId(id)
    return not (issecretvalue and issecretvalue(id)) and type(id) == "number" and id > 0 and id % 1 == 0
end

local function GetQuestieFocusId()
    local character = FocusField(FocusField(Questie, "db"), "char")
    local id, known = FocusField(character, "TrackerFocus")
    -- A readable nil is the normal unfocused state. A blocked read is not.
    if known and (id == nil or ValidFocusId(id)) then return id, true end
end

local function FocusReady()
    return FocusField(questieAPI, "isReady") == true and questieAPI == FocusField(Questie, "API")
end

local function FocusMethod(key)
    local method = FocusField(questieAPI, key)
    if type(method) == "function" then return method end
end

local function GetDisplayedFocusId()
    local displayed
    if C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID then
        local ok, id = pcall(C_SuperTrack.GetSuperTrackedQuestID)
        if ok and ValidFocusId(id) then displayed = id end
    end
    -- Let the details heading mirror the current tracker/log highlight.
    -- Actions still require a fresh, verified focus read.
    addon.displayedQuestFocus = displayed or GetQuestieFocusId()
    return addon.displayedQuestFocus
end
addon.GetDisplayedTrackerFocusID = GetDisplayedFocusId

local function GetSortIndex()
    local mode = field:GetSort()
    for i, sort in ipairs(sorts) do
        if sort[1] == mode then return i end
    end
    return 0
end

TrackerSort = function(direction)
    local current = GetSortIndex()
    if direction then
        local nextSort = sorts[(current - 1 + direction) % #sorts + 1]
        field:SetSort(nextSort[1])
        field:Refresh()
        return nextSort[2]
    end
    return sorts[math.max(1, current)][2]
end

local function GetFocusTarget(id)
    if not (ValidFocusId(id) and FocusReady() and FocusMethod("SetFocusQuest")
        and FocusMethod("ClearFocusQuest")) then return end
    local current, known = GetQuestieFocusId()
    if not known then return end
    -- Unfocus needs confirmed ownership, even if objective data is unavailable.
    -- Otherwise the map could clear only Blizzard's highlight.
    if current == id then
        if addon.IsQuestInLog(id) then return true, true, current end
        return
    end
    local ok, _, capabilities = pcall(addon.GetQuestActionContext, id)
    if ok and capabilities and capabilities.canFocusQuest then return true, false, current end
end

function addon.GetQuestieFocusState(id)
    local _, focused = GetFocusTarget(id)
    return focused
end

function addon.IsControllerQuestTracked(id)
    return field:IsWatched(id)
end

local function CanHideTrackerQuest(id)
    return id and addon.IsQuestInLog(id) and addon.IsControllerQuestTracked(id)
end

local function RefreshLegend(entry)
    -- Reserve alternatives from the whole tracker page. Moving from a quest
    -- to a heading, dungeon or portrait must not recenter the other prompts.
    local hasRun, hasKeys, hasCompleted
    for _, row in ipairs(entries) do
        if row.destination == "dungeon" or row.bossDungeon then hasRun = true end
        if row.destination == "attunements" then hasKeys = true end
        if row.hasCompleted then hasCompleted = true end
    end
    local previous, reset, overview = "Previous drops", "Reset / stop run", "Dungeon overview"
    local attunements, hide, show = "Keys & Attunements", "Hide completed", "Show completed"
    local left, right, action, shortcut, extra
    if entry and entry.expandable then left = entry.isCollapsed and "Expand" or "Collapse" end
    if entry and entry.id then
        if addon.IsQuestInLog(entry.id) then right = "Actions" end
        action = "Details"
        local focusTarget, focused = GetFocusTarget(entry.id)
        if focusTarget then shortcut = focused and "Unfocus" or "Focus" end
    elseif entry then
        if entry.bossDungeon then
            action = entry.bossIndex and "Loot details" or "Bosses"
            if lootPreview:CanPage(-1) then left = previous end
            if lootPreview:CanPage(1) then right = "More drops" end
        elseif entry.runAreas and entry.runAreas[1] then action = overview
        elseif entry.chain and entry.chain.current and entry.chain.current.id then action = "Details" end
        if HasDungeonRunActions(entry) then right = reset end
        if entry.destination == "dungeon" then
            shortcut = journalTitles.dungeons
        elseif entry.destination == "attunements" then
            shortcut = attunements
        end
    end
    if entry and entry.sortable then
        extra = "Sort"
    elseif entry and entry.hasCompleted then
        extra = entry.showCompleted and hide or show
    elseif CanHideTrackerQuest(entry and entry.id) then
        extra = "Hide"
    end

    local function Prompt(key, fallback, label, inactive, reserve)
        return {key, fallback, label or inactive, reserve = reserve, disabled = not label}
    end
    local portrait = entry and entry.portraitRow
    local destinations = {"Focus", "Unfocus"}
    if hasRun then destinations[#destinations + 1] = journalTitles.dungeons end
    if hasKeys then destinations[#destinations + 1] = attunements end
    controlsFooter:SetPrompts({
        {"DIRPADVERTICAL", "↑↓", "Select", disabled = #entries <= 1},
        portrait and {"DIRPADHORIZONTAL", "←→", "Across row", disabled = portrait.first >= portrait.last}
            or {"PADDLEFT", "←", journalTitles.questLog},
        Prompt("PADLSHOULDER", "LB", left, portrait and previous or "Collapse", hasRun and previous or {"Expand", "Collapse"}),
        Prompt("PADRSHOULDER", "RB", right, portrait and "More drops" or "Actions", hasRun and reset or "Actions"),
        Prompt("PAD1", "A", action, "Details", hasRun and overview or "Details"),
        Prompt("PAD3", "X", shortcut, "Focus", destinations),
        Prompt("PAD4", "Y", extra, "Hide", hasCompleted and {hide, show}),
        {"PAD2", "B", panel.returnToMenu and "Back" or "Close"},
    }, "standard")
end

local function IsOnLeft(frame)
    local frameCenterX = frame:GetCenter()
    return frameCenterX and frameCenterX * frame:GetEffectiveScale() < UIParent:GetWidth() * UIParent:GetEffectiveScale() / 2
end

GetJournalSettings = function()
    if type(QuestieControllerDetailsSettings) ~= "table" then
        QuestieControllerDetailsSettings = {}
    end
    return QuestieControllerDetailsSettings
end

local function AnchorTrackerPanel()
    if dragging then return end
    local settings = GetJournalSettings()
    local position = settings.trackerPanelPosition
    local screenWidth, screenHeight = UIParent:GetSize()
    local point, relative, relativePoint, oldX, oldY = panel:GetPoint(1)
    local x, topInset = screenWidth - panelWidth - 48, math.min(140, screenHeight / 4)
    if addon.IsJournalPosition(position) then
        x, topInset = position.x * screenWidth, position.y * screenHeight
    else
        local frame, preview = field:GetAnchor()
        local last = settings.lastTrackerPanelPosition
        if frame then
            local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
            local screenLeft, screenTop = UIParent:GetLeft(), UIParent:GetTop()
            local left, right = frame:GetLeft(), frame:GetRight()
            local top, bottom = frame:GetTop(), frame:GetBottom()
            if left and right and top and bottom and screenLeft and screenTop then
                left, right = left * scale - screenLeft, right * scale - screenLeft
                local onLeft = (left + right) / 2 < screenWidth / 2
                if settings.trackerPanelBelow then
                    x = onLeft and left or right - panelWidth
                    topInset = screenTop - bottom * scale + 8
                else
                    local roomLeft = left >= panelWidth + 24
                    local roomRight = screenWidth - right >= panelWidth + 24
                    if roomRight and (onLeft or not roomLeft) then
                        x = right + 12
                    elseif roomLeft then
                        x = left - panelWidth - 12
                    else
                        x = (screenWidth - panelWidth) / 2
                    end
                    topInset = math.min(screenTop - top * scale, screenHeight / 4)
                end
                -- Restore automatic placement only while the real tracker is absent.
                -- The settings outline and temporary height clamps are not saved.
                if not preview and screenWidth > 0 and screenHeight > 0 then
                    if type(last) ~= "table" then
                        last = {}
                        settings.lastTrackerPanelPosition = last
                    end
                    last.x = math.max(0, math.min(1, x / screenWidth))
                    last.y = math.max(0, math.min(1, topInset / screenHeight))
                end
            end
        elseif addon.IsJournalPosition(last) then
            x, topInset = last.x * screenWidth, last.y * screenHeight
        end
        x = math.max(12, math.min(x, screenWidth - panelWidth - 12))
        topInset = addon.GetJournalTopInset(panel, topInset)
    end
    local anchored = point == "TOPLEFT" and relative == UIParent and relativePoint == "TOPLEFT" and panel:GetNumPoints() == 1
    if not anchored then panel:ClearAllPoints() end
    if not anchored or oldX ~= x or oldY ~= -topInset then
        panel:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, -topInset)
    end
    if activeMenu and activeMenu.PositionPreview then activeMenu:PositionPreview() end
    if details:IsShown() then details:UpdatePosition() end
end

local function SetTrackerPanelPosition(position)
    GetJournalSettings().trackerPanelPosition = position
    AnchorTrackerPanel()
end

local function FinishDrag()
    if not dragging then return end
    dragging = false
    panel:StopMovingOrSizing()
    panel:SetUserPlaced(false)

    local left, top = panel:GetLeft(), panel:GetTop()
    local rootLeft, rootTop = UIParent:GetLeft(), UIParent:GetTop()
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    if left and top and rootLeft and rootTop and width > 0 and height > 0 then
        local scale = panel:GetEffectiveScale() / UIParent:GetEffectiveScale()
        SetTrackerPanelPosition({
            x = math.max(0, math.min(1, (left * scale - rootLeft) / width)),
            y = math.max(0, math.min(1, (rootTop - top * scale) / height)),
        })
    end
end

dragHeader:SetScript("OnDragStart", function()
    dragging = true
    panel:StartMoving()
end)
dragHeader:SetScript("OnDragStop", FinishDrag)
dragHeader:SetScript("OnHide", FinishDrag)

local function QuestTurnInDestination(id)
    if not id or not addon.IsQuestInLog(id) or not addon.IsQuestReadyForTurnIn(id) then return end
    local finishers = questData.GetQuestFinishers(id)
    if not (finishers and questData.GetNearestEndpoint and questData.GetUiMapIdByAreaId) then return end
    local spawn, area = questData.GetNearestEndpoint(finishers)
    local map = spawn and area and questData.GetUiMapIdByAreaId(area)
    -- FlashFinisher only needs the ID to locate the quest's existing pins.
    if map and map > 0 then return map, {Id = id}, spawn, true end
end

local function QuestMapDestination(id)
    if not id then return end
    local turnInMap, turnInQuest, turnInSpawn = QuestTurnInDestination(id)
    if turnInMap then return turnInMap, turnInQuest, turnInSpawn, true end
    local quest, capabilities, accepted = addon.GetQuestActionContext(id)
    if accepted then
        local matched = capabilities and capabilities.canNavigateQuest
        local ok, spawn, areaId, verified = pcall(questData.GetNearestLogObjective, id, quest, matched)
        -- Nearest can include markers linked to a completed step. Use it
        -- only when the live log cannot resolve the full set of targets.
        if not verified and matched then
            ok, spawn, areaId = pcall(questData.GetNearestQuestLocation, quest)
        end
        local mapId = ok and spawn and areaId and questData.GetUiMapIdByAreaId(areaId)
        -- Highlighting only needs the ID. A native location grants no
        -- Questie focus or pin-toggle permissions.
        if mapId and mapId > 0 then return mapId, capabilities and capabilities.quest or {Id = id}, spawn end
    end

    if addon.GetDungeonQuestStarter then
        local startMap, spawn = addon.GetDungeonQuestStarter(id)
        if startMap then return startMap, nil, spawn end
    end
    return questData.GetQuestUiMapID(id)
end

local function QuestMapLabel(id)
    local map, _, _, turnIn = QuestMapDestination(id)
    if map then return turnIn and "Show turn-in" or "Show on map", turnIn end
end

local function CanOpenDetailsActions(id)
    -- The copy action also works for quests outside the log.
    return id and addon.IsQuestieReady()
end

local function DetailsActionQuestID()
    if details.trackShelf or details.questList or details.followUpList then
        return details.focused and details.focused.quest and details.focused.quest.id
    end
    if not details.chain then return details.questId end
    local row = details.focused
    local quest = row and row.quest
    if not (quest and quest.id) then return end
    local InLog = addon.IsQuestInLog
    if InLog(quest.id) then return quest.id end
    if quest.dungeonObjective and InLog(quest.dungeonObjective.id) then return quest.dungeonObjective.id end
    for index = #(quest.prerequisites or {}), 1, -1 do
        local step = quest.prerequisites[index]
        if not step.optional and InLog(step.id) then return step.id end
    end
    return quest.id
end

local function CanSetQuestWaypoint(point)
    return point and addon.CanSetQuestWaypoint and addon.CanSetQuestWaypoint(point)
end

local function DetailsLeftShoulder()
    local id
    if details.questList == true then
        id = DetailsActionQuestID()
    elseif details:CanCompareReward() then
        return "compare"
    elseif details:IsQuestPage() and not details.followUpList then
        id = details.questId
    end
    if id and addon.CanStartQuestShare(id) then return "share", id end
end

local function DetailsHint(action, destination, canScroll, canSelect)
    local prompts, back = {}, "Back"
    local layout = "standard"
    local backReserve
    local function Add(key, fallback, label, disabled, reserve)
        prompts[#prompts + 1] = {key, fallback, label, disabled = disabled, reserve = reserve}
    end
    local function AddDungeonTracking()
        local tracking = details.dungeonTracking
        local trackingAction = tracking and tracking.action
        Add("PADRTRIGGER", "RT", trackingAction or "Filter tracker", not trackingAction, {"Filter tracker", "Clear filter"})
    end
    local function AddDungeonShortcuts()
        local dungeon = details:GetEntranceDungeon()
        Add("PADLSHOULDER", "LB", "Looking for Group", not (dungeon and addon.OpenDungeonGroupBrowser))
        Add("PAD3", "X", "Show entrance", not (dungeon and addon.GetDungeonEntrancePoint(dungeon)))
    end
    local function AddItemControls(id)
        local binding = DetailsLeftShoulder()
        local label = binding == "share" and "Share quest" or details.compareKey and "Hide comparison" or "Compare stats"
        Add("PADLSHOULDER", "LB", label, not binding, {"Compare stats", "Hide comparison", "Share quest"})
        if not (details.boss or details.allLoot) then
            local actions = not details.followUpList and (details.pinQuest or details:GetQuestChain())
                or CanOpenDetailsActions(id)
            Add("PADRSHOULDER", "RB", "Actions", not actions)
        end
        Add("PAD1", "A", action or ((details.boss or details.allLoot) and "Expand item" or "Details"), not action,
            {"Expand item", "Collapse item", "Details"})
    end
    if details.boss or details.allLoot then
        layout = "shoulderMenu"
        Add("DIRPADVERTICAL", "↑↓", details.expandedLootKey and "Change item" or "Select", not canSelect, "Change item")
        Add("DIRPADHORIZONTAL", "←→", "Change boss",
            details.allLoot and (details.expandedLootKey or not details.focused or #details.allLoot.groups < 2))
        AddItemControls()
    elseif details.lootDungeon then
        layout = "extended"
        Add("DIRPADVERTICAL", "↑↓", "Select", not canSelect)
        Add("DIRPADHORIZONTAL", "←→", "Change dungeon")
        Add("PADLTRIGGER", "LT", "Quests")
        AddDungeonTracking()
        Add("PAD1", "A", action or "Loot", not action)
        AddDungeonShortcuts()
        Add("PADRSHOULDER", "RB", "All dungeon loot", not details.hasDungeonLoot)
        Add("PAD4", "Y", "Sort · " .. addon.GetBossSortMode(), false, "Sort · Quest priority")
    elseif details.questList then
        local id = DetailsActionQuestID()
        local pinList = type(details.questList) == "table"
        if pinList then layout = "shoulderMenu" end
        Add("DIRPADVERTICAL", "↑↓", "Select", not canSelect)
        if not pinList then
            Add("DIRPADHORIZONTAL", "←→", "Change zone", not details:GetAdjacentQuestLogZones())
            Add("PADLSHOULDER", "LB", "Share quest", DetailsLeftShoulder() ~= "share")
        end
        -- When opened with RB the picker is already choosing a quest for Actions.
        local canOpenActions = not details.pinQuestActions and (id and pinList or CanOpenDetailsActions(id))
        Add("PADRSHOULDER", "RB", "Actions", not canOpenActions)
        Add("PAD1", "A", details.pinQuestActions and "Confirm" or "Details", not id)
        if not pinList then
            local canFocus, focused = GetFocusTarget(id)
            Add("PAD3", "X", focused and "Unfocus" or "Focus", not canFocus, {"Unfocus", "Focus"})
            Add("PAD4", "Y", id and addon.IsControllerQuestTracked(id) and "Hide" or "Show", not id, {"Hide", "Show"})
        end
    elseif details.trackShelf then
        local track = details:GetChainTrackTarget()
        local group = track and track.group
        local id = DetailsActionQuestID()
        local canFocus, focused = GetFocusTarget(id)
        Add("DIRPADVERTICAL", "↑↓", "Select", not canSelect)
        Add("DIRPADHORIZONTAL", "←→", "Change view")
        Add("PADLSHOULDER", "LB", group and details:IsShelfChainExpanded(track) and "Collapse" or "Expand",
            not group, {"Collapse", "Expand"})
        Add("PADRSHOULDER", "RB", "Actions", not (track or CanOpenDetailsActions(id)))
        Add("PAD1", "A", "Details", not group)
        Add("PAD3", "X", focused and "Unfocus" or "Focus", not canFocus, {"Unfocus", "Focus"})
        local tracked = details.trackShelf == "tracked" or (track and addon.GetChainTracking(track.key))
        Add("PAD4", "Y", tracked and "Untrack chain" or "Track chain", not track, {"Track chain", "Untrack chain"})
    elseif details.dungeonFilterMenu then
        layout = "menu"
        Add("DIRPADVERTICAL", "↑↓", "Select", not canSelect)
        local row = details.focused
        if row then
            local filter = row.quest
            local label = filter.dungeonFilter == "clear" and "Clear all"
                or (filter.filterState == "On" and "Turn off" or "Turn on")
            Add("PAD1", "A", label, nil, {"Clear all", "Turn off", "Turn on"})
        end
    elseif details.dungeons then
        layout = details.filterDungeonList and "standard" or "menu"
        Add("DIRPADVERTICAL", "↑↓", "Select", not canSelect)
        Add("DIRPADHORIZONTAL", "←→", "Page", not (canSelect and action))
        Add("PAD1", "A", "Open", not action)
        if details.filterDungeonList then
            Add("PADRSHOULDER", "RB", "Bosses", not details:GetBossDungeon())
            AddDungeonShortcuts()
            local count = details:GetDungeonFilterCount()
            Add("PAD4", "Y", count > 0 and ("Filters (%d)"):format(count) or "Filters")
        end
    elseif details.chain and details.chain.accessIndex then
        layout = "menu"
        Add("DIRPADVERTICAL", "↑↓", "Select", not canSelect)
        Add("PAD1", "A", "Details", not action)
    elseif details.chain and details.chain.sourceGuide then
        layout = "menu"
        Add("DIRPADVERTICAL", "↑↓", "Scroll", not canScroll)
    elseif details.chain then
        local row = details.focused
        local dungeon = details.dungeon
        local quest = row and row.quest
        local id = DetailsActionQuestID()
        Add("DIRPADVERTICAL", "↑↓", "Select", not canSelect)
        if dungeon then
            layout = "extended"
            Add("DIRPADHORIZONTAL", "←→", "Change dungeon")
            AddDungeonTracking()
            Add("PADLTRIGGER", "LT", "Bosses", not details:GetBossDungeon())
            backReserve = {"Back", "Collapse"}
        end
        local expandable = details:CanExpandQuest(row)
        Add("PADLSHOULDER", "LB", expandable and details.expandedQuest == quest.id and "Collapse" or "Expand",
            not expandable, {"Collapse", "Expand"})
        Add("PADRSHOULDER", "RB", "Actions",
            not (quest and (CanOpenDetailsActions(id) or details:GetChainTrackTarget())))
        local mapLabel = QuestMapLabel(id)
        local access = quest and quest.accessItem
        local keyAction, alternatives = "How to get the key"
        local items = dungeon and addon.GetDungeonAccessItems(dungeon.id)
        if items then
            alternatives = {"Details"}
            for _, item in ipairs(items) do alternatives[#alternatives + 1] = item.action or keyAction end
        end
        Add("PAD1", "A", access and (access.action or keyAction) or "Details", not quest, alternatives)
        Add("PAD3", "X", mapLabel or "Show on map", not mapLabel, {"Show on map", "Show turn-in"})
        Add("PAD4", "Y", "Jump to step", not details:CanJumpToChainStep())
        if dungeon and details.expandedQuest then back = "Collapse" end
    else
        local id = DetailsActionQuestID()
        local mapLabel = QuestMapLabel(id)
        Add("DIRPADVERTICAL", "↑↓", details.expandedLootKey and "Change item" or "Scroll / select",
            not (canSelect or canScroll and not details.expandedLootKey), {"Scroll / select", "Change item"})
        Add("DIRPADHORIZONTAL", "←→", "Change quest", not details:CanBrowseQuests())
        AddItemControls(id)
        Add("PAD3", "X", mapLabel or "Show on map", not mapLabel, {"Show on map", "Show turn-in"})
        Add("PAD4", "Y", destination or "Quest text", not destination, "Hide quest text")
    end
    Add("PAD2", "B", back, nil, backReserve)
    return prompts, layout
end

local function OpenDetails(entry, state)
    if entry and (entry.id or state
        and (state.dungeons or state.chain or state.lootDungeon or state.trackShelf or state.questList
            or state.dungeonFilterMenu)) then
        FinishDrag()
        details:Open(entry.id, entry.text, panel, IsOnLeft(panel), DetailsHint, state,
            panel.returnToMenu and SetTrackerPanelPosition or nil, closeMapDetails ~= nil)
    end
end

local function OpenQuestLog(id)
    OpenDetails({text = journalTitles.questLog}, {questList = true, focus = id, scroll = 0})
end

local function OpenDungeonCatalogue()
    if not addon.GetDungeonCatalogue then return end
    local dungeons = addon.GetDungeonCatalogue()
    local first = dungeons[1]
    if not first then return end
    OpenDetails({text = journalTitles.dungeons}, {
        dungeons = dungeons, filterDungeonList = true, focus = "dungeon:" .. first.id, scroll = 0,
    })
    if GetSettingValue("autoSelectDungeon") then details:OpenCurrentDungeon() end
end

local function UpdateTrackerHighlight(reveal)
    local entry = entries[index]
    field:Select(panel.fieldTracking and chrome:IsVisible() and entry and entry.key or nil, reveal)
end

local partyRows = {}
local partyTopGap, partyBottomGap = addon.JournalRowSizes.gap, addon.JournalRowSizes.gap
local partyHeading = chrome:CreateFontString(nil, "ARTWORK", "GameFontNormal")
partyHeading:SetPoint("TOPLEFT", selection, "BOTTOMLEFT", 0, -partyTopGap)
partyHeading:SetText("Party progress")
partyHeading:Hide()
local function LayoutPartyRows(progress, available, omitHeading)
    local width = panelWidth - 2 * headerInset
    local sizes = addon.JournalRowSizes
    local stride = sizes.step + sizes.gap
    local heading = progress and not omitHeading and available >= 3 * stride and sizes.step or 0
    local used, height = 0, heading
    local function Add(left, right)
        used = used + 1
        local row = partyRows[used]
        if not row then
            row = {}
            for _, align in ipairs({"LEFT", "RIGHT"}) do
                local label = chrome:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
                label:SetJustifyH(align)
                label:SetJustifyV("TOP")
                label:SetWordWrap(true)
                label:SetSpacing(3)
                row[align] = label
            end
            partyRows[used] = row
        end
        row.LEFT:SetWidth(right and (width - 16) / 2 or width)
        row.LEFT:SetText(left)
        row.LEFT:Show()
        local h = row.LEFT:GetStringHeight()
        if right then
            row.RIGHT:SetWidth((width - 16) / 2)
            row.RIGHT:SetText(right)
            row.RIGHT:Show()
            h = math.max(h, row.RIGHT:GetStringHeight())
        else
            row.RIGHT:Hide()
        end
        local rowHeight = math.max(sizes.step, math.ceil(h))
        local y = -partyTopGap - height - math.floor((rowHeight - h) / 2)
        row.LEFT:SetPoint("TOPLEFT", selection, "BOTTOMLEFT", 0, y)
        if right then row.RIGHT:SetPoint("TOPRIGHT", selection, "BOTTOMRIGHT", 0, y) end
        height = height + rowHeight + sizes.gap
    end

    -- Bound the preview to about two five-player objectives and a hint.
    local limit = math.min(available, heading + 13 * stride + 16)
    local function TryGroup(group, reserve)
        local before, start = used, height
        if used > 0 then height = height + 8 end
        if group.title then Add(group.title) end
        for _, row in ipairs(group) do
            Add("   " .. row.name, row.value)
            if height > limit then break end
        end
        if height + reserve <= limit then return true end
        used, height = before, start
        return false
    end

    -- Keep absent and completed players visible below a shortened list.
    local statuses = progress and progress[progress.objectiveCount + 1]
    for i, group in ipairs(progress or {}) do
        local reserve = i < #progress and stride + 8 or 0
        if statuses and i < progress.objectiveCount then
            reserve = reserve + #statuses * stride + 8
        end
        if not TryGroup(group, reserve) then
            -- On short screens keep a complete objective ahead of the heading.
            if used == 0 and heading > 0 then return LayoutPartyRows(progress, available, true) end
            local gap = used > 0 and 8 or 0
            if height + gap + stride <= limit then
                height = height + gap
                Add(colorCodes.secondary .. field:PartyOverflowText(progress, i) .. "|r")
            end
            if statuses and group ~= statuses then TryGroup(statuses, 0) end
            break
        end
    end
    for i = used + 1, #partyRows do
        partyRows[i].LEFT:Hide()
        partyRows[i].RIGHT:Hide()
    end
    partyHeading:SetShown(used > 0 and heading > 0)
    return used > 0 and height or 0
end

local controlsHeight, partyKey, partyTicker
local function StopPartyRefresh()
    if partyTicker then
        partyTicker:Cancel()
        partyTicker = nil
    end
end

local function RefreshPartyProgress(resize)
    local entry = panel.fieldTracking and chrome:IsVisible() and entries[index]
    local id = entry and entry.id
    if not id then
        StopPartyRefresh()
    elseif not partyTicker then
        partyTicker = C_Timer.NewTicker(0.5, function() RefreshPartyProgress() end)
    end

    local progress = field:GetPartyProgress(id)
    local key = progress and progress.key
    if not resize and key == partyKey then return end
    partyKey = key
    local screenHeight = UIParent:GetHeight() * UIParent:GetEffectiveScale() / panel:GetEffectiveScale()
    local available = screenHeight - 24 - controlsHeight - partyTopGap - partyBottomGap
    local height = LayoutPartyRows(progress, available)
    panel:SetHeight(controlsHeight + (height > 0 and partyTopGap + height + partyBottomGap or 0))
end

chrome:HookScript("OnHide", function()
    StopPartyRefresh()
    field:Select(nil)
end)
chrome:HookScript("OnShow", function()
    if panel.fieldTracking and entries[index] then
        Render(panel.revealQuestKey == entries[index].key)
    else
        UpdateTrackerHighlight()
    end
    panel.revealQuestKey = nil
end)

Render = function(reveal)
    local sort = sorts[GetSortIndex()]
    local entry = entries[index]
    local selectionHeight = selection:Update(entry, sort and sort[2] or "Custom", entries, questCount)
    local headerHeight = titleTop + math.ceil(title:GetStringHeight()) + titleGap + selectionHeight + 17
    local room = UIParent:GetHeight() * UIParent:GetEffectiveScale() / panel:GetEffectiveScale() - 24 - headerHeight
    local footerHeight = controlsFooter:GetHeight()
    local lootHeight = lootPreview:Update(entry, room - footerHeight)
    RefreshLegend(entry)
    if lootHeight > 0 and controlsFooter:GetHeight() ~= footerHeight then
        -- A glyph change can alter the available page size and shoulder prompts.
        lootHeight = lootPreview:Update(entry, room - controlsFooter:GetHeight())
        RefreshLegend(entry)
    end
    controlsHeight = headerHeight + lootHeight + controlsFooter:GetHeight()
    RefreshPartyProgress(true)
    UpdateTrackerHighlight(reveal ~= false)
end

if InputDeviceIconSetManager and InputDeviceIconSetManager.RegisterActiveInputDeviceIconSetUpdatedCallback then
    InputDeviceIconSetManager:RegisterActiveInputDeviceIconSetUpdatedCallback(function()
        if panel:IsShown() then
            local menu = GetActiveMenu()
            if menu then
                menu:UpdateHint()
            else
                Render()
                if details:IsShown() then details:UpdateKeyHint() end
            end
        end
    end)
end

local function Refresh(preferredKey, selectFirstQuest)
    local selected = entries[index]
    local key = preferredKey or (selected and selected.key)
    entries = panel.fieldTracking and field:GetEntries() or {}

    questCount = 0
    for _, entry in ipairs(entries) do
        if entry.id then
            questCount = questCount + 1
            entry.questPosition = questCount
        end
    end
    index = math.max(1, math.min(index, #entries))
    for i, entry in ipairs(entries) do
        if entry.key == key or (not key and selectFirstQuest and entry.id) then
            index = i
            break
        end
    end
    Render()
end

field.OnExpansionChanged = function(key)
    if panel.fieldTracking and chrome:IsVisible() and not InCombatLockdown() then
        Refresh(key)
    end
end

local function QueueControlsRefresh()
    if details.questList and details:IsShown() then return end
    if panel:IsShown() and not GetActiveMenu() and not pendingRefresh then
        pendingRefresh = true
        C_Timer.After(0, function()
            pendingRefresh = false
            if panel:IsShown() and not GetActiveMenu() then
                Refresh()
                details:Refresh()
            end
        end)
    end
end
field.OnChanged = function()
    if field.OnPositionChanged then field.OnPositionChanged() end
    if details.questList and details:IsShown() then
        if panel.fieldTracking then Refresh() end
        details:Refresh()
    else
        QueueControlsRefresh()
    end
end

local function RefreshAfterLayout()
    addon.QueueChainTrackerRefresh()
    field:QueueRefresh()
    QueueControlsRefresh()
end

-- Questie can change focus without changing Blizzard supertracking.
-- Keep external changes visible until Questie offers a focus callback.
for _, method in ipairs({"FocusQuest", "UnFocus"}) do
    if trackerUtils then
        pcall(function()
            if type(trackerUtils[method]) == "function" then
                hooksecurefunc(trackerUtils, method, RefreshAfterLayout)
            end
        end)
    end
end

local function ChangeVisibility(id)
    if not id or not addon.IsQuestInLog(id) or InCombatLockdown() then
        return
    end
    field:ToggleWatch(id)
    RefreshAfterLayout()
end

local function SetQuestieFocus(id, expected, clear)
    if not (ValidFocusId(id) and FocusReady() and addon.IsQuestInLog(id)) then return false end
    local command = FocusMethod(clear and "ClearFocusQuest" or "SetFocusQuest")
    -- ClearFocusQuest takes no ID. Recheck ownership immediately before
    -- either operation, then verify the result before watching or syncing.
    local current, known = GetQuestieFocusId()
    if not command or not known or current ~= expected or InCombatLockdown() then return false end
    local ok, result
    if clear then ok, result = pcall(command) else ok, result = pcall(command, id) end
    if not ok or (issecretvalue and issecretvalue(result)) or result ~= true then return false end
    current, known = GetQuestieFocusId()
    return known and current == (not clear and id or nil)
end

local progressSnapshots, changedQuests = {}, {}

function addon.CancelPendingAutoFocus()
    pendingAutoFocus = nil
    -- Older callbacks still need to update the baseline. Only a later
    -- progress notification can supersede a successful manual selection.
    for _, change in pairs(changedQuests) do change.silent = true end
end

local function ChangeFocus(id, expectedFocused)
    if InCombatLockdown() then return end
    local canToggle, wasFocused, current = GetFocusTarget(id)
    if not canToggle or (expectedFocused ~= nil and wasFocused ~= expectedFocused) then return end
    if not SetQuestieFocus(id, current, wasFocused) then return end
    addon.CancelPendingAutoFocus()
    if not wasFocused and addon.IsQuestInLog(id) then pcall(field.ToggleWatch, field, id, true) end
    RefreshAfterLayout()
end

addon.ToggleQuestieFocus = ChangeFocus

local reasons = FocusField(FocusField(questieAPI, "Enums"), "QuestUpdateTriggerReason")
local updateReasons = {
    QUEST_UPDATED = FocusField(reasons, "QUEST_UPDATED"),
    QUEST_ACCEPTED = FocusField(reasons, "QUEST_ACCEPTED"),
    QUEST_ABANDONED = FocusField(reasons, "QUEST_ABANDONED"),
    QUEST_TURNED_IN = FocusField(reasons, "QUEST_TURNED_IN"),
}
local canAutoFocus = updateReasons.QUEST_UPDATED
    and FocusMethod("RegisterForQuestUpdates") and FocusMethod("RegisterOnReady")
    and FocusMethod("SetFocusQuest") and C_QuestLog and C_QuestLog.GetInfo
    and C_QuestLog.GetQuestObjectives and C_QuestLog.IsComplete and C_QuestLog.IsFailed

GetSettingValue = function(key)
    if addon.MapReadouts.keys[key] then return addon.MapReadouts.Enabled(key) end
    if key == "autoFocusOnProgress" and not canAutoFocus then return end
    if key == "skipObjectives" and not addon.ApplyObjectiveFilter then return end
    if key == "showQuestObjectNameplates" and not addon.RefreshQuestObjectNameplate then return end
    if tooltipDefaults[key] or xpDefaultsOn[key] or key == "trackCurrentDungeonQuests" or key == "showDungeonRun"
        or key == "showQuestObjectNameplates" or key == "autoFocusOnProgress" or key == "autoCollapseCompletedQuests"
        or key == "showTrackerPartyTooltips" or key == "autoSelectDungeon" or key == "skipObjectives" then
        return GetJournalSettings()[key] ~= false
    end
    return GetJournalSettings()[key] == true
end

function addon.PopulateMapSettingsMenu(root)
    root:CreateTitle("Console Quest")
    for _, category in ipairs(categories) do
        local submenu = root:CreateButton(category.title)
        submenu:CreateButton("Open settings", function()
            if InCombatLockdown() then return end
            if panel:IsShown() then panel:Hide() end
            ShowPanelMenu(category.menu)
        end)
        for _, choice in ipairs(category.choices) do
            local label, command, key = unpack(choice)
            if choice == panStartChoice then
                local start = submenu:CreateButton("Pan mode start")
                for index, option in ipairs(panStartModes) do
                    start:CreateRadio(option[2], function(selected) return GetPanStartIndex() == selected end,
                        SetPanStartIndex, index)
                end
            elseif choice.modes then
                local submenuMode = submenu:CreateButton(label)
                for index, option in ipairs(choice.modes) do
                    submenuMode:CreateRadio(option, function(i) return choice.value() == choice.modes[i] end,
                        choice.selectMode, index)
                end
            elseif command == category.reset then
                submenu:CreateButton(label, function()
                    ApplyTrackerSetting(command)
                    return MenuResponse.Refresh
                end)
            elseif key then
                local checkbox = submenu:CreateCheckbox(label, function()
                    return GetSettingValue(key) == true
                end, function()
                    if not InCombatLockdown() then ApplyTrackerSetting(command) end
                    return MenuResponse.Refresh
                end)
                checkbox:SetEnabled(function()
                    return GetSettingValue(key) ~= nil and (not choice.canToggle or choice.canToggle())
                end)
            end
        end
    end
end

local function IsTrackedQuest(id)
    return addon.IsQuestInLog(id) and addon.IsControllerQuestTracked(id)
end

local function FocusProgressQuest(id, current, displayed)
    if current ~= id then return SetQuestieFocus(id, current) end

    -- The displayed quest differs, but Questie already focuses this one.
    -- Its setter skips both eligibility and Blizzard supertracking in this case.
    if not (C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID) then return false end
    local ok, _, capabilities = pcall(addon.GetQuestActionContext, id, true)
    if not (ok and capabilities and capabilities.canFocusQuest and SetQuestieFocus(id, current)
        and not InCombatLockdown() and IsTrackedQuest(id) and GetDisplayedFocusId() == displayed) then return false end
    local synced, result = pcall(C_SuperTrack.SetSuperTrackedQuestID, id)
    return synced and not (issecretvalue and issecretvalue(result)) and result ~= false
end

local function ScheduleAutoFocus()
    if not pendingAutoFocus or autoFocusScheduled or InCombatLockdown() then return end
    autoFocusScheduled = true
    C_Timer.After(0, function()
        autoFocusScheduled = nil
        if InCombatLockdown() then return end
        local candidates = pendingAutoFocus
        pendingAutoFocus = nil
        if not candidates or not GetSettingValue("autoFocusOnProgress") then return end

        local owner, known = GetQuestieFocusId()
        if not known then return end
        local current = GetDisplayedFocusId()
        for _, id in ipairs(candidates) do
            if id == current and IsTrackedQuest(id) then return end
        end
        table.sort(candidates)
        for _, id in ipairs(candidates) do
            if IsTrackedQuest(id) and FocusProgressQuest(id, owner, current) then
                field:QueueRefresh()
                return
            end
        end
    end)
end

local scanScheduled

local function ForgetQuestProgress(id)
    progressSnapshots[id], changedQuests[id] = nil, nil
    if pendingAutoFocus then
        for index = #pendingAutoFocus, 1, -1 do
            if pendingAutoFocus[index] == id then table.remove(pendingAutoFocus, index) end
        end
    end
end

local function ScanQuestProgress()
    scanScheduled = nil
    local changed, candidates = changedQuests, {}
    changedQuests = {}
    if not (FocusReady() and GetSettingValue("autoFocusOnProgress")) then return end
    for id, change in pairs(changed) do
        local current = addon.IsQuestInLog(id) and addon.ReadQuestProgress(id, progressSnapshots[id])
        if not current then
            -- A restricted or late read cannot replace the last usable counts.
            if change.retries > 0 then
                change.retries = change.retries - 1
                changedQuests[id] = change
            end
        elseif current.failed then
            ForgetQuestProgress(id)
        else
            if not change.silent and addon.HasQuestProgress(progressSnapshots[id], current)
                and addon.IsControllerQuestTracked(id) then
                candidates[#candidates + 1] = id
            end
            progressSnapshots[id] = current
        end
    end
    if next(changedQuests) then
        scanScheduled = true
        C_Timer.After(0.25, ScanQuestProgress)
    end
    if #candidates > 0 then
        pendingAutoFocus = candidates
        ScheduleAutoFocus()
    end
end

local function QueueQuestProgress(id)
    -- Questie can send one callback per objective for the same change.
    changedQuests[id] = {retries = 2}
    if not scanScheduled then
        scanScheduled = true
        C_Timer.After(0, ScanQuestProgress)
    end
end

local function SeedQuestProgress(id)
    progressSnapshots[id] = addon.ReadQuestProgress(id)
    if not progressSnapshots[id] then QueueQuestProgress(id) end
end

local function SeedQuestLog(snapshots, retries)
    if snapshots ~= progressSnapshots or not FocusReady() or not GetSettingValue("autoFocusOnProgress") then return end
    local ids = addon.GetJournalQuestLogIDs()
    if ids then
        for id in pairs(ids) do
            if not snapshots[id] then SeedQuestProgress(id) end
        end
    elseif retries > 0 then
        C_Timer.After(0.25, function() SeedQuestLog(snapshots, retries - 1) end)
    end
end

local function ResetQuestProgress()
    pendingAutoFocus, progressSnapshots, changedQuests = nil, {}, {}
    if canAutoFocus then SeedQuestLog(progressSnapshots, 2) end
end

if canAutoFocus then
    local function OnUpdate(id, _, reason)
        if (issecretvalue and issecretvalue(reason)) or reason == nil or not FocusReady()
            or not GetSettingValue("autoFocusOnProgress") or not ValidFocusId(id) then return end
        if reason == updateReasons.QUEST_TURNED_IN or reason == updateReasons.QUEST_ABANDONED then
            ForgetQuestProgress(id)
        elseif reason == updateReasons.QUEST_ACCEPTED then
            ForgetQuestProgress(id)
            SeedQuestProgress(id)
        elseif reason == updateReasons.QUEST_UPDATED then
            QueueQuestProgress(id)
        end
    end
    canAutoFocus = pcall(FocusMethod("RegisterOnReady"), ResetQuestProgress)
        and pcall(FocusMethod("RegisterForQuestUpdates"), OnUpdate)
end

local function ChangeExpansion(entry)
    if panel.fieldTracking then field:Toggle(entry) end
end

local function OpenDungeonRunDetails(entry)
    if InCombatLockdown() then return end
    local view
    local dungeon = entry.bossDungeon
    if dungeon then
        if entry.bossIndex then
            view = addon.GetDungeonBossLootView(dungeon, entry.bossIndex)
        else
            view = {name = dungeon.name .. " · Bosses", lootDungeon = dungeon,
                focus = entry.firstBossIndex and "boss:" .. entry.firstBossIndex, scroll = 0}
        end
    else
        local areas = entry.runAreas
        if #areas == 1 then
            view = addon.GetDungeonQuestView(areas[1])
        elseif areas[1] then
            view = {name = entry.text, dungeons = areas, focus = "dungeon:" .. areas[1].id, scroll = 0}
        end
    end
    if view then OpenDetails({id = view.id, text = view.name}, view) end
end

local function OpenTrackerQuest(entry, fromActions)
    local chain = entry.chain
    local selected = entry.id and entry or chain and chain.current
    if not selected then return end
    -- This order follows the page through quest changes and nested views.
    local order, seen = {fromActions = fromActions}, {}
    for _, row in ipairs(entries) do
        local track = row.chain
        local quest = row.key == entry.key and selected or row.id and row or track and track.current
        if quest and quest.id and not seen[quest.id] and (quest.id ~= selected.id or row.key == entry.key) then
            seen[quest.id] = true
            order[#order + 1] = {
                id = quest.id, text = quest.text or quest.name, key = row.key,
                route = track and track.route, root = track and (track.root or track.group and track.group.id),
            }
        end
    end
    OpenDetails({id = selected.id, text = selected.text or selected.name}, {
        questOrder = seen[selected.id] and order or nil, scroll = 0,
        questRoute = chain and chain.route, questChainRoot = chain and (chain.root or chain.group and chain.group.id),
    })
end

local function ActivateTrackerEntry(entry)
    if not entry then return end
    if entry.id or entry.chain then
        OpenTrackerQuest(entry)
    elseif entry.bossDungeon or entry.runAreas then
        OpenDungeonRunDetails(entry)
    end
end

field.OnHoverRow = function(row)
    if not (row and panel.fieldTracking and chrome:IsVisible())
        or menuKey or pendingMapAction or details:IsShown() or (questActions and questActions:IsShown()) then return end
    for i, entry in ipairs(entries) do
        if entry.key == row.key then
            if i ~= index then
                index = i
                Render(false)
            end
            return
        end
    end
end

field.OnClickRow = function(entry)
    if not (entry and (entry.id or entry.chain or entry.bossDungeon or entry.runAreas)) or InCombatLockdown() then return end
    if (entry.bossDungeon or entry.runAreas) and panel:IsShown()
        and (not panel.fieldTracking or (questActions and questActions:IsShown())) then panel:Hide() end
    local openedFromField = not panel:IsShown()
    if openedFromField then
        OpenTracker({key = entry.key}, nil, true)
    end
    if not panel.fieldTracking or (questActions and questActions:IsShown()) then return end
    if details:IsShown() then
        Refresh(entry.key)
    elseif chrome:IsVisible() then
        field.OnHoverRow(entry)
    else
        return
    end
    ActivateTrackerEntry(entry)
    if openedFromField and details:IsShown() then panel.closeWithDetails = true end
end

local function InputChord(key)
    return (IsAltKeyDown and IsAltKeyDown() and "ALT-" or "")
        .. (IsControlKeyDown and IsControlKeyDown() and "CTRL-" or "")
        .. (IsShiftKeyDown and IsShiftKeyDown() and "SHIFT-" or "")
        .. key
end

local function InputActions(chord)
    return GetBindingAction and GetBindingAction(chord, true), GetBindingFromClick and GetBindingFromClick(chord)
end

local function IsGameMenuInput(key)
    if key == "ESCAPE" then return true end
    local chord = InputChord(key)
    local action, clickAction = InputActions(chord)
    if action == "TOGGLEGAMEMENU" or clickAction == "TOGGLEGAMEMENU" then
        return true
    end
    return key == "PADFORWARD" and chord == key and (not action or action == "")
        and (not clickAction or clickAction == "")
end

local function CancelResume()
    resumeState, resumeTimer = nil, nil
end

local function SelectedQuestID()
    if GetActiveMenu() then return end
    if details:IsShown() then
        if details.chain or details.trackShelf or details.followUpList then
            return DetailsActionQuestID()
        end
        return details.questId
    end
    local entry = entries[index]
    return entry and entry.id
end

local function IsNativeGamepadUI()
    return InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled()
end

local function CaptureTrackerNavigation()
    local entry = entries[index]
    return {
        index = index, key = entry and entry.key,
        details = (details:IsShown() or details.suspended) and details:GetNavigationState() or nil,
        directJournal = panel.directJournal,
        returnToMenu = panel.returnToMenu,
        closeWithDetails = panel.closeWithDetails,
        menu = GetActiveMenu(),
    }
end

local function SelectQuestInMapLog(id)
    if not (C_QuestLog and C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(id)) then return end
    if C_QuestLog.SetSelectedQuest then C_QuestLog.SetSelectedQuest(id) end

    -- Opening Blizzard's quest details from addon code can taint Forever's native gamepad bindings.
    if IsNativeGamepadUI() then return end

    local map = WorldMapFrame
    local log = map and map.QuestLog
    if not (log and QuestMapFrame_ShowQuestDetails) or (map.IsMaximized and map:IsMaximized()) then return end
    if not log:IsShown() and map.HandleUserActionOpenSidePanel then
        map:HandleUserActionOpenSidePanel()
        if map.SidePanelToggle and map.SidePanelToggle.Refresh then map.SidePanelToggle:Refresh() end
    end
    if log:IsShown() then QuestMapFrame_ShowQuestDetails(id) end
end

local function IsMapPoint(mapX, mapY)
    return not (issecretvalue and (issecretvalue(mapX) or issecretvalue(mapY)))
        and type(mapX) == "number" and type(mapY) == "number" and mapX >= 0 and mapX <= 1 and mapY >= 0 and mapY <= 1
end

local function GetMapPoint(request)
    local spawn = request.spawn
    if spawn and type(spawn[1]) == "number" and type(spawn[2]) == "number" then
        local mapX, mapY = spawn[1] / 100, spawn[2] / 100
        if IsMapPoint(mapX, mapY) then return mapX, mapY end
    end
    if not C_QuestLog then return end
    local pins = C_QuestLog.GetQuestsOnMap and C_QuestLog.GetQuestsOnMap(request.mapId)
    for _, pin in ipairs(pins or {}) do
        if not pin.isMapIndicatorQuest and pin.questID == request.id and IsMapPoint(pin.x, pin.y) then
            return pin.x, pin.y
        end
    end
    if C_QuestLog.GetNextWaypointForMap then
        local mapX, mapY = C_QuestLog.GetNextWaypointForMap(request.id, request.mapId)
        if IsMapPoint(mapX, mapY) then return mapX, mapY end
    end
end

function addon.GetWorldMapQuestPoint(id)
    local mapID, _, spawn = QuestMapDestination(id)
    if mapID then
        local mapX, mapY = GetMapPoint({id = id, mapId = mapID, spawn = spawn})
        if mapX then return {mapID = mapID, x = mapX, y = mapY} end
    end
    local shownMapID = WorldMapFrame and WorldMapFrame:GetMapID()
    if not (issecretvalue and issecretvalue(shownMapID)) and type(shownMapID) == "number"
        and shownMapID > 0 and shownMapID ~= mapID then
        local mapX, mapY = GetMapPoint({id = id, mapId = shownMapID})
        if mapX then return {mapID = shownMapID, x = mapX, y = mapY} end
    end
end

function addon.IsQuestMapCenterPending()
    return mapCenterRequest ~= nil
end

function addon.GetOpenMapDisplay(api)
    if not api then return false end
    if api.Showing then return api.Showing() end
    return WorldMapFrame and WorldMapFrame:IsShown() and api.IsStitched and api.IsStitched() and "stitched" or false
end

local function CenterOpenedMap(request)
    if request.centering then return end
    request.centering = true
    local readyMapId
    local function CenterWhenReady()
        if mapCenterRequest ~= request then return end
        local map = WorldMapFrame
        local api = request.api
        local display = addon.GetOpenMapDisplay(api)
        if InCombatLockdown() or (GameMenuFrame and GameMenuFrame:IsShown()) then
            mapCenterRequest = nil
            return
        end
        if display == "pad" then
            -- The controller canvas has its own camera. The map underneath it
            -- can still report the player's zone after OpenWorldMap succeeds.
            mapCenterRequest = nil
            if request.id and addon.ShowPadQuestOnMap then addon.ShowPadQuestOnMap(request) end
            return
        end
        local currentMapId = map and map:IsShown() and map:GetMapID()
        if not (currentMapId and (request.opened or currentMapId == request.mapId) and display == "stitched") then
            readyMapId = nil
            return C_Timer.After(0.08, CenterWhenReady)
        end
        -- OpenMap can restore its player view on the first frame after the map opens.
        if currentMapId ~= readyMapId then
            readyMapId = currentMapId
            return C_Timer.After(0, CenterWhenReady)
        end
        local mapX, mapY = GetMapPoint(request)
        local worldX, worldY
        if mapX then worldX, worldY = api.WorldFromMap(request.mapId, mapX, mapY) end
        local enteredPan = addon.ShowQuestInMapPan and addon.ShowQuestInMapPan(request.id, api, worldX, worldY)
        if mapCenterRequest ~= request then return end
        mapCenterRequest = nil
        if not enteredPan and worldX and worldY and api.ShowWorld(worldX, worldY) and request.id and addon.FollowCenteredQuestPin then
            addon.FollowCenteredQuestPin(request.id, api, worldX, worldY)
        end
    end
    C_Timer.After(0, CenterWhenReady)
end

local function OpenQuestMap(mapId)
    local map = WorldMapFrame
    local readable, current = pcall(function()
        local shown = map and map:IsShown()
        if not (issecretvalue and issecretvalue(shown)) and shown then return map:GetMapID() end
    end)
    local opening = not readable or (issecretvalue and issecretvalue(current)) or current ~= mapId
    if C_Map and C_Map.OpenWorldMap then
        local ok, opened = pcall(C_Map.OpenWorldMap, mapId)
        return ok and not (issecretvalue and issecretvalue(opened)) and opened ~= false, opening
    end
    if not (map and map.IsShown and map.Show and map.SetMapID) then return false end
    local ok = pcall(function()
        if not map:IsShown() then map:Show() end
        map:SetMapID(mapId)
    end)
    return ok, opening
end

local function HighlightQuestPins(id, quest, opening)
    -- The public API only pulses placed icons. Until the destination is
    -- visible, success can mean another pin for this quest on the old view.
    local function FlashRegistered()
        if type(trackerUtils.FlashFinisher) == "function" then
            local result = trackerUtils:FlashFinisher(quest)
            return not (issecretvalue and issecretvalue(result)) and result ~= false
        end
    end
    if opening and trackerUtils then
        local ok, flashed = pcall(FlashRegistered)
        if ok and flashed then return end
    end
    if questieAPI and questieAPI.isReady then
        local ok, flashed = pcall(function()
            local highlight = questieAPI.HighlightQuestOnMap
            if type(highlight) == "function" then return highlight(id) end
        end)
        if ok and not (issecretvalue and issecretvalue(flashed)) and flashed == true then return end
    end
    if not opening and trackerUtils then pcall(FlashRegistered) end
end

local function OpenJournalMap(mapId, id, quest, spawn)
    if InCombatLockdown() or (issecretvalue and issecretvalue(mapId))
        or type(mapId) ~= "number" or mapId <= 0 or mapId % 1 ~= 0 then return end
    if addon.CancelCenteredQuestPin then addon.CancelCenteredQuestPin() end
    local api = OpenMapAPI
    local request = api and api.IsStitched and api.WorldFromMap and api.ShowWorld
        and {api = api, id = id, mapId = mapId, spawn = spawn}
    mapCenterRequest = request
    local opened, opening = OpenQuestMap(mapId)
    if not opened then
        mapCenterRequest = nil
        return
    end
    if request then
        CenterOpenedMap(request)
        C_Timer.After(1, function()
            if mapCenterRequest == request then mapCenterRequest = nil end
        end)
    end

    CancelResume()
    if panel:IsShown() and WorldMapFrame and not closeMapDetails then
        local state = CaptureTrackerNavigation()
        mapReturn = state
        if not WorldMapFrame:IsShown() then
            -- Forever can deliver the map open after the action returns.
            C_Timer.After(1, function()
                if mapReturn == state and not WorldMapFrame:IsShown() then mapReturn = nil end
            end)
        end
    end
    panel:Hide()
    if id then SelectQuestInMapLog(id) end
    if quest then HighlightQuestPins(id, quest, request or opening) end
    return true
end

function addon.ShowDungeonEntrance(dungeon)
    if InCombatLockdown() or not panel:IsShown() then return end
    local point = addon.GetDungeonEntrancePoint(dungeon)
    if point and IsMapPoint(point.x, point.y)
        and OpenJournalMap(point.mapID, nil, nil, {point.x * 100, point.y * 100}) then
        if addon.MarkDungeonEntrance then addon.MarkDungeonEntrance(point) end
        return true
    end
end

function QuestieControllerDetails_ShowQuestOnMap(questId)
    if InCombatLockdown() or not panel:IsShown() then return end
    local id = questId or SelectedQuestID()
    if not id then return end
    local mapId, quest, spawn = QuestMapDestination(id)
    OpenJournalMap(mapId, id, quest, spawn)
end

local function ShowTrackerQuestOnMap(entry)
    local map, quest, spawn = QuestMapDestination(entry.id)
    OpenJournalMap(map, entry.id, quest, spawn)
end

local function CloseForGameMenu()
    actionReturn = nil
    if addon.CancelQuestSharing then addon.CancelQuestSharing("Game Menu opened.") end
    CancelResume()
    mapReturn = nil
    mapCenterRequest = nil
    if addon.CancelCenteredQuestPin then addon.CancelCenteredQuestPin() end
    panel:Hide()
end

local function CloseForCombat()
    actionReturn = nil
    resumeTimer = nil
    mapReturn = nil
    mapCenterRequest = nil
    if addon.CancelCenteredQuestPin then addon.CancelCenteredQuestPin() end
    if panel:IsShown() then
        local settings = QuestieControllerDetailsSettings
        local entry = entries[index]
        if not closeMapDetails and type(settings) == "table" and settings.resumeAfterCombat == true then
            resumeState = (panel.directJournal or panel.returnToMenu or GetActiveMenu()) and CaptureTrackerNavigation()
                or {index = index, key = entry and entry.key}
        else
            resumeState = nil
        end
        panel:Hide()
    end
end

local function CloseQuestActions(keepPanel)
    if questActions and questActions:IsShown() then
        questActions.pressed = nil
        questActions:Hide()
        if panel:IsShown() and questActions.fromMap and not keepPanel then
            panel:Hide()
        elseif panel:IsShown() and details.suspended then
            details:Resume()
        elseif not (panel:IsShown() and details:IsShown()) then
            chrome:Show()
        end
    end
end

local SetQuestActionRows

local function DismissQuestActions()
    if questActions.parentOptions then
        local options, index = questActions.parentOptions, questActions.parentIndex
        questActions.parentOptions, questActions.parentIndex = nil, nil
        SetQuestActionRows(options, index)
    elseif questActions.closePanel and panel:IsShown() then
        panel:Hide()
    else
        CloseQuestActions()
    end
end

local function ShowWowheadLink(id)
    if InCombatLockdown() or (issecretvalue and issecretvalue(id))
        or type(id) ~= "number" or id <= 0 or id % 1 ~= 0 then return end
    if not wowhead then
        local frame = addon.CreateFrame("Frame", "WowheadLink", UIParent, "BackdropTemplate")
        frame:Hide()
        frame:SetFrameStrata("DIALOG")
        frame:SetToplevel(true)
        frame:SetClampedToScreen(true)
        frame:SetPoint("TOP", UIParent, "TOP", 0, -135)
        frame:SetSize(440, 140)
        frame:EnableMouse(true)
        addon.StyleQuestPanel(frame, 46)

        local heading = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
        heading:SetPoint("TOP", 0, -16)
        heading:SetWidth(400)
        frame.heading = heading

        local edit = addon.CreateFrame("EditBox", "WowheadURL", frame)
        edit:SetAutoFocus(false)
        edit:SetFontObject(GameFontHighlight)
        edit:SetTextInsets(8, 8, 0, 0)
        edit:SetSize(404, 28)
        edit:SetPoint("TOP", heading, "BOTTOM", 0, -12)
        local background = edit:CreateTexture(nil, "BACKGROUND")
        background:SetAllPoints()
        background:SetColorTexture(0, 0, 0, 0.8)
        frame.edit = edit

        local function Close() frame:Hide() end
        local close = addon.CreateFrame("Button", "WowheadClose", frame, "UIPanelButtonTemplate")
        close:SetPoint("TOP", edit, "BOTTOM", 0, -12)
        close:SetSize(144, 26)
        close:SetScript("OnClick", Close)
        frame.close = close
        edit:SetScript("OnEnterPressed", Close)
        edit:SetScript("OnEscapePressed", Close)
        edit:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
        edit:SetScript("OnKeyDown", function(_, key)
            if key ~= "C" or not IsControlKeyDown() then return end
            -- Let WoW copy the selection before closing. A reopened link,
            -- even for the same quest, belongs to a different request.
            local request = frame.request
            C_Timer.After(0.1, function()
                if not request or frame.request ~= request or not frame:IsVisible() then return end
                Close()
                local label = "Copied URL to clipboard"
                local message = addon.TranslateQuestLabel(label) or label
                if ActionStatus_DisplayMessage then ActionStatus_DisplayMessage(message, true)
                elseif UIErrorsFrame then UIErrorsFrame:AddMessage(message, 1, 1, 1) end
            end)
        end)

        frame:EnableGamePadButton(true)
        frame:SetScript("OnGamePadButtonDown", function(_, button)
            if button ~= "PAD2" then return true end
            Close()
            return false
        end)
        frame:SetScript("OnKeyDown", function(self, key)
            if InCombatLockdown() then self:EnableKeyboard(false) return end
            local handled = IsGameMenuInput(key)
            self:SetPropagateKeyboardInput(not handled)
            if handled then Close() end
        end)
        -- Cooperate with other dialogs when the shared positioning library
        -- is available. The frame and all input handlers belong to us.
        local stack = LibStub and LibStub("LibPopupStack-1.0", true)
        frame:SetScript("OnShow", function(self)
            if stack then stack:Register(self) end
        end)
        frame:SetScript("OnHide", function(self)
            if stack then stack:Unregister(self) end
            if self:IsShown() then return end
            self.request = nil
            edit:ClearFocus()
            edit:SetText("")
        end)
        wowhead = frame
    end
    local lang = GetLocale():sub(1, 2)
    local path = lang == "en" and "" or (lang == "zh" and "cn" or lang) .. "/"
    local name = addon.GetLiveQuestTitle(id) or questData.Quest(id, "name")
    if (issecretvalue and issecretvalue(name)) or type(name) ~= "string" or name == "" then name = nil end
    wowhead:Hide()
    wowhead.request = {}
    wowhead.heading:SetText("Wowhead Link" .. (name and ("\n" .. name) or ""))
    wowhead:SetHeight(wowhead.heading:GetStringHeight() + 110)
    wowhead.close:SetText(addon.ControlPrompt("PAD2", "B", CLOSE))
    wowhead.edit:SetText("https://www.wowhead.com/forever/" .. path .. "quest=" .. id)
    wowhead:EnableKeyboard(true)
    wowhead:SetPropagateKeyboardInput(true)
    wowhead:Show()
    -- Forcing focus under Forever's Smart Navigation taints controller bindings.
    if not (SmartNavigation and SmartNavigation:IsShown()) then wowhead.edit:SetFocus() end
end

local function GroupChatDestination()
    if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT", "Instance Chat" end
    if IsInRaid() then return "RAID", "Raid Chat" end
    if IsInGroup() then return "PARTY", "Party Chat" end
end

local function AddWowheadAction(options, id)
    options[#options + 1] = {
        text = "Wowhead Link", navigation = true,
        description = "Open a window with a copyable Wowhead link for this quest.",
        leaveTracker = true,
        allowOutsideLog = true,
        func = function() ShowWowheadLink(id) end,
    }
end

-- Questie owns persistent objective pin visibility and the map redraw.
-- Only this action still needs its menu builder.
local function AddQuestPinAction(options, id, actions)
    if not trackerMenu then return end
    local quest = actions.quest
    local function PinOption(current)
        if not current or not rawequal(current.quest, quest) or quest.Id ~= id or Questie.API.isReady ~= true then return end
        local hidden = quest.HideIcons
        if (issecretvalue and issecretvalue(hidden)) or (hidden ~= nil and type(hidden) ~= "boolean") then return end
        -- Show is a recovery action even if the quest has lost its map targets.
        if not hidden and not current.canFocusQuest then return end
        local add = trackerMenu.addShowHideQuestsOption
        if type(add) ~= "function" then return end
        local menu = {}
        add(menu, quest)
        local toggle = menu[1] and menu[1].func
        if type(toggle) ~= "function" or (issecretvalue and issecretvalue(toggle)) or quest.HideIcons ~= hidden then return end
        -- Questie changes the live flag before writing the saved flag. A missing
        -- store would leave a partial change. Focus can make the flags differ.
        local saved = Questie.db.char.TrackerHiddenQuests
        if (issecretvalue and issecretvalue(saved)) or type(saved) ~= "table"
            or (issecrettable and issecrettable(saved)) then return end
        local flag = saved[id]
        if (issecretvalue and issecretvalue(flag)) or (flag ~= nil and type(flag) ~= "boolean") then return end
        -- New keys can be blocked even in a readable store. Never probe by writing.
        local meta = getmetatable(saved)
        if meta ~= nil and rawget(saved, id) == nil
            and (type(meta) ~= "table" or rawget(meta, "__newindex") ~= nil) then return end
        return toggle, hidden == true
    end
    local ok, toggle, hidden = pcall(PinOption, actions)
    if not ok or not toggle then return end
    local function Apply()
        if InCombatLockdown() then return end
        -- The menu can outlive a tracker refresh or a change to icon visibility.
        local _, current = addon.GetQuestActionContext(id, true)
        local apply, nowHidden = PinOption(current)
        if apply and hidden == nowHidden and not InCombatLockdown() then apply() end
    end
    options[#options + 1] = {
        text = hidden and "Show Objective Pins" or "Hide Objective Pins",
        description = hidden and "Allow Questie to show this quest's objective pins again."
            or "Hides this quest's objective pins on the map and minimap. Turn-in pins stay visible.",
        func = function() pcall(Apply) end,
    }
end

-- Some delivery quests have a finisher before WoW confirms the turn-in.
-- Revalidate the exact record the player selected before opening its map.
local function ShowFallbackTurnIn(id, expected)
    if InCombatLockdown() then return end
    local _, actions = addon.GetQuestActionContext(id, true)
    if not actions or not actions.canShowFinisher or actions.quest ~= expected then return end
    local finishers = questData.GetQuestFinishers(id, expected)
    local point, area = questData.GetNearestEndpoint(finishers)
    local map = point and area and questData.GetUiMapIdByAreaId(area)
    if not map or map <= 0 then return end
    local opened, opening = OpenQuestMap(map)
    if opened then HighlightQuestPins(id, expected, opening) end
end

local function AddQuestLinkActions(options, id, quest)
    if not (C_ChatInfo and C_ChatInfo.SendChatMessage) then return end
    local link, isHyperlink = addon.GetQuestChatLink(id, nil, true)
    if not link and quest then
        -- The accepted ID is known even when Questie withholds its title.
        local ok, name = pcall(function() return quest.name end)
        if ok then link, isHyperlink = addon.GetQuestChatLink(id, name, true) end
    end
    if not link then return end
    local content = isHyperlink and "quest link" or "quest name and ID"
    local function Destinations()
        local choices = {}
        local function Add(channel, label, audience)
            choices[#choices + 1] = {
                text = label,
                description = "Post the " .. content .. " immediately " .. audience .. ".",
                func = function()
                    -- Never redirect to another channel if the group changed.
                    if channel ~= "SAY" and channel ~= GroupChatDestination() then return end
                    if not InCombatLockdown() and addon.IsQuestInLog(id) and C_ChatInfo and C_ChatInfo.SendChatMessage then
                        C_ChatInfo.SendChatMessage(link, channel)
                    end
                end,
            }
        end
        local channel, label = GroupChatDestination()
        if channel then Add(channel, label, "in your group's chat") end
        Add("SAY", "Say", "to nearby players in /say")
        return choices
    end
    options[#options + 1] = {
        text = isHyperlink and "Link in Chat" or "Post Name and ID in Chat",
        description = "Choose where to post the " .. content .. ".",
        navigation = true,
        destinations = Destinations,
    }
end

local function ResumeAfterQuestAction(state)
    C_Timer.After(0.1, function()
        if actionReturn ~= state then return end
        if InCombatLockdown() or (GameMenuFrame and GameMenuFrame:IsShown()) then
            actionReturn = nil
            return
        end
        local popup = StaticPopup_Visible and (StaticPopup_Visible("ABANDON_QUEST")
            or StaticPopup_Visible("ABANDON_QUEST_WITH_ITEMS"))
        local log = QuestLogExFrame or ClassicQuestLog or QuestLogFrame
        if popup or (wowhead and wowhead:IsShown()) or (log and log:IsShown()) or (WorldMapFrame and WorldMapFrame:IsShown())
            or (GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()) then
            ResumeAfterQuestAction(state)
            return
        end
        actionReturn = nil
        OpenTracker(state)
    end)
end

local function ActivateQuestAction(index)
    if menuKey or InCombatLockdown() or not (questActions and questActions:IsShown()) then return end
    local action = questActions.options[index]
    local id = questActions.questId
    if not (action and (action.allowOutsideLog or addon.IsQuestInLog(id))) then
        CloseQuestActions()
        return
    elseif action.destinations then
        questActions.parentOptions, questActions.parentIndex = questActions.options, index
        SetQuestActionRows(action.destinations(), 1)
        return
    elseif action.leaveTracker then
        local state = not closeMapDetails and CaptureTrackerNavigation()
        CancelResume()
        leavingMapForAction = closeMapDetails ~= nil
        panel:Hide()
        action.func()
        if state then
            actionReturn = state
            ResumeAfterQuestAction(state)
        end
        return
    else
        CloseQuestActions(action.keepPanel)
    end
    action.func()
end

local function ShowQuestActionDescription(index)
    local action = questActions.options[index]
    if action then questActions.description:SetText(action.description) end
end

local function SelectQuestAction(index)
    questActions.index = (index - 1) % #questActions.options + 1
    for i = 1, #questActions.options do
        local row = questActions.rows[i]
        addon.SetJournalSelected(row, i == questActions.index)
    end
    questActions.list:Reveal(questActions.rows[questActions.index])
    ShowQuestActionDescription(questActions.index)
end

local function LayoutQuestActions(self)
    -- Native tags may only become readable when the pin's rewards arrive.
    local title = addon.GetQuestActionTitle(self.entry)
    self.nameText:SetText(title)
    local width = panelWidth - 34
    local top = 14 + math.ceil(self.nameText:GetStringHeight()) + 8
    local gap = self.options[#self.options].danger and #self.options > 1 and 9 or 0
    local preview, needsRewardData = {}
    if self.pinEntry then
        preview[1], preview[2], preview[3], needsRewardData =
            addon.GetMapQuestPreview(self.questId, self.pinEntry.waypoint, self.loadedObjectives)
        if preview[2] == "" and self.loadingObjectives then preview[2] = "Loading objectives…" end
    end
    local heights, fixedPreviewHeight = {}, 0
    for i, line in ipairs(self.preview) do
        local text = preview[i]
        if text and text ~= "" then
            line:ClearAllPoints()
            line:SetWidth(width)
            line:SetText(text)
            line:SetMaxLines(i == 2 and 0 or 2)
            line:SetHeight(0)
            line:Show()
        else
            line:Hide()
        end
    end
    -- Recheck after each data load. Localized objectives and coin strings can grow.
    local objectives, rewards = self.preview[2], self.preview[3]
    local inline = objectives:IsShown() and rewards:IsShown() and not preview[2]:find("\n", 1, true)
        and objectives:GetUnboundedStringWidth() + rewards:GetUnboundedStringWidth() + 16 <= width
    if inline then
        local right = math.ceil(rewards:GetUnboundedStringWidth()) + 1
        objectives:SetWidth(width - right - 12)
        rewards:SetWidth(right)
    elseif rewards:IsShown() then
        rewards:SetText("Rewards  ·  " .. preview[3])
    end
    for i, line in ipairs(self.preview) do
        if line:IsShown() then
            local height = math.ceil(line:GetStringHeight())
            if i ~= 2 and not (i == 3 and inline) then
                local _, fontSize = line:GetFont()
                height = math.min(height, 2 * (math.ceil(fontSize) + 2))
                fixedPreviewHeight = fixedPreviewHeight + height + 6
            end
            heights[i] = height
        end
    end
    if inline then heights[2] = math.max(heights[2], heights[3]) end
    local sizes = addon.JournalRowSizes
    local rowStep = sizes.single + sizes.gap
    local bottom = 42 + self.footerHeight
    local baseHeight = top + 8 + #self.options * rowStep + gap + bottom
    if heights[2] then
        local screenHeight = UIParent:GetHeight() * UIParent:GetEffectiveScale() / self:GetEffectiveScale()
        local available = math.floor(screenHeight - 24 - baseHeight - fixedPreviewHeight - 10)
        if heights[2] > available then
            local _, fontSize = objectives:GetFont()
            local lineHeight = math.ceil(fontSize) + 2
            -- On short screens, scroll the actions before losing the objective preview.
            available = math.max(available, math.min(2 * lineHeight, available + (#self.options - 1) * rowStep))
            local maxLines = math.floor(available / lineHeight)
            heights[2] = maxLines > 0 and math.min(available, heights[2]) or nil
            if heights[2] then objectives:SetMaxLines(maxLines) end
        end
    end
    local offset = top
    for i, line in ipairs(self.preview) do
        local height = heights[i]
        if i == 3 and inline and heights[2] then
            line:SetPoint("LEFT", objectives, "RIGHT", 12, 0)
            line:SetHeight(height)
        elseif height then
            line:SetPoint("TOPLEFT", 17, -offset)
            line:SetHeight(height)
            offset = offset + height + 6
        else
            line:Hide()
        end
    end
    self.headerRule:SetPoint("TOPLEFT", 17, -offset)
    local rowOffset = 0
    for i = 1, #self.options do
        local row = self.rows[i]
        row.revealTop = rowOffset
        if self.options[i].danger then rowOffset = rowOffset + gap end
        row.listTop = rowOffset
        row:SetPoint("TOPLEFT", 0, -rowOffset)
        rowOffset = rowOffset + rowStep
    end
    local rowsBottom = self.list:Fit(offset + 8, rowOffset, bottom)
    self:SetSize(panelWidth, rowsBottom + bottom)
    self.list:Reveal(self.rows[self.index])
    return needsRewardData
end

local function ClearQuestActionObjectives(self)
    if self.objectiveLoad then self.objectiveLoad:Cancel() end
    self.objectiveLoad, self.loadedObjectives, self.loadingObjectives = nil, nil, nil
end

-- Keep the pin's preview alive only while this particular menu is open.
-- The client's data event can arrive before all the objective names do.
local function LoadQuestActionObjectives(self, entry)
    local attempts, ticker = 0
    ticker = C_Timer.NewTicker(0.2, function()
        if self.objectiveLoad ~= ticker or self.pinEntry ~= entry then
            ticker:Cancel()
            return
        end
        attempts = attempts + 1
        local ok, objectives = pcall(addon.GetLoadedMapObjectives, entry.id)
        if not ok then objectives = nil end
        if not objectives and attempts < 20 then return end
        ticker:Cancel()
        self.objectiveLoad, self.loadingObjectives = nil, nil
        self.loadedObjectives = objectives
        LayoutQuestActions(self)
    end)
    self.objectiveLoad = ticker
end

-- Keep the same frame and any pending map data while choosing a channel.
SetQuestActionRows = function(options, selected)
    questActions.pressed = nil
    questActions.options = options
    questActions.index = selected
    questActions.page = (questActions.page or 0) + 1
    if questActions.parentOptions then
        questActions:RegisterEvent("GROUP_ROSTER_UPDATE")
    else
        questActions:UnregisterEvent("GROUP_ROSTER_UPDATE")
    end
    questActions.mouseX, questActions.mouseY = addon.RememberJournalPointer()
    questActions.footerHeight = questActions.footer:SetPrompts({
        {"DIRPADVERTICAL", "↑↓", "Select", disabled = #options < 2},
        {"PAD1", "A", "Confirm"},
        {"PAD2", "B", "Back"},
    }, "menu")
    for i, action in ipairs(questActions.options) do
        local row = questActions.rows[i]
        if not row then
            row = addon.CreateFrame("Button", "QuestActionRow", questActions.list)
            row:SetSize(panelWidth - 34, addon.JournalRowSizes.single)
            row:RegisterForClicks("LeftButtonUp")
            addon.EnableJournalBack(row)
            addon.StyleJournalChoice(row)
            row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            row.label:SetPoint("LEFT", 10, 0)
            row.arrow = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            row.arrow:SetPoint("RIGHT", -10, 0)
            row.arrow:SetText("|TInterface\\ChatFrame\\ChatFrameExpandArrow:12:12|t")
            -- A held mouse click must not activate a recycled row if the
            -- controller switches between actions and chat before release.
            row:SetScript("OnMouseDown", function(self, button)
                if button == "LeftButton" then self.pressPage = questActions.page end
            end)
            row:SetScript("OnClick", function(self)
                local page = self.pressPage
                self.pressPage = nil
                if not questActions.pressed and (not page or page == questActions.page) then
                    ActivateQuestAction(i)
                end
            end)
            questActions.rows[i] = row
        end
        row.label:SetText(action.text)
        row.label:SetTextColor(unpack(action.danger and colors.locked or colors.questTitle))
        row.arrow:SetShown(action.navigation == true)
        row:Show()
    end
    for i = #questActions.options + 1, #questActions.rows do
        questActions.rows[i]:Hide()
    end
    local needsRewardData = LayoutQuestActions(questActions)
    SelectQuestAction(selected)
    return needsRewardData
end

local function ShowQuestActions(entry, options, fromMap, closePanel)
    if #options == 0 then return end
    FinishDrag()
    if not questActions then
        questActions = addon.CreateFrame("Frame", "QuestActions", panel, "BackdropTemplate")
        questActions:SetPoint("TOPLEFT", panel, "TOPLEFT")
        questActions:SetFrameStrata("DIALOG")
        questActions:SetClampedToScreen(true)
        questActions.list = CreateMenuList(questActions)
        -- A missed row OnEnter must not leave the previous action selected.
        -- Only pointer movement can override the D-pad or a new page's selection.
        questActions:SetScript("OnUpdate", function(self)
            local x, y = GetCursorPosition()
            if x == self.mouseX and y == self.mouseY then return end
            self.mouseX, self.mouseY = x, y
            if self.pressed or InCombatLockdown() or not self:IsMouseOver() then return end
            if self.list.overflow and not self.list:GetParent():IsMouseOver() then return end
            local focus = GetMouseFoci and GetMouseFoci()[1]
            for i = 1, #self.options do
                local row = self.rows[i]
                if (not focus or focus == row) and row:IsMouseOver() then
                    if i ~= self.index then SelectQuestAction(i) end
                    return
                end
            end
        end)
        local divider = addon.StyleQuestPanel(questActions, 55, 40)
        questActions.footer = addon.CreateJournalFooter(questActions, divider)
        addon.CreateQuestPanelCloseButton(questActions, DismissQuestActions)
        local heading = questActions:CreateFontString(nil, "ARTWORK", addon.JournalTitleFont)
        heading:SetPoint("TOPLEFT", 17, -14)
        heading:SetWidth(panelWidth - 50)
        heading:SetJustifyH("LEFT")
        heading:SetWordWrap(true)
        heading:SetTextColor(unpack(colors.heading))
        questActions.nameText = heading
        questActions.headerRule = questActions:CreateTexture(nil, "BORDER")
        questActions.headerRule:SetSize(panelWidth - 34, 1)
        questActions.headerRule:SetColorTexture(0.65, 0.48, 0.26, 0.42)
        questActions.preview = {}
        for i = 1, 3 do
            local line = questActions:CreateFontString(nil, "ARTWORK", i == 2 and "GameFontHighlight" or "GameFontHighlightSmall")
            line:SetWidth(panelWidth - 34)
            line:SetJustifyH("LEFT")
            line:SetJustifyV("TOP")
            line:SetWordWrap(true)
            if i ~= 2 then line:SetTextColor(unpack(colors.secondary)) end
            questActions.preview[i] = line
        end
        questActions:SetScript("OnEvent", function(self, event, id, success)
            if event == "GROUP_ROSTER_UPDATE" then
                -- A replacement group can have the same chat channel.
                if self.parentOptions then
                    if InCombatLockdown() then CloseForCombat() else DismissQuestActions() end
                end
            elseif event == "QUEST_ITEM_UPDATE" and self.pinEntry then
                LayoutQuestActions(self)
            elseif event == "QUEST_DATA_LOAD_RESULT" and self.pinEntry and self.questId == id then
                self:UnregisterEvent("QUEST_DATA_LOAD_RESULT")
                if success then LayoutQuestActions(self) end
            end
        end)
        questActions:SetScript("OnHide", function(self)
            self:UnregisterEvent("QUEST_ITEM_UPDATE")
            self:UnregisterEvent("QUEST_DATA_LOAD_RESULT")
            self:UnregisterEvent("GROUP_ROSTER_UPDATE")
            ClearQuestActionObjectives(self)
            self.entry, self.pinEntry = nil, nil
            self.parentOptions, self.parentIndex, self.pressed = nil, nil, nil
        end)
        questActions.description = questActions:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        questActions.description:SetPoint("BOTTOMLEFT", divider, "TOPLEFT", 5, 6)
        questActions.description:SetPoint("BOTTOMRIGHT", divider, "TOPRIGHT", -5, 6)
        questActions.description:SetJustifyH("LEFT")
        questActions.description:SetWordWrap(true)
        questActions.description:SetMaxLines(2)
        questActions.description:SetTextColor(unpack(colors.secondary))
        questActions.rows = {}
    end
    local hasDetails = details:IsShown() or details.suspended
    questActions.questId = entry.id
    questActions:ClearAllPoints()
    questActions:SetPoint("TOPLEFT", hasDetails and details or panel, "TOPLEFT")
    questActions.fromMap = fromMap
    questActions.closePanel = closePanel
    ClearQuestActionObjectives(questActions)
    questActions.pinEntry = entry.fromPin and entry or nil
    if questActions.pinEntry then
        questActions:RegisterEvent("QUEST_ITEM_UPDATE")
    else
        questActions:UnregisterEvent("QUEST_ITEM_UPDATE")
    end
    questActions.loadingObjectives = entry.fromPin and C_Timer and type(C_Timer.NewTicker) == "function"
        and C_QuestLog and type(C_QuestLog.GetQuestObjectives) == "function"
        and type(HaveQuestData or C_QuestLog.HaveQuestData) == "function"
    questActions.entry = entry
    questActions.parentOptions, questActions.parentIndex = nil, nil
    local needsRewardData = SetQuestActionRows(options, 1)
    if details:IsShown() then details:Suspend() end
    chrome:Hide()
    questActions:Show()
    if questActions.loadingObjectives then LoadQuestActionObjectives(questActions, entry) end
    if needsRewardData and C_QuestLog and C_QuestLog.RequestLoadQuestByID then
        questActions:RegisterEvent("QUEST_DATA_LOAD_RESULT")
        if not pcall(C_QuestLog.RequestLoadQuestByID, entry.id) then
            questActions:UnregisterEvent("QUEST_DATA_LOAD_RESULT")
        end
    end
    return true
end

local function OpenQuestActions(entry, fromDetails, fromMap, closePanel)
    if not (entry and entry.id) then return end
    local options, id = {}, entry.id
    local quest, capabilities, accepted = addon.GetQuestActionContext(id)
    if (accepted or entry.fromPin) and not fromDetails then
        options[#options + 1] = {
            text = "Quest Details", navigation = true,
            description = entry.fromPin and "Read the full objectives and rewards in the journal.",
            keepPanel = true,
            allowOutsideLog = entry.fromPin,
            func = function()
                if entry.fromPin and type(details.questList) == "table" then
                    details:Activate(true)
                    return
                end
                if fromMap then
                    OpenDetails(entry, entry.fromPin and {pinQuest = entry, returnToPinActions = true, scroll = 0} or nil)
                else
                    OpenTrackerQuest(entry, true)
                end
                if closePanel then panel.closeWithDetails = true end
            end,
        }
    end
    if fromDetails and details:IsQuestPage() and not details.followUpList then
        local route, _, existing = details:GetQuestChain()
        if route then
            options[#options + 1] = {
                text = existing and "Back to Chain" or "Quest Chain", navigation = true,
                allowOutsideLog = true,
                func = function() details:OpenQuestChain() end,
            }
        end
    end
    local waypoint = entry.waypoint or addon.GetWorldMapQuestPoint(id)
    if CanSetQuestWaypoint(waypoint) then
        options[#options + 1] = {
            text = "Set Waypoint",
            description = entry.waypoint and "Place a waypoint at this map marker.",
            allowOutsideLog = true,
            func = function() addon.SetQuestWaypoint(waypoint, entry.text) end,
        }
    end
    local map, mappedQuest, _, turnIn = QuestMapDestination(id)
    local showTurnIn = turnIn and (accepted or fromDetails or entry.step)
    local showUnloggedQuest = not quest and (entry.step or (fromDetails and details.chain))
    if map and (showTurnIn or showUnloggedQuest) then
        options[#options + 1] = {
            text = turnIn and "Show Turn-in" or "Show on Map", navigation = true,
            allowOutsideLog = not accepted,
            func = function() ShowTrackerQuestOnMap(entry) end,
        }
    elseif mappedQuest and capabilities and capabilities.canShowFinisher then
        options[#options + 1] = {
            text = "Show Turn-in", navigation = true,
            leaveTracker = true,
            func = function() ShowFallbackTurnIn(id, capabilities.quest) end,
        }
    end
    if addon.GetQuestWaypoint() then
        options[#options + 1] = {
            text = "Clear Waypoint",
            allowOutsideLog = true,
            func = function() addon.ClearQuestWaypoint() end,
        }
    end
    local target = fromDetails and details:GetChainTrackTarget()
    if entry.step and entry.chain then
        local chain = entry.chain
        target = addon.GetChainTrackTarget(chain.route, chain.group)
    end
    if target then
        local tracked = addon.GetChainTracking(target.key)
        options[#options + 1] = {
            text = tracked and "Untrack Chain" or "Track Chain",
            description = tracked and "Remove this quest chain from your Tracked Chains list."
                or "Add this quest chain to your Tracked Chains list.",
            allowOutsideLog = true,
            func = function()
                addon.UpdateChainTracking(target, tracked and "untrack" or "track")
                details:Refresh()
            end,
        }
    end
    if accepted then
        local tracked = addon.IsControllerQuestTracked(id)
        options[#options + 1] = {
            text = tracked and "Hide from Tracker" or "Show in Tracker",
            description = tracked and "The quest stays in your quest log." or nil,
            func = function() ChangeVisibility(id) end,
        }
    end
    if capabilities and capabilities.quest then AddQuestPinAction(options, id, capabilities) end
    local route = fromDetails and details.chain
    if (accepted or route) and addon.CanShareQuest and addon.CanShareQuest(id) then
        options[#options + 1] = {
            text = "Share Quest",
            description = "Offer this quest to party members who can accept it.",
            allowOutsideLog = not accepted,
            func = function() addon.ShareQuests({id}) end,
        }
    end
    if accepted then AddQuestLinkActions(options, id, quest) end
    if accepted or fromDetails or fromMap or entry.step then AddWowheadAction(options, id) end
    if accepted and addon.CanRequestAbandon(id) then
        options[#options + 1] = {
            text = "Abandon Quest", navigation = true, danger = true,
            description = "Ask for confirmation before removing the quest from your log.",
            leaveTracker = true,
            func = function()
                if not addon.RequestQuestAbandon(id) then
                    print("Console Quest: Could not open the confirmation. Check your quest log and try again.")
                end
            end,
        }
    end
    return ShowQuestActions(entry, options, fromMap, closePanel)
end

function addon.OpenMapQuestActions(entry, fromMap)
    if not InCombatLockdown() then return OpenQuestActions(entry, details.pinQuest ~= nil, fromMap) end
end

function details:BackToTrackerActions()
    -- Rebuild actions from the current row. A refresh may have removed it
    -- or the player may have browsed to a different quest in Details.
    local id, key = self.questId
    for _, quest in ipairs(self.questOrder) do
        if quest.id == id then key = quest.key break end
    end
    local entry = panel.fieldTracking and entries[index]
    if not (key and entry and entry.key == key and addon.IsQuestInLog(id))
        or InCombatLockdown() then return self:Hide() end
    if entry.chain then
        local group = entry.chain.group
        local step = group and group.id == id and group
        if group and not step then
            for _, candidate in ipairs(group.prerequisites) do
                if candidate.id == id then step = candidate break end
            end
        end
        if not step then return self:Hide() end
        entry = {key = entry.key, id = id, text = step.name, chain = entry.chain, step = step}
    elseif entry.id ~= id then
        return self:Hide()
    end
    local closePanel = panel.closeWithDetails
    panel.closeWithDetails = nil
    self:Hide()
    if not OpenQuestActions(entry, false, false, closePanel) and closePanel then panel:Hide() end
end

local function OpenTrackerQuestActions(entry)
    local openedFromField = not panel:IsShown()
    if openedFromField then OpenTracker({key = entry.key}, nil, true) end
    local actionsShown = questActions and questActions:IsShown()
    if not panel.fieldTracking
        or not (chrome:IsVisible() or details:IsShown() or actionsShown) then return end
    local closePanel = openedFromField or (actionsShown and questActions.closePanel)
    if not openedFromField then Refresh(entry.key) end
    if not OpenQuestActions(entry, false, false, closePanel) and openedFromField then panel:Hide() end
end

function field.OnQuestClick(entry, button)
    if not (entry and entry.id) or InCombatLockdown() then return end
    local binding = mouse.GetClickBinding(button)
    if binding == "Shift-LeftButton" and ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow() then
        local name = addon.IsQuestInLog(entry.id) and (entry.name or (entry.step and entry.step.name))
        local link = addon.GetQuestChatLink(entry.id, name)
        if link then ChatEdit_InsertLink(link) end
        return
    end
    local action = mouse.FindBoundAction(mouse.quests, binding)
    if not action then return end
    local key = action[1]
    if key == "details" then
        field.OnClickRow(entry)
    elseif key == "actions" then
        OpenTrackerQuestActions(entry)
    elseif key == "objectives" then
        field:ToggleQuestObjectives(entry)
    elseif key == "map" then
        ShowTrackerQuestOnMap(entry)
    elseif key == "focus" then
        ChangeFocus(entry.id)
    elseif key == "hide" and CanHideTrackerQuest(entry.id) then
        ChangeVisibility(entry.id)
    end
end

function field.OnHeaderClick(entry, button)
    local action = mouse.FindBoundAction(mouse.headers, mouse.GetClickBinding(button))
    if not action then return end
    if action[1] == "toggle" then
        field:Toggle(entry)
    elseif not InCombatLockdown() and GetActiveMenu() ~= mainMenu then
        if panel:IsShown() then panel:Hide() end
        QuestieControllerDetails_ToggleJournal()
    end
end

local function OpenDetailsActions()
    if details.followUpList then
        local quest = details.focused and details.focused.quest
        if quest and CanOpenDetailsActions(quest.id) then
            OpenQuestActions({id = quest.id, text = quest.text}, true)
        end
        return
    end
    if details.pinQuest then return addon.OpenMapQuestActions(details.pinQuest) end
    if type(details.questList) == "table" then
        local quest = details.focused and details.focused.quest
        if quest then return addon.OpenMapQuestActions(quest) end
        return
    end
    local id = DetailsActionQuestID()
    if not id then return end
    local weekly = addon.foreverDungeonWeeklies[id]
    local name = id == details.questId and not details.chain and details.questName
        or addon.GetLiveQuestTitle(id)
        or questData.Quest(id, "name")
        or (weekly and weekly.name)
    OpenQuestActions({id = id, text = name or ("Quest #" .. id)}, true)
end

local function StopDetailScroll()
    if detailScrollKey then
        detailScrollKey = nil
        panel:SetScript("OnUpdate", nil)
    end
end

local function StartDetailScroll(key)
    if detailScrollKey == key then return end
    StopDetailScroll()
    local step = key == "PADDUP" and -1 or 1
    if not details:BrowseVertically(step) then return end
    detailScrollKey = key
    local wait = 0.28
    panel:SetScript("OnUpdate", function(_, elapsed)
        wait = wait - elapsed
        if wait <= 0 then
            wait = 0.075
            if InCombatLockdown() or not details:IsShown() or not details:BrowseVertically(step) then
                StopDetailScroll()
            end
        end
    end)
end

details:HookScript("OnHide", StopDetailScroll)

local function HandleDetailsButton(button)
    if button == "PADDUP" or button == "PADDDOWN" then
        if details.expandedLootKey then
            details:BrowseItem(button == "PADDUP" and -1 or 1)
            return
        end
        local hasSelectableRows = (details.chain and not details.chain.sourceGuide) or details.lootDungeon
            or details.trackShelf or details.questList
        if hasSelectableRows then
            details:MoveSelection(button == "PADDUP" and -1 or 1)
        else
            StartDetailScroll(button)
        end
        return
    end

    StopDetailScroll()
    if button == "PAD1" then
        details:Activate(details.chain ~= nil)
    elseif button == "PADLTRIGGER" and details:GetSummaryDungeon() then
        details:SwitchDungeonTab()
    elseif button == "PADLSHOULDER" and details.trackShelf then
        details:ChangeTrackedChain("expansion")
    elseif button == "PADLSHOULDER" and details.chain then
        if details:CanExpandQuest(details.focused) then details:Activate() end
    elseif button == "PADLSHOULDER" then
        local binding, id = DetailsLeftShoulder()
        if binding == "compare" then
            details:ToggleRewardComparison()
        elseif binding == "share" then
            addon.ShareQuests({id})
        end
    elseif button == "PADRSHOULDER" and details.lootDungeon then
        details:OpenAllDungeonLoot()
    elseif button == "PADRSHOULDER" then
        OpenDetailsActions()
    elseif button == "PAD3" and (details.trackShelf or details.questList == true) then
        ChangeFocus(DetailsActionQuestID())
    elseif button == "PAD4" then
        if details.lootDungeon then
            details:CycleBossSort()
        elseif details.questList then
            if details.questList == true then ChangeVisibility(DetailsActionQuestID()) end
        elseif details.trackShelf then
            details:ChangeTrackedChain("tracking")
        elseif details.chain then
            details:JumpToChainStep()
        else
            details:ToggleQuestText()
        end
    elseif button == "PADDLEFT" or button == "PADDRIGHT" then
        local direction = button == "PADDLEFT" and -1 or 1
        if details.trackShelf then
            details:SwitchChainView()
        elseif details.questList == true then
            local previous, following = details:GetAdjacentQuestLogZones()
            local target = following
            if direction < 0 then target = previous end
            if target then details:SelectRow(target, true) end
        elseif details.dungeon then
            details:BrowseDungeons(direction)
        elseif details.lootDungeon then
            details:BrowseBossPages(direction)
        elseif details:IsQuestPage() then
            local key = details:BrowseQuests(direction)
            if key then
                for i, entry in ipairs(entries) do
                    if entry.key == key then
                        index, panel.revealQuestKey = i, key
                        break
                    end
                end
            end
        end
    end
end

local function MoveTrackerSelection(step, acrossRow)
    if #entries == 0 then return end
    local portraitRow = entries[index].portraitRow
    local target = index + step
    if acrossRow then
        if target < portraitRow.first or target > portraitRow.last then return end
    elseif portraitRow then
        target = step < 0 and portraitRow.first - 1 or portraitRow.last + 1
        local adjacent = entries[target]
        local adjacentRow = adjacent and adjacent.portraitRow
        if adjacentRow then
            target = math.min(adjacentRow.last, adjacentRow.first + index - portraitRow.first)
        end
    end
    index = (target - 1) % #entries + 1
    Render()
end

local function HandleTrackerButton(button)
    local entry = entries[index]
    if button == "PADDUP" or button == "PADDDOWN" then
        MoveTrackerSelection(button == "PADDUP" and -1 or 1)
    elseif entry and entry.portraitRow and (button == "PADDLEFT" or button == "PADDRIGHT") then
        MoveTrackerSelection(button == "PADDLEFT" and -1 or 1, true)
    elseif entry and entry.bossDungeon and (button == "PADLSHOULDER" or button == "PADRSHOULDER") then
        if lootPreview:ChangePage(button == "PADLSHOULDER" and -1 or 1) then Render(false) end
    elseif button == "PADDLEFT" then
        OpenQuestLog(entry and entry.id)
    elseif button == "PADRSHOULDER" then
        if HasDungeonRunActions(entry) then OpenDungeonRunMenu(entry) else OpenQuestActions(entry) end
    elseif button == "PADLSHOULDER" then
        ChangeExpansion(entries[index])
    elseif button == "PAD1" then
        ActivateTrackerEntry(entries[index])
    elseif button == "PAD3" then
        local entry = entries[index]
        if entry and entry.destination == "dungeon" then
            OpenDungeonCatalogue()
        elseif entry and entry.destination == "attunements" then
            local view = addon.GetAccessIndexView()
            OpenDetails({text = view.name}, view)
        elseif entry then
            ChangeFocus(entry.id)
        end
    elseif button == "PAD4" then
        local entry = entries[index]
        if entry and entry.sortable then
            TrackerSort(1)
            Refresh("field:quests")
        elseif entry and entry.hasCompleted then
            field:ToggleCompleted(entry)
        elseif CanHideTrackerQuest(entry and entry.id) then
            ChangeVisibility(entry.id)
        end
    end
end

local function HandleDungeonListButton(button)
    if button == "PADDUP" or button == "PADDDOWN" then
        details:MoveSelection(button == "PADDUP" and -1 or 1)
    elseif button == "PAD1" then
        details:Activate()
    elseif button == "PAD2" then
        closeOnRelease = true
    elseif details.dungeonFilterMenu then
        return
    elseif button == "PADRSHOULDER" and details.filterDungeonList then
        details:OpenDungeonBosses()
    elseif button == "PADDLEFT" or button == "PADDRIGHT" then
        details:MoveDungeonPage(button == "PADDLEFT" and -1 or 1)
    elseif button == "PAD4" and details.filterDungeonList then
        details:OpenDungeonFilters()
    end
end

-- Use the same live slots as footer clicks. A modal may cover another footer
-- that still has its own bindings, so only the foreground page gets input.
local function AllowsJournalButton(button, menu)
    local owner = menu or (questActions and questActions:IsShown() and questActions)
        or (details:IsShown() and details) or chrome
    return owner.promptFooter and owner.promptFooter:AllowsButton(button)
end

panel:SetScript("OnGamePadButtonDown", function(self, button, fromFooter)
    if InCombatLockdown() then
        CloseForCombat()
        return true
    end
    local mouseX, mouseY = addon.RememberJournalPointer()
    if questActions and questActions:IsShown() then
        questActions.mouseX, questActions.mouseY = mouseX, mouseY
    end
    if button ~= "PADLSHOULDER" then dungeonGroupSearch = nil end
    local menu = GetActiveMenu()
    self:SetPropagateKeyboardInput(false)
    if not fromFooter and IsGameMenuInput(button) then
        StopDetailScroll()
        menuKey = button
    elseif menuKey or pendingMapAction or not AllowsJournalButton(button, menu) then
        return false
    elseif menu then
        if button == "PADDUP" or button == "PADDDOWN" then
            menu:MoveSelection(button == "PADDUP" and -1 or 1)
        elseif button == "PADDLEFT" or button == "PADDRIGHT" then
            menu:AdjustSelection(button == "PADDLEFT" and -1 or 1)
        elseif button == "PAD1" then
            menu:OpenSelection()
        elseif button == "PAD2" then
            closeOnRelease = true
        elseif button == "PADRTRIGGER" and menu == mainMenu and addon.GetDungeonTrackingScope() then
            restoreOnRelease = true
        end
    elseif questActions and questActions:IsShown() then
        if button == "PADDUP" or button == "PADDDOWN" then
            if not questActions.pressed then
                SelectQuestAction(questActions.index + (button == "PADDUP" and -1 or 1))
            end
        elseif button == "PAD2" or (button == "PAD1" and not questActions.pressed) then
            questActions.pressed = button
        end
    elseif details:IsShown() and (button == "PAD3" or button == "PADLSHOULDER")
        and (details.filterDungeonList or (details.lootDungeon and not details.boss and not details.allLoot)) then
        local dungeon = details:GetEntranceDungeon()
        if dungeon and button == "PAD3" then
            pendingMapAction = {key = button, entrance = dungeon}
        elseif dungeon and not dungeonGroupSearch then
            dungeonGroupSearch = {dungeon = dungeon, overview = details.filterDungeonList}
        end
    elseif details:IsShown() and (details.dungeonFilterMenu or details.dungeons) then
        HandleDungeonListButton(button)
    elseif button == "PADRTRIGGER" and details:IsShown() and details:GetSummaryDungeon()
        and details.dungeonTracking and details.dungeonTracking.action then
        addon.ToggleDungeonTracking(details:GetSummaryDungeon())
    elseif button == "PAD3" and details:IsShown() and not details.trackShelf and details.questList ~= true then
        local id = SelectedQuestID()
        if id and QuestMapDestination(id) then
            StopDetailScroll()
            pendingMapAction = {key = button, questId = id}
        end
    elseif button == "PAD2" then
        StopDetailScroll()
        closeOnRelease = true
    elseif details:IsShown() then
        HandleDetailsButton(button)
    else
        HandleTrackerButton(button)
    end
    return false
end)

local function NavigateBack()
    StopDetailScroll()
    closeOnRelease = false
    if questActions and questActions:IsShown() then
        DismissQuestActions()
    elseif details:IsShown() then
        if not details:CollapseDungeonChain() then details:Back() end
    elseif GetActiveMenu() then
        GetActiveMenu().back()
    elseif panel.returnToMenu then
        ShowMainMenu()
    else
        panel:Hide()
    end
end

panel:SetScript("OnGamePadButtonUp", function(self, button)
    if button == detailScrollKey then StopDetailScroll() end
    if InCombatLockdown() then
        CloseForCombat()
        return true
    end
    local restore = button == "PADRTRIGGER" and restoreOnRelease
    if button == "PADRTRIGGER" then restoreOnRelease = nil end
    local search = button == "PADLSHOULDER" and dungeonGroupSearch
    if button == "PADLSHOULDER" then dungeonGroupSearch = nil end
    local menu = GetActiveMenu()
    self:SetPropagateKeyboardInput(false)
    if button == menuKey then
        CloseForGameMenu()
    elseif questActions and questActions:IsShown() and button == questActions.pressed then
        questActions.pressed = nil
        if button == "PAD1" then
            ActivateQuestAction(questActions.index)
        else
            DismissQuestActions()
        end
    elseif pendingMapAction and button == pendingMapAction.key and not menuKey then
        local entrance, id = pendingMapAction.entrance, pendingMapAction.questId
        pendingMapAction = nil
        if details:IsShown() and AllowsJournalButton(button, menu) then
            if id and id == SelectedQuestID() then
                QuestieControllerDetails_ShowQuestOnMap(id)
            elseif entrance and entrance == details:GetEntranceDungeon() then
                addon.ShowDungeonEntrance(entrance)
            end
        end
    elseif search and not menuKey and not menu and details:IsShown() and addon.OpenDungeonGroupBrowser then
        if search.overview == details.filterDungeonList and search.dungeon == details:GetEntranceDungeon()
            and AllowsJournalButton(button, menu) then
            local opened, message = addon.OpenDungeonGroupBrowser(search.dungeon)
            if opened then panel:Hide() end
            if message then print("Console Quest: " .. message) end
        end
    elseif restore and not menuKey and not pendingMapAction and menu == mainMenu and AllowsJournalButton(button, menu) then
        RestoreDungeonTracker()
    elseif not menuKey and not pendingMapAction and button == "PAD2" and closeOnRelease then
        NavigateBack()
    end
    return false
end)

function addon.ActivateJournalPrompt(button)
    if InCombatLockdown() or not panel:IsShown() then return end
    if button == "PAD2" then
        NavigateBack()
        return
    end
    if questActions and questActions:IsShown() and questActions.pressed then return end
    panel:GetScript("OnGamePadButtonDown")(panel, button, true)
    if panel:IsShown() then panel:GetScript("OnGamePadButtonUp")(panel, button) end
end

panel:SetScript("OnKeyDown", function(self, key)
    if InCombatLockdown() then
        CloseForCombat()
        return true
    end
    if IsGameMenuInput(key) then
        menuKey = key
        self:SetPropagateKeyboardInput(false)
        return false
    end
    self:SetPropagateKeyboardInput(true)
    return true
end)
panel:SetScript("OnKeyUp", function(self, key)
    if InCombatLockdown() then
        CloseForCombat()
        return true
    end
    local isMenu = key == menuKey
    self:SetPropagateKeyboardInput(not isMenu)
    if isMenu then CloseForGameMenu() end
    return not isMenu
end)

panel:SetScript("OnHide", function(self)
    FinishDrag()
    StopDetailScroll()
    self:EnableGamePadButton(false)
    self:EnableKeyboard(false)
    HideActiveMenu()
    field:Select(nil)
    details:Close()
    CloseQuestActions()
    closeOnRelease, menuKey, pendingMapAction = false, nil, nil
    restoreOnRelease = nil
    dungeonGroupSearch = nil
    self.directJournal, self.returnToMenu, self.fieldTracking = nil, nil, nil
    self.revealQuestKey = nil
    self.closeWithDetails = nil
    self.mapJournal = nil
    if closeMapDetails then
        local callback = closeMapDetails
        closeMapDetails = nil
        callback(leavingMapForAction)
    end
    leavingMapForAction = nil
end)

local function AnchorMapPanel(map)
    local gap = 12
    local mapScale, screenScale = map:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local neededWidth = (panelWidth + gap) * panel:GetEffectiveScale()
    local left, right = map:GetLeft(), map:GetRight()
    local screenLeft, screenRight = UIParent:GetLeft(), UIParent:GetRight()
    panel:ClearAllPoints()
    if not (right and screenRight) or screenRight * screenScale - right * mapScale >= neededWidth then
        panel:SetPoint("TOPLEFT", map, "TOPRIGHT", gap, 0)
    elseif left and screenLeft and left * mapScale - screenLeft * screenScale >= neededWidth then
        panel:SetPoint("TOPRIGHT", map, "TOPLEFT", -gap, 0)
    else
        panel:SetPoint("TOPRIGHT", map.ScrollContainer or map, "TOPRIGHT", -gap, -gap)
    end
end

local panelMap
panel:SetScript("OnSizeChanged", function()
    if panel:IsShown() and not panelMap then AnchorTrackerPanel() end
end)
field.OnPositionChanged = function()
    if panel:IsShown() and not panelMap then AnchorTrackerPanel() end
end
ShowControllerPanel = function(map)
    if panel.mapJournal then map = WorldMapFrame end
    if wowhead and wowhead:IsShown() then
        actionReturn = nil
        wowhead:Hide()
    end
    panelMap = map
    if map then
        AnchorMapPanel(map)
    else
        AnchorTrackerPanel()
    end
    panel:SetPropagateKeyboardInput(false)
    panel:EnableGamePadButton(true)
    panel:EnableKeyboard(true)
    panel:Show()
end

local function CanOpenWorldMapPanel(allowLoading)
    return not InCombatLockdown() and (allowLoading or addon.IsQuestieReady()) and not panel:IsShown()
        and WorldMapFrame and WorldMapFrame:IsShown()
end

local function OpenWorldMapPanel(onClose, journal)
    CancelResume()
    mapReturn = nil
    closeMapDetails = onClose
    if journal then
        actionReturn = nil
        panel.mapJournal = true
        ShowMainMenu()
    else
        ShowControllerPanel(WorldMapFrame)
    end
end

function addon.OpenWorldMapJournal(onClose)
    if not CanOpenWorldMapPanel(true) then return end
    OpenWorldMapPanel(onClose, true)
    return true
end

function addon.OpenWorldMapDungeonQuests(dungeons, onClose)
    if not (dungeons and dungeons[1] and CanOpenWorldMapPanel()) then return end
    local first = dungeons[1]
    local view
    if #dungeons == 1 then
        view = addon.GetDungeonQuestView(first)
    else
        view = {name = "Choose a dungeon wing", dungeons = dungeons, focus = "dungeon:" .. first.id, scroll = 0}
    end
    OpenWorldMapPanel(onClose)
    OpenDetails({id = view.id, text = view.name}, view)
    return true
end

local function WorldMapQuestName(id, name)
    if not (issecretvalue and issecretvalue(name)) and type(name) == "string" and name ~= "" then return name end
    name = addon.GetLiveQuestTitle(id)
    if not name and C_QuestLog and C_QuestLog.GetTitleForQuestID then
        local ok, title = pcall(C_QuestLog.GetTitleForQuestID, id)
        if ok then name = title end
    end
    if not (issecretvalue and issecretvalue(name)) and type(name) == "string" and name ~= "" then return name end
end

function addon.OpenWorldMapQuestChoices(quests, onClose, actions)
    if not (#quests > 1 and CanOpenWorldMapPanel()) then return end
    for _, quest in ipairs(quests) do
        local id = quest.id
        local storedName = questData.Quest(id, "name")
        quest.text = WorldMapQuestName(id, quest.text) or storedName or ("Quest #" .. id)
        local formatted = storedName and addon.GetDatabaseQuestTitle(id, true)
        quest.label = formatted and addon.ColorJournalQuestPrefix(formatted) or quest.text
    end
    OpenWorldMapPanel(onClose)
    local title = actions and "Choose a quest for actions" or "Quests at this marker"
    OpenDetails({text = title}, {questList = quests, pinQuestActions = actions,
        focus = quests[1].id, scroll = 0})
    return true
end

function addon.OpenWorldMapQuestDetails(id, name, onClose, fromPin, actions, waypoint)
    if not (id and CanOpenWorldMapPanel()) then return end
    if not fromPin and not addon.IsQuestInLog(id) then return end
    if actions and not (fromPin or CanOpenDetailsActions(id)) then return end
    name = WorldMapQuestName(id, name)
    if not name then
        if not fromPin then return end
        name = questData.Quest(id, "name") or ("Quest #" .. id)
    end
    OpenWorldMapPanel(onClose)
    local entry = {id = id, text = name, fromPin = fromPin, waypoint = waypoint}
    if actions then
        if not OpenQuestActions(entry, false, true) then
            panel:Hide()
            return
        end
    else
        OpenDetails(entry, fromPin and {pinQuest = entry, scroll = 0} or nil)
    end
    return true
end

-- Leave the NPC's next offer in control. Closing just the detail card
-- would reopen the journal menu or tracker and keep its button bindings.
function details:OnQuestTurnedIn(id)
    local function ReturningToQuest(state)
        local view = state and state.details
        return view and view.id == id and not (view.questList or view.chain or view.dungeons
            or view.trackShelf or view.lootDungeon or view.dungeonFilterMenu)
    end
    if ReturningToQuest(mapReturn) then mapReturn = nil end
    if ReturningToQuest(actionReturn) then actionReturn = nil end
    if ReturningToQuest(resumeState) then CancelResume() end
    if panel:IsShown() and (self:IsShown() or self.suspended) and self.questId == id
        and not self.questList and self:IsQuestPage() then
        panel:Hide()
        return true
    end
end

details:HookScript("OnHide", function()
    if not panel:IsShown() or details.suspended then return end
    if panel.closeWithDetails then
        panel:Hide()
    elseif (closeMapDetails and not panel.mapJournal) or panel.directJournal then
        if panel.returnToMenu then ShowMainMenu() else panel:Hide() end
    end
end)

OpenTracker = function(state, journal, returnToMenu)
    if state and state.menu then return ShowPanelMenu(state.menu) end
    if not addon.IsQuestieReady() then
        if not state then print("Console Quest: Questie is still loading. Try again in a moment.") end
        return
    end
    local directJournal = journal ~= nil or state and state.directJournal
    if InCombatLockdown() then
        if not state then print("Console Quest: Open tracker controls out of combat.") end
    elseif not (field:HasQuestSource() and (directJournal or field:IsAvailable())) then
        if not state then print("Console Quest: Tracker controls require a compatible Questie version.") end
    else
        local attunement = journal == "attunements" and addon.GetAccessIndexView()
        entries, index = {}, state and state.index or 1
        panel.directJournal = directJournal
        panel.returnToMenu = returnToMenu or state and state.returnToMenu
        panel.closeWithDetails = state and state.closeWithDetails
        panel.fieldTracking = not directJournal
        HideActiveMenu()
        chrome:Show()
        if panel.fieldTracking then field:Refresh() end
        ShowControllerPanel()
        if panel.fieldTracking then
            Refresh(state and state.key, not state and not journal)
        else
            Render()
        end
        if state and state.details then
            local saved = state.details
            OpenDetails({id = saved.id, text = saved.name}, saved)
        elseif journal == "dungeon" then
            OpenDungeonCatalogue()
        elseif journal == "quests" then
            OpenQuestLog()
        elseif journal == "chains" then
            OpenDetails({text = journalTitles.questChains}, {trackShelf = "current", scroll = 0})
        elseif attunement then
            OpenDetails({id = attunement.id, text = attunement.name}, attunement)
        end
    end
end

local function CanResumeTracker()
    return not (InCombatLockdown()
        or (GameMenuFrame and GameMenuFrame:IsShown())
        or (WorldMapFrame and WorldMapFrame:IsShown())
        or (GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus())
        or (ConsolePort and ConsolePort.IsCursorActive and ConsolePort:IsCursorActive()))
end

panel:RegisterEvent("PLAYER_REGEN_DISABLED")
panel:RegisterEvent("PLAYER_REGEN_ENABLED")
panel:RegisterEvent("SUPER_TRACKING_CHANGED")
panel:RegisterEvent("QUEST_REMOVED")
panel:RegisterEvent("WORLD_MAP_OPEN")
panel:RegisterEvent("UI_SCALE_CHANGED")
panel:RegisterEvent("DISPLAY_SIZE_CHANGED")
panel:SetScript("OnEvent", function(self, event, id)
    if event == "QUEST_REMOVED" then
        -- Discard pending combat work before Questie classifies the removal.
        if not (issecretvalue and issecretvalue(id)) and type(id) == "number" then ForgetQuestProgress(id) end
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then ScheduleAutoFocus() end
    if event == "PLAYER_REGEN_DISABLED" then
        CloseForCombat()
    elseif event == "PLAYER_REGEN_ENABLED" and resumeState and not resumeTimer then
        local timer = {}
        resumeTimer = timer
        C_Timer.After(3, function()
            if resumeTimer == timer then
                local state = resumeState
                CancelResume()
                if state and CanResumeTracker() then OpenTracker(state) end
            end
        end)
    elseif event == "SUPER_TRACKING_CHANGED" then
        RefreshAfterLayout()
    elseif (event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED") and self:IsShown() then
        if panel.fieldTracking and chrome:IsVisible() then Render(false) end
        if panelMap then AnchorMapPanel(panelMap) else AnchorTrackerPanel() end
        local menu = GetActiveMenu()
        if menu then menu:UpdateHint() end
        if questActions and questActions:IsShown() then LayoutQuestActions(questActions) end
    elseif event == "WORLD_MAP_OPEN" and mapCenterRequest and mapCenterRequest.mapId == id then
        mapCenterRequest.opened = true
    end
end)

if GameMenuFrame then GameMenuFrame:HookScript("OnShow", CloseForGameMenu) end
if WorldMapFrame then
    WorldMapFrame:HookScript("OnHide", function()
        mapCenterRequest = nil
        if closeMapDetails then panel:Hide() end
        local state = mapReturn
        if not state then return end
        -- Let the map finish releasing its controller input before reopening the details.
        C_Timer.After(0, function()
            if mapReturn ~= state or WorldMapFrame:IsShown() then return end
            mapReturn = nil
            if CanResumeTracker() then OpenTracker(state) end
        end)
    end)
end

function QuestieControllerDetails_ToggleTracker()
    actionReturn = nil
    CancelResume()
    mapReturn = nil
    if panel:IsShown() then panel:Hide() else OpenTracker() end
end

function QuestieControllerDetails_ToggleJournal()
    actionReturn, mapReturn = nil, nil
    CancelResume()
    if panel:IsShown() then panel:Hide() else ShowMainMenu() end
end

function addon.OpenAddonSettings()
    if InCombatLockdown() then return end
    actionReturn, mapReturn = nil, nil
    CancelResume()
    if panel:IsShown() then panel:Hide() end
    ShowPanelMenu(settingsMenu)
end

local categoryResets = {
    resetsizetext = function() field:ResetAppearance("size") end,
    resetbackdrop = function() field:ResetAppearance("backdrop") end,
    resetappearance = function() field:ResetAppearance("all") end,
    resettrackerposition = function() field:ResetAppearance("position") end,
    resettracker = function(settings)
        settings.autoFocusOnProgress, settings.autoCollapseCompletedQuests = nil, nil
        settings.showTrackerPartyTooltips, settings.questStatusText = nil, nil
        ResetQuestProgress()
        field:ResetTrackerSettings()
    end,
    resetmouse = function(settings)
        settings[mouse.quests.settingsKey], settings[mouse.headers.settingsKey] = nil, nil
    end,
    resetdungeons = function(settings)
        if settings.trackCurrentDungeonQuests == false then addon.GetDungeonTrackerSettings().pausedInstance = nil end
        settings.autoSelectDungeon, settings.trackCurrentDungeonQuests = nil, nil
        settings.hideCompletedDungeonQuests, settings.showDungeonRun = nil, nil
        addon.QueueDungeonTracking()
        field:QueueRefresh()
        if details:IsShown() then details:Refresh() end
    end,
    resetjournalmap = function(settings)
        settings.resumeAfterCombat, settings.skipObjectives = nil, nil
        settings.panStartMode, settings.waypointProvider = nil, nil
        for key in pairs(addon.MapReadouts.keys) do settings[key] = nil end
        CancelResume()
        if addon.ApplyObjectiveFilter then addon.ApplyObjectiveFilter() end
    end,
    resetnameplates = function(settings)
        settings.showQuestObjectNameplates, settings.questObjectNameplateText = nil, nil
        if addon.RefreshQuestObjectNameplate then addon.RefreshQuestObjectNameplate() end
    end,
    resetxp = function(settings)
        for key in pairs(xpDefaultsOn) do settings[key] = nil end
        mainMenu.xpForecast:RefreshSettings()
    end,
}

ApplyTrackerSetting = function(command, report)
    -- Menu-only actions use callbacks so they cannot be invoked through /cq.
    local menuAction = type(command) == "function" and command
    local xpOption = xpCommands[command]
    local resetCategory = categoryResets[command]
    if not menuAction and not xpOption and not resetCategory and command ~= "autofocus" and command ~= "autocollapse"
        and command ~= "autodungeon" and command ~= "hidecompleted"
        and command ~= "trackdungeon" and command ~= "runtracker" and command ~= "skipobjectives" and command ~= "objectplates"
        and command ~= "resume" and command ~= "reset"
        and command ~= "trackerbackground" and command ~= "trackerborder" and command ~= "trackerlock" then return end
    if InCombatLockdown() then return true end
    local settings = GetJournalSettings()
    local message
    if menuAction then
        menuAction(settings)
    elseif resetCategory then
        resetCategory(settings)
        message = "Category settings reset."
    elseif xpOption then
        local label, _, key = unpack(xpOption)
        settings[key] = settings[key] == false
        mainMenu.xpForecast:RefreshSettings()
        message = label .. (settings[key] and " enabled." or " disabled.")
    elseif command == "trackerbackground" then
        local enabled = field:ToggleBackground()
        message = "Tracker background " .. (enabled and "enabled." or "disabled.")
    elseif command == "trackerlock" then
        message = field:TogglePositionLock() and "Tracker position locked." or "Tracker position unlocked."
    elseif command == "trackerborder" then
        local enabled = field:ToggleBorder()
        message = "Tracker border " .. (enabled and "enabled." or "disabled.")
    elseif command == "autofocus" then
        if not canAutoFocus then
            print("Console Quest: Auto-focus on progress requires quest log data and a compatible Questie version.")
            return true
        end
        settings.autoFocusOnProgress = not GetSettingValue("autoFocusOnProgress")
        ResetQuestProgress()
        message = "Auto-focus on progress " .. (settings.autoFocusOnProgress and "enabled." or "disabled.")
    elseif command == "autocollapse" then
        settings.autoCollapseCompletedQuests = not GetSettingValue("autoCollapseCompletedQuests")
        field:QueueRefresh()
        message = "Auto-collapse completed quests " .. (settings.autoCollapseCompletedQuests and "enabled." or "disabled.")
    elseif command == "autodungeon" then
        settings.autoSelectDungeon = not GetSettingValue("autoSelectDungeon")
        if details:IsShown() and details.dungeons then
            if settings.autoSelectDungeon then details:OpenCurrentDungeon() end
            details:UpdateKeyHint()
        end
        message = "Auto-select current dungeon " .. (settings.autoSelectDungeon and "enabled." or "disabled.")
    elseif command == "trackdungeon" then
        settings.trackCurrentDungeonQuests = settings.trackCurrentDungeonQuests == false
        if settings.trackCurrentDungeonQuests then addon.GetDungeonTrackerSettings().pausedInstance = nil end
        addon.QueueDungeonTracking()
        message = "Track current dungeon quests " .. (settings.trackCurrentDungeonQuests and "enabled." or "disabled.")
    elseif command == "runtracker" then
        settings.showDungeonRun = settings.showDungeonRun == false
        field:QueueRefresh()
        message = "Dungeon run tracker " .. (settings.showDungeonRun and "enabled." or "disabled.")
    elseif command == "hidecompleted" then
        settings.hideCompletedDungeonQuests = not settings.hideCompletedDungeonQuests
        if details:IsShown() and details.dungeon then details:Refresh() end
        message = "Hide completed dungeon quests " .. (settings.hideCompletedDungeonQuests and "enabled." or "disabled.")
    elseif command == "skipobjectives" then
        if not addon.ApplyObjectiveFilter then return true end
        settings.skipObjectives = not GetSettingValue("skipObjectives")
        addon.ApplyObjectiveFilter()
        message = "Skip Questie objectives " .. (settings.skipObjectives and "enabled." or "disabled.")
    elseif command == "objectplates" then
        if not addon.RefreshQuestObjectNameplate then return true end
        settings.showQuestObjectNameplates = settings.showQuestObjectNameplates == false
        addon.RefreshQuestObjectNameplate()
        message = "Quest object nameplates " .. (settings.showQuestObjectNameplates and "enabled." or "disabled.")
    elseif command == "resume" then
        settings.resumeAfterCombat = not settings.resumeAfterCombat
        if not settings.resumeAfterCombat then CancelResume() end
        message = "Reopen 3 seconds after combat " .. (settings.resumeAfterCombat and "enabled." or "disabled.")
    else
        FinishDrag()
        details:ResetPosition()
        settings.trackerPanelPosition = nil
        settings.trackerPanelBelow = nil
        field:ResetPosition()
        if panel:IsShown() then
            if panelMap then AnchorMapPanel(panelMap) else AnchorTrackerPanel() end
            details:Refresh()
        end
        message = "Frame positions reset."
    end
    local menu = GetActiveMenu()
    if menu and not (xpOption and menu == mainMenu) then menu:UpdateValues() end
    if message and (report or command == "reset") then print("Console Quest: " .. message) end
    return true
end

SLASH_QUESTIECONTROLLERTRACKER1 = "/cq"
SlashCmdList.QUESTIECONTROLLERTRACKER = function(message)
    local command = message:match("^%s*(%S+)%s*$")
    if command == "rundemo" then
        addon.ToggleDungeonRunDemo()
        return
    end
    if command == "dungeon" then
        if InCombatLockdown() then
            print("Console Quest: Open Dungeon Overview after combat.")
            return
        end
        actionReturn, mapReturn = nil, nil
        CancelResume()
        if panel:IsShown() then panel:Hide() end
        OpenTracker(nil, command)
        return
    end
    if ApplyTrackerSetting(command, true) then return end
    if command ~= "position" then
        QuestieControllerDetails_ToggleJournal()
        return
    end
    local settings = GetJournalSettings()
    FinishDrag()
    settings.trackerPanelPosition = nil
    settings.lastTrackerPanelPosition = nil
    settings.trackerPanelBelow = not settings.trackerPanelBelow
    if panel:IsShown() then
        AnchorTrackerPanel()
    end
    print("Console Quest: Panel " .. (settings.trackerPanelBelow and "below" or "beside") .. " the tracker.")
end
