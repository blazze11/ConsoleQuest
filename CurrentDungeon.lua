local _, addon = ...

-- Forever instance IDs, cross-checked with the installed dungeon journal.
-- These are instance map IDs, separate from Questie's area IDs.
local instanceAreas = {
    [389] = 2437, [43] = 718, [36] = 1581, [33] = 209, [48] = 719, [34] = 717,
    [90] = 721, [47] = 491, [129] = 722, [70] = 1337, [209] = 1176, [349] = 2100,
    [109] = 1477, [230] = 1584, [289] = 2057, [2999] = 16611, [2959] = 16544,
    [3001] = 16985, [2970] = "drowned", [3039] = 17780, [2998] = 16732,
    [3065] = 16919, [2994] = "alcaz", [2974] = 1216,
}
local sharedAreas = {[189] = 796, [229] = 1583, [429] = 2557, [329] = 2017}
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
        "Dragonspire Hall", "The Beast's Lair", "Spire Throne"},
    direMaulEast = {"Warpwood Quarter", "The Hidden Reach", "The Conservatory", "The Shrine of Eldretharr"},
    direMaulWest = {"Capital Gardens", "Court of the Highborne", "Prison of Immol'thar", "The Athenaeum"},
    direMaulNorth = {"Gordok Commons", "The Gordok Commons", "Halls of Destruction"},
    stratholmeLiving = {"King's Square", "Market Row", "Crusaders' Square", "Festival Lane",
        "The Scarlet Bastion", "The Hall of Lights", "The Hoard", "The Crimson Throne"},
    stratholmeUndead = {"Elders' Square", "The Gauntlet", "Slaughter Square", "The Slaughter House"},
}
local function NameKey(name)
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
            local id, name = instance[1], NameKey(instance[2])
            local family = sharedAreas[id]
            local wing = areas[wingMaps[id]]
            if family then
                -- Some markers name each wing separately, while Stratholme names the whole instance.
                for _, dungeon in ipairs(list) do
                    if dungeon.parent and dungeon.parent.id == family and NameKey(dungeon.name) == name then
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
                Add(wing or areas[instanceAreas[id]])
            end
        end
    end
    if #choices > 0 then return choices end
end

local function MatchesRoom(text, dungeon, family)
    local key = NameKey(text)
    if not key or key == "" then return end
    if key == NameKey(dungeon.name) then return true end
    if not family then return end
    for _, room in ipairs(wingRooms[dungeon.id] or {}) do
        if key == NameKey(room) then return true end
    end
    -- Blizzard supplies localized floor names as globals on Classic clients.
    local floors = {
        scarletGraveyard = "SCARLETMONASTERY1", scarletLibrary = "SCARLETMONASTERY2",
        scarletArmory = "SCARLETMONASTERY3", scarletCathedral = "SCARLETMONASTERY4",
        direMaulNorth = "DIREMAUL1", direMaulWest = "DIREMAUL2", direMaulEast = "DIREMAUL5",
        ubrs = "BLACKROCKSPIRE7",
    }
    local floor = floors[dungeon.id]
    return floor and key == NameKey(_G["DUNGEON_FLOOR_" .. floor])
end

function addon.GetCurrentDungeon()
    if not (IsInInstance and IsInInstance() and GetInstanceInfo) then return end
    local name, kind, _, _, _, _, _, instance = GetInstanceInfo()
    if kind ~= "party" and kind ~= "raid" then return end
    if issecretvalue and issecretvalue(instance) then return end
    local list, areas = addon.GetDungeonCatalogue()
    local direct = areas[instanceAreas[instance]]
    if direct then return direct, true end

    local family = sharedAreas[instance]
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local wing = map and areas[wingMaps[map]]
    if wing and wing.parent.id == family then return wing, true end
    local info = map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    local texts = {GetSubZoneText and GetSubZoneText() or "", GetMinimapZoneText and GetMinimapZoneText() or "",
        info and info.name or "", name or "", GetRealZoneText and GetRealZoneText() or ""}
    local candidates = {}
    for _, dungeon in ipairs(list) do
        if not family or dungeon.parent and dungeon.parent.id == family then
            candidates[#candidates + 1] = dungeon
        end
    end
    for _, text in ipairs(texts) do
        for _, dungeon in ipairs(candidates) do
            if MatchesRoom(text, dungeon, family) then return dungeon, true end
        end
    end
    local art = family and map and C_Map.GetMapArtLayerTextures and C_Map.GetMapArtLayerTextures(map, 1)
    for _, texture in ipairs(art or {}) do
        for _, range in ipairs(wingArt) do
            local dungeon = areas[range[3]]
            if type(texture) == "number" and texture >= range[1] and texture <= range[2]
                and dungeon and dungeon.parent.id == family then return dungeon, true end
        end
    end
    return family and candidates[1] or nil, false
end
