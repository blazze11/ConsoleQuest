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
    return "Auto", 1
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

-- Leave OpenMap's own show/hide state and saved options intact. Release our
-- temporary alpha override when the map closes or the footer yields to combat.
local suppressed, previousAlpha
function readouts.SuppressOpenMap(enable)
    local view = enable and OpenMap and OpenMap.GetModule and OpenMap:GetModule("worldmap")
    local bar = view and view.CoordsBar and view.CoordsBar()
    if suppressed and suppressed ~= bar then
        if suppressed:GetAlpha() == 0 then suppressed:SetAlpha(previousAlpha) end
        suppressed, previousAlpha = nil, nil
    end
    if bar and bar:IsShown() and bar:GetAlpha() ~= 0 then
        suppressed, previousAlpha = bar, bar:GetAlpha()
        bar:SetAlpha(0)
    end
end
