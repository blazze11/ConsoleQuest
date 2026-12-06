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
    if finished == true or (hasCount and count >= total) then return true end
    if hasCount then return false, ("%d/%d"):format(count, total) end
    return finished
end

local function MatchObjective(objectID)
    local records = objectID and addon.IsQuestieReady() and tooltips.lookupByKey
        and tooltips.lookupByKey["o_" .. objectID]
    if not records then return end

    local known, matched, title, progress
    for _, record in pairs(records) do
        local objective, id = record.objective, record.questId
        -- Questie also registers quest givers and synthetic objectives under object keys.
        if objective and not (objective.isSpecial or objective.IsSourceItem or objective.IsRequiredSourceItem)
            and type(objective.Index) == "number" and objective.Index > 0 and objective.Index < 64 then
            known = true
            if ReadValue(questLog.IsOnQuest, id) == true
                and ReadValue(questLog.IsFailed, id) ~= true and ReadValue(questLog.ReadyForTurnIn, id) ~= true then
                local finished, count = GetProgress(id, objective)
                if finished ~= true then
                    if matched then return true, true end
                    matched = true
                    if finished == false then
                        title = PublicText(ReadValue(questLog.GetTitleForQuestID, id))
                        progress = title and count
                    end
                end
            end
        end
    end
    return known, matched, title, progress
end

local driver = CreateFrame("Frame")
driver:Hide()
local label = CreateFrame("Frame", nil, UIParent)
label:SetFrameStrata("MEDIUM")
label:EnableMouse(false)
label:Hide()

local background = label:CreateTexture(nil, "BACKGROUND")
background:SetAllPoints()
background:SetColorTexture(0.06, 0.045, 0.025, 0.88)

local objectText = label:CreateFontString(nil, "OVERLAY", "GameFontNormal")
objectText:SetPoint("TOP", 0, -4)
objectText:SetWordWrap(false)
local questText = label:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
questText:SetPoint("TOP", objectText, "BOTTOM", 0, -2)
questText:SetWordWrap(false)

local anchor, anchorToken, shownName, shownDetails, pendingGUID
local function HideLabel()
    if not anchor then return end
    label:Hide()
    label:ClearAllPoints()
    anchor, anchorToken = nil, nil
end

local function ShowLabel(plate, token, name, details)
    if anchor ~= plate then
        HideLabel()
        if not pcall(label.SetPoint, label, "BOTTOM", plate, "TOP", 0, 5) then return end
        anchor = plate
    end
    anchorToken = token
    if name ~= shownName or details ~= shownDetails then
        objectText:SetText(name)
        questText:SetText(details)
        questText:SetShown(details ~= nil)
        local width = math.min(286, math.ceil(math.max(objectText:GetUnboundedStringWidth(),
            details and questText:GetUnboundedStringWidth() or 0)) + 2)
        objectText:SetWidth(width)
        questText:SetWidth(width)
        label:SetSize(width + 14, details and 34 or 20)
        shownName, shownDetails = name, details
    end
    if not label:IsShown() then label:Show() end
    return true
end

local function UpdateLabel()
    -- A reported loss can arrive while the unit token still resolves to the previous target.
    if pendingGUID == false then return end
    local guid = PublicText(ReadValue(UnitGUID, unit))
    if guid and not guid:match("^GameObject%-") then return end

    local plate = ReadValue(getPlate, unit)
    if not (IsPublicTable(plate) and not plate:IsForbidden() and ReadValue(plate.IsVisible, plate) == true) then return end
    local token = PublicText(PublicValue(plate.namePlateUnitToken))
    local plateGUID = token and token ~= unit and PublicText(ReadValue(UnitGUID, token))
    if guid and plateGUID and plateGUID ~= guid then return end
    guid = guid or plateGUID
    if pendingGUID and guid and pendingGUID ~= guid then return end
    local objectID = guid and tonumber(guid:match("^GameObject%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
    if not objectID and (guid or ReadValue(UnitIsGameObject, unit) ~= true) then return end
    if guid then pendingGUID = nil end

    local known, matched, title, progress = MatchObjective(objectID)
    if not matched and (known or ReadValue(questLog.UnitIsRelatedToActiveQuest, unit) ~= true) then return end
    local name = PublicText(ReadValue(UnitName, unit))
        or (objectID and addon.IsQuestieReady() and PublicText(ReadValue(questDB.QueryObjectSingle, objectID, "name")))
    if not name then return end

    local details = title and (progress and (title .. "  ·  " .. progress) or title)
    return ShowLabel(plate, token, name, details)
end

-- A soft target can change before its plate exists. Keep checking while the label is visible
-- so a hidden or rebound frame cannot hold a stale label between nameplate events.
local interval = 0.12
local elapsed, retries = 0, 0
driver:SetScript("OnUpdate", function(self, delta)
    elapsed = elapsed + delta
    if elapsed < interval then return end
    elapsed = 0
    if UpdateLabel() then
        retries = 8
    else
        HideLabel()
        retries = retries - 1
        if retries <= 0 then
            pendingGUID = nil
            self:Hide()
        end
    end
end)

function addon.RefreshQuestObjectNameplate()
    local settings = QuestieControllerDetailsSettings
    if type(settings) == "table" and settings.showQuestObjectNameplates == false then
        HideLabel()
        pendingGUID = nil
        driver:Hide()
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
driver:SetScript("OnEvent", function(_, event, token, newTarget)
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
    elseif event == "NAME_PLATE_UNIT_ADDED" and not anchor then
        elapsed = interval
    elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_DISABLED" then
        pendingGUID = nil
    end
    if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_DISABLED"
        or (event == "NAME_PLATE_UNIT_REMOVED" and anchorToken and PublicValue(token) == anchorToken) then
        HideLabel()
    end
    addon.RefreshQuestObjectNameplate()
end)
for _, event in ipairs({"PLAYER_ENTERING_WORLD", "PLAYER_SOFT_INTERACT_CHANGED", "NAME_PLATE_UNIT_ADDED",
    "NAME_PLATE_UNIT_REMOVED", "QUEST_LOG_UPDATE", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "CVAR_UPDATE"}) do
    driver:RegisterEvent(event)
end
if Questie.API and Questie.API.RegisterOnReady then Questie.API.RegisterOnReady(addon.RefreshQuestObjectNameplate) end
