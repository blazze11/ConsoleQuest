local addonName, addon = ...
-- Questie can still supply matched objects for actions and incomplete log
-- reads. Its compatibility loader need not expose the tracker to us.
local imported, trackerData = pcall(function()
    if QuestieLoader and QuestieLoader.ImportModule then return QuestieLoader:ImportModule("TrackerData") end
end)
if not imported or type(trackerData) ~= "table" or (issecretvalue and issecretvalue(trackerData))
    or (issecrettable and issecrettable(trackerData)) then trackerData = nil end
local colors = addon.JournalColors
local questLog = C_QuestLog
local field = {}
addon.FieldTracker = field
local questSnapshot, snapshotRevision, snapshotCurrent = nil, 0, false
local questLabels, questSources, labelsComplete, retryLabelsAt
local nativeFallback
local cachedQuestStates, cachedStatesComplete, trackedChains, trackedAttunements
local collapsed = {}
local expandedCompletedQuests = {}
local stepObjectivesShown = {}
local rows, entries, rowsByKey = {}, {}, {}
local bossPortraits, bossPortraitCount = {}, 0
local portraitSize, portraitGap, portraitInset = 34, 6, 16
local portraitStep = portraitSize + portraitGap
local selectedRowKey, isDragging, refreshQueued, runText, lastRender
local combatScroll
local appearanceOutline

-- Questie updates its table in place. Its IDs can legitimately differ from
-- the accepted list, so compare against the original sources, not the labels.
local function SourcesChanged()
    for id, quest in pairs(questSnapshot) do
        if questSources[id] ~= quest then return true end
    end
    for id in pairs(questSources) do
        if not questSnapshot[id] then return true end
    end
end

local function TrackerRefresh()
    return trackerData.Refresh
end

local function GetTrackerRefresh()
    if not trackerData then return end
    local ok, refresh = pcall(TrackerRefresh)
    if ok and type(refresh) == "function" then return refresh end
end

function addon.GetTrackerQuestSnapshot(withLabels, requireFresh)
    if not questSnapshot or requireFresh then
        -- Questie also reads the log and can encounter restricted rows.
        local refresh = GetTrackerRefresh()
        local ok, snapshot = false, nil
        if refresh then ok, snapshot = pcall(refresh) end
        snapshotCurrent = ok and type(snapshot) == "table" and not (issecretvalue and issecretvalue(snapshot))
            and not (issecrettable and issecrettable(snapshot))
        -- A display fallback may outlive a removed quest. Never authorize a
        -- focus change from it when the live read failed.
        if requireFresh and not snapshotCurrent then
            questSnapshot = nil
            return
        end
        questSnapshot = snapshotCurrent and snapshot or questSources or {}
        questLabels, labelsComplete, retryLabelsAt = nil, nil, nil
        snapshotRevision = snapshotRevision + 1
        if addon.ResetObjectiveLocationCache then addon.ResetObjectiveLocationCache() end
    end
    if withLabels and (not questLabels or (retryLabelsAt and GetTime() >= retryLabelsAt) or SourcesChanged()) then
        -- An incremental tracker update can replace a source between events.
        -- Consumers of the previous labels must discard their zone totals too.
        if questLabels then snapshotRevision = snapshotRevision + 1 end
        questSources = {}
        for id, quest in pairs(questSnapshot) do questSources[id] = quest end
        questLabels, labelsComplete = addon.ReadQuestLogLabels(questSnapshot, addon.lastLevelUp, nativeFallback ~= nil)
        -- With no source records, keep a verified list across a partial log
        -- read. These display rows never enter the action or source cache.
        if next(questSources) then
            nativeFallback = nil
        elseif labelsComplete then
            nativeFallback = questLabels
        elseif nativeFallback then
            questLabels = nativeFallback
        end
        retryLabelsAt = labelsComplete == false and GetTime and GetTime() + 1 or nil
    end
    return questSnapshot, snapshotRevision, questLabels, snapshotCurrent, labelsComplete
end

function addon.GetCachedTrackerZone(id)
    local label = questSnapshot and questLabels and questLabels[id]
    if label and label.source == questSnapshot[id] then return label.header end
end

-- A preview must never trigger a full log refresh. While an update is
-- pending the last display rows can still fill gaps in a live objective.
function addon.GetCachedTrackerQuest(id)
    local rows = questSnapshot or questSources
    return rows and rows[id]
end

function field:InvalidateChains()
    trackedChains = nil
end

local positions = {"TOPRIGHT", "TOPLEFT", "BOTTOMLEFT", "BOTTOMRIGHT"}
local positionNames = {TOPRIGHT = "Top right", TOPLEFT = "Top left", BOTTOMLEFT = "Bottom left", BOTTOMRIGHT = "Bottom right"}
local defaults = {
    width = 345, height = 720, headerFont = 14, categoryHeadingFont = 13, questNameFont = 12, objectiveFont = 11,
    backgroundOpacity = 96, position = "TOPRIGHT", sort = "byZone",
}
local headerDefaults = {
    showAllObjectives = false, showEmptyHeader = false, showCategoryHeaders = true,
    showHeaderArt = true, showCategoryCounts = true, showExpandIcons = true,
}
local cornerMargin = 8
local offsetStep = 8
local fontRange = {8, 24, 1}
local numericSettings = {
    width = {220, 550, 15}, height = {200, 720, 20}, backgroundOpacity = {0, 100, 5},
    headerFont = fontRange, categoryHeadingFont = fontRange, questNameFont = fontRange, objectiveFont = fontRange,
}
local legacyFontOffsets = {headerFont = 2, categoryHeadingFont = 0, questNameFont = 0, objectiveFont = -2}
local combatOptions = {
    combatMode = {{"keep", "Keep visible"}, {"minimize", "Minimize"}, {"hide", "Hide"}},
    combatSection = {
        {"field:all", "All objectives"}, {"field:quests", "Quests"}, {"field:chains", "Tracked Chains"},
        {"field:attunements", "Keys & Attunements"}, {"field:run", "Dungeon Run"},
    },
}

local function GetCombatOptionIndex(key, value)
    for index, option in ipairs(combatOptions[key]) do
        if option[1] == value then return index end
    end
    return 1
end

local function HasTrackerAtlas(atlas)
    return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
end

local function TrackerIcon(atlas, size, fallback)
    if HasTrackerAtlas(atlas) then return ("|A:%s:%d:%d|a"):format(atlas, size, size) end
    return fallback
end

local primaryHeaderAtlas = "ui-questtracker-primary-objective-header"
local sectionHeaderAtlas = "UI-QuestTracker-Secondary-Objective-Header"
local signSize = 15
local expandIcon = TrackerIcon("ui-questtrackerbutton-secondary-expand", signSize, "+ ") .. " "
local collapseIcon = TrackerIcon("ui-questtrackerbutton-secondary-collapse", signSize, "− ") .. " "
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

-- Section headings follow the layout. Quest rows and combat minimization
-- are temporary, and each tracked chain has its own character record.
local function SectionStates()
    local layout = GetLayoutSettings()
    if type(layout.collapsedSections) ~= "table" then
        layout.collapsedSections = {["field:chains"] = true, ["field:attunements"] = true}
    end
    return layout.collapsedSections
end

function field:HasQuestSource()
    return (questLog and type(questLog.GetInfo) == "function" and type(questLog.GetNumQuestLogEntries) == "function")
        or GetTrackerRefresh() ~= nil
end

function field:IsAvailable()
    return not not (addon.isForever and questLog and questLog.GetQuestWatchType and questLog.AddQuestWatch and questLog.RemoveQuestWatch
        and self:HasQuestSource())
end

local function GetNumericLayoutSetting(key)
    local layout = GetLayoutSettings()
    local value = layout[key]
    local bounds = numericSettings[key]
    -- Older profiles used one size for both category headings and quest names.
    if type(value) ~= "number" and (key == "categoryHeadingFont" or key == "questNameFont") then
        value = layout.categoryFont
    end
    if type(value) ~= "number" then
        local offset = legacyFontOffsets[key]
        if not offset or type(layout.font) ~= "number" then return defaults[key] end
        -- Preserve the old title and body sizes until each size is adjusted separately.
        local legacy = math.max(12, math.min(22, math.floor(layout.font + 0.5)))
        value = legacy + offset
        if key == "objectiveFont" then value = math.max(11, value) end
    end
    return math.max(bounds[1], math.min(bounds[2], math.floor(value + 0.5)))
end

-- A HUD can move and resize the transparent minimap to draw tracking dots.
-- Keep reserving the space it occupied before the move.
local lastMinimap = {}
local function MinimapBounds()
    local alpha = Minimap:GetAlpha()
    if (issecretvalue and issecretvalue(alpha)) or alpha == 0 then
        if lastMinimap.left then
            return lastMinimap.left, lastMinimap.bottom, lastMinimap.width, lastMinimap.height, lastMinimap.scale
        end
        -- Already transparent on reload. Forever centers its 198x198
        -- minimap inside this container (Blizzard_Minimap/Mainline/Minimap.xml).
        local container = MinimapCluster and MinimapCluster.MinimapContainer
        if not (container and container:IsVisible()) then return end
        local left, bottom, width, height = container:GetRect()
        if not (left and bottom and width and height) then return end
        local size = 198
        return left + (width - size) / 2, bottom + (height - size) / 2, size, size, container:GetEffectiveScale()
    end
    local left, bottom, width, height = Minimap:GetRect()
    if not (left and bottom and width and height) then return end
    lastMinimap.left, lastMinimap.bottom = left, bottom
    lastMinimap.width, lastMinimap.height = width, height
    lastMinimap.scale = Minimap:GetEffectiveScale()
    return left, bottom, width, height, lastMinimap.scale
end

-- Use UIParent coordinates even when another addon scales or moves the minimap.
local function DefaultTopOffset(layout, width, height)
    if AnchorCorner(layout) ~= "TOPRIGHT" or type(layout.offsetY) == "number"
        or not (Minimap and Minimap:IsVisible()) then return cornerMargin end
    local left, bottom, mapWidth, mapHeight, mapScale = MinimapBounds()
    local top, right = UIParent:GetTop(), UIParent:GetRight()
    if not (left and bottom and mapWidth and mapHeight and top and right) then return cornerMargin end
    local scale = mapScale / UIParent:GetEffectiveScale()
    local offsetX = type(layout.offsetX) == "number" and layout.offsetX or cornerMargin
    local trackerRight = right - math.max(0, math.min(offsetX, UIParent:GetWidth() - width))
    if left * scale >= trackerRight or (left + mapWidth) * scale <= trackerRight - width
        or (bottom + mapHeight) * scale <= top - cornerMargin - height then return cornerMargin end
    return math.max(cornerMargin, math.ceil(top - bottom * scale) + cornerMargin)
end

local function TrackerDimensions()
    local width = math.max(1, math.min(GetNumericLayoutSetting("width"), UIParent:GetWidth() - 24))
    local height = math.max(1, math.min(GetNumericLayoutSetting("height"), UIParent:GetHeight() - 24))
    local topOffset = DefaultTopOffset(GetLayoutSettings(), width, height)
    return width, math.max(1, math.min(height, UIParent:GetHeight() - topOffset - cornerMargin)), topOffset
end

local frame = addon.CreateFrame("Frame", "FieldTracker", UIParent, "BackdropTemplate")
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:SetFrameStrata("LOW")
frame:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 14, insets = {left = 3, right = 3, top = 3, bottom = 3},
})
frame:Hide()
local scroll = addon.CreateFrame("ScrollFrame", "FieldTrackerScroll", frame)
scroll:EnableMouseWheel(true)
local content = addon.CreateFrame("Frame", "FieldTrackerContent", scroll)
scroll:SetScrollChild(content)

local function ScrollBy(value)
    scroll:SetVerticalScroll(math.max(0, math.min(scroll:GetVerticalScroll() + value, scroll:GetVerticalScrollRange())))
end
local function OnMouseWheel(_, delta)
    ScrollBy(-delta * 30)
end
local questItems = addon.CreateFieldTrackerQuestItems(frame, scroll, OnMouseWheel)
scroll:SetScript("OnMouseWheel", OnMouseWheel)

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
        -- The position preview remains usable when the tracker itself is empty.
        local outline = addon.CreateFrame("Frame", "FieldTrackerOutline", UIParent)
        outline:Hide()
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
        local changed = appearanceOutline:IsShown() ~= shown
        appearanceOutline:SetShown(shown)
        LayoutAppearanceOutline()
        if changed and not frame:IsShown() and self.OnPositionChanged then self.OnPositionChanged() end
    end
end

function field:GetAnchor()
    if frame:IsShown() then return frame end
    if appearanceOutline and appearanceOutline:IsShown() then return appearanceOutline, true end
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
    local ok, watch = pcall(questLog.GetQuestWatchType, id)
    if ok and not (issecretvalue and issecretvalue(watch)) then return watch ~= nil end
end

function field:ToggleWatch(id, showOnly)
    if InCombatLockdown() or not self:IsAvailable() then return end
    local watched = self:IsWatched(id)
    if watched == nil or (showOnly and watched) then return end
    local desired = not watched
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
    if key == "offsetY" and type(value) ~= "number" then
        local _, _, topOffset = TrackerDimensions()
        value = topOffset
    end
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
    questItems:SyncButtons()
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
    field:QueueRefresh()
    questItems:SetMoving(false)
    if field.OnPositionChanged then field.OnPositionChanged() end
end

function field:GetSetting(key)
    if numericSettings[key] then return GetNumericLayoutSetting(key) .. (key == "backgroundOpacity" and "%" or " px") end
    local settings = GetLayoutSettings()
    if headerDefaults[key] ~= nil then
        if settings[key] == nil then return headerDefaults[key] end
        return settings[key] == true
    end
    if combatOptions[key] then
        if key == "combatSection" and settings.combatMode ~= "minimize" then return end
        return combatOptions[key][GetCombatOptionIndex(key, settings[key])][2]
    end
    if key == "background" then return settings.background == true end
    if key == "border" then return settings.border ~= false end
    if key == "positionLocked" then return settings.positionLocked ~= false end
    if key == "position" then return positionNames[AnchorCorner(settings)] end
    if key == "offsetX" or key == "offsetY" then return ReadOffset(settings, key) .. " px" end
end

function field:ToggleHeaderSetting(key)
    if headerDefaults[key] == nil then return end
    GetLayoutSettings()[key] = not self:GetSetting(key)
    self:Refresh()
    if self.OnPositionChanged then self.OnPositionChanged() end
end

function field:AdjustSetting(key, direction)
    local settings = GetLayoutSettings()
    local limits = numericSettings[key]
    if limits then
        settings[key] = math.max(limits[1], math.min(limits[2], GetNumericLayoutSetting(key) + limits[3] * direction))
        self:Refresh()
    elseif combatOptions[key] then
        local options = combatOptions[key]
        local index = (GetCombatOptionIndex(key, settings[key]) - 1 + direction) % #options + 1
        settings[key] = options[index][1]
    elseif key == "position" then
        local index = 1
        local corner = AnchorCorner(settings)
        for i, point in ipairs(positions) do if point == corner then index = i break end end
        settings.position = positions[(index - 1 + direction) % #positions + 1]
        self:Refresh()
    elseif key == "offsetX" or key == "offsetY" then
        settings[key] = LimitOffset(key, ReadOffset(settings, key) + offsetStep * direction)
        self:Refresh()
    end
    if self.OnPositionChanged then self.OnPositionChanged() end
end

function field:ResetPosition()
    local settings = GetLayoutSettings()
    QuestieControllerDetailsSettings.lastTrackerPanelPosition = nil
    settings.x, settings.y, settings.position = nil, nil, nil
    settings.offsetX, settings.offsetY = nil, nil
    self:Refresh()
end

function field:ResetAppearance(section)
    local settings = GetLayoutSettings()
    if section == "headers" or section == "all" then
        for key in pairs(headerDefaults) do settings[key] = nil end
    end
    if section == "size" or section == "all" then
        settings.width, settings.height, settings.font = nil, nil, nil
        settings.headerFont, settings.categoryFont, settings.objectiveFont = nil, nil, nil
        settings.categoryHeadingFont, settings.questNameFont = nil, nil
    end
    if section == "backdrop" or section == "all" then
        settings.background, settings.backgroundOpacity, settings.border = nil, nil, nil
    end
    if section == "position" or section == "all" then
        FinishDrag()
        settings.positionLocked = nil
        self:ResetPosition()
    else
        self:Refresh()
    end
    if section ~= "backdrop" and self.OnPositionChanged then self.OnPositionChanged() end
end

function field:ResetTrackerSettings()
    local settings = GetLayoutSettings()
    settings.sort, settings.combatMode, settings.combatSection = nil, nil, nil
    settings.collapsedSections = nil
    for _, chain in ipairs(addon.GetTrackedChains()) do
        chain.saved.trackerCollapsed, chain.saved.showCompleted = nil, nil
    end
    self:ResetAppearance("all")
end

function field:TogglePositionLock()
    local settings = GetLayoutSettings()
    settings.positionLocked = settings.positionLocked == false
    if settings.positionLocked then FinishDrag() end
    return settings.positionLocked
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

-- A quick layer invite shouldn't change the objective layout. Track each join
-- independently of the open quest and keep the order of continuing members.
local partyJoinDelay = 10
local partyRoster, firstReady, rosterIncomplete
local joinOrder = 0
local function UpdatePartyRoster()
    local roster, earliest, joined = {}, nil, false
    rosterIncomplete = false
    if IsInGroup() then
        local raid = IsInRaid()
        local count = raid and GetNumGroupMembers() or GetNumSubgroupMembers()
        local now = GetTime()
        for i = 1, count do
            local unit = (raid and "raid" or "party") .. i
            local guid = UnitGUID(unit)
            if (issecretvalue and issecretvalue(guid)) or type(guid) ~= "string" then
                -- A roster event can precede unit data. Retry on the next visible
                -- progress check without restarting the other members' timers.
                rosterIncomplete = true
                return
            elseif not (raid and UnitIsUnit(unit, "player")) then
                local entry = partyRoster and partyRoster[guid]
                if not entry then
                    joinOrder = joinOrder + 1
                    if partyRoster then joined = true end
                    -- Members already present at login or reload are ready immediately.
                    entry = {order = joinOrder, ready = partyRoster and now + partyJoinDelay or now}
                end
                roster[guid] = entry
                earliest = math.min(earliest or entry.ready, entry.ready)
            end
        end
    end
    partyRoster, firstReady = roster, earliest
    -- The end of our join delay does not emit another roster event.
    if joined and addon.RefreshPanQuestProgress then
        C_Timer.After(partyJoinDelay, addon.RefreshPanQuestProgress)
    end
end

-- Keep the existing Classic palette even if another addon changes the
-- global class colors.
local partyColors = {
    DRUID = "|cFFFF7D0A", HUNTER = "|cFFABD473", MAGE = "|cFF69CCF0",
    PALADIN = "|cFFF58CBA", PRIEST = "|cFFFFFFFF", ROGUE = "|cFFFFF569",
    SHAMAN = "|cFF0070DE", WARLOCK = "|cFF9482C9", WARRIOR = "|cFFC79C6E",
}

local function IsSecret(value)
    return issecretvalue and issecretvalue(value)
end

local function PublicTable(value)
    return not IsSecret(value) and type(value) == "table" and not (issecrettable and issecrettable(value))
end

local function PartyClassColor(guid)
    if not IsSecret(guid) and type(guid) == "string" and GetPlayerInfoByGUID then
        local ok, _, class = pcall(GetPlayerInfoByGUID, guid)
        if ok and not IsSecret(class) and type(class) == "string" then
            return partyColors[class:upper()] or "|cffff0000"
        end
    end
    return ""
end

local function PartyFields(row)
    if not PublicTable(row) or IsSecret(row.args) then return end
    if row.args and TooltipUtil and TooltipUtil.SurfaceArgs then
        if not PublicTable(row.args) then return end
        -- SurfaceArgs writes named fields. Leave the client's row untouched.
        local copy = {}
        for key, value in pairs(row) do copy[key] = value end
        TooltipUtil.SurfaceArgs(copy)
        return copy
    end
    return row
end

-- Each QuestPlayer line owns the objective lines up to the next player.
-- Keep the GUID with that record so stale roster slots cannot inherit it.
local function ReadPartyMembers(id)
    local types = Enum and Enum.TooltipDataLineType
    if not (types and types.QuestPlayer and types.QuestObjective and QUEST_PROGRESS_TOOLTIP_QUEST_ON_QUEST) then return end
    local data = PartyFields(C_TooltipInfo.GetQuestPartyProgress(id, true, false))
    if not data or not PublicTable(data.lines) then return end
    local player = UnitGUID("player")
    if IsSecret(player) or type(player) ~= "string" then return end
    local members, member = {}
    for _, raw in ipairs(data.lines) do
        local line = PartyFields(raw)
        if not line or IsSecret(line.type) or type(line.type) ~= "number" then return end
        if line.type == types.QuestPlayer then
            local name, guid = line.leftText, line.guid
            if IsSecret(name) or type(name) ~= "string" then return end
            if IsSecret(guid) or type(guid) ~= "string" then guid = nil end
            member = {guid = guid, name = name, classColor = PartyClassColor(guid), isPlayer = guid == player,
                complete = false, objectives = {}}
            members[#members + 1] = member
        elseif line.type == types.QuestObjective and member then
            local text, done, total = line.leftText, line.numFulfilled, line.numRequired
            if IsSecret(text) or IsSecret(done) or IsSecret(total) or IsSecret(line.completed)
                or type(text) ~= "string" then return end
            local counted = type(done) == "number" and type(total) == "number" and total > 0
            if text == QUEST_PROGRESS_TOOLTIP_QUEST_ON_QUEST or (line.completed and not counted) then
                member.complete = true
            else
                member.objectives[#member.objectives + 1] = {
                    text = text, fulfilled = counted and done or nil, required = counted and total or nil,
                }
            end
        end
    end
    if #members > 0 then return members end
end

local function VisiblePartyMembers(id)
    if not partyRoster or rosterIncomplete then UpdatePartyRoster() end
    local now = GetTime()
    if not firstReady or firstReady > now then return end
    local ok, members = pcall(ReadPartyMembers, id)
    if not ok or not members then return nil, true end
    local visible, hasCompanion, restricted = {}, false, false
    for _, member in ipairs(members) do
        if member.isPlayer then
            member.order = 0
            visible[#visible + 1] = member
        elseif not member.guid then
            restricted = true
        else
            local entry = partyRoster[member.guid]
            if entry and entry.ready <= now and (member.complete or #member.objectives > 0) then
                member.order = entry.order
                visible[#visible + 1] = member
                hasCompanion = true
            end
        end
    end
    if not hasCompanion then return nil, restricted end
    table.sort(visible, function(a, b) return a.order < b.order end)
    return visible
end

-- Some locales put a phrase after a trailing counter. Match only phrases
-- declared by the client, including expanded singular and plural forms.
local function IsProgressSuffix(suffix)
    if suffix == "" then return true end
    local template = (QUEST_MONSTERS_KILLED or ""):gsub("%%%d+%$", "%%")
    local tail = template:match("%%d/%%d(.+)$")
    if not tail or tail:find("%", 1, true) then return false end
    if suffix == tail then return true end
    local before, forms, after = tail:match("^(.-)|4([^;]+);(.*)$")
    if forms then
        for form in forms:gmatch("[^:]+") do
            if suffix == before .. form .. after then return true end
        end
    end
    return false
end

-- Keep optional labels in the heading. Only extract a single counter in
-- the leading Forever or trailing Classic layout.
local function SplitPartyObjective(text)
    local first, last, count = text:find("(%d+/%d+)")
    if not count or text:find("%d+/%d+", last + 1) then return end
    local left, right = text:sub(1, first - 1), text:sub(last + 1)
    local prefix, suffix = (OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION or ""):match("^(.-)%%s(.*)$")
    if prefix and left:sub(1, #prefix) == prefix and right:sub(#right - #suffix + 1) == suffix then
        left, right = left:sub(#prefix + 1), right:sub(1, #right - #suffix)
    else
        prefix, suffix = "", ""
    end
    local title
    if left == "" then
        title = right:gsub("^%s+", "")
    elseif IsProgressSuffix(right) then
        local label = left:match("^(.*):%s*$") or left:match("^(.*)：%s*$")
        if label then title = label .. right end
    end
    if title then
        title = prefix .. title .. suffix
        if title:find("%S") then return title, count end
    end
end

-- The party tooltip omits blank rows. Pins refer to the original log indices.
-- Only link a visible heading to a unique, readable native objective.
local function PartyObjectiveIndices(rows)
    if not rows or #rows == 0 then return end
    local indices = {}
    for index, row in ipairs(rows) do
        if not (issecretvalue and issecretvalue(row)) and type(row) == "table"
            and not (issecrettable and issecrettable(row)) and not (issecretvalue and issecretvalue(row.text))
            and type(row.text) == "string" and row.text:find("%S") then
            local title = SplitPartyObjective(row.text) or row.text
            indices[title] = indices[title] == nil and index or false
        end
    end
    return indices
end

-- Quest Details also uses the localized label after a hand-in.
addon.SplitObjectiveCounter = SplitPartyObjective

-- The journal needs the full player's list, even when the party tooltip
-- includes only one of several counters. Keep live wording and order, but
-- prefer party counts to a potentially stale cached count for the same goal.
local function MergeJournalObjectives(player, rows, live)
    if not rows or #rows == 0 then return player, PartyObjectiveIndices(player) end
    local positions = {}
    for i, row in ipairs(rows) do
        local title = SplitPartyObjective(row.text) or row.text
        local slots = positions[title] or {reported = {}}
        slots[#slots + 1] = i
        positions[title] = slots
    end
    for _, objective in ipairs(player) do
        local title = SplitPartyObjective(objective.text) or objective.text
        local slots = positions[title]
        if slots then
            local reported = slots.reported
            reported[#reported + 1] = objective
            if #reported > #slots then rows[#rows + 1] = objective end
        else
            rows[#rows + 1] = objective
        end
    end
    -- For repeated titles use one coherent set of counts from the longer
    -- source. A partial set cannot tell us which occurrence it describes.
    for _, slots in pairs(positions) do
        local reported = slots.reported
        if #reported > #slots or (not live and #reported == #slots) then
            for i, index in ipairs(slots) do rows[index] = reported[i] end
        end
    end
    return rows, PartyObjectiveIndices(rows)
end

function field:GetPartyProgress(id, allowUntracked, nativeRows, journalRows)
    if not id or InCombatLockdown() or not IsInGroup() or not addon.IsQuestieReady()
        or not addon.QuestieDisplayOptions.enableTooltips or not (C_TooltipInfo and C_TooltipInfo.GetQuestPartyProgress) then return end
    -- A nearby pin can belong to a party member alone. A stale local row
    -- must never supply player progress for that pin.
    local accepted = addon.IsQuestInLog(id, true)
    if accepted == nil and not allowUntracked then return nil, nil, nil, 0 end
    if not accepted and not allowUntracked then return end
    local members, native = VisiblePartyMembers(id)
    -- Keep an accepted hover alive through the roster delay without
    -- querying quest state until there is something to draw.
    if not members and not native then return nil, nil, nil, accepted and 0 or nil end
    local quest = accepted and addon.GetCachedTrackerQuest(id)
    if addon.GetTrackerDisplayField(quest, "Id") ~= id then quest = nil end
    local state
    if accepted then
        local ok, status = pcall(addon.GetQuestLogState, id, quest)
        state = ok and status or 0
    end
    if not members then return nil, quest, native, state end

    local groups, byIndex, statuses = {}, {}, {}
    local progress = {playerIndices = {}}
    local indices = PartyObjectiveIndices(nativeRows)
    local journalIndices
    for _, member in ipairs(members) do
        local name = member.classColor .. member.name .. "|r"
        if (member.complete and not (member.isPlayer and state == -1)) or (member.isPlayer and state == 1) then
            statuses[#statuses + 1] = {name = name, value = "|cFF28FF28" .. addon.TranslateQuestLabel("Quest Complete!") .. "|r"}
        else
            local objectives = member.objectives
            local companionIndices
            if journalRows and member.isPlayer and #objectives > 0 then
                objectives, journalIndices = MergeJournalObjectives(objectives, journalRows(id, quest))
            elseif journalIndices and not member.isPlayer then
                companionIndices = PartyObjectiveIndices(objectives)
            end
            for position, objective in ipairs(objectives) do
                -- A status such as "Not on quest" can occupy the first objective slot.
                -- Match both position and wording before sharing a heading.
                local title, count = SplitPartyObjective(objective.text)
                local color = count and addon.GetObjectiveCountColor(objective.fulfilled, objective.required)
                title = title or objective.text
                local index = position
                if indices then index = indices[title] end
                if journalIndices and not member.isPlayer then
                    -- Keep ambiguous companion rows separate from the player.
                    if journalIndices[title] == false or companionIndices[title] == false then index = -position
                    else index = journalIndices[title] or position end
                end
                if index then
                    if member.isPlayer then
                        progress.hasPlayerObjectives = true
                        progress.playerIndices[index] = true
                    end
                    byIndex[index] = byIndex[index] or {}
                    local group = byIndex[index][title]
                    if not group then
                        group = {title = title, index = index}
                        byIndex[index][title] = group
                        groups[#groups + 1] = group
                    end
                    if member.isPlayer or count then group.objective = true end
                    group[#group + 1] = {name = name, value = count and color .. count .. "|r"}
                elseif not member.isPlayer and not count then
                    statuses[#statuses + 1] = {name = name, value = addon.JournalColorCodes.muted .. title .. "|r"}
                end
            end
        end
    end
    for _, group in ipairs(groups) do
        if group.objective then
            group.title = addon.JournalColorCodes.questTitle .. group.title .. "|r"
            progress[#progress + 1] = group
        else
            for _, row in ipairs(group) do
                row.value = addon.JournalColorCodes.muted .. group.title .. "|r"
                statuses[#statuses + 1] = row
            end
        end
    end
    progress.objectiveCount = #progress
    if #statuses > 0 then progress[#progress + 1] = statuses end
    if #progress == 0 then return nil, quest, nil, state end

    -- The polling views only reflow when a visible cell or the local fallback changes.
    local key = {progress.hasPlayerObjectives and "1" or "0"}
    for _, group in ipairs(progress) do
        key[#key + 1] = group.index or ""
        key[#key + 1] = group.title or ""
        for _, row in ipairs(group) do key[#key + 1] = row.name .. "\t" .. (row.value or "") end
    end
    progress.key = table.concat(key, "\n")
    return progress, quest, nil, state
end

function field:PartyOverflowText(progress, firstHidden)
    local count = progress.objectiveCount - firstHidden + 1
    if count <= 0 then return "Party status in Details" end
    local suffix = count == 1 and " objective" or " objectives"
    return count .. (firstHidden > 1 and " more" or "") .. suffix .. " in Details"
end

local partyTooltip, hoveredRow, hoverTicker, nativePartyQuest

-- Only the chain lookup is stable across party updates. Read the log label,
-- state and tooltip preferences again when the same row changes.
local partyDetail, partyDetailID
function addon.InvalidatePartyQuestTag(id)
    if partyDetailID == id then partyDetail = nil end
end

local function PartyTitle(quest, state)
    local id, name = quest.Id, quest.name
    if IsSecret(name) or type(name) ~= "string" or name == "" then return end
    if partyDetailID ~= id then partyDetail, partyDetailID = nil, id end
    if not partyDetail and addon.QuestData.IsReady() then
        partyDetail = addon.GetQuestTooltipDetails({id})[id]
    end
    local marker = state == -1 and "locked" or state == 1 and "ready" or "active"
    return addon.JournalIconMarkup(marker, 16, id) .. " " ..
        addon.CompactQuestTooltipTitle(id, name, addon.QuestieDisplayOptions, partyDetail, false, quest.level)
end

-- SetQuestPartyProgress can still render when the structured read fails.
-- Limit the line callbacks to this tooltip and keep Blizzard's completion marks.
local function StyleNativePartyTooltip(tooltip)
    local processor, types = TooltipDataProcessor, Enum and Enum.TooltipDataLineType
    if not (processor and processor.AddLinePreCall and processor.AddLinePostCall and tooltip.GetLeftLine
        and types and types.QuestTitle and types.QuestPlayer and types.QuestObjective) then return end

    local member
    local function Active(frame)
        return frame == tooltip and nativePartyQuest and not frame:IsForbidden() and addon.QuestieDisplayOptions.enableTooltips
    end
    local function LeftLine(row)
        local index = row.lineIndex
        if not IsSecret(index) and type(index) == "number" then return tooltip:GetLeftLine(index) end
    end
    local function Title(id, quest)
        return PartyTitle(quest, addon.GetQuestLogState(id, quest))
    end
    tooltip:HookScript("OnTooltipCleared", function() member = nil end)
    processor.AddLinePostCall(types.QuestTitle, function(frame, row)
        if frame ~= tooltip then return end
        member = nil
        if not Active(frame) or not PublicTable(row) then return end
        local quest = nativePartyQuest
        local id = hoveredRow and hoveredRow.entry and hoveredRow.entry.id
        if not id or IsSecret(quest.Id) or quest.Id ~= id or IsSecret(row.id) or row.id ~= id then return end
        local line = LeftLine(row)
        if not line then return end
        -- Keep WoW's original line if quest state is unavailable during a rebuild.
        local ok, title = pcall(Title, id, quest)
        if ok and not IsSecret(title) and type(title) == "string" and title ~= "" then line:SetText(title) end
    end)
    processor.AddLinePreCall(types.QuestPlayer, function(frame, row)
        if frame ~= tooltip then return end
        member = nil
        if not Active(frame) or not PublicTable(row) or IsSecret(row.leftText) or type(row.leftText) ~= "string"
            or IsSecret(row.rightText) or row.rightText ~= nil then return end
        member = PartyClassColor(row.guid) .. row.leftText .. "|r"
        return true
    end)
    processor.AddLinePreCall(types.QuestObjective, function(frame, row)
        if not member or not Active(frame) or not PublicTable(row) or IsSecret(row.completed) or row.completed
            or IsSecret(row.leftText) or type(row.leftText) ~= "string" or IsSecret(row.rightText)
            or row.rightText ~= nil or IsSecret(row.numFulfilled) or IsSecret(row.numRequired) then return end
        local color = addon.GetObjectiveCountColor(row.numFulfilled, row.numRequired)
        frame:AddLine("   " .. color .. row.leftText .. "|r (" .. member .. ")", 238 / 255, 238 / 255, 238 / 255, false)
        return true
    end)
    processor.AddLinePostCall(types.QuestObjective, function(frame, row)
        if not member or not Active(frame) or not PublicTable(row) then return end
        local line = LeftLine(row)
        if not line then return end
        local text = row.leftText
        if not IsSecret(text) and type(text) ~= "string" then return end
        -- Native completed rows retain their checkmark. Only use public
        -- counters for progress colors, never parse restricted display text.
        local mode = addon.QuestieDisplayOptions.trackerColorObjectives
        local color = mode and mode ~= "white" and mode ~= "minimal"
            and not IsSecret(row.numFulfilled) and not IsSecret(row.numRequired)
            and type(row.numFulfilled) == "number" and type(row.numRequired) == "number" and row.numRequired > 0
            and addon.GetObjectiveCountColor(row.numFulfilled, row.numRequired)
        local ok, value = pcall(string.format, color and (color .. "%s|r (%s)") or "%s (%s)", text, member)
        if ok then line:SetText(value) end
    end)
end

function field:HidePartyTooltip()
    hoveredRow = nil
    nativePartyQuest = nil
    partyDetail, partyDetailID = nil, nil
    if hoverTicker then
        hoverTicker:Cancel()
        hoverTicker = nil
    end
    if partyTooltip then partyTooltip:Hide() end
end

local function RefreshPartyTooltip()
    local row = hoveredRow
    if not row or not row:IsVisible() or not row:IsMouseOver() then return field:HidePartyTooltip() end
    local id = row.entry and row.entry.id
    local progress, source, native, state = field:GetPartyProgress(id)
    nativePartyQuest = nil
    if state == nil then return field:HidePartyTooltip() end
    if not progress and not native then
        -- Keep checking while the pointer is still over a newly formed party's quest.
        if partyTooltip then partyTooltip:Hide() end
        return
    end
    local quest = addon.GetPartyQuestLabel(id, source, state)
    if native and not progress then nativePartyQuest = quest end
    if not partyTooltip then
        partyTooltip = addon.CreateFrame("GameTooltip", "FieldQuestTooltip", UIParent, "GameTooltipTemplate")
        partyTooltip:SetClampedToScreen(true)
        StyleNativePartyTooltip(partyTooltip)
    end
    local x = row:GetCenter()
    local onLeft = x and x * row:GetEffectiveScale() < UIParent:GetWidth() * UIParent:GetEffectiveScale() / 2
    partyTooltip:SetOwner(row, onLeft and "ANCHOR_RIGHT" or "ANCHOR_LEFT")
    if progress then
        local ok, title = pcall(PartyTitle, quest, state)
        if not ok or not title then
            local profile = addon.QuestieDisplayOptions
            title = addon.GetQuestLogTitle(quest, profile.enableTooltipsQuestLevel, profile.tooltipQuestIDs)
        end
        partyTooltip:SetText(title)
        local screenHeight = UIParent:GetHeight() * UIParent:GetEffectiveScale() / partyTooltip:GetEffectiveScale()
        local remaining = math.floor((screenHeight - 60) / 18)
        for i, group in ipairs(progress) do
            local needed = #group + (group.title and 1 or 0) + (i > 1 and 1 or 0)
            if needed + (i < #progress and 1 or 0) > remaining then
                partyTooltip:AddLine(field:PartyOverflowText(progress, i), 0.85, 0.73, 0.52, false)
                break
            end
            remaining = remaining - needed
            if i > 1 then partyTooltip:AddLine(" ") end
            if group.title then partyTooltip:AddLine(group.title, 1, 1, 1, false) end
            for _, row in ipairs(group) do
                partyTooltip:AddDoubleLine("   " .. row.name, row.value or "", 1, 1, 1, 1, 1, 1)
            end
        end
    elseif not partyTooltip.SetQuestPartyProgress or not partyTooltip:SetQuestPartyProgress(id, false, false) then
        partyTooltip:Hide()
        return
    end
    partyTooltip:Show()
end

local hoverRed, hoverGreen, hoverBlue = 0xff, 0xc2, 0x33
local hoverTextCode = ("|c%%1%02x%02x%02x"):format(hoverRed, hoverGreen, hoverBlue)

local function UpdateHoverLabel(button)
    local text = button.labelText
    if not text then return end
    local red, green, blue = unpack(button.labelColor)
    if button.textHovered then
        red, green, blue = hoverRed / 255, hoverGreen / 255, hoverBlue / 255
        -- Quest names inherit the hover color. Keep their difficulty prefix.
        if not (button.entry and button.entry.id) then
            text = text:gsub("|c(%x%x)%x%x%x%x%x%x", hoverTextCode)
        end
    end
    button.hoverLabel:SetTextColor(red, green, blue)
    button.hoverLabel:SetText(text)
end

local function SetHoverLabel(button, text, color)
    button.labelText, button.labelColor = text, color
    UpdateHoverLabel(button)
    if button == hoveredRow then RefreshPartyTooltip() end
end

local function ClearTextHover(button)
    if button == hoveredRow then field:HidePartyTooltip() end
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
        if QuestieControllerDetailsSettings and QuestieControllerDetailsSettings.showTrackerPartyTooltips == false then return end
        if self.entry and self.entry.id and (not selectedRowKey or self.entry.step) then
            field:HidePartyTooltip()
            hoveredRow = self
            RefreshPartyTooltip()
            if hoveredRow then hoverTicker = C_Timer.NewTicker(0.5, RefreshPartyTooltip) end
        end
    end)
    button:HookScript("OnLeave", ClearTextHover)
    button:HookScript("OnHide", ClearTextHover)
end

local function SetRowMouseEnabled(row, combat)
    local enabled = not combat or (IsDisclosure(row.entry) and not row.entry.combatCollapsed)
    row:EnableMouse(enabled)
    if not enabled then ClearTextHover(row) end
    for _, line in ipairs(row.chainSteps or {}) do
        line:EnableMouse(not combat)
        if combat then ClearTextHover(line) end
    end
end

local function ShowRunReputation(row)
    if not (row.entry and row.entry.key == "field:run:stats" and GameTooltip) or GameTooltip:IsForbidden() then return end
    local totals = addon.GetDungeonRunReputation()
    if not totals or not next(totals) then return end
    local factions = {}
    for faction in pairs(totals) do factions[#factions + 1] = faction end
    table.sort(factions, function(a, b)
        if totals[a] == totals[b] then return a < b end
        return totals[a] > totals[b]
    end)
    GameTooltip:SetOwner(row, "ANCHOR_LEFT")
    GameTooltip:SetText("Reputation this run")
    for _, faction in ipairs(factions) do
        GameTooltip:AddDoubleLine(faction, "+" .. (BreakUpLargeNumbers or tostring)(totals[faction]))
    end
    GameTooltip:Show()
end

local function HideRunReputation(row)
    if GameTooltip and not GameTooltip:IsForbidden() and GameTooltip:IsOwned(row) then GameTooltip:Hide() end
end

local function StartDrag()
    if InCombatLockdown() or field:GetSetting("positionLocked") then return end
    isDragging = true
    questItems:SetMoving(true)
    frame:StartMoving()
end

local function NewRow(parent)
    local row = addon.CreateFrame("Button", "FieldTrackerRow", parent)
    -- A headerless tracker can start with an ordinary quest or a dungeon name.
    row:RegisterForDrag("LeftButton")
    row:SetScript("OnDragStart", StartDrag)
    row:SetScript("OnDragStop", FinishDrag)
    addon.CreateJournalSelection(row)
    row.title = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.title:SetJustifyH("LEFT")
    HookTextHover(row, row.title)
    row.body = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.body:SetJustifyH("LEFT")
    row.body:SetJustifyV("TOP")
    row.body:SetTextColor(unpack(colors.secondary))
    row:SetScript("OnClick", function(self, button)
        if self.entry and self.entry.id then
            if field.OnQuestClick then field.OnQuestClick(self.entry, button) end
        elseif self.entry and self.entry.heading and field.OnHeaderClick then
            field.OnHeaderClick(self.entry, button)
        elseif IsDisclosure(self.entry) then
            if button == "LeftButton" then field:Toggle(self.entry) end
        else
            OpenRowDetails(self)
        end
    end)
    row:HookScript("OnEnter", ShowRunReputation)
    row:HookScript("OnLeave", HideRunReputation)
    row:HookScript("OnHide", HideRunReputation)
    addon.HookJournalRowHover(row, function(self)
        if field.OnHoverRow then field.OnHoverRow(self.entry) end
    end)
    return row
end

local header = NewRow(frame)
header:SetPoint("TOPLEFT", 6, -4)
frame:SetScript("OnHide", FinishDrag)

header:EnableMouseWheel(true)
header:SetScript("OnMouseWheel", OnMouseWheel)

function field:Select(key, reveal)
    -- Tracker Controls shows progress inline. Chain steps have no separate selection.
    if key and hoveredRow and not hoveredRow.entry.step then self:HidePartyTooltip() end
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

local function GetQuestProgress(objectives)
    local count = 0
    for _, objective in ipairs(objectives) do count = count + objective.progress end
    return #objectives > 0 and count / #objectives or 0
end

local function IsTimerTable(value)
    return not (issecretvalue and issecretvalue(value)) and type(value) == "table"
        and not (issecrettable and issecrettable(value))
end

local function IsTimerDuration(seconds)
    return not (issecretvalue and issecretvalue(seconds)) and type(seconds) == "number"
        and seconds > 0 and seconds < math.huge
end

local function ReadQuestTimers()
    if not questLog.GetQuestTimers then return end
    local ok, timers = pcall(questLog.GetQuestTimers)
    if not ok or not IsTimerTable(timers) then return end
    local timed = {}
    for _, timer in ipairs(timers) do
        if IsTimerTable(timer) then
            local id, seconds = timer.questID, timer.questTimer
            if not (issecretvalue and issecretvalue(id)) and type(id) == "number" and id > 0 then
                -- A known timed quest stays expanded even when its duration is unavailable.
                timed[id] = true
                if IsTimerDuration(seconds) then
                    timed[id] = GetTime() + seconds
                end
            end
        end
    end
    -- QuestInfo reads the selected quest only. Never change selection to time other rows.
    if next(timed) and questLog.GetSelectedQuest and GetQuestLogTimeLeft then
        local selected, id = pcall(questLog.GetSelectedQuest)
        if selected and not (issecretvalue and issecretvalue(id)) and type(id) == "number" and timed[id] then
            local readable, left = pcall(GetQuestLogTimeLeft)
            if readable and IsTimerDuration(left) then timed[id] = GetTime() + left end
        end
    end
    return timed
end

local function BuildQuests(sort)
    local watched = {}
    local autoCollapse = QuestieControllerDetailsSettings.autoCollapseCompletedQuests ~= false
    local statusMode = QuestieControllerDetailsSettings.questStatusText
    local timedQuests = ReadQuestTimers()
    local showLevel = addon.QuestieDisplayOptions.trackerShowQuestLevel
    local colorMode = addon.QuestieDisplayOptions.trackerColorObjectives or "white"
    local _, _, labels = addon.GetTrackerQuestSnapshot(true)
    -- Compare all watched quests from the same position for this sort.
    local origin = sort == "byProximity" and addon.QuestData.GetPlayerWorldPosition()
    for id, label in pairs(labels) do
        if field:IsWatched(id) then
            local completion, quest = addon.UpdateQuestLogLabelState(label)
            local ready = completion == 1
            if not ready then expandedCompletedQuests[id] = nil end
            local timed = timedQuests and timedQuests[id] or (not timedQuests and label.trackTimedQuest)
            local autoCollapsible = autoCollapse and ready and not timed
            local text, titleColor = addon.GetQuestLogTitle(label, showLevel, nil, true)
            local kind, _, _, _, event, frequency = addon.GetQuestDisplayType(id)
            local entry = {
                id = id, key = id, name = label.name,
                text = text, titleColor = titleColor,
                level = label.level, groupName = QuestZone(label),
                isCollapsed = collapsed[id] == true or (autoCollapsible and not expandedCompletedQuests[id]) or false,
                autoCollapsible = autoCollapsible, expandable = true,
                state = completion == -1 and "locked" or ready and "ready" or "active",
                markerType = kind,
                statusText = addon.GetTrackerQuestStatusText(statusMode, completion, timed, frequency, event),
            }
            if completion ~= -1 then
                if not entry.isCollapsed and type(timed) == "number" then entry.timerEnd = timed end
                entry.itemID, entry.itemLink, entry.itemTexture, entry.itemCharges = questItems.GetQuestItem(id, ready)
            end
            if sort == "byComplete" then
                entry.progress = ready and 1 or 0
                if not ready then
                    local objectives = addon.GetFieldQuestObjectives(id, quest, colorMode) or {}
                    entry.progress = GetQuestProgress(objectives)
                    if not entry.isCollapsed then entry.objectives = objectives end
                end
            end
            if origin then
                -- A denied objective field leaves only this distance unknown.
                local target = addon.GetDisplayLocationSource(label, quest)
                local ok, _, _, _, range = pcall(addon.QuestData.GetNearestQuestLocation, target, origin, completion)
                entry.range = ok and range or math.huge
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
    return watched, labels, colorMode
end

local function AddTrackerBranch(list, key, title, depth, count, combatSection, hideCategory)
    local combatCollapsed = key == combatSection
    -- Keep saved collapse choices dormant while their controls are hidden.
    -- Combat minimization temporarily restores the selected disclosure row.
    if hideCategory and not combatCollapsed then return end
    local entry = {
        key = key, text = title, depth = depth, count = count, heading = true,
        expandable = true, isCollapsed = combatCollapsed or SectionStates()[key] == true, combatCollapsed = combatCollapsed,
    }
    list[#list + 1] = entry
    return entry
end

local function StepObjectiveKey(entry, step)
    return entry.key .. ":" .. step.id
end

local function SetChainRow(entry, chain)
    entry.heading, entry.chain = false, chain
    local saved = chain.saved
    -- Older records only carried the journal's expansion choice.
    if saved.trackerCollapsed == nil then saved.trackerCollapsed = saved.collapsed == true end
    entry.isCollapsed = saved.trackerCollapsed == true
    local group = chain.group
    if not group then
        if not entry.isCollapsed then entry.body = chain.status end
        return
    end
    entry.stepCount = group.stepCount
    entry.stepProgress = ("%d/%d"):format(chain.completed, entry.stepCount)
    entry.showCompleted = saved.showCompleted == true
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
            text = addon.GetChainTrackerObjectives(step.id, show, step.name)
        end
        if text then
            entry.stepObjectives = entry.stepObjectives or {}
            entry.stepObjectives[step] = text
        end
    end
    for _, step in ipairs(group.prerequisites) do AddObjectives(step) end
    AddObjectives(group)
end

local function AddChains(list, combatSection, hideCategories)
    local _, _, labels, _, complete = addon.GetTrackerQuestSnapshot(true)
    local states, changed = {}, trackedChains == nil
    for id, label in pairs(labels) do
        local state, verified = addon.GetAcceptedQuestState(id, label.source)
        if not verified then complete = false end
        states[id] = state
        if not changed and cachedQuestStates[id] ~= state then changed = true end
    end
    if not changed then
        for id in pairs(cachedQuestStates) do
            if states[id] == nil then changed = true break end
        end
    end
    -- Recheck on recovery even when the displayed state did not change.
    -- Repeated renders of the same incomplete snapshot can share one build.
    local verified = complete ~= false
    if changed or verified ~= cachedStatesComplete then
        cachedQuestStates, cachedStatesComplete = states, verified
        trackedChains, trackedAttunements = {}, {}
        for _, chain in ipairs(addon.GetTrackedChains()) do
            local target = addon.IsAttunementChain(chain) and trackedAttunements or trackedChains
            target[#target + 1] = chain
        end
    end

    if not list then return #trackedChains > 0 or #trackedAttunements > 0 end
    local function Section(key, label, items)
        if #items == 0 then return end
        local section = AddTrackerBranch(list, key, label, 0, #items, combatSection, hideCategories)
        if section and key == "field:attunements" then section.destination = "attunements" end
        if section and section.isCollapsed then return end
        for _, chain in ipairs(items) do
            local key = "field:chain:" .. chain.key
            local entry = AddTrackerBranch(list, key, chain.label, 1)
            if not section and addon.IsAttunementChain(chain) then entry.destination = "attunements" end
            SetChainRow(entry, chain)
        end
    end
    Section("field:chains", "Tracked Chains", trackedChains)
    Section("field:attunements", "Keys & Attunements", trackedAttunements)
end

local function AddWatchedQuestRows(list, sort, combatSection, hideCategories)
    local watched, labels, colorMode = BuildQuests(sort)
    if #watched == 0 then return end
    local section = AddTrackerBranch(list, "field:quests", "Quests", 0, #watched, combatSection, hideCategories)
    local scope = addon.GetDungeonTrackingScope and addon.GetDungeonTrackingScope()
    if section then
        section.sortable, section.destination, section.body = true, "dungeon", scope
        if section.isCollapsed then return end
    elseif scope then
        list[#list + 1] = {key = "field:scope", text = scope, depth = 1, sortable = true, destination = "dungeon"}
    end
    local group
    for _, entry in ipairs(watched) do
        if sort == "byZone" and (not group or group.text ~= entry.groupName) then
            group = AddTrackerBranch(list, "field:zone:" .. entry.groupName, entry.groupName, 1)
            group.sortable, group.destination = true, "dungeon"
        end
        if not group or not group.isCollapsed then
            entry.depth = group and 2 or 1
            if not entry.isCollapsed and not entry.objectives then
                entry.objectives = addon.GetFieldQuestObjectives(entry.id, labels[entry.id].source, colorMode)
            end
            list[#list + 1] = entry
        end
    end
end

local function AddDungeonRunRows(list, combatSection, portraitColumns, hideCategories)
    local key = "field:run"
    local collapsedRun = key == combatSection or (not hideCategories and SectionStates()[key] == true)
    local run = addon.GetFieldDungeonRun and addon.GetFieldDungeonRun(not collapsedRun)
    if not run then return end
    local section = AddTrackerBranch(list, key, "Dungeon Run", 0, run.count, combatSection, hideCategories)
    if section then
        section.destination = "dungeon"
        if section.isCollapsed then return end
    end
    list[#list + 1] = {key = "field:run:stats", text = run.name, body = run.stats, depth = 1,
        destination = "dungeon", runAreas = run.areas}
    local portraitRow
    for _, boss in ipairs(run.bosses) do
        local index = #list + 1
        portraitRow = portraitRow or {first = index}
        portraitRow.last = index
        list[index] = {
            key = "field:run:boss:" .. boss.key, text = boss.name, state = boss.state,
            bossDungeon = boss.dungeon, bossIndex = boss.bossIndex, firstBossIndex = boss.firstBossIndex,
            portraitRow = portraitRow, displayID = boss.displayID, lootMembers = boss.lootMembers,
            rare = boss.rare, optional = boss.optional, summoned = boss.summoned, spotted = boss.spotted, possible = boss.possible,
        }
        if index - portraitRow.first + 1 == portraitColumns then portraitRow = nil end
    end
end

local function BuildEntries(combatSection, portraitColumns, settings)
    local list = {}
    local root = AddTrackerBranch(list, "field:all", "All objectives", 0, nil, combatSection, not settings.showAllObjectives)
    if root and root.isCollapsed then
        -- Avoid building objectives or portraits merely to check for content.
        local _, _, labels = addon.GetTrackerQuestSnapshot(true)
        for id in pairs(labels) do
            if field:IsWatched(id) then return list end
        end
        if AddChains(nil) or (addon.GetFieldDungeonRun and addon.GetFieldDungeonRun(false)) then return list end
    else
        local hideCategories = settings.showCategoryHeaders == false
        AddWatchedQuestRows(list, field:GetSort(), combatSection, hideCategories)
        AddChains(list, combatSection, hideCategories)
        AddDungeonRunRows(list, combatSection, portraitColumns, hideCategories)
        if #list > (root and 1 or 0) then return list end
    end
    if not settings.showEmptyHeader then return {} end
    root = root or AddTrackerBranch(list, "field:all", "All objectives", 0)
    root.expandable, root.isCollapsed = false, false
    return list
end

function field:GetEntries()
    return entries
end

function field:Toggle(entry)
    if not (entry and entry.expandable) or entry.combatCollapsed or (entry.id and InCombatLockdown()) then return end
    if entry.autoCollapsible then expandedCompletedQuests[entry.id] = entry.isCollapsed or nil end
    if entry.chain then
        entry.chain.saved.trackerCollapsed = not entry.isCollapsed
    elseif entry.heading then
        SectionStates()[entry.key] = not entry.isCollapsed or nil
    else
        collapsed[entry.key] = not entry.isCollapsed
    end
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
    local saved = entry.chain.saved
    saved.showCompleted = not entry.showCompleted or nil
    if saved.showCompleted then saved.trackerCollapsed = false end
    self:Refresh()
    if self.OnExpansionChanged then self.OnExpansionChanged(entry.key) end
end

function field:RevealChain(chain)
    local section = addon.IsAttunementChain(chain) and "field:attunements" or "field:chains"
    local sections = SectionStates()
    if self:GetSetting("showAllObjectives") then sections["field:all"] = nil end
    if self:GetSetting("showCategoryHeaders") then sections[section] = nil end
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

local function DrawRowCount(row, entry, font, size, flags, top, rightInset, maxWidth, showExpandIcons)
    if not row.progress then
        local button = addon.CreateFrame("Button", "FieldTrackerRowProgress", row)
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
    local icon = showExpandIcons and entry.hasCompleted and (entry.showCompleted and collapseIcon or expandIcon) or ""
    local text = entry.stepProgress and (entry.stepProgress .. " complete") or tostring(entry.count)
    label:SetFont(font, math.min(size, math.max(11, size - 2)), flags)
    SetHoverLabel(button, icon .. text, colors.secondary)
    if label:GetUnboundedStringWidth() > maxWidth then
        SetHoverLabel(button, icon .. (text:match("^%d+/%d+") or text), colors.secondary)
    end
    local width = math.min(maxWidth, math.ceil(label:GetUnboundedStringWidth()) + 2)
    button:SetSize(width, math.max(size, math.ceil(label:GetStringHeight())))
    button:SetPoint("TOPRIGHT", row, "TOPRIGHT", -rightInset, -top)
    button:EnableMouse(entry.hasCompleted == true)
    if not entry.hasCompleted then ClearTextHover(button) end
    button:Show()
    return width + 8
end

local function SetTrackerMarker(icon, state, parent, x, top, fontSize, id)
    addon.SetJournalIconTexture(icon, addon.GetJournalIcon(state), id)
    -- Align with the first line even when a title wraps.
    icon:SetPoint("CENTER", parent, "TOPLEFT", x, -top - math.ceil(fontSize / 2))
end

local function NewChainStep(row)
    local line = addon.CreateFrame("Button", "FieldTrackerChainStep", row)
    line:SetScript("OnClick", function(self, button)
        if self.entry.id then
            if field.OnQuestClick then field.OnQuestClick(self.entry, button) end
        elseif button == "LeftButton" then
            OpenRowDetails(self:GetParent())
        end
    end)
    line.icon = line:CreateTexture(nil, "ARTWORK")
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
    local iconSize = math.min(16, size + 4)
    line.icon:SetSize(iconSize, iconSize)
    line.number:SetPoint("TOPLEFT", line, "TOPLEFT", 18, 0)
    line.number:SetWidth(numberWidth)
    line.number:SetText(number and (number .. ".") or "")
    local lineHeight = math.max(iconSize, size, math.ceil(line.number:GetStringHeight()))
    SetTrackerMarker(line.icon, step.state or "available", line, 8, 0, size, step.id)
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

-- The countdown is presentation only. It never participates in objective
-- counts, progress sorting, party progress or quest completion.
local timerRows, timerAlarm, timerBoundary = {}

local function SetQuestTimerText(row, now)
    -- Match QuestInfo's SecondsToTime rounding while keeping the compact clock.
    local seconds = math.max(0, math.floor(row.entry.timerEnd - now))
    if seconds ~= row.timerSeconds then
        row.timerSeconds = seconds
        local clock = ("%02d:%02d"):format(math.floor(seconds / 60), seconds % 60)
        row.questTimer:SetText(row.timerPrefix .. clock)
        row.questTimer:SetTextColor(unpack(seconds <= 30 and colors.warning or colors.active))
    end
    if seconds > 0 then return row.entry.timerEnd - seconds end
end

local iconColumnWidth = 18
local function DrawQuestTimer(row, inset, width, height, font, size, flags, itemReserve, itemBottom)
    if not row.entry.timerEnd then
        if row.questTimer then
            row.questTimer:Hide()
            row.questTimerIcon:Hide()
        end
        return height
    end
    if not row.questTimer then
        local icon = row:CreateTexture(nil, "ARTWORK")
        icon:SetSize(14, 14)
        addon.SnapJournalTexture(icon)
        addon.SetJournalIconTexture(icon, addon.GetJournalIcon("watch"))
        row.questTimerIcon = icon
        row.questTimer = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        row.questTimer:SetJustifyH("LEFT")
        row.questTimer:SetWordWrap(false)
    end
    local lineHeight = math.max(size, 12)
    row.questTimerIcon:SetPoint("CENTER", row, "TOPLEFT", inset + iconColumnWidth / 2, -height - lineHeight / 2)
    row.questTimerIcon:Show()
    local label = row.questTimer
    label:SetFont(font, size, flags)
    label:SetPoint("TOPLEFT", row, "TOPLEFT", inset + iconColumnWidth, -height)
    local available = math.max(1, width - iconColumnWidth - (height < itemBottom and itemReserve or 0))
    label:SetWidth(available)
    -- Reserve the digits first, even at maximum font size beside a quest item.
    label:SetText("Time left: 88:88")
    row.timerPrefix = label:GetUnboundedStringWidth() <= available and "Time left: " or ""
    row.timerSeconds = nil
    SetQuestTimerText(row, GetTime())
    label:Show()
    timerRows[row] = true
    return height + math.max(lineHeight, math.ceil(label:GetStringHeight())) + 2
end

local function NextQuestTimerBoundary(now)
    if not next(timerRows) or not frame:IsVisible() then return end
    local earliest
    local top, bottom = scroll:GetTop(), scroll:GetBottom()
    for row in pairs(timerRows) do
        local y, base = row.questTimer:GetTop(), row.questTimer:GetBottom()
        if not (top and bottom and y and base) or (y > bottom and base < top) then
            local boundary = SetQuestTimerText(row, now)
            if boundary and (not earliest or boundary < earliest) then earliest = boundary end
        end
    end
    return earliest
end

local function SyncQuestTimers()
    local now = GetTime()
    local boundary = NextQuestTimerBoundary(now)
    if timerBoundary == boundary then return end
    if timerAlarm then timerAlarm:Cancel() end
    timerAlarm, timerBoundary = nil, boundary
    if boundary then
        -- Wake just after the next displayed second changes, even after a late frame.
        timerAlarm = C_Timer.NewTimer(boundary - now + 0.001, function()
            timerAlarm, timerBoundary = nil, nil
            SyncQuestTimers()
        end)
    end
end

frame:HookScript("OnHide", SyncQuestTimers)
frame:HookScript("OnShow", SyncQuestTimers)
scroll:HookScript("OnVerticalScroll", SyncQuestTimers)

local function DrawQuestObjectives(row, objectives, inset, width, height, font, size, flags, itemReserve, itemBottom)
    local lines = row.objectiveLines
    if not lines then
        if not objectives then return height end
        lines = {}
        row.objectiveLines = lines
    end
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
        local lineHeight = size
        if marker ~= nil then
            lineHeight = math.max(lineHeight, 12)
            icon:SetFont(font, 12, flags)
            icon:SetText(marker and completedObjectiveIcon or pendingObjectiveIcon)
            icon:SetPoint("CENTER", row, "TOPLEFT", inset + iconColumnWidth / 2, -height - lineHeight / 2)
        end
        icon:SetShown(marker ~= nil)
        label:SetFont(font, size, flags)
        label:SetPoint("TOPLEFT", row, "TOPLEFT", inset + iconColumnWidth, -height)
        local rightInset = height < itemBottom and itemReserve or 0
        label:SetWidth(math.max(1, width - iconColumnWidth - rightInset))
        label:SetText(objective.text)
        label:Show()
        height = height + math.max(lineHeight, math.ceil(label:GetStringHeight())) + 2
    end
    for i = (objectives and #objectives or 0) + 1, #lines do
        lines[i].icon:Hide()
        lines[i].label:Hide()
    end
    return height
end

local whiteText = {1, 1, 1}
local function DrawRow(row, entry, width, size, bodySize, focusId, layout)
    if entry.id or entry.heading then
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    else
        row:RegisterForClicks("LeftButtonUp")
    end
    row.entry = entry
    row:SetWidth(width)
    local depth = entry.depth or 0
    local isBanner = entry.heading == true and depth == 0
    local inset = depth * 11 + (isBanner and 9 or 5)
    local artInset = isBanner and layout.showHeaderArt and 12 or 0
    local padding = isBanner and 6 or 3
    local titleTop = padding + (row == header and 2 or 0)
    local font, _, flags = GameFontHighlight:GetFont()
    local reserve = 0
    local rightInset = 6
    if entry.stepProgress or (entry.count ~= nil and layout.showCategoryCounts) then
        local titleInset = inset + artInset
        if artInset > 0 then rightInset = titleInset end
        reserve = DrawRowCount(row, entry, font, size, flags, titleTop, rightInset,
            math.max(1, math.floor((width - titleInset - rightInset) / 2)), layout.showExpandIcons)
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
        SetTrackerMarker(row.statusIcon, entry.state, row, inset + 8, titleTop, size, entry.id)
        row.statusIcon:Show()
        inset = inset + 20
    elseif row.statusIcon then
        row.statusIcon:Hide()
    end
    local textWidth = math.max(20, width - inset - rightInset - reserve)
    local itemReserve, itemHeight = questItems:LayoutIcon(row, entry, titleTop, reserve)
    local itemBottom = titleTop + itemHeight
    local title = entry.text
    if entry.statusText then title = title .. " " .. entry.statusText end
    local titleOffset = artInset
    local sign = layout.showExpandIcons and entry.expandable and not entry.state
        and (entry.isCollapsed and expandIcon or collapseIcon)
    -- Keep icon metrics out of the heading line, including on pooled rows.
    if sign and entry.heading then
        if not row.headerSign then
            row.headerSign = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            row.headerSign:SetTextColor(unpack(colors.heading))
        end
        row.headerSign:SetFont(font, signSize, flags)
        row.headerSign:SetText(sign)
        row.headerSign:SetPoint("LEFT", row, "TOPLEFT", inset + artInset, -titleTop - math.max(size, signSize) / 2)
        row.headerSign:Show()
        titleOffset = titleOffset + signSize + 4
    else
        if row.headerSign then row.headerSign:Hide() end
        if sign then title = sign .. title end
    end
    row.title:SetFont(font, size, flags)
    row.title:SetMaxLines(entry.statusText and 0 or 2)
    row.title:SetWidth(math.max(20, textWidth - itemReserve - titleOffset))
    local titleColor = entry.heading and colors.heading or (entry.id or entry.chain) and colors.questTitle or whiteText
    if entry.id and entry.id == focusId then
        titleColor = colors.active
    elseif entry.titleColor then
        titleColor = entry.titleColor
    end
    SetHoverLabel(row, title, titleColor)
    local labelHeight = math.ceil(row.title:GetStringHeight())
    local titleHeight = entry.heading and math.max(labelHeight, signSize) or labelHeight
    if entry.state then titleHeight = math.max(titleHeight, 16) end
    if reserve > 0 then titleHeight = math.max(titleHeight, row.progress:GetHeight()) end
    local centerOffset = entry.heading and math.floor((titleHeight - labelHeight) / 2) or 0
    row.title:SetPoint("TOPLEFT", inset + titleOffset, -titleTop - centerOffset)
    local height = titleHeight + (isBanner and padding * 2 or 7)
    local headingHeight = height
    DrawHeaderArt(row, isBanner and layout.showHeaderArt, height)
    row.selectionFill:SetAlpha(isBanner and 0.65 or 1)
    row.body:SetShown(entry.body ~= nil)
    if entry.body then
        local bodyInset = entry.state and 0 or 10
        row.body:SetFont(font, bodySize, flags)
        row.body:SetWidth(math.max(20, textWidth - bodyInset))
        row.body:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", bodyInset - titleOffset, isBanner and -padding - 2 or -2)
        row.body:SetText(entry.body)
        if entry.key == "field:run:stats" then
            runText = row.body
            row.body:SetMaxLines(2)
            height = height + math.max(math.ceil(row.body:GetStringHeight()), bodySize * 2) + 2
        else
            row.body:SetMaxLines(0)
            height = height + math.ceil(row.body:GetStringHeight()) + (isBanner and 5 or 2)
        end
    end
    height = DrawQuestTimer(row, inset, textWidth, height, font, bodySize, flags, itemReserve, itemBottom)
    height = DrawQuestObjectives(row, entry.objectives, inset, textWidth, height, font, bodySize, flags,
        itemReserve, itemBottom)
    height = DrawChainSteps(row, entry, width, height, font, bodySize, flags)
    if itemHeight > 0 then height = math.max(height, itemBottom + 2) end
    row:SetHitRectInsets(0, 0, 0, entry.chain and height - headingHeight or 0)
    SetRowMouseEnabled(row, InCombatLockdown())
    row:SetHeight(height)
    row:Show()
    rowsByKey[entry.key] = row
    addon.SetJournalSelected(row, entry.key == selectedRowKey)
    return height
end

local function SetRarePortraitBlink(button, active)
    local blink = button.portraitBlink
    if active then
        if not blink then
            blink = button.portrait:CreateAnimationGroup()
            blink:SetLooping("BOUNCE")
            local fade = blink:CreateAnimation("Alpha")
            fade:SetFromAlpha(1)
            fade:SetToAlpha(0.25)
            fade:SetDuration(0.4)
            fade:SetSmoothing("IN_OUT")
            button.portraitBlink = blink
        end
        if not blink:IsPlaying() then blink:Play() end
    elseif blink and blink:IsPlaying() then
        blink:Stop()
    end
end

local function NewBossPortrait()
    local button = addon.CreateFrame("Button", "FieldTrackerBossPortrait", content)
    button:SetSize(portraitSize, portraitSize)
    button:RegisterForClicks("LeftButtonUp")
    local maskPath = "Interface\\Masks\\CircleMaskScalable"
    local rimMask = button:CreateMaskTexture()
    rimMask:SetTexture(maskPath, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    rimMask:SetAllPoints(button)
    local border = button:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints()
    border:SetColorTexture(1, 1, 1, 1)
    border:AddMaskTexture(rimMask)
    button.rim = border
    local portrait = button:CreateTexture(nil, "ARTWORK")
    portrait:SetPoint("TOPLEFT", 2, -2)
    portrait:SetPoint("BOTTOMRIGHT", -2, 2)
    local portraitMask = button:CreateMaskTexture()
    portraitMask:SetTexture(maskPath, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    portraitMask:SetAllPoints(portrait)
    local backing = button:CreateTexture(nil, "BACKGROUND", nil, 2)
    backing:SetAllPoints(portrait)
    backing:SetColorTexture(0.08, 0.055, 0.034, 1)
    backing:AddMaskTexture(portraitMask)
    portrait:AddMaskTexture(portraitMask)
    addon.SnapJournalTexture(portrait)
    button.portrait = portrait
    local selected = button:CreateTexture(nil, "BACKGROUND", nil, 1)
    selected:SetAllPoints()
    selected:SetColorTexture(1, 1, 1, 1)
    selected:AddMaskTexture(rimMask)
    selected:Hide()
    button.selectionFill = selected
    local badge = addon.CreateFrame("Frame", "FieldTrackerBossBadge", button)
    badge:SetSize(18, 18)
    badge:SetPoint("BOTTOMRIGHT", 0, 0)
    local badgeMask = badge:CreateMaskTexture()
    badgeMask:SetTexture(maskPath, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    badgeMask:SetAllPoints(badge)
    local badgeBacking = badge:CreateTexture(nil, "BACKGROUND")
    badgeBacking:SetAllPoints()
    badgeBacking:SetColorTexture(0.06, 0.045, 0.03, 0.95)
    badgeBacking:AddMaskTexture(badgeMask)
    local check = badge:CreateTexture(nil, "ARTWORK")
    check:SetAllPoints()
    addon.SetJournalIconTexture(check, addon.GetJournalIcon("completed"))
    button.check = badge
    button:SetScript("OnClick", OpenRowDetails)
    button:SetScript("OnEnter", function(self)
        if not GameTooltip or GameTooltip:IsForbidden() then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(self.entry.text)
        local status = self.entry.state == "completed" and "Defeated" or self.entry.spotted and "Spotted alive"
            or self.entry.possible and "Possible sighting" or "Not defeated"
        local kind = self.entry.rare and "Rare" or self.entry.optional and "Optional"
        if self.entry.summoned then kind = kind and ("Summoned · " .. kind) or "Summoned" end
        GameTooltip:AddLine(kind and (kind .. " · " .. status) or status, unpack(colors.secondary))
        if not InCombatLockdown() then
            GameTooltip:AddLine(self.entry.bossIndex and "Click for loot" or "Click for bosses", 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    local function HideTooltip(self)
        if GameTooltip and not GameTooltip:IsForbidden() and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    button:SetScript("OnLeave", HideTooltip)
    button:SetScript("OnShow", function(self)
        SetRarePortraitBlink(self, self.entry and (self.entry.spotted or self.entry.possible))
    end)
    button:SetScript("OnHide", function(self)
        HideTooltip(self)
        SetRarePortraitBlink(self, false)
    end)
    addon.HookJournalRowHover(button, function(self)
        if field.OnHoverRow then field.OnHoverRow(self.entry) end
    end)
    return button
end

local function UpdateBossPortraits()
    if bossPortraitCount == 0 then return end
    local top = scroll:GetVerticalScroll()
    local bottom = top + scroll:GetHeight()
    for i = 1, bossPortraitCount do
        local button = bossPortraits[i]
        local displayID = button.entry.displayID or false
        if button.y < bottom and button.y + portraitSize > top and button.displayID ~= displayID then
            if not addon.TrySetJournalBossPortrait(button.portrait, displayID) then
                addon.SetJournalIconTexture(button.portrait, addon.GetJournalIcon("boss"))
            end
            button.displayID = displayID
        end
    end
end
scroll:HookScript("OnVerticalScroll", UpdateBossPortraits)

local function DrawBossPortrait(button, entry, column, y, combat)
    button.entry, button.y = entry, y
    button:SetPoint("TOPLEFT", portraitInset + column * portraitStep, -y)
    local defeated = entry.state == "completed"
    if defeated then
        button.rim:SetVertexColor(unpack(colors.completed))
        button.selectionFill:SetVertexColor(0.72, 1, 0.74)
    elseif entry.summoned then
        button.rim:SetVertexColor(0.22, 0.64, 1)
        button.selectionFill:SetVertexColor(0.66, 0.86, 1)
    elseif entry.rare or entry.optional then
        if entry.spotted then button.rim:SetVertexColor(0.94, 0.72, 1)
        else button.rim:SetVertexColor(0.66, 0.47, 0.85) end
        button.selectionFill:SetVertexColor(0.90, 0.74, 1)
    else
        button.rim:SetVertexColor(0.56, 0.39, 0.22)
        button.selectionFill:SetVertexColor(1, 0.79, 0.37)
    end
    button.portrait:SetDesaturated(defeated)
    button.portrait:SetAlpha(defeated and 0.80 or 1)
    button.check:SetShown(defeated)
    button:SetMouseClickEnabled(not combat)
    button:Show()
    SetRarePortraitBlink(button, entry.spotted or entry.possible)
    rowsByKey[entry.key] = button
    addon.SetJournalSelected(button, entry.key == selectedRowKey)
end

function field:UpdateRunStats(text, reputationChanged)
    if not runText then return end
    if runText:GetText() ~= text then runText:SetText(text) end
    if reputationChanged and GameTooltip and not GameTooltip:IsForbidden() and GameTooltip:IsOwned(runText:GetParent()) then
        ShowRunReputation(runText:GetParent())
    end
end

function field:HasVisibleRunStats()
    if not (runText and runText:IsVisible()) then return end
    local top, bottom = runText:GetTop(), runText:GetBottom()
    local scrollTop, scrollBottom = scroll:GetTop(), scroll:GetBottom()
    return top and bottom and scrollTop and scrollBottom and top > scrollBottom and bottom < scrollTop
end

local hiddenTrackerParent

local function SuppressTracker(tracker)
    if not tracker then return end
    if not hiddenTrackerParent then
        hiddenTrackerParent = addon.CreateFrame("Frame", "HiddenTrackerHost", UIParent)
        hiddenTrackerParent:SetAllPoints(UIParent)
        hiddenTrackerParent:Hide()
    end
    -- The tracker can call Show during combat. Its rows must still stay out of mouse hit tests.
    if tracker:GetParent() ~= hiddenTrackerParent then tracker:SetParent(hiddenTrackerParent) end
    if tracker:IsShown() then tracker:Hide() end
end

local function SuppressOtherTrackers()
    if InCombatLockdown() or not field:IsAvailable() then return end
    SuppressTracker(Questie_BaseFrame)
    SuppressTracker(ObjectiveTrackerFrame)
end

local visibleFields = {"key", "text", "titleColor", "depth", "count", "heading", "expandable", "isCollapsed", "state", "markerType",
    "statusText", "chain", "stepProgress", "hasCompleted", "showCompleted", "combatCollapsed",
    "itemID", "itemLink", "itemTexture", "itemCharges", "displayID", "rare", "optional", "summoned", "spotted", "possible"}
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
        if (entry.timerEnd ~= nil) ~= (previous[i].timerEnd ~= nil) then return false end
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
    local settings = GetLayoutSettings()
    local scale, combat = frame:GetEffectiveScale(), InCombatLockdown()
    if combat and settings.combatMode == "hide" then
        frame:Hide()
        lastRender = nil
        return
    end
    local combatSection = combat and settings.combatMode == "minimize"
        and combatOptions.combatSection[GetCombatOptionIndex("combatSection", settings.combatSection)][1] or nil
    if combatSection and combatScroll == nil then combatScroll = scroll:GetVerticalScroll() end
    local previous = entries
    local width, maxHeight = TrackerDimensions()
    local portraitWidth = width - 12 - 2 * portraitInset
    local portraitColumns = math.max(1, math.floor((portraitWidth + portraitGap) / portraitStep))
    entries = BuildEntries(combatSection, portraitColumns, settings)
    local showHeaderArt = settings.showHeaderArt ~= false
    local showCategoryCounts = settings.showCategoryCounts ~= false
    local showExpandIcons = settings.showExpandIcons ~= false
    local headerSize = GetNumericLayoutSetting("headerFont")
    local categorySize = GetNumericLayoutSetting("categoryHeadingFont")
    local questNameSize = GetNumericLayoutSetting("questNameFont")
    local objectiveSize = GetNumericLayoutSetting("objectiveFont")
    local focusId = addon.GetDisplayedTrackerFocusID()
    local backgroundOpacity = settings.background == true and GetNumericLayoutSetting("backgroundOpacity") / 100 or 0
    local borderOpacity = settings.border ~= false and backgroundOpacity or 0
    if lastRender and lastRender.width == width and lastRender.maxHeight == maxHeight
        and lastRender.headerSize == headerSize and lastRender.categorySize == categorySize
        and lastRender.questNameSize == questNameSize and lastRender.objectiveSize == objectiveSize
        and lastRender.scale == scale and lastRender.focusId == focusId and lastRender.backgroundOpacity == backgroundOpacity
        and lastRender.showHeaderArt == showHeaderArt and lastRender.showCategoryCounts == showCategoryCounts
        and lastRender.showExpandIcons == showExpandIcons
        and lastRender.borderOpacity == borderOpacity and lastRender.combat == combat and SameVisibleEntries(previous) then
        for _, entry in ipairs(entries) do
            rowsByKey[entry.key].entry = entry
            if entry.key == "field:run:stats" then field:UpdateRunStats(entry.body) end
        end
        AnchorFrame()
        SyncQuestTimers()
        return
    end
    lastRender = {width = width, maxHeight = maxHeight, scale = scale,
        showHeaderArt = showHeaderArt, showCategoryCounts = showCategoryCounts, showExpandIcons = showExpandIcons,
        headerSize = headerSize, categorySize = categorySize, questNameSize = questNameSize, objectiveSize = objectiveSize,
        focusId = focusId, backgroundOpacity = backgroundOpacity, borderOpacity = borderOpacity, combat = combat}
    wipe(rowsByKey)
    wipe(timerRows)
    questItems:ResetIcons()
    runText = nil
    frame:SetBackdropColor(0.065, 0.047, 0.03, backgroundOpacity)
    frame:SetBackdropBorderColor(0.62, 0.43, 0.24, borderOpacity)
    frame:SetWidth(width)
    local headerHeight = 0
    local hasHeader = entries[1] and entries[1].key == "field:all"
    if hasHeader then
        headerHeight = DrawRow(header, entries[1], width - 12, headerSize, objectiveSize, focusId, lastRender)
    else
        header:Hide()
    end
    local contentHeight, rowCount, portraitCount = 0, 0, 0
    for index = hasHeader and 2 or 1, #entries do
        local entry = entries[index]
        local row = entry.portraitRow
        if row then
            portraitCount = portraitCount + 1
            local button = bossPortraits[portraitCount] or NewBossPortrait()
            bossPortraits[portraitCount] = button
            DrawBossPortrait(button, entry, index - row.first, contentHeight, combat)
            if index == row.last then contentHeight = contentHeight + portraitStep end
        else
            rowCount = rowCount + 1
            local button = rows[rowCount] or NewRow(content)
            rows[rowCount] = button
            button:SetPoint("TOPLEFT", 0, -contentHeight)
            local titleSize = entry.id and questNameSize or categorySize
            contentHeight = contentHeight + DrawRow(button, entry, width - 12, titleSize, objectiveSize, focusId, lastRender)
                + (entry.heading and 2 or 0)
        end
    end
    for index = rowCount + 1, #rows do rows[index]:Hide() end
    for index = portraitCount + 1, bossPortraitCount do bossPortraits[index]:Hide() end
    bossPortraitCount = portraitCount
    content:SetSize(width - 12, math.max(1, contentHeight))
    scroll:SetPoint("TOPLEFT", 6, -headerHeight - 5)
    local visibleHeight = math.max(1, math.min(contentHeight, maxHeight - headerHeight - 10))
    scroll:SetSize(width - 12, visibleHeight)
    scroll:UpdateScrollChildRect()
    local scrollOffset = (not combat and combatScroll) or scroll:GetVerticalScroll()
    scroll:SetVerticalScroll(math.min(scrollOffset, scroll:GetVerticalScrollRange()))
    if not combat then combatScroll = nil end
    scroll:SetShown(contentHeight > 0)
    frame:SetHeight(headerHeight + visibleHeight + 10)
    AnchorFrame()
    frame:SetShown(#entries > 0)
    SyncQuestTimers()
    UpdateBossPortraits()
    questItems:SyncButtons()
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

local pendingAcceptedQuests = {}
local acceptanceCheckQueued
local acceptanceCheckInterval = 0.25
local acceptanceCheckAttempts = 8

local function RecheckAcceptedQuests()
    acceptanceCheckQueued = nil
    if not next(pendingAcceptedQuests) then return end

    local snapshot
    if field:IsAvailable() and addon.IsQuestieReady() then
        -- QUEST_ACCEPTED can arrive before the client exposes the new quest log row.
        questSnapshot = nil
        local _, _, labels = addon.GetTrackerQuestSnapshot(true)
        snapshot = labels
    end
    local changed
    for id, pending in pairs(pendingAcceptedQuests) do
        local label, previous = snapshot and snapshot[id], pending.label
        -- Show native rows promptly, but keep the bounded retry alive for
        -- Questie's late record, which enables actions such as focus.
        if label and (not previous or label.source or label.name ~= previous.name
            or label.level ~= previous.level or label.zoneName ~= previous.zoneName) then
            changed = true
            pending.label = label
        end
        pending.remaining = pending.remaining - 1
        if (label and label.source) or pending.remaining == 0 then pendingAcceptedQuests[id] = nil end
    end
    if changed then
        if addon.QueueDungeonTracking then addon.QueueDungeonTracking() end
        field:QueueRefresh()
    end
    if next(pendingAcceptedQuests) then
        acceptanceCheckQueued = true
        C_Timer.After(acceptanceCheckInterval, RecheckAcceptedQuests)
    end
end

local events = addon.CreateFrame("Frame", "FieldTrackerEvents")
local questDataEvents = {
    PLAYER_ENTERING_WORLD = true,
    QUEST_ACCEPTED = true,
    QUEST_LOG_UPDATE = true,
    QUEST_WATCH_UPDATE = true,
    QUEST_WATCH_LIST_CHANGED = true,
    QUEST_REMOVED = true,
    QUEST_TURNED_IN = true,
    PLAYER_LEVEL_UP = true,
}
for _, event in ipairs({"ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "LOADING_SCREEN_ENABLED",
    "GROUP_ROSTER_UPDATE", "GROUP_LEFT", "QUEST_ACCEPTED", "QUEST_LOG_UPDATE",
    "QUEST_WATCH_UPDATE", "QUEST_WATCH_LIST_CHANGED", "QUEST_REMOVED", "QUEST_TURNED_IN", "PLAYER_LEVEL_UP", "UPDATE_FACTION",
    "BAG_UPDATE_DELAYED", "ZONE_CHANGED_NEW_AREA", "SUPER_TRACKING_CHANGED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED", "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED", "EDIT_MODE_LAYOUTS_UPDATED"}) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event, name)
    if event == "PLAYER_LEAVING_WORLD" or event == "LOADING_SCREEN_ENABLED" then
        addon.ProtectQuestTurnIns()
        return
    end
    if event == "GROUP_ROSTER_UPDATE" or event == "GROUP_LEFT" then
        UpdatePartyRoster()
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        addon.QuestData.ResetAreaNames()
        UpdatePartyRoster()
    end
    if event == "ADDON_LOADED" then
        if name == addonName or name == "Blizzard_ObjectiveTracker" then SuppressOtherTrackers() end
        return
    end
    if questDataEvents[event] then questSnapshot = nil end
    -- Recheck bag-dependent map totals without refreshing the quest log.
    if event == "BAG_UPDATE_DELAYED" then
        snapshotRevision = snapshotRevision + 1
        if addon.ResetObjectiveLocationCache then addon.ResetObjectiveLocationCache(true) end
    end
    if event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" or event == "QUEST_TURNED_IN" then
        addon.ResetQuestTurnIn(name)
        -- A repeat acceptance must not inherit the previous objective rows
        -- while the next snapshot is pending. Only change our own copy.
        if type(name) == "number" and not (issecretvalue and issecretvalue(name)) then
            if questSources then questSources[name] = nil end
            if nativeFallback then nativeFallback[name] = nil end
        end
    elseif event == "PLAYER_ENTERING_WORLD" or event == "QUEST_LOG_UPDATE" then
        addon.RecoverQuestTurnIns()
    end
    if type(name) == "number" and not (issecretvalue and issecretvalue(name)) and name > 0 then
        if event == "PLAYER_LEVEL_UP" then
            addon.lastLevelUp = name
        elseif event == "QUEST_ACCEPTED" and field:IsAvailable() then
            pendingAcceptedQuests[name] = {remaining = acceptanceCheckAttempts}
            if not acceptanceCheckQueued then
                acceptanceCheckQueued = true
                C_Timer.After(acceptanceCheckInterval, RecheckAcceptedQuests)
            end
        elseif event == "QUEST_REMOVED" or event == "QUEST_TURNED_IN" then
            pendingAcceptedQuests[name] = nil
            expandedCompletedQuests[name] = nil
        end
    end
    if event == "QUEST_TURNED_IN" or event == "UPDATE_FACTION" or event == "PLAYER_LEVEL_UP"
        or event == "PLAYER_ENTERING_WORLD" then field:InvalidateChains() end
    if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED" then SuppressOtherTrackers() end
    if event == "PLAYER_REGEN_DISABLED" and frame:IsShown() then
        FinishDrag()
        field:Select(nil)
        for _, row in ipairs(rows) do SetRowMouseEnabled(row, true) end
        for i = 1, bossPortraitCount do bossPortraits[i]:SetMouseClickEnabled(false) end
    end
    field:QueueRefresh()
end)
-- Edit Mode can restore the native tracker's parent while applying or leaving a layout.
-- Queue the refresh so Blizzard finishes positioning its frames first.
if EventRegistry then
    EventRegistry:RegisterCallback("EditMode.SavedLayouts", field.QueueRefresh, field)
    EventRegistry:RegisterCallback("EditMode.Exit", field.QueueRefresh, field)
end
if Questie.API and Questie.API.RegisterOnReady then
    Questie.API.RegisterOnReady(function()
        -- Questie creates its optional tracker before announcing readiness.
        -- The hidden parent keeps subsequent Show calls off screen.
        SuppressOtherTrackers()
        field:QueueRefresh()
    end)
end
if Questie.API and Questie.API.RegisterForQuestUpdates then
    Questie.API.RegisterForQuestUpdates(function()
        questSnapshot = nil
        field:QueueRefresh()
    end)
end
