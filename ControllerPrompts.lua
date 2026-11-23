local _, addon = ...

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

local orders = {
    PADLSTICKAXIS = 1, PADRSTICKAXIS = 2,
    DIRPADVERTICAL = 3, PADDUP = 4, PADDDOWN = 5,
    DIRPADHORIZONTAL = 6, PADDLEFT = 7, PADDRIGHT = 8,
    PADLSTICK = 11, PADRSTICK = 12,
    PADLSHOULDER = 13, PADLTRIGGER = 14, PADRSHOULDER = 15, PADRTRIGGER = 16,
    PAD1 = 21, PAD3 = 22, PAD4 = 23, PAD2 = 24,
}
local maxEntries = 4
local gap = 15
local minRowHeight = 26
local bottomPadding = 7
local minGlyphWidth = 2 * glyphSize
local glyphGap = 5
local compactLabelWidth = 72

local labelGlowTexture = "Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight-yellow"

local function Measure(measure, text)
    measure:SetText(text)
    return math.ceil(measure:GetUnboundedStringWidth())
end

-- Prompts use {button, fallback, label} with optional disabled, reserve and order fields.
-- reserve is a longer alternative label that keeps a prompt's position as its text changes.
-- By default the grid fits up to four columns. Grouped footers start a new row for each control group.
function addon.CreatePromptFooter(parent, inset, divider, activate)
    local footer = CreateFrame("Frame", nil, parent)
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

    function footer:SetPrompts(prompts, parentWidth, columns, groupByControl)
        local width = math.max(1, (parentWidth or parent:GetWidth()) - 2 * inset)
        for i, prompt in ipairs(prompts) do
            local button = prompt[1]:match("[^-]+$") or prompt[1]
            prompt.position = prompt.order or orders[button] or 17
            prompt.index = i
        end
        table.sort(prompts, function(a, b)
            if a.position ~= b.position then return a.position < b.position end
            return a.index < b.index
        end)

        local glyphs, labelWidths = {}, {}
        local glyphWidth, widestLabel = minGlyphWidth, 0
        for i, prompt in ipairs(prompts) do
            glyphs[i] = PromptGlyph(prompt[1], prompt[2])
            glyphWidth = math.max(glyphWidth, Measure(measure, glyphs[i]))
            labelWidths[i] = Measure(measure, prompt[3])
            widestLabel = math.max(widestLabel, labelWidths[i])
            if prompt.reserve then widestLabel = math.max(widestLabel, Measure(measure, prompt.reserve)) end
        end
        local naturalWidth = glyphWidth + glyphGap + widestLabel
        local fittingColumns = math.floor((width + gap) / (naturalWidth + gap))
        local compactColumns = width >= 2 * (glyphWidth + glyphGap + compactLabelWidth) + gap and 2 or 1
        local columnCount = columns
            or math.min(maxEntries, math.max(1, #prompts), math.max(compactColumns, fittingColumns))
        local columnWidth = math.max(1, math.floor((width - (columnCount - 1) * gap) / columnCount))
        if not columns then columnWidth = math.min(columnWidth, naturalWidth) end
        glyphWidth = math.min(glyphWidth, math.max(1, columnWidth - glyphGap - 1))
        local labelOffset = glyphWidth + glyphGap
        local labelWidth = math.max(1, columnWidth - labelOffset)
        local left = (width - columnCount * columnWidth - (columnCount - 1) * gap) / 2
        measure:SetWidth(labelWidth)
        measure:SetWordWrap(true)

        local rows, row = {}
        for i, prompt in ipairs(prompts) do
            local slot = slots[i]
            if not slot then
                local button = activate and CreateFrame("Button", nil, footer)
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
                    local glow = button:CreateTexture(nil, "ARTWORK")
                    glow:SetTexture(labelGlowTexture)
                    glow:SetBlendMode("ADD")
                    glow:SetAlpha(0.75)
                    glow:SetPoint("LEFT", slot.label, "LEFT", -4, 0)
                    glow:Hide()
                    slot.glow = glow
                    button:SetScript("OnEnter", function()
                        slot.glow:SetShown(slot.key ~= nil)
                    end)
                    button:SetScript("OnLeave", function()
                        slot.glow:Hide()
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
            local alpha = prompt.disabled and 0.4 or 1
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
                slot.glow:SetSize(math.min(labelWidth, labelWidths[i]) + 8, labelHeight + 6)
            end
            local group = groupByControl and math.floor(prompt.position / 10)
            if not row or row.group ~= group or #row == columnCount then
                row = {group = group, height = minRowHeight}
                rows[#rows + 1] = row
            end
            row[#row + 1] = slot
            local height = math.max(labelHeight, slot.glyph:GetStringHeight())
            if prompt.reserve then
                measure:SetText(prompt.reserve)
                height = math.max(height, measure:GetStringHeight())
            end
            row.height = math.max(row.height, math.ceil(height) + 6)
        end
        for i = #prompts + 1, #slots do
            local slot = slots[i]
            slot.key = nil
            if slot.button then slot.button:Hide() end
            slot.glyph:Hide()
            slot.label:Hide()
        end

        local y = 0
        for _, line in ipairs(rows) do
            local middle = -y - line.height / 2
            for column, slot in ipairs(line) do
                local x = left + (column - 1) * (columnWidth + gap)
                if slot.button then
                    slot.button:ClearAllPoints()
                    slot.button:SetPoint("TOPLEFT", footer, "TOPLEFT", x, -y)
                    slot.button:SetSize(columnWidth, line.height)
                    slot.button:Show()
                end
                slot.glyph:ClearAllPoints()
                slot.glyph:SetPoint("LEFT", footer, "TOPLEFT", x, middle)
                slot.glyph:Show()
                slot.label:ClearAllPoints()
                slot.label:SetPoint("LEFT", footer, "TOPLEFT", x + labelOffset, middle)
                slot.label:Show()
            end
            y = y + line.height
        end
        if self:GetHeight() ~= math.max(1, y) then self:SetHeight(math.max(1, y)) end
        if activate then
            for i = 1, #prompts do
                local slot = slots[i]
                slot.glow:SetShown(slot.key ~= nil and slot.button:IsMouseOver())
            end
        end
        return y + bottomPadding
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
