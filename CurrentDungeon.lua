local _, addon = ...

-- Forever instance IDs, cross-checked with the installed dungeon journal.
-- These are instance map IDs, separate from Questie's area IDs.
local areaByInstanceID = {
    [389] = 2437, [43] = 718, [36] = 1581, [33] = 209, [48] = 719, [34] = 717,
    [90] = 721, [47] = 491, [129] = 722, [70] = 1337, [209] = 1176, [349] = 2100,
    [109] = 1477, [230] = 1584, [289] = 2057, [2999] = 16611, [2959] = 16544,
    [3001] = 16985, [2970] = "drowned", [3039] = 17780, [2998] = 16732,
    [3065] = 16919, [2994] = "alcaz", [2974] = 1216,
}
local spireInstanceID = 229
local sharedAreaByInstanceID = {[189] = 796, [spireInstanceID] = 1583, [429] = 2557, [329] = 2017}
local confirmedSpireWing, spireVisitRun, pendingLowerSpire
local lowerSpireConfirmSeconds = 6
local wingMaps = {[302] = "scarletGraveyard", [303] = "scarletLibrary",
    [304] = "scarletArmory", [305] = "scarletCathedral"}
-- First map tile IDs from the Forever dungeon maps. Shared Stratholme art
-- cannot distinguish the two sides, so its current room is used instead.
local wingArt = {
    {447662, 447733, "lbrs"}, {447734, 447745, "ubrs"},
    {449508, 449519, "direMaulNorth"}, {449520, 449555, "direMaulWest"},
    {449556, 449579, "direMaulEast"},
    {449760, 449771, "scarletGraveyard"}, {449772, 449783, "scarletLibrary"},
    {449784, 449795, "scarletArmory"}, {449796, 449807, "scarletCathedral"},
    {5333983, 5333994, "scarletGraveyard"}, {5333996, 5334007, "scarletLibrary"},
    {5334009, 5334020, "scarletArmory"}, {5334037, 5334053, "scarletCathedral"},
}
local wingRooms = {
    scarletGraveyard = {"Chamber of Atonement", "Forlorn Cloister", "Honor's Tomb", "Graveyard"},
    scarletLibrary = {"Huntsman's Cloister", "Gallery of Treasures", "Athenaeum", "Library"},
    scarletArmory = {"Training Grounds", "Footman's Armory", "Crusader's Armory", "Hall of Champions", "Armory"},
    scarletCathedral = {"Chapel Gardens", "Crusader's Chapel", "Cathedral"},
    lbrs = {"Hordemar City", "Tazz'Alaor", "Skitterweb Tunnels", "Mok'Doom", "The Storehouse",
        "Halycon's Lair", "Chamber of Battle", "The Burning Shrine"},
    ubrs = {"Hall of Binding", "The Rookery", "Hall of Blackhand", "Blackrock Stadium",
        "Dragonspire Hall", "The Beast's Lair", "Spire Throne", "The Furnace",
        "Der Schmelzofen", "El Horno", "La Fournaise", "Fornace Ardente", "용광로", "A Fornalha", "Горн", "熔炉", "熔爐"},
    direMaulEast = {"Warpwood Quarter", "The Hidden Reach", "The Conservatory", "The Shrine of Eldretharr"},
    -- The Athenaeum serves both North and West. Its name alone cannot identify the wing.
    direMaulWest = {"Capital Gardens", "Court of the Highborne", "Prison of Immol'thar"},
    direMaulNorth = {"Gordok Commons", "The Gordok Commons", "Halls of Destruction"},
    stratholmeLiving = {"King's Square", "Market Row", "Crusaders' Square", "Festival Lane",
        "The Scarlet Bastion", "The Hall of Lights", "The Hoard", "The Crimson Throne"},
    stratholmeUndead = {"Elders' Square", "The Gauntlet", "Slaughter Square", "The Slaughter House"},
}
local function NormalizeDungeonName(name)
    if type(name) ~= "string" or (issecretvalue and issecretvalue(name)) then return end
    return name:lower():gsub("’", "'"):gsub("^the%s+", ""):gsub("[%s%p]", "")
end

function addon.GetDungeonEntranceChoices(instances)
    local list, areas = addon.GetDungeonCatalogue()
    local choices, seen = {}, {}
    local function Add(dungeon)
        if dungeon and not seen[dungeon.id] then
            seen[dungeon.id] = true
            choices[#choices + 1] = dungeon
        end
    end
    for _, instance in ipairs(instances) do
        if not instance[3] then
            local id, name = instance[1], NormalizeDungeonName(instance[2])
            local family = sharedAreaByInstanceID[id]
            local wing = areas[wingMaps[id]]
            if family then
                -- Some markers name each wing separately, while Stratholme names the whole instance.
                for _, dungeon in ipairs(list) do
                    if dungeon.parent and dungeon.parent.id == family and NormalizeDungeonName(dungeon.name) == name then
                        wing = dungeon
                        break
                    end
                end
            end
            if family and not wing then
                for _, dungeon in ipairs(list) do
                    if dungeon.parent and dungeon.parent.id == family then Add(dungeon) end
                end
            else
                Add(wing or areas[areaByInstanceID[id]])
            end
        end
    end
    if #choices > 0 then return choices end
end

local function MatchesRoom(text, dungeon, family)
    local key = NormalizeDungeonName(text)
    if not key or key == "" then return end
    if key == NormalizeDungeonName(dungeon.name) then return true end
    if not family then return end
    for _, room in ipairs(wingRooms[dungeon.id] or {}) do
        if key == NormalizeDungeonName(room) then return true end
    end
    -- Blizzard supplies localized floor names as globals on Classic clients.
    local floors = {
        scarletGraveyard = "SCARLETMONASTERY1", scarletLibrary = "SCARLETMONASTERY2",
        scarletArmory = "SCARLETMONASTERY3", scarletCathedral = "SCARLETMONASTERY4",
        direMaulNorth = "DIREMAUL1", direMaulWest = "DIREMAUL2", direMaulEast = "DIREMAUL5",
        ubrs = "BLACKROCKSPIRE7",
    }
    local floor = floors[dungeon.id]
    return floor and key == NormalizeDungeonName(_G["DUNGEON_FLOOR_" .. floor])
end

local function FindDungeonByRoom(texts, candidates, family)
    for _, text in ipairs(texts) do
        for _, dungeon in ipairs(candidates) do
            if MatchesRoom(text, dungeon, family) then return dungeon end
        end
    end
end

local function ReadCurrentDungeon()
    if not (IsInInstance and IsInInstance() and GetInstanceInfo) then return end
    local name, kind, difficulty, _, _, _, _, instance = GetInstanceInfo()
    if kind ~= "party" and kind ~= "raid" then return end
    if issecretvalue and issecretvalue(instance) then return end
    local list, areas = addon.GetDungeonCatalogue()
    if instance == spireInstanceID then
        local view = addon.GetResumableDungeonRun(sharedAreaByInstanceID[instance], difficulty, GetServerTime())
        if spireVisitRun ~= view then
            confirmedSpireWing, pendingLowerSpire, spireVisitRun = nil, nil, view
        end
        local wing = view and areas[view.encounterWing]
        if wing then return wing, true, instance, true end
    end
    local direct = areas[areaByInstanceID[instance]]
    if direct then return direct, true, instance end

    local family = sharedAreaByInstanceID[instance]
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local wing = map and areas[wingMaps[map]]
    if wing and wing.parent.id == family then return wing, true, instance end
    local info = map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    local texts = {GetSubZoneText and GetSubZoneText() or "", GetMinimapZoneText and GetMinimapZoneText() or "",
        info and info.name or "", name or "", GetRealZoneText and GetRealZoneText() or ""}
    local candidates = {}
    for _, dungeon in ipairs(list) do
        if not family or dungeon.parent and dungeon.parent.id == family then
            candidates[#candidates + 1] = dungeon
        end
    end
    local room = FindDungeonByRoom(texts, candidates, family)
    local contradictsUpper = instance == spireInstanceID and confirmedSpireWing
        and confirmedSpireWing.id == "ubrs" and room and room.id == "lbrs"
    if room and not contradictsUpper then return room, true, instance end
    local art = family and map and C_Map.GetMapArtLayerTextures and C_Map.GetMapArtLayerTextures(map, 1)
    for _, texture in ipairs(art or {}) do
        for _, range in ipairs(wingArt) do
            local dungeon = areas[range[3]]
            if type(texture) == "number" and texture >= range[1] and texture <= range[2]
                and dungeon and dungeon.parent.id == family and (not contradictsUpper or dungeon.id == "ubrs") then
                return dungeon, true, instance
            end
        end
    end
    if room then return room, true, instance end
    return family and candidates[1] or nil, false, instance
end

local function RefreshSpireTrackers()
    addon.RefreshDungeonRunLocation()
    addon.QueueDungeonTracking()
end

local function RecheckLowerSpire()
    if pendingLowerSpire then return end
    -- The upper bridge briefly reports the lower wing. Recheck even if the player stops there.
    local check = {}
    pendingLowerSpire = check
    C_Timer.After(lowerSpireConfirmSeconds, function()
        if pendingLowerSpire ~= check then return end
        pendingLowerSpire = nil
        local wing, exact, instance = ReadCurrentDungeon()
        if instance == spireInstanceID and exact and wing.id == "lbrs" then
            confirmedSpireWing = wing
            RefreshSpireTrackers()
        end
    end)
end

function addon.GetCurrentDungeon()
    local dungeon, exact, instance, bossConfirmed = ReadCurrentDungeon()
    if instance ~= spireInstanceID then
        confirmedSpireWing, spireVisitRun, pendingLowerSpire = nil, nil, nil
    elseif bossConfirmed then
        return dungeon, true
    elseif not exact then
        pendingLowerSpire = nil
        if confirmedSpireWing then return confirmedSpireWing, true end
        local members = GetNumGroupMembers and GetNumGroupMembers()
        if type(members) == "number" and not (issecretvalue and issecretvalue(members)) and members > 5 then
            local _, areas = addon.GetDungeonCatalogue()
            if areas.ubrs then return areas.ubrs, true end
        end
    elseif dungeon.id == "lbrs" and confirmedSpireWing and confirmedSpireWing.id == "ubrs" then
        RecheckLowerSpire()
        return confirmedSpireWing, true
    else
        confirmedSpireWing, pendingLowerSpire = dungeon, nil
    end
    return dungeon, exact
end

function addon.ConfirmSpireEncounter(wing, view)
    if (wing.id ~= "ubrs" and wing.id ~= "lbrs") or view.encounterWing == wing.id then return end
    local instance = select(8, GetInstanceInfo())
    if (issecretvalue and issecretvalue(instance)) or instance ~= spireInstanceID then return end
    view.encounterWing = wing.id
    pendingLowerSpire = nil
    RefreshSpireTrackers()
    return true
end

local rosterEvents = addon.CreateFrame("Frame", "BlackrockSpireRosterEvents")
rosterEvents:RegisterEvent("GROUP_ROSTER_UPDATE")
rosterEvents:SetScript("OnEvent", function()
    if confirmedSpireWing then return end
    local _, exact, instance = ReadCurrentDungeon()
    if instance == spireInstanceID and not exact then RefreshSpireTrackers() end
end)

local dungeonCategoryID = 2
local groupActivityAliases = {
    [717] = {"Stormwind Stockade", "Stormwind Stockades", "Stockades"},
    [1477] = {"Sunken Temple"},
    stratholmeLiving = {"Stratholme: Live", "Stratholme: Scarlet"},
    direMaulEast = {"Dire Maul: Warpwood Quarter"},
    direMaulWest = {"Dire Maul: Capital Gardens"},
    direMaulNorth = {"Dire Maul: Gordok Commons", "Dire Maul: Tribute"},
}

local function FindDungeonActivity(dungeon)
    local name = NormalizeDungeonName(dungeon.name)
    local aliases = {}
    for _, alias in ipairs(groupActivityAliases[dungeon.id] or {}) do
        aliases[NormalizeDungeonName(alias)] = true
    end
    local aliasMatch, mapMatch
    for _, id in ipairs(C_LFGList.GetAvailableActivities(dungeonCategoryID) or {}) do
        local info = C_LFGList.GetActivityInfoTable(id)
        if info and info.categoryID == dungeonCategoryID then
            local full, short = NormalizeDungeonName(info.fullName), NormalizeDungeonName(info.shortName)
            if name and (full == name or short == name) then return id end
            if not aliasMatch and (aliases[full] or aliases[short]) then aliasMatch = id end
            -- Only match by instance map for dungeons that don't share a map with another wing.
            if not mapMatch and areaByInstanceID[info.mapID] == dungeon.id then mapMatch = id end
        end
    end
    return aliasMatch or mapMatch
end

if addon.isForever then
    function addon.OpenDungeonGroupBrowser(dungeon)
        if InCombatLockdown() then return false end
        if C_LFGInfo and C_LFGInfo.CanPlayerUsePremadeGroup then
            local allowed, reason = C_LFGInfo.CanPlayerUsePremadeGroup()
            if not allowed then
                return false, reason and reason ~= "" and reason or "The Group Browser is unavailable."
            end
        end
        if not LFGVanilla_ShowFrame and GroupFinderVanillaStyle_LoadUI then
            pcall(GroupFinderVanillaStyle_LoadUI)
        end
        if not (LFGBrowseFrame and LFGBrowseFrame:IsVisible()) then
            local opened = LFGVanilla_ShowFrame and pcall(LFGVanilla_ShowFrame, LFGPARENT_BROWSING_TAB_INDEX)
            if not (opened and LFGBrowseFrame and LFGBrowseFrame:IsVisible()) then
                return false, "Couldn't open the Group Browser."
            end
        end
        local browser = LFGBrowseFrame
        if browser.searching then
            return true, "The Group Browser is already searching. Try again when it finishes."
        end
        if browser.CategoryDropdown and browser.ActivityDropdown and browser.SetSelectedSearchActivities
            and C_LFGList and C_LFGList.GetAvailableActivities and C_LFGList.GetActivityInfoTable and C_LFGList.Search then
            local found, activity = pcall(FindDungeonActivity, dungeon)
            if found and activity then
                -- Forever's selector sets both dropdowns and starts the search itself.
                -- Refresh then uses the same activity, including the selected wing.
                local ok = pcall(browser.SetSelectedSearchActivities, browser, {activity})
                if ok and browser.searching then return true, "Searching for groups for " .. dungeon.name .. "." end
            elseif found then
                return true, "The Group Browser has no matching activity for " .. dungeon.name .. "."
            end
        end
        return true, "Select " .. dungeon.name .. " in the Group Browser to search for it."
    end
end
