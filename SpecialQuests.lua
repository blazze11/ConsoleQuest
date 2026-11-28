local _, addon = ...

local function Point(map, x, y, label)
    return {map = map, x = x / 100, y = y / 100, label = label}
end

local westfall = Point(1436, 37.42, 50.67, "Burned-Out Remains, Westfall")
local barrens = Point(1413, 46.36, 73.77, "Burned-Out Remains, The Barrens")
local westfallPlank = Point(1436, 37.4, 50.9, "Nailed Plank, Westfall")
local barrensPlank = Point(1413, 46.4, 73.8, "Nailed Plank, The Barrens")
local camp = Point(1442, 40.76, 52.61, "Pocket Litter, Stonetalon Mountains")
local dirt = Point(1442, 39.63, 49.80, "Mound of Dirt, Stonetalon Mountains")
local eagle = Point(1432, 49.41, 12.89, "Carved Figurine, Loch Modan")
local wall = Point(1424, 85.7, 52.2, "Messenger Bag, Thoradin's Wall")
local satchel = Point(1424, 85.7, 52.2, "Hastily Rolled-Up Satchel, Thoradin's Wall")

-- Forever route and objects: https://www.wowhead.com/forever/guide/cozy-sleeping-bag-locations-rewards
local sleepingBag = {
    key = "special:cozy-sleeping-bag", area = "special", root = 79976,
    label = "Cozy Sleeping Bag", level = 14, reward = "Up to 3% bonus XP for two hours",
}
addon.SpecialQuestGuides = {sleepingBag}

local function SleepingBagSteps(alliance)
    local start, crossing = barrens, westfall
    if alliance then start, crossing = westfall, barrens end
    return {
        {id = alliance and 79008 or 79007, name = "… and that note you found",
            pickup = start, turnIn = crossing,
            objective = "Search the burned-out remains, then find the matching site across the sea."},
        {id = 79192, name = "Stepping Stones", pickup = alliance and barrensPlank or westfallPlank, turnIn = camp,
            objective = "Search the small items on top of a crate at the abandoned camp.",
            checkpoint = {key = "camp-path", name = "Find the path to the campsite",
                point = Point(1442, 50.92, 52.34, "Trail to the camp, Stonetalon Mountains"),
                objective = "Take the uphill path northeast of Sun Rock Retreat and follow it to the abandoned camp."}},
        {id = 80001, name = "Rekindle", optional = true, pickup = camp, turnIn = camp,
            objective = "At the campsite, use the Simple Wood and Flint and Tinder from Stepping Stones."},
        {id = 79980, name = "Scramble", pickup = camp, turnIn = dirt,
            objective = "Head north from the camp and jump down to the ledge with the mound of dirt."},
        {id = 79974, name = "Wet Job", pickup = dirt, turnIn = eagle,
            objective = "On the Loch Modan dam, drop onto the carved heads on the Wetlands side and find the figurine."},
        {id = 79975, name = "Eagle's Fist", pickup = eagle, turnIn = wall,
            objective = "Go through the room inside the wall and look outside to the right for the hanging bag.",
            checkpoint = {key = "wall-climb", name = "Climb Thoradin's Wall",
                point = Point(1424, 88.04, 47.08, "Overturned cart, Hillsbrad Foothills"),
                objective = "Start at the cart on the Hillsbrad side. Jump from the barrel to the cart rail, then onto the ladder. Use the protruding stones to climb the next wall."}},
        {id = 79976, name = "This Must Be The Place", pickup = wall, turnIn = satchel,
            objective = "After collecting the note from the hanging bag, search the rolled-up satchel just below it."},
    }
end

local function SavedCheckpoints()
    if type(QuestieControllerDetailsGuideSteps) ~= "table" then QuestieControllerDetailsGuideSteps = {} end
    return QuestieControllerDetailsGuideSteps
end

function addon.GetSpecialGuide(key)
    if key ~= sleepingBag.key then return end
    local guide = sleepingBag
    local faction = UnitFactionGroup("player")
    local steps = SleepingBagSteps(faction == "Alliance")
    local checkpointState = SavedCheckpoints()[key] or {}
    local level = UnitLevel("player")
    local unlocked = level >= guide.level
    local finished = addon.IsDungeonQuestTurnedIn(guide.root)
    local completed, count = 0, 0
    local route, current = {}, nil
    for _, step in ipairs(steps) do
        local done = addon.IsDungeonQuestTurnedIn(step.id) or finished and not step.optional
        local active = C_QuestLog.IsOnQuest(step.id)
        local ready = active and C_QuestLog.ReadyForTurnIn and C_QuestLog.ReadyForTurnIn(step.id)
        step.state = done and "completed" or ready and "ready" or active and "active" or unlocked and "available" or "locked"
        step.status = done and "Turned in" or ready and "Ready to turn in" or active and "In quest log"
            or unlocked and "Available" or "Requirements incomplete"
        step.point = (active or done) and step.turnIn or step.pickup
        step.key = "quest:" .. step.id
        if not step.optional then
            count = count + 1
            step.number = count
            if done then completed = completed + 1 end
        end
        route[#route + 1] = step
        local checkpoint = step.checkpoint
        if checkpoint then
            local automatic = done
            local checked = checkpointState[checkpoint.key]
            checkpoint.manual = true
            checkpoint.questNumber = step.number
            checkpoint.state = (automatic or checked) and "completed" or active and "available" or "locked"
            checkpoint.status = (automatic or checked) and "Done" or active and "Manual checkpoint" or "Route hint"
            checkpoint.canToggle = active and not automatic
            route[#route + 1] = checkpoint
            if active and not (automatic or checked or current) then current = checkpoint end
        end
        if not (current or step.optional or done) then current = step end
        if not step.optional then unlocked = done end
    end
    return {
        key = key, label = guide.label, level = guide.level, reward = guide.reward, target = guide,
        steps = route, completed = completed, count = count, current = current,
        finished = finished, faction = faction,
    }
end

function addon.ToggleGuideCheckpoint(key, stepKey)
    if InCombatLockdown() then return end
    local guide = addon.GetSpecialGuide(key)
    if not guide then return end
    for _, step in ipairs(guide.steps) do
        if step.key == stepKey and step.canToggle then
            local saved = SavedCheckpoints()
            saved[key] = saved[key] or {}
            saved[key][stepKey] = not saved[key][stepKey] or nil
            addon.RefreshChainTracker()
            addon.RefreshGuideRoute()
            return true
        end
    end
end

local following, waypoint, currentPoint
local owner = "QuestieControllerDetails Special Quest"

function addon.HasGuideTomTom()
    return TomTom and TomTom.AddWaypoint and TomTom.RemoveWaypoint
end

local function ClearWaypoint()
    if waypoint and addon.HasGuideTomTom() and (not TomTom.IsValidWaypoint or TomTom:IsValidWaypoint(waypoint)) then
        TomTom:RemoveWaypoint(waypoint)
    end
    waypoint, currentPoint = nil, nil
end

local function SetWaypoint(point)
    ClearWaypoint()
    local uid = TomTom:AddWaypoint(point.map, point.x, point.y, {
        title = "QCD Guide · " .. point.label, from = owner, persistent = false,
        silent = true, crazy = true, cleardistance = 0,
    })
    if uid and uid.from == owner then waypoint = uid end
    currentPoint = point
end

function addon.FollowsGuideRoute(key)
    return following == key
end

function addon.SetGuideWaypoint(point)
    if not point or InCombatLockdown() or not addon.HasGuideTomTom() then return end
    following = nil
    SetWaypoint(point)
end

function addon.HasGuideWaypoint()
    return waypoint and addon.HasGuideTomTom() and (not TomTom.IsValidWaypoint or TomTom:IsValidWaypoint(waypoint))
end

function addon.ClearGuideWaypoint()
    if InCombatLockdown() then return end
    following = nil
    ClearWaypoint()
end

function addon.StopGuideRoute(key)
    if following == key then addon.ClearGuideWaypoint() end
end

function addon.RefreshGuideRoute()
    if InCombatLockdown() or not addon.HasGuideTomTom() then return end
    if not following then return end
    local guide = addon.GetSpecialGuide(following)
    local point = guide and guide.current and guide.current.point
    if not point then
        addon.StopGuideRoute(following)
    elseif not currentPoint or point.label ~= currentPoint.label or point.map ~= currentPoint.map
        or point.x ~= currentPoint.x or point.y ~= currentPoint.y then
        SetWaypoint(point)
    end
end

function addon.ToggleGuideRoute(key)
    if InCombatLockdown() or not addon.HasGuideTomTom() then return end
    if following == key then
        addon.StopGuideRoute(key)
    else
        local guide = addon.GetSpecialGuide(key)
        if not (guide and guide.current) then return end
        following = key
        addon.RefreshGuideRoute()
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("QUEST_LOG_UPDATE")
events:RegisterEvent("QUEST_TURNED_IN")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", addon.RefreshGuideRoute)

local mapMarker

function addon.IsGuideMapPin(pin)
    return pin and mapMarker and mapMarker.pin == pin
end

local function HideGuideMapTooltip(pin)
    local tooltip = GameTooltip
    if tooltip and not tooltip:IsForbidden() and tooltip:GetOwner() == pin then tooltip:Hide() end
end

function addon.ShowGuideMapTooltip(pin, tooltip)
    if InCombatLockdown() or not (addon.IsGuideMapPin(pin) and pin:IsVisible())
        or not tooltip or tooltip:IsForbidden() then return end
    local point, step, guide = mapMarker.point, mapMarker.step, mapMarker.guide
    local colors = addon.JournalColors
    tooltip:SetOwner(pin, "ANCHOR_RIGHT", 8, 0)
    tooltip:ClearLines()
    tooltip:AddLine(point.label, unpack(colors.heading))
    if guide then
        local number = step and (step.number or step.questNumber)
        local position = number and (" · Step %d of %d"):format(number, guide.count)
            or step and step.optional and " · Optional" or ""
        tooltip:AddLine(guide.label .. position, unpack(colors.secondary))
    end
    if step then
        tooltip:AddLine(step.name, 1, 1, 1, true)
        tooltip:AddLine(step.objective, 1, 1, 1, true)
    end
    tooltip:AddLine(("%.1f, %.1f"):format(point.x * 100, point.y * 100), unpack(colors.secondary))
    tooltip:Show()
    return true
end

function addon.DisplayGuideMapPoint(point, step, guide)
    if InCombatLockdown() or not (WorldMapFrame and WorldMapFrame.GetCanvas) then return end
    local map = WorldMapFrame
    if not mapMarker then
        mapMarker = CreateFrame("Frame", nil, map)
        mapMarker:SetScript("OnUpdate", function(self)
            local pin = self.pin
            if InCombatLockdown() then
                if pin then pin:Hide() end
                return
            end
            local target = self.point
            local canvas = map:GetCanvas()
            local mapId = map:GetMapID()
            local x, y
            local api = OpenMapAPI
            local stitched = api and api.IsStitched and api.IsStitched() and api.WorldFromMap and api.MapFromWorld
            if stitched then
                local u, v = api.WorldFromMap(target.map, target.x, target.y)
                if u and v then x, y = api.MapFromWorld(mapId, u, v) end
            end
            if not x and mapId == target.map then x, y = target.x, target.y end
            if not (canvas and x and y) then
                if pin then pin:Hide() end
                return
            end
            if not pin then
                pin = CreateFrame("Frame", nil, canvas)
                pin:EnableMouseMotion(true)
                pin:SetScript("OnEnter", function(self)
                    if not (addon.IsMapPanning and addon.IsMapPanning()) then
                        addon.ShowGuideMapTooltip(self, GameTooltip)
                    end
                end)
                pin:SetScript("OnLeave", HideGuideMapTooltip)
                pin:SetScript("OnHide", HideGuideMapTooltip)
                local icon = pin:CreateTexture(nil, "OVERLAY")
                icon:SetAllPoints()
                addon.SetJournalIconTexture(icon, addon.GetJournalIcon("waypoint"))
                self.pin = pin
            elseif pin:GetParent() ~= canvas then
                pin:SetParent(canvas)
            end
            local level = math.max(canvas:GetFrameLevel(), stitched and api.ArtTopLevel and api.ArtTopLevel() or 0) + 1
            if pin:GetFrameLevel() ~= level then pin:SetFrameLevel(level) end
            local scale = map:GetEffectiveScale() / canvas:GetEffectiveScale()
            local left, top = x * canvas:GetWidth(), -y * canvas:GetHeight()
            if left ~= self.left or top ~= self.top or scale ~= self.scale or canvas ~= self.canvas then
                self.left, self.top, self.scale, self.canvas = left, top, scale, canvas
                pin:SetSize(22 * scale, 22 * scale)
                pin:ClearAllPoints()
                pin:SetPoint("CENTER", canvas, "TOPLEFT", left, top)
            end
            pin:Show()
        end)
        mapMarker:SetScript("OnHide", function(self)
            if self.pin then self.pin:Hide() end
            self:Hide()
        end)
    end
    mapMarker.point, mapMarker.step, mapMarker.guide = point, step, guide
    mapMarker:Show()
end
