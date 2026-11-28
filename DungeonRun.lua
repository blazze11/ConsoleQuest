local _, addon = ...

local colors = addon.JournalColors
local frame = CreateFrame("Frame", nil, UIParent)
local width, top = 280, 39
frame:SetSize(width, top)
frame:SetClampedToScreen(true)
frame:Hide()

local function MakeLabel(parent, font, x, y, labelWidth)
    local text = parent:CreateFontString(nil, "OVERLAY", font)
    text:SetPoint("TOPLEFT", x, y)
    text:SetJustifyH("LEFT")
    if labelWidth then text:SetWidth(labelWidth) end
    return text
end

local title = MakeLabel(frame, "GameFontNormal", 0, 0, width - 24)
title:SetMaxLines(1)
title:SetTextColor(unpack(colors.heading))
local timer = MakeLabel(frame, "GameFontHighlightSmall", 0, -20)
local gold = MakeLabel(frame, "GameFontHighlightSmall", 106, -20)
local run, current, exact, demo
local rows, rosters = {}, {}
local anchor, belowQuestie
local corpseRunTimeout = 90 * 60

function addon.GetVisibleDungeonRunTracker()
    if frame:IsShown() then return frame, belowQuestie end
end

local function Layout()
    local questie = Questie_BaseFrame
    if questie and not questie:IsShown() then questie = nil end
    local scope = addon.GetDungeonScopeAnchor and addon.GetDungeonScopeAnchor()
    local target = scope or questie or UIParent
    local room = questie and (target:GetBottom() or 0) * target:GetEffectiveScale() / frame:GetEffectiveScale() - 12 or 0
    local below = questie ~= nil and room >= frame:GetHeight()
    if target == anchor and below == belowQuestie then return end
    anchor, belowQuestie = target, below
    frame:ClearAllPoints()
    if below then
        frame:SetPoint("TOPLEFT", target, "BOTTOMLEFT", 0, -8)
    elseif questie then
        frame:SetPoint("TOPRIGHT", questie, "TOPLEFT", -12, 0)
    else
        frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -36, -260)
    end
    return true
end

function addon.AnchorDungeonRun()
    if frame:IsShown() then Layout() end
end

frame:SetScript("OnHide", function() addon.AnchorChainTracker() end)

local function Plain(value)
    if not (issecretvalue and issecretvalue(value)) then return value end
end

local function Normalize(name)
    if type(name) == "string" then
        return (name:gsub("|H[^|]*|h(.-)|h", "%1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            :lower():gsub("’", "'"):gsub("[%s%p]", ""))
    end
end

-- Some loot rows are members of a single encounter, or adds with a loot entry.
local combined = {
    [1584] = {name = "Ring of Law", encounter = 230, any = true,
        "Gorosh the Dervish", "Grizzle", "Eviscerator", "Ok'thor the Breaker", "Anub'shiah", "Hedrum the Creeper"},
    [1477] = {name = "Altar Bosses", requiredFor = "Jammal'an the Prophet",
        "Gasher", "Hukku", "Loro", "Mijan", "Zolo", "Zul'Lor"},
}
local omitted = {
    drowned = {["Primeval Elemental"] = true},
    [1176] = {Ruuzlu = true},
}

local function Roster(area)
    if rosters[area.id] then return rosters[area.id] end
    local roster = {}
    local faction = UnitFactionGroup("player")
    local metadata = addon.ForeverDungeonBossIDs[area.id] or {}
    local group = combined[area.id]
    local members = {}
    for _, name in ipairs(group or {}) do members[name] = true end
    local combinedEntry = group and {name = group.name, members = {}, any = group.any, encounter = group.encounter,
        requiredFor = group.requiredFor and area.id .. ":" .. group.requiredFor}
    for _, boss in ipairs(addon.ForeverDungeonLoot[area.id] or {}) do
        if boss.tag ~= "Optional" and (not boss.faction or boss.faction == faction)
            and not (omitted[area.id] and omitted[area.id][boss.name]) then
            local key = area.id .. ":" .. boss.name
            local ids = metadata[boss.name] or {}
            local record = {key = key, name = boss.name, ids = ids}
            if members[boss.name] then
                if #combinedEntry.members == 0 then roster[#roster + 1] = combinedEntry end
                combinedEntry.members[#combinedEntry.members + 1] = record
            elseif not group or boss.name ~= group.name then
                local entry = {name = boss.name, members = {record}, rare = boss.tag == "Rare"}
                if ids.members then
                    entry.previousKey, entry.members = key, {}
                    for _, part in ipairs(ids.members) do
                        entry.members[#entry.members + 1] = {key = area.id .. ":" .. part.name, name = part.name, ids = part}
                    end
                end
                roster[#roster + 1] = entry
            end
        end
    end
    rosters[area.id] = roster
    return roster
end

local function CurrentAreas()
    if exact or not current.parent then return {current} end
    local list, byID = addon.GetDungeonCatalogue()
    if run.wing and byID[run.wing] then return {byID[run.wing]} end
    local areas = {}
    for _, area in ipairs(list) do
        if area.parent and area.parent.id == current.parent.id then areas[#areas + 1] = area end
    end
    return areas
end

local function IsDefeated(boss, kills)
    if boss.previousKey and kills[boss.previousKey] then return true end
    if boss.requiredFor and kills[boss.requiredFor] then return true end
    local defeated = 0
    for _, member in ipairs(boss.members) do
        if kills[member.key] then defeated = defeated + 1 end
    end
    return defeated == #boss.members or (boss.any and defeated > 0)
end

local coinText = GetCoinTextureString or (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString)
local function FormatCoin(value)
    return value > 0 and coinText and coinText(value)
        or ("%dg %ds %dc"):format(math.floor(value / 10000), math.floor(value / 100) % 100, value % 100)
end

local function UpdateTime(view)
    local elapsed = view.elapsed or math.max(0, GetServerTime() - view.started)
    local time = ("%d:%02d"):format(math.floor(elapsed / 60), elapsed % 60)
    if elapsed >= 3600 then time = ("%d:%02d:%02d"):format(math.floor(elapsed / 3600), math.floor(elapsed / 60) % 60, elapsed % 60) end
    timer:SetText("Time " .. time)
end

local function UpdateLootValue(view)
    gold:SetText("Loot value " .. FormatCoin(addon.DungeonRunLootValue(view)))
end

local function RenderEncounters(areas, view, collapsed)
    local count, y = 0, top
    local function Add(text, color, inset)
        count = count + 1
        local row = rows[count] or MakeLabel(frame, "GameFontHighlightSmall", inset, -y, width - 18)
        rows[count] = row
        row:SetPoint("TOPLEFT", inset, -y)
        row:SetText(text)
        row:SetTextColor(unpack(color))
        row:Show()
        y = y + math.ceil(row:GetStringHeight()) + 3
    end
    if not collapsed then
        for _, rare in ipairs({false, true}) do
            local heading = rare and "Rares" or "Bosses"
            for _, area in ipairs(areas) do
                for _, entry in ipairs(Roster(area)) do
                    if (entry.rare == true) == rare then
                        if heading then
                            if count > 0 then y = y + 4 end
                            Add(heading, colors.heading, 0)
                            heading = nil
                        end
                        local color = IsDefeated(entry, view.kills) and colors.completed or colors.muted
                        Add(entry.name, color, 9)
                    end
                end
            end
        end
        if count == 0 then Add("Boss roster unavailable", colors.secondary, 0) end
    end
    for i = count + 1, #rows do rows[i]:Hide() end
    return y
end

local function Render()
    local settings = QuestieControllerDetailsSettings
    if not demo and (not (run and current and not run.hidden)
        or (type(settings) == "table" and settings.showDungeonRun == false)) then
        frame:Hide()
        return
    end
    local view = demo or run
    local areas = demo and {demo.dungeon} or CurrentAreas()
    local viewSettings = demo or addon.GetDungeonTrackerSettings()
    local displayArea = #areas == 1 and areas[1] or current.parent or current
    title:SetText((viewSettings.runCollapsed and "+  " or "") .. (demo and "Demo · " or "") .. displayArea.name)
    UpdateTime(view)
    UpdateLootValue(view)
    frame:SetHeight(RenderEncounters(areas, view, viewSettings.runCollapsed))
    Layout()
    frame:Show()
    addon.AnchorChainTracker()
end

function addon.RefreshDungeonRunVisibility()
    if run then run.hidden = nil end
    Render()
end

local demoBossInterval = 6

local function StopDemo()
    demo = nil
    Render()
end

function addon.ToggleDungeonRunDemo()
    if demo then StopDemo() return end
    if not (Questie.IsForever and addon.IsQuestieReady()) then
        print("Questie Controller Details: Wait for Questie to finish loading, then try /qct rundemo again.")
        return
    end
    local _, areas = addon.GetDungeonCatalogue()
    local dungeon = areas.drowned
    if not dungeon or #Roster(dungeon) == 0 then
        print("Questie Controller Details: Drowned City demo data is unavailable.")
        return
    end
    demo = {
        dungeon = dungeon, started = GetServerTime(), elapsed = 0, lootedCoins = 0, kills = {},
        items = {{count = 0, price = 150}, {count = 0, price = 6400}}, bosses = {},
    }
    for _, entry in ipairs(Roster(dungeon)) do
        if entry.rare then
            demo.rare = demo.rare or entry
        else
            demo.bosses[#demo.bosses + 1] = entry
        end
    end
    Render()
end

local function DefeatDemoEncounter(entry)
    for _, member in ipairs(entry.members) do demo.kills[member.key] = true end
end

local function UpdateDemo()
    local elapsed = math.min(GetServerTime() - demo.started, #demo.bosses * demoBossInterval)
    if elapsed <= demo.elapsed then return end
    demo.elapsed = elapsed
    demo.lootedCoins = math.floor(elapsed / 3) * 211
    demo.items[1].count = math.floor(elapsed / 2)
    demo.items[2].count = math.floor(elapsed / 12)
    for i = 1, math.floor(elapsed / demoBossInterval) do DefeatDemoEncounter(demo.bosses[i]) end
    if demo.rare and elapsed >= 9 then DefeatDemoEncounter(demo.rare) end
    Render()
end

local header = CreateFrame("Button", nil, frame)
header:SetPoint("TOPLEFT")
header:SetPoint("TOPRIGHT", -24, 0)
header:SetHeight(17)
header:RegisterForClicks("LeftButtonUp")
header:SetScript("OnClick", function()
    local saved = demo or addon.GetDungeonTrackerSettings()
    saved.runCollapsed = not saved.runCollapsed or nil
    Render()
end)
local close = CreateFrame("Button", nil, frame)
close:SetPoint("TOPRIGHT", -1, 0)
close:SetSize(18, 17)
close:SetNormalFontObject(GameFontHighlightSmall)
close:SetHighlightFontObject(GameFontNormalSmall)
close:SetText("X")
close:SetScript("OnClick", function()
    if demo then StopDemo() return end
    if run then run.hidden = true end
    frame:Hide()
end)

local function Sync(event)
    if not (Questie.IsForever and addon.IsQuestieReady()) then return end
    local saved = addon.GetDungeonTrackerSettings()
    current, exact = addon.GetCurrentDungeon()
    if not current then
        if not IsInInstance() and saved.run then
            local now = GetServerTime()
            if Plain(UnitIsDeadOrGhost("player")) == true and not saved.run.corpseRun then
                saved.run.corpseRun = now
            end
            if not saved.run.corpseRun or now - saved.run.corpseRun > corpseRunTimeout then saved.run = nil end
        end
        run = nil
        Render()
        return
    end
    local area = (current.parent or current).id
    local previous = run
    local now = GetServerTime()
    if not saved.run or saved.run.area ~= area
        or (not previous and saved.run.corpseRun and now - saved.run.corpseRun > corpseRunTimeout) then
        saved.run = {area = area, started = now, lootedCoins = 0, kills = {}}
    end
    run = saved.run
    local instanceName = Plain(GetInstanceInfo())
    if type(instanceName) == "string" then run.instanceName = instanceName end
    if (previous ~= run or event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST")
        and Plain(UnitIsDeadOrGhost("player")) == false then run.corpseRun = nil end
    if exact then run.wing = current.id end
    Render()
end

local function CreatureID(guid)
    guid = Plain(guid)
    if type(guid) ~= "string" then return end
    local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
    if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
end

local function RecordKill(encounter, name, guid)
    if not run or not current or not IsInInstance() then return end
    name = Normalize(Plain(name))
    local npc = CreatureID(guid)
    if not (encounter or npc or name) then return end
    local scopes = CurrentAreas()
    if current.parent then
        scopes = {}
        for _, wing in ipairs(addon.GetDungeonCatalogue()) do
            if wing.parent and wing.parent.id == current.parent.id then scopes[#scopes + 1] = wing end
        end
    end
    local matchesByID, matchesByName = {}, {}
    for _, area in ipairs(scopes) do
        for _, boss in ipairs(Roster(area)) do
            local groupNameMatches = boss.previousKey and name and name == Normalize(boss.name)
            for _, member in ipairs(boss.members) do
                local ids = member.ids
                if encounter and (encounter == boss.encounter or ids.encounters and tContains(ids.encounters, encounter))
                    or npc and ids.npcs and tContains(ids.npcs, npc) then
                    matchesByID[#matchesByID + 1] = member.key
                elseif name then
                    local matched = groupNameMatches or name == Normalize(member.name)
                    if not matched then
                        for _, alias in ipairs(ids.aliases or {}) do
                            if Normalize(alias) == name then matched = true break end
                        end
                    end
                    if matched then matchesByName[#matchesByName + 1] = member.key end
                end
            end
        end
    end
    local changed
    for _, key in ipairs(#matchesByID > 0 and matchesByID or matchesByName) do
        if not run.kills[key] then
            run.kills[key] = true
            changed = true
        end
    end
    if changed then Render() end
end

local NameFromCombatText = addon.MatchDungeonRunText

local function ObserveCorpse(unit)
    if not (run and current and unit) or Plain(UnitIsDead(unit)) ~= true then return end
    local guid = Plain(UnitGUID(unit))
    if CreatureID(guid) or Plain(UnitCanAttack("player", unit)) == true then
        RecordKill(nil, UnitName(unit), guid)
    end
end

local function ScanCorpses()
    if not (run and current) then return end
    ObserveCorpse("target")
    ObserveCorpse("mouseover")
    local plates = C_NamePlate and C_NamePlate.GetNamePlates and Plain(C_NamePlate.GetNamePlates())
    if not plates or (issecrettable and issecrettable(plates)) then return end
    for _, plate in ipairs(plates) do
        if not plate:IsForbidden() then ObserveCorpse(Plain(plate.namePlateUnitToken)) end
    end
end

local function ClearResetRun(message)
    local saved = addon.GetDungeonTrackerSettings()
    local previous = saved.run
    if not previous or IsInInstance() then return end
    local reset = NameFromCombatText(message, INSTANCE_RESET_SUCCESS or "%s has been reset.")
    if not reset then return end
    local _, areas = addon.GetDungeonCatalogue()
    local dungeon = areas[previous.wing or previous.area]
    local name = Normalize(reset)
    if name == Normalize(previous.instanceName)
        or dungeon and (name == Normalize(dungeon.name) or dungeon.parent and name == Normalize(dungeon.parent.name)) then
        saved.run = nil
    end
end

local events = CreateFrame("Frame")
for _, event in ipairs({"PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED",
    "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "CHAT_MSG_SYSTEM", "PLAYER_REGEN_ENABLED",
    "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED",
    "ENCOUNTER_END", "BOSS_KILL", "PARTY_KILL", "UNIT_DIED",
    "CHAT_MSG_COMBAT_HOSTILE_DEATH", "CHAT_MSG_COMBAT_XP_GAIN"}) do
    pcall(events.RegisterEvent, events, event)
end
local lootEvents = {CHAT_MSG_LOOT = true, CHAT_MSG_MONEY = true, GET_ITEM_INFO_RECEIVED = true}
for event in pairs(lootEvents) do pcall(events.RegisterEvent, events, event) end
events:SetScript("OnEvent", function(_, event, ...)
    if lootEvents[event] then
        if run and current and IsInInstance() and addon.UpdateDungeonRunLoot(run, event, ...) and not demo
            and frame:IsShown() then
            UpdateLootValue(run)
        end
    elseif event == "ENCOUNTER_END" then
        local id, name, _, _, success = ...
        success = Plain(success)
        if success == 1 or success == true then RecordKill(Plain(id), name) end
    elseif event == "BOSS_KILL" then
        local id, name = ...
        RecordKill(Plain(id), name)
    elseif event == "PARTY_KILL" then
        RecordKill(nil, nil, select(2, ...))
    elseif event == "UNIT_DIED" then
        RecordKill(nil, nil, (...))
    elseif event == "CHAT_MSG_COMBAT_HOSTILE_DEATH" then
        local message = ...
        RecordKill(nil, NameFromCombatText(message, UNITDIESOTHER or "%s dies.")
            or NameFromCombatText(message, UNITDESTROYEDOTHER or "%s is destroyed.")
            or NameFromCombatText(message, SELFKILLOTHER))
    elseif event == "CHAT_MSG_COMBAT_XP_GAIN" then
        local name = NameFromCombatText((...), COMBATLOG_XPGAIN_FIRSTPERSON, "suffix")
        if name then RecordKill(nil, name) end
    elseif event == "PLAYER_DEAD" then
        if run and IsInInstance() then run.corpseRun = GetServerTime() end
    elseif event == "CHAT_MSG_SYSTEM" then
        ClearResetRun(...)
    elseif event == "PLAYER_REGEN_ENABLED" then
        ScanCorpses()
    elseif event == "PLAYER_TARGET_CHANGED" then
        ObserveCorpse("target")
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        ObserveCorpse("mouseover")
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        ObserveCorpse((...))
    else
        Sync(event)
        if event == "PLAYER_ENTERING_WORLD" then
            C_Timer.After(1, function()
                Sync()
                ScanCorpses()
            end)
        end
    end
end)
C_Timer.NewTicker(1, function()
    if demo then
        UpdateDemo()
    elseif frame:IsShown() and run then
        UpdateTime(run)
    end
    if frame:IsShown() and Layout() then addon.AnchorChainTracker() end
end)
if Questie.API and Questie.API.RegisterOnReady then Questie.API.RegisterOnReady(Sync) end
