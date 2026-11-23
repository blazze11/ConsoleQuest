local _, addon = ...

local db = QuestieLoader:ImportModule("QuestieDB")
local questLib = QuestieLoader:ImportModule("QuestieLib")
local corrections = QuestieLoader:ImportModule("QuestieCorrections")
local data = QuestieLoader:ImportModule("TrackerData")
local utils = QuestieLoader:ImportModule("TrackerUtils")
local xpData = QuestieLoader:ImportModule("QuestXP")
local compat = QuestieLoader:ImportModule("QuestieCompat")
local log = C_QuestLog or {}
local rewardDataAvailable = HaveQuestRewardData or HaveQuestData or log.HaveQuestData
local coinText = GetCoinTextureString or (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString)
local itemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local instantItemInfo = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local itemIcon = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
local requestItem = C_Item and C_Item.RequestLoadItemDataByID
local requestedItems = {}

local function Read(api, ...)
    if api then
        local ok, value, texture, count, quality, _, itemId = pcall(api, ...)
        if ok and not (issecretvalue and issecretvalue(value)) then
            return value, texture, count, quality, itemId
        end
    end
end

local function RequestItem(id)
    if id and requestItem and not requestedItems[id] then
        requestedItems[id] = true
        pcall(requestItem, id)
    end
end

local function DescribeItem(item)
    if instantItemInfo and item.itemId then
        local ok, _, itemType, subtype, equipLoc, icon, class, subclass = pcall(instantItemInfo, item.itemId)
        if ok then
            local slot = equipLoc and _G[equipLoc]
            -- Miscellaneous armor includes rings and necklaces, which only need their slot name.
            local showSubtype = subtype and (class == 2 or (class == 4 and subclass ~= 0))
            item.slotName, item.subtype = slot, subtype
            item.typeText = slot or (subtype ~= "" and subtype) or itemType
            if slot and showSubtype and subtype ~= "" and subtype ~= slot then
                item.typeText = slot .. ", " .. subtype
            end
            item.icon = item.icon or icon
        end
    end
end

local function BossLootItem(id)
    local name, _, quality = Read(itemInfo, id)
    local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if not name then RequestItem(id) end
    local item = {itemId = id, name = name or ("Item #" .. id), icon = Read(itemIcon, id), cached = name ~= nil}
    DescribeItem(item)
    return item, color and color.hex and (color.hex .. item.name .. "|r") or item.name
end

function addon.GetFollowUps(questId)
    local query = db.QueryQuestSingle
    if not (query and questLib.GetColoredQuestName and query(questId, "name")) then
        return {}, "Questie has no chain data for this quest"
    end

    local list, seen = {}, {[questId] = true}
    local id = query(questId, "nextQuestInChain")
    while type(id) == "number" and id > 0 and not seen[id] do
        if (corrections.hiddenQuests and corrections.hiddenQuests[id]) or not query(id, "name") then
            break
        end
        seen[id] = true
        list[#list + 1] = {id = id, text = questLib:GetColoredQuestName(id, true, false)}
        id = query(id, "nextQuestInChain")
    end
    return list, "No follow-ups listed by Questie"
end

local function ZoneName(id, quest)
    if quest and quest.zoneName then
        return quest.zoneName
    end
    local zone = (quest and quest.zoneOrSort) or Read(db.QueryQuestSingle, id, "zoneOrSort")
    if type(zone) == "number" and zone > 0 and utils.GetZoneNameByID then
        return utils:GetZoneNameByID(zone)
    end
    local mapId = Read(compat.GetQuestUiMapID, id)
    local map = mapId and C_Map and C_Map.GetMapInfo(mapId)
    if map then
        return map.name
    end
    if type(zone) == "number" and zone < 0 and utils.GetCategoryNameByID then
        return utils:GetCategoryNameByID(zone)
    end
end

local function Objectives(id, quest, fallback)
    local list = {}
    for _, objective in ipairs(quest and quest.Objectives or {}) do
        if type(objective.Description) == "string" and objective.Description ~= "" then
            local color = objective.Completed and "|cff79ca91" or "|cfff2e8d5"
            list[#list + 1] = color .. objective.Description .. "|r"
        end
    end
    if #list == 0 then
        local native = Read(log.GetQuestObjectives, id)
        for _, objective in ipairs(type(native) == "table" and native or {}) do
            if type(objective.text) == "string" and objective.text ~= "" then
                list[#list + 1] = objective.text
            end
        end
    end
    if #list == 0 then
        local stored = Read(db.QueryQuestSingle, id, "objectivesText")
        if type(stored) == "string" and stored ~= "" then
            list[1] = stored
        elseif type(stored) == "table" then
            for _, text in ipairs(stored) do
                if type(text) == "string" and text ~= "" then
                    list[#list + 1] = text
                end
            end
        end
    end
    return #list > 0 and table.concat(list, "\n\n") or fallback or "No objective text available"
end

function addon.GetChainTrackerObjectives(id)
    local quest = data.GetQuest(id)
    if quest then return (Objectives(id, quest):gsub("\n%s*\n", "\n")) end
end

local function ItemRewards(kind, countAPI, infoAPI, id)
    local items = {}
    local count = tonumber((Read(countAPI, id))) or 0
    for i = 1, count do
        local name, icon, amount, quality, itemId = Read(infoAPI, i, id)
        itemId = type(itemId) == "number" and itemId > 0 and itemId or nil
        if (not name or name == "") and itemId then
            name = Read(C_Item and C_Item.GetItemNameByID, itemId) or "Item #" .. itemId
        end
        if type(name) == "string" and name ~= "" then
            local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
            if color and color.hex then
                name = color.hex .. name .. "|r"
            end
            if type(amount) == "number" and amount > 1 then
                name = name .. "   ×" .. amount
            end
            items[#items + 1] = {name = name, icon = icon, itemId = itemId, slot = i, kind = kind}
        end
    end
    return items
end

function addon.GetQuestRewardXPText(id, loaded)
    if loaded == nil then loaded = Read(rewardDataAvailable, id) == true end
    local xp = Read(GetQuestLogRewardXP, id)
    local estimated
    if (not loaded or xp == nil) and (xp == nil or xp == 0) and xpData.GetQuestLogRewardXP then
        xp = Read(xpData.GetQuestLogRewardXP, xpData, id, false)
        estimated = true
    end
    if type(xp) == "number" and xp > 0 then
        return (BreakUpLargeNumbers and BreakUpLargeNumbers(xp) or tostring(xp))
            .. (estimated and " XP (estimate)" or " XP")
    end
end

local function Rewards(id, loaded)
    local fixed = ItemRewards("reward", GetNumQuestLogRewards, GetQuestLogRewardInfo, id)
    local choices = ItemRewards("choice", GetNumQuestLogChoices, GetQuestLogChoiceInfo, id)
    local currencyAPI = (C_QuestInfoSystem and C_QuestInfoSystem.GetQuestRewardCurrencies) or log.GetQuestRewardCurrencies
    local currencies = Read(currencyAPI, id)
    for _, currency in ipairs(type(currencies) == "table" and currencies or {}) do
        if currency.name and currency.totalRewardAmount then
            fixed[#fixed + 1] = {name = currency.name .. "   ×" .. currency.totalRewardAmount, icon = currency.texture}
        end
    end
    local xpText = addon.GetQuestRewardXPText(id, loaded)
    local money = Read(GetQuestLogRewardMoney, id)
    local summary = {}
    if xpText then summary[#summary + 1] = xpText end
    if type(money) == "number" and money > 0 and coinText then
        summary[#summary + 1] = coinText(money)
    end
    return summary, fixed, choices
end

function addon.GetQuestPreview(id)
    local quest = data.GetQuest and data.GetQuest(id)
    local loaded = Read(rewardDataAvailable, id) == true
    local summary, fixed, choices = Rewards(id, loaded)
    local items = {}
    for _, reward in ipairs(fixed) do items[#items + 1] = reward.name end
    for _, choice in ipairs(choices) do items[#items + 1] = choice.name end
    for i = 1, math.min(3, #items) do
        local more = i == 3 and #items > 3 and ("  ·  +" .. (#items - 3) .. " more") or ""
        summary[#summary + 1] = items[i] .. more
    end
    return ZoneName(id, quest) or "Zone unavailable",
        Objectives(id, quest):gsub("\n%s*\n", "\n"), table.concat(summary, "\n"), loaded
end

addon.RequestQuestPreview = log.RequestLoadQuestByID

addon.QuestPanelWidth = 404

local journalIcons = {
    journal = "INV_Misc_Book_09",
    dungeon = "INV_Misc_Map09",
    chain = "Spell_Frost_ChainsOfIce",
    key = "INV_Misc_Key_03",
    tools = "INV_Misc_Gear_02",
    restore = "INV_Misc_ScrollUnrolled02",
    focus = "INV_Misc_Spyglass_01",
    watch = "INV_Misc_PocketWatch_01",
    conceal = "Ability_Rogue_Feint",
    skip = "Ability_Rogue_Shadowstep",
    waypoint = "Ability_Tracking",
    turnIn = "INV_Letter_01",
    note = "INV_Misc_Note_01",
    send = "INV_Misc_ScrollRolled04b",
    share = "INV_Misc_Gift_01",
    abandon = "INV_Misc_Bomb_01",
    spent = "INV_Misc_Book_14",
    torch = "INV_Torch_Lit",
    empty = "INV_Misc_NoteBlank1c",
}

function addon.GetJournalIcon(key)
    return "Interface\\Icons\\" .. (journalIcons[key] or journalIcons.note)
end

function addon.StyleJournalChoice(row)
    local rule = row:CreateTexture(nil, "BACKGROUND")
    rule:SetPoint("BOTTOMLEFT", 5, 0)
    rule:SetPoint("BOTTOMRIGHT", -5, 0)
    rule:SetHeight(1)
    rule:SetColorTexture(0.82, 0.62, 0.36, 0.22)

    row.selected = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.selected:SetAllPoints()
    row.selected:SetColorTexture(1, 1, 1)
    row.selected:SetGradient("HORIZONTAL",
        CreateColor(0.36, 0.20, 0.10, 0.97), CreateColor(0.20, 0.10, 0.055, 0.9))
    row.selectionEdge = row:CreateTexture(nil, "BORDER")
    row.selectionEdge:SetPoint("TOPLEFT")
    row.selectionEdge:SetPoint("BOTTOMLEFT")
    row.selectionEdge:SetWidth(3)
    row.selectionEdge:SetColorTexture(0.96, 0.72, 0.35, 1)
end

function addon.CreateJournalChoiceIcon(row, size)
    local rim = row:CreateTexture(nil, "ARTWORK")
    rim:SetPoint("LEFT", 10, 0)
    rim:SetSize(size, size)
    rim:SetColorTexture(0.60, 0.39, 0.21, 1)
    local icon = row:CreateTexture(nil, "ARTWORK", nil, 1)
    icon:SetPoint("TOPLEFT", rim, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", rim, "BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    return icon
end

function addon.StyleQuestPanel(frame, headerHeight, footerHeight)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14,
        insets = {left = 3, right = 3, top = 3, bottom = 3},
    })
    if footerHeight then
        frame:SetBackdropColor(0.085, 0.047, 0.026, 0.99)
        frame:SetBackdropBorderColor(0.79, 0.57, 0.30, 0.97)

        local paper = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
        paper:SetPoint("TOPLEFT", 5, -5)
        paper:SetPoint("BOTTOMRIGHT", -5, 5)
        paper:SetTexture("Interface\\AchievementFrame\\UI-GuildAchievement-Parchment-Horizontal")
        paper:SetVertexColor(0.40, 0.33, 0.27)

        local spine = frame:CreateTexture(nil, "BORDER")
        spine:SetPoint("TOPLEFT", 4, -4)
        spine:SetPoint("BOTTOMLEFT", 4, 4)
        spine:SetWidth(13)
        spine:SetColorTexture(1, 1, 1)
        spine:SetGradient("HORIZONTAL",
            CreateColor(0.095, 0.037, 0.021, 1), CreateColor(0.12, 0.048, 0.024, 0))

        local seam = frame:CreateTexture(nil, "BORDER", nil, 1)
        seam:SetPoint("TOPLEFT", 10, -5)
        seam:SetPoint("BOTTOMLEFT", 10, 5)
        seam:SetWidth(1)
        seam:SetColorTexture(0.73, 0.47, 0.23, 0.55)
    else
        frame:SetBackdropColor(0.065, 0.047, 0.03, 0.96)
        frame:SetBackdropBorderColor(0.62, 0.43, 0.24, 0.95)
    end

    local header = frame:CreateTexture(nil, "BORDER")
    header:SetPoint("TOPLEFT", footerHeight and 12 or 4, -4)
    header:SetPoint("TOPRIGHT", -4, -4)
    header:SetHeight(headerHeight)
    header:SetColorTexture(1, 1, 1)
    if footerHeight then
        header:SetGradient("VERTICAL", CreateColor(0.17, 0.07, 0.035, 0), CreateColor(0.25, 0.105, 0.052, 0.95))
    else
        header:SetGradient("VERTICAL", CreateColor(0.14, 0.09, 0.05, 0), CreateColor(0.24, 0.16, 0.09, 0.78))
    end

    if not footerHeight then return end
    local footerRule = frame:CreateTexture(nil, "BORDER")
    footerRule:SetPoint("BOTTOMLEFT", 17, footerHeight)
    footerRule:SetPoint("BOTTOMRIGHT", -17, footerHeight)
    footerRule:SetHeight(1)
    footerRule:SetColorTexture(0.84, 0.63, 0.36, 0.53)
    return footerRule
end

function addon.CreateQuestPanelCloseButton(frame, onClick)
    local button = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    button:SetSize(22, 22)
    button:SetPoint("TOPRIGHT", -3, -2)
    button:SetScript("OnClick", onClick)
end

local card = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
local detailTop, detailBottom, detailContentWidth = 87, 65, 351
local dungeonListTop, dungeonListHeight = 49, 500
local dungeonSummaryTop = 135
local dungeonQuestHeight = 560
addon.QuestDetails = card
card:SetSize(addon.QuestPanelWidth, 368)
card:SetFrameStrata("FULLSCREEN_DIALOG")
card:SetClampedToScreen(true)
card:SetMovable(true)
card:EnableMouse(true)
local detailRule = addon.StyleQuestPanel(card, 82, 60)
local detailFooter = addon.CreateJournalFooter(card, 17, detailRule)
card:Hide()

local nameText = card:CreateFontString(nil, "OVERLAY", QuestFont_Huge and "QuestFont_Huge" or "GameFontNormalLarge")
nameText:SetPoint("TOPLEFT", 20, -16)
nameText:SetPoint("TOPRIGHT", -34, -16)
nameText:SetJustifyH("LEFT")
nameText:SetMaxLines(2)
nameText:SetTextColor(1, 0.85, 0.61)
local bossIcon = "Interface\\Icons\\Ability_Creature_Cursed_02"
local bossHeaderPortrait = card:CreateTexture(nil, "ARTWORK")
bossHeaderPortrait:SetPoint("TOPRIGHT", -30, -26)
bossHeaderPortrait:SetSize(62, 62)
bossHeaderPortrait:SetTexture(bossIcon)
bossHeaderPortrait:Hide()
local zone = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
zone:SetPoint("TOPLEFT", 20, -58)
zone:SetWidth(238)
zone:SetJustifyH("LEFT")
zone:SetMaxLines(1)
zone:SetTextColor(0.85, 0.73, 0.52)
local bossMeta = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
bossMeta:SetPoint("TOPLEFT", 20, -64)
bossMeta:SetPoint("TOPRIGHT", -98, -64)
bossMeta:SetJustifyH("LEFT")
bossMeta:SetSpacing(3)
local bossRule = card:CreateTexture(nil, "ARTWORK")
bossRule:SetPoint("TOPLEFT", 20, -98)
bossRule:SetPoint("TOPRIGHT", -33, -98)
bossRule:SetHeight(1)
bossRule:SetColorTexture(0.65, 0.48, 0.26, 0.42)

local dungeonSummary = CreateFrame("Frame", nil, card)
dungeonSummary:SetPoint("TOPLEFT", 20, -48)
dungeonSummary:SetSize(detailContentWidth, 80)
dungeonSummary:Hide()
local function CreateDungeonFact(label, x, y, width)
    local heading = dungeonSummary:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    heading:SetPoint("TOPLEFT", x, y)
    heading:SetText(label)
    local value = dungeonSummary:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    value:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -3)
    value:SetWidth(width)
    value:SetJustifyH("LEFT")
    value:SetMaxLines(1)
    return value
end
local dungeonLevels = CreateDungeonFact("Level range", 0, 0, 94)
local dungeonZone = CreateDungeonFact("Zone", 104, 0, 145)
local dungeonEncounters = CreateDungeonFact("Encounters", 264, 0, 87)
local dungeonFaction = CreateDungeonFact("Entrance faction", 0, -38, 150)
local dungeonQuestCount = CreateDungeonFact("Quest progress", 160, -38, 170)
local dungeonTrackingText = dungeonSummary:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
dungeonTrackingText:SetPoint("TOPLEFT", 0, -68)
dungeonTrackingText:SetWidth(detailContentWidth)
dungeonTrackingText:SetJustifyH("LEFT")
dungeonTrackingText:SetMaxLines(1)
dungeonTrackingText:Hide()

addon.CreateQuestPanelCloseButton(card, function() card:Close() end)
local dragHeader = CreateFrame("Frame", nil, card)
dragHeader:SetPoint("TOPLEFT", 4, -4)
dragHeader:SetPoint("TOPRIGHT", -28, -4)
dragHeader:SetHeight(37)
addon.EnableJournalBack(dragHeader)
dragHeader:RegisterForDrag("LeftButton")
dragHeader:Hide()

local function AnchorCard(self)
    local settings = QuestieControllerDetailsSettings
    local position = not self.anchorToPreview and not self.movePreview and self.dungeonBrowser
        and type(settings) == "table" and settings.dungeonPanelPosition
    self:ClearAllPoints()
    if type(position) == "table" and type(position.x) == "number" and type(position.y) == "number"
        and position.x >= 0 and position.x <= 1 and position.y >= 0 and position.y <= 1 then
        self:SetPoint("TOPLEFT", UIParent, "TOPLEFT",
            position.x * UIParent:GetWidth(), -position.y * UIParent:GetHeight())
    else
        self:SetPoint("TOPLEFT", self.preview, "TOPLEFT", 0, 0)
    end
end

local function FinishDungeonDrag(self)
    if not self.draggingDungeon then return end
    self.draggingDungeon = nil
    self:StopMovingOrSizing()
    self:SetUserPlaced(false)
    local left, top = self:GetLeft(), self:GetTop()
    local rootLeft, rootTop = UIParent:GetLeft(), UIParent:GetTop()
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    if not (left and top and rootLeft and rootTop and width > 0 and height > 0) then return end
    local scale = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local position = {
        x = math.max(0, math.min(1, (left * scale - rootLeft) / width)),
        y = math.max(0, math.min(1, (rootTop - top * scale) / height)),
    }
    if self.movePreview then
        self.movePreview(position)
    else
        if type(QuestieControllerDetailsSettings) ~= "table" then QuestieControllerDetailsSettings = {} end
        QuestieControllerDetailsSettings.dungeonPanelPosition = position
    end
    AnchorCard(self)
end

dragHeader:SetScript("OnDragStart", function()
    card.draggingDungeon = true
    card:StartMoving()
end)
dragHeader:SetScript("OnDragStop", function()
    FinishDungeonDrag(card)
    if card.movePreview then card:Refresh() end
end)

function card:ResetPosition()
    FinishDungeonDrag(self)
    local settings = QuestieControllerDetailsSettings
    if type(settings) == "table" then settings.dungeonPanelPosition = nil end
    if self.preview then AnchorCard(self) end
end

local function CreateDetailScroll(parent)
    if ScrollUtil and ScrollUtil.InitScrollFrameWithScrollBar then
        local ok, bar = pcall(CreateFrame, "EventFrame", nil, parent, "MinimalScrollBar")
        if ok and bar then
            -- ScrollFrameTemplate adds its own scrollbar on some clients.
            local frame = CreateFrame("ScrollFrame", nil, parent)
            bar:SetPoint("TOPLEFT", frame, "TOPRIGHT", 8, -2)
            bar:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", 8, 2)
            if pcall(ScrollUtil.InitScrollFrameWithScrollBar, frame, bar) then
                addon.EnableJournalBack(frame)
                frame:EnableMouseWheel(true)
                if frame.SetPanExtent then frame:SetPanExtent(36) end
                bar:Hide()
                frame:HookScript("OnScrollRangeChanged", function(_, _, height)
                    bar:SetShown(frame:IsShown() and height > 0)
                end)
                return frame, bar
            end
            frame:Hide()
            bar:Hide()
        end
    end
    local frame = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    addon.EnableJournalBack(frame)
    return frame
end

local scroll, scrollBar = CreateDetailScroll(card)
scroll:SetPoint("TOPLEFT", 20, -detailTop)
scroll:SetPoint("BOTTOMRIGHT", -33, detailBottom)
local content = CreateFrame("Frame", nil, scroll)
content:SetSize(detailContentWidth, 1)
scroll:SetScrollChild(content)

local rows, focusRows = {}, {}
local rewardTooltip
local rewardTextSource
local rewardInspection

local activePortraits, freePortraits = {}, {}

local function ReleasePortrait(anchor, portrait)
    local texture = portrait.texture
    texture:Hide()
    texture:SetTexture(nil)
    texture:ClearAllPoints()
    texture:SetParent(UIParent)
    anchor:SetAlpha(1)
    freePortraits[#freePortraits + 1] = texture
    activePortraits[anchor] = nil
end

local function LoadBossPortrait(anchor, displayID)
    local parent = anchor:GetParent()
    local texture = table.remove(freePortraits) or parent:CreateTexture(nil, "ARTWORK", nil, 1)
    texture:SetParent(parent)
    texture:SetAllPoints(anchor)
    activePortraits[anchor] = {texture = texture, displayID = displayID}
    local ok = pcall(SetPortraitTextureFromCreatureDisplayID, texture, displayID)
    local rendered = ok and texture:GetTexture()
    if not rendered or rendered == 0 or rendered == "" then
        texture:Hide()
        return
    end
    texture:Show()
    anchor:SetAlpha(0)
end

function card:UpdateBossPortraits()
    if not SetPortraitTextureFromCreatureDisplayID or not (self.lootDungeon or next(activePortraits)) then return end
    local visible = {}
    if self:IsShown() and self.lootDungeon and not self.inspectedKey then
        if self.boss then
            visible[bossHeaderPortrait] = self.boss.displayID
        else
            local top = scroll:GetVerticalScroll()
            local bottom = top + scroll:GetHeight()
            for _, row in ipairs(focusRows) do
                if row.y < bottom and row.y + row:GetHeight() > top then
                    visible[row.icon] = row.quest.boss.displayID
                end
            end
        end
    end
    for anchor, portrait in pairs(activePortraits) do
        if visible[anchor] ~= portrait.displayID then ReleasePortrait(anchor, portrait) end
    end
    for anchor, displayID in pairs(visible) do
        if not activePortraits[anchor] then
            LoadBossPortrait(anchor, displayID)
        end
    end
end

local function BlizzardQuestText(id)
    local index = Read(compat.GetQuestLogIndexByID or log.GetLogIndexForQuestID, id)
    local description, objectives
    if type(index) == "number" and index > 0 then
        description, objectives = Read(GetQuestLogQuestText, index)
    elseif type(GetQuestID) == "function" and QuestFrame and QuestFrame:IsShown() and Read(GetQuestID) == id then
        description, objectives = Read(GetQuestText), Read(GetObjectiveText)
    end
    if issecretvalue and issecretvalue(objectives) then objectives = nil end
    description = type(description) == "string" and description:find("%S") and description or nil
    objectives = type(objectives) == "string" and objectives:find("%S") and objectives or nil
    return description, objectives
end

local function HideReward()
    if rewardTooltip then
        rewardTooltip:ClearLines()
        rewardTooltip:Hide()
    end
end

local function HideRewardInspection()
    local inspection = rewardInspection
    if not inspection or not inspection.view:IsShown() then return end
    for _, line in ipairs(inspection.lines) do
        line.left:SetText("")
        line.right:SetText("")
    end
    inspection.price:SetText("")
    inspection.rewards, inspection.position = nil, nil
    inspection.view:Hide()
end

local rewardTop = 66
local rewardTextSourceName = "QuestieControllerDetailsRewardTextSource"

local function RewardTextSource()
    if not rewardTextSource then
        rewardTextSource = CreateFrame("GameTooltip", rewardTextSourceName, UIParent, "GameTooltipTemplate")
        rewardTextSource:SetAlpha(0)
        rewardTextSource:EnableMouse(false)
    end
    return rewardTextSource
end

local function ColorTooltipText(text, source)
    if text == "" then return text end
    local r, g, b = Read(source.GetTextColor, source)
    if not r or (issecretvalue and (issecretvalue(g) or issecretvalue(b))) or (r == 1 and g == 1 and b == 1) then
        return text
    end
    return ("|cff%02x%02x%02x%s|r"):format(
        math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5), text)
end

local function SetRewardTooltipItem(tip, item, questId)
    tip:ClearLines()
    if tip.SetQuestLogItem and item.slot then
        pcall(tip.SetQuestLogItem, tip, item.kind, item.slot, questId)
    end
    local _, link = tip:GetItem()
    if issecretvalue and issecretvalue(link) then link = nil end
    local linkedId = link and tonumber(link:match("item:(%d+)"))
    if item.itemId and linkedId ~= item.itemId and tip.SetItemByID then
        tip:ClearLines()
        pcall(tip.SetItemByID, tip, item.itemId)
        _, link = tip:GetItem()
        if issecretvalue and issecretvalue(link) then link = nil end
    end
    return link
end

local function InlineItemStats(item, questId)
    if item.cached == false then return "Loading item stats…" end
    local tip = RewardTextSource()
    tip:SetOwner(UIParent, "ANCHOR_NONE")
    local link = SetRewardTooltipItem(tip, item, questId)
    item.itemId = item.itemId or link and tonumber(link:match("item:(%d+)"))
    local loading = item.slot and item.itemId and not Read(itemInfo, item.itemId)
    if loading then RequestItem(item.itemId) end
    local lines, count, gap = {}, 0, false
    for i = 2, tip:NumLines() do
        local leftSource = _G[rewardTextSourceName .. "TextLeft" .. i]
        local rightSource = _G[rewardTextSourceName .. "TextRight" .. i]
        local left = leftSource and leftSource:IsShown() and Read(leftSource.GetText, leftSource) or ""
        local right = rightSource and rightSource:IsShown() and Read(rightSource.GetText, rightSource) or ""
        left, right = left:find("%S") and left or "", right:find("%S") and right or ""
        if left == "" and right == "" then
            gap = count > 0
        elseif left ~= item.slotName and (right == "" or right ~= item.subtype) then
            if gap then lines[#lines + 1] = "" end
            left, right = ColorTooltipText(left, leftSource), ColorTooltipText(right, rightSource)
            lines[#lines + 1] = left == "" and right or right == "" and left or left .. "   ·   " .. right
            count, gap = count + 1, false
            if count == 8 then break end
        end
    end
    tip:ClearLines()
    tip:Hide()
    return #lines > 0 and table.concat(lines, "\n") or loading and "Loading item stats…" or "View full item details"
end

local rewardPriceHeight = 20
local function CreateRewardInspection()
    local view = CreateFrame("Frame", nil, card)
    view:SetAllPoints()
    local icon = view:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 20, -18)
    icon:SetSize(34, 34)
    local heading = view:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    heading:SetPoint("LEFT", icon, "RIGHT", 10, 0)
    local price = view:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    price:SetPoint("BOTTOMLEFT", 20, detailBottom)
    price:SetTextColor(1, 0.82, 0.45)
    local compareHint = view:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    compareHint:SetPoint("TOPRIGHT", -33, -29)

    local pane, bar = CreateDetailScroll(view)
    pane:SetPoint("TOPLEFT", 20, -rewardTop)
    pane:SetPoint("BOTTOMRIGHT", -33, detailBottom + rewardPriceHeight)
    local body = CreateFrame("Frame", nil, pane)
    body:SetSize(detailContentWidth, 1)
    pane:SetScrollChild(body)
    return {
        view = view, icon = icon, heading = heading, price = price, compareHint = compareHint,
        pane = pane, bar = bar, body = body, lines = {},
    }
end

local function FitRewardInspection(inspection)
    inspection.price:SetPoint("BOTTOMLEFT", 20, detailBottom)
    inspection.pane:SetPoint("BOTTOMRIGHT", -33, detailBottom + rewardPriceHeight)
    card:FitToHeight(rewardTop + inspection.body:GetHeight() + detailBottom + rewardPriceHeight + 4, rewardTop)
    inspection.pane:UpdateScrollChildRect()
    if inspection.bar then inspection.bar:SetShown(inspection.pane:GetVerticalScrollRange() > 0) end
end

local function CopyTooltipText(target, source)
    local value = source and source:IsShown() and Read(source.GetText, source)
    local hasText = type(value) == "string" and value ~= ""
    target:SetText(hasText and value or "")
    if hasText then
        target:SetTextColor(source:GetTextColor())
    else
        target:SetTextColor(1, 1, 1)
    end
    return hasText
end

local function RenderRewardText(inspection, tip, item)
    local y = 0
    local count = math.max(1, tip:NumLines())
    for i = 1, count do
        local line = inspection.lines[i]
        if not line then
            local left = inspection.body:CreateFontString(nil, "ARTWORK", i == 1 and "GameFontNormalLarge" or "GameFontHighlight")
            left:SetJustifyH("LEFT")
            local right = inspection.body:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            right:SetJustifyH("RIGHT")
            line = {left = left, right = right}
            inspection.lines[i] = line
        end
        local hasLeft = CopyTooltipText(line.left, _G[rewardTextSourceName .. "TextLeft" .. i])
        local hasRight = CopyTooltipText(line.right, _G[rewardTextSourceName .. "TextRight" .. i])
        if i == 1 and not hasLeft then line.left:SetText(item.name) end

        line.left:SetPoint("TOPLEFT", inspection.body, "TOPLEFT", 0, -y)
        line.right:SetPoint("TOPRIGHT", inspection.body, "TOPRIGHT", 0, -y)
        local rightWidth = hasRight and math.min(150, math.ceil(line.right:GetUnboundedStringWidth())) or 0
        line.right:SetWidth(math.max(1, rightWidth))
        line.left:SetWidth(hasRight and detailContentWidth - rightWidth - 12 or detailContentWidth)
        line.left:Show()
        line.right:SetShown(hasRight)
        local height = math.max(line.left:GetStringHeight(), hasRight and line.right:GetStringHeight() or 0)
        y = y + (height > 0 and math.ceil(height) + 3 or 6)
    end
    for i = count + 1, #inspection.lines do
        inspection.lines[i].left:Hide()
        inspection.lines[i].right:Hide()
    end
    inspection.body:SetHeight(math.max(1, y))
end

local function AddRewardComparison(tip, reward, comparison)
    local function EquippedName(equipped)
        return Read(C_Item and C_Item.GetItemNameByID, equipped.guid or equipped.hyperlink) or "equipped item"
    end

    local function AddEquipped(equipped, secondHand)
        local name = EquippedName(equipped)
        if secondHand then name = name .. " + " .. EquippedName(secondHand) end
        tip:AddLine(" ")
        tip:AddLine("Compared with " .. name, 1, 0.82, 0.45)
        local differences = Read(C_TooltipComparison.GetItemComparisonDelta, reward, equipped, secondHand, false)
        if type(differences) ~= "table" then
            tip:AddLine("Stat differences unavailable")
        elseif #differences == 0 then
            tip:AddLine("No stat changes")
        else
            for _, line in ipairs(differences) do tip:AddLine(line) end
        end
    end

    local methods = Enum and Enum.TooltipComparisonMethod
    local additional = comparison.additionalItems or {}
    local withBothHands = methods and comparison.method == methods.WithBothHands
    AddEquipped(comparison.item, withBothHands and additional[1] or nil)
    if methods and comparison.method == methods.Single then
        for _, item in ipairs(additional) do AddEquipped(item) end
    end
end

local function ShowReward(row)
    local item = row.reward
    local inspection = card.inspectedKey and rewardInspection
    local tip
    if inspection then
        inspection.view:Show()
        tip = RewardTextSource()
        tip:SetOwner(UIParent, "ANCHOR_NONE")
    else
        if not rewardTooltip then
            rewardTooltip = CreateFrame("GameTooltip", "QuestieControllerDetailsRewardTooltip", UIParent, "GameTooltipTemplate")
            rewardTooltip:SetClampedToScreen(true)
        end
        tip = rewardTooltip
        tip:SetOwner(card, card.alignLeft and "ANCHOR_RIGHT" or "ANCHOR_LEFT")
    end
    local link = SetRewardTooltipItem(tip, item, card.questId)
    if tip:NumLines() == 0 then
        tip:AddLine(item.name)
    end
    local price
    if itemInfo and (link or item.itemId) then
        price = select(12, pcall(itemInfo, link or item.itemId))
    end
    if issecretvalue and issecretvalue(price) then price = nil end
    local hasVendorPrice = type(price) == "number" and price > 0 and coinText ~= nil
    local priceText
    if hasVendorPrice then
        priceText = "Vendor price (each)  " .. coinText(price)
    elseif price == 0 then
        priceText = "No vendor sell price"
    else
        priceText = "Vendor price unavailable"
    end
    if inspection then
        local count = #inspection.rewards
        local title = card.boss and "Boss loot" or "Quest reward"
        inspection.heading:SetText(count > 1 and ("%s   %d / %d"):format(title, inspection.position, count) or title)
        inspection.price:SetText(priceText)
        inspection.icon:SetTexture(item.icon or 134400)
        if not link and item.itemId then
            local _, cachedLink = Read(itemInfo, item.itemId)
            link = cachedLink
        end
        local reward = link and {hyperlink = link}
        local comparison = reward and C_TooltipComparison and C_TooltipComparison.GetItemComparisonDelta
            and Read(C_TooltipComparison.GetItemComparisonInfo, reward)
        local canCompare = type(comparison) == "table" and comparison.item ~= nil
        inspection.shiftDown = IsShiftKeyDown()
        inspection.compareHint:SetShown(canCompare and not inspection.shiftDown)
        if canCompare and not inspection.shiftDown then
            local shiftButton = GetCVar("GamePadEmulateShift")
            local prompt = shiftButton and IsBindingForGamePad(shiftButton)
                and addon.ControlPrompt(shiftButton, shiftButton, "to compare")
            inspection.compareHint:SetText("Hold " .. (prompt or "Shift to compare"))
        end
        if canCompare and inspection.shiftDown then AddRewardComparison(tip, reward, comparison) end
        RenderRewardText(inspection, tip, item)
        tip:ClearLines()
        tip:Hide()
        FitRewardInspection(inspection)
        card:UpdateKeyHint()
    else
        if hasVendorPrice then
            tip:AddLine(priceText, 1, 0.82, 0.45)
        else
            tip:AddLine(priceText, 0.76, 0.71, 0.63)
        end
        tip:Show()
    end
    if price == nil and item.itemId and card.inspectedKey and card.itemRequested ~= item.itemId
        and C_Item and C_Item.RequestLoadItemDataByID then
        card.itemRequested = item.itemId
        pcall(C_Item.RequestLoadItemDataByID, item.itemId)
    end
end

local statusColors = {completed = {0.35, 0.88, 0.44}, locked = {1, 0.42, 0.40},
    active = {0.54, 0.87, 1}, ready = {1, 0.82, 0}}
local progressAtlas = "Quest-In-Progress-Icon-yellow"
local questStatusIcons = {
    completed = {texture = "Interface\\RaidFrame\\ReadyCheck-Ready"},
    locked = {texture = "Interface\\RaidFrame\\ReadyCheck-NotReady"},
    active = {texture = "Interface\\GossipFrame\\IncompleteQuestIcon",
        atlas = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(progressAtlas) and progressAtlas},
    ready = {texture = "Interface\\GossipFrame\\ActiveQuestIcon"},
    available = {texture = "Interface\\GossipFrame\\AvailableQuestIcon"},
}

local function QuestStatusIcon(state)
    return questStatusIcons[state] or questStatusIcons.available
end

function addon.QuestStatusIconMarkup(state)
    local icon = QuestStatusIcon(state)
    return icon.atlas and ("|A:%s:14:14|a"):format(icon.atlas) or ("|T%s:14:14|t"):format(icon.texture)
end

local chainIcon = "Interface\\AddOns\\QuestieControllerDetails\\Media\\QuestChain.tga"
local chainBadge = "  |T" .. chainIcon .. ":14:14|t"
local dungeonAtlas = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("Dungeon")
local dungeonTexture = "Interface\\Icons\\INV_Misc_Rune_01"
local dungeonPickupIcon = dungeonAtlas and " |A:Dungeon:21:21|a" or " |T" .. dungeonTexture .. ":21:21|t"

-- Questie uses the client class ID minus one as the bit index.
local foreverClasses = {"Warrior", "Paladin", "Hunter", "Rogue", "Priest", false,
    "Shaman", "Mage", "Warlock", false, "Druid"}

local function ClassIcon(class)
    local atlas = "classicon-" .. class:lower()
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
        return ("|A:%s:17:17|a"):format(atlas)
    end
    local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class:upper()]
    if coords then
        return ("|TInterface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes:17:17:0:0:256:256:%d:%d:%d:%d|t")
            :format(coords[1] * 256, coords[2] * 256, coords[3] * 256, coords[4] * 256)
    end
    return ("|TInterface\\Icons\\ClassIcon_%s:17:17|t"):format(class)
end

function addon.GetQuestClassRequirements(mask, includeNames)
    if not mask or mask == 0 then return end
    local classes = {}
    for id, class in ipairs(foreverClasses) do
        local flag = 2 ^ (id - 1)
        if class and mask % (flag * 2) >= flag then
            local icon = ClassIcon(class)
            local name = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class:upper()] or class
            classes[#classes + 1] = includeNames and (icon .. " " .. name) or icon
        end
    end
    if #classes > 0 then
        return table.concat(classes, includeNames and " or " or " "), #classes
    end
end

local function DungeonLevelColor(dungeon)
    local level = UnitLevel and UnitLevel("player")
    if not level or level <= 0 then return 0.85, 0.73, 0.52 end
    if level < dungeon.low then return 1, 0.53, 0.30 end
    if level > dungeon.high then return 0.67, 0.65, 0.61 end
    return 0.48, 0.90, 0.55
end

local function DungeonProgressText(entry, compact)
    if not entry.total then return "Unverified" end
    if entry.inLog and entry.inLog > 0 then
        local pattern = compact and "%d/%d · %d in log" or "%d/%d done · %d in log"
        return pattern:format(entry.completed, entry.total, entry.inLog)
    end
    return ("%d/%d done"):format(entry.completed, entry.total)
end

function card:GetQuestChain()
    if not (self.questId and addon.GetDungeonChain) then return end
    for index = #(self.history or {}), 1, -1 do
        local previous = self.history[index]
        local route = previous.chain
        if route and addon.GetDungeonChain(self.questId, route) == route then
            return route, previous.chainRoot, index
        end
    end
    if self.questRoute then return self.questRoute, self.questChainRoot end
    return addon.GetDungeonChain(self.questId)
end

local function ChainFocusKey(id, rootId)
    if rootId and rootId ~= id then return "chain:" .. rootId .. ":" .. id end
    return "chain:" .. id
end

local function AddRow(index, y, text, style, icon, key, reward, quest, description)
    local row = rows[index]
    if not row then
        row = CreateFrame("Button", nil, content)
        row:SetWidth(detailContentWidth)
        row.text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        row.text:SetJustifyH("LEFT")
        row.text:SetJustifyV("TOP")
        row.description = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        row.description:SetJustifyV("TOP")
        row.levels = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        row.levels:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -7)
        row.progress = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        row.progress:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -22)
        row.progress:SetWidth(90)
        row.progress:SetJustifyH("RIGHT")
        row.progress:SetWordWrap(false)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row:RegisterForClicks("LeftButtonUp")
        addon.EnableJournalBack(row)
        row:SetScript("OnClick", function(self)
            if not card.inspectedKey and (self.reward or self.quest) then
                if card.boss and self.reward and self ~= card.focused then
                    card:SelectRow(self, true)
                    return
                end
                card:SelectRow(self, self.reward ~= nil)
                card:Activate()
            end
        end)
        row:SetScript("OnEnter", function(self)
            if self.reward and not card.inspectedKey and not card.refreshing then
                if card.rewardHoverX then
                    local x, y = GetCursorPosition()
                    if x == card.rewardHoverX and y == card.rewardHoverY then return end
                    card.rewardHoverX, card.rewardHoverY = nil, nil
                end
                ShowReward(self)
            end
        end)
        row:SetScript("OnLeave", function()
            if not card.inspectedKey then HideReward() end
        end)
        rows[index] = row
    end
    row.key, row.y, row.style, row.reward, row.quest = key, y, style, reward, quest
    row:EnableMouse(reward ~= nil or quest ~= nil)
    local prerequisite = style == "prerequisite"
    local tile = style == "item" or style == "quest" or prerequisite
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
    row.bg:ClearAllPoints()
    row.bg:SetPoint("TOPLEFT", row, "TOPLEFT", prerequisite and 18 or 0, 0)
    row.bg:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    local filterRow = quest and quest.dungeonFilter
    local showIcon = tile and (not prerequisite or icon ~= nil)
    local dungeon = quest and quest.dungeon
    local boss = quest and quest.boss
    if reward and reward.slot then
        DescribeItem(reward)
        description = reward.typeText
        icon = reward.icon
    end
    local dungeonComplete = dungeon and quest.total and quest.completed == quest.total
    row.icon:SetShown(showIcon)
    if showIcon then
        row.icon:ClearAllPoints()
        row.icon:SetPoint("TOPLEFT", prerequisite and 22 or 4, -4)
        local size = prerequisite and 14 or 24
        row.icon:SetSize(size, size)
        if dungeon and dungeonAtlas and row.icon.SetAtlas then
            row.icon:SetAtlas("Dungeon")
        elseif type(icon) == "table" then
            if icon.atlas and row.icon.SetAtlas then
                row.icon:SetAtlas(icon.atlas)
            else
                row.icon:SetTexture(icon.texture)
            end
        else
            row.icon:SetTexture(icon or 134400)
        end
    end
    local inset = prerequisite and (showIcon and 42 or 27) or tile and 35 or 4
    local grouped = quest and quest.grouped
    local width = detailContentWidth - inset - 4
    local minLevel = grouped and not prerequisite and (quest.dungeonObjective or quest).minLevel
    local stepPosition = grouped and not prerequisite and quest.stepPosition
    local showMinLevel = minLevel and minLevel > 0
    local reserve = dungeon and 90 or boss and 68 or stepPosition and 82 or showMinLevel and 67
        or filterRow and 45 or 0
    row.text:ClearAllPoints()
    row.text:SetPoint("TOPLEFT", row, "TOPLEFT", inset, prerequisite and -4 or tile and -7 or 0)
    row.text:SetWidth(width - reserve)
    row.text:SetFontObject(style == "heading" and GameFontNormalLarge or GameFontHighlight)
    local color
    if grouped then
        color = statusColors[quest.listState]
        if prerequisite then color = statusColors[quest.state] end
    end
    if dungeonComplete then
        row.text:SetTextColor(0.48, 0.90, 0.55)
    elseif prerequisite and (quest.state == "locked" or not quest.state) then
        row.text:SetTextColor(0.77, 0.72, 0.65)
    elseif color then
        row.text:SetTextColor(unpack(color))
    elseif style == "heading" then
        row.text:SetTextColor(1, 0.82, 0)
    else
        row.text:SetTextColor(1, 1, 1)
    end
    row.text:SetText(text)
    row:Show()
    local height = math.ceil(row.text:GetStringHeight())
    row.levels:SetShown(not not (dungeon or showMinLevel or quest and quest.filterState))
    row.progress:SetShown(not not (dungeon or boss or stepPosition))
    row.description:SetShown(not not (dungeon or boss or (grouped and not prerequisite) or description and reward))
    if row.stats then row.stats:Hide() end
    row.expandedHeight = nil
    if quest and quest.filterState then
        row.levels:SetText(quest.filterState)
        if quest.filterState == "On" then
            row.levels:SetTextColor(0.48, 0.90, 0.55)
        else
            row.levels:SetTextColor(0.77, 0.72, 0.65)
        end
    elseif dungeon then
        row.description:ClearAllPoints()
        row.description:SetPoint("TOPLEFT", row.text, "BOTTOMLEFT", 0, -3)
        row.description:SetWidth(width - 90)
        row.description:SetJustifyH("LEFT")
        row.description:SetTextColor(0.79, 0.67, 0.48)
        row.description:SetText(dungeon.zone)
        row.levels:SetTextColor(DungeonLevelColor(dungeon))
        row.levels:SetText(dungeon.levels)
        row.progress:SetText(DungeonProgressText(quest, true))
        if dungeonComplete then
            row.progress:SetTextColor(0.48, 0.90, 0.55)
        elseif quest.inLog and quest.inLog > 0 then
            row.progress:SetTextColor(1, 0.82, 0.45)
        else
            row.progress:SetTextColor(0.88, 0.83, 0.74)
        end
        height = height + 3 + math.ceil(row.description:GetStringHeight())
    elseif boss or (grouped and not prerequisite) then
        row.description:ClearAllPoints()
        row.description:SetPoint("TOPLEFT", row.text, "BOTTOMLEFT", 0, -3)
        row.description:SetWidth(width - reserve)
        row.description:SetJustifyH("LEFT")
        if color then
            row.description:SetTextColor(unpack(color))
        else
            row.description:SetTextColor(0.87, 0.83, 0.75)
        end
        row.description:SetText(description or quest.detail)
        if showMinLevel then
            local playerLevel = UnitLevel and UnitLevel("player")
            if playerLevel and playerLevel > 0 and playerLevel < minLevel then
                row.levels:SetTextColor(1, 0.53, 0.30)
            else
                row.levels:SetTextColor(0.85, 0.73, 0.52)
            end
            row.levels:SetText("Min. " .. minLevel)
        end
        if boss then
            row.progress:SetText(("%d drops"):format(#(boss.loot or {}) + #(boss.shared or {})))
            row.progress:SetTextColor(0.85, 0.73, 0.52)
        elseif stepPosition then
            row.progress:SetText(stepPosition)
            if quest.currentStepStatus then
                row.progress:SetTextColor(1, 0.82, 0.45)
            else
                row.progress:SetTextColor(0.88, 0.83, 0.74)
            end
        end
        height = height + 3 + math.ceil(row.description:GetStringHeight())
    elseif reward then
        row.description:ClearAllPoints()
        row.description:SetPoint("TOPLEFT", row.text, "BOTTOMLEFT", 0, -3)
        row.description:SetWidth(width)
        row.description:SetJustifyH("LEFT")
        row.description:SetTextColor(0.85, 0.73, 0.52)
        row.description:SetText(description or "")
        if description then height = height + 3 + math.ceil(row.description:GetStringHeight()) end
        if key == card.focusKey then
            if not row.stats then
                row.stats = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                row.stats:SetJustifyH("LEFT")
                row.stats:SetJustifyV("TOP")
                row.stats:SetSpacing(2)
            end
            row.stats:ClearAllPoints()
            row.stats:SetPoint("TOPLEFT", description and row.description or row.text, "BOTTOMLEFT", 0, -8)
            row.stats:SetWidth(width)
            row.stats:SetText(InlineItemStats(reward, card.questId))
            row.stats:Show()
            local collapsedHeight = math.max(32, height + 14)
            height = height + 10 + math.ceil(row.stats:GetStringHeight())
            row.expandedHeight = height + 14 - collapsedHeight
        end
    end
    row:SetHeight(prerequisite and height + 8 or tile and math.max(32, height + 14) or math.max(14, height))
    if reward or quest then focusRows[#focusRows + 1] = row end
    return y + row:GetHeight() + (style == "heading" and 7 or prerequisite and 1 or 5)
end

local function BossSummary(boss)
    local facts = {}
    if boss.level then facts[#facts + 1] = "Level " .. boss.level end
    if boss.tag then facts[#facts + 1] = boss.tag end
    if boss.faction then facts[#facts + 1] = boss.faction .. " only" end
    if boss.lootUnavailable then facts[#facts + 1] = "Loot temporarily unavailable" end
    return table.concat(facts, "  ·  ")
end

local dungeonFilterOptions = {
    {"low", "Hide low-level dungeons", "torch"},
    {"high", "Hide high-level dungeons", "key"},
    {"completed", "Hide completed dungeons", "spent"},
    {"empty", "Hide dungeons with no quests", "empty"},
}

local function GetDungeonFilters()
    local settings = QuestieControllerDetailsSettings
    return type(settings) == "table" and type(settings.dungeonFilters) == "table" and settings.dungeonFilters or nil
end

function card:GetDungeonFilterCount()
    local filters, count = GetDungeonFilters(), 0
    if filters then
        for _, option in ipairs(dungeonFilterOptions) do
            if filters[option[1]] then count = count + 1 end
        end
    end
    return count
end

local function DungeonListEntry(dungeon, filters, level)
    if filters and level and level > 0 then
        if filters.low and dungeon.high and level > dungeon.high then return end
        if filters.high and dungeon.low and level < dungeon.low then return end
    end
    local completed, total, inLog = addon.GetDungeonQuestProgress(dungeon)
    if filters and total then
        if filters.empty and total == 0 then return end
        if filters.completed and total > 0 and completed == total and (inLog or 0) == 0 then return end
    end
    return {dungeon = dungeon, completed = completed, total = total, inLog = inLog}
end

function card:Refresh(resetScroll, restoredPosition, revealSelection)
    local id = self.questId
    -- Reflow quest text only while its scroll content is visible.
    if not (id or self.chain or self.dungeons or self.lootDungeon or self.trackShelf or self.dungeonFilterMenu)
        or not self:IsShown() or self.inspectedKey then return end
    self.refreshing = true
    content:Show()
    scroll:Show()
    local position = resetScroll and 0 or restoredPosition or scroll:GetVerticalScroll()
    local focused = self.focused
    local keepVisible = not resetScroll and focused and (focused.reward or focused.quest)
        and (restoredPosition ~= nil
            or (focused.y >= position and focused.y + focused:GetHeight() <= position + scroll:GetHeight()))
    local y, index = 0, 0
    local lastExpandedStep
    local settings = QuestieControllerDetailsSettings
    local hideCompleted = self.dungeon and type(settings) == "table" and settings.hideCompletedDungeonQuests == true
    local tracking = self.dungeon and addon.GetDungeonTrackingInfo and addon.GetDungeonTrackingInfo(self.dungeon)
    self.dungeonTracking = tracking
    wipe(focusRows)
    local function Add(text, style, icon, key, reward, nextQuest, description)
        index = index + 1
        y = AddRow(index, y, text, style, icon, key, reward, nextQuest, description)
    end
    local function AddChainStep(step, style, entry, tracked)
        local text = step.grouped and step.text or step.text .. "\n" .. step.detail
        local classIcons = addon.GetQuestClassRequirements(step.requiredClasses)
        if classIcons then text = text .. "  " .. classIcons end
        if step.pickupDungeon then text = text .. dungeonPickupIcon end
        if step.objectiveDungeon and (not self.dungeon or step.objectiveDungeon ~= self.dungeon.name) then
            text = text .. "  ·  Requires " .. step.objectiveDungeon
        end
        local number = entry and entry.stepNumbers[step.id]
        if step.optional then
            text = "Optional · " .. text
        elseif style == "prerequisite" and number then
            text = ("%d. %s"):format(number, text)
        end
        if style == "quest" and step.expandable then text = text .. chainBadge end
        local state = style == "quest" and step.grouped and (step.listState or "available") or step.state
        local summary = step.chainPickup and (step.summary .. dungeonPickupIcon) or step.summary
        if style == "quest" and step.expandable then
            local target = addon.GetChainTrackTarget(self.chain, step)
            if target and addon.GetChainTracking(target.key) then
                summary = "Tracked  ·  " .. summary
            end
        end
        if tracking and tracking.active then
            local objective = step.dungeonObjective
            if objective and tracking.quests[objective.id] then
                summary = (summary or "") .. "\n|cff8adfffIn Questie · " .. objective.name .. "|r"
            elseif tracking.quests[step.id] then
                if style == "quest" and step.grouped then
                    summary = (summary or "") .. "\n|cff8adfffIn Questie|r"
                else
                    text = text .. "  |cff8adfffIn Questie|r"
                end
            end
        end
        local key = tracked and (tracked.key .. ":" .. step.id) or ChainFocusKey(step.id, entry and entry.id)
        local rowQuest = tracked and {id = step.id, text = step.text, state = step.state, track = tracked} or step
        Add(text, style, QuestStatusIcon(state), key, nil, rowQuest, summary)
    end
    if self.boss then
        local boss = self.boss
        zone:SetText(self.lootDungeon.name)
        local summary = BossSummary(boss)
        local roster = addon.ForeverDungeonLoot[self.lootDungeon.id]
        local facts = summary
        if not boss.lootUnavailable then
            local total = #(boss.loot or {}) + #(boss.shared or {})
            facts = (summary ~= "" and summary .. "  ·  " or "") .. ("%d listed drops"):format(total)
            if roster.partial then facts = facts .. "\nLoot table still being verified" end
        end
        bossMeta:SetText(facts)
        for _, group in ipairs({{"Boss drops", boss.loot}, {"Shared drops", boss.shared}}) do
            if group[2] then
                Add(group[1], "heading")
                for _, itemId in ipairs(group[2]) do
                    local item, text = BossLootItem(itemId)
                    Add(text, "item", item.icon, "loot:" .. itemId, item, nil, item.typeText)
                end
            end
        end
        if not (boss.lootUnavailable or boss.loot or boss.shared) then Add("No drops listed for this boss.") end
    elseif self.lootDungeon then
        local roster = addon.ForeverDungeonLoot[self.lootDungeon.id]
        local dungeon = self.lootDungeon
        zone:SetText(dungeon.zone .. "  ·  Levels " .. dungeon.levels)
        local rares, optional = 0, 0
        for _, boss in ipairs(roster) do
            if boss.tag == "Rare" then rares = rares + 1
            elseif boss.tag == "Summoned" or boss.tag == "Optional" then optional = optional + 1 end
        end
        local facts = {("%d listed"):format(#roster)}
        if rares > 0 then facts[#facts + 1] = ("%d rare"):format(rares) end
        if optional > 0 then facts[#facts + 1] = ("%d optional or summoned"):format(optional) end
        bossMeta:SetText(table.concat(facts, "  ·  "))
        for index, boss in ipairs(roster) do
            Add(boss.name, "quest", bossIcon, "boss:" .. index, nil, {boss = boss, bossIndex = index}, BossSummary(boss))
        end
    elseif self.trackShelf then
        local hidden = self.trackShelf == "hidden"
        local chains = addon.GetTrackedChains(hidden)
        zone:SetText(("%d %s"):format(#chains, hidden and "hidden" or "tracked"))
        if #chains == 0 then
            Add(hidden and "No hidden chains." or "To track a chain, open its Actions menu in Dungeon Quests or Attunements.")
        end
        for _, chain in ipairs(chains) do
            local step = chain.current
            local summary = chain.status
            if step then summary = step.name .. "\n" .. summary end
            if chain.progress then summary = chain.progress .. "  ·  " .. summary end
            if chain.route and chain.route.area ~= "onyxia" then summary = chain.route.name .. "\n" .. summary end
            Add(chain.label .. (step and chainBadge or ""), "quest", step and QuestStatusIcon(step.state) or chainIcon,
                chain.key, nil, {
                id = step and step.id or chain.root, text = step and step.text or chain.label, track = chain,
                chainHeader = true, grouped = true, listState = step and step.state,
            }, summary)
            if chain.group and not chain.saved.collapsed then
                for _, required in ipairs(chain.group.prerequisites) do
                    AddChainStep(required, "prerequisite", chain.group, chain)
                end
                AddChainStep(chain.group, "prerequisite", chain.group, chain)
                y = y + 6
            end
        end
    elseif self.dungeonFilterMenu then
        zone:SetText("")
        local filters = GetDungeonFilters()
        for _, option in ipairs(dungeonFilterOptions) do
            local key, label = option[1], option[2]
            Add(label, "quest", addon.GetJournalIcon(option[3]), "dungeonFilter:" .. key, nil, {
                dungeonFilter = key, filterState = filters and filters[key] and "On" or "Off",
            })
        end
        if self:GetDungeonFilterCount() > 0 then
            Add("Clear all filters", "quest", addon.GetJournalIcon("restore"), "dungeonFilter:clear", nil,
                {dungeonFilter = "clear"})
        end
    elseif self.dungeons then
        local filters = self.filterDungeonList and GetDungeonFilters()
        local level = filters and UnitLevel and UnitLevel("player")
        for _, dungeon in ipairs(self.dungeons) do
            local entry = DungeonListEntry(dungeon, filters, level)
            if entry then Add(dungeon.name, "quest", dungeonTexture, "dungeon:" .. dungeon.id, nil, entry) end
        end
        if index == 0 then
            Add("No dungeons match your filters.")
        end
    elseif self.chain then
        local steps, _, groups = addon.GetDungeonChainSteps(self.chain)
        self.dungeonProgress = groups
        if self.chain.faction then
            zone:SetText(("%s  ·  Starts at level %d"):format(self.chain.faction, self.chain.minimum))
        else
            zone:SetText(groups and ("Dungeon quests · %d"):format(groups.total or #groups.quests)
                or "Unverified Questie zone list")
        end
        if self.chain.access then Add(self.chain.access) end
        local beforeQuests = index
        if groups then
            local expandedQuest
            for _, quest in ipairs(groups.quests) do
                if not hideCompleted or quest.state ~= "completed" then
                    local expanded = quest.expandable and self.expandedQuest == quest.id
                    AddChainStep(quest, "quest", expanded and quest or nil)
                    if expanded then
                        expandedQuest = quest.id
                        for _, step in ipairs(quest.prerequisites) do
                            AddChainStep(step, "prerequisite", quest)
                            lastExpandedStep = rows[index]
                        end
                        y = y + 6
                    end
                end
            end
            self.expandedQuest = expandedQuest
        else
            for _, step in ipairs(steps) do
                if not hideCompleted or step.state ~= "completed" then AddChainStep(step, "quest") end
            end
        end
        if index == beforeQuests then
            local hasQuests = groups and #groups.quests > 0 or not groups and #steps > 0
            Add(hasQuests and "All dungeon quests turned in." or "No quests listed for your character")
        end
    else
        local quest = data.GetQuest and data.GetQuest(id)
        zone:SetText(ZoneName(id, quest) or "Zone unavailable")
        local dungeonRoute, chainRoot = self:GetQuestChain()
        local preview = dungeonRoute and addon.GetDungeonQuestPreview(dungeonRoute, id, chainRoot)
        local override = addon.foreverDungeonQuestOverrides[id]
        local objectiveNote = preview and preview.objectiveNote or override and override.objectiveNote
        self.loaded = self.loaded or Read(rewardDataAvailable, id) == true
        local summary, fixed, choices = Rewards(id, self.loaded)
        local description, objectives = BlizzardQuestText(id)
        self.hasQuestText = description ~= nil or objectives ~= nil
        if not self.hasQuestText and not self.pending then self.showQuestText = false end
        if self.showQuestText and self.hasQuestText then
            Add("Quest text", "heading")
            Add(description or objectives)
            if description and objectives and description ~= objectives then
                Add("Objectives", "heading")
                Add(objectives)
            end
        else
            Add("Objectives", "heading")
            Add(Objectives(id, quest, preview and preview.objective))
        end
        if objectiveNote then Add(objectiveNote) end
        if preview then
            local requiredClasses, classCount = addon.GetQuestClassRequirements(preview.requiredClasses, true)
            if requiredClasses then
                Add(classCount == 1 and "Required class" or "Required classes", "heading")
                Add(requiredClasses)
            end
            if preview.requirement then
                Add("Requirements", "heading")
                Add(preview.requirement)
            end
            if preview.pickup or preview.pickupDungeon then
                local heading = "Pickup"
                if preview.pickupDungeon then
                    heading = heading .. " · " .. preview.pickupDungeon.name .. dungeonPickupIcon
                end
                Add(heading, "heading")
                if preview.pickup then Add(preview.pickup) end
            end
            if preview.position then
                Add(preview.position, "heading")
                if preview.chainName then Add(preview.chainName) end
                if preview.progress then Add(preview.progress) end
            end
            if preview.turnIn then Add("Turn in", "heading") Add(preview.turnIn) end
        end
        y = y + 10
        Add("Rewards", "heading")
        if #summary > 0 then Add(table.concat(summary, "     ")) end
        for i, item in ipairs(fixed) do
            Add(item.name, "item", item.icon, "reward:" .. i, item.slot and item or nil)
        end
        if #choices > 0 then
            Add("Choose one", "heading")
            for i, item in ipairs(choices) do
                Add(item.name, "item", item.icon, "choice:" .. i, item)
            end
        end
        if self.pending then
            Add("Loading rewards…")
        elseif #fixed == 0 and #choices == 0 and #summary == 0 then
            Add(self.loaded and "No XP, coin, or item rewards reported" or "Reward data unavailable")
        elseif not self.loaded and #fixed == 0 and #choices == 0 then
            Add("Item reward data unavailable")
        end
        if not preview then
            y = y + 10
            Add("Follow-up quests", "heading")
            if #self.followUps == 0 then
                Add(self.noFollowUps)
            end
            for _, nextQuest in ipairs(self.followUps) do
                Add(nextQuest.text, "quest", QuestStatusIcon(addon.GetQuestListState(nextQuest.id)),
                    "quest:" .. nextQuest.id, nil, nextQuest)
            end
        end
    end
    for i = index + 1, #rows do rows[i]:Hide() end
    content:SetHeight(math.max(1, y))
    self:FitToContent()
    scroll:UpdateScrollChildRect()
    if scrollBar then scrollBar:SetShown(scroll:GetVerticalScrollRange() > 0) end
    self:SetScroll(position)
    local selected
    for _, row in ipairs(focusRows) do
        if row.key == self.focusKey then
            selected = row
            break
        end
    end
    if not selected and hideCompleted and self.focusKey then
        local top = scroll:GetVerticalScroll()
        for _, row in ipairs(focusRows) do
            if row.y + row:GetHeight() > top then
                selected = row
                break
            end
        end
    end
    if not selected then
        if self.dungeonFilterMenu or (self.filterDungeonList and (self.focusKey or resetScroll)) then
            selected = focusRows[1]
            revealSelection = true
        elseif self.trackShelf or (resetScroll and scroll:GetVerticalScrollRange() == 0) then
            selected = focusRows[1]
        end
    end
    if selected and selected.reward and selected.key ~= self.focusKey then
        self.focusKey = selected.key
        return self:Refresh(resetScroll, restoredPosition, true)
    end
    self:SelectRow(selected)
    if selected and (keepVisible or revealSelection or resetScroll and self.boss) then
        local lastStep = revealSelection and lastExpandedStep
            and selected.key == ChainFocusKey(self.expandedQuest) and lastExpandedStep
        self:ScrollToRow(selected, lastStep)
    end
    self.refreshing = false
    if not resetScroll then
        self:ClearFocusOutsideView(scroll:GetVerticalScroll())
    end
    self:UpdateBossPortraits()
end

function card:UpdateKeyHint()
    local inspecting = self.inspectedKey ~= nil
    if not inspecting then HideRewardInspection() end
    nameText:SetShown(not inspecting)
    zone:SetShown(not inspecting and not (self.dungeons or self.dungeon or self.dungeonFilterMenu))
    zone:SetPoint("TOPLEFT", 20, self.lootDungeon and -49 or -58)
    zone:SetWidth(self.boss and 270 or self.lootDungeon and detailContentWidth or 238)
    bossMeta:SetShown(not inspecting and self.lootDungeon ~= nil)
    bossMeta:SetPoint("TOPRIGHT", self.boss and -103 or -34, -64)
    bossRule:SetShown(not inspecting and self.lootDungeon ~= nil)
    dragHeader:SetShown(not inspecting and not self.anchorToPreview
        and not not (self.dungeons or self.dungeon or self.lootDungeon or self.trackShelf or self.dungeonFilterMenu))
    local dungeon = not inspecting and self.dungeon
    local tracking = not inspecting and self.dungeonTracking
    bossHeaderPortrait:SetShown(not inspecting and self.boss ~= nil)
    nameText:SetPoint("TOPRIGHT", self.boss and -103 or -34, -16)
    dungeonSummary:SetShown(dungeon ~= nil)
    dungeonTrackingText:SetShown(not not tracking)
    if tracking then
        if tracking.active then
            local label = tracking.hidden and "Questie hidden" or "Questie filter active"
            dungeonTrackingText:SetText(("%s  ·  %d/%d tracked"):format(label, tracking.tracked, tracking.eligible))
            dungeonTrackingText:SetTextColor(0.54, 0.87, 1)
        else
            local message = "No dungeon quests in your log"
            if tracking.eligible > 0 then
                local noun = tracking.eligible == 1 and "quest" or "quests"
                message = tracking.action and ("%d dungeon %s in your log"):format(tracking.eligible, noun)
                    or "Questie Tracker is disabled"
            end
            dungeonTrackingText:SetText(message)
            dungeonTrackingText:SetTextColor(0.85, 0.73, 0.52)
        end
    end
    if dungeon then
        dungeonLevels:SetText(dungeon.levels)
        dungeonLevels:SetTextColor(DungeonLevelColor(dungeon))
        dungeonZone:SetText(dungeon.zone)
        dungeonEncounters:SetText(tostring(dungeon.encounters))
        dungeonFaction:SetText(dungeon.faction)
        local progress = self.dungeonProgress
        dungeonQuestCount:SetText(progress and DungeonProgressText(progress) or "Unverified")
    end
    content:SetShown(not inspecting)
    scroll:SetShown(not inspecting)
    if scrollBar then scrollBar:SetShown(not inspecting and scroll:GetVerticalScrollRange() > 0) end
    local destination = not (self.chain or self.dungeons or self.lootDungeon or self.trackShelf or self.dungeonFilterMenu)
        and self.hasQuestText
        and (self.showQuestText and "Show quest objectives" or "Read quest text")
    if self.hint then
        local row = self.focused
        local action = row and (row.reward and (self.boss and "Inspect loot item" or "Inspect reward")
            or row.quest and (row.quest.boss and "View boss loot" or "Quest Details"))
        local pane = inspecting and rewardInspection.pane or scroll
        local hasChoices = inspecting and #rewardInspection.rewards > 1 or not inspecting and #focusRows > 0
        local prompts = self.hint(action, inspecting, destination,
            pane:GetVerticalScrollRange() > 0, hasChoices)
        local bottom = detailFooter:SetPrompts(prompts, addon.QuestPanelWidth, self.dungeon and 2 or nil) + 10
        if bottom ~= detailBottom then
            detailBottom = bottom
            local refreshing = self.refreshing
            self.refreshing = true
            scroll:SetPoint("BOTTOMRIGHT", -33, detailBottom)
            if inspecting then
                FitRewardInspection(rewardInspection)
            else
                self:FitToContent()
                scroll:UpdateScrollChildRect()
                if scrollBar then scrollBar:SetShown(scroll:GetVerticalScrollRange() > 0) end
            end
            self.refreshing = refreshing
        end
    end
end

function card:ToggleQuestText()
    if self.chain or not self.questId or not self.hasQuestText or self.inspectedKey then return end
    self.showQuestText = not self.showQuestText
    self.focusKey = nil
    self:Refresh(true)
end

function card:SelectRow(row, revealSelection, restoredPosition)
    local changed = self.focusKey ~= (row and row.key)
    local reflow = self.boss or (row and row.reward) or (self.focused and self.focused.reward)
    self.focused, self.focusKey = row, row and row.key
    if reflow and changed and not self.refreshing then
        self:Refresh(false, restoredPosition, revealSelection)
        return
    end
    for _, tile in ipairs(rows) do
        if tile == row then
            tile.bg:SetColorTexture(0.45, 0.30, 0.12, 0.72)
            tile.bg:Show()
        elseif tile.style == "prerequisite" then
            tile.bg:SetColorTexture(0.23, 0.16, 0.08, 0.36)
            tile.bg:Show()
        else
            tile.bg:SetColorTexture(0.23, 0.16, 0.08, 0.55)
            tile.bg:SetShown(tile.style == "item" or tile.style == "quest")
        end
    end
    self:UpdateKeyHint()
    if revealSelection and row then self:ScrollToRow(row) end
end

function card:SetScroll(position)
    scroll:SetVerticalScroll(math.max(0, math.min(position, scroll:GetVerticalScrollRange())))
end

function card:ClearFocusOutsideView(top)
    local row = self.focused
    local bottom = top + scroll:GetHeight()
    if self.inspectedKey or self.boss then return end
    if row and row.y < bottom and row.y + row:GetHeight() > top then return end
    if self.dungeons or self.lootDungeon or self.trackShelf or self.dungeonFilterMenu then
        local step = row and row.y >= bottom and -1 or 1
        local first, last = 1, #focusRows
        if step < 0 then first, last = last, first end
        for index = first, last, step do
            local visible = focusRows[index]
            if visible.y < bottom and visible.y + visible:GetHeight() > top then
                self:SelectRow(visible)
                return
            end
        end
    end
    if row then
        local position
        if row.expandedHeight and row.y + row:GetHeight() <= top then
            -- Keep the content below a collapsed reward in the same place.
            position = top - row.expandedHeight
        end
        self:SelectRow(nil, nil, position)
    end
end

scroll:HookScript("OnVerticalScroll", function(_, offset)
    if card:IsShown() and not card.refreshing then
        card:ClearFocusOutsideView(offset)
        card:UpdateBossPortraits()
    end
end)

function card:ScrollBy(step)
    if self.inspectedKey then return false end
    local position = scroll:GetVerticalScroll()
    self:SetScroll(position + step)
    return scroll:GetVerticalScroll() ~= position
end

function card:ScrollToRow(row, lastStep)
    local top, height = scroll:GetVerticalScroll(), scroll:GetHeight()
    local bottom = row.y + row:GetHeight()
    if lastStep then
        -- Reveal the chain after the footer has resized. Keep its header visible
        -- and start at the header when the full chain is taller than the viewport.
        local chainBottom = lastStep.y + lastStep:GetHeight()
        self:SetScroll(math.min(row.y, math.max(top, chainBottom - height)))
    elseif row:GetHeight() > height or row.y < top then
        self:SetScroll(row.y)
    elseif bottom > top + height then
        self:SetScroll(bottom - height)
    end
end

local function SelectionTarget(current, step)
    if current then
        for i, row in ipairs(focusRows) do
            if row == current then
                return focusRows[i + step]
            end
        end
        return
    end

    local top = scroll:GetVerticalScroll()
    local bottom = top + scroll:GetHeight()
    local first, last = 1, #focusRows
    if step < 0 then first, last = last, first end
    for i = first, last, step do
        local row = focusRows[i]
        if (step > 0 and row.y + row:GetHeight() > top) or (step < 0 and row.y < bottom) then
            return row
        end
    end
end

local function InspectReward(self, position)
    local inspection = rewardInspection
    local row = inspection.rewards[position]
    inspection.position = position
    self.inspectedKey, self.itemRequested = row.key, nil
    self.focused, self.focusKey = row, row.key
    inspection.pane:SetVerticalScroll(0)
    ShowReward(row)
end

function card:MoveSelection(step)
    if self.inspectedKey then
        local count = #rewardInspection.rewards
        if count > 1 then
            InspectReward(self, (rewardInspection.position - 1 + step) % count + 1)
        end
        return
    end
    local target = SelectionTarget(self.focused, step)
    if target then self:SelectRow(target, true) end
end

function card:MoveDungeonPage(direction)
    local current = self.focused
    if not (self.dungeons and current) then return end
    local target = current.y + direction * scroll:GetHeight()
    local best, distance
    for _, row in ipairs(focusRows) do
        local candidate = math.abs(row.y - target)
        if not distance or candidate < distance then best, distance = row, candidate end
    end
    if best then
        self:SelectRow(best)
        self:ScrollToRow(best)
    end
end

function card:BrowseVertically(step)
    if self.inspectedKey then
        local pane = rewardInspection.pane
        local position = pane:GetVerticalScroll()
        pane:SetVerticalScroll(math.max(0, math.min(position + step * 42, pane:GetVerticalScrollRange())))
        return pane:GetVerticalScroll() ~= position
    end
    local target = SelectionTarget(self.focused, step)
    local top = scroll:GetVerticalScroll()
    -- Focus a visible action. Otherwise, keep reading toward the next action.
    if target and target.y < top + scroll:GetHeight() and target.y + target:GetHeight() > top then
        self:SelectRow(target, true)
        return false
    end
    return self:ScrollBy(step * 42)
end

function card:LoadQuest(id, name, previous)
    FinishDungeonDrag(self)
    self.request = nil
    self.questId = id
    self.questName = name
    self.chain = previous and previous.chain
    self.expandedQuest = previous and previous.expandedQuest
    self.dungeons = previous and previous.dungeons
    self.filterDungeonList = previous and previous.filterDungeonList
    self.dungeonFilterMenu = previous and previous.dungeonFilterMenu
    self.dungeon = previous and previous.dungeon
    self.lootDungeon = previous and previous.lootDungeon
    self.boss = previous and previous.boss
    self.bossIndex = previous and previous.bossIndex
    self.trackShelf = previous and previous.trackShelf
    self.questRoute = previous and previous.questRoute
    self.questChainRoot = previous and previous.questChainRoot
    self.dungeonBrowser = self.dungeons or self.dungeon or self.lootDungeon or self.trackShelf or self.dungeonFilterMenu
        or self.chain and self.chain.faction or self.history[1] and self.history[1].dungeons
    AnchorCard(self)
    self.showQuestText = previous and previous.showQuestText
    if not previous then self.showQuestText = not self:GetQuestChain() end
    self.focusKey = previous and previous.focus
    self.pending = false
    if not (self.chain or self.dungeons or self.lootDungeon or self.trackShelf or self.dungeonFilterMenu) then
        self.followUps, self.noFollowUps = addon.GetFollowUps(id)
        self.loaded = Read(rewardDataAvailable, id) == true
        self.pending = not self.loaded and log.RequestLoadQuestByID ~= nil
    end
    local plainName = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    nameText:SetText(self.chain and self.chain.name or plainName)
    self:Show()
    self:Refresh(true)
    if previous then
        self.refreshing = true
        self:SetScroll(previous.scroll)
        if self.focused then self:ScrollToRow(self.focused) end
        self.refreshing = false
        self:UpdateBossPortraits()
    end
    if self.pending then
        local request = {}
        self.request = request
        local ok = pcall(log.RequestLoadQuestByID, id)
        if ok then
            C_Timer.After(3, function()
                if self.request == request and self.pending then
                    self.pending = false
                    self:Refresh()
                end
            end)
        else
            self.pending = false
            self:Refresh()
        end
    end
end

function card:FitToHeight(desired, top)
    local scale, rootScale = self:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local room = UIParent:GetHeight() * rootScale / scale - 24
    if self.movePreview then
        local anchorTop, rootBottom = self.preview:GetTop(), UIParent:GetBottom()
        if anchorTop and rootBottom then
            room = math.min(room, (anchorTop * self.preview:GetEffectiveScale() - rootBottom * rootScale) / scale - 12)
        end
    end
    local minimum = top + detailBottom + 16 + (self.inspectedKey and rewardPriceHeight or 0)
    self:SetHeight(math.min(desired, math.max(minimum, room)))
end

function card:FitToContent()
    local top = self.dungeons and dungeonListTop or self.dungeon and dungeonSummaryTop
        or self.lootDungeon and 108 or self.dungeonFilterMenu and 48 or detailTop
    scroll:SetPoint("TOPLEFT", 20, -top)
    local desired = content:GetHeight() + top + detailBottom + 4
    if not self.dungeons and (not self.dungeon or #focusRows > 0) then desired = math.max(368, desired) end
    local cap = (self.dungeons or self.lootDungeon and not self.boss) and dungeonListHeight
        or (self.dungeon or self.boss or self.trackShelf or self.chain and self.chain.faction) and dungeonQuestHeight
    self:FitToHeight(cap and math.min(cap, desired) or desired, top)
end

function card:Open(id, name, preview, alignLeft, hint, state, movePreview, anchorToPreview)
    self.history, self.hint, self.alignLeft = state and state.history or {}, hint, alignLeft
    self.preview, self.movePreview, self.anchorToPreview = preview, movePreview, anchorToPreview
    self:LoadQuest(id, name, state)
end

local function CaptureNavigation(self)
    local row = self.focused
    local chainRoot = self.chain and row and row.quest
        and (row.style == "prerequisite" and self.expandedQuest or row.quest.id)
    return {
        id = self.questId, name = self.questName, dungeons = self.dungeons,
        filterDungeonList = self.filterDungeonList, dungeonFilterMenu = self.dungeonFilterMenu,
        focus = self.focusKey, scroll = scroll:GetVerticalScroll(), showQuestText = self.showQuestText, chain = self.chain,
        expandedQuest = self.expandedQuest, dungeon = self.dungeon, chainRoot = chainRoot,
        lootDungeon = self.lootDungeon, boss = self.boss, bossIndex = self.bossIndex,
        trackShelf = self.trackShelf, questRoute = self.questRoute, questChainRoot = self.questChainRoot,
    }
end

function card:GetNavigationState()
    local state = CaptureNavigation(self)
    state.history = self.history
    return state
end

local function RestoreNavigation(self, index)
    local previous = self.history[index]
    if not previous then return end
    for i = #self.history, index, -1 do self.history[i] = nil end
    self:LoadQuest(previous.id, previous.name, previous)
    return true
end

function card:OpenDungeonFilters()
    if not self.filterDungeonList then return end
    self.history[#self.history + 1] = CaptureNavigation(self)
    self:LoadQuest(nil, "Dungeon filters", {dungeonFilterMenu = true, focus = "dungeonFilter:low", scroll = 0})
end

function card:OpenQuestChain()
    if self.chain or self.dungeons or self.inspectedKey or not addon.GetDungeonChain then return end
    local route, preferredId, existingIndex = self:GetQuestChain()
    if not route then return end
    local id = self.questId
    local _, _, groups = addon.GetDungeonChainSteps(route)
    local entry = addon.FindDungeonQuestChainEntry(groups, id, preferredId)
    local rootId = entry and entry.id
    local expandedQuest = entry and entry.expandable and rootId or nil
    local focus = ChainFocusKey(id, rootId)
    if existingIndex then
        local previous = self.history[existingIndex]
        if previous.focus ~= focus then
            previous.focus = focus
            previous.expandedQuest = expandedQuest
        end
        RestoreNavigation(self, existingIndex)
        return
    end
    self.history[#self.history + 1] = CaptureNavigation(self)
    self:LoadQuest(id, self.questName, {chain = route, focus = focus, scroll = 0, expandedQuest = expandedQuest})
end

function card:GetBossDungeon()
    local dungeon = self.dungeon
    if dungeon and addon.ForeverDungeonLoot[dungeon.id] then return dungeon end
end

function card:OpenDungeonBosses()
    local dungeon = self:GetBossDungeon()
    if not dungeon or self.inspectedKey or InCombatLockdown() then return end
    self.history[#self.history + 1] = CaptureNavigation(self)
    self:LoadQuest(nil, dungeon.name .. " · Bosses", {lootDungeon = dungeon, focus = "boss:1", scroll = 0})
end

function addon.GetRaidAttunementView()
    local route = addon.GetRaidAttunement()
    if not route then return end
    local root = route.entries[1]
    return {id = root, name = route.name, chain = route, expandedQuest = root, focus = ChainFocusKey(root), scroll = 0}
end

function card:SwitchTrackedChains(direction)
    if self.trackShelf == "tracked" and direction < 0 then
        self:LoadQuest(nil, "Hidden chains", {trackShelf = "hidden", scroll = 0})
    elseif self.trackShelf == "hidden" and direction > 0 then
        self:LoadQuest(nil, "Tracked chains", {trackShelf = "tracked", scroll = 0})
    end
end

function card:GetChainTrackTarget()
    local quest = self.focused and self.focused.quest
    if not quest or self.inspectedKey then return end
    if self.trackShelf then return quest.track end
    if self.chain then
        local entry = addon.FindDungeonQuestChainEntry(self.dungeonProgress, quest.id, self.expandedQuest)
        return addon.GetChainTrackTarget(self.chain, entry)
    end
end

function card:ChangeTrackedChain(change)
    local target = self:GetChainTrackTarget()
    if not (self.trackShelf and target) then return end
    addon.UpdateChainTracking(target, change)
    if change == "expansion" then self.focusKey = target.key end
    self:Refresh(true)
    if self.focused then self:ScrollToRow(self.focused) end
end

local function LoadBossLoot(self, index)
    local roster = addon.ForeverDungeonLoot[self.lootDungeon.id]
    local boss = roster[index]
    local first = (boss.loot or boss.shared or {})[1]
    self:LoadQuest(nil, boss.name, {lootDungeon = self.lootDungeon, boss = boss, bossIndex = index,
        focus = first and "loot:" .. first, scroll = 0})
end

local function AdjacentDungeon(dungeons, current, direction, filtered)
    local filters = filtered and GetDungeonFilters()
    local level = filters and UnitLevel and UnitLevel("player")
    for index, dungeon in ipairs(dungeons) do
        if dungeon.id == current.id then
            for nextIndex = index + direction, direction > 0 and #dungeons or 1, direction do
                local candidate = dungeons[nextIndex]
                if not filters or DungeonListEntry(candidate, filters, level) then return candidate end
            end
            return
        end
    end
end

function card:BrowseBossPages(direction)
    local dungeon = self.lootDungeon
    if not dungeon or self.inspectedKey then return end
    local parent = self.history[#self.history]
    if self.boss then
        local index = self.bossIndex + direction
        if addon.ForeverDungeonLoot[dungeon.id][index] then
            parent.focus = "boss:" .. index
            HideReward()
            LoadBossLoot(self, index)
        end
        return
    end
    local nextDungeon = AdjacentDungeon(addon.GetDungeonCatalogue(), dungeon, direction, parent.filterDungeonList)
    if nextDungeon and addon.ForeverDungeonLoot[nextDungeon.id] then
        if parent.dungeons then parent.focus = "dungeon:" .. nextDungeon.id end
        self:LoadQuest(nil, nextDungeon.name .. " · Bosses", {lootDungeon = nextDungeon, focus = "boss:1", scroll = 0})
    end
end

function card:CanExpandQuest(row)
    return self.chain and row and row.style == "quest" and row.quest and row.quest.expandable
end

function card:CollapseDungeonChain()
    if not (self.dungeon and self.expandedQuest) then return end
    self.focusKey = ChainFocusKey(self.expandedQuest)
    self.expandedQuest = nil
    self:Refresh(false, nil, true)
    return true
end

function card:CanJumpToChainStep()
    local row = self.focused
    return self:CanExpandQuest(row) and row.quest.currentStepId and row.quest.currentStepId ~= row.quest.id
end

function card:JumpToChainStep()
    if not self:CanJumpToChainStep() then return end
    local quest = self.focused.quest
    self.expandedQuest = quest.id
    self.focusKey = ChainFocusKey(quest.currentStepId, quest.id)
    self:Refresh(true)
    if self.focused then self:ScrollToRow(self.focused) end
end

function addon.GetDungeonQuestView(dungeon)
    local route = addon.GetDungeonRoute(dungeon)
    local _, selected, groups = addon.GetDungeonChainSteps(route)
    if groups then selected = groups.quests[1] and groups.quests[1].id end
    return {
        id = selected, name = route.name, chain = route, dungeon = dungeon,
        focus = selected and "chain:" .. selected, scroll = 0,
    }
end

local function LoadDungeon(self, dungeon)
    local view = addon.GetDungeonQuestView(dungeon)
    self:LoadQuest(view.id, view.name, view)
end

function card:OpenCurrentDungeon()
    if not (self.dungeons and addon.GetCurrentDungeon) then return end
    local dungeon, exact = addon.GetCurrentDungeon()
    if not dungeon then return end
    for _, row in ipairs(focusRows) do
        if row.quest and row.quest.dungeon == dungeon then
            self:SelectRow(row)
            self:ScrollToRow(row)
            if exact then
                self.history[#self.history + 1] = CaptureNavigation(self)
                LoadDungeon(self, dungeon)
            end
            return
        end
    end
end

function card:BrowseDungeons(direction)
    if not self.dungeon then return end
    local parent = self.history and self.history[#self.history]
    local dungeons = parent and parent.dungeons or addon.GetDungeonCatalogue()
    local nextDungeon = AdjacentDungeon(dungeons, self.dungeon, direction, parent and parent.filterDungeonList)
    if nextDungeon then
        if parent and parent.dungeons then parent.focus = "dungeon:" .. nextDungeon.id end
        LoadDungeon(self, nextDungeon)
    end
end

function card:Activate(openDetails)
    local row = self.focused
    if self.inspectedKey or not row then return end
    if self.dungeonFilterMenu then
        local key = row.quest.dungeonFilter
        if type(QuestieControllerDetailsSettings) ~= "table" then QuestieControllerDetailsSettings = {} end
        local settings = QuestieControllerDetailsSettings
        if key == "clear" then
            settings.dungeonFilters = nil
        else
            local filters = GetDungeonFilters() or {}
            filters[key] = not filters[key] or nil
            settings.dungeonFilters = filters
        end
        self:Refresh()
        return
    end
    if self:CanExpandQuest(row) and not openDetails then
        local id = row.quest.id
        self.expandedQuest = self.expandedQuest ~= id and id or nil
        self:Refresh(false, nil, true)
        return
    end
    if row.reward then
        HideReward()
        rewardInspection = rewardInspection or CreateRewardInspection()
        rewardInspection.questPosition = scroll:GetVerticalScroll()
        local rewards, position = {}, nil
        for _, candidate in ipairs(focusRows) do
            if candidate.reward then
                rewards[#rewards + 1] = candidate
                if candidate == row then position = #rewards end
            end
        end
        rewardInspection.rewards = rewards
        InspectReward(self, position)
        self:UpdateBossPortraits()
    elseif row.quest then
        local tracked = row.quest.track
        if self.trackShelf and not (tracked and tracked.group) then return end
        local previous = self.history[#self.history]
        if self.chain and previous and not (previous.chain or previous.dungeons) and previous.id == row.quest.id then
            RestoreNavigation(self, #self.history)
            return
        end
        self.history[#self.history + 1] = CaptureNavigation(self)
        HideReward()
        if self.trackShelf then
            self:LoadQuest(row.quest.id, row.quest.text, {questRoute = tracked.route,
                questChainRoot = tracked.root, scroll = 0})
        elseif row.quest.boss then
            LoadBossLoot(self, row.quest.bossIndex)
        elseif row.quest.dungeon then
            LoadDungeon(self, row.quest.dungeon)
        else
            self:LoadQuest(row.quest.id, row.quest.text)
        end
    end
end

function card:Back()
    if self.inspectedKey then
        self.refreshing = true
        self.rewardHoverX, self.rewardHoverY = GetCursorPosition()
        HideReward()
        HideRewardInspection()
        self.inspectedKey, self.itemRequested = nil, nil
        self:Refresh(false, rewardInspection.questPosition)
        return
    end
    if not RestoreNavigation(self, #self.history) then self:Hide() end
end

local function ResetQuestDetails(self)
    self.questId, self.request, self.pending = nil, nil, false
    self.rewardHoverX, self.rewardHoverY = nil, nil
    self.inspectedKey, self.itemRequested, self.focused, self.history = nil, nil, nil, nil
    self.chain, self.dungeons, self.expandedQuest = nil, nil, nil
    self.filterDungeonList, self.dungeonFilterMenu = nil, nil
    self.dungeon, self.dungeonProgress, self.dungeonBrowser, self.preview = nil, nil, nil, nil
    self.dungeonTracking = nil
    self.movePreview, self.anchorToPreview = nil, nil
    self.lootDungeon, self.boss, self.bossIndex = nil, nil, nil
    self.trackShelf, self.questRoute, self.questChainRoot = nil, nil, nil
    HideReward()
    HideRewardInspection()
end

function card:Suspend()
    self.suspended = true
    self:Hide()
end

function card:Resume()
    self.suspended = nil
    self:Show()
    self:Refresh()
end

function card:Close()
    if self.suspended then
        self.suspended = nil
        ResetQuestDetails(self)
    else
        self:Hide()
    end
end

card:SetScript("OnHide", function(self)
    FinishDungeonDrag(self)
    self:UpdateBossPortraits()
    if self.suspended then
        HideReward()
    else
        ResetQuestDetails(self)
    end
end)
if log.RequestLoadQuestByID then
    card:RegisterEvent("QUEST_DATA_LOAD_RESULT")
end
card:RegisterEvent("GET_ITEM_INFO_RECEIVED")
card:RegisterEvent("MODIFIER_STATE_CHANGED")
card:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
card:RegisterEvent("QUEST_LOG_UPDATE")
card:RegisterEvent("PLAYER_LEVEL_UP")
card:SetScript("OnEvent", function(self, event, id, success)
    if event == "QUEST_DATA_LOAD_RESULT" and self.questId == id then
        self.pending = false
        self.loaded = self.loaded or (success == true and (not HaveQuestRewardData or Read(HaveQuestRewardData, id) == true))
        self:Refresh()
    elseif event == "QUEST_LOG_UPDATE" or event == "PLAYER_LEVEL_UP" then
        if self:IsShown() and (self.dungeons or self.trackShelf or self.chain
            or (not self.chain and (self:GetQuestChain() or self.followUps and #self.followUps > 0))) then
            self:Refresh()
        end
    elseif self.inspectedKey then
        local row = self.focused
        if not (row and row.reward) then return end
        if (event == "GET_ITEM_INFO_RECEIVED" and success and row.reward.itemId == id)
            or (event == "MODIFIER_STATE_CHANGED" and (id == "LSHIFT" or id == "RSHIFT")
                and IsShiftKeyDown() ~= rewardInspection.shiftDown)
            or (event == "PLAYER_EQUIPMENT_CHANGED" and IsShiftKeyDown()) then
            ShowReward(row)
        end
    elseif event == "GET_ITEM_INFO_RECEIVED" and success and self:IsShown() and not self.itemRefreshPending then
        local item = self.focused and self.focused.reward
        if not (self.boss and requestedItems[id] or item and item.itemId == id) then return end
        local questId, boss = self.questId, self.boss
        self.itemRefreshPending = true
        C_Timer.After(0, function()
            self.itemRefreshPending = nil
            if self.questId == questId and self.boss == boss then self:Refresh() end
        end)
    end
end)
