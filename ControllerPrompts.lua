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

-- Keep the two columns aligned across journal panels. Skip unused rows,
-- and pair A with B when there are no other face buttons.
local journalGrid = {
    {"DIRPADVERTICAL", "DIRPADHORIZONTAL", minHeight = combinedDpadSize + 6},
    {"PADLSHOULDER", "PADRSHOULDER"},
    {"PADLTRIGGER", "PADRTRIGGER"},
    {"PAD1", "PAD3"},
    {"PAD4", "PAD2"},
    contentInset = 23, -- Balance the visible icons and labels without moving the click targets.
}
local menuGrid = {journalGrid[1], journalGrid[2], journalGrid[3], {"PAD1", "PAD2"}}
local mapGrid = {
    {"PADLSTICKAXIS", "PADRSTICKAXIS", "PADLSTICK", "PADRSTICK"},
    {"PADLSHOULDER", "PADRSHOULDER", "PADLTRIGGER", "PADRTRIGGER"},
    {"PAD1", "PAD3", "PAD4", "PAD2"},
    maxColumnWidth = 178, -- Keep the four columns together on wide maps.
}
local directionSlots = {
    PADDUP = "DIRPADVERTICAL", PADDDOWN = "DIRPADVERTICAL",
    PADDLEFT = "DIRPADHORIZONTAL", PADDRIGHT = "DIRPADHORIZONTAL",
}
local gap, minRowHeight, bottomPadding = 15, 26, 7
local glyphWidth, glyphGap = 2 * glyphSize, 5

local function ReservedHeight(measure, reserve)
    if not reserve then return 0 end
    if type(reserve) == "string" then
        measure:SetText(reserve)
        return measure:GetStringHeight()
    end
    local largest = 0
    for _, label in ipairs(reserve) do
        measure:SetText(label)
        largest = math.max(largest, measure:GetStringHeight())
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
    -- Remapped map shortcuts can contain several glyphs or a long text fallback.
    slot.glyph:SetWordWrap(not button)
    if not button and slot.glyph.SetNonSpaceWrap then slot.glyph:SetNonSpaceWrap(true) end
    slot.glyph:SetJustifyH("CENTER")
    slot.label:SetWordWrap(true)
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

local function PreparePrompt(slots, key, prompt, footer, activate)
    local slot = slots[key]
    if not slot then
        slot = CreatePromptSlot(footer, activate)
        slots[key] = slot
    end
    slot.glyph:SetText(PromptGlyph(prompt[1], prompt[2]))
    slot.label:SetText(prompt[3])
    return slot
end

local function ShowPrompt(slot, prompt, footer, x, y, width, height, labelOffset, contentInset)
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
    local alpha = prompt.disabled and 0.4 or 1
    local center = -y - height / 2
    slot.glyph:ClearAllPoints()
    slot.glyph:SetPoint("LEFT", footer, "TOPLEFT", x, center)
    slot.glyph:SetAlpha(alpha)
    slot.glyph:Show()
    slot.label:ClearAllPoints()
    slot.label:SetPoint("LEFT", footer, "TOPLEFT", x + labelOffset, center)
    slot.label:SetAlpha(alpha)
    slot.label:Show()
end

-- While browsing the map, center just the available shortcuts in the same
-- order as the pan grid. Wrap between complete shortcuts on narrow maps.
local function LayoutMapShortcuts(footer, slots, cells, width)
    local lines, line = {}
    for _, row in ipairs(mapGrid) do
        for _, key in ipairs(row) do
            local prompt = cells[key]
            if prompt and not prompt.hidden then
                local slot = PreparePrompt(slots, key, prompt, footer)
                local icon = math.min(math.max(glyphSize, math.ceil(slot.glyph:GetUnboundedStringWidth())), width / 2)
                local offset = icon + glyphGap
                local label = math.min(math.ceil(slot.label:GetUnboundedStringWidth()) + 1, math.max(1, width - offset))
                slot.glyph:SetWidth(icon)
                slot.label:SetWidth(label)
                local size = offset + label
                if not line or line.width + gap + size > width then
                    line = {width = 0, height = minRowHeight}
                    lines[#lines + 1] = line
                end
                line[#line + 1] = {slot = slot, prompt = prompt, width = size, offset = offset}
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
            ShowPrompt(item.slot, item.prompt, footer, x, y, item.width, row.height, item.offset)
            x = x + item.width + gap
        end
        y = y + row.height
    end
    return y
end

-- Prompts are {button, fallback, label}. Disabled controls stay dimmed, hidden
-- controls reserve their label height, and reserve can list alternate labels.
local function CreatePromptFooter(parent, grid, inset, divider, activate)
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
    measure:SetWordWrap(true)
    measure:Hide()

    function footer:SetPrompts(prompts, mapWidth, layout)
        local parentWidth = grid == mapGrid and mapWidth or addon.QuestPanelWidth
        local width = math.max(1, parentWidth - 2 * inset)
        local cells = {}
        for _, prompt in ipairs(prompts) do
            local key = prompt.slot or directionSlots[prompt[1]] or prompt[1]
            cells[key] = prompt
        end
        local rows = grid
        if grid == journalGrid and (not cells.PAD3 or cells.PAD3.hidden) and (not cells.PAD4 or cells.PAD4.hidden) then
            rows = menuGrid
            cells.PAD3, cells.PAD4 = nil, nil
        end
        local compact = grid == mapGrid and layout == "compact"
        for key, slot in pairs(slots) do
            if not cells[key] or (compact and cells[key].hidden) then HidePrompt(slot) end
        end
        if compact then
            local height = LayoutMapShortcuts(self, slots, cells, width)
            self:SetHeight(math.max(1, height))
            return height + bottomPadding
        end

        local columns = #grid[1]
        local columnWidth = math.max(1, math.floor((width - (columns - 1) * gap) / columns))
        if grid.maxColumnWidth then columnWidth = math.min(columnWidth, grid.maxColumnWidth) end
        local left = (width - columns * columnWidth - (columns - 1) * gap) / 2
        local iconWidth = math.min(glyphWidth, math.max(1, columnWidth - glyphGap - 1))
        local labelOffset = iconWidth + glyphGap
        local labelWidth = math.max(1, columnWidth - labelOffset - (grid.contentInset or 0))
        measure:SetWidth(labelWidth)

        local y = 0
        for _, row in ipairs(rows) do
            local height = row.minHeight or minRowHeight
            local occupied = grid == mapGrid
            for _, key in ipairs(row) do
                local prompt = cells[key]
                if prompt then
                    local slot = PreparePrompt(slots, key, prompt, footer, activate)
                    slot.glyph:SetWidth(iconWidth)
                    slot.label:SetWidth(labelWidth)
                    local textHeight = math.max(slot.label:GetStringHeight(), slot.glyph:GetStringHeight(),
                        ReservedHeight(measure, prompt.reserve))
                    height = math.max(height, math.ceil(textHeight) + 6)
                    if prompt.hidden then HidePrompt(slot) else occupied = true end
                end
            end
            for column, key in ipairs(row) do
                local prompt = cells[key]
                if prompt and not prompt.hidden then
                    local x = left + (column - 1) * (columnWidth + gap)
                    ShowPrompt(slots[key], prompt, self, x, y, columnWidth, height, labelOffset, grid.contentInset)
                end
            end
            if occupied then y = y + height end
        end
        if self:GetHeight() ~= math.max(1, y) then self:SetHeight(math.max(1, y)) end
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

function addon.CreateJournalFooter(parent, divider)
    addon.EnableJournalBack(parent)
    return CreatePromptFooter(parent, journalGrid, 17, divider, ActivateJournalPrompt)
end

function addon.CreateMapFooter(parent)
    return CreatePromptFooter(parent, mapGrid, 14)
end
