local _, addon = ...
local details = addon.QuestDetails

BINDING_HEADER_QUESTIE_CONTROLLER_DETAILS = "Questie Controller Details"
BINDING_NAME_QUESTIE_CONTROLLER_TRACKER = "Manage Questie Tracker"
BINDING_NAME_QUESTIE_CONTROLLER_SHOW_QUEST_ON_MAP = "Show Quest on Map"

local tracker = QuestieLoader:ImportModule("QuestieTracker")
local trackerMenu = QuestieLoader:ImportModule("TrackerMenu")
local questiePopup = QuestieLoader:ImportModule("QuestiePopup")
local lines = QuestieLoader:ImportModule("TrackerLinePool")
local data = QuestieLoader:ImportModule("TrackerData")
local questDB = QuestieLoader:ImportModule("QuestieDB")
local utils = QuestieLoader:ImportModule("TrackerUtils")
local compat = QuestieLoader:ImportModule("QuestieCompat")
local mapEligibility = QuestieLoader:ImportModule("TrackerMapEligibility")
local distance = QuestieLoader:ImportModule("DistanceUtils")
local zones = QuestieLoader:ImportModule("ZoneDB")
local questCache = QuestieLoader:ImportModule("QuestLogCache")
local questieQuest = QuestieLoader:ImportModule("QuestieQuest")
local showOnMapBinding = "QUESTIE_CONTROLLER_SHOW_QUEST_ON_MAP"

local sorts = {
    {"byZone", "Zone"},
    {"byLevel", "Level"},
    {"byComplete", "Progress"},
    {"byProximity", "Nearest"},
}

local panel = CreateFrame("Frame", nil, UIParent)
local baseHeight = 112
local panelWidth = addon.QuestPanelWidth
panel:SetSize(panelWidth, baseHeight)
panel:SetFrameStrata("DIALOG")
panel:SetClampedToScreen(true)
panel:SetMovable(true)
panel:Hide()

local chrome = CreateFrame("Frame", nil, panel, "BackdropTemplate")
chrome:SetAllPoints()
local previewRule = addon.StyleQuestPanel(chrome, 47, 65)
local previewFooter = addon.CreateJournalFooter(chrome, 17, previewRule)

local title = chrome:CreateFontString(nil, "ARTWORK", QuestFont_Huge and "QuestFont_Huge" or "GameFontNormalLarge")
title:SetPoint("TOP", 0, -10)
title:SetTextColor(1, 0.85, 0.61)
local selection = chrome:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
selection:SetPoint("TOP", title, "BOTTOM", 0, -6)
selection:SetWidth(panelWidth - 32)
selection:SetMaxLines(1)
local previewTop, previewHeadingHeight, previewHeadingGap, previewSectionGap = 52, 16, 2, 8
local function CreatePreviewSection(label, maxLines, previous)
    local heading = chrome:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    if previous then
        heading:SetPoint("TOPLEFT", previous.body, "BOTTOMLEFT", 0, -previewSectionGap)
    else
        heading:SetPoint("TOPLEFT", 18, -previewTop)
    end
    heading:SetHeight(previewHeadingHeight)
    heading:SetText(label)
    heading:SetTextColor(1, 0.80, 0.51)

    local body = chrome:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    body:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -previewHeadingGap)
    body:SetWidth(panelWidth - 36)
    body:SetMaxLines(maxLines)
    body:SetJustifyH("LEFT")
    body:SetJustifyV("TOP")
    return {heading = heading, body = body, maxHeight = maxLines * 16}
end

local previewZone = CreatePreviewSection("Zone", 1)
local previewObjectives = CreatePreviewSection("Objectives", 3, previewZone)
local previewRewards = CreatePreviewSection("Rewards", 5, previewObjectives)
local previewSections = {previewZone, previewObjectives, previewRewards}
local followUpSource = chrome:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
followUpSource:SetPoint("BOTTOM", previewRule, "TOP", 0, 6)
followUpSource:SetWidth(panelWidth - 34)
followUpSource:SetMaxLines(1)
followUpSource:Hide()
addon.CreateQuestPanelCloseButton(chrome, function() panel:Hide() end)
local dragHeader = CreateFrame("Frame", nil, chrome)
dragHeader:SetPoint("TOPLEFT", 4, -4)
dragHeader:SetPoint("TOPRIGHT", -28, -4)
dragHeader:SetHeight(44)
addon.EnableJournalBack(dragHeader)
dragHeader:RegisterForDrag("LeftButton")
details:HookScript("OnShow", function() chrome:Hide() end)
details:HookScript("OnHide", function()
    if not details.suspended then chrome:Show() end
end)

local highlight = CreateFrame("Frame", nil, UIParent)
local fill = highlight:CreateTexture(nil, "BACKGROUND")
fill:SetAllPoints()
fill:SetColorTexture(1, 1, 1)
fill:SetGradient("HORIZONTAL", CreateColor(0.21, 0.15, 0.07, 0.78), CreateColor(0.05, 0.04, 0.02, 0))
local edge = highlight:CreateTexture(nil, "BORDER")
edge:SetPoint("TOPLEFT", 0, 1)
edge:SetPoint("BOTTOMLEFT", 0, -1)
edge:SetWidth(2)
edge:SetColorTexture(1, 0.78, 0.31, 0.9)
highlight:Hide()

local entries, index, hidden, questCount = {}, 1, false, 0
local previewSelections = {}
local pendingRefresh, closeOnRelease, followUps, menuKey, showOnMapKey
local restoreOnRelease
local pendingFocusJump
local resumeState, resumeTimer
local mapReturn
local mapCenterRequest
local actionReturn
local OpenTracker, ShowControllerPanel
local closeMapDetails
local leavingMapForAction
local previewId, previewRequest
local requestedPreviews = {}
local displayedTrackerSort
local questActions
local focusedTrackerTitle
local focusedTitleColor = "|cff8adfff"

local mainMenu, settingsMenu, ApplyTrackerSetting
local settingsChoices = {
    {"Auto-focus on quest progress", "autofocus", "autoFocusOnProgress", icon = "focus"},
    {"Auto-select current dungeon", "autodungeon", "autoSelectDungeon", icon = "dungeon"},
    {"Track current dungeon quests", "trackdungeon", "trackCurrentDungeonQuests", icon = "journal"},
    {"Show dungeon run tracker", "runtracker", "showDungeonRun", icon = "watch"},
    {"Hide completed dungeon quests", "hidecompleted", "hideCompletedDungeonQuests", icon = "spent"},
    {"Skip Questie objectives with map cursor", "skipobjectives", "skipObjectives", icon = "skip"},
    {"Reopen journal after combat", "resume", "resumeAfterCombat", icon = "restore"},
    {"Reset journal window positions", "reset", icon = "tools", action = "Reset positions"},
}

local function GetActiveMenu()
    if settingsMenu:IsShown() then return settingsMenu end
    if mainMenu:IsShown() then return mainMenu end
end

local function ShowPanelMenu(menu)
    if InCombatLockdown() then return end
    restoreOnRelease = nil
    panel.directJournal, panel.returnToMenu = nil, nil
    chrome:Hide()
    highlight:Hide()
    mainMenu:SetShown(menu == mainMenu)
    settingsMenu:SetShown(menu == settingsMenu)
    menu:UpdateValues(menu == mainMenu and addon.GetDungeonTrackingScope() ~= nil)
    ShowControllerPanel()
end

local function ShowMainMenu()
    ShowPanelMenu(mainMenu)
end

local function RestoreDungeonTracker()
    local restored, message = addon.RestoreDungeonTracking()
    print("Questie Controller Details: " .. message)
    if restored and mainMenu:IsShown() then panel:Hide() end
end

local function GetTrackedQuestText()
    if addon.IsQuestieReady() and tracker.started and tracker.GetNumTrackedQuests then
        return ("%d tracked"):format(tracker.GetNumTrackedQuests())
    end
end

local function GetTrackedChainText()
    local count = addon.GetTrackedChainCount()
    return count and ("%d tracked"):format(count)
end

local function GetCurrentDungeonName()
    local dungeon = addon.GetCurrentDungeon()
    return dungeon and dungeon.name
end

do
    local function CreatePanelMenu(title, choices, onChoose, close, backLabel)
        local menu = CreateFrame("Frame", nil, panel, "BackdropTemplate")
        menu:SetAllPoints()
        menu:Hide()
        local divider = addon.StyleQuestPanel(menu, 54, 41)
        local footer = addon.CreateJournalFooter(menu, 17, divider)
        addon.CreateQuestPanelCloseButton(menu, close)
        local heading = menu:CreateFontString(nil, "ARTWORK",
            QuestFont_Super_Huge and "QuestFont_Super_Huge" or "GameFontNormalLarge")
        heading:SetPoint("TOP", 0, -11)
        heading:SetTextColor(1, 0.85, 0.61)
        heading:SetText(title)
        local rows, visibleRows = {}, {}
        local selected = 1

        function menu:UpdateHint()
            local choice = visibleRows[selected].choice
            local action = choice.action or "Open section"
            if choice[3] then
                local enabled = self:GetValue(choice[3])
                action = enabled == nil and "Setting unavailable" or (enabled and "Turn setting off" or "Turn setting on")
            end
            local prompts = {
                {"DIRPADVERTICAL", "↑↓", self == mainMenu and "Select section" or "Select setting"},
                {"PAD1", "A", action, reserve = self == settingsMenu and "Setting unavailable" or nil},
                {"PAD2", "B", backLabel},
            }
            if self == mainMenu and addon.GetDungeonTrackingScope() then
                prompts[#prompts + 1] = {"PADRTRIGGER", "RT", "Restore quest tracker"}
            end
            local height = footer:SetPrompts(prompts, panelWidth)
            if self:IsShown() then panel:SetHeight(56 + #visibleRows * 36 + height) end
        end

        function menu:MoveSelection(step)
            selected = (selected - 1 + step) % #visibleRows + 1
            for i, row in ipairs(visibleRows) do
                row.selected:SetShown(i == selected)
                row.selectionEdge:SetShown(i == selected)
            end
            self:UpdateHint()
        end

        function menu:OpenSelection()
            if not InCombatLockdown() then onChoose(visibleRows[selected].choice[2]) end
        end

        function menu:UpdateValues(preferFirst)
            local previous = not preferFirst and visibleRows[selected]
            visibleRows, selected = {}, 1
            for _, row in ipairs(rows) do
                local choice = row.choice
                local value = choice.value and choice.value()
                local show = not choice.hideWhenEmpty or value ~= nil
                row:SetShown(show)
                if show then
                    local index = #visibleRows + 1
                    visibleRows[index], row.index = row, index
                    row:SetPoint("TOPLEFT", 17, -45 - (index - 1) * 36)
                    if row == previous then selected = index end
                    if choice[3] then
                        local enabled = self:GetValue(choice[3])
                        value = enabled == nil and "Unavailable" or (enabled and "|cff89df9aOn|r" or "Off")
                    end
                    if row.value then row.value:SetText(value or "") end
                end
            end
            self:MoveSelection(0)
        end

        for i, choice in ipairs(choices) do
            local row = CreateFrame("Button", nil, menu)
            row.choice = choice
            row:SetSize(panelWidth - 34, 32)
            row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
            row:RegisterForClicks("LeftButtonUp")
            addon.EnableJournalBack(row)
            addon.StyleJournalChoice(row)
            row.icon = addon.CreateJournalChoiceIcon(row, 24)
            row.icon:SetTexture(addon.GetJournalIcon(choice.icon))
            local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            label:SetPoint("LEFT", 44, 0)
            label:SetText(choice[1])
            if choice[3] or choice.value then
                row.value = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                row.value:SetPoint("RIGHT", -14, 0)
                if choice.value then
                    row.value:SetWidth((panelWidth - 62) * 0.53)
                    row.value:SetJustifyH("RIGHT")
                    row.value:SetMaxLines(1)
                    row.value:SetWordWrap(false)
                    row.value:SetTextColor(0.90, 0.76, 0.56)
                end
            end
            row:SetScript("OnClick", function()
                if not row:IsShown() then return end
                menu:MoveSelection(row.index - selected)
                menu:OpenSelection()
            end)
            rows[i] = row
        end
        return menu
    end

    mainMenu = CreatePanelMenu("Questie Field Journal", {
        {"Restore quest tracker", "restore", icon = "restore", value = addon.GetDungeonTrackingScope,
            hideWhenEmpty = true, action = "Restore quest tracker"},
        {"Questie Tracker", icon = "journal", value = GetTrackedQuestText},
        {"Dungeon Quests", "dungeon", icon = "dungeon", value = GetCurrentDungeonName},
        {"Tracked Chains", "chains", icon = "chain", value = GetTrackedChainText},
        {"Raid Attunements", "attunements", icon = "key"},
        {"Settings", "settings", icon = "tools", action = "Open settings"},
    }, function(choice)
        if choice == "restore" then
            RestoreDungeonTracker()
        elseif choice == "settings" then
            ShowPanelMenu(settingsMenu)
        else
            OpenTracker(nil, choice, true)
        end
    end, function() panel:Hide() end, "Close journal")

    settingsMenu = CreatePanelMenu("Settings", settingsChoices,
        function(choice) ApplyTrackerSetting(choice) end, ShowMainMenu, "Back to journal")
end

function addon.RefreshDungeonTrackerMenu()
    if mainMenu:IsShown() then mainMenu:UpdateValues() end
end

local function GetDisplayedFocusId()
    local id = compat.GetSuperTrackedQuestID and compat.GetSuperTrackedQuestID()
    if not (issecretvalue and issecretvalue(id)) and type(id) == "number" and id > 0 then
        return id
    end
    local character = Questie.db and Questie.db.char
    return character and character.TrackerFocus
end

local function UpdateFocusedTrackerTitle()
    local focusId = GetDisplayedFocusId()
    local target
    if focusId and lines.ForEachQuestTitleLine then
        lines.ForEachQuestTitleLine(function(line)
            if line.Quest and line.Quest.Id == focusId then target = line end
        end)
    end
    local previous = focusedTrackerTitle
    if previous then
        local line = previous.line
        if line.label:GetText() == previous.tinted then
            if line == target and previous.id == focusId then return end
            line.label:SetText(previous.text)
        end
        focusedTrackerTitle = nil
    end
    local text = target and target.label:GetText()
    if not text then return end
    -- Replace only the title color so Questie's inline completion and failure colors survive.
    local tinted, replacements = text:gsub("^|c%x%x%x%x%x%x%x%x", focusedTitleColor, 1)
    if replacements == 0 then tinted = focusedTitleColor .. text .. "|r" end
    focusedTrackerTitle = {line = target, id = focusId, text = text, tinted = tinted}
    target.label:SetText(tinted)
end

local function GetTrackerTitle(line)
    local text = line.label:GetText()
    local focused = focusedTrackerTitle
    if focused and focused.line == line and text == focused.tinted then
        return focused.text
    end
    return text or line.Quest.name
end

local function RenderPreview(entry)
    local id = entry and entry.id
    local visible = id ~= nil
    local footerHeight = previewFooter:GetHeight() + 17 + (followUps and 20 or 0)
    for _, section in ipairs(previewSections) do
        section.heading:SetShown(visible)
        section.body:SetShown(visible)
    end
    if id ~= previewId then
        previewId, previewRequest = id, nil
    end
    if not visible then
        panel:SetHeight(previewTop + footerHeight)
        return
    end

    local zoneName, objectives, rewards, loaded = addon.GetQuestPreview(id)
    local text = {zoneName, objectives, rewards ~= "" and rewards or (loaded and "None reported" or "Unavailable")}
    local height = previewTop + footerHeight
    for i, section in ipairs(previewSections) do
        local body = section.body
        body:SetHeight(0)
        body:SetText(text[i])
        local bodyHeight = math.max(14, math.min(section.maxHeight, math.ceil(body:GetStringHeight())))
        body:SetHeight(bodyHeight)
        height = height + previewHeadingHeight + previewHeadingGap + bodyHeight + previewSectionGap
    end
    panel:SetHeight(height)

    if not loaded and addon.RequestQuestPreview and not requestedPreviews[id] and not previewRequest then
        local request = {}
        previewRequest = request
        C_Timer.After(0.25, function()
            if panel:IsShown() and previewRequest == request then
                previewRequest = nil
                if not details:IsShown() then
                    requestedPreviews[id] = true
                    pcall(addon.RequestQuestPreview, id)
                end
            end
        end)
    end
end

local function GetSortIndex(mode)
    mode = mode or Questie.db.profile.trackerSortObjectives
    for i, sort in ipairs(sorts) do
        if sort[1] == mode then
            return i
        end
    end
    return 0
end

local function ScrollTo(line)
    local scroll = TrackedQuestsScrollFrame
    if not scroll then
        return
    end
    local top, bottom = line:GetTop(), line:GetBottom()
    local scrollTop, scrollBottom = scroll:GetTop(), scroll:GetBottom()
    if top and bottom and scrollTop and scrollBottom then
        local position = scroll:GetVerticalScroll()
        local offset = top > scrollTop and scrollTop - top or math.max(0, scrollBottom - bottom)
        if offset ~= 0 then
            scroll:SetVerticalScroll(math.max(0, math.min(position + offset, scroll:GetVerticalScrollRange())))
        end
    end
end

local function GetExpansionButton(entry)
    local line = entry and entry.line
    if not (line and line:IsVisible()) then
        return
    end
    if entry.zone and line.mode == "zone" then
        return line.expandZone
    end
    if line.mode == "quest" and line.Quest and line.Quest.Id == entry.id and line.expandQuest:IsShown() then
        return line.expandQuest
    end
end

local function GetFocusTarget(id)
    if not (id and trackerMenu.addFocusUnfocusOption and data.ContainsQuest(id)) then return end
    local quest = data.GetQuest(id)
    if not quest then return end
    if Questie.db.char.TrackerFocus == id then return quest, true end
    local capabilities = mapEligibility.GetCapabilities and mapEligibility.GetCapabilities(quest)
    if capabilities and capabilities.canFocusQuest then return capabilities.quest, false end
end

function addon.GetQuestieFocusState(id)
    local _, focused = GetFocusTarget(id)
    return focused
end

local function GetTrackedFocusId()
    local id = GetDisplayedFocusId()
    if type(id) == "number" and tracker.IsTrackedByQuestie(id) and data.ContainsQuest(id) then return id end
end

local function CanChangePreviewVisibility(entry)
    local id = entry and entry.id
    return id and data.ContainsQuest(id) and (not not tracker.IsTrackedByQuestie(id)) ~= hidden
end

local function RefreshLegend(entry)
    local prompts = {}
    local function Add(key, fallback, label)
        prompts[#prompts + 1] = {key, fallback, label}
    end

    followUpSource:SetShown(followUps ~= nil)
    if followUps then
        followUpSource:SetText("After " .. followUps.source)
        if #followUps.quests > 1 then Add("DIRPADVERTICAL", "↑↓", "Select follow-up quest") end
        local back = followUps.backButton
        Add(back, back == "PADDLEFT" and "←" or "→", "Back to tracker")
        Add("PAD1", "A", "Quest Details")
        Add("PAD2", "B", "Back to tracker")
        previewFooter:SetPrompts(prompts, panelWidth)
        return
    end

    if #entries > 1 then Add("DIRPADVERTICAL", "↑↓", hidden and "Select quest" or "Select quest or zone") end
    if hidden then Add("PADDRIGHT", "→", "Tracked quests") else Add("PADDLEFT", "←", "Hidden quests") end
    Add("PADLTRIGGER", "LT", "Tracked chains")
    if GetTrackedFocusId() then Add("PADRTRIGGER", "RT", "Jump to focused quest") end

    local expander = GetExpansionButton(entry)
    if expander then
        local label
        if entry.zone then
            label = expander.mode == 1 and "Collapse zone" or "Expand zone"
        else
            label = expander.mode == 1 and "Collapse objectives" or "Expand objectives"
        end
        Add("PADLSHOULDER", "LB", label)
    end

    if entry and entry.id then
        if #addon.GetFollowUps(entry.id) > 0 then
            if hidden then Add("PADDLEFT", "←", "Follow-up quests") else Add("PADDRIGHT", "→", "Follow-up quests") end
        end
        if trackerMenu.GetMenuForQuest and data.ContainsQuest(entry.id) then Add("PADRSHOULDER", "RB", "Quest Actions") end
        Add("PAD1", "A", "Quest Details")
        local focusTarget, focused = GetFocusTarget(entry.id)
        if focusTarget then Add("PAD3", "X", focused and "Clear quest focus" or "Focus quest") end
    elseif entry and entry.zone and addon.GetDungeonCatalogue then
        Add("PAD3", "X", "Dungeon Quests")
    end
    if entry and entry.zone then
        Add("PAD4", "Y", "Change quest sort")
    elseif CanChangePreviewVisibility(entry) then
        Add("PAD4", "Y", hidden and "Show in tracker" or "Hide from tracker")
    end
    Add("PAD2", "B", panel.returnToMenu and "Back to journal" or "Close tracker")
    previewFooter:SetPrompts(prompts, panelWidth)
end

local function IsOnLeft(frame)
    local x = frame:GetCenter()
    return x and x * frame:GetEffectiveScale() < UIParent:GetWidth() * UIParent:GetEffectiveScale() / 2
end

local function Settings()
    if type(QuestieControllerDetailsSettings) ~= "table" then
        QuestieControllerDetailsSettings = {}
    end
    return QuestieControllerDetailsSettings
end

local function AnchorTrackerPanel()
    local settings = Settings()
    local position = settings.trackerPanelPosition
    panel:ClearAllPoints()
    if type(position) == "table" and type(position.x) == "number" and type(position.y) == "number"
        and position.x >= 0 and position.x <= 1 and position.y >= 0 and position.y <= 1 then
        panel:SetPoint("TOPLEFT", UIParent, "TOPLEFT", position.x * UIParent:GetWidth(), -position.y * UIParent:GetHeight())
        return
    end

    local frame = Questie_BaseFrame
    if not frame then
        panel:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -48, -140)
        return
    end
    local alignLeft = IsOnLeft(frame)
    if settings.trackerPanelBelow then
        if alignLeft then
            panel:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -8)
        else
            panel:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", 0, -8)
        end
    elseif alignLeft then
        panel:SetPoint("TOPLEFT", frame, "TOPRIGHT", 12, 0)
    else
        panel:SetPoint("TOPRIGHT", frame, "TOPLEFT", -12, 0)
    end
end

local function SetTrackerPanelPosition(position)
    Settings().trackerPanelPosition = position
    AnchorTrackerPanel()
end

local dragging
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

local function QuestTurnInDestination(id)
    if not id then return end
    local quest = data.GetQuest(id)
    local inLog = data.ContainsQuest(id) or (C_QuestLog and C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(id))
    local ready = inLog and ((C_QuestLog and C_QuestLog.ReadyForTurnIn and C_QuestLog.ReadyForTurnIn(id))
        or (quest and quest.IsComplete and quest:IsComplete() == 1))
    if not ready then return end
    local finishers = questDB.QueryQuestSingle and questDB.QueryQuestSingle(id, "finishedBy")
    if not (finishers and distance.GetNearestFinisherOrStarter and zones.GetUiMapIdByAreaId) then return end
    local spawn, area = distance.GetNearestFinisherOrStarter({NPC = finishers[1], GameObject = finishers[2]})
    local map = spawn and area and zones:GetUiMapIdByAreaId(area)
    if map and map > 0 then return map, quest, spawn, true end
end

local function QuestMapDestination(id)
    if not id then return end
    local turnInMap, turnInQuest, turnInSpawn = QuestTurnInDestination(id)
    if turnInMap then return turnInMap, turnInQuest, turnInSpawn, true end
    local quest = data.GetQuest(id)
    local capabilities = mapEligibility.GetCapabilities and mapEligibility.GetCapabilities(quest)
    if capabilities and capabilities.canNavigateQuest then
        local spawn, areaId = distance.GetNearestSpawnForQuest(quest)
        local mapId = spawn and areaId and zones:GetUiMapIdByAreaId(areaId)
        if mapId and mapId > 0 then return mapId, capabilities.quest, spawn end
    end

    if addon.GetDungeonQuestStarter then
        local startMap, spawn = addon.GetDungeonQuestStarter(id)
        if startMap then return startMap, nil, spawn end
    end
    local mapId = compat.GetQuestUiMapID and compat.GetQuestUiMapID(id)
    if type(mapId) == "number" and mapId > 0 then return mapId end
end

local function QuestMapLabel(id)
    local map, _, _, turnIn = QuestMapDestination(id)
    if map then return turnIn and "Show Turn-in on Map" or "Show Quest on Map", turnIn end
end

local function HasWowheadDialog()
    return questiePopup.Show and questiePopup.Dialogs and questiePopup.Dialogs.QUESTIE_WOWHEAD_URL
end

local function CanOpenDetailsActions(id)
    return id and addon.IsQuestieReady() and (HasWowheadDialog() or (trackerMenu.GetMenuForQuest and mapEligibility.GetCapabilities
        and data.ContainsQuest(id) and data.GetQuest(id)))
end

local function DetailsActionQuestID()
    if details.trackShelf then
        return details.focused and details.focused.quest and details.focused.quest.id
    end
    if not details.chain then return details.questId end
    local row = details.focused
    local quest = row and row.quest
    if not quest then return end
    local function InLog(id)
        return data.ContainsQuest(id) or (C_QuestLog and C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(id))
    end
    if InLog(quest.id) then return quest.id end
    if quest.dungeonObjective and InLog(quest.dungeonObjective.id) then return quest.dungeonObjective.id end
    for index = #(quest.prerequisites or {}), 1, -1 do
        local step = quest.prerequisites[index]
        if not step.optional and InLog(step.id) then return step.id end
    end
    return quest.id
end

local function DetailsHint(action, inspecting, destination, canScroll, hasChoices)
    local prompts, back = {}, "Back"
    local function Add(key, fallback, label)
        prompts[#prompts + 1] = {key, fallback, label}
    end
    if inspecting then
        if hasChoices then Add("DIRPADHORIZONTAL", "←→", details.boss and "Browse loot items" or "Browse rewards") end
        if canScroll then Add("DIRPADVERTICAL", "↑↓", "Scroll item details") end
        back = details.boss and "Back to boss loot" or "Back to quest rewards"
    elseif details.lootDungeon then
        if hasChoices then Add("DIRPADVERTICAL", "↑↓", details.boss and "Select loot item" or "Select boss") end
        Add("DIRPADHORIZONTAL", "←→", details.boss and "Change boss" or "Change dungeon")
        if action then Add("PAD1", "A", action) end
        back = details.boss and "Back to boss list" or "Back to dungeon quests"
    elseif details.trackShelf then
        local hiddenChains = details.trackShelf == "hidden"
        local track = details:GetChainTrackTarget()
        if hasChoices then Add("DIRPADVERTICAL", "↑↓", "Select chain or step") end
        if hiddenChains then Add("PADDRIGHT", "→", "Tracked Chains") else Add("PADDLEFT", "←", "Hidden Chains") end
        if track then
            Add("PADRSHOULDER", "RB", "Quest Actions")
            if track.group then
                Add("PADLSHOULDER", "LB", track.saved.collapsed and "Expand Quest Chain" or "Collapse Quest Chain")
                Add("PAD1", "A", "Quest Details")
            end
            local canFocus, focused = GetFocusTarget(DetailsActionQuestID())
            if canFocus then Add("PAD3", "X", focused and "Clear quest focus" or "Focus quest") end
            Add("PAD4", "Y", hiddenChains and "Show in Tracked Chains" or "Hide Quest Chain")
        end
    elseif details.dungeonFilterMenu then
        Add("DIRPADVERTICAL", "↑↓", "Select filter")
        local row = details.focused
        if row then
            local filter = row.quest
            local label = filter.dungeonFilter == "clear" and "Clear all filters"
                or (filter.filterState == "On" and "Turn filter off" or "Turn filter on")
            Add("PAD1", "A", label)
        end
        back = "Back to dungeon list"
    elseif details.dungeons then
        if hasChoices then
            Add("DIRPADVERTICAL", "↑↓", "Select")
            Add("DIRPADHORIZONTAL", "←→", "Page")
        end
        if action then Add("PAD1", "A", "Open") end
        if details.filterDungeonList then
            local count = details:GetDungeonFilterCount()
            Add("PAD4", "Y", count > 0 and ("Filters (%d)"):format(count) or "Filters")
        end
        back = "Close"
    elseif details.chain then
        local row = details.focused
        local bosses = details:GetBossDungeon()
        local dungeon = details.dungeon
        if hasChoices then Add("DIRPADVERTICAL", "↑↓", dungeon and "Select quest or step" or "Select chain step") end
        if dungeon then
            Add("DIRPADHORIZONTAL", "←→", "Change dungeon")
            local tracking = details.dungeonTracking
            if tracking and tracking.action then
                Add("PADRTRIGGER", "RT", tracking.action)
            end
        end
        if details:CanJumpToChainStep() then Add("PADLSHOULDER", "LB", "Jump to current step") end
        if bosses then Add("PADLTRIGGER", "LT", "Dungeon Bosses") end
        if row and row.quest then
            Add("PADRSHOULDER", "RB", "Quest Actions")
            if details:CanExpandQuest(row) then
                local expanded = details.expandedQuest == row.quest.id
                Add("PAD1", "A", expanded and "Collapse Quest Chain" or "Expand Quest Chain")
                Add("PAD4", "Y", "Quest Details")
            else
                Add("PAD1", "A", "Quest Details")
            end
            local mapLabel = QuestMapLabel(DetailsActionQuestID())
            if mapLabel then Add("PAD3", "X", mapLabel) end
        end
        if dungeon and details.expandedQuest then back = "Collapse Quest Chain" end
    else
        if canScroll and hasChoices then
            Add("DIRPADVERTICAL", "↑↓", "Scroll or select entry")
            Add("DIRPADHORIZONTAL", "←→", "Jump between entries")
        elseif canScroll then
            Add("DIRPADVERTICAL", "↑↓", "Scroll quest details")
        elseif hasChoices then
            Add("DIRPADVERTICAL", "↑↓", "Select quest or reward")
        end
        if CanOpenDetailsActions(details.questId) then Add("PADRSHOULDER", "RB", "Quest Actions") end
        local route, _, existingChain = details:GetQuestChain()
        if route then Add("PADLTRIGGER", "LT", existingChain and "Back to Quest Chain" or "Show Quest Chain") end
        if action then Add("PAD1", "A", action) end
        local mapLabel = QuestMapLabel(details.questId)
        if mapLabel then Add("PAD3", "X", mapLabel) end
        if destination then Add("PAD4", "Y", destination) end
    end
    Add("PAD2", "B", back)
    return prompts
end

local function OpenDetails(entry, state)
    if entry and (entry.id or state
        and (state.dungeons or state.chain or state.lootDungeon or state.trackShelf or state.dungeonFilterMenu)) then
        FinishDrag()
        details:Open(entry.id, entry.text, panel, IsOnLeft(panel), DetailsHint, state,
            panel.returnToMenu and SetTrackerPanelPosition or nil, closeMapDetails ~= nil)
    end
end

local function OpenDungeonCatalogue(skipAuto)
    if not addon.GetDungeonCatalogue then return end
    local dungeons = addon.GetDungeonCatalogue()
    local first = dungeons[1]
    if not first then return end
    OpenDetails({text = "Dungeon Quests"}, {
        dungeons = dungeons, filterDungeonList = true, focus = "dungeon:" .. first.id, scroll = 0,
    })
    if not skipAuto and Settings().autoSelectDungeon then details:OpenCurrentDungeon() end
end

local function Render()
    local sort = sorts[GetSortIndex(not hidden and displayedTrackerSort or nil)]
    title:SetText(followUps and "Follow-up quests"
        or (hidden and "Hidden quests" or "Tracked quests") .. "   ·   Sort: " .. (sort and sort[2] or "Custom"))

    highlight:Hide()
    local entry = entries[index]
    RefreshLegend(entry)
    if followUps then
        local quest = followUps.quests[followUps.position]
        local icon = addon.QuestStatusIconMarkup(addon.GetQuestListState(quest.id))
        selection:SetText(("%d / %d    %s %s"):format(followUps.position, #followUps.quests, icon, quest.text))
        RenderPreview(quest)
    elseif not entry then
        selection:SetText(hidden and "No hidden quests" or "No tracked quests")
        RenderPreview()
    else
        selection:SetText(entry.questPosition and ("%d / %d    %s"):format(entry.questPosition, questCount, entry.text)
            or entry.text)
        RenderPreview(entry)
    end

    if entry and entry.line and (not followUps or entry.id == followUps.id) then
        ScrollTo(entry.line)
        highlight:SetParent(entry.line)
        highlight:SetFrameLevel(entry.line:GetFrameLevel())
        highlight:ClearAllPoints()
        highlight:SetPoint("TOPLEFT", entry.line, "TOPLEFT", -4, 1)
        highlight:SetPoint("BOTTOMRIGHT", entry.line, "BOTTOMRIGHT", 0, -1)
        highlight:Show()
    end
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
    entries = {}
    if hidden then
        for _, id in ipairs(utils:GetSortedQuestIds()) do
            if not tracker.IsTrackedByQuestie(id) then
                local quest = data.GetQuest(id)
                if quest then
                    entries[#entries + 1] = {key = id, id = id, text = data.GetColoredQuestName(quest, true, true)}
                end
            end
        end
    else
        local i = 1
        local line = lines.GetLine(i)
        while line and line:IsVisible() do
            if line.mode == "quest" and line.Quest then
                local id = line.Quest.Id
                entries[#entries + 1] = {key = id, id = id, line = line, text = GetTrackerTitle(line)}
            elseif line.mode == "zone" and line.expandZone:IsShown() then
                entries[#entries + 1] = {key = "zone:" .. tostring(line.expandZone.zoneId), line = line,
                    zone = true, text = line.label:GetText() or ""}
            end
            i = i + 1
            line = lines.GetLine(i)
        end
    end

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

local function RefreshAfterLayout()
    addon.QueueChainTrackerRefresh()
    if panel:IsShown() and not GetActiveMenu() and not pendingRefresh then
        pendingRefresh = true
        C_Timer.After(0, function()
            pendingRefresh = false
            if panel:IsShown() and not GetActiveMenu() then
                local id = pendingFocusJump
                if id ~= GetTrackedFocusId() then id, pendingFocusJump = nil, nil end
                Refresh(id)
                if id and entries[index] and entries[index].id == id then pendingFocusJump = nil end
                details:Refresh()
            end
        end)
    end
end

local function JumpToFocusedQuest()
    local id = GetTrackedFocusId()
    if not id then return end
    if hidden then
        local entry = entries[index]
        previewSelections[true] = entry and entry.key
        entries, index, hidden = {}, 1, false
    end
    local quest = data.GetQuest(id)
    local group = quest and utils.GetQuestGroupName and utils.GetQuestGroupName(quest)
    local collapsed = Questie.db.char.collapsedZones
    if group and collapsed and collapsed[group] then
        collapsed[group] = nil
        pendingFocusJump = id
        tracker:Update()
    else
        Refresh(id)
    end
end

local function CloseFollowUps()
    followUps = nil
    Render()
end

local function MoveBetweenPreviews(button)
    local entry = entries[index]
    local towardHidden = button == "PADDLEFT"
    if hidden ~= towardHidden then
        previewSelections[hidden] = entry and entry.key
        entries, index, hidden = {}, 1, towardHidden
        Refresh(previewSelections[hidden])
    elseif entry and entry.id then
        local quests = addon.GetFollowUps(entry.id)
        if #quests > 0 then
            followUps = {
                id = entry.id, source = entry.text, quests = quests, position = 1,
                backButton = towardHidden and "PADDRIGHT" or "PADDLEFT",
            }
            Render()
        end
    end
end

if type(tracker.Update) == "function" then
    hooksecurefunc(tracker, "Update", RefreshAfterLayout)
end

if type(lines.HideUnusedLines) == "function" then
    hooksecurefunc(lines, "HideUnusedLines", function()
        displayedTrackerSort = Questie.db.profile.trackerSortObjectives
        UpdateFocusedTrackerTitle()
    end)
end

local function OnQuestFocusChanged()
    UpdateFocusedTrackerTitle()
    RefreshAfterLayout()
end

for _, method in ipairs({"FocusQuest", "UnFocus"}) do
    if type(utils[method]) == "function" then
        hooksecurefunc(utils, method, OnQuestFocusChanged)
    end
end

local function ChangeVisibility(id)
    if not data.ContainsQuest(id) then
        return
    end
    local tracked = not not tracker.IsTrackedByQuestie(id)
    previewSelections[tracked] = id
    if tracked then
        tracker:UntrackQuestId(id)
    elseif Questie.IsForever then
        -- Forever's native quest watch is kept in sync by Questie's AddQuestWatch hook.
        C_QuestLog.AddQuestWatch(id)
    else
        tracker:AQW_Insert(compat.GetQuestLogIndexByID(id), QUEST_WATCH_NO_EXPIRE)
    end
    RefreshAfterLayout()
end

local function ChangeFocus(id)
    if InCombatLockdown() then return end
    local quest = GetFocusTarget(id)
    if not quest then return end
    local actions = {}
    trackerMenu.addFocusUnfocusOption(actions, quest)
    if not actions[1] then return end
    actions[1].func()
    RefreshAfterLayout()
end

addon.ToggleQuestieFocus = ChangeFocus

local progressSnapshots = {}
local pendingAutoFocus, autoFocusScheduled
local canAutoFocus = questCache and questCache.CheckForChanges and questCache.questLog_DO_NOT_MODIFY
    and utils.FocusQuest and questieQuest and questieQuest.ToggleQuestNotes

function settingsMenu:GetValue(key)
    if key == "autoFocusOnProgress" and not canAutoFocus then return end
    if key == "skipObjectives" and not addon.ApplyObjectiveFilter then return end
    if key == "trackCurrentDungeonQuests" or key == "showDungeonRun" then return Settings()[key] ~= false end
    return Settings()[key] == true
end

function addon.PopulateMapSettingsMenu(root)
    root:CreateTitle("Questie Controller Details")
    for _, choice in ipairs(settingsChoices) do
        local label, command, key = unpack(choice)
        if key then
            local checkbox = root:CreateCheckbox(label, function()
                return settingsMenu:GetValue(key) == true
            end, function()
                if not InCombatLockdown() then ApplyTrackerSetting(command) end
                return MenuResponse.Refresh
            end)
            checkbox:SetEnabled(function() return settingsMenu:GetValue(key) ~= nil end)
        else
            root:CreateDivider()
            root:CreateButton(label, function()
                if not InCombatLockdown() then ApplyTrackerSetting(command) end
            end)
        end
    end
end

local function HasQuestProgress(previous, current)
    if not previous or previous == current then return false end
    if previous.isComplete ~= 1 and current.isComplete == 1 then return true end
    for index, objective in pairs(current.objectives) do
        local old = previous.objectives[index]
        -- Questie can normalize display counts on completion. Compare the raw progress instead.
        if old and old.type == objective.type and not old.raw_finished
            and (objective.raw_finished or (objective.raw_numFulfilled or 0) > (old.raw_numFulfilled or 0)) then
            return true
        end
    end
    return false
end

local function IsTrackedQuest(id)
    return data.ContainsQuest(id) and tracker.IsTrackedByQuestie(id)
end

local function ScheduleAutoFocus()
    if not pendingAutoFocus or autoFocusScheduled or InCombatLockdown() then return end
    autoFocusScheduled = true
    C_Timer.After(0, function()
        autoFocusScheduled = nil
        if InCombatLockdown() then return end
        local candidates = pendingAutoFocus
        pendingAutoFocus = nil
        if not candidates or not Settings().autoFocusOnProgress then return end

        local current = GetDisplayedFocusId()
        for _, id in ipairs(candidates) do
            if id == current and IsTrackedQuest(id) then return end
        end
        table.sort(candidates)
        for _, id in ipairs(candidates) do
            if IsTrackedQuest(id) and utils:FocusQuest(id) then
                questieQuest.ToggleQuestNotes(false)
                tracker:Update()
                return
            end
        end
    end)
end

local function ScanQuestProgress(seed)
    local nextSnapshots, candidates = {}, {}
    -- Cache entries are replaced on progress. Keep references and read only Questie's raw fields.
    for id, quest in pairs(questCache.questLog_DO_NOT_MODIFY) do
        nextSnapshots[id] = quest
        if not seed and HasQuestProgress(progressSnapshots[id], quest) and IsTrackedQuest(id) then
            candidates[#candidates + 1] = id
        end
    end
    progressSnapshots = nextSnapshots
    if #candidates > 0 then
        pendingAutoFocus = candidates
        ScheduleAutoFocus()
    end
end

if canAutoFocus then
    hooksecurefunc(questCache, "CheckForChanges", function()
        if Settings().autoFocusOnProgress then ScanQuestProgress() end
    end)
    if questCache.RemoveQuest then
        hooksecurefunc(questCache, "RemoveQuest", function(id)
            progressSnapshots[id] = nil
        end)
    end
end

local function ChangeExpansion(entry)
    local button = GetExpansionButton(entry)
    if not button then
        return
    end
    if entry.zone then
        local mouseUp = button:GetScript("OnMouseUp")
        if mouseUp then
            mouseUp(button, "LeftButton")
        end
    else
        button:Click("LeftButton")
    end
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

local function IsShowOnMapInput(key)
    local chord = InputChord(key)
    local action, clickAction = InputActions(chord)
    if action == showOnMapBinding or clickAction == showOnMapBinding then return true end
    if GetBindingKey then
        local primary, secondary = GetBindingKey(showOnMapBinding)
        return chord == primary or chord == secondary
    end
end

local function CancelResume()
    resumeState, resumeTimer = nil, nil
end

local function SelectedQuestID()
    if GetActiveMenu() then return end
    if details:IsShown() then
        if details.chain or details.trackShelf then
            return DetailsActionQuestID()
        end
        return details.questId
    end
    local entry
    if followUps then
        entry = followUps.quests[followUps.position]
    else
        entry = entries[index]
    end
    return entry and entry.id
end

local function IsNativeGamepadUI()
    return InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled()
end

local function CaptureTrackerNavigation()
    local entry = entries[index]
    return {
        hidden = hidden, index = index, key = entry and entry.key, followUps = followUps,
        previewSelections = previewSelections,
        details = (details:IsShown() or details.suspended) and details:GetNavigationState() or nil,
        directJournal = panel.directJournal,
        returnToMenu = panel.returnToMenu,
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

local function IsMapPoint(x, y)
    return not (issecretvalue and (issecretvalue(x) or issecretvalue(y)))
        and type(x) == "number" and type(y) == "number" and x >= 0 and x <= 1 and y >= 0 and y <= 1
end

local function GetMapPoint(request)
    local spawn = request.spawn
    if spawn and type(spawn[1]) == "number" and type(spawn[2]) == "number" then
        local x, y = spawn[1] / 100, spawn[2] / 100
        if IsMapPoint(x, y) then return x, y end
    end
    if not C_QuestLog then return end
    local pins = C_QuestLog.GetQuestsOnMap and C_QuestLog.GetQuestsOnMap(request.mapId)
    for _, pin in ipairs(pins or {}) do
        if not pin.isMapIndicatorQuest and pin.questID == request.id and IsMapPoint(pin.x, pin.y) then
            return pin.x, pin.y
        end
    end
    if C_QuestLog.GetNextWaypointForMap then
        local x, y = C_QuestLog.GetNextWaypointForMap(request.id, request.mapId)
        if IsMapPoint(x, y) then return x, y end
    end
end

function addon.IsQuestMapCenterPending()
    return mapCenterRequest ~= nil
end

local function CenterOpenedMap(request)
    if request.centering then return end
    request.centering = true
    local readyMapId
    local function CenterWhenReady()
        if mapCenterRequest ~= request then return end
        local map = WorldMapFrame
        local api = request.api
        if InCombatLockdown() or (GameMenuFrame and GameMenuFrame:IsShown()) then
            mapCenterRequest = nil
            return
        end
        local currentMapId = map and map:IsShown() and map:GetMapID()
        if not (currentMapId and (request.opened or currentMapId == request.mapId) and api.IsStitched()) then
            readyMapId = nil
            return C_Timer.After(0.08, CenterWhenReady)
        end
        -- OpenMap can restore its player view on the first frame after the map opens.
        if currentMapId ~= readyMapId then
            readyMapId = currentMapId
            return C_Timer.After(0, CenterWhenReady)
        end
        local x, y = GetMapPoint(request)
        local u, v
        if x then u, v = api.WorldFromMap(request.mapId, x, y) end
        local enteredPan = addon.ShowQuestInMapPan and addon.ShowQuestInMapPan(request.id, api, u, v)
        if mapCenterRequest ~= request then return end
        mapCenterRequest = nil
        if not enteredPan and u and v and api.ShowWorld(u, v) and addon.FollowCenteredQuestPin then
            addon.FollowCenteredQuestPin(request.id, api, u, v)
        end
    end
    C_Timer.After(0, CenterWhenReady)
end

function QuestieControllerDetails_ShowQuestOnMap(questId)
    if InCombatLockdown() or not panel:IsShown() then return end
    local id = questId or SelectedQuestID()
    if not id then return end
    local mapId, quest, spawn = QuestMapDestination(id)
    if not (mapId and compat.OpenWorldMap) then return end
    if addon.CancelCenteredQuestPin then addon.CancelCenteredQuestPin() end
    local api = OpenMapAPI
    local request = api and api.IsStitched and api.WorldFromMap and api.ShowWorld
        and {api = api, id = id, mapId = mapId, spawn = spawn}
    mapCenterRequest = request
    if not compat.OpenWorldMap(mapId) then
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
    if WorldMapFrame and not details.inspectedKey and not closeMapDetails then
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
    SelectQuestInMapLog(id)
    if quest and utils.FlashFinisher then utils:FlashFinisher(quest) end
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
                or {hidden = hidden, index = index, key = entry and entry.key}
        else
            resumeState = nil
        end
        panel:Hide()
    end
end

local function CloseQuestActions()
    if questActions and questActions:IsShown() then
        questActions.pressed = nil
        questActions:Hide()
        if panel:IsShown() and questActions.fromMap then
            panel:Hide()
        elseif panel:IsShown() and details.suspended then
            details:Resume()
        elseif not (panel:IsShown() and details:IsShown()) then
            chrome:Show()
        end
    end
end

local function LinkQuestToChat(quest)
    local link = data.GetQuestLink(quest)
    if ChatEdit_GetActiveWindow() then
        ChatEdit_InsertLink(link)
    else
        ChatFrame_OpenChat(link)
    end
end

local function GroupChatDestination()
    if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT", "Instance Chat" end
    if IsInRaid() then return "RAID", "Raid" end
    if IsInGroup() then return "PARTY", "Party" end
end

local function AddWowheadAction(options, id)
    if HasWowheadDialog() then
        options[#options + 1] = {
            text = "Wowhead Link",
            description = "Open a window with a copyable Wowhead link for this quest.",
            icon = "focus",
            leaveTracker = true,
            allowOutsideLog = true,
            func = function() questiePopup.Show("QUESTIE_WOWHEAD_URL", id) end,
        }
    end
end

local function GetQuestActions(quest)
    local options = {}
    local capabilities = mapEligibility.GetCapabilities(quest)
    local original = capabilities.quest
    local _, mappedQuest, _, turnIn = QuestMapDestination(quest.Id)
    local function Add(builder, subject, icon, description, leaveTracker, label)
        local first = #options + 1
        trackerMenu[builder](options, subject)
        for i = first, #options do
            local option = options[i]
            option.icon = icon
            option.description = description
            option.leaveTracker = leaveTracker
            if label then option.text = label end
        end
    end

    if mappedQuest and TomTom and TomTom.AddWaypoint then
        Add("addTomTomOptionForQuest", quest, "waypoint", "Set a TomTom waypoint for this quest.")
    end
    if turnIn then
        options[#options + 1] = {
            text = "Show Turn-in on Map",
            description = "Open the map at the quest turn-in NPC.",
            icon = "turnIn",
            func = function() QuestieControllerDetails_ShowQuestOnMap(quest.Id) end,
        }
    elseif mappedQuest then
        if capabilities.canShowFinisher then
            Add("addShowFinisherOnMapOption", original, "turnIn",
                "Open the map at the quest turn-in NPC.", true, "Show Turn-in on Map")
        elseif next(capabilities.objectives) then
            Add("addShowQuestObjectivesOnMapOption", original, "dungeon",
                "Open the map and show Questie's markers for this quest's objectives.",
                true, "Show Questie Objectives on Map")
        end
    end
    if original and (capabilities.canFocusQuest or original.HideIcons) then
        local showing = original.HideIcons
        Add("addShowHideQuestsOption", original, showing and "focus" or "conceal",
            showing and "Restore Questie's map markers for this quest." or "Hide Questie's map markers for this quest.",
            nil, showing and "Show Quest Map Icons" or "Hide Quest Map Icons")
    end
    if not IsNativeGamepadUI() then
        Add("addShowInQuestLogOption", quest, "journal", "Open this quest in your in-game quest log.", true)
    end
    options[#options + 1] = {
        text = "Draft Quest Link in Chat",
        description = "Put the quest link in the chat input for you to edit and send.",
        icon = "note",
        leaveTracker = true,
        func = function() LinkQuestToChat(quest) end,
    }
    if C_ChatInfo and C_ChatInfo.SendChatMessage then
        local function AddSendAction(channel, text, description)
            options[#options + 1] = {
                text = text,
                description = description,
                icon = "send",
                func = function()
                    if channel == "SAY" or channel == GroupChatDestination() then
                        C_ChatInfo.SendChatMessage(data.GetQuestLink(quest), channel)
                    end
                end,
            }
        end
        local channel, label = GroupChatDestination()
        if channel then
            AddSendAction(channel, "Send Quest Link to " .. label, "Post the quest link immediately in your group's chat.")
        end
        AddSendAction("SAY", "Send Quest Link in /say", "Post the quest link immediately to nearby players in /say.")
    end
    AddWowheadAction(options, quest.Id)
    local tracked = tracker.IsTrackedByQuestie(quest.Id)
    options[#options + 1] = {
        text = tracked and "Hide Quest from Tracker" or "Show Quest in Tracker",
        description = tracked and "Remove this quest from Questie's tracker. It stays in your quest log."
            or "Put this quest back in Questie's tracker.",
        icon = tracked and "conceal" or "focus",
        func = function() ChangeVisibility(quest.Id) end,
    }
    if addon.CanShareQuest and addon.CanShareQuest(quest.Id) then
        options[#options + 1] = {
            text = "Share Quest with Party",
            description = "Offer this quest to party members who can accept it.",
            icon = "share",
            func = function() addon.ShareQuests({quest.Id}) end,
        }
    end
    Add("addAbandonedQuest", quest, "abandon", "Ask for confirmation before removing the quest from your log.", true)
    return options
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
        local wowhead = questiePopup.FindVisible and questiePopup.FindVisible("QUESTIE_WOWHEAD_URL")
        local log = QuestLogExFrame or ClassicQuestLog or QuestLogFrame
        if popup or wowhead or (log and log:IsShown()) or (WorldMapFrame and WorldMapFrame:IsShown())
            or (GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()) then
            ResumeAfterQuestAction(state)
            return
        end
        actionReturn = nil
        OpenTracker(state)
    end)
end

local function ActivateQuestAction(index)
    if InCombatLockdown() or not (questActions and questActions:IsShown()) then return end
    local action = questActions.options[index]
    local id = questActions.questId
    if not (action and (action.allowOutsideLog or data.ContainsQuest(id))) then
        CloseQuestActions()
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
        CloseQuestActions()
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
        local selected = i == questActions.index
        row.selected:SetShown(selected)
        row.selectionEdge:SetShown(selected)
    end
    ShowQuestActionDescription(questActions.index)
end

local function OpenQuestActions(entry, fromDetails, fromMap)
    if not (entry and entry.id) then return end
    local options = {}
    local quest = trackerMenu.GetMenuForQuest and mapEligibility.GetCapabilities
        and data.ContainsQuest(entry.id) and data.GetQuest(entry.id)
    if quest then
        options = GetQuestActions(quest)
    elseif fromDetails or fromMap then
        AddWowheadAction(options, entry.id)
    end
    if fromDetails then
        local mapLabel, turnIn = QuestMapLabel(entry.id)
        if mapLabel and not (quest and turnIn) and (details.chain or turnIn) then
            table.insert(options, 1, {
                text = mapLabel,
                description = turnIn and "Open the map at the quest turn-in NPC." or "Open the map for this quest.",
                icon = "dungeon",
                allowOutsideLog = true,
                func = function() QuestieControllerDetails_ShowQuestOnMap(entry.id) end,
            })
        end
    end
    if fromDetails and details.chain then
        if not quest and addon.CanShareQuest and addon.CanShareQuest(entry.id) then
            options[#options + 1] = {
                text = "Share Quest with Party",
                description = "Offer this quest to party members who can accept it.",
                icon = "share",
                allowOutsideLog = true,
                func = function() addon.ShareQuests({entry.id}) end,
            }
        end
        local route = details.chain
        local ids = not route.faction and addon.GetDungeonShareQuests(route)
        if ids and #ids > 0 then
            options[#options + 1] = {
                text = ("Share Dungeon Quests (%d)"):format(#ids),
                description = "Offer the shareable quests for this dungeon to your party.",
                icon = "share",
                allowOutsideLog = true,
                func = function() addon.ShareQuests(addon.GetDungeonShareQuests(route)) end,
            }
        end
    end
    local target = fromDetails and details:GetChainTrackTarget()
    if target then
        local tracked = addon.GetChainTracking(target.key)
        table.insert(options, 1, {
            text = tracked and "Stop Tracking Quest Chain" or "Track Quest Chain",
            description = tracked and "Remove this quest chain from your Tracked Chains list."
                or "Add this quest chain to your Tracked Chains list.",
            icon = tracked and "restore" or "chain",
            allowOutsideLog = true,
            func = function()
                addon.UpdateChainTracking(target, tracked and "untrack" or "track")
                details:Refresh()
            end,
        })
    end
    if #options == 0 then return end
    FinishDrag()
    if not questActions then
        questActions = CreateFrame("Frame", nil, panel, "BackdropTemplate")
        questActions:SetPoint("TOPLEFT", panel, "TOPLEFT")
        questActions:SetFrameStrata("DIALOG")
        questActions:SetClampedToScreen(true)
        local divider = addon.StyleQuestPanel(questActions, 55, 40)
        questActions.footer = addon.CreateJournalFooter(questActions, 17, divider)
        addon.CreateQuestPanelCloseButton(questActions, CloseQuestActions)
        local heading = questActions:CreateFontString(nil, "ARTWORK",
            QuestFont_Super_Huge and "QuestFont_Super_Huge" or "GameFontNormalLarge")
        heading:SetPoint("TOP", 0, -9)
        heading:SetTextColor(1, 0.85, 0.61)
        heading:SetText("Quest actions")
        questActions.nameText = questActions:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        questActions.nameText:SetPoint("TOP", heading, "BOTTOM", 0, -6)
        questActions.nameText:SetWidth(panelWidth - 48)
        questActions.nameText:SetMaxLines(1)
        questActions.description = questActions:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        questActions.description:SetPoint("BOTTOMLEFT", divider, "TOPLEFT", 5, 6)
        questActions.description:SetPoint("BOTTOMRIGHT", divider, "TOPRIGHT", -5, 6)
        questActions.description:SetJustifyH("LEFT")
        questActions.description:SetWordWrap(true)
        questActions.description:SetMaxLines(2)
        questActions.description:SetTextColor(0.94, 0.81, 0.63)
        questActions.rows = {}
    end
    questActions.questId = entry.id
    questActions:ClearAllPoints()
    questActions:SetPoint("TOPLEFT", fromDetails and details or panel, "TOPLEFT")
    questActions.fromMap = fromMap
    questActions.options = options
    questActions.nameText:SetText(entry.text)
    local footerHeight = questActions.footer:SetPrompts({
        {"DIRPADVERTICAL", "↑↓", "Select action"},
        {"PAD1", "A", "Run Action"},
        {"PAD2", "B", fromMap and "Back to map" or "Close actions"},
    }, panelWidth)
    for i, action in ipairs(questActions.options) do
        local row = questActions.rows[i]
        if not row then
            row = CreateFrame("Button", nil, questActions)
            row:SetPoint("TOPLEFT", 17, -58 - (i - 1) * 31)
            row:SetSize(panelWidth - 34, 27)
            row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
            row:RegisterForClicks("LeftButtonUp")
            addon.EnableJournalBack(row)
            addon.StyleJournalChoice(row)
            row.icon = addon.CreateJournalChoiceIcon(row, 20)
            row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            row.label:SetPoint("LEFT", 39, 0)
            row:SetScript("OnClick", function() ActivateQuestAction(i) end)
            row:SetScript("OnEnter", function() ShowQuestActionDescription(i) end)
            row:SetScript("OnLeave", function() ShowQuestActionDescription(questActions.index) end)
            questActions.rows[i] = row
        end
        row.icon:SetTexture(addon.GetJournalIcon(action.icon))
        row.label:SetText(action.text)
        row:Show()
    end
    for i = #questActions.options + 1, #questActions.rows do
        questActions.rows[i]:Hide()
    end
    questActions:SetSize(panelWidth, 100 + #questActions.options * 31 + footerHeight)
    SelectQuestAction(1)
    if fromDetails then details:Suspend() end
    chrome:Hide()
    questActions:Show()
    return true
end

local function OpenDetailsActions()
    if details.inspectedKey then return end
    local id = DetailsActionQuestID()
    if not id then return end
    local name = id == details.questId and not details.chain and details.questName
        or (data.GetQuest(id) and data.GetQuest(id).name)
        or (questDB.QueryQuestSingle and questDB.QueryQuestSingle(id, "name"))
    OpenQuestActions({id = id, text = name or ("Quest #" .. id)}, true)
end

local detailScrollKey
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

panel:SetScript("OnGamePadButtonDown", function(self, button, fromFooter)
    if InCombatLockdown() then
        CloseForCombat()
        return true
    end
    if button ~= "PADRTRIGGER" then pendingFocusJump = nil end
    local menu = GetActiveMenu()
    self:SetPropagateKeyboardInput(false)
    if not fromFooter and IsGameMenuInput(button) then
        StopDetailScroll()
        menuKey = button
    elseif menuKey or showOnMapKey then
        return false
    elseif menu then
        if button == "PADDUP" or button == "PADDDOWN" then
            menu:MoveSelection(button == "PADDUP" and -1 or 1)
        elseif button == "PAD1" then
            menu:OpenSelection()
        elseif button == "PAD2" then
            closeOnRelease = true
        elseif button == "PADRTRIGGER" and menu == mainMenu and addon.GetDungeonTrackingScope() then
            restoreOnRelease = true
        end
    elseif questActions and questActions:IsShown() then
        if button == "PADDUP" or button == "PADDDOWN" then
            SelectQuestAction(questActions.index + (button == "PADDUP" and -1 or 1))
        elseif button == "PAD1" or button == "PAD2" then
            questActions.pressed = button
        end
    elseif details:IsShown() and details.dungeonFilterMenu then
        if button == "PADDUP" or button == "PADDDOWN" then
            details:MoveSelection(button == "PADDUP" and -1 or 1)
        elseif button == "PAD1" then
            details:Activate()
        elseif button == "PAD2" then
            closeOnRelease = true
        end
    elseif details:IsShown() and details.dungeons then
        if button == "PADDUP" or button == "PADDDOWN" then
            details:MoveSelection(button == "PADDUP" and -1 or 1)
        elseif button == "PADDLEFT" or button == "PADDRIGHT" then
            details:MoveDungeonPage(button == "PADDLEFT" and -1 or 1)
        elseif button == "PAD1" then
            details:Activate()
        elseif button == "PAD4" and details.filterDungeonList then
            details:OpenDungeonFilters()
        elseif button == "PAD2" then
            closeOnRelease = true
        end
    elseif button == "PADRTRIGGER" and details:IsShown() and details.dungeon
        and not details.inspectedKey and details.dungeonTracking and details.dungeonTracking.action then
        addon.ToggleDungeonTracking(details.dungeon)
    elseif (not fromFooter and IsShowOnMapInput(button))
        or (button == "PAD3" and details:IsShown() and not details.inspectedKey and not details.trackShelf
        and QuestMapDestination(SelectedQuestID())) then
        StopDetailScroll()
        showOnMapKey = button
    elseif button == "PAD2" then
        StopDetailScroll()
        closeOnRelease = true
    elseif details:IsShown() then
        if not details.inspectedKey and (details.chain or details.lootDungeon or details.trackShelf)
            and (button == "PADDUP" or button == "PADDDOWN") then
            details:MoveSelection(button == "PADDUP" and -1 or 1)
        elseif button == "PADDUP" or button == "PADDDOWN" then
            StartDetailScroll(button)
        else
            StopDetailScroll()
            if button == "PAD1" then
                details:Activate()
            elseif button == "PADLTRIGGER" then
                if details:GetBossDungeon() then
                    details:OpenDungeonBosses()
                else
                    details:OpenQuestChain()
                end
            elseif button == "PADLSHOULDER" and details.trackShelf then
                details:ChangeTrackedChain("expansion")
            elseif button == "PADLSHOULDER" and details.chain then
                details:JumpToChainStep()
            elseif button == "PADRSHOULDER" then
                OpenDetailsActions()
            elseif button == "PAD3" and details.trackShelf then
                ChangeFocus(DetailsActionQuestID())
            elseif button == "PAD4" then
                if details.trackShelf then
                    details:ChangeTrackedChain("visibility")
                elseif details:CanExpandQuest(details.focused) then
                    details:Activate(true)
                else
                    details:ToggleQuestText()
                end
            elseif button == "PADDLEFT" or button == "PADDRIGHT" then
                local direction = button == "PADDLEFT" and -1 or 1
                if details.trackShelf then
                    details:SwitchTrackedChains(direction)
                elseif details.dungeon then
                    details:BrowseDungeons(direction)
                elseif details.lootDungeon and not details.inspectedKey then
                    details:BrowseBossPages(direction)
                else
                    details:MoveSelection(direction)
                end
            end
        end
    elseif followUps then
        if button == followUps.backButton then
            CloseFollowUps()
        elseif button == "PAD1" then
            OpenDetails(followUps.quests[followUps.position])
        elseif #followUps.quests > 1 and (button == "PADDUP" or button == "PADDDOWN") then
            local step = button == "PADDUP" and -1 or 1
            followUps.position = (followUps.position - 1 + step) % #followUps.quests + 1
            Render()
        end
    elseif button == "PADDUP" or button == "PADDDOWN" then
        if #entries > 0 then
            local step = button == "PADDUP" and -1 or 1
            index = (index - 1 + step) % #entries + 1
            Render()
        end
    elseif button == "PADDLEFT" or button == "PADDRIGHT" then
        MoveBetweenPreviews(button)
    elseif button == "PADRSHOULDER" then
        OpenQuestActions(entries[index])
    elseif button == "PADLTRIGGER" then
        OpenDetails({text = "Tracked chains"}, {trackShelf = "tracked", scroll = 0})
    elseif button == "PADRTRIGGER" then
        JumpToFocusedQuest()
    elseif button == "PADLSHOULDER" then
        ChangeExpansion(entries[index])
    elseif button == "PAD1" then
        if entries[index] and entries[index].id then
            OpenDetails(entries[index])
        else
            ChangeExpansion(entries[index])
        end
    elseif button == "PAD3" then
        local entry = entries[index]
        if entry and entry.zone then
            OpenDungeonCatalogue()
        elseif entry then
            ChangeFocus(entry.id)
        end
    elseif button == "PAD4" then
        local entry = entries[index]
        if entry and entry.zone then
            Questie.db.profile.trackerSortObjectives = sorts[GetSortIndex() % #sorts + 1][1]
            index = 1
            tracker:Update()
        elseif CanChangePreviewVisibility(entry) then
            ChangeVisibility(entry.id)
        end
    end
    return false
end)

local function NavigateBack()
    StopDetailScroll()
    closeOnRelease = false
    if questActions and questActions:IsShown() then
        CloseQuestActions()
    elseif details:IsShown() then
        if not details:CollapseDungeonChain() then details:Back() end
    elseif followUps then
        CloseFollowUps()
    elseif settingsMenu:IsShown() or panel.returnToMenu then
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
    self:SetPropagateKeyboardInput(false)
    if button == menuKey then
        CloseForGameMenu()
    elseif questActions and questActions:IsShown() and button == questActions.pressed then
        questActions.pressed = nil
        if button == "PAD1" then
            ActivateQuestAction(questActions.index)
        else
            CloseQuestActions()
        end
    elseif button == showOnMapKey and not menuKey then
        showOnMapKey = nil
        QuestieControllerDetails_ShowQuestOnMap()
    elseif restore and not menuKey and not showOnMapKey and GetActiveMenu() == mainMenu then
        RestoreDungeonTracker()
    elseif not menuKey and not showOnMapKey and button == "PAD2" and closeOnRelease then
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
    elseif not menuKey and not GetActiveMenu() and not (questActions and questActions:IsShown()) and IsShowOnMapInput(key) then
        StopDetailScroll()
        showOnMapKey = key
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
    local isMap = key == showOnMapKey and not menuKey
    self:SetPropagateKeyboardInput(not (isMenu or isMap))
    if isMenu then
        CloseForGameMenu()
    elseif isMap then
        showOnMapKey = nil
        QuestieControllerDetails_ShowQuestOnMap()
    end
    return not (isMenu or isMap)
end)

panel:SetScript("OnHide", function(self)
    FinishDrag()
    StopDetailScroll()
    self:EnableGamePadButton(false)
    self:EnableKeyboard(false)
    highlight:Hide()
    mainMenu:Hide()
    settingsMenu:Hide()
    details:Close()
    CloseQuestActions()
    closeOnRelease, menuKey, showOnMapKey, followUps = false, nil, nil, nil
    restoreOnRelease = nil
    pendingFocusJump = nil
    previewId, previewRequest = nil, nil
    self.directJournal, self.returnToMenu = nil, nil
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
ShowControllerPanel = function(map)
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

addon.CanOpenWorldMapQuestActions = CanOpenDetailsActions

local function CanOpenWorldMapPanel()
    return not InCombatLockdown() and addon.IsQuestieReady() and not panel:IsShown()
        and WorldMapFrame and WorldMapFrame:IsShown()
end

local function OpenWorldMapPanel(onClose)
    CancelResume()
    mapReturn = nil
    closeMapDetails = onClose
    ShowControllerPanel(WorldMapFrame)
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

function addon.OpenWorldMapQuestDetails(id, name, onClose, fromPin, actions)
    if not (id and CanOpenWorldMapPanel()) then return end
    if not fromPin and not (data.ContainsQuest and data.ContainsQuest(id)) then return end
    if actions and not CanOpenDetailsActions(id) then return end
    if (issecretvalue and issecretvalue(name)) or type(name) ~= "string" or name == "" then
        local quest = data.GetQuest and data.GetQuest(id)
        name = (quest and quest.name)
            or (C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id))
        if (issecretvalue and issecretvalue(name)) or type(name) ~= "string" or name == "" then return end
    end
    OpenWorldMapPanel(onClose)
    local entry = {id = id, text = name}
    if actions then
        if not OpenQuestActions(entry, false, true) then
            panel:Hide()
            return
        end
    else
        OpenDetails(entry)
    end
    return true
end

details:HookScript("OnHide", function()
    if (closeMapDetails or panel.directJournal) and panel:IsShown() and not details.suspended then
        if panel.returnToMenu then ShowMainMenu() else panel:Hide() end
    end
end)

OpenTracker = function(state, journal, returnToMenu)
    if state and state.menu then return ShowPanelMenu(state.menu) end
    if not addon.IsQuestieReady() then
        if not state then print("Questie Controller Details: Questie is still loading. Try again in a moment.") end
        return
    end
    local trackerEnabled = tracker.started and Questie_BaseFrame and Questie.db and Questie.db.profile.trackerEnabled
    if InCombatLockdown() or (not trackerEnabled and not (journal or state and state.details)) then
        if not state then print("Questie Controller Details: Enable the Questie tracker and open its controls out of combat.") end
    elseif not (lines.GetLine and data.GetQuest and data.ContainsQuest and data.GetColoredQuestName
        and tracker.IsTrackedByQuestie and utils.GetSortedQuestIds) then
        if not state then print("Questie Controller Details: Tracker controls require a compatible Questie version.") end
    else
        local attunement = journal == "attunements" and addon.GetRaidAttunementView()
        if journal == "attunements" and not attunement then
            print("Questie Controller Details: No raid attunement is available for this character.")
            return
        end
        entries, index, hidden = {}, state and state.index or 1, state and state.hidden or false
        previewSelections = state and state.previewSelections or {}
        followUps = state and state.followUps
        panel.directJournal = journal ~= nil or state and state.directJournal
        panel.returnToMenu = returnToMenu or state and state.returnToMenu
        mainMenu:Hide()
        chrome:Show()
        if trackerEnabled then tracker:Expand() end
        ShowControllerPanel()
        if trackerEnabled then Refresh(state and state.key, not state and not journal) else Render() end
        if state and state.details then
            local saved = state.details
            OpenDetails({id = saved.id, text = saved.name}, saved)
        elseif journal == "dungeon" then
            OpenDungeonCatalogue(true)
        elseif journal == "chains" then
            OpenDetails({text = "Tracked chains"}, {trackShelf = "tracked", scroll = 0})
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
panel:RegisterEvent("WORLD_MAP_OPEN")
if addon.RequestQuestPreview then panel:RegisterEvent("QUEST_DATA_LOAD_RESULT") end
panel:SetScript("OnEvent", function(self, event, id)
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
    elseif event == "QUEST_DATA_LOAD_RESULT" and self:IsShown() and id == previewId then
        RefreshAfterLayout()
    elseif event == "SUPER_TRACKING_CHANGED" then
        OnQuestFocusChanged()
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

ApplyTrackerSetting = function(command, report)
    if command ~= "autofocus" and command ~= "autodungeon" and command ~= "hidecompleted"
        and command ~= "trackdungeon" and command ~= "runtracker" and command ~= "skipobjectives"
        and command ~= "resume" and command ~= "reset" then return end
    local settings = Settings()
    local message
    if command == "autofocus" then
        if not canAutoFocus then
            print("Questie Controller Details: Auto-focus on progress requires a compatible Questie version.")
            return true
        end
        settings.autoFocusOnProgress = not settings.autoFocusOnProgress
        pendingAutoFocus = nil
        if settings.autoFocusOnProgress then
            ScanQuestProgress(true)
        else
            progressSnapshots = {}
        end
        message = "Auto-focus on progress " .. (settings.autoFocusOnProgress and "enabled." or "disabled.")
    elseif command == "autodungeon" then
        settings.autoSelectDungeon = not settings.autoSelectDungeon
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
        addon.RefreshDungeonRunVisibility()
        message = "Dungeon run tracker " .. (settings.showDungeonRun and "enabled." or "disabled.")
    elseif command == "hidecompleted" then
        settings.hideCompletedDungeonQuests = not settings.hideCompletedDungeonQuests
        if details:IsShown() and details.dungeon then details:Refresh() end
        message = "Hide completed dungeon quests " .. (settings.hideCompletedDungeonQuests and "enabled." or "disabled.")
    elseif command == "skipobjectives" then
        if not addon.ApplyObjectiveFilter then return true end
        settings.skipObjectives = settings.skipObjectives ~= true
        addon.ApplyObjectiveFilter()
        message = "Skip Questie objectives " .. (settings.skipObjectives and "enabled." or "disabled.")
    elseif command == "resume" then
        settings.resumeAfterCombat = not settings.resumeAfterCombat
        if not settings.resumeAfterCombat then CancelResume() end
        message = "Reopen 3 seconds after combat " .. (settings.resumeAfterCombat and "enabled." or "disabled.")
    else
        FinishDrag()
        details:ResetPosition()
        settings.trackerPanelPosition = nil
        settings.trackerPanelBelow = nil
        if panel:IsShown() then
            if panelMap then AnchorMapPanel(panelMap) else AnchorTrackerPanel() end
            details:Refresh()
        end
        message = "Frame positions reset."
    end
    if settingsMenu:IsShown() then settingsMenu:UpdateValues() end
    if report or command == "reset" then print("Questie Controller Details: " .. message) end
    return true
end

SLASH_QUESTIECONTROLLERTRACKER1 = "/qct"
SlashCmdList.QUESTIECONTROLLERTRACKER = function(message)
    local command = message:match("^%s*(%S+)%s*$")
    if command == "restore" then
        RestoreDungeonTracker()
        return
    end
    if command == "rundemo" then
        addon.ToggleDungeonRunDemo()
        return
    end
    if command == "dungeon" or command == "chains" or command == "attunements" then
        if InCombatLockdown() then
            print("Questie Controller Details: Open dungeon and chain views after combat.")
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
        actionReturn, mapReturn = nil, nil
        CancelResume()
        if panel:IsShown() then panel:Hide() else ShowMainMenu() end
        return
    end
    local settings = Settings()
    FinishDrag()
    settings.trackerPanelPosition = nil
    settings.trackerPanelBelow = not settings.trackerPanelBelow
    if panel:IsShown() then
        AnchorTrackerPanel()
    end
    print("Questie Controller Details: Panel " .. (settings.trackerPanelBelow and "below" or "beside") .. " the tracker.")
end
