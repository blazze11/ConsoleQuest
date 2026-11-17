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

local function Read(api, ...)
    if api then
        local ok, value, texture, count, quality, _, itemId = pcall(api, ...)
        if ok and not (issecretvalue and issecretvalue(value)) then
            return value, texture, count, quality, itemId
        end
    end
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

local function ItemRewards(kind, countAPI, infoAPI, id)
    local items = {}
    local count = tonumber(Read(countAPI, id)) or 0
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
    local xp = Read(GetQuestLogRewardXP, id)
    local estimated
    if (not loaded or xp == nil) and (xp == nil or xp == 0) and xpData.GetQuestLogRewardXP then
        xp = xpData:GetQuestLogRewardXP(id, false)
        estimated = true
    end
    local money = Read(GetQuestLogRewardMoney, id)
    local summary = {}
    if type(xp) == "number" and xp > 0 then
        summary[#summary + 1] = (BreakUpLargeNumbers and BreakUpLargeNumbers(xp) or tostring(xp))
            .. (estimated and " XP (estimate)" or " XP")
    end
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

function addon.StyleQuestPanel(frame, headerHeight, footerHeight)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14,
        insets = {left = 3, right = 3, top = 3, bottom = 3},
    })
    frame:SetBackdropColor(0.065, 0.047, 0.03, 0.96)
    frame:SetBackdropBorderColor(0.62, 0.43, 0.24, 0.95)

    local header = frame:CreateTexture(nil, "BORDER")
    header:SetPoint("TOPLEFT", 4, -4)
    header:SetPoint("TOPRIGHT", -4, -4)
    header:SetHeight(headerHeight)
    header:SetColorTexture(1, 1, 1)
    header:SetGradient("VERTICAL", CreateColor(0.14, 0.09, 0.05, 0), CreateColor(0.24, 0.16, 0.09, 0.78))

    if not footerHeight then return end
    local footerRule = frame:CreateTexture(nil, "BORDER")
    footerRule:SetPoint("BOTTOMLEFT", 17, footerHeight)
    footerRule:SetPoint("BOTTOMRIGHT", -17, footerHeight)
    footerRule:SetHeight(1)
    footerRule:SetColorTexture(0.65, 0.48, 0.26, 0.42)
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
local dungeonListTop, dungeonListHeight = 135, 500
addon.QuestDetails = card
card:SetSize(addon.QuestPanelWidth, 368)
card:SetFrameStrata("FULLSCREEN_DIALOG")
card:SetClampedToScreen(true)
card:EnableMouse(true)
addon.StyleQuestPanel(card, 82, 60)
card:Hide()

local nameText = card:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
nameText:SetPoint("TOPLEFT", 20, -16)
nameText:SetPoint("TOPRIGHT", -34, -16)
nameText:SetJustifyH("LEFT")
nameText:SetMaxLines(2)
local zone = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
zone:SetPoint("TOPLEFT", 20, -58)
zone:SetWidth(238)
zone:SetJustifyH("LEFT")
zone:SetMaxLines(1)
zone:SetTextColor(0.85, 0.73, 0.52)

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

addon.CreateQuestPanelCloseButton(card, function() card:Back() end)

local modernButton, textToggle = pcall(CreateFrame, "Button", nil, card, "SharedButtonSmallTemplate")
if not modernButton or not textToggle then
    textToggle = CreateFrame("Button", nil, card, "UIPanelButtonTemplate")
end
textToggle:SetSize(116, 22)
textToggle:SetPoint("TOPRIGHT", -20, -52)
textToggle:SetScript("OnClick", function() card:ToggleQuestText() end)

local navigationHint = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
navigationHint:SetPoint("BOTTOM", 0, 34)
local keyHint = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
keyHint:SetPoint("BOTTOM", 0, 9)

local function CreateDetailScroll(parent)
    if ScrollUtil and ScrollUtil.InitScrollFrameWithScrollBar then
        local ok, bar = pcall(CreateFrame, "EventFrame", nil, parent, "MinimalScrollBar")
        if ok and bar then
            -- ScrollFrameTemplate adds its own scrollbar on some clients.
            local frame = CreateFrame("ScrollFrame", nil, parent)
            bar:SetPoint("TOPLEFT", frame, "TOPRIGHT", 8, -2)
            bar:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", 8, 2)
            if pcall(ScrollUtil.InitScrollFrameWithScrollBar, frame, bar) then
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
    return CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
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

local function CreateRewardInspection()
    local view = CreateFrame("Frame", nil, card)
    view:SetAllPoints()
    local icon = view:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 20, -18)
    icon:SetSize(34, 34)
    local heading = view:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    heading:SetPoint("LEFT", icon, "RIGHT", 10, 0)
    local price = view:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    price:SetPoint("BOTTOMLEFT", 20, 36)
    price:SetTextColor(1, 0.82, 0.45)
    local compareHint = view:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    compareHint:SetPoint("TOPRIGHT", -33, -29)
    compareHint:SetText("Hold Shift to compare")

    local pane, bar = CreateDetailScroll(view)
    pane:SetPoint("TOPLEFT", 20, -rewardTop)
    pane:SetPoint("BOTTOMRIGHT", -33, detailBottom)
    local body = CreateFrame("Frame", nil, pane)
    body:SetSize(detailContentWidth, 1)
    pane:SetScrollChild(body)
    return {
        view = view, icon = icon, heading = heading, price = price, compareHint = compareHint,
        pane = pane, bar = bar, body = body, lines = {},
    }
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
        if not rewardTextSource then
            -- Read the native tooltip text without adding a live tooltip to the visible panel.
            rewardTextSource = CreateFrame("GameTooltip", rewardTextSourceName, UIParent, "GameTooltipTemplate")
            rewardTextSource:SetAlpha(0)
            rewardTextSource:EnableMouse(false)
        end
        tip = rewardTextSource
        tip:SetOwner(UIParent, "ANCHOR_NONE")
    else
        if not rewardTooltip then
            rewardTooltip = CreateFrame("GameTooltip", "QuestieControllerDetailsRewardTooltip", UIParent, "GameTooltipTemplate")
            rewardTooltip:SetClampedToScreen(true)
        end
        tip = rewardTooltip
        tip:SetOwner(card, card.alignLeft and "ANCHOR_RIGHT" or "ANCHOR_LEFT")
    end
    tip:ClearLines()
    if tip.SetQuestLogItem and item.slot then
        pcall(tip.SetQuestLogItem, tip, item.kind, item.slot, card.questId)
    end
    local _, link = tip:GetItem()
    if issecretvalue and issecretvalue(link) then link = nil end
    local linkedId = link and tonumber(link:match("item:(%d+)"))
    if item.itemId and linkedId ~= item.itemId and tip.SetItemByID then
        tip:ClearLines()
        tip:SetItemByID(item.itemId)
        _, link = tip:GetItem()
        if issecretvalue and issecretvalue(link) then link = nil end
    end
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
        inspection.heading:SetText(count > 1 and ("Quest reward   %d / %d"):format(inspection.position, count) or "Quest reward")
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
        if canCompare and inspection.shiftDown then AddRewardComparison(tip, reward, comparison) end
        RenderRewardText(inspection, tip, item)
        tip:ClearLines()
        tip:Hide()
        card:FitToHeight(rewardTop + inspection.body:GetHeight() + detailBottom + 4, rewardTop)
        inspection.pane:UpdateScrollChildRect()
        if inspection.bar then inspection.bar:SetShown(inspection.pane:GetVerticalScrollRange() > 0) end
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
    active = {1, 0.82, 0}, ready = {1, 0.82, 0}}
local stepStatusIcons = {
    completed = "  |TInterface\\Buttons\\UI-CheckBox-Check:14:14|t",
    ready = "  |TInterface\\GossipFrame\\ActiveQuestIcon:14:14|t",
}
local chainIcon = "Interface\\AddOns\\QuestieControllerDetails\\Media\\QuestChain.tga"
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

local function ClassRequirements(mask, includeNames)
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

local function DungeonProgressText(entry)
    return entry.total and ("%d/%d done"):format(entry.completed, entry.total) or "Unverified"
end

function card:GetQuestChain()
    if not (self.questId and addon.GetDungeonChain) then return end
    for index = #(self.history or {}), 1, -1 do
        local route = self.history[index].chain
        if route and route.grouped then return addon.GetDungeonChain(self.questId, route) end
    end
    return addon.GetDungeonChain(self.questId)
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
        row.progress:SetPoint("TOPRIGHT", row.levels, "BOTTOMRIGHT", 0, -3)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetPoint("TOPLEFT", 4, -4)
        row.icon:SetSize(24, 24)
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row:SetScript("OnClick", function(self)
            if not card.inspectedKey and (self.reward or self.quest) then
                card:SelectRow(self)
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
    local showIcon = tile and not prerequisite
    local dungeon = quest and quest.dungeon
    row.icon:SetShown(showIcon)
    if showIcon then
        if dungeon and dungeonAtlas and row.icon.SetAtlas then
            row.icon:SetAtlas("Dungeon")
        else
            row.icon:SetTexture(icon or 134400)
        end
    end
    local inset = prerequisite and 27 or tile and 35 or 4
    local grouped = quest and quest.grouped
    local width = detailContentWidth - inset - 4
    row.text:ClearAllPoints()
    row.text:SetPoint("TOPLEFT", row, "TOPLEFT", inset, prerequisite and -4 or tile and -7 or 0)
    row.text:SetWidth(width - (dungeon and 90 or 0))
    row.text:SetFontObject(style == "heading" and GameFontNormalLarge or GameFontHighlight)
    local color = grouped and statusColors[quest.state]
    if prerequisite and (quest.state == "locked" or not quest.state) then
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
    row.levels:SetShown(dungeon ~= nil)
    row.progress:SetShown(dungeon ~= nil)
    row.description:SetShown(not not (dungeon or (grouped and not prerequisite)))
    if dungeon then
        row.description:ClearAllPoints()
        row.description:SetPoint("TOPLEFT", row.text, "BOTTOMLEFT", 0, -3)
        row.description:SetWidth(width - 90)
        row.description:SetJustifyH("LEFT")
        row.description:SetTextColor(0.79, 0.67, 0.48)
        row.description:SetText(dungeon.zone .. "  ·  " .. dungeon.encounters .. " encounters")
        row.levels:SetTextColor(DungeonLevelColor(dungeon))
        row.levels:SetText(dungeon.levels)
        row.progress:SetText(DungeonProgressText(quest))
        if quest.total and quest.total > 0 and quest.completed == quest.total then
            row.progress:SetTextColor(0.48, 0.90, 0.55)
        else
            row.progress:SetTextColor(0.88, 0.83, 0.74)
        end
        height = height + 3 + math.ceil(row.description:GetStringHeight())
    elseif grouped and not prerequisite then
        row.description:ClearAllPoints()
        row.description:SetPoint("TOPLEFT", row.text, "BOTTOMLEFT", 0, -3)
        row.description:SetWidth(width)
        row.description:SetJustifyH("LEFT")
        row.description:SetTextColor(0.87, 0.83, 0.75)
        row.description:SetText(description or quest.detail)
        height = height + 3 + math.ceil(row.description:GetStringHeight())
    end
    row:SetHeight(prerequisite and height + 8 or tile and math.max(32, height + 14) or math.max(14, height))
    if reward or quest then focusRows[#focusRows + 1] = row end
    return y + row:GetHeight() + (style == "heading" and 7 or prerequisite and 1 or 5)
end

function card:Refresh(resetScroll, restoredPosition)
    local id = self.questId
    -- Reflow quest text only while its scroll content is visible.
    if not (id or self.chain or self.dungeons) or not self:IsShown() or self.inspectedKey then return end
    self.refreshing = true
    content:Show()
    scroll:Show()
    local position = resetScroll and 0 or restoredPosition or scroll:GetVerticalScroll()
    local focused = self.focused
    local keepVisible = not resetScroll and focused and (focused.reward or focused.quest)
        and (restoredPosition ~= nil
            or (focused.y >= position and focused.y + focused:GetHeight() <= position + scroll:GetHeight()))
    local y, index = 0, 0
    wipe(focusRows)
    local function Add(text, style, icon, key, reward, nextQuest, description)
        index = index + 1
        y = AddRow(index, y, text, style, icon, key, reward, nextQuest, description)
    end
    local function AddChainStep(step, style, number)
        local text = step.grouped and step.text or step.text .. "\n" .. step.detail
        local classIcons = ClassRequirements(step.requiredClasses)
        if classIcons then text = text .. "  " .. classIcons end
        if step.pickupDungeon then text = text .. dungeonPickupIcon end
        if step.objectiveDungeon then text = text .. "  ·  Requires " .. step.objectiveDungeon end
        if number then text = ("%d. %s"):format(number, text) .. (stepStatusIcons[step.state] or "") end
        local icon = "Interface\\GossipFrame\\AvailableQuestIcon"
        if step.expandable then icon = chainIcon end
        local summary = step.chainPickup and (step.summary .. dungeonPickupIcon) or step.summary
        Add(text, style, icon, "chain:" .. step.id, nil, step, summary)
    end
    if self.dungeons then
        for _, dungeon in ipairs(self.dungeons) do
            local completed, total = addon.GetDungeonQuestProgress(dungeon)
            Add(dungeon.name, "quest", dungeonTexture, "dungeon:" .. dungeon.id,
                nil, {dungeon = dungeon, completed = completed, total = total})
        end
    elseif self.chain then
        local steps, _, groups = addon.GetDungeonChainSteps(self.chain)
        zone:SetText(groups and ("Dungeon quests · %d"):format(#groups.quests) or "Unverified Questie zone list")
        if #steps == 0 or (groups and #groups.quests == 0) then Add("No quests listed for your character") end
        if groups and #groups.quests > 0 then
            for _, quest in ipairs(groups.quests) do
                AddChainStep(quest, "quest")
                if self.expandedQuest == quest.id then
                    for number, step in ipairs(quest.prerequisites) do AddChainStep(step, "prerequisite", number) end
                    y = y + 6
                end
            end
        elseif not groups then
            for _, step in ipairs(steps) do AddChainStep(step, "quest") end
        end
    else
        local quest = data.GetQuest and data.GetQuest(id)
        zone:SetText(ZoneName(id, quest) or "Zone unavailable")
        local dungeonRoute = self:GetQuestChain()
        local preview = dungeonRoute and addon.GetDungeonQuestPreview(dungeonRoute, id)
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
        if preview then
            if preview.objectiveNote then Add(preview.objectiveNote) end
            local requiredClasses, classCount = ClassRequirements(preview.requiredClasses, true)
            if requiredClasses then
                Add(classCount == 1 and "Required class" or "Required classes", "heading")
                Add(requiredClasses)
            end
            if preview.pickup or preview.pickupDungeon then
                local heading = "Pickup"
                if preview.pickupDungeon then
                    heading = heading .. " · " .. preview.pickupDungeon.name .. dungeonPickupIcon
                end
                Add(heading, "heading")
                if preview.pickup then Add(preview.pickup) end
            end
            if preview.progress then Add(preview.progress, "heading") end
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
                Add(nextQuest.text, "quest", "Interface\\GossipFrame\\AvailableQuestIcon", "quest:" .. nextQuest.id, nil, nextQuest)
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
    if resetScroll and not selected and scroll:GetVerticalScrollRange() == 0 then
        selected = focusRows[1]
    end
    if keepVisible and selected then self:ScrollToRow(selected) end
    self:SelectRow(selected)
    if not resetScroll then
        self:ClearFocusOutsideView(scroll:GetVerticalScroll())
    end
    self.refreshing = false
end

function card:UpdateKeyHint()
    local inspecting = self.inspectedKey ~= nil
    if not inspecting then HideRewardInspection() end
    nameText:SetShown(not inspecting)
    zone:SetShown(not inspecting and not self.dungeons)
    local dungeonEntry = self.dungeons and self.focused and self.focused.quest
        or (self.dungeons and focusRows[1] and focusRows[1].quest)
    local dungeon = dungeonEntry and dungeonEntry.dungeon
    dungeonSummary:SetShown(dungeon ~= nil)
    if dungeon then
        dungeonLevels:SetText(dungeon.levels)
        dungeonLevels:SetTextColor(DungeonLevelColor(dungeon))
        dungeonZone:SetText(dungeon.zone)
        dungeonEncounters:SetText(tostring(dungeon.encounters))
        dungeonFaction:SetText(dungeon.faction)
        dungeonQuestCount:SetText(DungeonProgressText(dungeonEntry))
    end
    content:SetShown(not inspecting)
    scroll:SetShown(not inspecting)
    if scrollBar then scrollBar:SetShown(not inspecting and scroll:GetVerticalScrollRange() > 0) end
    local destination = not (self.chain or self.dungeons) and self.hasQuestText
        and (self.showQuestText and "Objectives" or "Quest text")
    textToggle:SetText(destination or "")
    textToggle:SetShown(not not destination and not inspecting)
    textToggle:SetEnabled(not not destination and not inspecting)
    if self.hint then
        local row = self.focused
        local action = row and (row.reward and "Inspect item" or row.quest and "Open quest")
        local pane = inspecting and rewardInspection.pane or scroll
        local hasChoices = inspecting and #rewardInspection.rewards > 1 or not inspecting and #focusRows > 0
        local navigation, actions = self.hint(action, inspecting, destination,
            pane:GetVerticalScrollRange() > 0, hasChoices)
        navigationHint:SetText(navigation)
        keyHint:SetText(actions)
    end
end

function card:ToggleQuestText()
    if self.chain or not self.questId or not self.hasQuestText or self.inspectedKey then return end
    self.showQuestText = not self.showQuestText
    self.focusKey = nil
    self:Refresh(true)
end

function card:SelectRow(row)
    self.focused, self.focusKey = row, row and row.key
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
end

function card:SetScroll(position)
    scroll:SetVerticalScroll(math.max(0, math.min(position, scroll:GetVerticalScrollRange())))
end

function card:ClearFocusOutsideView(top)
    local row = self.focused
    local bottom = top + scroll:GetHeight()
    if self.inspectedKey then return end
    if row and row.y < bottom and row.y + row:GetHeight() > top then return end
    if self.dungeons then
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
    if row then self:SelectRow(nil) end
end

scroll:HookScript("OnVerticalScroll", function(_, offset)
    if card:IsShown() and not card.refreshing then
        card:ClearFocusOutsideView(offset)
    end
end)

function card:ScrollBy(step)
    if self.inspectedKey then return false end
    local position = scroll:GetVerticalScroll()
    self:SetScroll(position + step)
    return scroll:GetVerticalScroll() ~= position
end

function card:ScrollToRow(row)
    local top, height = scroll:GetVerticalScroll(), scroll:GetHeight()
    local bottom = row.y + row:GetHeight()
    if row:GetHeight() > height or row.y < top then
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
    if target then
        self:ScrollToRow(target)
        self:SelectRow(target)
    end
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

function card:JumpToDungeonForLevel()
    local level = UnitLevel and UnitLevel("player")
    if not (self.dungeons and level and level > 0) then return end
    local best, distance, midpointDistance
    for _, row in ipairs(focusRows) do
        if row.quest.total and row.quest.total > 0 then
            local dungeon = row.quest.dungeon
            local outside = math.max(dungeon.low - level, level - dungeon.high, 0)
            local midpoint = math.abs(level - (dungeon.low + dungeon.high) / 2)
            if not distance or outside < distance or (outside == distance and midpoint < midpointDistance) then
                best, distance, midpointDistance = row, outside, midpoint
            end
        end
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
        self:ScrollToRow(target)
        self:SelectRow(target)
        return false
    end
    return self:ScrollBy(step * 42)
end

function card:LoadQuest(id, name, previous)
    self.request = nil
    self.questId = id
    self.questName = name
    self.chain = previous and previous.chain
    self.expandedQuest = previous and previous.expandedQuest
    self.dungeons = previous and previous.dungeons
    self.showQuestText = previous and previous.showQuestText
    if not previous then self.showQuestText = not self:GetQuestChain() end
    self.focusKey = previous and previous.focus
    self.pending = false
    if not (self.chain or self.dungeons) then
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
    local screenHeight = UIParent:GetHeight() * UIParent:GetEffectiveScale() / self:GetEffectiveScale()
    -- Keep the preview's anchor. The screen clamp raises the card when it needs more room below.
    self:SetHeight(math.min(desired, math.max(top + detailBottom + 16, screenHeight - 24)))
end

function card:FitToContent()
    local top = self.dungeons and dungeonListTop or detailTop
    scroll:SetPoint("TOPLEFT", 20, -top)
    local desired = math.max(368, content:GetHeight() + top + detailBottom + 4)
    self:FitToHeight(self.dungeons and math.min(dungeonListHeight, desired) or desired, top)
end

function card:Open(id, name, preview, alignLeft, hint, state)
    self.history, self.hint, self.alignLeft = state and state.history or {}, hint, alignLeft
    self:ClearAllPoints()
    self:SetPoint("TOPLEFT", preview, "TOPLEFT", 0, 0)
    self:LoadQuest(id, name, state)
end

local function CaptureNavigation(self)
    return {
        id = self.questId, name = self.questName, dungeons = self.dungeons,
        focus = self.focusKey, scroll = scroll:GetVerticalScroll(), showQuestText = self.showQuestText, chain = self.chain,
        expandedQuest = self.expandedQuest,
    }
end

function card:GetNavigationState()
    local state = CaptureNavigation(self)
    state.history = self.history
    return state
end

function card:OpenQuestChain()
    if self.chain or self.dungeons or self.inspectedKey or not addon.GetDungeonChain then return end
    local route = self:GetQuestChain()
    if not route then return end
    local id = self.questId
    local _, _, groups = addon.GetDungeonChainSteps(route)
    local expandedQuest
    for _, quest in ipairs(groups and groups.quests or {}) do
        if quest.id == id and quest.expandable then
            expandedQuest = quest.id
            break
        end
        for _, step in ipairs(quest.prerequisites) do
            if not expandedQuest and step.id == id then expandedQuest = quest.id end
        end
    end
    self.history[#self.history + 1] = CaptureNavigation(self)
    self:LoadQuest(id, self.questName, {chain = route, focus = "chain:" .. id, scroll = 0, expandedQuest = expandedQuest})
end

function card:CanExpandQuest(row)
    return self.chain and row and row.style == "quest" and row.quest and row.quest.expandable
end

function card:Activate(openDetails)
    local row = self.focused
    if self.inspectedKey or not row then return end
    if self:CanExpandQuest(row) and not openDetails then
        local position = scroll:GetVerticalScroll()
        local id = row.quest.id
        self.expandedQuest = self.expandedQuest ~= id and id or nil
        self:Refresh(true)
        self.refreshing = true
        self:SetScroll(position)
        if self.focused then self:ScrollToRow(self.focused) end
        self.refreshing = false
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
    elseif row.quest then
        self.history[#self.history + 1] = CaptureNavigation(self)
        HideReward()
        if row.quest.dungeon then
            local route = addon.GetDungeonRoute(row.quest.dungeon)
            local _, selected, groups = addon.GetDungeonChainSteps(route)
            if groups then selected = groups.quests[1] and groups.quests[1].id end
            self:LoadQuest(selected, route.name, {chain = route, focus = selected and "chain:" .. selected, scroll = 0})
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
    local previous = table.remove(self.history)
    if previous then
        self:LoadQuest(previous.id, previous.name, previous)
    else
        self:Hide()
    end
end

local function ResetQuestDetails(self)
    self.questId, self.request, self.pending = nil, nil, false
    self.rewardHoverX, self.rewardHoverY = nil, nil
    self.inspectedKey, self.itemRequested, self.focused, self.history = nil, nil, nil, nil
    self.chain, self.dungeons, self.expandedQuest = nil, nil, nil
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
        if self:IsShown() and (self.dungeons or self.chain and self.chain.grouped or (not self.chain and self:GetQuestChain())) then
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
    end
end)
