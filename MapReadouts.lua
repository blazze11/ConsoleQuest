local _, addon = ...
local readouts = {}
addon.MapReadouts = readouts

local modes = {
    playerMapCoords = {"Auto", "Always", "Off"},
    mapZoneText = {"Auto", "On", "Off"},
}

function readouts.Mode(key)
    local settings = QuestieControllerDetailsSettings
    local saved = type(settings) == "table" and settings[key]
    for i, value in ipairs(modes[key]) do
        if value == saved then return value, i end
    end
    if key == "mapZoneText" then return "On", 2 end
    return "Auto", 1
end

function readouts.Choice(label, key, group)
    local options = modes[key]
    local function selectMode(index)
        if InCombatLockdown() or not options[index] then return end
        if type(QuestieControllerDetailsSettings) ~= "table" then QuestieControllerDetailsSettings = {} end
        QuestieControllerDetailsSettings[key] = options[index]
    end
    return {label, group = group, action = "Next mode", modes = options, selectMode = selectMode,
        value = function() return readouts.Mode(key) end,
        adjust = function(direction)
            local _, index = readouts.Mode(key)
            selectMode((index - 1 + direction) % #options + 1)
        end}
end

local function VisibleText(region)
    if not (region and region.GetText and region:IsVisible()) then return end
    if region.GetEffectiveAlpha and region:GetEffectiveAlpha() == 0 then return end
    local text = region:GetText()
    if not (issecretvalue and issecretvalue(text)) and type(text) == "string" then return text end
end

local function QuestieTitle(frame)
    if not (frame and frame:IsVisible()) then return end
    local title = frame.TitleContainer and frame.TitleContainer.TitleText or frame.TitleText
    if title then return (VisibleText(title) or ""):find("Player:", 1, true) end
    -- Questie also supports older map borders with an unnamed title FontString.
    for i = 1, frame:GetNumRegions() do
        local region = select(i, frame:GetRegions())
        if region.GetText then return (VisibleText(region) or ""):find("Player:", 1, true) end
    end
end

function readouts.OtherPlayerCoords(map)
    local tom = TomTomWorldFrame and VisibleText(TomTomWorldFrame.Player)
    if tom and tom:find("%d") then return true end
    if addon.QuestieDisplayOptions.mapCoordinatesEnabled
        and (QuestieTitle(map.BorderFrame) or QuestieTitle(map.MiniBorderFrame)) then return true end
    for _, overlay in ipairs(map.overlayFrames or {}) do
        local text = overlay.PlayerCoords and VisibleText(overlay.PlayerCoords.Label)
        if text and text:find("%d") then return true end
    end
end

-- Only change opacity. A provider can still update or hide its own frame.
local function AlphaOverride()
    local current, previous
    return function(frame, keepHidden)
        if current and current ~= frame then
            if not keepHidden and current:GetAlpha() == 0 then current:SetAlpha(previous) end
            current, previous = nil, nil
        end
        if frame then
            local alpha = frame:GetAlpha()
            if alpha ~= 0 then
                current, previous = frame, alpha
                frame:SetAlpha(0)
            end
        end
    end
end

local muteCoords = AlphaOverride()
function readouts.SuppressOpenMap(enable)
    local view = enable and OpenMap and OpenMap.GetModule and OpenMap:GetModule("worldmap")
    local bar = view and view.CoordsBar and view.CoordsBar()
    muteCoords(bar and bar:IsShown() and bar or nil)
end

-- OpenMap uses the map's area-label provider in its mouse view. Its separate
-- pad view has an unnamed frame with two font strings for the place and fishing.
local muteArea, mutePad = AlphaOverride(), AlphaOverride()
local padLabel, checkedChildren
local function PadPlaceLabel(map)
    if padLabel then return padLabel end
    local count = map:GetNumChildren()
    if checkedChildren == count then return end
    checkedChildren = count
    for _, frame in ipairs({map:GetChildren()}) do
        local view = not frame:IsForbidden() and frame:GetNumRegions() == 2 and select(2, frame:GetPoint(1))
        if view and not view:IsForbidden() and view:GetParent() == map
            and select(2, view:GetPoint(1)) == map.ScrollContainer then
            local title, detail = frame:GetRegions()
            if title:IsObjectType("FontString") and detail:IsObjectType("FontString") then
                local point, parent, edge, x, y = title:GetPoint(1)
                local point2, parent2, edge2, x2, y2 = detail:GetPoint(1)
                if point == "TOP" and parent == frame and edge == "TOP" and x == 0 and y == -24
                    and point2 == "TOP" and parent2 == title and edge2 == "BOTTOM" and x2 == 0 and y2 == -4 then
                    padLabel = frame
                    return frame
                end
            end
        end
    end
end

function readouts.SuppressZoneHover(map, enabled)
    local pad = addon.GetOpenMapDisplay(OpenMapAPI) == "pad"
    local area
    if enabled and not pad then
        for provider in pairs(map.dataProviders or {}) do
            local label = type(provider) == "table" and provider.Label
            if label and label.SetLabel and label.EvaluateLabels then
                area = label
                break
            end
        end
    end
    -- OpenMap itself sets the native area's alpha to zero when it opens pad view.
    muteArea(area, pad)
    mutePad(enabled and pad and PadPlaceLabel(map) or nil)
end

local function Coordinate(header, role, path)
    local field = addon.CreateFrame("Frame", role, header)
    local icon = field:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(path)
    icon:SetSize(16, 16)
    icon:SetPoint("LEFT")
    addon.SnapJournalTexture(icon)
    local values = field:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    values:SetPoint("LEFT", icon, "RIGHT", 3, 0)
    values:SetWordWrap(false)
    -- Reserve both maximum coordinates so moving across 10 or 100 never shifts the strip.
    values:SetText("100.0, 100.0")
    field:SetSize(19 + math.ceil(values:GetStringWidth()), 16)
    field.values = values
    field:Hide()
    return field
end

local function Divider(header)
    local rule = header:CreateTexture(nil, "ARTWORK")
    rule:SetSize(1, 15)
    rule:SetTexture("Interface\\Buttons\\WHITE8X8")
    rule:SetVertexColor(0.65, 0.48, 0.26, 0.65)
    addon.SnapJournalTexture(rule)
    return rule
end

local function Place(region, header, x, y)
    region:ClearAllPoints()
    region:SetPoint("LEFT", header, "LEFT", x, y)
end

local function Layout(header, room, canvas)
    -- Stay on the map's own strata, above pins and below map tools.
    local level = math.min(canvas:GetFrameLevel() + 9000, 9900)
    if header:GetFrameLevel() ~= level then header:SetFrameLevel(level) end
    local title, summary = header.title, header.summary
    local player, cursor = header.player, header.cursor
    local name = title:IsShown() and math.ceil(title:GetStringWidth()) or 0
    local count = summary:IsShown() and math.ceil(summary:GetStringWidth()) or 0
    local p = player:IsShown() and player:GetWidth() or 0
    local c = cursor:IsShown() and cursor:GetWidth() or 0
    if header.room == room and header.nameWidth == name and header.countWidth == count
        and header.playerWidth == p and header.cursorWidth == c then return header.layoutScale end
    header.room, header.nameWidth, header.countWidth = room, name, count
    header.playerWidth, header.cursorWidth = p, c

    local gap, padding = 21, 12
    local zone = name + (count > 0 and gap + count or 0)
    local coords = p + c + (p > 0 and c > 0 and 8 or 0)
    local both = zone > 0 and coords > 0
    local width = zone + coords + (both and gap or 0) + padding * 2
    local wrap = both and width > room
    if wrap then width = math.max(zone, coords) + padding * 2 end
    local height = wrap and 54 or 34
    local scale = math.min(1, room / width)
    header:SetSize(width, height)
    header:SetScale(scale)
    header.layoutScale = scale
    header.headerDepth = 8 + height * scale

    local left, top = wrap and (width - zone) / 2 or padding, wrap and 9 or 0
    Place(title, header, left, top)
    header.countRule:SetShown(count > 0)
    if count > 0 then
        Place(header.countRule, header, left + name + 10, top)
        Place(summary, header, left + name + gap, top)
    end
    header.coordinateRule:SetShown(both and not wrap)
    if both and not wrap then Place(header.coordinateRule, header, padding + zone + 10, 0) end
    local x = wrap and (width - coords) / 2 or padding + (both and zone + gap or 0)
    local y = wrap and -10 or 0
    if p > 0 then Place(player, header, x, y) end
    if c > 0 then Place(cursor, header, x + (p > 0 and p + 8 or 0), y) end
    return scale
end

function readouts.CreateBanner(map, reticle)
    local header = addon.CreateFrame("Frame", "MapZoneBanner", map, "BackdropTemplate")
    header:Hide()
    addon.StyleQuestPanel(header, 18)
    header.title = header:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    header.title:SetTextColor(unpack(addon.JournalColors.heading))
    header.title:SetWordWrap(false)
    header.summary = header:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    header.summary:SetWordWrap(false)
    header.countRule, header.coordinateRule = Divider(header), Divider(header)
    header.player = Coordinate(header, "MapPlayerCoordinates", "Interface\\Minimap\\MinimapArrow")
    header.cursor = Coordinate(header, "MapCursorCoordinates", reticle)
    header.Layout = Layout
    header:SetScript("OnHide", function() readouts.SuppressZoneHover(map, false) end)
    return header
end
