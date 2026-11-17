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

local xboxGlyphs = {
    DIRPADVERTICAL = "dpadupdown",
    DIRPADHORIZONTAL = "dpadleftright",
    PADDLEFT = "dpadleft",
    PADDRIGHT = "dpadright",
    PAD1 = "buttona",
    PAD2 = "buttonb",
    PAD3 = "buttonx",
    PAD4 = "buttony",
}

local function HasAtlas(atlas)
    return type(atlas) == "string" and C_Texture and C_Texture.GetAtlasInfo(atlas)
end

local function ControlPrompt(key, fallback, label)
    local icons = InputIconTextureSetUtility
    local atlas
    if icons and icons.GetActiveInputIconButtonTextures(key) then
        atlas = icons.GetNormalActiveInputIconButtonTexture(key)
    end
    if not HasAtlas(atlas) and xboxGlyphs[key] then
        atlas = "gamepad-xbox1-" .. xboxGlyphs[key] .. "-normal"
    end
    local glyph = HasAtlas(atlas) and CreateAtlasMarkup(atlas, 24, 24) or ("[" .. fallback .. "]")
    return glyph .. " " .. label
end
addon.ControlPrompt = ControlPrompt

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
local footerRule = addon.StyleQuestPanel(chrome, 47, 65)

local title = chrome:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
title:SetPoint("TOP", 0, -10)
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
local navigation = chrome:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
navigation:SetPoint("BOTTOM", 0, 37)
navigation:SetWidth(panelWidth - 20)
navigation:SetMaxLines(1)
local actions = chrome:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
actions:SetPoint("BOTTOM", 0, 10)
local focusJumpHint = chrome:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
local focusJumpRowHeight = 27
focusJumpHint:SetPoint("BOTTOM", 0, 37 + focusJumpRowHeight)
focusJumpHint:Hide()
addon.CreateQuestPanelCloseButton(chrome, function() panel:Hide() end)
local dragHeader = CreateFrame("Frame", nil, chrome)
dragHeader:SetPoint("TOPLEFT", 4, -4)
dragHeader:SetPoint("TOPRIGHT", -28, -4)
dragHeader:SetHeight(44)
dragHeader:EnableMouse(true)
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
local pendingFocusJump
local resumeState, resumeTimer
local mapReturn
local mapCenterRequest
local closeMapDetails
local previewId, previewRequest
local requestedPreviews = {}
local displayedTrackerSort
local questActions
local focusedTrackerTitle
local focusedTitleColor = "|cff8adfff"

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
    local extraHeight = focusJumpHint:IsShown() and focusJumpRowHeight or 0
    for _, section in ipairs(previewSections) do
        section.heading:SetShown(visible)
        section.body:SetShown(visible)
    end
    if id ~= previewId then
        previewId, previewRequest = id, nil
    end
    if not visible then
        panel:SetHeight(baseHeight + extraHeight)
        return
    end

    local zoneName, objectives, rewards, loaded = addon.GetQuestPreview(id)
    local text = {zoneName, objectives, rewards ~= "" and rewards or (loaded and "None reported" or "Unavailable")}
    local height = previewTop + 65 + extraHeight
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

local function GetFocusTarget(entry)
    local id = entry and entry.id
    if not (id and trackerMenu.addFocusUnfocusOption and data.ContainsQuest(id)) then return end
    local quest = data.GetQuest(id)
    if not quest then return end
    if Questie.db.char.TrackerFocus == id then return quest, "Unfocus" end
    local capabilities = mapEligibility.GetCapabilities and mapEligibility.GetCapabilities(quest)
    if capabilities and capabilities.canFocusQuest then return capabilities.quest, "Focus" end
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
    local showFocusJump = not followUps and GetTrackedFocusId() ~= nil
    if focusJumpHint:IsShown() ~= showFocusJump then
        focusJumpHint:SetShown(showFocusJump)
        local footerHeight = 65 + (showFocusJump and focusJumpRowHeight or 0)
        footerRule:ClearAllPoints()
        footerRule:SetPoint("BOTTOMLEFT", 17, footerHeight)
        footerRule:SetPoint("BOTTOMRIGHT", -17, footerHeight)
    end
    if showFocusJump then
        focusJumpHint:SetText(ControlPrompt("PADRTRIGGER", "RT", "Jump to focused quest"))
    end
    if followUps then
        navigation:SetText("After " .. followUps.source)
        local controls = {}
        if #followUps.quests > 1 then
            controls[#controls + 1] = ControlPrompt("DIRPADVERTICAL", "↑↓", "Browse chain")
        end
        controls[#controls + 1] = ControlPrompt("PAD1", "A", "Details")
        local back = followUps.backButton
        controls[#controls + 1] = ControlPrompt(back, back == "PADDLEFT" and "←" or "→", "")
            .. ControlPrompt("PAD2", "B", "Back")
        actions:SetText(table.concat(controls, "    "))
        return
    end

    local controls = {}
    if #entries > 1 then
        controls[#controls + 1] = ControlPrompt("DIRPADVERTICAL", "↑↓", "Select")
    end
    controls[#controls + 1] = hidden and ControlPrompt("PADDRIGHT", "→", "Tracked quests")
        or ControlPrompt("PADDLEFT", "←", "Hidden quests")
    local expander = GetExpansionButton(entry)
    local expandLabel = expander and (expander.mode == 1 and "Collapse" or "Expand")
    if entry and entry.id then
        if #addon.GetFollowUps(entry.id) > 0 then
            controls[#controls + 1] = hidden and ControlPrompt("PADDLEFT", "←", "Follow-ups")
                or ControlPrompt("PADDRIGHT", "→", "Follow-ups")
        end
        if trackerMenu.GetMenuForQuest and data.ContainsQuest(entry.id) then
            controls[#controls + 1] = ControlPrompt("PADRSHOULDER", "RB", "Actions")
        end
    elseif entry and entry.zone and addon.GetDungeonCatalogue then
        controls[#controls + 1] = ControlPrompt("PAD3", "X", "Show Dungeon Quests")
    end
    navigation:SetText(table.concat(controls, "    "))

    controls = {}
    if entry and entry.id then
        controls[#controls + 1] = ControlPrompt("PAD1", "A", "Details")
    end
    local focusTarget, focusLabel = GetFocusTarget(entry)
    if focusTarget then
        controls[#controls + 1] = ControlPrompt("PAD3", "X", focusLabel)
    end
    if expandLabel then
        controls[#controls + 1] = ControlPrompt("PADLSHOULDER", "LB", expandLabel)
    end
    if entry and entry.zone then
        controls[#controls + 1] = ControlPrompt("PAD4", "Y", "Sort")
    elseif CanChangePreviewVisibility(entry) then
        controls[#controls + 1] = ControlPrompt("PAD4", "Y", hidden and "Show quest" or "Hide quest")
    end
    controls[#controls + 1] = ControlPrompt("PAD2", "B", "Close")
    actions:SetText(table.concat(controls, "   "))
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

    local frame = Questie_BaseFrame or WorldMapFrame or UIParent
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
        Settings().trackerPanelPosition = {
            x = math.max(0, math.min(1, (left * scale - rootLeft) / width)),
            y = math.max(0, math.min(1, (rootTop - top * scale) / height)),
        }
        AnchorTrackerPanel()
    end
end

dragHeader:SetScript("OnDragStart", function()
    dragging = true
    panel:StartMoving()
end)
dragHeader:SetScript("OnDragStop", FinishDrag)

local function QuestMapDestination(id)
    if not id then return end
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

local function HasWowheadDialog()
    return questiePopup.Show and questiePopup.Dialogs and questiePopup.Dialogs.QUESTIE_WOWHEAD_URL
end

local function CanOpenDetailsActions(id)
    return id and (HasWowheadDialog() or (trackerMenu.GetMenuForQuest and mapEligibility.GetCapabilities
        and data.ContainsQuest(id) and data.GetQuest(id)))
end

local function DetailsHint(action, inspecting, destination, canScroll, hasChoices)
    if inspecting then
        local controls = {}
        if hasChoices then controls[#controls + 1] = ControlPrompt("DIRPADHORIZONTAL", "←→", "Rewards") end
        if canScroll then controls[#controls + 1] = ControlPrompt("DIRPADVERTICAL", "↑↓", "Scroll") end
        controls[#controls + 1] = ControlPrompt("PAD2", "B", "Back to quest")
        return "", table.concat(controls, "    ")
    end
    if details.dungeons then
        local navigation = ControlPrompt("DIRPADVERTICAL", "↑↓", "Select dungeon")
            .. "    " .. ControlPrompt("DIRPADHORIZONTAL", "←→", "Page")
        local actions = ControlPrompt("PAD1", "A", "Open dungeon") .. "    " .. ControlPrompt("PAD4", "Y", "My level")
            .. "    " .. ControlPrompt("PAD2", "B", "Back")
        return navigation, actions
    end
    if details.chain then
        local row = details.focused
        local controls = {}
        if row and row.quest then
            if details:CanExpandQuest(row) then
                local expanded = details.expandedQuest == row.quest.id
                controls[#controls + 1] = ControlPrompt("PAD1", "A", expanded and "Collapse chain" or "Expand chain")
                controls[#controls + 1] = ControlPrompt("PAD4", "Y", "Details")
            else
                controls[#controls + 1] = ControlPrompt("PAD1", "A", "Open quest")
            end
            if QuestMapDestination(row.quest.id) then
                controls[#controls + 1] = ControlPrompt("PAD3", "X", "Show on Map")
            end
        end
        controls[#controls + 1] = ControlPrompt("PAD2", "B", "Back")
        return ControlPrompt("DIRPADVERTICAL", "↑↓", "Select step"), table.concat(controls, "    ")
    end
    local navigation, actions = {}, {}
    if canScroll and hasChoices then
        navigation[#navigation + 1] = ControlPrompt("DIRPADVERTICAL", "↑↓", "Scroll / select")
        navigation[#navigation + 1] = ControlPrompt("DIRPADHORIZONTAL", "←→", "Jump")
    elseif canScroll then
        navigation[#navigation + 1] = ControlPrompt("DIRPADVERTICAL", "↑↓", "Scroll")
    elseif hasChoices then
        navigation[#navigation + 1] = ControlPrompt("DIRPADVERTICAL", "↑↓", "Select")
    end
    if CanOpenDetailsActions(details.questId) then
        navigation[#navigation + 1] = ControlPrompt("PADRSHOULDER", "RB", "Actions")
    end
    if details:GetQuestChain() then
        navigation[#navigation + 1] = ControlPrompt("PADLTRIGGER", "LT", "Show Quest Chain")
    end
    if action then
        actions[#actions + 1] = ControlPrompt("PAD1", "A", action)
    end
    if QuestMapDestination(details.questId) then
        actions[#actions + 1] = ControlPrompt("PAD3", "X", "Show on Map")
    end
    if destination then
        actions[#actions + 1] = ControlPrompt("PAD4", "Y", destination)
    end
    actions[#actions + 1] = ControlPrompt("PAD2", "B", "Back")
    return table.concat(navigation, "    "), table.concat(actions, "    ")
end

local function OpenDetails(entry, state)
    if entry and (entry.id or state and state.dungeons) then
        FinishDrag()
        details:Open(entry.id, entry.text, panel, IsOnLeft(panel), DetailsHint, state)
    end
end

local function OpenDungeonCatalogue()
    if not addon.GetDungeonCatalogue then return end
    local dungeons = addon.GetDungeonCatalogue()
    local first = dungeons[1]
    if not first then return end
    OpenDetails({text = "Dungeon Quests"}, {dungeons = dungeons, focus = "dungeon:" .. first.id, scroll = 0})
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
        selection:SetText(("%d / %d    %s"):format(followUps.position, #followUps.quests, quest.text))
        RenderPreview(quest)
    elseif not entry then
        selection:SetText(hidden and "No hidden quests" or "Press D-pad Left to find hidden quests")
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
            RefreshLegend(entries[index])
            if details:IsShown() then
                details:UpdateKeyHint()
            end
        end
    end)
end

local function Refresh(preferredKey)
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
        if entry.key == key then
            index = i
            break
        end
    end
    Render()
end

local function RefreshAfterLayout()
    if panel:IsShown() and not pendingRefresh then
        pendingRefresh = true
        C_Timer.After(0, function()
            pendingRefresh = false
            if panel:IsShown() then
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

local function ChangeFocus(entry)
    local quest = GetFocusTarget(entry)
    if not quest then return end
    local actions = {}
    trackerMenu.addFocusUnfocusOption(actions, quest)
    actions[1].func()
    RefreshAfterLayout()
end

local progressSnapshots = {}
local pendingAutoFocus, autoFocusScheduled
local canAutoFocus = questCache and questCache.CheckForChanges and questCache.questLog_DO_NOT_MODIFY
    and utils.FocusQuest and questieQuest and questieQuest.ToggleQuestNotes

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
    if details:IsShown() then
        if details.chain then
            local row = details.focused
            return row and row.quest and row.quest.id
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

local function CenterOpenedMap(request)
    -- Let Blizzard open the map and OpenMap finish restoring its view before starting the glide.
    C_Timer.After(0, function()
        if mapCenterRequest ~= request then return end
        mapCenterRequest = nil
        local api = request.api
        if not (api.IsStitched() and WorldMapFrame and WorldMapFrame:IsShown())
            or InCombatLockdown() then return end
        local x, y = GetMapPoint(request)
        if not x then return end
        local u, v = api.WorldFromMap(request.mapId, x, y)
        if u and v and api.ShowWorld(u, v) and addon.FollowCenteredQuestPin then
            addon.FollowCenteredQuestPin(request.id, api, u, v)
        end
    end)
end

function QuestieControllerDetails_ShowQuestOnMap()
    if InCombatLockdown() or not panel:IsShown() then return end
    local id = SelectedQuestID()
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
        if not (C_Map and C_Map.OpenWorldMap) then CenterOpenedMap(request) end
        C_Timer.After(1, function()
            if mapCenterRequest == request then mapCenterRequest = nil end
        end)
    end

    CancelResume()
    if WorldMapFrame and details:IsShown() and not details.inspectedKey and not closeMapDetails then
        local entry = entries[index]
        local state = {
            hidden = hidden, index = index, key = entry and entry.key, followUps = followUps,
            previewSelections = previewSelections, details = details:GetNavigationState(),
        }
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
    CancelResume()
    mapReturn = nil
    mapCenterRequest = nil
    if addon.CancelCenteredQuestPin then addon.CancelCenteredQuestPin() end
    panel:Hide()
end

local function CloseForCombat()
    resumeTimer = nil
    mapReturn = nil
    mapCenterRequest = nil
    if addon.CancelCenteredQuestPin then addon.CancelCenteredQuestPin() end
    if panel:IsShown() then
        local settings = QuestieControllerDetailsSettings
        local entry = entries[index]
        resumeState = not closeMapDetails and type(settings) == "table" and settings.resumeAfterCombat == true
            and {hidden = hidden, index = index, key = entry and entry.key} or nil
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
            text = "Wowhead URL",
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
    local _, mappedQuest = QuestMapDestination(quest.Id)
    local function Add(builder, subject, leaveTracker, label)
        trackerMenu[builder](options, subject)
        local option = options[#options]
        option.leaveTracker = leaveTracker
        if label then option.text = label end
    end

    if mappedQuest and TomTom and TomTom.AddWaypoint then
        Add("addTomTomOptionForQuest", quest)
    end
    if mappedQuest then
        if capabilities.canShowFinisher then
            Add("addShowFinisherOnMapOption", original, true, "Show Turn-in on Map")
        elseif next(capabilities.objectives) then
            Add("addShowQuestObjectivesOnMapOption", original, true, "Show Questie Objectives on Map")
        end
    end
    if original and (capabilities.canFocusQuest or original.HideIcons) then
        Add("addShowHideQuestsOption", original)
    end
    if not IsNativeGamepadUI() then
        Add("addShowInQuestLogOption", quest, true)
    end
    options[#options + 1] = {
        text = "Link Quest to Chat",
        leaveTracker = true,
        func = function() LinkQuestToChat(quest) end,
    }
    if C_ChatInfo and C_ChatInfo.SendChatMessage then
        local function AddSendAction(channel, text)
            options[#options + 1] = {
                text = text,
                leaveTracker = true,
                func = function()
                    if channel == "SAY" or channel == GroupChatDestination() then
                        C_ChatInfo.SendChatMessage(data.GetQuestLink(quest), channel)
                    end
                end,
            }
        end
        local channel, label = GroupChatDestination()
        if channel then AddSendAction(channel, "Send Quest to " .. label) end
        AddSendAction("SAY", "Send Quest in /say")
    end
    AddWowheadAction(options, quest.Id)
    options[#options + 1] = {
        text = tracker.IsTrackedByQuestie(quest.Id) and "Hide Quest" or "Show Quest",
        func = function() ChangeVisibility(quest.Id) end,
    }
    Add("addAbandonedQuest", quest, true)
    return options
end

local function ActivateQuestAction(index)
    if InCombatLockdown() or not (questActions and questActions:IsShown()) then return end
    local action = questActions.options[index]
    local id = questActions.questId
    if not (action and (action.allowOutsideLog or data.ContainsQuest(id))) then
        CloseQuestActions()
        return
    elseif action.leaveTracker then
        CancelResume()
        panel:Hide()
    else
        CloseQuestActions()
    end
    action.func()
end

local function SelectQuestAction(index)
    questActions.index = (index - 1) % #questActions.options + 1
    for i = 1, #questActions.options do
        local row = questActions.rows[i]
        local selected = i == questActions.index
        row.selected:SetShown(selected)
        row.selectionEdge:SetShown(selected)
    end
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
    if #options == 0 then return end
    FinishDrag()
    if not questActions then
        questActions = CreateFrame("Frame", nil, panel, "BackdropTemplate")
        questActions:SetPoint("TOPLEFT", panel, "TOPLEFT")
        questActions:SetFrameStrata("DIALOG")
        questActions:SetClampedToScreen(true)
        questActions:EnableMouse(true)
        addon.StyleQuestPanel(questActions, 55, 40)
        addon.CreateQuestPanelCloseButton(questActions, CloseQuestActions)
        local heading = questActions:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
        heading:SetPoint("TOP", 0, -12)
        heading:SetText("Quest actions")
        questActions.nameText = questActions:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        questActions.nameText:SetPoint("TOP", heading, "BOTTOM", 0, -6)
        questActions.nameText:SetWidth(panelWidth - 48)
        questActions.nameText:SetMaxLines(1)
        questActions.hint = questActions:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        questActions.hint:SetPoint("BOTTOM", 0, 9)
        questActions.rows = {}
    end
    questActions.questId = entry.id
    questActions.fromMap = fromMap
    questActions.options = options
    questActions.nameText:SetText(entry.text)
    questActions.hint:SetText(table.concat({
        ControlPrompt("DIRPADVERTICAL", "↑↓", "Select"),
        ControlPrompt("PAD1", "A", "Confirm"),
        ControlPrompt("PAD2", "B", "Back"),
    }, "    "))
    for i, action in ipairs(questActions.options) do
        local row = questActions.rows[i]
        if not row then
            row = CreateFrame("Button", nil, questActions)
            row:SetPoint("TOPLEFT", 17, -58 - (i - 1) * 31)
            row:SetSize(panelWidth - 34, 27)
            row.selected = row:CreateTexture(nil, "BACKGROUND")
            row.selected:SetAllPoints()
            row.selected:SetColorTexture(0.30, 0.19, 0.07, 1)
            row.selectionEdge = row:CreateTexture(nil, "BORDER")
            row.selectionEdge:SetPoint("TOPLEFT")
            row.selectionEdge:SetPoint("BOTTOMLEFT")
            row.selectionEdge:SetWidth(3)
            row.selectionEdge:SetColorTexture(1, 0.78, 0.31, 1)
            row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            row.label:SetPoint("LEFT", 12, 0)
            row:SetScript("OnClick", function() ActivateQuestAction(i) end)
            questActions.rows[i] = row
        end
        row.label:SetText(action.text)
        row:Show()
    end
    for i = #questActions.options + 1, #questActions.rows do
        questActions.rows[i]:Hide()
    end
    questActions:SetSize(panelWidth, 98 + #questActions.options * 31)
    SelectQuestAction(1)
    if fromDetails then details:Suspend() end
    chrome:Hide()
    questActions:Show()
    return true
end

local function OpenDetailsActions()
    if details.inspectedKey then return end
    OpenQuestActions({id = details.questId, text = details.questName}, true)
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

panel:SetScript("OnGamePadButtonDown", function(self, button)
    if InCombatLockdown() then
        CloseForCombat()
        return true
    end
    if button ~= "PADRTRIGGER" then pendingFocusJump = nil end
    self:SetPropagateKeyboardInput(false)
    if IsGameMenuInput(button) then
        StopDetailScroll()
        menuKey = button
    elseif menuKey or showOnMapKey then
        return false
    elseif questActions and questActions:IsShown() then
        if button == "PADDUP" or button == "PADDDOWN" then
            SelectQuestAction(questActions.index + (button == "PADDUP" and -1 or 1))
        elseif button == "PAD1" or button == "PAD2" then
            questActions.pressed = button
        end
    elseif IsShowOnMapInput(button) or (button == "PAD3" and details:IsShown() and not details.inspectedKey
        and QuestMapDestination(SelectedQuestID())) then
        StopDetailScroll()
        showOnMapKey = button
    elseif button == "PAD2" then
        StopDetailScroll()
        closeOnRelease = true
    elseif details:IsShown() then
        if (details.chain or details.dungeons) and (button == "PADDUP" or button == "PADDDOWN") then
            details:MoveSelection(button == "PADDUP" and -1 or 1)
        elseif button == "PADDUP" or button == "PADDDOWN" then
            StartDetailScroll(button)
        else
            StopDetailScroll()
            if button == "PAD1" then
                details:Activate()
            elseif button == "PADLTRIGGER" then
                details:OpenQuestChain()
            elseif button == "PADRSHOULDER" and not (details.chain or details.dungeons) then
                OpenDetailsActions()
            elseif button == "PAD4" then
                if details.dungeons then
                    details:JumpToDungeonForLevel()
                elseif details:CanExpandQuest(details.focused) then
                    details:Activate(true)
                else
                    details:ToggleQuestText()
                end
            elseif button == "PADDLEFT" or button == "PADDRIGHT" then
                local direction = button == "PADDLEFT" and -1 or 1
                if details.dungeons then
                    details:MoveDungeonPage(direction)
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
        else
            ChangeFocus(entry)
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

panel:SetScript("OnGamePadButtonUp", function(self, button)
    if button == detailScrollKey then StopDetailScroll() end
    if InCombatLockdown() then
        CloseForCombat()
        return true
    end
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
    elseif not menuKey and not showOnMapKey and button == "PAD2" and closeOnRelease then
        closeOnRelease = false
        if details:IsShown() then
            details:Back()
        elseif followUps then
            CloseFollowUps()
        else
            self:Hide()
        end
    end
    return false
end)

panel:SetScript("OnKeyDown", function(self, key)
    if InCombatLockdown() then
        CloseForCombat()
        return true
    end
    if IsGameMenuInput(key) then
        menuKey = key
        self:SetPropagateKeyboardInput(false)
        return false
    elseif not menuKey and not (questActions and questActions:IsShown()) and IsShowOnMapInput(key) then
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
    details:Close()
    CloseQuestActions()
    closeOnRelease, menuKey, showOnMapKey, followUps = false, nil, nil, nil
    pendingFocusJump = nil
    previewId, previewRequest = nil, nil
    if closeMapDetails then
        local callback = closeMapDetails
        closeMapDetails = nil
        callback()
    end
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

local function ShowControllerPanel(map)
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

function addon.OpenWorldMapQuestDetails(id, name, onClose, fromPin, actions)
    if InCombatLockdown() or panel:IsShown() or not (id and WorldMapFrame and WorldMapFrame:IsShown()) then return end
    if not fromPin and not (data.ContainsQuest and data.ContainsQuest(id)) then return end
    if actions and not CanOpenDetailsActions(id) then return end
    if (issecretvalue and issecretvalue(name)) or type(name) ~= "string" or name == "" then
        local quest = data.GetQuest and data.GetQuest(id)
        name = (quest and quest.name)
            or (C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id))
        if (issecretvalue and issecretvalue(name)) or type(name) ~= "string" or name == "" then return end
    end
    CancelResume()
    mapReturn = nil
    closeMapDetails = onClose
    ShowControllerPanel(WorldMapFrame)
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
    if closeMapDetails and panel:IsShown() and not details.suspended then panel:Hide() end
end)

local function OpenTracker(state)
    if InCombatLockdown() or not tracker.started or not Questie_BaseFrame
        or not (Questie.db and Questie.db.profile.trackerEnabled) then
        if not state then print("Questie Controller Details: Enable the Questie tracker and open its controls out of combat.") end
    elseif not (lines.GetLine and data.GetQuest and data.ContainsQuest and data.GetColoredQuestName
        and tracker.IsTrackedByQuestie and utils.GetSortedQuestIds) then
        if not state then print("Questie Controller Details: Tracker controls require a compatible Questie version.") end
    else
        entries, index, hidden = {}, state and state.index or 1, state and state.hidden or false
        previewSelections = state and state.previewSelections or {}
        followUps = state and state.followUps
        tracker:Expand()
        ShowControllerPanel()
        Refresh(state and state.key)
        if state and state.details then
            local saved = state.details
            OpenDetails({id = saved.id, text = saved.name}, saved)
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
        CenterOpenedMap(mapCenterRequest)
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
    CancelResume()
    mapReturn = nil
    if panel:IsShown() then panel:Hide() else OpenTracker() end
end

SLASH_QUESTIECONTROLLERTRACKER1 = "/qct"
SlashCmdList.QUESTIECONTROLLERTRACKER = function(message)
    local command = message:match("^%s*(%S+)%s*$")
    if command == "autofocus" then
        if not canAutoFocus then
            print("Questie Controller Details: Auto-focus on progress requires a compatible Questie version.")
            return
        end
        local settings = Settings()
        settings.autoFocusOnProgress = not settings.autoFocusOnProgress
        pendingAutoFocus = nil
        if settings.autoFocusOnProgress then
            ScanQuestProgress(true)
        else
            progressSnapshots = {}
        end
        print("Questie Controller Details: Auto-focus on progress " .. (settings.autoFocusOnProgress and "enabled." or "disabled."))
        return
    end
    if command ~= "resume" and command ~= "position" then
        QuestieControllerDetails_ToggleTracker()
        return
    end
    local settings = Settings()
    if command == "resume" then
        settings.resumeAfterCombat = not settings.resumeAfterCombat
        if not settings.resumeAfterCombat then CancelResume() end
        print("Questie Controller Details: Reopen 3 seconds after combat " .. (settings.resumeAfterCombat and "enabled." or "disabled."))
    else
        FinishDrag()
        settings.trackerPanelPosition = nil
        settings.trackerPanelBelow = not settings.trackerPanelBelow
        if panel:IsShown() then
            AnchorTrackerPanel()
        end
        print("Questie Controller Details: Panel " .. (settings.trackerPanelBelow and "below" or "beside") .. " the tracker.")
    end
end
