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

local function AtlasGlyph(atlas)
    if type(atlas) ~= "string" or not C_Texture or not C_Texture.GetAtlasInfo(atlas) then return end
    -- The combined D-pad art has more transparent padding than the buttons.
    local combined = atlas:match("dpad%-?updown") or atlas:match("dpad%-?leftright")
    local size = combined and combinedDpadSize or glyphSize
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

local function NativeGlyph(key)
    local glyph = ResizeBindingGlyph(GetBindingText and GetBindingText(key))
    if glyph then return glyph end
    local icons = InputIconTextureSetUtility
    local atlas = icons and icons.GetNormalActiveInputIconButtonTexture
        and icons.GetActiveInputIconButtonTextures and icons.GetActiveInputIconButtonTextures(key)
        and icons.GetNormalActiveInputIconButtonTexture(key)
    return AtlasGlyph(atlas)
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

-- The tens digit identifies the control family and the units digit orders its buttons.
local orders = {
    PADLSTICKAXIS = 1, PADRSTICKAXIS = 2, PADLSTICK = 3, PADRSTICK = 4,
    DIRPADVERTICAL = 11, PADDUP = 12, PADDDOWN = 13,
    DIRPADHORIZONTAL = 14, PADDLEFT = 15, PADDRIGHT = 16,
    PADLSHOULDER = 21, PADRSHOULDER = 22, PADLTRIGGER = 31, PADRTRIGGER = 32,
    PAD1 = 41, PAD3 = 42, PAD4 = 43, PAD2 = 44,
}
local defaultMaxColumns = 4
local gap = 15
local minRowHeight = 26
local bottomPadding = 7
local minGlyphWidth = 2 * glyphSize
local glyphGap = 5
local compactLabelWidth = 72

local function Measure(measure, text)
    measure:SetText(text)
    return math.ceil(measure:GetUnboundedStringWidth())
end

local function MeasureReserve(measure, reserve, size)
    if not reserve then return 0 end
    if type(reserve) == "string" then
        measure:SetText(reserve)
        return size(measure)
    end
    local largest = 0
    for _, label in ipairs(reserve) do
        measure:SetText(label)
        largest = math.max(largest, size(measure))
    end
    return largest
end

local function SetLegendTextShadow(text, list)
    if list then
        text:SetShadowColor(0, 0, 0, 0.9)
        text:SetShadowOffset(1.5, -1.5)
    else
        local font = text:GetFontObject()
        text:SetShadowColor(font:GetShadowColor())
        text:SetShadowOffset(font:GetShadowOffset())
    end
end

-- Prompts use {button, fallback, label} with optional disabled and reserve fields.
-- reserve is an alternative label or list of labels that the slot must be able to fit.
-- Centered footers with automatic columns wrap by width. Other layouts start a row
-- for each family, with bumpers and triggers together when they fit.
function addon.CreatePromptFooter(parent, inset, divider, activate)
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
    local measure = footer:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    measure:Hide()

    function footer:SetPrompts(prompts, parentWidth, columns, centerRows, fitContent)
        local width = math.max(1, (parentWidth or parent:GetWidth()) - 2 * inset)
        local shoulderCount = 0
        for i, prompt in ipairs(prompts) do
            local button = prompt[1]:match("[^-]+$") or prompt[1]
            prompt.position = orders[button] or 50
            if prompt.position >= 20 and prompt.position < 40 then shoulderCount = shoulderCount + 1 end
            prompt.index = i
        end
        table.sort(prompts, function(firstPrompt, secondPrompt)
            if firstPrompt.position ~= secondPrompt.position then return firstPrompt.position < secondPrompt.position end
            return firstPrompt.index < secondPrompt.index
        end)

        local glyphs = {}
        local glyphWidth, widestLabel = minGlyphWidth, 0
        for i, prompt in ipairs(prompts) do
            glyphs[i] = PromptGlyph(prompt[1], prompt[2])
            glyphWidth = math.max(glyphWidth, Measure(measure, glyphs[i]))
            widestLabel = math.max(widestLabel, Measure(measure, prompt[3]))
            local reserveWidth = MeasureReserve(measure, prompt.reserve, measure.GetUnboundedStringWidth)
            widestLabel = math.max(widestLabel, math.ceil(reserveWidth))
        end
        local naturalWidth = glyphWidth + glyphGap + widestLabel
        local desiredColumns = math.min(columns or #prompts, #prompts)
        local desiredWidth = 2 * inset + desiredColumns * naturalWidth + (desiredColumns - 1) * gap
        local list = fitContent == "list"
        local fittingColumns = math.floor((width + gap) / (naturalWidth + gap))
        local compactColumns = width >= 2 * (glyphWidth + glyphGap + compactLabelWidth) + gap and 2 or 1
        local columnLimit = centerRows and #prompts or defaultMaxColumns
        local columnCount = columns or math.max(1, math.min(columnLimit, #prompts, math.max(compactColumns, fittingColumns)))
        if fitContent and columns then
            local limit = math.floor((width + gap) / (glyphWidth + glyphGap + compactLabelWidth + gap))
            columnCount = math.max(1, math.min(columnCount, #prompts, limit))
        end
        local wrapByWidth = centerRows and (not columns or fitContent)
        if wrapByWidth and #prompts > columnCount then
            columnCount = math.ceil(#prompts / math.ceil(#prompts / columnCount))
        end
        local columnWidth = math.max(1, math.floor((width - (columnCount - 1) * gap) / columnCount))
        if centerRows or not columns then columnWidth = math.min(columnWidth, naturalWidth) end
        glyphWidth = math.min(glyphWidth, math.max(1, columnWidth - glyphGap - 1))
        local labelOffset = glyphWidth + glyphGap
        local labelWidth = math.max(1, columnWidth - labelOffset)
        measure:SetWidth(labelWidth)
        measure:SetWordWrap(true)

        local rows, row = {}
        local widestRow = 0
        for i, prompt in ipairs(prompts) do
            local slot = slots[i]
            if not slot then
                local button = activate and addon.CreateFrame("Button", "PromptButton", footer)
                local owner = button or footer
                slot = {
                    button = button,
                    glyph = owner:CreateFontString(nil, "OVERLAY", "GameFontHighlight"),
                    label = owner:CreateFontString(nil, "OVERLAY", "GameFontHighlight"),
                }
                slot.glyph:SetWordWrap(false)
                slot.glyph:SetJustifyH("CENTER")
                slot.label:SetWordWrap(true)
                slot.label:SetJustifyH("LEFT")
                slots[i] = slot
                if button then
                    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
                    button:SetScript("OnEnter", function()
                        if slot.key then slot.label:SetTextColor(unpack(colors.heading)) end
                    end)
                    button:SetScript("OnLeave", function()
                        slot.label:SetTextColor(1, 1, 1)
                    end)
                    button:SetScript("OnClick", function(_, mouseButton)
                        if mouseButton == "RightButton" then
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
            end
            if list or slot.listShadow then
                SetLegendTextShadow(slot.label, list)
                SetLegendTextShadow(slot.glyph, list)
                slot.listShadow = list
            end
            local alpha = prompt.disabled and (list and 0.55 or 0.4) or 1
            slot.glyph:SetWidth(glyphWidth)
            slot.glyph:SetText(glyphs[i])
            slot.glyph:SetAlpha(alpha)
            slot.label:SetWidth(labelWidth)
            slot.label:SetText(prompt[3])
            slot.label:SetAlpha(alpha)
            local labelHeight = slot.label:GetStringHeight()
            if slot.button then
                slot.key = not prompt.disabled and prompt[1] or nil
                slot.button:EnableMouseWheel(directionPairs[slot.key] ~= nil)
            end
            local group = math.floor(prompt.position / 10)
            if group == 3 and shoulderCount <= columnCount then group = 2 end
            if not row or #row == columnCount or (not wrapByWidth and row.group ~= group) then
                row = {group = group, height = list and 1 or minRowHeight}
                rows[#rows + 1] = row
            end
            row[#row + 1] = slot
            widestRow = math.max(widestRow, #row)
            local height = math.max(labelHeight, slot.glyph:GetStringHeight())
            height = math.max(height, MeasureReserve(measure, prompt.reserve, measure.GetStringHeight))
            row.height = math.max(row.height, math.ceil(height) + (list and 1 or 6))
        end
        for i = #prompts + 1, #slots do
            local slot = slots[i]
            slot.key = nil
            if slot.button then slot.button:Hide() end
            slot.glyph:Hide()
            slot.label:Hide()
        end

        if fitContent then width = widestRow * columnWidth + math.max(0, widestRow - 1) * gap end
        local rowOffset = 0
        for _, line in ipairs(rows) do
            local rowCenterY = -rowOffset - line.height / 2
            local columnsInRow = centerRows and #line or widestRow
            local left = (width - columnsInRow * columnWidth - (columnsInRow - 1) * gap) / 2
            for column, slot in ipairs(line) do
                local columnLeft = left + (column - 1) * (columnWidth + gap)
                if slot.button then
                    slot.button:ClearAllPoints()
                    slot.button:SetPoint("TOPLEFT", footer, "TOPLEFT", columnLeft, -rowOffset)
                    slot.button:SetSize(columnWidth, line.height)
                    slot.button:Show()
                end
                slot.glyph:ClearAllPoints()
                slot.glyph:SetPoint("LEFT", footer, "TOPLEFT", columnLeft, rowCenterY)
                slot.glyph:Show()
                slot.label:ClearAllPoints()
                slot.label:SetPoint("LEFT", footer, "TOPLEFT", columnLeft + labelOffset, rowCenterY)
                slot.label:Show()
            end
            rowOffset = rowOffset + line.height
        end
        if self:GetHeight() ~= math.max(1, rowOffset) then self:SetHeight(math.max(1, rowOffset)) end
        if activate then
            for i = 1, #prompts do
                local slot = slots[i]
                if slot.key and slot.button:IsMouseOver() then
                    slot.label:SetTextColor(unpack(colors.heading))
                else
                    slot.label:SetTextColor(1, 1, 1)
                end
            end
        end
        if fitContent then return rowOffset + bottomPadding, width + 2 * inset, desiredWidth end
        return rowOffset + bottomPadding
    end

    return footer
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

function addon.CreateJournalFooter(parent, inset, divider)
    addon.EnableJournalBack(parent)
    return addon.CreatePromptFooter(parent, inset, divider, ActivateJournalPrompt)
end
