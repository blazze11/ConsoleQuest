local _, addon = ...
local index = {}
addon.MapPanIndex = index

-- OpenMap moves the world art under the reticle. Index anchors in that art's
-- normalized coordinates so panning, zooming and resizing don't move any entries.
local cellsPerAxis = 256
local floor, max, min = math.floor, math.max, math.min
local active, hooked

function index.Reset()
    active = nil
end

local function Remove(icon)
    local cell = active.locations[icon]
    if cell then
        cell[icon] = nil
        active.locations[icon] = nil
    end
end

local function Place(icon, questie, u, v)
    local cell = active.unmapped
    if u and v and u >= 0 and u <= 1 and v >= 0 and v <= 1 then
        local x, y = floor(u * cellsPerAxis), floor(v * cellsPerAxis)
        local column = active.columns[x]
        if not column then
            column = {}
            active.columns[x] = column
        end
        cell = column[y]
        if not cell then
            cell = {}
            column[y] = cell
        end
    end
    if active.locations[icon] ~= cell then
        Remove(icon)
        active.locations[icon] = cell
        cell[icon] = questie
    end
end

local function IsPlaced(icon)
    if not active.placed then return false end
    local layer = rawget(active.placed, icon)
    return not (issecretvalue and issecretvalue(layer)) and layer
end

local function PlaceQuestie(icon, data)
    if (issecretvalue and issecretvalue(data)) or type(data) ~= "table"
        or (issecrettable and issecrettable(data)) then return Place(icon, true) end
    -- Use the actual projection when placed. Include unplaced registrations too.
    -- They can enter the viewport without another add, especially on the pad map.
    local stitch = active.stitch
    if IsPlaced(icon) and data.layerX and data.layerY then
        local l, r, t, b = stitch.Rect(active.mapID)
        if l then return Place(icon, true, l + data.layerX * (r - l), t + data.layerY * (b - t)) end
    end
    if data.uiMapID and data.mapX and data.mapY then
        local l, r, t, b = stitch.Rect(data.uiMapID)
        if l then return Place(icon, true, l + data.mapX * (r - l), t + data.mapY * (b - t)) end
    end
    if stitch.FromYards and data.instanceID and data.x and data.y then
        return Place(icon, true, stitch.FromYards(data.instanceID, data.y, data.x))
    end
    Place(icon, true)
end

local function UpdateRegistration(icon)
    local data = rawget(active.registered, icon)
    if not (issecretvalue and issecretvalue(data)) and data == nil then return Remove(icon) end
    PlaceQuestie(icon, data)
end

local function OnRegister(_, _, icon)
    -- Broken registration data must neither escape this hook into Questie
    -- nor leave a recycled button indexed at its previous position.
    if active and not pcall(UpdateRegistration, icon) then index.Reset() end
end

local function OnMove(_, pin)
    if active and pin then Place(pin, false, pin.u, pin.v) end
end

local function Watch(pins, stitch)
    if hooked then return end
    -- If a hook is denied, never reuse a partial subscription or install
    -- duplicate hooks on the next pan. The caller can still scan live pins.
    hooked = false
    hooksecurefunc(pins, "AddWorldMapIconMap", OnRegister)
    hooksecurefunc(pins, "AddWorldMapIconWorld", OnRegister)
    hooksecurefunc(pins, "RemoveWorldMapIcon", function(_, _, icon)
        if active then Remove(icon) end
    end)
    hooksecurefunc(pins, "RemoveAllWorldMapIcons", index.Reset)
    if pins.SetWorldMapZoneTransform then
        hooksecurefunc(pins, "SetWorldMapZoneTransform", function(_, destination)
            -- HBD reprojects these in a single next-frame callback. Invalidate once
            -- after that callback, even when OpenMap supplies every zone at once.
            if active and active.mapID == destination and not active.pending then
                local previous = active
                previous.pending = true
                C_Timer.After(0, function()
                    if active == previous then index.Reset() end
                end)
            end
        end)
    end
    hooksecurefunc(stitch, "AddPin", function(set)
        if active then OnMove(set, set.pins[#set.pins]) end
    end)
    hooksecurefunc(stitch, "MovePin", OnMove)
    hooksecurefunc(stitch, "RemovePin", function(_, pin)
        if active then Remove(pin) end
    end)
    -- ClearPinSet hides and pools the buttons. Reuse goes through AddPin.
    hooked = true
end

local function Build(pins, stitch, mapID, pad)
    if type(pins.AddWorldMapIconMap) ~= "function" or type(pins.AddWorldMapIconWorld) ~= "function"
        or type(pins.RemoveWorldMapIcon) ~= "function" or type(pins.RemoveAllWorldMapIcons) ~= "function" then return end
    local registrations, registered = pins.EnumerateRegisteredWorldMapIcons()
    local placements, placed = pins.EnumerateWorldMapIcons()
    if type(registrations) ~= "function" or type(placements) ~= "function" then return end
    if issecretvalue and (issecretvalue(registered) or issecretvalue(placed)) then return end
    if type(registered) ~= "table" or type(placed) ~= "table" then return end
    if issecrettable and (issecrettable(registered) or issecrettable(placed)) then return end
    -- Check coverage only at build time. An incomplete registration table
    -- would otherwise omit real, visible buttons from every later search.
    for icon in pairs(placed) do
        local data = rawget(registered, icon)
        if (issecretvalue and issecretvalue(data)) or data == nil then return end
    end
    Watch(pins, stitch)
    active = {mapID = mapID, pad = pad, stitch = stitch, columns = {}, locations = {}, unmapped = {},
        registered = registered, placed = not pad and placed or nil}
    for icon, data in pairs(registered) do PlaceQuestie(icon, data) end
    for _, set in pairs(stitch.PinSets()) do
        for _, pin in ipairs(set.pins) do OnMove(set, pin) end
    end
    return true
end

-- Visit each intersecting cell once, widening the search on sparse maps until
-- nothing farther away can beat the nearest live hit. Allow for icon size and
-- for OpenMap shifting overlapping townsfolk sideways from their anchors.
function index.Search(pins, pad, x, y, halfWidth, halfHeight, scale, best, visit)
    local stitch = OpenMap and OpenMap.MapStitch
    if hooked == false or not (pins and stitch and stitch.Roots and stitch.Size and stitch.Rect and stitch.PinSets
        and stitch.AddPin and stitch.MovePin and stitch.RemovePin) then return end
    local art, pinRoot = stitch.Roots()
    local w, h = stitch.Size()
    if not (art and pinRoot and w and h) then return end
    local left, top, s = art:GetLeft(), art:GetTop(), art:GetEffectiveScale()
    if not (left and top and s and s > 0 and w > 0 and h > 0) then return end
    local mapID = WorldMapFrame:GetMapID()
    if not mapID then return end
    if not active or active.mapID ~= mapID or active.pad ~= pad then
        local ok, built = pcall(Build, pins, stitch, mapID, pad)
        if not ok or not built then
            active = nil
            return
        end
    elseif issecrettable and (issecrettable(active.registered) or (active.placed and issecrettable(active.placed))) then
        active = nil
        return
    end

    local u, v = (x / s - left) / w, (top - y / s) / h
    local margin = 96 * max(1, scale, scale * (stitch.iconScale or 1))
    local limit = max(halfWidth, halfHeight) + margin
    local radius = margin
    local oldLeft, oldRight, oldTop, oldBottom
    local function VisitCell(cell, near)
        for icon, questie in pairs(cell) do
            if not questie or not active.placed or IsPlaced(icon) then visit(icon, questie, near) end
        end
    end
    VisitCell(active.unmapped, true)
    repeat
        local dx, dy = radius / (w * s), radius / (h * s)
        local x0, x1 = max(0, floor((u - dx) * cellsPerAxis)), min(cellsPerAxis, floor((u + dx) * cellsPerAxis))
        local y0, y1 = max(0, floor((v - dy) * cellsPerAxis)), min(cellsPerAxis, floor((v + dy) * cellsPerAxis))
        for i = x0, x1 do
            local column = active.columns[i]
            if column then
                local newColumn = not oldLeft or i < oldLeft or i > oldRight
                for j, cell in pairs(column) do
                    if j >= y0 and j <= y1 and (newColumn or j < oldTop or j > oldBottom) then
                        VisitCell(cell, not oldLeft)
                    end
                end
            end
        end
        if radius >= limit or (x0 == 0 and x1 == cellsPerAxis and y0 == 0 and y1 == cellsPerAxis) then break end
        if best[1] then limit = min(limit, math.sqrt(best[1].distance) + margin) end
        if radius >= limit then break end
        oldLeft, oldRight, oldTop, oldBottom = x0, x1, y0, y1
        radius = min(limit, radius * 2)
    until false
    return pinRoot, art
end
