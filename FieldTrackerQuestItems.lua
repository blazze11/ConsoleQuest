local _, addon = ...
local questLog = C_QuestLog
local itemCount = C_Item and C_Item.GetItemCount or GetItemCount
local itemCooldown = C_Item and C_Item.GetItemCooldown or GetItemCooldown
local iconSize, rowInset, textGap = 24, 6, 6

local function IsPublic(value, kind)
    return type(value) == kind and not (issecretvalue and issecretvalue(value))
end

local function GetQuestItem(questID, ready)
    if not (GetQuestLogSpecialItemInfo and questLog and questLog.GetLogIndexForQuestID) then return end
    local index = questLog.GetLogIndexForQuestID(questID)
    if not (IsPublic(index, "number") and index > 0) then return end
    local link, texture, charges, showWhenComplete = GetQuestLogSpecialItemInfo(index)
    if not IsPublic(link, "string") then return end
    local showReady = IsPublic(showWhenComplete, "boolean") and showWhenComplete
        or IsPublic(showWhenComplete, "number") and showWhenComplete == 1
    if not showReady then
        local nativeReady = questLog.ReadyForTurnIn and questLog.ReadyForTurnIn(questID)
        if ready or (IsPublic(nativeReady, "boolean") and nativeReady) then return end
    end
    local itemID = tonumber(link:match("item:(%d+)"))
    if not itemID or not (IsPublic(texture, "number") or IsPublic(texture, "string")) then return end
    local owned = itemCount and itemCount(itemID)
    if IsPublic(owned, "number") and owned <= 0 then return end
    return itemID, link, texture, IsPublic(charges, "number") and charges or 0
end

local function UpdateCooldown(icon)
    local start, duration, enabled
    local index = questLog.GetLogIndexForQuestID(icon.questID)
    if GetQuestLogSpecialItemCooldown and IsPublic(index, "number") and index > 0 then
        start, duration, enabled = GetQuestLogSpecialItemCooldown(index)
    elseif itemCooldown then
        start, duration, enabled = itemCooldown(icon.itemID)
    end
    local running = IsPublic(start, "number") and IsPublic(duration, "number") and start > 0 and duration > 0
    local allowed = IsPublic(enabled, "boolean") and enabled or IsPublic(enabled, "number") and enabled == 1
    if running and allowed then
        icon.cooldown:SetCooldown(start, duration)
    else
        icon.cooldown:Clear()
    end
end

local function CreateItemIcon(row)
    local icon = addon.CreateFrame("Frame", "QuestItemIcon", row)
    icon:SetSize(iconSize, iconSize)
    local border = icon:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints()
    border:SetColorTexture(0.60, 0.43, 0.23, 1)
    icon.texture = icon:CreateTexture(nil, "ARTWORK")
    icon.texture:SetPoint("TOPLEFT", 1, -1)
    icon.texture:SetPoint("BOTTOMRIGHT", -1, 1)
    icon.texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    addon.SnapJournalTexture(icon.texture)
    icon.cooldown = addon.CreateFrame("Cooldown", "QuestItemCooldown", icon, "CooldownFrameTemplate")
    icon.cooldown:SetAllPoints(icon.texture)
    icon.count = icon:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    icon.count:SetPoint("BOTTOMRIGHT", -1, 1)
    return icon
end

local function ShowTooltip(button)
    GameTooltip:SetOwner(button, "ANCHOR_LEFT")
    GameTooltip:SetHyperlink(button.itemLink)
    GameTooltip:Show()
end

local function HideTooltip(button)
    if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
end

function addon.CreateFieldTrackerQuestItems(tracker, scroll, onMouseWheel)
    local items = {GetQuestItem = GetQuestItem}
    local icons, buttons = {}, {}
    local owner, moving

    local function GetButton(index)
        if buttons[index] then return buttons[index] end
        if not owner then
            -- The secure buttons never parent or anchor to the scroll frame or its rows.
            owner = addon.CreateFrame("Frame", "QuestItemSecureOwner", UIParent, "SecureHandlerStateTemplate")
            owner:SetFrameStrata("LOW")
            owner:Hide()
            owner:SetAttribute("_onstate-combat", [[if newstate == "combat" then self:Hide() end]])
            RegisterStateDriver(owner, "combat", "[combat] combat; nocombat")
        end
        local button = addon.CreateFrame("Button", "QuestItemButton", owner, "SecureActionButtonTemplate")
        button:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
        button:SetAttribute("type1", "item")
        button:EnableMouse(true)
        button:EnableMouseWheel(true)
        button:SetScript("OnMouseWheel", onMouseWheel)
        button:SetScript("OnEnter", ShowTooltip)
        button:SetScript("OnLeave", HideTooltip)
        button:SetScript("OnHide", HideTooltip)
        local highlight = button:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints()
        highlight:SetColorTexture(1, 0.84, 0.50, 0.25)
        buttons[index] = button
        return button
    end

    function items:SyncButtons()
        if InCombatLockdown() then return end
        if moving or #icons == 0 or not (tracker:IsVisible() and scroll:IsVisible()) then
            if owner then owner:Hide() end
            return
        end
        local top, bottom = scroll:GetTop(), scroll:GetBottom()
        local rootLeft, rootBottom = UIParent:GetLeft(), UIParent:GetBottom()
        if not (top and bottom and rootLeft and rootBottom) then
            if owner then owner:Hide() end
            return
        end
        local count = 0
        local rootScale = UIParent:GetEffectiveScale()
        local scrollScale = scroll:GetEffectiveScale()
        for _, icon in ipairs(icons) do
            local x, y = icon:GetLeft(), icon:GetTop()
            local scale = icon:GetEffectiveScale()
            if icon:IsVisible() and x and y and y * scale <= top * scrollScale
                and (y - iconSize) * scale >= bottom * scrollScale then
                count = count + 1
                local button = GetButton(count)
                local offsetX, offsetY = x * scale / rootScale - rootLeft, y * scale / rootScale - rootBottom
                local size = iconSize * scale / rootScale
                if button.offsetX ~= offsetX or button.offsetY ~= offsetY then
                    button:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", offsetX, offsetY)
                    button.offsetX, button.offsetY = offsetX, offsetY
                end
                if button:GetWidth() ~= size then button:SetSize(size, size) end
                local level = icon:GetFrameLevel() + 1
                if button:GetFrameLevel() ~= level then button:SetFrameLevel(level) end
                if button.itemID ~= icon.itemID then
                    button:SetAttribute("item1", "item:" .. icon.itemID)
                    button.itemID = icon.itemID
                end
                if button.itemLink ~= icon.itemLink then
                    button.itemLink = icon.itemLink
                    if GameTooltip:IsOwned(button) then ShowTooltip(button) end
                end
                button:Show()
            end
        end
        for index = count + 1, #buttons do buttons[index]:Hide() end
        if owner then owner:SetShown(count > 0) end
    end

    function items:SetMoving(value)
        moving = value
        self:SyncButtons()
    end

    function items:ResetIcons()
        wipe(icons)
    end

    function items:LayoutIcon(row, entry, top, reserve)
        local icon = row.questItem
        if not entry.itemID then
            if icon then icon:Hide() end
            return 0, 0
        end
        if not icon then
            icon = CreateItemIcon(row)
            row.questItem = icon
        end
        icon:SetPoint("TOPRIGHT", row, "TOPRIGHT", -rowInset - reserve, -top)
        icon.questID, icon.itemID, icon.itemLink = entry.id, entry.itemID, entry.itemLink
        icon.texture:SetTexture(entry.itemTexture)
        icon.count:SetText(entry.itemCharges > 1 and entry.itemCharges or "")
        icon:SetAlpha(InCombatLockdown() and 0.55 or 1)
        UpdateCooldown(icon)
        icon:Show()
        icons[#icons + 1] = icon
        return iconSize + textGap, iconSize
    end

    scroll:HookScript("OnVerticalScroll", function() items:SyncButtons() end)
    tracker:HookScript("OnHide", function() items:SyncButtons() end)
    tracker:RegisterEvent("BAG_UPDATE_COOLDOWN")
    tracker:SetScript("OnEvent", function()
        for _, icon in ipairs(icons) do UpdateCooldown(icon) end
    end)
    return items
end
