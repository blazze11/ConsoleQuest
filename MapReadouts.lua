local _, addon = ...
local readouts = {}
addon.MapReadouts = readouts

local modes = {
    playerMapCoords = {"Auto", "Always", "Off"},
    mapZoneText = {"Auto", "On", "Off"},
    mapLegendBackground = {"On", "Off"},
}

function readouts.Mode(key)
    local settings = QuestieControllerDetailsSettings
    local saved = type(settings) == "table" and settings[key]
    for i, value in ipairs(modes[key]) do
        if value == saved then return value, i end
    end
    if key == "mapZoneText" then return "On", 2 end
    return modes[key][1], 1
end

function readouts.Choice(label, key, group)
    local options = modes[key]
    local function selectMode(index)
        if InCombatLockdown() or not options[index] then return end
        if type(QuestieControllerDetailsSettings) ~= "table" then QuestieControllerDetailsSettings = {} end
        QuestieControllerDetailsSettings[key] = options[index]
    end
    return {label, group = group, icon = "tools", action = "Next mode", modes = options, selectMode = selectMode,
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
    if Questie and Questie.db and Questie.db.profile and Questie.db.profile.mapCoordinatesEnabled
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
