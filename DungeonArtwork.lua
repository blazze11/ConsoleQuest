local _, addon = ...

-- Map.LoadingScreenID and LoadingScreens file IDs from Forever 1.60.1.71037.
-- Wings inherit the loading screen for their shared instance.
local classicLoadingScreens = {
    [209] = 131869,  -- Shadowfang Keep
    [491] = 131865,  -- Razorfen Kraul
    [717] = 131870,  -- The Stockade
    [718] = 131882,  -- Wailing Caverns
    [719] = 131823,  -- Blackfathom Deeps
    [721] = 131841,  -- Gnomeregan
    [722] = 131864,  -- Razorfen Downs
    [796] = 131852,  -- Scarlet Monastery
    [1176] = 131885, -- Zul'Farrak
    [1337] = 131876, -- Uldaman
    [1477] = 131872, -- The Temple of Atal'Hakkar
    [1581] = 131833, -- The Deadmines
    [1583] = 131825, -- Blackrock Spire
    [1584] = 131824, -- Blackrock Depths
    [2017] = 131871, -- Stratholme
    [2057] = 131868, -- Scholomance
    [2100] = 131850, -- Maraudon
    [2437] = 131862, -- Ragefire Chasm
    [2557] = 131835, -- Dire Maul
}

local foreverLoadingScreens = {
    [1216] = 7963784,  -- Blackmaw Hold
    [16544] = 7963775, -- City of Dalaran
    [16611] = 7963782, -- Ruins of Lordaeron
    [16732] = 7963777, -- Excavation Site: Wetlands
    [16919] = 7963781, -- The Hall of Thanes
    [16985] = 7963783, -- Shaper's Terrace
    [17780] = 7963780, -- Krol'dok Stronghold
    alcaz = 7963734,   -- Alcaz Prison
    drowned = 7963741, -- The Drowned City
}

function addon.CreateDungeonArtwork(parent, width, height)
    local frame = addon.CreateFrame("Frame", "DungeonArtwork", parent)
    frame:SetSize(width, height)
    local border = frame:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints()
    border:SetColorTexture(0.57, 0.40, 0.24, 0.82)
    local image = frame:CreateTexture(nil, "ARTWORK")
    image:SetPoint("TOPLEFT", 1, -1)
    image:SetPoint("BOTTOMRIGHT", -1, 1)
    frame.image = image
    frame:Hide()
    return frame
end

local function FindDungeonArtwork(dungeon)
    if not dungeon then return end
    local area = (dungeon.parent or dungeon).id
    local classic = classicLoadingScreens[area]
    return classic or foreverLoadingScreens[area], classic ~= nil
end

function addon.HasDungeonArtwork(dungeon)
    return FindDungeonArtwork(dungeon) ~= nil
end

function addon.SetDungeonArtwork(frame, dungeon)
    local file, classic = FindDungeonArtwork(dungeon)
    local image = frame.image
    if not file then
        image:SetTexture(nil)
        frame:Hide()
        return false
    end
    if image:GetTexture() ~= file then image:SetTexture(file, "CLAMP", "CLAMP", "TRILINEAR") end
    local loaded = image:GetTexture()
    if not loaded or loaded == 0 or loaded == "" then
        frame:Hide()
        return false
    end

    -- Crop out the frame and logo on classic art and the letterbox on Forever art.
    local sourceAspect = classic and 1 or 2992 / 1684
    local left, right = 0.02, 0.98
    local top, bottom = classic and 0.24 or 0.16, classic and 0.80 or 0.84
    local aspect = (frame:GetWidth() - 2) / (frame:GetHeight() - 2)
    local cropWidth = (bottom - top) * aspect / sourceAspect
    if cropWidth < right - left then
        left, right = (1 - cropWidth) / 2, (1 + cropWidth) / 2
    else
        local cropHeight = (right - left) * sourceAspect / aspect
        local middle = (top + bottom) / 2
        top, bottom = middle - cropHeight / 2, middle + cropHeight / 2
    end
    image:SetTexCoord(left, right, top, bottom)
    frame:Show()
    return true
end
