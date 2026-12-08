local _, addon = ...

local questLog = C_QuestLog or {}
local readyForTurnIn = questLog.ReadyForTurnIn or questLog.IsComplete
local atMaxLevel = GameRulesUtil and GameRulesUtil.IsPlayerAtEffectiveMaxLevel or IsPlayerAtEffectiveMaxLevel
local xpDisabled = CPAPI and CPAPI.IsXPUserDisabled or IsXPUserDisabled
local formatNumber = BreakUpLargeNumbers or tostring
local colors = addon.JournalColors
local earnedColor = {0.64, 0.30, 0.80}
local readyColor = {0.97, 0.75, 0.25}
local incompleteColor = {0.64, 0.40, 0.19}
local restedColor = {0.31, 0.67, 1}

local function GetPublicValue(value)
    if not (issecretvalue and issecretvalue(value)) then return value end
end

local function ScanQuests(requests)
    local ready, total, readyEstimated, totalEstimated = 0, 0, false, false
    local seen = {}
    local index = 1
    while questLog.GetInfo do
        local info = questLog.GetInfo(index)
        if not (issecretvalue and issecretvalue(info)) and info == nil then break end
        info = GetPublicValue(info)
        local id = info and GetPublicValue(info.questID)
        if type(id) == "number" and id > 0 and not seen[id] and not GetPublicValue(info.isHeader)
            and not GetPublicValue(info.isHidden) and not (questLog.IsFailed and GetPublicValue(questLog.IsFailed(id))) then
            seen[id] = true
            local reward, estimated, needsData = addon.GetQuestRewardXP(id)
            total = total + reward
            totalEstimated = totalEstimated or estimated or needsData
            if readyForTurnIn and GetPublicValue(readyForTurnIn(id)) then
                ready = ready + reward
                readyEstimated = readyEstimated or estimated or needsData
            end
            if needsData and questLog.RequestLoadQuestByID and not requests[id] then
                requests[id] = true
                pcall(questLog.RequestLoadQuestByID, id)
            end
        end
        index = index + 1
    end
    return ready, total, readyEstimated, totalEstimated
end

local function ProgressPercent(value, maximum)
    return value >= maximum and 100 or math.min(99.9, value * 100 / maximum)
end

local function FormatForecast(current, maximum, reward, estimated)
    if reward == 0 then return estimated and "Pending" or "0 XP" end
    local projected = current + reward
    local target = projected >= maximum and "Level up" or ("%.1f%%"):format(ProgressPercent(projected, maximum))
    return ("%s%s XP (%s)"):format(estimated and "~" or "+", formatNumber(reward), target)
end

local function CreateTrack(parent)
    if ColoredProgressBarMixin then
        local bar = CreateFrame("Frame", nil, parent, "ColoredProgressBarTemplate")
        for _, region in ipairs({bar:GetRegions()}) do
            if bar.FillArea and bar.Mask and region.SetTextureSliceMargins and region.GetAtlas
                and region:GetAtlas() == "common-stat-bar-BG" then
                -- Keep the caps fixed and widen only the center of the native reputation track.
                region:SetTextureSliceMargins(14, 0, 14, 0)
                return bar, bar.FillArea
            end
        end
        bar:Hide()
    end

    local bar = CreateFrame("Frame", nil, parent)
    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("LEFT", 5, 0)
    track:SetPoint("RIGHT", -5, 0)
    track:SetHeight(17)
    track:SetColorTexture(0.35, 0.24, 0.13)
    local area = CreateFrame("Frame", nil, bar)
    area:SetPoint("TOPLEFT", 6, 0)
    area:SetPoint("BOTTOMRIGHT", -6, 0)
    local background = bar:CreateTexture(nil, "BACKGROUND", nil, 1)
    background:SetPoint("LEFT", area, "LEFT")
    background:SetPoint("RIGHT", area, "RIGHT")
    background:SetHeight(15)
    background:SetColorTexture(0.10, 0.07, 0.05)
    return bar, area
end

local barTop, barHeight = 20, 29

local function CreateForecastTrack(parent, top)
    local bar, area = CreateTrack(parent)
    bar:SetPoint("TOPLEFT", 5, -top)
    bar:SetPoint("TOPRIGHT", -5, -top)
    bar:SetHeight(barHeight)
    bar:EnableMouse(false)
    area:EnableMouse(false)
    return bar, area
end

local function CreateSegment(bar, area, color)
    local fill = bar:CreateTexture(nil, "ARTWORK", nil, 1)
    fill:SetHeight(15)
    if bar.Mask then
        fill:SetAtlas("common-stat-bar-white")
        fill:SetVertexColor(unpack(color))
        fill:AddMaskTexture(bar.Mask)
    else
        local red, green, blue = unpack(color)
        fill:SetColorTexture(1, 1, 1)
        fill:SetGradient("VERTICAL", CreateColor(red * 0.72, green * 0.72, blue * 0.72), CreateColor(red, green, blue))
    end
    fill:Hide()

    return function(left, right)
        local width = area:GetWidth()
        local pixels = width * (right - left)
        fill:SetShown(pixels > 0)
        if pixels > 0 then
            fill:SetPoint("LEFT", area, "LEFT", width * left, 0)
            fill:SetWidth(pixels)
            if bar.Mask then fill:SetTexCoord(left, right, 1, 0) end
        end
    end
end

local function CreateProgressBars(parent)
    local bar, area = CreateForecastTrack(parent, barTop)
    local questBar, questArea = CreateForecastTrack(parent, barTop + barHeight)
    local drawEarned = CreateSegment(bar, area, earnedColor)
    local drawRested = CreateSegment(bar, area, restedColor)
    local drawReady = CreateSegment(questBar, questArea, readyColor)
    local drawIncomplete = CreateSegment(questBar, questArea, incompleteColor)
    local tick = bar:CreateTexture(nil, "OVERLAY")
    tick:SetSize(1, 15)
    tick:SetTexture("Interface\\Buttons\\WHITE8X8")
    tick:SetVertexColor(0.96, 0.85, 1)
    if bar.Mask then tick:AddMaskTexture(bar.Mask) end
    tick:Hide()

    local current = {0, 0, 0, 0}
    local start, target, elapsed
    local function Draw()
        local earned, rested, ready, total = unpack(current)
        drawEarned(0, earned)
        drawRested(earned, rested)
        drawReady(earned, ready)
        drawIncomplete(ready, total)
        tick:SetShown(area:GetWidth() > 0 and earned > 0 and earned < 1)
        tick:SetPoint("CENTER", area, "LEFT", area:GetWidth() * earned, 0)
    end
    area:HookScript("OnSizeChanged", Draw)
    questArea:HookScript("OnSizeChanged", Draw)

    local function Animate(self, delta)
        elapsed = elapsed + delta
        local fraction = math.min(1, elapsed / 0.32)
        local weight = 1 - (1 - fraction) ^ 3
        for i = 1, #current do current[i] = start[i] + (target[i] - start[i]) * weight end
        Draw()
        if fraction == 1 then self:SetScript("OnUpdate", nil) end
    end

    local function Update(earned, ready, total, restedXP, maximum, snap)
        local earnedEnd = math.min(1, earned / maximum)
        local readyEnd = math.min(1, (earned + ready) / maximum)
        local totalEnd = math.min(1, (earned + total) / maximum)
        local restedEnd = math.min(1, (earned + restedXP) / maximum)
        if not snap and target and earnedEnd == target[1] and restedEnd == target[2]
            and readyEnd == target[3] and totalEnd == target[4] then return end
        target = {earnedEnd, restedEnd, readyEnd, totalEnd}
        if snap or not start then
            current, start = {unpack(target)}, {unpack(target)}
            bar:SetScript("OnUpdate", nil)
            Draw()
        else
            start, elapsed = {unpack(current)}, 0
            bar:SetScript("OnUpdate", Animate)
        end
    end
    return Update, questBar
end

local function CreatePanelBackground(frame)
    local border = frame:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints()
    border:SetColorTexture(0.36, 0.25, 0.14, 0.95)
    addon.SnapJournalTexture(border)
    local background = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    background:SetColorTexture(0.115, 0.08, 0.05)
    addon.SnapJournalTexture(background)

    return function()
        local snapSize = PixelUtil and PixelUtil.GetNearestPixelSize
        local inset = snapSize and snapSize(0, frame:GetEffectiveScale(), 1) or 1
        background:SetPoint("TOPLEFT", inset, -inset)
        background:SetPoint("BOTTOMRIGHT", -inset, inset)
    end
end

local function CreateForecastLabel(frame, text, offsetY, offsetX, right, font, color)
    local label = frame:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    local point = right and "TOPRIGHT" or "TOPLEFT"
    label:SetPoint(point, offsetX, -offsetY)
    label:SetJustifyH(right and "RIGHT" or "LEFT")
    label:SetText(text)
    if color then label:SetTextColor(unpack(color)) end
    return label
end

local function CreateLegendSwatch(frame, offsetY, color)
    local swatch = frame:CreateTexture(nil, "ARTWORK")
    swatch:SetSize(6, 6)
    swatch:SetPoint("TOPLEFT", 9, -offsetY)
    swatch:SetColorTexture(unpack(color))
    return swatch
end

local function CreateForecastRow(frame, text, color)
    local row = CreateFrame("Frame", nil, frame)
    row:SetHeight(16)
    CreateLegendSwatch(row, 3, color)
    CreateForecastLabel(row, text, 0, 19)
    return row, CreateForecastLabel(row, "", 0, -9, true)
end

local xpEvents = {
    PLAYER_ENTERING_WORLD = true, PLAYER_XP_UPDATE = true, PLAYER_LEVEL_UP = true, UNIT_LEVEL = true,
    ENABLE_XP_GAIN = true, DISABLE_XP_GAIN = true, PLAYER_MAX_LEVEL_UPDATE = true,
}
local menuEvents = {
    "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "QUEST_DATA_LOAD_RESULT",
    "UNIT_AURA", "ZONE_CHANGED_NEW_AREA", "UPDATE_EXHAUSTION", "PLAYER_UPDATE_RESTING",
}

local function LoadSession(reloading)
    local now = GetTime()
    local saved = QuestieControllerDetailsXPSession
    if reloading and type(saved) == "table" and type(saved.startedAt) == "number" and saved.startedAt <= now
        and type(saved.earnedXP) == "number" and saved.earnedXP >= 0 then
        local hasSample = type(saved.current) == "number" and type(saved.maximum) == "number"
            and type(saved.level) == "number"
        local hasNoSample = saved.current == nil and saved.maximum == nil and saved.level == nil
        if hasSample or hasNoSample then return saved end
    end
    return {startedAt = now, earnedXP = 0}
end

function addon.CreateQuestXPForecast(menu, width, getSettings)
    local frame = CreateFrame("Frame", nil, menu)
    frame:SetWidth(width)
    frame:EnableMouse(false)
    frame:Hide()
    local updateBorder = CreatePanelBackground(frame)
    frame:SetScript("OnShow", updateBorder)

    local levelLabel = CreateForecastLabel(frame, "", 7, 9, false, "GameFontNormal", colors.heading)
    local currentLabel = CreateForecastLabel(frame, "", 8, -9, true)
    local drawBars, questBar = CreateProgressBars(frame)
    local paceLabel = CreateForecastLabel(frame, "", 49, 9)
    local timeLabel = CreateForecastLabel(frame, "", 49, -9, true, nil, colors.secondary)
    local divider = addon.CreateQuestSectionDivider(frame, width - 18)
    local readyRow, readyLabel = CreateForecastRow(frame, "Ready to turn in", readyColor)
    local totalRow, totalLabel = CreateForecastRow(frame, "All logged quests", incompleteColor)
    local allReadyKey = CreateLegendSwatch(totalRow, 3, readyColor)
    local restedRow, restedLabel = CreateForecastRow(frame, "Rested XP", restedColor)
    restedLabel:SetTextColor(unpack(restedColor))

    local session
    local tickElapsed = 0
    local showTracker, showQuests, showRested, showRate, showTime
    local ready, total, readyEstimated, totalEstimated
    local requests, registeredMenuEvents = {}, {}
    local refreshQueued, xpSamplePending, questScanPending

    local function SampleXP()
        if not session then return end
        local xp = GetPublicValue(UnitXP("player"))
        local limit = GetPublicValue(UnitXPMax("player"))
        local playerLevel = GetPublicValue(UnitLevel("player"))
        if type(xp) ~= "number" or type(limit) ~= "number" or type(playerLevel) ~= "number" then return end
        local level = session.level
        -- The XP counter can reset before the level event reaches the UI.
        if playerLevel == level and xp < session.current then return end
        if playerLevel == level then
            session.earnedXP = session.earnedXP + xp - session.current
        elseif level and playerLevel > level then
            session.earnedXP = session.earnedXP + math.max(0, session.maximum - session.current) + xp
            -- A sample that skips levels omits the XP required by the intermediate levels.
            if playerLevel > level + 1 then session.approximate = true end
        end
        session.current, session.maximum, session.level = xp, limit, playerLevel
        return level ~= playerLevel
    end

    local function UpdatePace()
        if not (showRate or showTime) then return end
        local elapsed = GetTime() - session.startedAt
        local rate = elapsed > 0 and session.earnedXP * 3600 / elapsed or 0
        if rate <= 0 then
            paceLabel:SetText("— XP/hour")
            timeLabel:SetText("— to level")
            return
        end
        local prefix = session.approximate and "~" or ""
        paceLabel:SetText(prefix .. formatNumber(math.floor(rate + 0.5)) .. " XP/hour")
        local minutes = math.floor(math.max(0, session.maximum - session.current) * 60 / rate + 0.5)
        timeLabel:SetText(("%s%dh %02dm to level"):format(prefix, math.floor(minutes / 60), minutes % 60))
    end

    local function Refresh(scanQuests, snap, resized)
        if not session then return end
        local current, maximum, level = session.current, session.maximum, session.level
        local show = showTracker and maximum and maximum > 0 and not (atMaxLevel and GetPublicValue(atMaxLevel()))
            and not (xpDisabled and GetPublicValue(xpDisabled()))
        local visibilityChanged = (not not show) ~= frame:IsShown()
        if visibilityChanged then
            frame:SetShown(show == true)
            snap = true
        end
        if visibilityChanged or (show and resized) then menu:UpdateValues() end
        if not show then return end

        if showQuests then
            if scanQuests or not total then ready, total, readyEstimated, totalEstimated = ScanQuests(requests) end
            readyLabel:SetText(FormatForecast(current, maximum, ready, readyEstimated))
            totalLabel:SetText(FormatForecast(current, maximum, total, totalEstimated))
            allReadyKey:SetShown(ready > 0)
            allReadyKey:SetWidth(total > ready and 3 or 6)
        end
        local restedXP = 0
        if showRested then
            local amount = GetXPExhaustion and GetPublicValue(GetXPExhaustion())
            restedXP = type(amount) == "number" and math.max(0, amount) or 0
            restedLabel:SetText(formatNumber(restedXP) .. " XP")
        end
        levelLabel:SetText(("Level %d"):format(level))
        currentLabel:SetText(("%s / %s XP   %s%.1f%%|r"):format(formatNumber(current), formatNumber(maximum),
            addon.JournalColorCodes.heading, ProgressPercent(current, maximum)))
        drawBars(current, showQuests and ready or 0, showQuests and total or 0, restedXP, maximum, snap)
        UpdatePace()
    end

    function frame:RefreshSettings()
        if not menu:IsVisible() then return end
        local settings = getSettings()
        showTracker = settings.showXPTracker ~= false
        showQuests = settings.showQuestXPForecasts ~= false
        showRested = settings.showRestedXP ~= false
        showRate = settings.showXPRate ~= false
        showTime = settings.showXPTimeToLevel ~= false
        paceLabel:SetShown(showRate)
        timeLabel:SetShown(showTime)
        questBar:SetShown(showQuests)
        local paceOffset = barTop + barHeight + (showQuests and barHeight or 0)
        paceLabel:SetPoint("TOPLEFT", 9, -paceOffset)
        timeLabel:SetPoint("TOPRIGHT", -9, -paceOffset)
        local rowOffset = paceOffset + ((showRate or showTime) and 16 or 0)
        divider:SetShown(showQuests or showRested)
        divider:SetPoint("TOPLEFT", 9, -rowOffset)
        rowOffset = rowOffset + 5
        local function PlaceRow(row, shown)
            row:SetShown(shown)
            if not shown then return end
            row:SetPoint("TOPLEFT", 0, -rowOffset)
            row:SetPoint("TOPRIGHT", 0, -rowOffset)
            rowOffset = rowOffset + row:GetHeight()
        end
        PlaceRow(restedRow, showRested)
        PlaceRow(readyRow, showQuests)
        PlaceRow(totalRow, showQuests)
        local resized = self:GetHeight() ~= rowOffset + 1
        if resized then self:SetHeight(rowOffset + 1) end
        Refresh(true, true, resized)
    end

    frame:SetScript("OnUpdate", function(_, elapsed)
        tickElapsed = tickElapsed + elapsed
        if tickElapsed < 1 then return end
        tickElapsed = 0
        UpdatePace()
    end)

    frame:SetScript("OnEvent", function(_, event, arg, extra)
        if event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
            if frame:IsVisible() then updateBorder() end
            return
        end
        if not session then
            if event ~= "PLAYER_ENTERING_WORLD" then return end
            session = LoadSession(GetPublicValue(extra) == true and GetPublicValue(arg) ~= true)
            QuestieControllerDetailsXPSession = session
        end
        if (event == "PLAYER_XP_UPDATE" or event == "UNIT_LEVEL" or event == "UNIT_AURA")
            and GetPublicValue(arg) ~= "player" then return end
        if event == "QUEST_DATA_LOAD_RESULT" and not GetPublicValue(extra) then return end
        if event == "QUEST_REMOVED" or event == "QUEST_TURNED_IN" then
            local id = GetPublicValue(arg)
            if type(id) == "number" then requests[id] = nil end
        end
        xpSamplePending = xpSamplePending or xpEvents[event]
        local restedEvent = event == "UPDATE_EXHAUSTION" or event == "PLAYER_UPDATE_RESTING"
        questScanPending = questScanPending or (not (xpEvents[event] or restedEvent)
            or event == "PLAYER_ENTERING_WORLD" or event == "ENABLE_XP_GAIN")
        if refreshQueued then return end
        refreshQueued = true
        C_Timer.After(0, function()
            local leveled = xpSamplePending and SampleXP()
            local scanQuests = questScanPending or leveled
            refreshQueued, xpSamplePending, questScanPending = nil, nil, nil
            if menu:IsVisible() then Refresh(scanQuests, leveled) end
        end)
    end)

    frame:RegisterEvent("UI_SCALE_CHANGED")
    frame:RegisterEvent("DISPLAY_SIZE_CHANGED")
    for event in pairs(xpEvents) do pcall(frame.RegisterEvent, frame, event) end
    menu:HookScript("OnShow", function()
        for _, event in ipairs(menuEvents) do
            if pcall(frame.RegisterEvent, frame, event) then registeredMenuEvents[event] = true end
        end
        SampleXP()
        frame:RefreshSettings()
    end)
    menu:HookScript("OnHide", function()
        for event in pairs(registeredMenuEvents) do frame:UnregisterEvent(event) end
        wipe(registeredMenuEvents)
        wipe(requests)
    end)
    return frame
end
