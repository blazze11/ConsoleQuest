local _, addon = ...

local frame = CreateFrame("Frame", nil, UIParent)
local width, top = 280, 54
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
local stats = MakeLabel(frame, "GameFontHighlightSmall", 0, -20)
local remaining = MakeLabel(frame, "GameFontNormalSmall", 0, -37)
local run, current, exact, demo
local rows, rosters = {}, {}
local anchor, belowQuestie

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
    if type(name) == "string" then return name:lower():gsub("’", "'"):gsub("[%s%p]", "") end
end

-- Some loot rows are members of a single encounter, or adds with a loot entry.
local combined = {
    [1584] = {name = "Ring of Law", encounter = 230, any = true,
        "Gorosh the Dervish", "Grizzle", "Eviscerator", "Ok'thor the Breaker", "Anub'shiah", "Hedrum the Creeper"},
    [1477] = {name = "Altar Bosses", "Gasher", "Hukku", "Loro", "Mijan", "Zolo", "Zul'Lor"},
    drowned = {name = "Deathless Marrow", "Deathless Marrow"},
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
    local combinedEntry = group and {name = group.name, members = {}, any = group.any, encounter = group.encounter}
    for _, boss in ipairs(addon.ForeverDungeonLoot[area.id] or {}) do
        if boss.tag ~= "Rare" and boss.tag ~= "Optional" and (not boss.faction or boss.faction == faction)
            and not (omitted[area.id] and omitted[area.id][boss.name]) then
            local record = {key = area.id .. ":" .. boss.name, name = boss.name, ids = metadata[boss.name] or {}}
            if members[boss.name] then
                if #combinedEntry.members == 0 then roster[#roster + 1] = combinedEntry end
                combinedEntry.members[#combinedEntry.members + 1] = record
            elseif not group or boss.name ~= group.name then
                roster[#roster + 1] = {name = boss.name, members = {record}}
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
    local defeated = 0
    for _, member in ipairs(boss.members) do
        if kills[member.key] then defeated = defeated + 1 end
    end
    return defeated == #boss.members or (boss.any and defeated > 0)
end

local function FormatNumber(value)
    return BreakUpLargeNumbers and BreakUpLargeNumbers(value) or tostring(value)
end

local coinText = GetCoinTextureString or (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString)
local function UpdateStats(view)
    local elapsed = view.elapsed or math.max(0, GetServerTime() - view.started)
    local time = ("%d:%02d"):format(math.floor(elapsed / 60), elapsed % 60)
    if elapsed >= 3600 then time = ("%d:%02d:%02d"):format(math.floor(elapsed / 3600), math.floor(elapsed / 60) % 60, elapsed % 60) end
    local money = view.gold > 0 and coinText and coinText(view.gold)
        or ("%dg %ds %dc"):format(math.floor(view.gold / 10000), math.floor(view.gold / 100) % 100, view.gold % 100)
    stats:SetText(("%s   ·   %s XP   ·   %s"):format(time, FormatNumber(view.xp), money))
end

local function Render()
    local settings = QuestieControllerDetailsSettings
    if not demo and (not (run and current and not run.hidden)
        or (type(settings) == "table" and settings.showDungeonRun == false)) then
        frame:Hide()
        return
    end
    local view = demo or run
    local names, total = {}, 0
    local areas = demo and {demo.dungeon} or CurrentAreas()
    for _, area in ipairs(areas) do
        for _, boss in ipairs(Roster(area)) do
            total = total + 1
            if not IsDefeated(boss, view.kills) then names[#names + 1] = boss.name end
        end
    end
    local viewSettings = demo or addon.GetDungeonTrackerSettings()
    local displayArea = #areas == 1 and areas[1] or current.parent or current
    title:SetText((viewSettings.runCollapsed and "+  " or "") .. (demo and "Demo · " or "") .. displayArea.name)
    UpdateStats(view)
    remaining:SetText(total > 0 and ("%d/%d bosses remaining"):format(#names, total) or "Boss roster unavailable")
    local count = viewSettings.runCollapsed and 0 or #names
    local y = top
    for i = 1, count do
        local row = rows[i] or MakeLabel(frame, "GameFontHighlightSmall", 9, -y, width - 18)
        rows[i] = row
        row:SetPoint("TOPLEFT", 9, -y)
        row:SetText(names[i])
        row:Show()
        y = y + math.ceil(row:GetStringHeight()) + 3
    end
    for i = count + 1, #rows do rows[i]:Hide() end
    frame:SetHeight(y)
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
    demo = {dungeon = dungeon, started = GetServerTime(), elapsed = 0, xp = 0, gold = 0, kills = {}}
    Render()
end

local function UpdateDemo()
    local bosses = Roster(demo.dungeon)
    local elapsed = math.min(math.max(0, GetServerTime() - demo.started), #bosses * demoBossInterval)
    if elapsed == demo.elapsed then return end
    demo.elapsed = elapsed
    demo.xp, demo.gold = elapsed * 46, elapsed * 73
    for i = 1, math.floor(elapsed / demoBossInterval) do
        for _, member in ipairs(bosses[i].members) do demo.kills[member.key] = true end
    end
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

local lastXP, lastMax, lastLevel, lastMoney
local function ReadXP()
    local xp, max, level = Plain(UnitXP("player")), Plain(UnitXPMax("player")), Plain(UnitLevel("player"))
    if type(xp) == "number" and type(max) == "number" and type(level) == "number" then return xp, max, level end
end

local function Sync()
    if not (Questie.IsForever and addon.IsQuestieReady()) then return end
    local saved = addon.GetDungeonTrackerSettings()
    current, exact = addon.GetCurrentDungeon()
    if not current then
        if not IsInInstance() then saved.run = nil end
        run = nil
        Render()
        return
    end
    local area = (current.parent or current).id
    local previous = run
    if not saved.run or saved.run.area ~= area then
        saved.run = {area = area, started = GetServerTime(), xp = 0, gold = 0, kills = {}}
    end
    run = saved.run
    if exact then run.wing = current.id end
    if previous ~= run then
        lastXP, lastMax, lastLevel = ReadXP()
        lastMoney = Plain(GetMoney())
    end
    Render()
end

local function ReadGains()
    if not run or not IsInInstance() then return end
    local money = Plain(GetMoney())
    if money and lastMoney and money > lastMoney then run.gold = run.gold + money - lastMoney end
    lastMoney = money or lastMoney
    local xp, max, level = ReadXP()
    if xp and max and level then
        if not lastXP or level ~= lastLevel or xp >= lastXP then
            if lastXP then
                local delta = level > lastLevel and lastMax - lastXP + xp or xp - lastXP
                run.xp = run.xp + math.max(delta, 0)
            end
            lastXP, lastMax, lastLevel = xp, max, level
        end
    end
    if frame:IsShown() and not demo then UpdateStats(run) end
end

local function RecordKill(encounter, name, guid)
    if not run or not current or not IsInInstance() then return end
    name = Normalize(Plain(name))
    guid = Plain(guid)
    local npc = type(guid) == "string" and tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
    if not (encounter or npc or name) then return end
    local scopes = CurrentAreas()
    if current.parent then
        scopes = {}
        for _, wing in ipairs(addon.GetDungeonCatalogue()) do
            if wing.parent and wing.parent.id == current.parent.id then scopes[#scopes + 1] = wing end
        end
    end
    local changed
    for _, area in ipairs(scopes) do
        for _, boss in ipairs(Roster(area)) do
            for _, member in ipairs(boss.members) do
                local matched = encounter and (encounter == boss.encounter or tContains(member.ids.encounters or {}, encounter))
                    or npc and tContains(member.ids.npcs or {}, npc) or name and name == Normalize(member.name)
                if name and not matched then
                    for _, alias in ipairs(member.ids.aliases or {}) do
                        if Normalize(alias) == name then matched = true break end
                    end
                end
                if matched and not run.kills[member.key] then
                    run.kills[member.key] = true
                    changed = true
                end
            end
        end
    end
    if changed then Render() end
end

local function NameFromCombatText(message, format)
    message = Plain(message)
    if type(message) ~= "string" or not format then return end
    local pattern = format:gsub("%%[12]%$", "%%"):gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
        :gsub("%%%%s", "(.+)"):gsub("%%%%d", "%%d+")
    return message:match("^" .. pattern .. "$")
end

local events = CreateFrame("Frame")
for _, event in ipairs({"PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED",
    "PLAYER_MONEY", "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "ENCOUNTER_END", "BOSS_KILL", "PARTY_KILL", "UNIT_DIED",
    "CHAT_MSG_COMBAT_HOSTILE_DEATH", "CHAT_MSG_COMBAT_XP_GAIN"}) do
    pcall(events.RegisterEvent, events, event)
end
local gainQueued
events:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_MONEY" or event == "PLAYER_XP_UPDATE" or event == "PLAYER_LEVEL_UP" then
        if gainQueued then return end
        gainQueued = true
        C_Timer.After(0, function() gainQueued = nil; ReadGains() end)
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
            or NameFromCombatText(message, UNITDESTROYEDOTHER or "%s is destroyed."))
    elseif event == "CHAT_MSG_COMBAT_XP_GAIN" then
        RecordKill(nil, NameFromCombatText((...), COMBATLOG_XPGAIN_FIRSTPERSON))
    else
        Sync()
        if event == "PLAYER_ENTERING_WORLD" then C_Timer.After(1, Sync) end
    end
end)
C_Timer.NewTicker(1, function()
    if demo then
        UpdateDemo()
    elseif frame:IsShown() and run then
        UpdateStats(run)
    end
    if frame:IsShown() and Layout() then addon.AnchorChainTracker() end
end)
if Questie.API and Questie.API.RegisterOnReady then Questie.API.RegisterOnReady(Sync) end
