local addonName, addon = ...
local trackerData = QuestieLoader:ImportModule("TrackerData")
local distanceUtils = QuestieLoader:ImportModule("DistanceUtils")
local questieTracker = QuestieLoader:ImportModule("QuestieTracker")
local colors = addon.JournalColors
local questLog = C_QuestLog
local field = {}
addon.FieldTracker = field
local questSnapshot
local cachedQuestStates, trackedChains, trackedAttunements
local collapsed = {["field:chains"] = true, ["field:attunements"] = true}
local showCompleted = {}
local stepObjectivesShown = {}
local rows, entries, rowsByKey = {}, {}, {}
local selectedRowKey, isDragging, refreshQueued, runText, lastRender
local appearanceOutline

function addon.GetTrackerQuestSnapshot()
    if not questSnapshot then questSnapshot = trackerData.Refresh() end
    return questSnapshot
end

function field:InvalidateChains()
    trackedChains = nil
end

local positions = {"TOPRIGHT", "TOPLEFT", "BOTTOMLEFT", "BOTTOMRIGHT"}
local positionNames = {TOPRIGHT = "Top right", TOPLEFT = "Top left", BOTTOMLEFT = "Bottom left", BOTTOMRIGHT = "Bottom right"}
local defaults = {width = 375, height = 470, font = 14, backgroundOpacity = 96, position = "TOPRIGHT", sort = "byZone"}
local cornerMargin = 8
local offsetStep = 8
local numericSettings = {width = {220, 550, 15}, height = {200, 720, 20}, font = {12, 22, 1}, backgroundOpacity = {0, 100, 5}}

local function HasTrackerAtlas(atlas)
    return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
end

local function TrackerIcon(atlas, size, fallback)
    if HasTrackerAtlas(atlas) then return ("|A:%s:%d:%d|a"):format(atlas, size, size) end
    return fallback
end

local primaryHeaderAtlas = "ui-questtracker-primary-objective-header"
local sectionHeaderAtlas = "UI-QuestTracker-Secondary-Objective-Header"
local expandIcon = TrackerIcon("ui-questtrackerbutton-secondary-expand", 15, "+ ") .. " "
local collapseIcon = TrackerIcon("ui-questtrackerbutton-secondary-collapse", 15, "− ") .. " "
local pendingObjectiveIcon = TrackerIcon("ui-questtracker-objective-nub", 12, "•")
local completedObjectiveIcon = TrackerIcon("ui-questtracker-tracker-check", 12, addon.QuestStatusIconMarkup("completed"))

local function AnchorCorner(layout)
    return positionNames[layout.position] and layout.position or defaults.position
end

local function GetLayoutSettings()
    if type(QuestieControllerDetailsSettings) ~= "table" then QuestieControllerDetailsSettings = {} end
    local settings = QuestieControllerDetailsSettings
    if type(settings.fieldTrackerLayout) ~= "table" then settings.fieldTrackerLayout = {} end
    local layout = settings.fieldTrackerLayout
    local savedLeftFraction, savedBottomFraction = layout.x, layout.y
    if type(savedLeftFraction) == "number" and type(savedBottomFraction) == "number"
        and savedLeftFraction >= 0 and savedLeftFraction <= 1 and savedBottomFraction >= 0 and savedBottomFraction <= 1 then
        local width, height = UIParent:GetSize()
        if width > 0 and height > 0 then
            local point = AnchorCorner(layout)
            layout.offsetX = (point:find("LEFT") and savedLeftFraction or 1 - savedLeftFraction) * width
            layout.offsetY = (point:find("TOP") and 1 - savedBottomFraction or savedBottomFraction) * height
            layout.x, layout.y = nil, nil
        end
    end
    return layout
end

function field:IsAvailable()
    return not not (Questie.IsForever and questLog and questLog.GetQuestWatchType and questLog.AddQuestWatch and questLog.RemoveQuestWatch
        and trackerData.Refresh and trackerData.GetColoredQuestName and trackerData.GetQuest and trackerData.ContainsQuest)
end

local function GetNumericLayoutSetting(key)
    local value = GetLayoutSettings()[key]
    local bounds = numericSettings[key]
    if type(value) ~= "number" then return defaults[key] end
    return math.max(bounds[1], math.min(bounds[2], math.floor(value + 0.5)))
end

local function TrackerDimensions()
    return math.max(1, math.min(GetNumericLayoutSetting("width"), UIParent:GetWidth() - 24)),
        math.max(1, math.min(GetNumericLayoutSetting("height"), UIParent:GetHeight() - 24))
end

local frame = CreateFrame("Frame", "QuestieFieldJournalTracker", UIParent, "BackdropTemplate")
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:SetFrameStrata("LOW")
frame:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 14, insets = {left = 3, right = 3, top = 3, bottom = 3},
})
frame:Hide()
local scroll = CreateFrame("ScrollFrame", nil, frame)
scroll:EnableMouseWheel(true)
local content = CreateFrame("Frame", nil, scroll)
scroll:SetScrollChild(content)

local function LayoutAppearanceOutline()
    if not (appearanceOutline and appearanceOutline:IsShown()) then return end
    local point = AnchorCorner(GetLayoutSettings())
    local width, height = TrackerDimensions()
    if appearanceOutline:GetWidth() ~= width or appearanceOutline:GetHeight() ~= height then
        appearanceOutline:SetSize(width, height)
    end
    if appearanceOutline:GetPoint() ~= point then
        appearanceOutline:ClearAllPoints()
        appearanceOutline:SetPoint(point, frame, point)
    end
end

function field:SetAppearanceOutlineShown(shown)
    if shown and not appearanceOutline then
        local outline = CreateFrame("Frame", nil, frame)
        outline:SetClampedToScreen(true)
        outline:SetFrameStrata("MEDIUM")
        outline:EnableMouse(false)
        local kit = "editmode-actionbar-selected"
        if NineSliceUtil and NineSliceUtil.ApplyLayout and C_Texture and C_Texture.GetAtlasInfo
            and C_Texture.GetAtlasInfo(kit .. "-NineSlice-Corner") then
            NineSliceUtil.ApplyLayout(outline, {
                TopLeftCorner = {atlas = "%s-NineSlice-Corner", mirrorLayout = true},
                TopRightCorner = {atlas = "%s-NineSlice-Corner", mirrorLayout = true},
                BottomLeftCorner = {atlas = "%s-NineSlice-Corner", mirrorLayout = true},
                BottomRightCorner = {atlas = "%s-NineSlice-Corner", mirrorLayout = true},
                TopEdge = {atlas = "_%s-NineSlice-EdgeTop"},
                BottomEdge = {atlas = "_%s-NineSlice-EdgeBottom"},
                LeftEdge = {atlas = "!%s-NineSlice-EdgeLeft"},
                RightEdge = {atlas = "!%s-NineSlice-EdgeRight"},
            }, kit)
        else
            for _, side in ipairs({"TOP", "BOTTOM", "LEFT", "RIGHT"}) do
                local edge = outline:CreateTexture(nil, "OVERLAY")
                edge:SetColorTexture(unpack(colors.heading))
                if side == "TOP" or side == "BOTTOM" then
                    edge:SetPoint(side .. "LEFT")
                    edge:SetPoint(side .. "RIGHT")
                    edge:SetHeight(2)
                else
                    edge:SetPoint("TOP" .. side)
                    edge:SetPoint("BOTTOM" .. side)
                    edge:SetWidth(2)
                end
                addon.SnapJournalTexture(edge)
            end
        end
        appearanceOutline = outline
    end
    if appearanceOutline then
        appearanceOutline:SetShown(shown)
        LayoutAppearanceOutline()
    end
end

function field:GetAnchor()
    if frame:IsShown() then return frame end
end

function field:GetSort()
    return GetLayoutSettings().sort or defaults.sort
end

function field:SetSort(sort)
    GetLayoutSettings().sort = sort
end

function field:IsWatched(id)
    if not self:IsAvailable() then return false end
    local scoped = addon.GetFieldDungeonQuestVisibility and addon.GetFieldDungeonQuestVisibility(id)
    if scoped ~= nil then return scoped end
    local watch = questLog.GetQuestWatchType(id)
    return not (issecretvalue and issecretvalue(watch)) and watch ~= nil
end

function field:ToggleWatch(id)
    if InCombatLockdown() or not self:IsAvailable() then return end
    local desired = not self:IsWatched(id)
    if not (addon.SetFieldDungeonQuestVisibility and addon.SetFieldDungeonQuestVisibility(id, desired)) then
        if desired then questLog.AddQuestWatch(id) else questLog.RemoveQuestWatch(id) end
    end
    self:QueueRefresh()
end

local function LimitOffset(key, value)
    local available
    if key == "offsetX" then available = UIParent:GetWidth() - frame:GetWidth()
    else available = UIParent:GetHeight() - frame:GetHeight() end
    return math.max(0, math.min(math.floor(available), math.floor(value + 0.5)))
end

local function ReadOffset(layout, key)
    local value = layout[key]
    return LimitOffset(key, type(value) == "number" and value or cornerMargin)
end

local function AnchorFrame()
    LayoutAppearanceOutline()
    if isDragging then return end
    local settings = GetLayoutSettings()
    local point = AnchorCorner(settings)
    local anchorOffsetX, anchorOffsetY = ReadOffset(settings, "offsetX"), ReadOffset(settings, "offsetY")
    anchorOffsetX, anchorOffsetY = point:find("LEFT") and anchorOffsetX or -anchorOffsetX,
        point:find("TOP") and -anchorOffsetY or anchorOffsetY
    local from, relative, to, oldX, oldY = frame:GetPoint()
    if from == point and relative == UIParent and to == point and oldX == anchorOffsetX and oldY == anchorOffsetY then return end
    frame:ClearAllPoints()
    frame:SetPoint(point, UIParent, point, anchorOffsetX, anchorOffsetY)
end

local function FinishDrag()
    if not isDragging then return end
    isDragging = nil
    frame:StopMovingOrSizing()
    local settings = GetLayoutSettings()
    local point = AnchorCorner(settings)
    local left, right, top, bottom = frame:GetLeft(), frame:GetRight(), frame:GetTop(), frame:GetBottom()
    if left and right and top and bottom then
        local anchorOffsetX = point:find("LEFT") and left - UIParent:GetLeft() or UIParent:GetRight() - right
        local anchorOffsetY = point:find("TOP") and UIParent:GetTop() - top or bottom - UIParent:GetBottom()
        settings.offsetX = LimitOffset("offsetX", anchorOffsetX)
        settings.offsetY = LimitOffset("offsetY", anchorOffsetY)
    end
    AnchorFrame()
    if field.OnPositionChanged then field.OnPositionChanged() end
end

function field:GetSetting(key)
    if numericSettings[key] then return GetNumericLayoutSetting(key) .. (key == "backgroundOpacity" and "%" or " px") end
    local settings = GetLayoutSettings()
    if key == "background" then return settings.background == true end
    if key == "border" then return settings.border ~= false end
    if key == "position" then return positionNames[AnchorCorner(settings)] end
    if key == "offsetX" or key == "offsetY" then return ReadOffset(settings, key) .. " px" end
end

function field:AdjustSetting(key, direction)
    local settings = GetLayoutSettings()
    local limits = numericSettings[key]
    if limits then
        settings[key] = math.max(limits[1], math.min(limits[2], GetNumericLayoutSetting(key) + limits[3] * direction))
        self:Refresh()
    elseif key == "position" then
        local index = 1
        local corner = AnchorCorner(settings)
        for i, point in ipairs(positions) do if point == corner then index = i break end end
        settings.position = positions[(index - 1 + direction) % #positions + 1]
        AnchorFrame()
    elseif key == "offsetX" or key == "offsetY" then
        settings[key] = LimitOffset(key, ReadOffset(settings, key) + offsetStep * direction)
        AnchorFrame()
    end
    if self.OnPositionChanged then self.OnPositionChanged() end
end

function field:ResetPosition()
    local settings = GetLayoutSettings()
    settings.x, settings.y, settings.position = nil, nil, nil
    settings.offsetX, settings.offsetY = nil, nil
    AnchorFrame()
end

function field:ToggleBackground()
    local settings = GetLayoutSettings()
    settings.background = not settings.background
    self:Refresh()
    return settings.background
end

function field:ToggleBorder()
    local settings = GetLayoutSettings()
    settings.border = settings.border == false
    self:Refresh()
    return settings.border
end

local function IsDisclosure(entry)
    return entry ~= nil and entry.expandable == true and not entry.id
end

local function OpenRowDetails(self)
    if not InCombatLockdown() and field.OnClickRow then field.OnClickRow(self.entry) end
end

local hoverRed, hoverGreen, hoverBlue = 0xff, 0xc2, 0x33
local hoverTextCode = ("|c%%1%02x%02x%02x"):format(hoverRed, hoverGreen, hoverBlue)

local function UpdateHoverLabel(button)
    local text = button.labelText
    if not text then return end
    local red, green, blue = unpack(button.labelColor)
    if button.textHovered then
        red, green, blue = hoverRed / 255, hoverGreen / 255, hoverBlue / 255
        if button.entry and button.entry.id then
            -- Only tint the quest name. Questie's inline state keeps its own color.
            text = text:gsub("^|c(%x%x)%x%x%x%x%x%x", hoverTextCode, 1)
        else
            text = text:gsub("|c(%x%x)%x%x%x%x%x%x", hoverTextCode)
        end
    end
    button.hoverLabel:SetTextColor(red, green, blue)
    button.hoverLabel:SetText(text)
end

local function SetHoverLabel(button, text, color)
    button.labelText, button.labelColor = text, color
    UpdateHoverLabel(button)
end

local function ClearTextHover(button)
    if button.textHovered then
        button.textHovered = nil
        UpdateHoverLabel(button)
    end
end

local function HookTextHover(button, label)
    button.hoverLabel = label
    button:HookScript("OnEnter", function(self)
        self.textHovered = true
        UpdateHoverLabel(self)
    end)
    button:HookScript("OnLeave", ClearTextHover)
    button:HookScript("OnHide", ClearTextHover)
end

local function SetRowMouseEnabled(row, combat)
    local enabled = not combat or IsDisclosure(row.entry)
    row:EnableMouse(enabled)
    if not enabled then ClearTextHover(row) end
    for _, line in ipairs(row.chainSteps or {}) do
        line:EnableMouse(not combat)
        if combat then ClearTextHover(line) end
    end
end

local function NewRow(parent)
    local row = CreateFrame("Button", nil, parent)
    addon.CreateJournalSelection(row)
    row.title = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.title:SetJustifyH("LEFT")
    row.title:SetMaxLines(2)
    HookTextHover(row, row.title)
    row.body = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.body:SetJustifyH("LEFT")
    row.body:SetJustifyV("TOP")
    row.body:SetTextColor(unpack(colors.secondary))
    row:SetScript("OnClick", function(self, button)
        if self.entry and self.entry.id then
            if field.OnQuestClick then field.OnQuestClick(self.entry, button) end
        elseif IsDisclosure(self.entry) then
            if button == "LeftButton" then field:Toggle(self.entry) end
        else
            OpenRowDetails(self)
        end
    end)
    addon.HookJournalRowHover(row, function(self)
        if field.OnHoverRow then field.OnHoverRow(self.entry) end
    end)
    return row
end

local header = NewRow(frame)
header:SetPoint("TOPLEFT", 6, -4)
header:RegisterForDrag("LeftButton")
header:SetScript("OnDragStart", function()
    if not InCombatLockdown() then isDragging = true; frame:StartMoving() end
end)
header:SetScript("OnDragStop", FinishDrag)
frame:SetScript("OnHide", FinishDrag)

local function ScrollBy(value)
    scroll:SetVerticalScroll(math.max(0, math.min(scroll:GetVerticalScroll() + value, scroll:GetVerticalScrollRange())))
end
local function OnMouseWheel(_, delta)
    ScrollBy(-delta * 30)
end
scroll:SetScript("OnMouseWheel", OnMouseWheel)
header:EnableMouseWheel(true)
header:SetScript("OnMouseWheel", OnMouseWheel)

function field:Select(key, reveal)
    if key ~= selectedRowKey and selectedRowKey and rowsByKey[selectedRowKey] then
        addon.SetJournalSelected(rowsByKey[selectedRowKey], false)
    end
    selectedRowKey = key
    local row = key and rowsByKey[key]
    if row then
        addon.SetJournalSelected(row, true)
        if reveal and row ~= header then
            local top, bottom = row:GetTop(), row:GetBottom()
            local scrollTop, scrollBottom = scroll:GetTop(), scroll:GetBottom()
            if top and bottom and scrollTop and scrollBottom then
                if top > scrollTop then ScrollBy(scrollTop - top)
                elseif bottom < scrollBottom then ScrollBy(scrollBottom - bottom) end
            end
        end
    end
end

local function QuestZone(quest)
    return quest.zoneName or "Other quests"
end

local function GetQuestProgress(quest)
    if quest:IsComplete() == 1 or quest.isComplete then return 1 end
    local objectives, count = quest.Objectives or {}, 0
    for _, objective in ipairs(objectives) do
        if objective.Completed then count = count + 1
        elseif objective.Needed and objective.Needed > 0 and objective.Collected then
            count = count + math.min(1, math.max(0, objective.Collected / objective.Needed))
        end
    end
    return #objectives > 0 and count / #objectives or 0
end

local function BuildQuests(sort)
    local watched = {}
    for id, quest in pairs(addon.GetTrackerQuestSnapshot()) do
        if field:IsWatched(id) then
            local completion = quest:IsComplete()
            local ready = completion == 1 or quest.isComplete
            local entry = {
                id = id, key = id, name = quest.name,
                text = trackerData.GetColoredQuestName(quest, Questie.db.profile.trackerShowQuestLevel, true),
                level = quest.level, groupName = QuestZone(quest),
                isCollapsed = collapsed[id] == true, expandable = true,
                state = completion == -1 and "locked" or ready and "ready" or "active",
            }
            if sort == "byComplete" then entry.progress = GetQuestProgress(quest) end
            if sort == "byProximity" and distanceUtils.GetNearestSpawnForQuest then
                local _, _, _, range = distanceUtils.GetNearestSpawnForQuest(quest)
                entry.range = range or math.huge
            end
            watched[#watched + 1] = entry
        end
    end
    local function CompareQuests(firstQuest, secondQuest)
        if sort == "byZone" and firstQuest.groupName ~= secondQuest.groupName then
            return firstQuest.groupName < secondQuest.groupName
        end
        if sort == "byLevel" and firstQuest.level ~= secondQuest.level then
            return firstQuest.level < secondQuest.level
        end
        if sort == "byComplete" and firstQuest.progress ~= secondQuest.progress then
            return firstQuest.progress > secondQuest.progress
        end
        if sort == "byProximity" and firstQuest.range ~= secondQuest.range then
            return firstQuest.range < secondQuest.range
        end
        if firstQuest.name ~= secondQuest.name then
            return firstQuest.name < secondQuest.name
        end
        return firstQuest.id < secondQuest.id
    end
    table.sort(watched, CompareQuests)
    return watched
end

local function AddTrackerBranch(list, key, title, depth, count)
    local entry = {
        key = key, text = title, depth = depth, count = count, heading = true,
        expandable = true, isCollapsed = collapsed[key] == true,
    }
    list[#list + 1] = entry
    return entry
end

local function StepObjectiveKey(entry, step)
    return entry.key .. ":" .. step.id
end

local function SetChainRow(entry, chain)
    entry.heading, entry.chain = false, chain
    local group = chain.group
    if not group then
        if not entry.isCollapsed then entry.body = chain.status end
        return
    end
    entry.stepCount = group.stepCount
    entry.stepProgress = ("%d/%d"):format(chain.completed, entry.stepCount)
    entry.showCompleted = showCompleted[entry.key] == true
    entry.hasCompleted = chain.completed > 0
    if not entry.hasCompleted then
        for _, step in ipairs(group.prerequisites) do
            if step.state == "completed" then
                entry.hasCompleted = true
                break
            end
        end
    end
    if entry.isCollapsed then return end
    local function AddObjectives(step)
        local show = step.id and stepObjectivesShown[StepObjectiveKey(entry, step)]
        if show == false or (show ~= true and step ~= chain.current) then return end
        local text
        if step.id and (show or step.state == "active") then
            text = addon.GetChainTrackerObjectives(step.id, show)
        end
        if text then
            entry.stepObjectives = entry.stepObjectives or {}
            entry.stepObjectives[step] = text
        end
    end
    for _, step in ipairs(group.prerequisites) do AddObjectives(step) end
    AddObjectives(group)
end

local function AddChains(list)
    local states, changed = {}, trackedChains == nil
    for id, quest in pairs(addon.GetTrackerQuestSnapshot()) do
        local state = quest:IsComplete() or 0
        if quest.isComplete or (questLog.ReadyForTurnIn and questLog.ReadyForTurnIn(id)) then state = 1 end
        states[id] = state
        if not changed and cachedQuestStates[id] ~= state then changed = true end
    end
    if not changed then
        for id in pairs(cachedQuestStates) do
            if states[id] == nil then changed = true break end
        end
    end
    if changed then
        cachedQuestStates = states
        trackedChains, trackedAttunements = {}, {}
        for _, chain in ipairs(addon.GetTrackedChains(false)) do
            local target = chain.area == "onyxia" and trackedAttunements or trackedChains
            target[#target + 1] = chain
        end
    end

    local function Section(key, label, items)
        if #items == 0 then return end
        local section = AddTrackerBranch(list, key, label, 0, #items)
        if key == "field:attunements" then section.destination = "attunements" end
        if section.isCollapsed then return end
        for _, chain in ipairs(items) do
            local key = "field:chain:" .. chain.key
            if collapsed[key] == nil then collapsed[key] = chain.saved and chain.saved.collapsed == true or false end
            local entry = AddTrackerBranch(list, key, chain.label, 1)
            SetChainRow(entry, chain)
        end
    end
    Section("field:chains", "Tracked Chains", trackedChains)
    Section("field:attunements", "Raid Attunements", trackedAttunements)
end

local function AddWatchedQuestRows(list, sort)
    local watched = BuildQuests(sort)
    if #watched == 0 then return end
    local section = AddTrackerBranch(list, "field:quests", "Quests", 0, #watched)
    section.sortable, section.destination = true, "dungeon"
    if addon.GetDungeonTrackingScope then section.body = addon.GetDungeonTrackingScope() end
    if section.isCollapsed then return end
    local group
    for _, entry in ipairs(watched) do
        if sort == "byZone" and (not group or group.text ~= entry.groupName) then
            group = AddTrackerBranch(list, "field:zone:" .. entry.groupName, entry.groupName, 1)
            group.sortable, group.destination = true, "dungeon"
        end
        if not group or not group.isCollapsed then
            entry.depth = group and 2 or 1
            if not entry.isCollapsed then entry.objectives = addon.GetFieldQuestObjectives(entry.id) end
            list[#list + 1] = entry
        end
    end
end

local function AddDungeonRunRows(list)
    local run = addon.GetFieldDungeonRun and addon.GetFieldDungeonRun(not collapsed["field:run"])
    if not run then return end
    local section = AddTrackerBranch(list, "field:run", "Dungeon Run", 0, run.count)
    section.destination = "dungeon"
    if section.isCollapsed then return end
    list[#list + 1] = {key = "field:run:stats", text = run.name, body = run.stats, depth = 1, destination = "dungeon"}
    local hasRares
    for _, boss in ipairs(run.bosses) do
        if boss.rare and not hasRares then
            hasRares = true
            list[#list + 1] = {key = "field:run:rares", text = "Rares", heading = true, depth = 1}
        end
        list[#list + 1] = {
            key = "field:run:boss:" .. boss.key, text = boss.name, state = boss.state, depth = 1, compact = true,
        }
    end
end

local function BuildEntries()
    local list = {}
    local root = AddTrackerBranch(list, "field:all", "All objectives", 0)
    local sort = field:GetSort()
    if not root.isCollapsed then
        AddWatchedQuestRows(list, sort)
        AddChains(list)
        AddDungeonRunRows(list)
    end
    return list
end

function field:GetEntries()
    return entries
end

function field:Toggle(entry)
    if not (entry and entry.expandable) or (entry.id and InCombatLockdown()) then return end
    collapsed[entry.key] = not collapsed[entry.key]
    self:Refresh()
    if self.OnExpansionChanged then self.OnExpansionChanged(entry.key) end
end

function field:ToggleQuestObjectives(entry)
    if entry.step then
        stepObjectivesShown[StepObjectiveKey(entry, entry.step)] = not entry.objectivesShown
        self:Refresh()
    else
        self:Toggle(entry)
    end
end

function field:ToggleCompleted(entry)
    if not (entry and entry.hasCompleted) then return end
    showCompleted[entry.key] = not entry.showCompleted or nil
    if showCompleted[entry.key] then collapsed[entry.key] = false end
    self:Refresh()
    if self.OnExpansionChanged then self.OnExpansionChanged(entry.key) end
end

function field:RevealQuest(id)
    collapsed["field:all"], collapsed["field:quests"] = nil, nil
    local quest = trackerData.GetQuest(id)
    if quest then collapsed["field:zone:" .. QuestZone(quest)] = nil end
    self:Refresh()
end

function field:RevealAttunement(key)
    collapsed["field:all"] = false
    collapsed["field:attunements"] = false
    collapsed["field:chain:" .. key] = false
    self:Refresh()
end

local function DrawHeaderArt(row, shown, height)
    if shown and not row.headerArt then
        local art = row:CreateTexture(nil, "BACKGROUND", nil, 0)
        art:SetPoint("TOPLEFT")
        art:SetPoint("TOPRIGHT")
        local atlas = row == header and primaryHeaderAtlas or sectionHeaderAtlas
        if HasTrackerAtlas(atlas) then
            art:SetAtlas(atlas)
            art:SetVertexColor(1, 0.88, 0.73)
        else
            art:SetColorTexture(1, 1, 1)
            art:SetGradient("HORIZONTAL",
                CreateColor(0.32, 0.21, 0.11, 0.94), CreateColor(0.09, 0.06, 0.035, 0.55))
        end
        addon.SnapJournalTexture(art)
        row.headerArt = art
    end
    if row.headerArt then
        row.headerArt:SetShown(shown)
        if shown then row.headerArt:SetHeight(height) end
    end
end

local function DrawRowCount(row, entry, font, size, flags, top, maxWidth)
    if not row.progress then
        local button = CreateFrame("Button", nil, row)
        button:RegisterForClicks("LeftButtonUp")
        button:SetScript("OnClick", function(self)
            field:ToggleCompleted(self:GetParent().entry)
        end)
        button.label = button:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        button.label:SetAllPoints()
        button.label:SetJustifyH("RIGHT")
        button.label:SetJustifyV("TOP")
        button.label:SetWordWrap(false)
        button.label:SetMaxLines(1)
        HookTextHover(button, button.label)
        row.progress = button
    end
    local button = row.progress
    local label = button.label
    local icon = entry.hasCompleted and (entry.showCompleted and collapseIcon or expandIcon) or ""
    local text = entry.stepProgress and (entry.stepProgress .. " complete") or tostring(entry.count)
    label:SetFont(font, math.max(11, size - 2), flags)
    SetHoverLabel(button, icon .. text, colors.secondary)
    if label:GetUnboundedStringWidth() > maxWidth then
        SetHoverLabel(button, icon .. (text:match("^%d+/%d+") or text), colors.secondary)
    end
    local width = math.min(maxWidth, math.ceil(label:GetUnboundedStringWidth()) + 2)
    button:SetSize(width, math.max(size, math.ceil(label:GetStringHeight())))
    button:SetPoint("TOPRIGHT", row, "TOPRIGHT", -6, -top)
    button:EnableMouse(entry.hasCompleted == true)
    if not entry.hasCompleted then ClearTextHover(button) end
    button:Show()
    return width + 8
end

local function NewChainStep(row)
    local line = CreateFrame("Button", nil, row)
    line:SetScript("OnClick", function(self, button)
        if self.entry.id then
            if field.OnQuestClick then field.OnQuestClick(self.entry, button) end
        elseif button == "LeftButton" then
            OpenRowDetails(self:GetParent())
        end
    end)
    line.icon = line:CreateTexture(nil, "ARTWORK")
    line.icon:SetSize(16, 16)
    addon.SnapJournalTexture(line.icon)
    for _, key in ipairs({"number", "name", "status", "objectives"}) do
        local text = line:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        text:SetJustifyH(key == "number" and "RIGHT" or "LEFT")
        line[key] = text
    end
    line.number:SetWordWrap(false)
    line.status:SetTextColor(unpack(colors.secondary))
    line.objectives:SetTextColor(unpack(colors.secondary))
    HookTextHover(line, line.name)
    return line
end

local function DrawChainStep(line, step, number, status, objectives, width, font, size, flags, numberWidth)
    local nameLeft = 21 + numberWidth
    local textWidth = math.max(1, width - nameLeft)
    for _, text in ipairs({line.number, line.name, line.status, line.objectives}) do
        text:SetFont(font, size, flags)
    end
    addon.SetJournalIconTexture(line.icon, addon.GetJournalIcon(step.state or "available"))
    line.number:SetPoint("TOPLEFT", line, "TOPLEFT", 18, 0)
    line.number:SetWidth(numberWidth)
    line.number:SetText(number and (number .. ".") or "")
    local lineHeight = math.max(size, math.ceil(line.number:GetStringHeight()))
    line.icon:SetPoint("CENTER", line, "TOPLEFT", 8, -lineHeight / 2)
    line.number:SetTextColor(unpack(colors.muted))
    line.name:SetPoint("TOPLEFT", line, "TOPLEFT", nameLeft, 0)
    local titleColor = step.state == "completed" and colors.completed or colors.questTitle
    SetHoverLabel(line, step.optional and ("Optional · " .. step.name) or step.name, titleColor)
    line.name:SetWidth(textWidth)
    local lastLine = line.name
    local height = math.max(lineHeight, math.ceil(line.name:GetStringHeight()))
    line.status:SetShown(status ~= nil)
    if status then
        line.status:SetTextColor(unpack(colors[step.state] or colors.secondary))
        line.status:SetText(status)
        local nameWidth = math.ceil(line.name:GetUnboundedStringWidth()) + 1
        local statusWidth = math.ceil(line.status:GetUnboundedStringWidth()) + 1
        line.status:ClearAllPoints()
        if nameWidth + statusWidth + 8 <= textWidth then
            line.name:SetWidth(nameWidth)
            line.status:SetWidth(statusWidth)
            line.status:SetPoint("TOPLEFT", line.name, "TOPRIGHT", 8, 0)
        else
            line.status:SetPoint("TOPLEFT", line.name, "BOTTOMLEFT", 0, -2)
            line.status:SetWidth(textWidth)
            height = height + math.ceil(line.status:GetStringHeight()) + 2
            lastLine = line.status
        end
    end
    line.objectives:SetShown(objectives ~= nil)
    if objectives then
        line.objectives:ClearAllPoints()
        line.objectives:SetPoint("TOPLEFT", lastLine, "BOTTOMLEFT", 0, -2)
        line.objectives:SetWidth(textWidth)
        line.objectives:SetText(objectives)
        height = height + math.ceil(line.objectives:GetStringHeight()) + 2
    end
    line:SetSize(width, height)
    line:Show()
    return height
end

local function DrawChainSteps(row, entry, width, headingHeight, font, size, flags)
    local lines = row.chainSteps
    if not (entry.stepCount and not entry.isCollapsed) then
        for _, line in ipairs(lines or {}) do line:Hide() end
        return headingHeight
    end
    if not lines then
        lines = {NewChainStep(row)}
        row.chainSteps = lines
    end
    local group, current = entry.chain.group, entry.chain.current
    local inset = entry.depth * 11 + 12
    local numberLabel = lines[1].number
    numberLabel:SetFont(font, size, flags)
    local numberWidth = 0
    for number = 1, entry.stepCount do
        numberLabel:SetText(number .. ".")
        numberWidth = math.max(numberWidth, numberLabel:GetUnboundedStringWidth())
    end
    numberWidth = math.ceil(numberWidth) + 2
    local index, height = 0, headingHeight
    local function AddStep(step)
        if step.state == "completed" and not entry.showCompleted then return end
        index = index + 1
        local line = lines[index] or NewChainStep(row)
        lines[index] = line
        line:SetPoint("TOPLEFT", row, "TOPLEFT", inset, -height - 2)
        local isCurrent = step == current
        local status = isCurrent and step.status or nil
        local number = group.stepNumbers[step.id]
        local objectives = entry.stepObjectives and entry.stepObjectives[step]
        line.entry = {id = step.id, key = entry.key, text = step.name, step = step, chain = entry.chain,
            objectivesShown = objectives ~= nil}
        if step.id then
            line:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
        else
            line:RegisterForClicks("LeftButtonUp")
        end
        height = height + 2 + DrawChainStep(line, step, number, status,
            objectives, width - inset - 6, font, size, flags, numberWidth)
    end
    for _, step in ipairs(group.prerequisites) do AddStep(step) end
    AddStep(group)
    for i = index + 1, #lines do lines[i]:Hide() end
    return index > 0 and height + 2 or headingHeight
end

local function DrawQuestObjectives(row, objectives, inset, width, height, font, size, flags)
    local lines = row.objectiveLines
    if not lines then
        if not objectives then return height end
        lines = {}
        row.objectiveLines = lines
    end
    local iconColumnWidth = 18
    for i, objective in ipairs(objectives or {}) do
        local line = lines[i]
        if not line then
            local icon = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            icon:SetSize(17, 17)
            icon:SetJustifyH("CENTER")
            icon:SetJustifyV("MIDDLE")
            icon:SetWordWrap(false)
            local label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            label:SetJustifyH("LEFT")
            label:SetJustifyV("TOP")
            label:SetWordWrap(true)
            label:SetTextColor(unpack(colors.secondary))
            line = {icon = icon, label = label}
            lines[i] = line
        end
        local icon, label = line.icon, line.label
        local marker = objective.completed
        if marker ~= nil then
            icon:SetFont(font, 12, flags)
            icon:SetText(marker and completedObjectiveIcon or pendingObjectiveIcon)
            icon:SetPoint("CENTER", row, "TOPLEFT", inset + iconColumnWidth / 2, -height - size / 2)
        end
        icon:SetShown(marker ~= nil)
        label:SetFont(font, size, flags)
        label:SetPoint("TOPLEFT", row, "TOPLEFT", inset + iconColumnWidth, -height)
        label:SetWidth(math.max(1, width - iconColumnWidth))
        label:SetText(objective.text)
        label:Show()
        height = height + math.max(size, math.ceil(label:GetStringHeight())) + 2
    end
    for i = (objectives and #objectives or 0) + 1, #lines do
        lines[i].icon:Hide()
        lines[i].label:Hide()
    end
    return height
end

local whiteText = {1, 1, 1}
local function DrawRow(row, entry, width, size, focusId)
    if entry.id then
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    else
        row:RegisterForClicks("LeftButtonUp")
    end
    row.entry = entry
    row:SetWidth(width)
    local depth = entry.depth or 0
    local isBanner = entry.heading == true and depth == 0
    local inset = depth * 11 + (isBanner and 9 or 5)
    local padding = isBanner and 6 or entry.compact and 1 or 3
    local titleTop = padding + (row == header and 2 or 0)
    local font, _, flags = GameFontHighlight:GetFont()
    local reserve = 0
    if entry.stepProgress or entry.count ~= nil then
        reserve = DrawRowCount(row, entry, font, size, flags, titleTop,
            math.max(1, math.floor((width - inset - 6) / 2)))
    elseif row.progress then
        row.progress:Hide()
    end

    if entry.state then
        if not row.statusIcon then
            local icon = row:CreateTexture(nil, "ARTWORK")
            icon:SetSize(16, 16)
            addon.SnapJournalTexture(icon)
            row.statusIcon = icon
        end
        addon.SetJournalIconTexture(row.statusIcon, addon.GetJournalIcon(entry.state))
        row.statusIcon:SetPoint("CENTER", row, "TOPLEFT", inset + 8, -titleTop - size / 2)
        row.statusIcon:Show()
        inset = inset + 20
    elseif row.statusIcon then
        row.statusIcon:Hide()
    end
    local textWidth = math.max(20, width - inset - 6 - reserve)
    local title = entry.text
    if entry.expandable and not entry.state then
        title = (entry.isCollapsed and expandIcon or collapseIcon) .. title
    end
    row.title:SetFont(font, size, flags)
    row.title:SetWidth(textWidth)
    row.title:SetPoint("TOPLEFT", inset, -titleTop)
    local titleColor = entry.heading and colors.heading or (entry.id or entry.chain) and colors.questTitle or whiteText
    if entry.id and entry.id == focusId then
        titleColor = colors.active
        title = title:gsub("^|c%x%x%x%x%x%x%x%x", addon.JournalColorCodes.active, 1)
    end
    SetHoverLabel(row, title, titleColor)
    local height = math.ceil(row.title:GetStringHeight()) + (isBanner and padding * 2 or entry.compact and 2 or 7)
    local headingHeight = height
    DrawHeaderArt(row, isBanner, height)
    row.selectionFill:SetAlpha(isBanner and 0.65 or 1)
    local bodySize = math.max(11, size - 2)
    row.body:SetShown(entry.body ~= nil)
    if entry.body then
        local bodyInset = entry.state and 0 or 10
        row.body:SetFont(font, bodySize, flags)
        row.body:SetWidth(math.max(20, textWidth - bodyInset))
        row.body:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", bodyInset, isBanner and -padding - 2 or -2)
        row.body:SetText(entry.body)
        if entry.key == "field:run:stats" then
            runText = row.body
            row.body:SetMaxLines(2)
            height = height + math.max(math.ceil(row.body:GetStringHeight()), (size - 2) * 2) + 2
        else
            row.body:SetMaxLines(0)
            height = height + math.ceil(row.body:GetStringHeight()) + (isBanner and 5 or 2)
        end
    end
    height = DrawQuestObjectives(row, entry.objectives, inset, textWidth, height, font, bodySize, flags)
    height = DrawChainSteps(row, entry, width, height, font, bodySize, flags)
    row:SetHitRectInsets(0, 0, 0, entry.chain and height - headingHeight or 0)
    SetRowMouseEnabled(row, InCombatLockdown())
    row:SetHeight(height)
    row:Show()
    rowsByKey[entry.key] = row
    addon.SetJournalSelected(row, entry.key == selectedRowKey)
    return height
end

function field:UpdateRunStats(text)
    if runText and runText:GetText() ~= text then runText:SetText(text) end
end

function field:HasVisibleRunStats()
    if not (runText and runText:IsVisible()) then return end
    local top, bottom = runText:GetTop(), runText:GetBottom()
    local scrollTop, scrollBottom = scroll:GetTop(), scroll:GetBottom()
    return top and bottom and scrollTop and scrollBottom and top > scrollBottom and bottom < scrollTop
end

local suppressedTrackers = setmetatable({}, {__mode = "k"})

local function SuppressTracker(tracker)
    if not tracker then return end
    if not suppressedTrackers[tracker] then
        suppressedTrackers[tracker] = true
        tracker:HookScript("OnShow", function(self)
            if InCombatLockdown() then return end
            if self:GetAlpha() ~= 0 then self:SetAlpha(0) end
            C_Timer.After(0, function()
                if not InCombatLockdown() and self:IsShown() then self:Hide() end
            end)
        end)
    end
    -- Keep later shows invisible if the frame is shown again during combat.
    if tracker:GetAlpha() ~= 0 then tracker:SetAlpha(0) end
    if tracker:IsShown() then tracker:Hide() end
end

local function SuppressOtherTrackers()
    if InCombatLockdown() or not field:IsAvailable() then return end
    SuppressTracker(Questie_BaseFrame)
    SuppressTracker(ObjectiveTrackerFrame)
end

local visibleFields = {"key", "text", "depth", "count", "heading", "expandable", "isCollapsed", "state", "compact",
    "chain", "stepProgress", "hasCompleted", "showCompleted"}
local function SameObjectives(currentObjectives, previousObjectives)
    if currentObjectives == previousObjectives then return true end
    if not (currentObjectives and previousObjectives) or #currentObjectives ~= #previousObjectives then return false end
    for i, objective in ipairs(currentObjectives) do
        if objective.text ~= previousObjectives[i].text or objective.completed ~= previousObjectives[i].completed then return false end
    end
    return true
end

local function SameStepObjectives(currentObjectives, previousObjectives)
    if not (currentObjectives and previousObjectives) then return currentObjectives == previousObjectives end
    for step, text in pairs(currentObjectives) do
        if previousObjectives[step] ~= text then return false end
    end
    for step in pairs(previousObjectives) do
        if currentObjectives[step] == nil then return false end
    end
    return true
end

local function SameVisibleEntries(previous)
    if #previous ~= #entries then return false end
    for i, entry in ipairs(entries) do
        if entry.key ~= "field:run:stats" and entry.body ~= previous[i].body then return false end
        if not SameObjectives(entry.objectives, previous[i].objectives) then return false end
        if not SameStepObjectives(entry.stepObjectives, previous[i].stepObjectives) then return false end
        for _, key in ipairs(visibleFields) do
            if entry[key] ~= previous[i][key] then return false end
        end
    end
    return true
end

function field:Refresh()
    if not self:IsAvailable() then return end
    SuppressOtherTrackers()
    if not addon.IsQuestieReady() then return end
    local previous = entries
    entries = BuildEntries()
    local width, maxHeight = TrackerDimensions()
    local size = GetNumericLayoutSetting("font")
    local focusId = addon.GetDisplayedTrackerFocusID()
    local settings = GetLayoutSettings()
    local backgroundOpacity = settings.background == true and GetNumericLayoutSetting("backgroundOpacity") / 100 or 0
    local borderOpacity = settings.border ~= false and backgroundOpacity or 0
    local scale, combat = frame:GetEffectiveScale(), InCombatLockdown()
    if lastRender and lastRender.width == width and lastRender.maxHeight == maxHeight and lastRender.size == size
        and lastRender.scale == scale and lastRender.focusId == focusId and lastRender.backgroundOpacity == backgroundOpacity
        and lastRender.borderOpacity == borderOpacity and lastRender.combat == combat and SameVisibleEntries(previous) then
        for _, entry in ipairs(entries) do
            rowsByKey[entry.key].entry = entry
            if entry.key == "field:run:stats" then field:UpdateRunStats(entry.body) end
        end
        AnchorFrame()
        return
    end
    lastRender = {width = width, maxHeight = maxHeight, size = size, scale = scale,
        focusId = focusId, backgroundOpacity = backgroundOpacity, borderOpacity = borderOpacity, combat = combat}
    wipe(rowsByKey)
    runText = nil
    frame:SetBackdropColor(0.065, 0.047, 0.03, backgroundOpacity)
    frame:SetBackdropBorderColor(0.62, 0.43, 0.24, borderOpacity)
    frame:SetWidth(width)
    local headerHeight = DrawRow(header, entries[1], width - 12, size + 2, focusId)
    local contentHeight = 0
    for index = 2, #entries do
        local slot, entry = index - 1, entries[index]
        local row = rows[slot] or NewRow(content)
        rows[slot] = row
        row:SetPoint("TOPLEFT", 0, -contentHeight)
        contentHeight = contentHeight + DrawRow(row, entry, width - 12, size, focusId) + (entry.heading and 2 or 0)
    end
    for index = #entries, #rows do rows[index]:Hide() end
    content:SetSize(width - 12, math.max(1, contentHeight))
    scroll:SetPoint("TOPLEFT", 6, -headerHeight - 5)
    local visibleHeight = math.max(1, math.min(contentHeight, maxHeight - headerHeight - 10))
    scroll:SetSize(width - 12, visibleHeight)
    scroll:UpdateScrollChildRect()
    scroll:SetVerticalScroll(math.min(scroll:GetVerticalScroll(), scroll:GetVerticalScrollRange()))
    scroll:SetShown(contentHeight > 0)
    frame:SetHeight(headerHeight + visibleHeight + 10)
    AnchorFrame()
    frame:Show()
end

function field:QueueRefresh()
    local details = addon.QuestDetails
    if refreshQueued or not (self:IsAvailable() or details and details.questList and details:IsShown()) then return end
    refreshQueued = true
    -- Accepting a quest updates its log, watch state and focus on nearby frames.
    C_Timer.After(0.1, function()
        refreshQueued = nil
        field:Refresh()
        if field.OnChanged then field.OnChanged() end
    end)
end

local events = CreateFrame("Frame")
local questDataEvents = {
    PLAYER_ENTERING_WORLD = true,
    QUEST_ACCEPTED = true,
    QUEST_LOG_UPDATE = true,
    QUEST_REMOVED = true,
    QUEST_TURNED_IN = true,
    PLAYER_LEVEL_UP = true,
}
for _, event in ipairs({"ADDON_LOADED", "PLAYER_ENTERING_WORLD", "QUEST_ACCEPTED", "QUEST_LOG_UPDATE",
    "QUEST_WATCH_LIST_CHANGED", "QUEST_REMOVED", "QUEST_TURNED_IN", "PLAYER_LEVEL_UP", "UPDATE_FACTION",
    "ZONE_CHANGED_NEW_AREA", "SUPER_TRACKING_CHANGED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED", "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED"}) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" then
        if name == addonName or name == "Blizzard_ObjectiveTracker" then SuppressOtherTrackers() end
        return
    end
    if questDataEvents[event] then questSnapshot = nil end
    if event == "QUEST_TURNED_IN" or event == "UPDATE_FACTION" or event == "PLAYER_LEVEL_UP"
        or event == "PLAYER_ENTERING_WORLD" then field:InvalidateChains() end
    if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED" then SuppressOtherTrackers() end
    if event == "PLAYER_REGEN_DISABLED" and frame:IsShown() then
        FinishDrag()
        field:Select(nil)
        for _, row in ipairs(rows) do SetRowMouseEnabled(row, true) end
    end
    field:QueueRefresh()
end)
if Questie.API and Questie.API.RegisterOnReady then
    Questie.API.RegisterOnReady(function() field:QueueRefresh() end)
end
if Questie.API and Questie.API.RegisterForQuestUpdates then
    Questie.API.RegisterForQuestUpdates(function()
        questSnapshot = nil
        field:QueueRefresh()
    end)
end

-- Questie can create its tracker after entering the world.
if type(questieTracker.Update) == "function" then
    hooksecurefunc(questieTracker, "Update", SuppressOtherTrackers)
end
