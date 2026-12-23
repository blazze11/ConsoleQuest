local _, addon = ...

local colors = {
    questTitle = {0.96, 0.92, 0.85},
    heading = {1, 0.85, 0.61},
    secondary = {0.85, 0.73, 0.52},
    muted = {0.77, 0.72, 0.65},
    completed = {0.35, 0.88, 0.44},
    locked = {1, 0.42, 0.40},
    active = {0.54, 0.87, 1},
    ready = {1, 0.82, 0.45},
    warning = {1, 0.53, 0.30},
}
local colorCodes = {}
for name, color in pairs(colors) do
    colorCodes[name] = ("|cff%02x%02x%02x"):format(
        math.floor(color[1] * 255 + 0.5), math.floor(color[2] * 255 + 0.5), math.floor(color[3] * 255 + 0.5))
end
addon.JournalColors = colors
addon.JournalColorCodes = colorCodes

-- Minimum row heights in UI units. Wrapped text can grow beyond these.
addon.JournalRowSizes = {
    step = 24, single = 32, double = 40, art = 56,
    gap = 4, stepGap = 0, lootHeading = 26,
}

local defaultCardAtlas, selectedCardAtlas = "friends-card-default", "friends-card-selected"
local hasJournalCardAtlases = C_Texture and C_Texture.GetAtlasInfo
    and C_Texture.GetAtlasInfo(defaultCardAtlas) and C_Texture.GetAtlasInfo(selectedCardAtlas)

function addon.CreateJournalSelection(row, bounds)
    local fill = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    fill:SetAllPoints(bounds or row)
    fill:Hide()
    row.selectionFill = fill
    if hasJournalCardAtlases then
        if bounds then
            bounds:SetAtlas(defaultCardAtlas)
            bounds:SetVertexColor(1, 0.81, 0.62)
        end
        fill:SetAtlas(selectedCardAtlas)
        fill:SetVertexColor(1, 0.90, 0.72)
        row.usesJournalCard = true
        return
    end
    fill:SetColorTexture(1, 1, 1)
    fill:SetGradient("HORIZONTAL",
        CreateColor(0.36, 0.20, 0.10, 0.97), CreateColor(0.20, 0.10, 0.055, 0.9))
    local edge = row:CreateTexture(nil, "BACKGROUND", nil, 2)
    edge:SetPoint("TOPLEFT", bounds or row, "TOPLEFT")
    edge:SetPoint("BOTTOMLEFT", bounds or row, "BOTTOMLEFT")
    edge:SetWidth(3)
    edge:SetColorTexture(0.96, 0.72, 0.35, 1)
    edge:Hide()
    row.selectionEdge = edge
end

function addon.SetJournalSelected(row, selected)
    row.selectionFill:SetShown(selected)
    if row.selectionEdge then row.selectionEdge:SetShown(selected) end
end

local mouseX, mouseY, hoverDriver
function addon.RememberJournalPointer()
    mouseX, mouseY = GetCursorPosition()
    return mouseX, mouseY
end

local function UpdateJournalHover(driver)
    local row = driver.row
    if not row:IsVisible() or not row:IsMouseOver() then
        driver:Hide()
        return
    end
    if InCombatLockdown() then return end
    local cursorX, cursorY = GetCursorPosition()
    -- Controller scrolling and reward reflow can bring a new row under a stationary mouse.
    if cursorX == mouseX and cursorY == mouseY then return end
    mouseX, mouseY = cursorX, cursorY
    driver.selectRow(row)
end

function addon.HookJournalRowHover(row, selectRow)
    if not hoverDriver then
        hoverDriver = addon.CreateFrame("Frame", "JournalHoverDriver")
        hoverDriver:Hide()
        hoverDriver:SetScript("OnUpdate", UpdateJournalHover)
    end
    row:HookScript("OnEnter", function(self)
        hoverDriver.row, hoverDriver.selectRow = self, selectRow
        hoverDriver:Show()
        UpdateJournalHover(hoverDriver)
    end)
    row:HookScript("OnLeave", function(self)
        if hoverDriver.row == self then hoverDriver:Hide() end
    end)
end

local glyphSize = 19
local combinedDpadSize = 27
local directionPairs = {
    DIRPADVERTICAL = {"PADDUP", "PADDDOWN"},
    DIRPADHORIZONTAL = {"PADDLEFT", "PADDRIGHT"},
}

local function AtlasGlyph(atlas, iconSize)
    if type(atlas) ~= "string" or not C_Texture or not C_Texture.GetAtlasInfo(atlas) then return end
    -- The combined D-pad art has more transparent padding than the buttons.
    local combined = atlas:match("dpad%-?updown") or atlas:match("dpad%-?leftright")
    local size = iconSize or (combined and combinedDpadSize or glyphSize)
    return CreateAtlasMarkup(atlas, size, size)
end

local function ResizeBindingGlyph(text)
    if type(text) ~= "string" then return end
    local missing
    local markup, atlasCount = text:gsub("|A:([^:|]+)[^|]*|a", function(atlas)
        local glyph = AtlasGlyph(atlas)
        if glyph then return glyph end
        missing = true
    end)
    if missing then return end
    local resized, textureCount = markup:gsub("|T([^:|]+)([^|]*)|t", function(path, options)
        local crop = options:match("^:%d+:%d+(.*)$") or ""
        return ("|T%s:%d:%d%s|t"):format(path, glyphSize, glyphSize, crop)
    end)
    if atlasCount > 0 or textureCount > 0 then return resized end
end

local function ActiveButtonAtlas(key)
    local icons = InputIconTextureSetUtility
    return icons and icons.GetNormalActiveInputIconButtonTexture
        and icons.GetActiveInputIconButtonTextures and icons.GetActiveInputIconButtonTextures(key)
        and icons.GetNormalActiveInputIconButtonTexture(key)
end

local function NativeGlyph(key)
    local glyph = ResizeBindingGlyph(GetBindingText and GetBindingText(key))
    if glyph then return glyph end
    return AtlasGlyph(ActiveButtonAtlas(key))
end

-- Some icon sets expose movement atlases without a matching binding.
local function MovementGlyph(xbox, playstation, switch)
    local face = NativeGlyph("PAD1") or ""
    local atlas
    if face:find("|A:gamepad-xbox1-", 1, true) then
        atlas = "gamepad-xbox1-" .. xbox .. "-normal"
    elseif face:find("|A:gamepad-ps-", 1, true) then
        atlas = "gamepad-ps-" .. playstation .. "-normal"
    elseif face:find("|A:gamepad-switch-128x-", 1, true) then
        atlas = "gamepad-switch-128x-" .. switch .. "-normal"
    end
    return AtlasGlyph(atlas)
end

local function ButtonGlyph(key)
    local glyph = NativeGlyph(key)
    if glyph then return glyph end
    if key == "PADLSTICKAXIS" then return MovementGlyph("stick-l", "stickl", "stick-l") end
    if key == "PADRSTICKAXIS" then return MovementGlyph("stick-r", "stickr", "stick-r") end
    if ConsolePort and ConsolePort.GetFormattedButtonCombination then
        return ResizeBindingGlyph(ConsolePort:GetFormattedButtonCombination(key, ""))
    end
end

local function PromptGlyph(key, fallback)
    local pair = directionPairs[key]
    local glyph
    if pair then
        local direction = key == "DIRPADVERTICAL" and "updown" or "leftright"
        glyph = NativeGlyph(key) or MovementGlyph("dpad" .. direction, "dpad" .. direction, "dpad-" .. direction)
        if not glyph then
            local first, second = ButtonGlyph(pair[1]), ButtonGlyph(pair[2])
            if first and second then glyph = first .. second end
        end
    else
        glyph = ButtonGlyph(key)
    end
    return glyph or ("[" .. fallback .. "]")
end

function addon.ControlPrompt(key, fallback, label)
    return PromptGlyph(key, fallback) .. " " .. label
end

-- A screen chooses its rows. Availability only changes what fills each cell.
local directions = {"DIRPADVERTICAL", "DIRPADHORIZONTAL"}
local shoulders = {"PADLSHOULDER", "PADRSHOULDER"}
local triggers = {"PADLTRIGGER", "PADRTRIGGER"}
local confirmBack = {"PAD1", "PAD2"}
local faceTop, faceBottom = {"PAD1", "PAD3"}, {"PAD4", "PAD2"}
local journalLayouts = {
    mainMenu = {{"DIRPADVERTICAL", "PADRTRIGGER"}, confirmBack},
    menu = {directions, confirmBack},
    shoulderMenu = {directions, shoulders, confirmBack},
    standard = {directions, shoulders, faceTop, faceBottom},
    extended = {directions, shoulders, triggers, faceTop, faceBottom},
}
local mapGrid = {
    {"PADLSTICKAXIS", "PADRSTICKAXIS", "PADLSTICK", "PADRSTICK"},
    {"PADLSHOULDER", "PADRSHOULDER", "PADLTRIGGER", "PADRTRIGGER"},
    {"PAD1", "PAD3", "PAD4", "PAD2"},
    maxColumnWidth = 178, -- Keep the four columns together on wide maps.
}
local padGrid = {
    {"PADLSTICKAXIS", "PADRSTICKAXIS", "PADLSTICK", "PADLSHOULDER", "PADRSHOULDER"},
    {"PAD1", "PAD3", "PADLTRIGGER", "PADRTRIGGER", "PAD2"},
}
local padIconSize, padPadding, padRowGap, padIconGap = 24, 10, 11, 4
local directionSlots = {
    PADDUP = "DIRPADVERTICAL", PADDDOWN = "DIRPADVERTICAL",
    PADDLEFT = "DIRPADHORIZONTAL", PADDRIGHT = "DIRPADHORIZONTAL",
}
local gap, minMapRowHeight, bottomPadding = 15, 26, 7
local glyphGap = 5
addon.ExtendedJournalFooterHeight = #journalLayouts.extended * combinedDpadSize + bottomPadding

local function ReservedSize(measure, reserve, getSize)
    if not reserve then return 0 end
    if type(reserve) == "string" then
        measure:SetText(reserve)
        return getSize(measure)
    end
    local largest = 0
    for _, label in ipairs(reserve) do
        measure:SetText(label)
        largest = math.max(largest, getSize(measure))
    end
    return largest
end

local function CreatePromptSlot(footer, activate)
    local button = activate and addon.CreateFrame("Button", "PromptButton", footer)
    local owner = button or footer
    local slot = {
        button = button,
        glyph = owner:CreateFontString(nil, "OVERLAY", "GameFontHighlight"),
        label = owner:CreateFontString(nil, "OVERLAY", "GameFontHighlight"),
    }
    -- Remapped shortcuts can contain several glyphs or a long text fallback.
    slot.glyph:SetWordWrap(true)
    if slot.glyph.SetNonSpaceWrap then slot.glyph:SetNonSpaceWrap(true) end
    slot.glyph:SetJustifyH("CENTER")
    slot.label:SetWordWrap(true)
    if button and slot.label.SetNonSpaceWrap then slot.label:SetNonSpaceWrap(true) end
    slot.label:SetJustifyH("LEFT")
    if button then
        button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        button:SetScript("OnEnter", function()
            if slot.key then slot.label:SetTextColor(unpack(colors.heading)) end
        end)
        button:SetScript("OnLeave", function()
            slot.label:SetTextColor(1, 1, 1)
        end)
        button:SetScript("OnClick", function(_, mouseButton)
            if mouseButton == "RightButton" and button:IsShown() then
                activate("PAD2")
            elseif slot.key then
                local pair = directionPairs[slot.key]
                activate(pair and pair[2] or slot.key)
            end
        end)
        button:SetScript("OnMouseWheel", function(_, delta)
            local pair = directionPairs[slot.key]
            if pair and delta ~= 0 then activate(pair[delta > 0 and 1 or 2]) end
        end)
    end
    return slot
end

local function HidePrompt(slot)
    if slot.button then
        slot.key = nil
        slot.button:EnableMouseWheel(false)
        slot.button:Hide()
    end
    slot.glyph:Hide()
    slot.label:Hide()
end

local function PrepareSlots(footer, slots, rows, prompts, activate)
    local cells = {}
    local pad = rows == padGrid
    for _, prompt in ipairs(prompts) do
        local key = prompt.slot or directionSlots[prompt[1]] or prompt[1]
        cells[key] = prompt
    end
    -- Pooled buttons may belong to a different layout on the previous page.
    for _, slot in pairs(slots) do slot.prompt = nil end
    for _, row in ipairs(rows) do
        for _, key in ipairs(row) do
            local prompt = cells[key]
            if prompt then
                local slot = slots[key] or CreatePromptSlot(footer, activate)
                slots[key], slot.prompt = slot, prompt
                if pad ~= (slot.pad or false) then
                    slot.label:SetFontObject(pad and "GameFontNormal" or "GameFontHighlight")
                    slot.pad = pad
                end
                local icon = pad and AtlasGlyph(ActiveButtonAtlas(prompt[1]), padIconSize)
                slot.glyph:SetText(icon or PromptGlyph(prompt[1], prompt[2]))
                slot.label:SetText(prompt[3])
            end
        end
    end
    for _, slot in pairs(slots) do
        if not slot.prompt or slot.prompt.hidden then HidePrompt(slot) end
    end
end

local function ShowPrompt(slot, footer, x, y, width, height, labelOffset, contentInset)
    local prompt = slot.prompt
    if slot.button then
        slot.key = not prompt.disabled and prompt[1] or nil
        slot.button:EnableMouseWheel(directionPairs[slot.key] ~= nil)
        slot.button:ClearAllPoints()
        slot.button:SetPoint("TOPLEFT", footer, "TOPLEFT", x, -y)
        slot.button:SetSize(width, height)
        slot.button:Show()
        if slot.key and slot.button:IsMouseOver() then
            slot.label:SetTextColor(unpack(colors.heading))
        else
            slot.label:SetTextColor(1, 1, 1)
        end
    end
    x = x + (contentInset or 0)
    local alpha = prompt.disabled and (slot.pad and 0.5 or 0.4) or 1
    local center = -y - height / 2
    slot.glyph:ClearAllPoints()
    slot.glyph:SetPoint("LEFT", footer, "TOPLEFT", x, center)
    slot.glyph:SetAlpha(alpha)
    slot.glyph:Show()
    if prompt.indicator then prompt.indicator:SetPoint("CENTER", slot.glyph, "CENTER") end
    slot.label:ClearAllPoints()
    slot.label:SetPoint("LEFT", footer, "TOPLEFT", x + labelOffset, center)
    slot.label:SetAlpha(alpha)
    slot.label:Show()
end

-- Match Blizzard's input legend spacing without creating any navigation controls.
-- Size each column for both rows and for alternate captions such as Release to clear.
local function LayoutPadLegend(footer, slots, parentWidth, inset, measure)
    local widths, offsets, total = {}, {}, 0
    for column = 1, #padGrid[1] do
        local icon, label = padIconSize, 0
        for _, row in ipairs(padGrid) do
            local slot = slots[row[column]]
            icon = math.max(icon, math.ceil(slot.glyph:GetUnboundedStringWidth()))
            label = math.max(label, slot.label:GetUnboundedStringWidth(),
                ReservedSize(measure, slot.prompt.reserve, measure.GetUnboundedStringWidth))
        end
        offsets[column] = icon + padIconGap
        widths[column] = offsets[column] + math.ceil(label)
        total = total + widths[column]
    end
    local spacing = math.max(gap, (parentWidth - 2 * padPadding - total) / (#widths - 1))
    local y = padPadding - bottomPadding
    for index, row in ipairs(padGrid) do
        if index > 1 then y = y + padRowGap end
        local x, height = padPadding - inset, padIconSize
        for column, key in ipairs(row) do
            local slot = slots[key]
            slot.glyph:SetWidth(offsets[column] - padIconGap)
            slot.label:SetWidth(widths[column] - offsets[column])
            height = math.max(height, slot.glyph:GetStringHeight(), slot.label:GetStringHeight())
        end
        for column, key in ipairs(row) do
            ShowPrompt(slots[key], footer, x, y, widths[column], height, offsets[column])
            x = x + widths[column] + spacing
        end
        y = y + height
    end
    return y + padPadding - bottomPadding, total + (#widths - 1) * spacing + 2 * padPadding
end

-- While browsing the map, center just the available shortcuts in the same
-- order as the pan grid. Wrap between complete shortcuts on narrow maps.
local function LayoutMapShortcuts(footer, slots, width)
    local lines, line = {}
    for _, row in ipairs(mapGrid) do
        for _, key in ipairs(row) do
            local slot = slots[key]
            if slot and slot.prompt and not slot.prompt.hidden then
                local icon = math.min(math.max(glyphSize, math.ceil(slot.glyph:GetUnboundedStringWidth())), width / 2)
                local offset = icon + glyphGap
                local label = math.min(math.ceil(slot.label:GetUnboundedStringWidth()) + 1, math.max(1, width - offset))
                slot.glyph:SetWidth(icon)
                slot.label:SetWidth(label)
                local size = offset + label
                if not line or line.width + gap + size > width then
                    line = {width = 0, height = minMapRowHeight}
                    lines[#lines + 1] = line
                end
                line[#line + 1] = {slot = slot, width = size, offset = offset}
                line.width = line.width + size + (#line > 1 and gap or 0)
                local height = math.max(slot.glyph:GetStringHeight(), slot.label:GetStringHeight())
                line.height = math.max(line.height, math.ceil(height) + 6)
            end
        end
    end
    local y = 0
    for _, row in ipairs(lines) do
        local x = (width - row.width) / 2
        for _, item in ipairs(row) do
            ShowPrompt(item.slot, footer, x, y, item.width, row.height, item.offset)
            x = x + item.width + gap
        end
        y = y + row.height
    end
    return y
end

-- Both columns use the same icon and caption widths so the two icon centers
-- and the two label starts are exactly one column apart, even in sparse rows.
local function MeasureJournalContent(slots, width, measure)
    local icon, label = combinedDpadSize, 0
    for _, slot in pairs(slots) do
        if slot.prompt then
            icon = math.max(icon, slot.glyph:GetUnboundedStringWidth())
            label = math.max(label, slot.label:GetUnboundedStringWidth(),
                ReservedSize(measure, slot.prompt.reserve, measure.GetUnboundedStringWidth))
        end
    end
    icon = math.min(math.ceil(icon), math.max(1, math.floor(width / 2)))
    label = math.min(math.ceil(label) + 1, math.max(1, width - icon - glyphGap))
    return icon, label
end

local function LayoutGrid(footer, rows, slots, width, measure)
    local count = #rows[1]
    local columnWidth = math.max(1, math.floor((width - (count - 1) * gap) / count))
    if rows.maxColumnWidth then columnWidth = math.min(columnWidth, rows.maxColumnWidth) end
    local left = (width - count * columnWidth - (count - 1) * gap) / 2
    -- The combined D-pad already has padding in the artwork. Use its height
    -- for every journal row, including empty ones, unless content needs more.
    local minHeight, iconPadding = combinedDpadSize, 0
    local iconWidth, labelWidth
    if rows == mapGrid then
        -- Pan shortcuts keep fixed icon slots even on a sparse map.
        iconWidth = math.min(2 * glyphSize, math.max(1, columnWidth - glyphGap - 1))
        labelWidth = math.max(1, columnWidth - iconWidth - glyphGap)
        minHeight, iconPadding = minMapRowHeight, 6
    else
        iconWidth, labelWidth = MeasureJournalContent(slots, columnWidth, measure)
    end
    local labelOffset = iconWidth + glyphGap
    local contentInset = math.max(0, (columnWidth - labelOffset - labelWidth) / 2)
    measure:SetWidth(labelWidth)

    local y = 0
    for _, row in ipairs(rows) do
        local height = minHeight
        for _, key in ipairs(row) do
            local slot = slots[key]
            if slot and slot.prompt then
                slot.glyph:SetWidth(iconWidth)
                slot.label:SetWidth(labelWidth)
                local textHeight = math.max(slot.label:GetStringHeight(),
                    ReservedSize(measure, slot.prompt.reserve, measure.GetStringHeight))
                height = math.max(height, math.ceil(textHeight) + 6, math.ceil(slot.glyph:GetStringHeight()) + iconPadding)
            end
        end
        for index, key in ipairs(row) do
            local slot = slots[key]
            if slot and slot.prompt and not slot.prompt.hidden then
                local x = left + (index - 1) * (columnWidth + gap)
                ShowPrompt(slot, footer, x, y, columnWidth, height, labelOffset, contentInset)
            end
        end
        y = y + height
    end
    return y
end

-- Prompts are {button, fallback, label}. Disabled controls stay dimmed, hidden
-- controls reserve their dimensions, and reserve can list alternate captions.
local function CreatePromptFooter(parent, inset, divider, activate)
    local footer = addon.CreateFrame("Frame", "PromptFooter", parent)
    footer:SetPoint("BOTTOMLEFT", inset, bottomPadding)
    footer:SetPoint("BOTTOMRIGHT", -inset, bottomPadding)
    footer:SetHeight(1)
    if divider then
        divider:ClearAllPoints()
        divider:SetPoint("BOTTOMLEFT", footer, "TOPLEFT", 0, 4)
        divider:SetPoint("BOTTOMRIGHT", footer, "TOPRIGHT", 0, 4)
    end
    local slots = {}
    if activate then
        -- Hardware input and footer clicks share the binding assigned by ShowPrompt.
        -- A single left arrow must not authorize the other half of the D-pad.
        parent.promptFooter = footer
        function footer:AllowsButton(button)
            local direction = directionSlots[button]
            local slot = slots[direction or button]
            return slot ~= nil and slot.key ~= nil and (slot.key == button or slot.key == direction)
        end
    end
    local measure = footer:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    measure:SetWordWrap(true)
    if activate and measure.SetNonSpaceWrap then measure:SetNonSpaceWrap(true) end
    measure:Hide()

    local function Layout(prompts, parentWidth, rows, compact)
        local width = math.max(1, parentWidth - 2 * inset)
        PrepareSlots(footer, slots, rows, prompts, activate)
        if rows == padGrid then
            local height, legendWidth = LayoutPadLegend(footer, slots, parentWidth, inset, measure)
            footer:SetHeight(height)
            return height + bottomPadding, legendWidth
        end
        local height = compact and LayoutMapShortcuts(footer, slots, width)
            or LayoutGrid(footer, rows, slots, width, measure)
        if footer:GetHeight() ~= math.max(1, height) then footer:SetHeight(math.max(1, height)) end
        return height + bottomPadding
    end
    return footer, Layout
end

local function ActivateJournalPrompt(key)
    if addon.ActivateJournalPrompt then addon.ActivateJournalPrompt(key) end
end

function addon.EnableJournalBack(frame)
    frame:EnableMouse(true)
    frame:HookScript("OnMouseUp", function(_, button)
        if button == "RightButton" then ActivateJournalPrompt("PAD2") end
    end)
end

function addon.CreateJournalFooter(parent, divider)
    addon.EnableJournalBack(parent)
    local footer, layout = CreatePromptFooter(parent, 17, divider, ActivateJournalPrompt)
    function footer:SetPrompts(prompts, screen)
        return layout(prompts, addon.QuestPanelWidth, journalLayouts[screen or "standard"])
    end
    return footer
end

function addon.CreateMapFooter(parent)
    local footer, layout = CreatePromptFooter(parent, 14)
    function footer:SetPrompts(prompts, mapWidth, mode)
        return layout(prompts, mapWidth, mode == "padPan" and padGrid or mapGrid, mode == "compact")
    end
    return footer
end
