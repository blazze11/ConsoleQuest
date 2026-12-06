local _, addon = ...

local unit = "softinteract"
local questLog = C_QuestLog
local getPlate = C_NamePlate and C_NamePlate.GetNamePlateForUnit
if not (Questie.IsForever and getPlate and questLog) then return end

local tooltips = QuestieLoader:ImportModule("QuestieTooltips")
local questDB = QuestieLoader:ImportModule("QuestieDB")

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

local function GetProgress(id, objective)
    local objectives = ReadValue(questLog.GetQuestObjectives, id)
    local row = IsPublicTable(objectives) and PublicValue(objectives[objective.Index])
    if not IsPublicTable(row) then return end
    local rowType = PublicValue(row.type)
    if rowType and objective.Type and rowType ~= objective.Type then return end

    local finished = PublicValue(row.finished)
    local count, total = PublicValue(row.numFulfilled), PublicValue(row.numRequired)
    local hasCount = type(count) == "number" and type(total) == "number" and count >= 0 and total > 0
    -- Match Questie's correction for Forever objectives that report 1/1 before they are finished.
    if finished == false and count == 1 and total == 1 then count = 0 end
    if hasCount then return finished == true or count >= total, count, total end
    return finished
end

local function MatchObjective(objectID)
    local records = objectID and addon.IsQuestieReady() and tooltips.lookupByKey
        and tooltips.lookupByKey["o_" .. objectID]
    if not records then return end

    local known, matched, title, matchedRecord, count, total
    for _, record in pairs(records) do
        local objective, id = record.objective, record.questId
        -- Questie also registers quest givers and synthetic objectives under object keys.
        if objective and not (objective.isSpecial or objective.IsSourceItem or objective.IsRequiredSourceItem)
            and type(objective.Index) == "number" and objective.Index > 0 and objective.Index < 64 then
            known = true
            if ReadValue(questLog.IsOnQuest, id) == true
                and ReadValue(questLog.IsFailed, id) ~= true and ReadValue(questLog.ReadyForTurnIn, id) ~= true then
                local finished, fulfilled, required = GetProgress(id, objective)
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
    end
    return known, matched, title, matchedRecord, count, total
end

local driver = CreateFrame("Frame")
driver:Hide()
local label = CreateFrame("Frame", nil, UIParent)
label:SetFrameStrata("MEDIUM")
label:EnableMouse(false)
label:Hide()

local texture = "Interface\\AddOns\\QuestieControllerDetails\\Media\\QuestObjectPlate.tga"
local background = label:CreateTexture(nil, "BACKGROUND")
background:SetTexture(texture)
background:SetTexCoord(0, 1, 0, 0.5)
background:SetPoint("TOPLEFT", -24, 13)
background:SetPoint("BOTTOMRIGHT", 24, -13)
background:SetVertexColor(0, 0, 0, 0.94)

local objectText = label:CreateFontString(nil, "OVERLAY", "GameFontNormal")
local objectFont, _, objectFlags = objectText:GetFont()
objectText:SetFont(objectFont, 16, objectFlags)
objectText:SetPoint("TOP", 0, -4)
objectText:SetWordWrap(false)
local questText = label:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
local questFont, _, questFlags = questText:GetFont()
questText:SetFont(questFont, 13, questFlags)
questText:SetPoint("TOP", objectText, "BOTTOM", 0, -3)
questText:SetWordWrap(false)

local bar = CreateFrame("StatusBar", nil, label)
bar:EnableMouse(false)
bar:SetPoint("BOTTOM", 0, 17)
bar:SetHeight(3)
bar:SetMinMaxValues(0, 1)
bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
bar:GetStatusBarTexture():SetGradient("HORIZONTAL", CreateColor(0.68, 0.35, 0.10), CreateColor(1, 0.81, 0.45))
bar:SetAlpha(0)
local track = bar:CreateTexture(nil, "BACKGROUND")
track:SetAllPoints()
track:SetColorTexture(0.92, 0.78, 0.53, 0.23)
local timer = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
timer:SetPoint("TOP", bar, "BOTTOM", 0, -3)
timer:SetTextColor(1, 0.86, 0.61)

-- The center of the feathered mask gives the line soft ends. Its upper quarter fades into the text.
local underline = label:CreateTexture(nil, "ARTWORK")
underline:SetTexture(texture)
underline:SetTexCoord(0, 1, 0.2421875, 0.25)
underline:SetPoint("LEFT", bar, "LEFT", -8, 0)
underline:SetPoint("RIGHT", bar, "RIGHT", 8, 0)
underline:SetHeight(1)

local underlineGlow = label:CreateTexture(nil, "BACKGROUND", nil, 1)
underlineGlow:SetTexture(texture)
underlineGlow:SetTexCoord(0, 1, 0, 0.25)
underlineGlow:SetPoint("BOTTOMLEFT", underline, "BOTTOMLEFT")
underlineGlow:SetPoint("BOTTOMRIGHT", underline, "BOTTOMRIGHT")
underlineGlow:SetHeight(17)

local glow = label:CreateTexture(nil, "ARTWORK", nil, 1)
glow:SetTexture(texture)
glow:SetTexCoord(0, 1, 0.5, 1)
glow:SetPoint("TOPLEFT", bar, "TOPLEFT", -16, 15)
glow:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 16, -9)
glow:SetVertexColor(1, 0.68, 0.30)
glow:SetAlpha(0)

local anchor, anchorToken, pendingGUID, removedPlate, removedToken
local shownGUID, shownName, shownDetails, shownObjective, shownCount, shownOutOfRange
local lastX, lastY, fadingPlate, fadingToken
local enabled = true
local alpha, barAlpha, glowAlpha = 0, 0, 0
local shownTenths
local interaction, sentCast, recentCast, activeCast, pulseAt
local castWindow = 0.4

local function HideLabel(fade)
    if fade and not anchor then return end
    if fade and alpha > 0 and ((lastX and lastY) or anchorToken or shownGUID) then
        if lastX and lastY then
            -- A removed plate may be recycled before the fade completes.
            label:ClearAllPoints()
            label:SetPoint("CENTER", UIParent, "BOTTOMLEFT", lastX, lastY)
        else
            -- Restricted anchors may allow placement while withholding their screen coordinates.
            fadingPlate, fadingToken = anchor, anchorToken
        end
    else
        label:Hide()
        label:ClearAllPoints()
        alpha, barAlpha, glowAlpha = 0, 0, 0
        label:SetAlpha(0)
        bar:SetAlpha(0)
        glow:SetAlpha(0)
        shownGUID, pulseAt, fadingPlate, fadingToken = nil, nil, nil, nil
    end
    anchor, anchorToken, sentCast, recentCast = nil, nil, nil, nil
    lastX, lastY = nil, nil
end

local function ShowLabel(plate, token, guid, name, details, record, count, outOfRange)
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
        fadingPlate, fadingToken = nil, nil
        lastX, lastY = nil, nil
    end
    anchorToken, shownGUID, shownObjective, shownCount = token, guid, record, count
    if name ~= shownName or details ~= shownDetails then
        objectText:SetText(name)
        questText:SetText(details)
        questText:SetShown(details ~= nil)
        local width = math.min(286, math.ceil(math.max(objectText:GetUnboundedStringWidth(),
            details and questText:GetUnboundedStringWidth() or 0)) + 2)
        objectText:SetWidth(width)
        questText:SetWidth(width)
        label:SetSize(math.max(148, width + 22), details and 56 or 40)
        bar:SetWidth(math.max(128, math.min(232, width + 18)))
        shownName, shownDetails = name, details
    end
    if outOfRange ~= shownOutOfRange then
        if outOfRange then
            underline:SetVertexColor(0.50, 0.50, 0.50, 0.48)
            underlineGlow:SetVertexColor(0.32, 0.32, 0.32, 0.18)
            objectText:SetTextColor(0.62, 0.62, 0.62)
            questText:SetTextColor(0.70, 0.70, 0.70)
        else
            underline:SetVertexColor(0.72, 0.40, 0.14, 0.85)
            underlineGlow:SetVertexColor(0.62, 0.32, 0.10, 0.30)
            objectText:SetTextColor(1, 1, 0)
            questText:SetTextColor(0.933, 0.933, 0.933)
        end
        shownOutOfRange = outOfRange
    end
    if not label:IsShown() then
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
        or (objectID and addon.IsQuestieReady() and PublicText(ReadValue(questDB.QueryObjectSingle, objectID, "name")))
    if not name then return end

    local details = title and (count and ("%s  ·  %d/%d"):format(title, count, total) or title)
    local outOfRange = ReadValue(UnitIsInInteractRange, unit) == false
    return ShowLabel(plate, token, guid, name, details, record, count, outOfRange)
end

local function HasCurrentObject()
    if not (anchor and shownGUID) then return false end
    local plate, _, guid = GetObjectTarget()
    return plate == anchor and guid == shownGUID
end

local function RememberInteraction(now)
    interaction = {guid = shownGUID, at = now, expires = now + 2, record = shownObjective, count = shownCount}
end

local function CheckPickup(now)
    if not interaction then return end
    if now > interaction.expires then
        interaction = nil
        return
    end
    local record = interaction.record
    if record and interaction.count and ReadValue(questLog.IsOnQuest, record.questId) == true then
        local _, count = GetProgress(record.questId, record.objective)
        if count and count > interaction.count then
            if shownGUID == interaction.guid then pulseAt = now end
            interaction = nil
        end
    end
end

local function RefreshCast(now)
    local cast = activeCast
    if not cast then return end
    local ok, _, _, _, startMS, endMS, _, field7, field8, _, field10, field11 = pcall(cast.reader, "player")
    if ok then
        startMS, endMS = PublicValue(startMS), PublicValue(endMS)
        local barID
        if cast.channel then barID = PublicValue(field11) else barID = PublicValue(field10) end
        local matches
        if cast.barID ~= nil and barID ~= nil then
            matches = cast.barID == barID
        elseif cast.channel then
            matches = cast.spellID ~= nil and cast.spellID == PublicValue(field8)
        else
            matches = cast.guid ~= nil and cast.guid == PublicValue(field7)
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
    cast.startTime, cast.endTime = nil, nil
    -- The start event can precede the readable cast data by a frame.
    if now - cast.at > castWindow then activeCast = nil end
end

local castStarts = {
    UNIT_SPELLCAST_START = UnitCastingInfo,
    UNIT_SPELLCAST_CHANNEL_START = UnitChannelInfo,
}
local castEnds = {
    UNIT_SPELLCAST_STOP = true,
    UNIT_SPELLCAST_CHANNEL_STOP = true,
    UNIT_SPELLCAST_FAILED = true,
    UNIT_SPELLCAST_FAILED_QUIET = true,
    UNIT_SPELLCAST_INTERRUPTED = true,
}

local function TrackCast(cast)
    if activeCast == cast then return end
    if not interaction or interaction.guid ~= cast.object or interaction.cast
        or math.abs(cast.at - interaction.at) > castWindow then
        RememberInteraction(cast.at)
    end
    activeCast, interaction.cast = cast, cast
end

local function OnInteraction()
    if not HasCurrentObject() then return end
    local now = GetTime()
    if not (activeCast and interaction and interaction.guid == shownGUID) then RememberInteraction(now) end
    local cast = recentCast
    if cast and cast.object == shownGUID and not cast.otherTarget and now - cast.at <= castWindow then
        TrackCast(cast)
    end
end

local function OnPlayerCast(event, first, second, third)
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
    else
        local guid = PublicValue(first)
        if recentCast and (guid == nil or guid == recentCast.guid) then recentCast = nil end
        if activeCast and (guid == nil or guid == activeCast.guid) then activeCast = nil end
    end
end

local function Approach(value, goal, step)
    if value < goal then return math.min(value + step, goal) end
    return math.max(value - step, goal)
end

local function Animate(now, delta)
    if not label:IsShown() then return end
    if fadingPlate then
        if fadingPlate:IsForbidden() then
            HideLabel(false)
            return
        end
        local token = PublicText(PublicValue(fadingPlate.namePlateUnitToken))
        local guid = token and PublicText(ReadValue(UnitGUID, token))
        if (token and fadingToken and token ~= fadingToken) or (guid and shownGUID and guid ~= shownGUID) then
            HideLabel(false)
            return
        end
    end
    if anchor and ReadValue(label.IsAnchoringRestricted, label) ~= true then
        local ok, x, y = pcall(label.GetCenter, label)
        if ok then
            x, y = PublicValue(x), PublicValue(y)
            if type(x) == "number" and type(y) == "number" then lastX, lastY = x, y end
        end
    end

    alpha = Approach(alpha, anchor and 1 or 0, delta / (anchor and 0.18 or 0.36))
    label:SetAlpha(alpha)
    if alpha == 0 and not anchor then
        HideLabel(false)
        return
    end

    local cast = activeCast
    local casting = anchor and cast and cast.object == shownGUID and cast.endTime and now < cast.endTime
    if casting then
        bar:SetValue(math.max(0, math.min(1, (now - cast.startTime) / (cast.endTime - cast.startTime))))
        local tenths = math.ceil((cast.endTime - now) * 10)
        if tenths ~= shownTenths then
            timer:SetText(("%.1fs"):format(tenths / 10))
            shownTenths = tenths
        end
    end
    barAlpha = Approach(barAlpha, casting and 1 or 0, delta / (casting and 0.10 or 0.16))
    bar:SetAlpha(barAlpha)

    local pulse = pulseAt and math.max(0, 1 - (now - pulseAt) / 0.62) or 0
    if pulse == 0 then pulseAt = nil end
    local glowTarget = math.max(casting and 0.28 or 0, pulse * pulse * 0.60)
    glowAlpha = Approach(glowAlpha, glowTarget, delta / (glowTarget > glowAlpha and 0.10 or 0.22))
    glow:SetAlpha(glowAlpha)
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

local watchedCVars = {
    softtargetinteract = true,
    softtargetnameplateinteract = true,
    softtargeticoninteract = true,
    softtargeticongameobject = true,
}
driver:SetScript("OnEvent", function(_, event, token, newTarget, arg3, arg4)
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
        if fadingToken and PublicValue(token) == fadingToken
            and (not shownGUID or ReadValue(UnitGUID, fadingToken) ~= shownGUID) then
            HideLabel(false)
        end
        if not anchor then elapsed = interval end
    elseif event == "PLAYER_SOFT_TARGET_INTERACTION" then
        OnInteraction()
        elapsed = interval
    elseif event == "UNIT_SPELLCAST_SENT" or castStarts[event] or castEnds[event] then
        if PublicValue(token) ~= "player" or not (anchor or activeCast) then return end
        OnPlayerCast(event, newTarget, arg3, arg4)
        elapsed = interval
    elseif event == "QUEST_LOG_UPDATE" then
        elapsed = interval
    elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_DISABLED" then
        pendingGUID = nil
        elapsed = interval
    end
    if event == "PLAYER_ENTERING_WORLD" then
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
    "NAME_PLATE_UNIT_REMOVED", "QUEST_LOG_UPDATE", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "CVAR_UPDATE"}) do
    driver:RegisterEvent(event)
end
driver:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
for event in pairs(castStarts) do driver:RegisterUnitEvent(event, "player") end
for event in pairs(castEnds) do driver:RegisterUnitEvent(event, "player") end
if Questie.API and Questie.API.RegisterOnReady then Questie.API.RegisterOnReady(addon.RefreshQuestObjectNameplate) end
