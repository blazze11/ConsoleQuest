local addonName, addon = ...

local unit = "softinteract"
local questLog = C_QuestLog
local getPlate = C_NamePlate and C_NamePlate.GetNamePlateForUnit
if not (addon.isForever and getPlate and questLog) then return end

local questData = addon.QuestData

local textSettings = {}
addon.QuestObjectNameplateText = textSettings

local numericTextSettings = {
    nameSize = {default = 14, min = 8, max = 24, step = 1, unit = " px"},
    detailsSize = {default = 11, min = 8, max = 24, step = 1, unit = " px"},
    outOfRangeOpacity = {default = 55, min = 20, max = 100, step = 5, unit = "%"},
}
local visibilitySettings = {showName = true, showCastBar = true, showTimer = true}
local detailModes = {
    {"titleAndProgress", "Title + progress"},
    {"title", "Title only"},
    {"progress", "Progress only"},
    {"off", "Off"},
}

local function GetSavedTextSettings()
    local settings = QuestieControllerDetailsSettings
    local saved = type(settings) == "table" and settings.questObjectNameplateText
    if type(saved) == "table" then return saved end
end

local function ReadTextNumber(settings, key)
    local option = numericTextSettings[key]
    local value = settings and settings[key]
    if type(value) ~= "number" or value ~= value then return option.default end
    return math.max(option.min, math.min(option.max, math.floor(value + 0.5)))
end

local function GetDetailModeIndex(settings)
    local value = settings and settings.details
    for i, mode in ipairs(detailModes) do
        if mode[1] == value then return i end
    end
    return 1
end

function textSettings:GetSetting(key)
    local saved = GetSavedTextSettings()
    local numeric = numericTextSettings[key]
    if numeric then return ReadTextNumber(saved, key) .. numeric.unit end
    if visibilitySettings[key] then return saved and saved[key] == false and "Off" or "On" end
    if key == "details" then return detailModes[GetDetailModeIndex(saved)][2] end
end

local function IsSecret(value)
    return issecretvalue and issecretvalue(value)
end

local function PublicValue(value)
    if not IsSecret(value) then return value end
end

local function ReadValue(reader, ...)
    if not reader then return end
    local ok, value = pcall(reader, ...)
    if ok then return PublicValue(value) end
end

local function PublicText(value)
    if type(value) == "string" and value ~= "" then return value end
end

local function IsPublicTable(value)
    return type(value) == "table" and not (issecrettable and issecrettable(value))
end

-- Only index objectives belonging to the player's current log. QuestieDB
-- groups them by type, so a database position is not a native row index.
local indexedIDs, objects
local logChanged = true

local function IndexGroup(index, id, kind, group, read)
    if not IsPublicTable(group) then return end
    local item = kind == "item"
    local names
    if #group > 1 then
        local reader = item and questData.Item or questData.Object
        names = {}
        for i, entry in ipairs(group) do
            names[i] = PublicText(entry[2]) or PublicText(read(reader, entry[1], "name"))
        end
    end
    for i, entry in ipairs(group) do
        local sources
        if item then
            sources = read(questData.Item, entry[1], "objectDrops")
        else
            sources = {entry[1]}
        end
        for _, objectID in ipairs(sources or {}) do
            local records = index[objectID] or {}
            index[objectID] = records
            records[#records + 1] = {questId = id, kind = kind, names = names, position = i}
        end
    end
end

local function SameQuests(ids)
    if not indexedIDs then return false end
    for id in pairs(ids) do if not indexedIDs[id] then return false end end
    for id in pairs(indexedIDs) do if not ids[id] then return false end end
    return true
end

local function ObjectRecords(objectID)
    if not objectID or not questData.IsReady() then return end
    if logChanged then
        local ids = addon.GetJournalQuestLogIDs()
        if not ids then return end
        if not SameQuests(ids) then
            local index, complete = {}, true
            local function ReadSource(reader, ...)
                local ok, value = pcall(reader, ...)
                if ok and not IsSecret(value) and (type(value) ~= "table" or IsPublicTable(value)) then return value end
                complete = false
            end
            for id in pairs(ids) do
                local groups = ReadSource(questData.Quest, id, "objectives")
                if IsPublicTable(groups) then
                    IndexGroup(index, id, "object", groups[2], ReadSource)
                    IndexGroup(index, id, "item", groups[3], ReadSource)
                end
            end
            -- Keep usable records. Retry failed reads on the next log event, not on each frame.
            objects, indexedIDs = index, complete and ids or nil
        end
        logChanged = false
    end
    return objects[objectID]
end

-- Multiple objectives of one type need a unique localized text match.
local function MatchesText(record, text)
    if not PublicText(text) then return false end
    if not record.names then return true end
    local name = record.names[record.position]
    if not name or not text:find(name, 1, true) then return false end
    local nested
    for i, other in pairs(record.names) do
        if i ~= record.position then
            local first = text:find(other, 1, true)
            if first then
                -- Only ignore one shorter item name contained in this one, as in
                -- Pristine Fel-Slime Crystal. A second occurrence is ambiguous.
                if nested or record.kind ~= "item" or #name <= #other or not name:find(other, 1, true)
                    or text:find(other, first + 1, true) then return false end
                nested = true
            end
        end
    end
    return true
end

local function FindObjective(record)
    local rows = ReadValue(questLog.GetQuestObjectives, record.questId)
    if not IsPublicTable(rows) then return end
    local match
    for _, row in ipairs(rows) do
        if IsSecret(row) or not IsPublicTable(row) then return end
        if IsSecret(row.type) or IsSecret(row.text) then return end
        if row.type == record.kind and MatchesText(record, row.text) then
            if match then return end
            match = row
        end
    end
    return match
end

local function GetProgress(record)
    local row = FindObjective(record)
    if not row then return end
    local finished = PublicValue(row.finished)
    if type(finished) ~= "boolean" then return end
    local count, total = PublicValue(row.numFulfilled), PublicValue(row.numRequired)
    local hasCount = type(count) == "number" and type(total) == "number" and count >= 0 and total > 0
    -- Match Questie's correction for Forever objectives that report 1/1 before they are finished.
    if finished == false and count == 1 and total == 1 then count = 0 end
    if hasCount then return finished == true or count >= total, count, total end
    return finished
end

local function MatchObjective(objectID)
    local records = ObjectRecords(objectID)
    if not records then return end

    local matched, title, matchedRecord, count, total
    for _, record in ipairs(records) do
        local id = record.questId
        if addon.IsQuestInLog(id) and ReadValue(questLog.IsFailed, id) ~= true
            and ReadValue(questLog.ReadyForTurnIn, id) ~= true and ReadValue(questLog.IsComplete, id) ~= true then
            local finished, fulfilled, required = GetProgress(record)
            if finished ~= true then
                if matched then return true, true end
                matched = true
                if finished == false then
                    title = PublicText(ReadValue(questLog.GetTitleForQuestID, id))
                    matchedRecord, count, total = record, fulfilled, required
                end
            end
        end
    end
    return true, matched, title, matchedRecord, count, total
end

local driver = addon.CreateFrame("Frame", "QuestObjectNameplateDriver")
driver:Hide()
local label = addon.CreateFrame("Frame", "QuestObjectNameplate", UIParent)
label:SetFrameStrata("MEDIUM")
label:EnableMouse(false)
label:Hide()

local texture = "Interface\\AddOns\\" .. addonName .. "\\Media\\QuestObjectPlate.tga"
local objectText = label:CreateFontString(nil, "OVERLAY", "GameFontNormal")
local objectFont, _, objectFlags = objectText:GetFont()
local nameSize = numericTextSettings.nameSize.default
objectText:SetFont(objectFont, nameSize, objectFlags)
objectText:SetPoint("TOP", 0, -4)
objectText:SetWordWrap(false)
objectText:SetTextColor(1, 1, 1)

-- The center of the feathered mask gives the line soft ends. Its upper quarter fades into the text.
local underline = label:CreateTexture(nil, "ARTWORK")
underline:SetTexture(texture)
underline:SetTexCoord(0, 1, 0.2421875, 0.25)
underline:SetPoint("TOP", objectText, "BOTTOM", 0, -2)
underline:SetHeight(1)

local underlineGlow = label:CreateTexture(nil, "BACKGROUND")
underlineGlow:SetTexture(texture)
underlineGlow:SetTexCoord(0, 1, 0, 0.25)
underlineGlow:SetPoint("BOTTOMLEFT", underline, "BOTTOMLEFT")
underlineGlow:SetPoint("BOTTOMRIGHT", underline, "BOTTOMRIGHT")
underlineGlow:SetHeight(17)

local castFill = label:CreateTexture(nil, "ARTWORK")
castFill:SetTexture(texture)
castFill:SetPoint("BOTTOMLEFT", underline, "BOTTOMLEFT")
castFill:SetHeight(17)
castFill:Hide()

local castEdge = label:CreateTexture(nil, "ARTWORK")
castEdge:SetTexture(texture)
castEdge:SetHeight(17)
castEdge:Hide()

local pickupGlow = label:CreateTexture(nil, "ARTWORK", nil, 1)
pickupGlow:SetTexture(texture)
pickupGlow:SetTexCoord(0, 1, 0.5, 1)
pickupGlow:SetPoint("TOPLEFT", underline, "TOPLEFT", -8, 17)
pickupGlow:SetPoint("BOTTOMRIGHT", underline, "BOTTOMRIGHT", 8, -8)
pickupGlow:SetAlpha(0)

local questText = label:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
local questFont, _, questFlags = questText:GetFont()
local detailsSize = numericTextSettings.detailsSize.default
questText:SetFont(questFont, detailsSize, questFlags)
questText:SetPoint("TOP", underline, "BOTTOM", 0, -3)
questText:SetWordWrap(false)
questText:SetTextColor(0.933, 0.933, 0.933)

local timer = label:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
local timerFont, timerSize, timerFlags = timer:GetFont()
local defaultTimerSize = math.max(8, math.min(24, math.floor(timerSize + 0.5)))
numericTextSettings.timerSize = {default = defaultTimerSize, min = 8, max = 24, step = 1, unit = " px"}
timer:SetPoint("BOTTOM", 0, 6)
timer:SetTextColor(0.91, 0.82, 0.71)
timer:SetAlpha(0)

local anchor, anchorToken, pendingGUID, removedPlate, removedToken
local shownGUID, shownName, shownDetails, shownObjective, shownCount, shownInRange
local nameVisible = true
local barVisible, timerVisible = true, true
local lastX, lastY, leavingRange
local enabled = true
local alpha, castAlpha, pickupAlpha = 0, 0, 0
local shownTenths, underlineWidth, rangeBlend, completionUntil, castProgress
local interaction, sentCast, recentCast, activeCast, pulseAt
local castWindow = 0.4
local castResultGrace = 0.12

local function SetCastAlpha(value)
    castAlpha = value
    castFill:SetAlpha(value)
    castEdge:SetAlpha(value)
    timer:SetAlpha(value)
end

local function ClearCastTimer()
    timer:SetText(nil)
    shownTenths = nil
end

local function ClearCastDisplay()
    SetCastAlpha(0)
    castFill:Hide()
    castEdge:Hide()
    ClearCastTimer()
    completionUntil, castProgress = nil, nil
end

local function SetCastProgress(progress)
    castProgress = progress
    if not barVisible then return end
    local width = underlineWidth * progress
    local solid = math.max(0, width - 14)
    local split = solid / underlineWidth
    -- Crop both pieces of the same feathered glow. The last few units fade at the leading edge.
    castFill:SetShown(solid > 0)
    if solid > 0 then
        castFill:SetWidth(solid)
        castFill:SetTexCoord(0, split, 0, 0.25)
    end
    castEdge:SetShown(width > 0)
    if width > 0 then
        castEdge:SetPoint("BOTTOMLEFT", underline, "BOTTOMLEFT", solid, 0)
        castEdge:SetWidth(width - solid)
        castEdge:SetTexCoord(split, progress, 0, 0.25)
    end
end

local function Mix(start, finish, blend)
    return start + (finish - start) * blend
end

local function SetRangeBlend(blend)
    rangeBlend = blend
    local outOfRangeOpacity = ReadTextNumber(GetSavedTextSettings(), "outOfRangeOpacity") / 100
    local textAlpha = Mix(1, outOfRangeOpacity, blend)
    objectText:SetAlpha(textAlpha)
    questText:SetAlpha(textAlpha)

    underline:SetVertexColor(Mix(0.31, 0.50, blend), Mix(0.23, 0.50, blend), Mix(0.13, 0.50, blend),
        Mix(0.95, 0.48, blend))
    underlineGlow:SetVertexColor(Mix(0.34, 0.32, blend), Mix(0.21, 0.32, blend), Mix(0.10, 0.32, blend),
        Mix(0.52, 0.18, blend))

    local r, g, b = Mix(0.74, 0.61, blend), Mix(0.56, 0.61, blend), Mix(0.38, 0.61, blend)
    local opacity = Mix(0.85, 0.52, blend)
    castFill:SetVertexColor(r, g, b, opacity)
    castEdge:SetGradient("HORIZONTAL", CreateColor(r, g, b, opacity), CreateColor(r, g, b, 0))
    pickupGlow:SetVertexColor(r, g, b)
end

local function HideLabel(fade)
    if fade and not anchor then return end
    local frozen
    if fade and alpha > 0 and lastX and lastY then
        local left, bottom = UIParent:GetLeft(), UIParent:GetBottom()
        if left and bottom then
            -- The native plate can move or be recycled as soon as the soft target clears.
            label:ClearAllPoints()
            frozen = pcall(label.SetPoint, label, "CENTER", UIParent, "BOTTOMLEFT", lastX - left, lastY - bottom)
        end
    end
    if not frozen then
        label:Hide()
        label:ClearAllPoints()
        alpha, pickupAlpha = 0, 0
        label:SetAlpha(0)
        ClearCastDisplay()
        pickupGlow:SetAlpha(0)
        shownGUID, pulseAt, shownInRange, leavingRange = nil, nil, nil, nil
    end
    anchor, anchorToken, sentCast, recentCast = nil, nil, nil, nil
    lastX, lastY = nil, nil
end

local function ShowLabel(plate, token, guid, name, details, record, count, inRange, saved)
    local showName = not saved or saved.showName ~= false
    if not (showName or details) then return end
    if (anchor or label:IsShown()) and (shownGUID ~= guid or (not guid and (anchor ~= plate or name ~= shownName))) then
        HideLabel(false)
    end
    if anchor ~= plate then
        label:ClearAllPoints()
        if not pcall(label.SetPoint, label, "BOTTOM", plate, "TOP", 0, 5) then
            HideLabel(false)
            return
        end
        anchor = plate
        lastX, lastY = nil, nil
    end
    anchorToken, shownGUID, shownObjective, shownCount = token, guid, record, count
    local newNameSize = ReadTextNumber(saved, "nameSize")
    local newDetailsSize = ReadTextNumber(saved, "detailsSize")
    local showBar = not saved or saved.showCastBar ~= false
    local showTimer = not saved or saved.showTimer ~= false
    local newTimerSize = ReadTextNumber(saved, "timerSize")
    if showBar ~= barVisible then
        barVisible = showBar
        if not showBar then
            castFill:Hide()
            castEdge:Hide()
        elseif castProgress then
            SetCastProgress(castProgress)
        end
    end
    if name ~= shownName or details ~= shownDetails or showName ~= nameVisible
        or newNameSize ~= nameSize or newDetailsSize ~= detailsSize
        or showTimer ~= timerVisible or newTimerSize ~= timerSize then
        timerVisible = showTimer
        timer:SetShown(showTimer)
        if newTimerSize ~= timerSize then
            timerSize = newTimerSize
            timer:SetFont(timerFont, timerSize, timerFlags)
        end
        if newNameSize ~= nameSize then
            nameSize = newNameSize
            objectText:SetFont(objectFont, nameSize, objectFlags)
        end
        if newDetailsSize ~= detailsSize then
            detailsSize = newDetailsSize
            questText:SetFont(questFont, detailsSize, questFlags)
        end
        if showName ~= nameVisible then
            nameVisible = showName
            objectText:SetShown(showName)
            questText:ClearAllPoints()
            underline:ClearAllPoints()
            local firstRow = showName and objectText or questText
            underline:SetPoint("TOP", firstRow, "BOTTOM", 0, -2)
            if showName then
                questText:SetPoint("TOP", underline, "BOTTOM", 0, -3)
            else
                questText:SetPoint("TOP", 0, -4)
            end
        end
        objectText:SetText(name)
        questText:SetText(details)
        questText:SetShown(details ~= nil)
        local width = math.min(286, math.ceil(math.max(showName and objectText:GetUnboundedStringWidth() or 0,
            details and questText:GetUnboundedStringWidth() or 0)) + 2)
        objectText:SetWidth(width)
        questText:SetWidth(width)
        -- Keep the original spacing at the default font size and reclaim the countdown row when hidden.
        local height = 33 + (showName and nameSize or detailsSize)
        if showTimer then
            height = height + timerSize - defaultTimerSize
        else
            height = height - defaultTimerSize - 3
        end
        if showName and details then height = height + 3 + detailsSize end
        label:SetSize(math.max(148, width + 22), height)
        underlineWidth = math.max(144, math.min(248, width + 34))
        underline:SetWidth(underlineWidth)
        shownName, shownDetails = name, details
    end
    if inRange ~= shownInRange then
        leavingRange = inRange == false and shownInRange == true
        shownInRange = inRange
    end
    if not label:IsShown() then
        SetRangeBlend(shownInRange == false and 1 or 0)
        label:SetAlpha(0)
        label:Show()
    end
    return true
end

local function GetObjectTarget()
    -- A reported loss can arrive while the unit token still resolves to the previous target.
    if pendingGUID == false then return end
    local guid = PublicText(ReadValue(UnitGUID, unit))
    if guid and not guid:match("^GameObject%-") then return end

    local plate = ReadValue(getPlate, unit)
    if not (IsPublicTable(plate) and not plate:IsForbidden() and ReadValue(plate.IsVisible, plate) == true) then return end
    local token = PublicText(PublicValue(plate.namePlateUnitToken))
    if plate == removedPlate and (not token or token == removedToken) then return end
    local plateGUID = token and token ~= unit and PublicText(ReadValue(UnitGUID, token))
    if guid and plateGUID and plateGUID ~= guid then return end
    guid = guid or plateGUID
    if pendingGUID and guid and pendingGUID ~= guid then return end
    local objectID = guid and tonumber(guid:match("^GameObject%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
    if not objectID and (guid or ReadValue(UnitIsGameObject, unit) ~= true) then return end
    return plate, token, guid, objectID
end

local function UpdateLabel()
    local plate, token, guid, objectID = GetObjectTarget()
    if not plate then return end
    if guid then pendingGUID = nil end

    local known, matched, title, record, count, total = MatchObjective(objectID)
    if not matched and (known or ReadValue(questLog.UnitIsRelatedToActiveQuest, unit) ~= true) then return end
    local name = PublicText(ReadValue(UnitName, unit))
        or (objectID and addon.IsQuestieReady() and PublicText(ReadValue(questData.Object, objectID, "name")))
    if not name then return end

    local saved = GetSavedTextSettings()
    local mode = detailModes[GetDetailModeIndex(saved)][1]
    local details
    if mode == "progress" then
        if count then details = ("%d/%d"):format(count, total) end
    elseif mode == "title" then
        details = title
    elseif mode == "titleAndProgress" and title then
        details = count and ("%s  ·  %d/%d"):format(title, count, total) or title
    end
    local inRange = ReadValue(UnitIsInInteractRange, unit)
    return ShowLabel(plate, token, guid, name, details, record, count, inRange, saved)
end

local function HasCurrentObject()
    if not (anchor and shownGUID) then return false end
    local plate, _, guid = GetObjectTarget()
    return plate == anchor and guid == shownGUID
end

local function RememberInteraction(now)
    interaction = {guid = shownGUID, at = now, expires = now + 2, record = shownObjective, count = shownCount}
end

local function CompleteCast(cast, now)
    if cast.completed then return end
    cast.completed = true
    if activeCast == cast then activeCast = nil end
    if recentCast == cast then recentCast = nil end
    if not label:IsShown() or cast.object ~= shownGUID then return end

    SetCastProgress(1)
    ClearCastTimer()
    SetCastAlpha(1)
    -- The objective update and the soft target clearing can lag behind cast success.
    completionUntil = now + 0.8
end

local function CheckPickup(now)
    if not interaction then return end
    if now > interaction.expires then
        interaction = nil
        return
    end
    local record = interaction.record
    if record and interaction.count and addon.IsQuestInLog(record.questId) then
        local _, count = GetProgress(record)
        if count and count > interaction.count then
            if shownGUID == interaction.guid then
                local cast = interaction.cast
                if cast and cast == activeCast and (cast.stopDeadline or (cast.endTime and now >= cast.endTime)) then
                    CompleteCast(cast, now)
                elseif not (cast and cast.completed) then
                    pulseAt = now
                end
            end
            interaction = nil
        end
    end
end

local function MatchesCast(cast, guid, barID)
    if not cast then return false end
    if cast.guid and guid then return cast.guid == guid end
    if cast.barID and barID then return cast.barID == barID end
end

local function RefreshCast(now)
    local cast = activeCast
    if not cast or cast.stopDeadline then return end
    local ok, _, _, _, startMS, endMS, _, field7, field8, _, field10, field11 = pcall(cast.reader, "player")
    local matches
    if ok then
        startMS, endMS = PublicValue(startMS), PublicValue(endMS)
        if cast.channel then
            matches = MatchesCast(cast, nil, PublicValue(field11))
            if matches == nil and cast.spellID then
                local spell = PublicValue(field8)
                if spell then matches = cast.spellID == spell end
            end
        else
            matches = MatchesCast(cast, PublicValue(field7), PublicValue(field10))
        end
        if matches and type(startMS) == "number" and type(endMS) == "number" and endMS > startMS then
            cast.startTime, cast.endTime = startMS / 1000, endMS / 1000
            if cast.endTime > now then
                if interaction and interaction.guid == cast.object then
                    interaction.expires = cast.endTime + 2
                end
                return
            end
        end
    end
    if matches ~= false and cast.endTime and now >= cast.endTime and now < cast.endTime + castResultGrace then return end
    cast.startTime, cast.endTime = nil, nil
    -- Starts and pushback can arrive before the reader has the updated timing.
    if matches == false or now - (cast.updatedAt or cast.at) > castWindow then activeCast = nil end
end

local castStarts = {
    UNIT_SPELLCAST_START = UnitCastingInfo,
    UNIT_SPELLCAST_CHANNEL_START = UnitChannelInfo,
}
local castUpdates = {
    UNIT_SPELLCAST_DELAYED = false,
    UNIT_SPELLCAST_CHANNEL_UPDATE = true,
}
-- Some end events insert interruptedBy before the public cast bar ID.
local castEnds = {
    UNIT_SPELLCAST_STOP = 3,
    UNIT_SPELLCAST_CHANNEL_STOP = 4,
    UNIT_SPELLCAST_FAILED = 3,
    UNIT_SPELLCAST_FAILED_QUIET = 3,
    UNIT_SPELLCAST_INTERRUPTED = 4,
}

local function TrackCast(cast)
    if activeCast == cast then return end
    if activeCast or completionUntil then ClearCastDisplay() end
    if not interaction or interaction.guid ~= cast.object or interaction.cast
        or math.abs(cast.at - interaction.at) > castWindow then
        RememberInteraction(cast.at)
    end
    activeCast, interaction.cast = cast, cast
end

local function OnInteraction()
    if not HasCurrentObject() then return end
    if completionUntil or (activeCast and activeCast.stopDeadline) then
        activeCast = nil
        ClearCastDisplay()
    end
    local now = GetTime()
    if not (activeCast and interaction and interaction.guid == shownGUID) then RememberInteraction(now) end
    local cast = recentCast
    if cast and cast.object == shownGUID and not cast.otherTarget and now - cast.at <= castWindow then
        TrackCast(cast)
    end
end

local function OnPlayerCast(event, first, second, third, fourth)
    local now = GetTime()
    if event == "UNIT_SPELLCAST_SENT" then
        sentCast = nil
        local target, guid = PublicText(PublicValue(first)), PublicText(PublicValue(second))
        if target and guid and HasCurrentObject() then
            sentCast = {guid = guid, object = shownGUID, at = now, matches = target == shownName}
        end
    elseif castStarts[event] then
        recentCast = nil
        if not HasCurrentObject() then return end
        local guid, spellID, barID = PublicValue(first), PublicValue(second), PublicValue(third)
        if not (guid or barID) then return end
        local matched
        if sentCast and sentCast.guid == guid and sentCast.object == shownGUID and now - sentCast.at <= castWindow then
            matched = sentCast.matches
        end
        local cast = {guid = guid, spellID = spellID, barID = barID, at = now, object = shownGUID,
            otherTarget = matched == false, reader = castStarts[event], channel = event == "UNIT_SPELLCAST_CHANNEL_START"}
        recentCast = cast
        if matched or (not cast.otherTarget and interaction and interaction.guid == shownGUID
            and not interaction.cast and now - interaction.at <= castWindow) then
            TrackCast(cast)
        end
    elseif castUpdates[event] ~= nil then
        if activeCast and activeCast.channel == castUpdates[event]
            and MatchesCast(activeCast, PublicValue(first), PublicValue(third)) ~= false then
            activeCast.updatedAt = now
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local cast = activeCast or (interaction and interaction.cast)
        if cast and not cast.channel and MatchesCast(cast, PublicValue(first), PublicValue(third)) then
            CompleteCast(cast, now)
        end
    else
        local guid, barID = PublicValue(first), third
        if castEnds[event] == 4 then barID = fourth end
        barID = PublicValue(barID)
        if MatchesCast(recentCast, guid, barID) then recentCast = nil end
        local cast = activeCast
        if MatchesCast(cast, guid, barID) then
            if event == "UNIT_SPELLCAST_STOP" and cast.endTime and math.abs(cast.endTime - now) <= 0.3 then
                -- A stop near the deadline can arrive just before the success event.
                cast.stopDeadline = cast.stopDeadline or now + castResultGrace
                ClearCastTimer()
            else
                activeCast = nil
                ClearCastDisplay()
            end
        end
        if event ~= "UNIT_SPELLCAST_STOP"
            and (event ~= "UNIT_SPELLCAST_CHANNEL_STOP" or PublicValue(third))
            and interaction and MatchesCast(interaction.cast, guid, barID) then
            interaction = nil
        end
    end
end

local function Approach(value, goal, step)
    if value < goal then return math.min(value + step, goal) end
    return math.max(value - step, goal)
end

local function AnimateCast(now, delta)
    local cast = activeCast
    if completionUntil then
        if now >= completionUntil then
            local nextAlpha = Approach(castAlpha, 0, delta / 0.18)
            if nextAlpha > 0 then SetCastAlpha(nextAlpha) else ClearCastDisplay() end
        end
        return
    end
    if cast and (cast.stopDeadline
        or (cast.endTime and now >= cast.endTime and now < cast.endTime + castResultGrace)) then
        if shownTenths then ClearCastTimer() end
        return
    end

    local timed = cast and cast.endTime and now < cast.endTime
    local casting = timed and anchor and cast.object == shownGUID
    if casting then
        SetCastProgress(math.max(0, math.min(1, (now - cast.startTime) / (cast.endTime - cast.startTime))))
        local tenths = math.ceil((cast.endTime - now) * 10)
        if tenths ~= shownTenths then
            timer:SetText(("%.1fs"):format(tenths / 10))
            shownTenths = tenths
        end
    end
    if timed then
        local nextAlpha = Approach(castAlpha, casting and 1 or 0, delta / (casting and 0.10 or 0.16))
        if nextAlpha ~= castAlpha then SetCastAlpha(nextAlpha) end
    elseif castAlpha > 0 or shownTenths then
        ClearCastDisplay()
    end
end

local function Animate(now, delta)
    if activeCast and activeCast.stopDeadline and now >= activeCast.stopDeadline then
        activeCast = nil
        ClearCastDisplay()
    end
    if not label:IsShown() then return end
    if anchor then
        if anchor:IsForbidden() or ReadValue(anchor.IsVisible, anchor) ~= true then
            HideLabel(true)
            if not label:IsShown() then return end
        else
            lastX, lastY = nil, nil
            if ReadValue(label.IsAnchoringRestricted, label) ~= true then
                local ok, x, y = pcall(label.GetCenter, label)
                if ok then
                    x, y = PublicValue(x), PublicValue(y)
                    if type(x) == "number" and type(y) == "number" then lastX, lastY = x, y end
                end
            end
        end
    end

    -- Check for the range boundary before a restricted plate is removed between refreshes.
    if anchor and not lastX and shownInRange == true and ReadValue(UnitIsInInteractRange, unit) == false then
        shownInRange, leavingRange = false, true
    end
    local walkingOutOfRange
    if anchor and leavingRange then
        local speed = ReadValue(GetUnitSpeed, "player")
        leavingRange = type(speed) == "number" and speed > 0
        -- Begin fading while the restricted anchor still exists. Its screen position cannot be frozen after removal.
        walkingOutOfRange = leavingRange and not lastX and not completionUntil
            and not (activeCast and activeCast.object == shownGUID)
    end
    local visible = anchor and not walkingOutOfRange
    local duration = visible and 0.18 or (walkingOutOfRange and 0.24 or 0.36)
    alpha = Approach(alpha, visible and 1 or 0, delta / duration)
    label:SetAlpha(alpha)
    if alpha == 0 and not anchor then
        HideLabel(false)
        return
    end

    local blend = Approach(rangeBlend, shownInRange == false and 1 or 0, delta / 0.18)
    if blend ~= rangeBlend then SetRangeBlend(blend) end

    AnimateCast(now, delta)

    local pulse = pulseAt and math.max(0, 1 - (now - pulseAt) / 0.62) or 0
    if pulse == 0 then pulseAt = nil end
    local pickupTarget = pulse * pulse * 0.60
    pickupAlpha = Approach(pickupAlpha, pickupTarget, delta / (pickupTarget > pickupAlpha and 0.10 or 0.22))
    pickupGlow:SetAlpha(pickupAlpha)
end

-- A soft target can change before its plate exists. Keep checking while the label is visible
-- so a hidden or rebound frame cannot hold a stale label between nameplate events.
local interval = 0.12
local elapsed, retries = 0, 0
driver:SetScript("OnUpdate", function(self, delta)
    local now = GetTime()
    elapsed = elapsed + delta
    if enabled and elapsed >= interval then
        elapsed = 0
        CheckPickup(now)
        if UpdateLabel() then
            retries = 8
        else
            HideLabel(true)
            retries = retries - 1
        end
        RefreshCast(now)
    end
    Animate(now, delta)
    if retries <= 0 and not (label:IsShown() or activeCast) then
        pendingGUID = nil
        self:Hide()
    end
end)

function addon.RefreshQuestObjectNameplate()
    local settings = QuestieControllerDetailsSettings
    enabled = type(settings) ~= "table" or settings.showQuestObjectNameplates ~= false
    if not enabled then
        HideLabel(true)
        pendingGUID, activeCast, interaction = nil, nil, nil
        retries = 0
        driver:SetShown(label:IsShown())
        return
    end
    if not driver:IsShown() then elapsed = interval end
    retries = 8
    driver:Show()
end

function textSettings:AdjustSetting(key, direction)
    if InCombatLockdown() then return end
    if type(QuestieControllerDetailsSettings) ~= "table" then QuestieControllerDetailsSettings = {} end
    local saved = GetSavedTextSettings()
    if not saved then
        saved = {}
        QuestieControllerDetailsSettings.questObjectNameplateText = saved
    end
    local numeric = numericTextSettings[key]
    if numeric then
        local value = ReadTextNumber(saved, key) + numeric.step * direction
        saved[key] = math.max(numeric.min, math.min(numeric.max, value))
        if key == "outOfRangeOpacity" and rangeBlend then SetRangeBlend(rangeBlend) end
    elseif visibilitySettings[key] then
        saved[key] = saved[key] == false
    elseif key == "details" then
        local index = (GetDetailModeIndex(saved) - 1 + direction) % #detailModes + 1
        saved.details = detailModes[index][1]
    end
    elapsed = interval
    addon.RefreshQuestObjectNameplate()
end

local watchedCVars = {
    softtargetinteract = true,
    softtargetnameplateinteract = true,
    softtargeticoninteract = true,
    softtargeticongameobject = true,
}
driver:SetScript("OnEvent", function(_, event, token, newTarget, arg3, arg4, arg5)
    if event == "CVAR_UPDATE" then
        local cvar = (PublicText(PublicValue(token)) or ""):lower()
        if not watchedCVars[cvar] then return end
        if cvar == "softtargeticoninteract" or cvar == "softtargeticongameobject" then pendingGUID = nil end
        elapsed = interval
    elseif event == "PLAYER_SOFT_INTERACT_CHANGED" then
        -- Several notifications can arrive before the plate settles. Refresh once on the next
        -- frame and keep the current label if it still belongs to the same plate and target.
        pendingGUID = PublicText(PublicValue(newTarget))
        if not pendingGUID and not IsSecret(newTarget) and PublicText(PublicValue(token)) then
            pendingGUID = false
        end
        elapsed = interval
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        if removedToken and PublicValue(token) == removedToken then removedPlate, removedToken = nil, nil end
        if not anchor or PublicValue(token) == anchorToken then elapsed = interval end
    elseif event == "PLAYER_SOFT_TARGET_INTERACTION" then
        OnInteraction()
        elapsed = interval
    elseif event == "UNIT_SPELLCAST_SENT" or event == "UNIT_SPELLCAST_SUCCEEDED"
        or castStarts[event] or castUpdates[event] ~= nil or castEnds[event] then
        if PublicValue(token) ~= "player" or not (anchor or activeCast) then return end
        OnPlayerCast(event, newTarget, arg3, arg4, arg5)
        elapsed = interval
    elseif event == "QUEST_LOG_UPDATE" or event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" then
        logChanged = true
        elapsed = interval
    elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_DISABLED" then
        pendingGUID = nil
        elapsed = interval
    end
    if event == "PLAYER_ENTERING_WORLD" then
        logChanged, indexedIDs, objects = true, nil, nil
        removedPlate, removedToken, activeCast, interaction = nil, nil, nil, nil
        HideLabel(false)
    elseif event == "NAME_PLATE_UNIT_REMOVED" and anchorToken and PublicValue(token) == anchorToken then
        removedPlate, removedToken = anchor, anchorToken
        HideLabel(true)
        elapsed = interval
    end
    addon.RefreshQuestObjectNameplate()
end)
for _, event in ipairs({"PLAYER_ENTERING_WORLD", "PLAYER_SOFT_INTERACT_CHANGED", "PLAYER_SOFT_TARGET_INTERACTION", "NAME_PLATE_UNIT_ADDED",
    "NAME_PLATE_UNIT_REMOVED", "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "CVAR_UPDATE"}) do
    driver:RegisterEvent(event)
end
driver:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
driver:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
for event in pairs(castStarts) do driver:RegisterUnitEvent(event, "player") end
for event in pairs(castUpdates) do driver:RegisterUnitEvent(event, "player") end
for event in pairs(castEnds) do driver:RegisterUnitEvent(event, "player") end
if Questie.API and Questie.API.RegisterOnReady then Questie.API.RegisterOnReady(addon.RefreshQuestObjectNameplate) end
