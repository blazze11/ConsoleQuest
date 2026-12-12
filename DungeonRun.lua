local _, addon = ...

local field = addon.FieldTracker
local run, currentDungeon, isExactDungeonMatch, ghostRun, demoRun
local outsideRun, pendingExit, aliveOutsideAt
local encounterRosters, rareRosters = {}, {}
local livingGuids, livingNames = {}, {}
local resumeSeconds = 90 * 60
local exitConfirmationSeconds = 2
local localizedBossNames = addon.ForeverDungeonBossNames or {}
local bossDrops = addon.ForeverDungeonBossDrops or {}

-- Inferred matches belong to the visible unit token. Only identified sightings
-- go into the saved run, so a shared level cannot permanently light two bosses.
local possibleRares = {}

local function IsPossibleRare(key)
    for _, candidates in pairs(possibleRares) do
        if tContains(candidates, key) then return true end
    end
end

local function GetPublicValue(value)
    if not (issecretvalue and issecretvalue(value)) then return value end
end

local function PlayerIsDeadOrGhost()
    if UnitIsGhost and GetPublicValue(UnitIsGhost("player")) then return true end
    return GetPublicValue(UnitIsDeadOrGhost("player"))
end

local function NormalizeNameForMatch(name)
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
    -- Ruuzlu fights alongside Chief Ukorz Sandscalp.
    [1176] = {Ruuzlu = true},
}

local function GetEncounterRoster(area)
    if encounterRosters[area.id] then return encounterRosters[area.id] end
    local roster = {}
    local faction = UnitFactionGroup("player")
    local metadata = addon.ForeverDungeonBossIDs[area.id] or {}
    local group = combined[area.id]
    local members = {}
    for _, name in ipairs(group or {}) do members[name] = true end
    local combinedEntry = group and {key = area.id .. ":" .. group.name, name = group.name, members = {}, any = group.any, encounter = group.encounter,
        requiredFor = group.requiredFor and area.id .. ":" .. group.requiredFor}
    for index, boss in ipairs(addon.ForeverDungeonLoot[area.id] or {}) do
        if group and boss.name == group.name then
            combinedEntry.bossIndex = index
        elseif (boss.trackInRun or (boss.trackInRun == nil and boss.tag ~= "Optional"))
            and (not boss.faction or boss.faction == faction)
            and not (omitted[area.id] and omitted[area.id][boss.name]) then
            local key = area.id .. ":" .. boss.name
            local ids = metadata[boss.name] or {}
            local record = {key = key, name = boss.name, ids = ids, bossIndex = index,
                encounterWing = area.parent and not (boss.tag == "Rare" or boss.tag == "Optional") and area,
                localizedName = NormalizeNameForMatch(localizedBossNames[boss.name])}
            if members[boss.name] then
                if #combinedEntry.members == 0 then
                    combinedEntry.firstBossIndex = index
                    roster[#roster + 1] = combinedEntry
                end
                combinedEntry.members[#combinedEntry.members + 1] = record
            else
                local entry = {key = key, name = boss.name, members = {record}, bossIndex = index,
                    rare = boss.tag == "Rare", optional = boss.tag == "Optional"}
                record.identifiesCopy = not (entry.rare or entry.optional or ids.members)
                if ids.members then
                    entry.previousKey, entry.members, entry.encounters = key, {}, ids.encounters
                    for _, part in ipairs(ids.members) do
                        entry.members[#entry.members + 1] = {key = area.id .. ":" .. part.name, name = part.name, ids = part,
                            encounterWing = record.encounterWing,
                            localizedName = NormalizeNameForMatch(localizedBossNames[part.name])}
                    end
                end
                roster[#roster + 1] = entry
            end
        end
    end
    encounterRosters[area.id] = roster
    return roster
end

local function GetRunAreas(view)
    if currentDungeon and (isExactDungeonMatch or not currentDungeon.parent) then
        return {currentDungeon}, currentDungeon
    end
    local list, byID = addon.GetDungeonCatalogue()
    local wing = view.wing and byID[view.wing]
    if wing then return {wing}, wing end
    local dungeon = currentDungeon and currentDungeon.parent or byID[view.area]
    if not dungeon then return end
    local areas = {}
    for _, area in ipairs(list) do
        if area.parent and area.parent.id == dungeon.id then areas[#areas + 1] = area end
    end
    if #areas == 0 then return {dungeon}, dungeon end
    return areas, #areas == 1 and areas[1] or dungeon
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

local function IsRunCleared(view)
    local areas = GetRunAreas(view)
    local hasBosses
    for _, area in ipairs(areas or {}) do
        for _, boss in ipairs(GetEncounterRoster(area)) do
            if not (boss.rare or boss.optional) then
                if not IsDefeated(boss, view.kills) then return false end
                hasBosses = true
            end
        end
    end
    return hasBosses
end

local function UpdateRunCompletion(now)
    if run.closed then return end
    if IsRunCleared(run) then
        if not run.completedAt then
            run.combatStarted = run.combatStarted or now
            run.completedAt = now
        end
    elseif run.completedAt then
        -- Shared instances can switch from a cleared wing to an unfinished wing.
        run.combatStarted = run.combatStarted + now - run.completedAt
        run.completedAt = nil
    end
end

local coinText = GetCoinTextureString or (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString)
local function FormatCoin(value)
    return value > 0 and coinText and coinText(value)
        or ("%dg %ds %dc"):format(math.floor(value / 10000), math.floor(value / 100) % 100, value % 100)
end

local function FormatTime(view)
    if not (view.elapsed or view.combatStarted) then return "Waiting for combat" end
    local elapsed = view.elapsed or math.max(0, (view.completedAt or GetServerTime()) - view.combatStarted)
    local time = ("%d:%02d"):format(math.floor(elapsed / 60), elapsed % 60)
    if elapsed >= 3600 then time = ("%d:%02d:%02d"):format(math.floor(elapsed / 3600), math.floor(elapsed / 60) % 60, elapsed % 60) end
    return time
end

local function GetTrackedRun()
    local settings = QuestieControllerDetailsSettings
    if type(settings) ~= "table" or settings.showDungeonRun ~= false then return run or ghostRun end
end

local function GetRunView()
    if demoRun then return demoRun, {demoRun.dungeon}, demoRun.dungeon end
    local view = GetTrackedRun()
    if not view or view.closed then return end
    local areas, dungeon = GetRunAreas(view)
    if areas then return view, areas, dungeon end
end

function addon.GetDungeonRunReputation()
    local view = demoRun or GetTrackedRun()
    if view and not view.closed then return view.reputation end
end

local function RunStats(view)
    local text = FormatTime(view) .. "  ·  " .. FormatCoin(addon.DungeonRunLootValue(view))
    if view.reputation then
        local highest = 0
        for _, gain in pairs(view.reputation) do highest = math.max(highest, gain) end
        if highest > 0 then text = text .. "  ·  +" .. (BreakUpLargeNumbers or tostring)(highest) .. " rep" end
    end
    return text
end

function addon.GetFieldDungeonRun(showRows)
    local view, areas, displayArea = GetRunView()
    if not view then return end
    local bosses, defeated, count = showRows and {}, 0, 0
    for _, extra in ipairs(showRows and {false, true} or {false}) do
        for _, area in ipairs(areas) do
            for _, entry in ipairs(GetEncounterRoster(area)) do
                if (entry.rare == true or entry.optional == true) == extra then
                    local done = IsDefeated(entry, view.kills)
                    if not extra then
                        count = count + 1
                        if done then defeated = defeated + 1 end
                    end
                    if bosses then
                        local portrait = addon.ForeverDungeonLoot[area.id][entry.bossIndex or entry.firstBossIndex]
                        bosses[#bosses + 1] = {
                            key = entry.key, name = entry.name,
                            dungeon = area, bossIndex = entry.bossIndex, firstBossIndex = entry.firstBossIndex,
                            displayID = portrait and portrait.displayID,
                            summoned = portrait and (portrait.summoned or portrait.tag == "Summoned"),
                            lootMembers = not entry.bossIndex and entry.members or nil,
                            state = done and "completed" or "active", rare = entry.rare == true, optional = entry.optional,
                            possible = entry.rare and not done and view == run and IsPossibleRare(entry.key),
                            spotted = not done and view.rareSightings and view.rareSightings[entry.key] == true,
                        }
                    end
                end
            end
        end
    end
    return {name = (demoRun and "Demo · " or "") .. displayArea.name, areas = areas,
        stats = showRows and RunStats(view), bosses = bosses,
        count = count > 0 and ("%d/%d defeated"):format(defeated, count) or nil}
end

local demoBossInterval = 6
local demoRareSightingTime, demoRareKillTime = 4, 9

local function RefreshRunControls()
    field:QueueRefresh()
    if addon.RefreshDungeonTrackerMenu then addon.RefreshDungeonTrackerMenu() end
end

local function StopDemo()
    demoRun = nil
    RefreshRunControls()
end

local function StartDemo(dungeon)
    demoRun = {
        dungeon = dungeon, started = GetServerTime(), elapsed = 0, lootedCoins = 0, kills = {}, rareSightings = {},
        items = {{count = 0, price = 150}, {count = 0, price = 6400}}, bosses = {},
    }
    for _, entry in ipairs(GetEncounterRoster(dungeon)) do
        if entry.rare then
            demoRun.rare = demoRun.rare or entry
        else
            demoRun.bosses[#demoRun.bosses + 1] = entry
        end
    end
    RefreshRunControls()
end

function addon.ToggleDungeonRunDemo()
    if demoRun then StopDemo() return end
    if not (Questie.IsForever and addon.IsQuestieReady()) then
        print("Console Quest: Wait for Questie to finish loading, then try /cq rundemo again.")
        return
    end
    local _, areas = addon.GetDungeonCatalogue()
    local dungeon = areas.drowned
    if not dungeon or #GetEncounterRoster(dungeon) == 0 then
        print("Console Quest: Drowned City demo data is unavailable.")
        return
    end
    StartDemo(dungeon)
end

local function DefeatDemoEncounter(entry)
    for _, member in ipairs(entry.members) do demoRun.kills[member.key] = true end
end

local function UpdateDemo()
    local elapsed = math.min(GetServerTime() - demoRun.started, #demoRun.bosses * demoBossInterval)
    if elapsed <= demoRun.elapsed then return end
    demoRun.elapsed = elapsed
    demoRun.reputation = {["Demo faction"] = math.ceil(elapsed / 3) * 5}
    demoRun.lootedCoins = math.floor(elapsed / 3) * 211
    demoRun.items[1].count = math.floor(elapsed / 2)
    demoRun.items[2].count = math.floor(elapsed / 12)
    for i = 1, math.floor(elapsed / demoBossInterval) do DefeatDemoEncounter(demoRun.bosses[i]) end
    if demoRun.rare and elapsed >= demoRareSightingTime then
        demoRun.rareSightings[demoRun.rare.key] = true
        if elapsed >= demoRareKillTime then DefeatDemoEncounter(demoRun.rare) end
    end
    field:QueueRefresh()
end

local function NewRun(area)
    return {area = area, lootedCoins = 0, kills = {}, encounterWing = false}
end

local function GetRunSettings()
    local saved = addon.GetDungeonTrackerSettings()
    if saved.runs then
        local dungeon = saved.runs[saved.runArea]
        if not saved.run and dungeon then
            saved.run = dungeon.byDifficulty[dungeon.lastDifficulty]
            if saved.run then saved.run.difficulty = dungeon.lastDifficulty end
        end
        saved.runs, saved.runArea = nil, nil
    end
    return saved
end

local function ResumeExpired(view, now)
    return view.leftAt and now - view.leftAt >= resumeSeconds
end

local function GetSavedRun(now)
    local view = GetRunSettings().run
    if view and not (view.leftAt and (view.completedAt or ResumeExpired(view, now))) then return view end
end

function addon.GetDungeonRunStatus()
    if demoRun then return "Demo · " .. demoRun.dungeon.name, true, demoRun end
    if not (Questie.IsForever and addon.IsQuestieReady()) then return end
    local view = GetSavedRun(GetServerTime())
    if not view then return end
    local _, dungeon = GetRunAreas(view)
    if dungeon then return dungeon.name, not view.closed, view end
end

-- Earlier saves have boss checks but no order for kills in different wings.
local function RestoreSpireEncounterWing(view)
    local _, areas = addon.GetDungeonCatalogue()
    if not (areas.lbrs and areas.ubrs) then return end
    local confirmed
    for _, id in ipairs({"lbrs", "ubrs"}) do
        for _, boss in ipairs(GetEncounterRoster(areas[id])) do
            for _, member in ipairs(boss.members) do
                if member.encounterWing and view.kills[member.key] then
                    if confirmed and confirmed ~= id then return false end
                    confirmed = id
                end
            end
        end
    end
    return confirmed or false
end

function addon.GetResumableDungeonRun(area, difficulty, now)
    local view = GetSavedRun(now)
    if not view or view.area ~= area then return end
    difficulty = GetPublicValue(difficulty)
    if type(difficulty) == "number" and difficulty > 0 and view.difficulty and view.difficulty > 0
        and view.difficulty ~= difficulty then return end
    if area == 1583 and view.encounterWing == nil then view.encounterWing = RestoreSpireEncounterWing(view) end
    return view
end

-- Keep a boundary inside the single saved run until a later encounter can
-- establish whether this return was to the same copy.
local function BeginReturnVisit(view)
    local visit = {priorKills = {}, kills = {}, rareSightings = {},
        priorCoins = view.lootedCoins or view.gold or 0, priorItemCounts = {}}
    for key in pairs(view.kills) do visit.priorKills[key] = true end
    for _, item in ipairs(view.items or {}) do visit.priorItemCounts[item.key] = item.count end
    view.returnVisit = visit
end

local function UpdateOutsideRun(saved, event, now)
    local previous = saved.run
    if not previous or IsInInstance() then
        outsideRun, pendingExit, aliveOutsideAt = nil, nil, nil
        return
    end

    previous.awaitingReturn = true
    local deadOrGhost = event == "PLAYER_DEAD" or PlayerIsDeadOrGhost()
    local justLeft = pendingExit == previous and now - previous.leftAt <= exitConfirmationSeconds
    if deadOrGhost and (not previous.leftAt or justLeft) then
        previous.corpseRun, previous.leftAt = true, nil
        pendingExit = nil
    end

    if previous.corpseRun then
        -- Releasing can report alive briefly. A confirmed resurrection starts the normal return window.
        if deadOrGhost == false and event ~= "PLAYER_ALIVE" then
            aliveOutsideAt = aliveOutsideAt or now
        else
            aliveOutsideAt = nil
            ghostRun = previous
        end
        if event == "PLAYER_UNGHOST" or aliveOutsideAt and now - aliveOutsideAt >= exitConfirmationSeconds then
            previous.corpseRun, previous.leftAt = nil, now
            aliveOutsideAt, ghostRun = nil, nil
        end
    else
        if not previous.leftAt then
            previous.leftAt, pendingExit = now, previous
        end
        if now - previous.leftAt >= exitConfirmationSeconds then pendingExit = nil end
    end

    if previous.leftAt and (ResumeExpired(previous, now)
        or (previous.completedAt and not pendingExit)) then
        saved.run = nil
    end
    outsideRun = saved.run
end

local function SyncDungeonRun(event)
    if not (Questie.IsForever and addon.IsQuestieReady()) then return end
    local saved = GetRunSettings()
    local now = GetServerTime()
    ghostRun = nil
    local previousDungeon = currentDungeon
    currentDungeon, isExactDungeonMatch = addon.GetCurrentDungeon()
    if currentDungeon ~= previousDungeon then possibleRares = {} end
    if not currentDungeon then
        UpdateOutsideRun(saved, event, now)
        run = nil
        RefreshRunControls()
        return
    end
    local area = (currentDungeon.parent or currentDungeon).id
    local previous = run
    local instanceName, _, difficulty = GetInstanceInfo()
    difficulty = GetPublicValue(difficulty)
    if type(difficulty) ~= "number" or difficulty == 0 then difficulty = nil end
    run = addon.GetResumableDungeonRun(area, difficulty, now) or NewRun(area)
    saved.run = run
    if (run.awaitingReturn or run.leftAt) and not run.closed and next(run.kills)
        and (not run.corpseRun or not run.returnVisit) then
        BeginReturnVisit(run)
    end
    run.awaitingReturn, run.leftAt = nil, nil
    run.difficulty = difficulty or run.difficulty
    outsideRun, pendingExit, aliveOutsideAt = nil, nil, nil
    if previous ~= run then livingGuids, livingNames, possibleRares = {}, {}, {} end
    if run.started then
        -- Keep the elapsed time for older runs with recorded activity. Idle runs can still wait for a pull.
        if not run.combatStarted and (next(run.kills) or (run.lootedCoins or run.gold or 0) > 0 or #(run.items or {}) > 0) then
            run.combatStarted = run.started
        end
        run.started = nil
    end
    if not run.closed and (event == "PLAYER_REGEN_DISABLED" or event == "ENCOUNTER_START"
        or event == "UNIT_FLAGS" or InCombatLockdown()) then
        run.combatStarted = run.combatStarted or now
        if run.returnVisit then run.returnVisit.combatStarted = run.returnVisit.combatStarted or now end
    end
    instanceName = GetPublicValue(instanceName)
    if type(instanceName) == "string" then run.instanceName = instanceName end
    if event == "PLAYER_UNGHOST" or (previous ~= run or event == "PLAYER_ALIVE")
        and PlayerIsDeadOrGhost() == false then run.corpseRun = nil end
    if isExactDungeonMatch then run.wing = currentDungeon.id end
    UpdateRunCompletion(now)
    if previous ~= run and addon.QueueDungeonTracking then addon.QueueDungeonTracking() end
    RefreshRunControls()
end
addon.RefreshDungeonRunLocation = SyncDungeonRun

local function CreatureID(guid)
    guid = GetPublicValue(guid)
    if type(guid) ~= "string" then return end
    local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
    if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
end

local function CanRecordKills()
    return run and not run.closed and currentDungeon and IsInInstance()
end

local function GetEncounterAreas()
    if not currentDungeon.parent then return {currentDungeon} end
    local areas = {}
    for _, wing in ipairs(addon.GetDungeonCatalogue()) do
        if wing.parent and wing.parent.id == currentDungeon.parent.id then areas[#areas + 1] = wing end
    end
    return areas
end

local function MatchesMemberName(member, name)
    if not name then return false end
    if name == member.localizedName or name == NormalizeNameForMatch(member.name) then return true end
    for _, alias in ipairs(member.ids.aliases or {}) do
        if NormalizeNameForMatch(alias) == name then return true end
    end
    return false
end

local function StartReturnedCopy(visit)
    local fresh = NewRun(run.area)
    fresh.difficulty, fresh.instanceName = run.difficulty, run.instanceName
    fresh.combatStarted = visit.combatStarted or GetServerTime()
    fresh.kills, fresh.rareSightings = visit.kills, visit.rareSightings
    fresh.reputation = visit.reputation
    fresh.lootedCoins = (run.lootedCoins or run.gold or 0) - visit.priorCoins
    for _, item in ipairs(run.items or {}) do
        local count = item.count - (visit.priorItemCounts[item.key] or 0)
        if count > 0 then
            fresh.items = fresh.items or {}
            fresh.items[#fresh.items + 1] = {key = item.key, link = item.link, price = item.price, count = count}
        end
    end
    GetRunSettings().run = fresh
    SyncDungeonRun()
end

local function RecordKill(encounter, name, npc, source)
    if not CanRecordKills() then return end
    name = NormalizeNameForMatch(GetPublicValue(name))
    if not (encounter or npc or name) then return end
    local matchesByID, matchesByName = {}, {}
    for _, area in ipairs(GetEncounterAreas()) do
        for _, boss in ipairs(GetEncounterRoster(area)) do
            local groupNameMatches = boss.previousKey and name and name == NormalizeNameForMatch(boss.name)
            local groupEncounterMatches = encounter and (encounter == boss.encounter
                or boss.encounters and tContains(boss.encounters, encounter))
            for _, member in ipairs(boss.members) do
                local ids = member.ids
                if groupEncounterMatches or encounter and ids.encounters and tContains(ids.encounters, encounter)
                    or npc and ids.npcs and tContains(ids.npcs, npc) then
                    matchesByID[#matchesByID + 1] = member
                elseif groupNameMatches or MatchesMemberName(member, name) then
                    matchesByName[#matchesByName + 1] = member
                end
            end
        end
    end
    local matches = #matchesByID > 0 and matchesByID or matchesByName
    local visit = run.returnVisit
    if visit and #matches == 1 and matches[1].identifiesCopy and visit.priorKills[matches[1].key]
        and (source == "BOSS_KILL" or source == "ENCOUNTER_END") then
        StartReturnedCopy(visit)
        visit = nil
    end
    local wing = source and matches[1] and matches[1].encounterWing
    local changed
    for _, member in ipairs(matches) do
        if wing and wing ~= member.encounterWing then wing = nil end
        if visit and (source or not visit.priorKills[member.key]) then visit.kills[member.key] = true end
        if not run.kills[member.key] then
            run.kills[member.key] = true
            changed = true
        end
    end
    if wing and addon.ConfirmSpireEncounter(wing, run) then return end
    if changed then
        UpdateRunCompletion(GetServerTime())
        field:QueueRefresh()
    end
end

local function ClearFailedGroup(encounter)
    if not encounter or not CanRecordKills() then return end
    for _, area in ipairs(GetEncounterAreas()) do
        for _, boss in ipairs(GetEncounterRoster(area)) do
            if boss.encounters and tContains(boss.encounters, encounter) then
                local clearRun = not IsDefeated(boss, run.kills)
                local visit = run.returnVisit
                local clearVisit = visit and not IsDefeated(boss, visit.kills)
                for _, member in ipairs(boss.members) do
                    if clearRun then run.kills[member.key] = nil end
                    if clearVisit then visit.kills[member.key] = nil end
                end
            end
        end
    end
end

local NameFromCombatText = addon.MatchDungeonRunText

local function MarkRare(found)
    if run.returnVisit then run.returnVisit.rareSightings[found.key] = true end
    if IsDefeated(found, run.kills) then return end
    run.rareSightings = run.rareSightings or {}
    if run.rareSightings[found.key] then return end
    run.rareSightings[found.key] = true
    field:QueueRefresh()
end

local function GetRareRoster(area)
    if not rareRosters[area.id] then
        local rares = {}
        for _, boss in ipairs(GetEncounterRoster(area)) do
            if boss.rare then rares[#rares + 1] = boss end
        end
        rareRosters[area.id] = rares
    end
    return rareRosters[area.id]
end

local function FindRare(npc, name, encounter)
    if not npc then name = NormalizeNameForMatch(name) end
    if not (npc or name or encounter) then return end
    local found
    for _, area in ipairs(GetRunAreas(run) or {}) do
        for _, boss in ipairs(GetRareRoster(area)) do
            for _, member in ipairs(boss.members) do
                if encounter and member.ids.encounters and tContains(member.ids.encounters, encounter)
                    or npc and member.ids.npcs and tContains(member.ids.npcs, npc)
                    or not npc and MatchesMemberName(member, name) then
                    if found and found ~= boss then return end
                    found = boss
                    break
                end
            end
        end
    end
    return found
end

local function SetPossibleRares(unit, matches)
    local previous = possibleRares[unit]
    if previous == matches then return end
    if previous and matches and #previous == #matches then
        local same = true
        for index, key in ipairs(matches) do
            if previous[index] ~= key then same = false break end
        end
        if same then return end
    end
    possibleRares[unit] = matches
    field:QueueRefresh()
end

local function MatchRarePlate(unit, alive)
    local rank = UnitClassification and GetPublicValue(UnitClassification(unit))
    local level = UnitLevel and GetPublicValue(UnitLevel(unit))
    if type(level) ~= "number" or level <= 0 then level = nil end
    local silver = rank == "rare" or rank == "rareelite"
    -- Ragglesnout can present as an ordinary level-40 elite humanoid in Forever.
    local elite = currentDungeon.id == 722 and rank == "elite" and level == 40
    if not silver and not elite then return end
    if elite then
        if not UnitCreatureType then return end
        local kind, id = UnitCreatureType(unit)
        if GetPublicValue(id) ~= 7 and GetPublicValue(kind) ~= "Humanoid" then return end
    end
    local areas = GetRunAreas(run)
    local matches, count, candidate, candidateLevel = {}, 0, nil, nil
    local silverBossRoom
    for _, area in ipairs(areas or {}) do
        -- Timmy and Urok can have silver portraits at these levels too.
        if area.id == "stratholmeLiving" and (not level or level == 58) then silverBossRoom = "crusaderssquare" end
        if area.id == "lbrs" and (not level or level == 60) then silverBossRoom = "hordemarcity" end
        for _, boss in ipairs(GetRareRoster(area)) do
            local info = addon.ForeverDungeonLoot[area.id][boss.bossIndex]
            local bossLevel = tonumber(info.level)
            if (silver and (not level or not bossLevel or level == bossLevel))
                or (elite and boss.name == "Ragglesnout") then
                count = count + 1
                candidate, candidateLevel = boss, bossLevel
                if not IsDefeated(boss, run.kills) then matches[#matches + 1] = boss.key end
            end
        end
    end
    if silverBossRoom then
        if UnitIsBossMob and GetPublicValue(UnitIsBossMob(unit)) then return end
        local subZone = GetSubZoneText and NormalizeNameForMatch(GetPublicValue(GetSubZoneText()))
        local minimapZone = GetMinimapZoneText and NormalizeNameForMatch(GetPublicValue(GetMinimapZoneText()))
        if subZone == silverBossRoom or minimapZone == silverBossRoom then return end
    end
    if alive and silver and level and count == 1 and not silverBossRoom and candidateLevel == level then
        MarkRare(candidate)
    elseif next(matches) then
        return matches
    end
end

local function ObserveUnit(unit, changed, scanLiving, sightingOnly)
    unit = GetPublicValue(unit)
    if type(unit) ~= "string" or not CanRecordKills() then return end
    if changed then livingNames[unit] = nil end
    local dead = GetPublicValue(UnitIsDead(unit))
    if dead == nil and scanLiving and UnitHealth then
        local health = GetPublicValue(UnitHealth(unit))
        if health == 0 then
            SetPossibleRares(unit)
            return
        end
        if type(health) == "number" and health > 0 then dead = false end
    end
    if dead == true then
        SetPossibleRares(unit)
        if sightingOnly then return end
    elseif not (scanLiving or (run.manualReset and dead == false)) then
        return
    elseif not (UnitExists and GetPublicValue(UnitExists(unit))) then
        SetPossibleRares(unit)
        return
    end
    local guid = GetPublicValue(UnitGUID(unit))
    local npc = CreatureID(guid)
    if not npc then
        local player = GetPublicValue(UnitIsPlayer(unit))
        local controlled = GetPublicValue(UnitPlayerControlled(unit))
        if guid or player or controlled or (dead == true and (player ~= false or controlled ~= false)) then
            SetPossibleRares(unit)
            return
        end
    end
    local name = GetPublicValue(UnitName(unit))
    if scanLiving and dead ~= true then
        local matches
        if npc or (type(name) == "string" and name ~= "" and name ~= UNKNOWNOBJECT and name ~= UNKNOWN) then
            local boss = FindRare(npc, name)
            if boss then
                if dead == false then MarkRare(boss)
                elseif not IsDefeated(boss, run.kills) then matches = {boss.key} end
            end
        else
            matches = MatchRarePlate(unit, dead == false)
        end
        SetPossibleRares(unit, matches)
    end
    if sightingOnly or dead == nil then return end
    if run.manualReset then
        -- A corpse alone cannot establish that the enemy died after a manual reset.
        local normalized = NormalizeNameForMatch(name)
        if not dead then
            if guid then livingGuids[guid] = true end
            livingNames[unit] = normalized
            return
        end
        local wasAlive = guid and livingGuids[guid] or not guid and normalized and livingNames[unit] == normalized
        if not wasAlive then return end
        if guid then livingGuids[guid] = nil end
        livingNames[unit] = nil
    end
    if dead then RecordKill(nil, name, npc) end
end

local function ScanUnits(scanLiving, sightingOnly)
    if not CanRecordKills() then return end
    ObserveUnit("target", false, scanLiving, sightingOnly)
    ObserveUnit("mouseover", false, scanLiving, sightingOnly)
    ObserveUnit("focus", false, scanLiving, sightingOnly)
    ObserveUnit("softinteract", false, scanLiving, sightingOnly)
    ObserveUnit("softenemy", false, scanLiving, sightingOnly)
    if sightingOnly then
        for unit in pairs(possibleRares) do
            if not GetPublicValue(UnitExists(unit)) then SetPossibleRares(unit) end
        end
    end
    if sightingOnly and GetNumGroupMembers then
        local raid = IsInRaid and IsInRaid()
        local prefix = raid and "raid" or "party"
        local size = math.min(GetNumGroupMembers(), raid and 40 or 4)
        for i = 1, size do ObserveUnit(prefix .. i .. "target", false, true, true) end
    end
    local plates = C_NamePlate and C_NamePlate.GetNamePlates and GetPublicValue(C_NamePlate.GetNamePlates())
    if not plates or (issecrettable and issecrettable(plates)) then return end
    for _, plate in ipairs(plates) do
        if not plate:IsForbidden() then ObserveUnit(plate.namePlateUnitToken, false, scanLiving, sightingOnly) end
    end
end

local function RecordKillFromDrop(link)
    -- An item alone cannot distinguish an old corpse after a manual tracker reset.
    if run.manualReset then return end
    link = GetPublicValue(link)
    local item = type(link) == "string" and tonumber(link:match("|Hitem:(%d+)"))
    if item then RecordKill(nil, nil, bossDrops[item]) end
end

local function ScanLootSources(slot, ...)
    local sourceKnown
    -- An area-loot slot can have more than one corpse or chest.
    for i = 1, select("#", ...), 2 do
        local guid = GetPublicValue((select(i, ...)))
        if type(guid) == "string" and guid ~= "" then
            sourceKnown = true
            local npc = CreatureID(guid)
            if npc and (not run.manualReset or livingGuids[guid]) then RecordKill(nil, nil, npc) end
        end
    end
    if not sourceKnown and GetLootSlotLink then RecordKillFromDrop(GetLootSlotLink(slot)) end
end

local function ScanLootWindow()
    if not CanRecordKills() or not GetNumLootItems then return end
    local count = GetPublicValue(GetNumLootItems())
    if type(count) ~= "number" then return end
    for slot = 1, count do
        if GetLootSourceInfo then
            ScanLootSources(slot, GetLootSourceInfo(slot))
        elseif GetLootSlotLink then
            RecordKillFromDrop(GetLootSlotLink(slot))
        end
    end
end

function addon.ApplyDungeonRunAction(action, target)
    if InCombatLockdown() then return end
    if demoRun then
        if target ~= demoRun then return end
        if action == "reset" then StartDemo(demoRun.dungeon)
        elseif action == "close" then StopDemo()
        else return end
        return true
    end
    local _, _, view = addon.GetDungeonRunStatus()
    local saved = GetRunSettings()
    if not view or view ~= target or view ~= saved.run then return end
    if action == "reset" then
        local fresh = NewRun(view.area)
        fresh.wing, fresh.instanceName, fresh.corpseRun = view.wing, view.instanceName, view.corpseRun
        fresh.leftAt, fresh.awaitingReturn = view.leftAt, view.awaitingReturn
        if pendingExit == view then pendingExit = fresh end
        fresh.difficulty = view.difficulty
        fresh.manualReset = true
        saved.run = fresh
    elseif action == "close" and not view.closed then
        view.closed = true
    else
        return
    end
    SyncDungeonRun()
    if action == "reset" then ScanUnits() end
    return true
end

local function ClearResetRun(message)
    message = GetPublicValue(message)
    if type(message) ~= "string" then return end
    message = message:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):match("^%s*(.-)%s*$")
    local reset = NameFromCombatText(message, INSTANCE_RESET_SUCCESS or "%s has been reset.")
    local name = NormalizeNameForMatch(reset)
    if not name or name == "" then return end
    local saved = GetRunSettings()
    local previous = saved.run
    if not previous then return end
    local _, areas = addon.GetDungeonCatalogue()
    local wing, dungeon = areas[previous.wing], areas[previous.area]
    if name == NormalizeNameForMatch(previous.instanceName)
        or (wing and name == NormalizeNameForMatch(wing.name))
        or (dungeon and name == NormalizeNameForMatch(dungeon.name)) then
        saved.run = nil
        SyncDungeonRun()
    end
end

local function AddReputation(view, faction, amount)
    view.reputation = view.reputation or {}
    view.reputation[faction] = (view.reputation[faction] or 0) + amount
end

local function RecordReputation(message)
    message = GetPublicValue(message)
    if type(message) ~= "string" or not CanRecordKills() then return end
    message = message:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local faction, points = addon.MatchDungeonRunText(message,
        FACTION_STANDING_INCREASED or "Reputation with %s increased by %d.", "suffix")
    local amount = points and tonumber((points:gsub("%D", "")))
    if not faction or not amount or amount <= 0 then return end
    AddReputation(run, faction, amount)
    if run.returnVisit then AddReputation(run.returnVisit, faction, amount) end
    if not demoRun then field:UpdateRunStats(RunStats(run), true) end
end

local function NeedsCombatStart()
    return not run or not run.combatStarted or (run.returnVisit and not run.returnVisit.combatStarted)
end

local events = addon.CreateFrame("Frame", "DungeonRunEvents")
for _, event in ipairs({"PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED",
    "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "CHAT_MSG_SYSTEM", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "UNIT_FLAGS",
    "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "PLAYER_FOCUS_CHANGED", "PLAYER_SOFT_INTERACT_CHANGED",
    "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "UNIT_NAME_UPDATE", "PLAYER_SOFT_ENEMY_CHANGED",
    "UNIT_TARGET", "UNIT_HEALTH", "LOOT_READY", "LOOT_OPENED", "START_LOOT_ROLL",
    "ENCOUNTER_START", "ENCOUNTER_END", "BOSS_KILL", "PARTY_KILL", "UNIT_DIED",
    "CHAT_MSG_COMBAT_HOSTILE_DEATH", "CHAT_MSG_COMBAT_XP_GAIN", "CHAT_MSG_COMBAT_FACTION_CHANGE"}) do
    pcall(events.RegisterEvent, events, event)
end
local lootEvents = {CHAT_MSG_LOOT = true, CHAT_MSG_MONEY = true, GET_ITEM_INFO_RECEIVED = true}
for event in pairs(lootEvents) do pcall(events.RegisterEvent, events, event) end
events:SetScript("OnEvent", function(_, event, ...)
    if event == "CHAT_MSG_COMBAT_FACTION_CHANGE" then
        RecordReputation((...))
    elseif lootEvents[event] then
        if run and not run.closed and currentDungeon and IsInInstance()
            and addon.UpdateDungeonRunLoot(run, event, ...) and not demoRun then
            if field:HasVisibleRunStats() then field:UpdateRunStats(RunStats(run)) end
        end
    elseif event == "PLAYER_REGEN_DISABLED" or event == "ENCOUNTER_START" then
        if NeedsCombatStart() then SyncDungeonRun(event) end
        if event == "ENCOUNTER_START" and CanRecordKills() then
            local id, name = ...
            local boss = FindRare(nil, GetPublicValue(name), GetPublicValue(id))
            if boss then MarkRare(boss) end
        end
    elseif event == "UNIT_FLAGS" then
        local unit = GetPublicValue((...))
        if run and not run.closed and NeedsCombatStart() and type(unit) == "string"
            and (unit:match("^party[1-4]$") or unit:match("^raid%d+$"))
            and GetPublicValue(UnitIsVisible(unit)) and GetPublicValue(UnitAffectingCombat(unit)) then
            SyncDungeonRun(event)
        end
        ObserveUnit(unit)
    elseif event == "ENCOUNTER_END" then
        local id, name, _, _, success = ...
        id = GetPublicValue(id)
        success = GetPublicValue(success)
        if success == 1 or success == true then RecordKill(id, name, nil, event)
        elseif success == 0 or success == false then ClearFailedGroup(id) end
    elseif event == "BOSS_KILL" then
        local id, name = ...
        RecordKill(GetPublicValue(id), name, nil, event)
    elseif event == "PARTY_KILL" then
        RecordKill(nil, nil, CreatureID(select(2, ...)), event)
    elseif event == "UNIT_DIED" then
        RecordKill(nil, nil, CreatureID((...)), event)
    elseif event == "CHAT_MSG_COMBAT_HOSTILE_DEATH" then
        if not (run and currentDungeon) then return end
        local message = ...
        RecordKill(nil, NameFromCombatText(message, UNITDIESOTHER or "%s dies.")
            or NameFromCombatText(message, UNITDESTROYEDOTHER or "%s is destroyed.")
            or NameFromCombatText(message, SELFKILLOTHER))
    elseif event == "CHAT_MSG_COMBAT_XP_GAIN" then
        if not (run and currentDungeon) then return end
        local name = NameFromCombatText((...), COMBATLOG_XPGAIN_FIRSTPERSON, "suffix")
        if name then RecordKill(nil, name) end
    elseif event == "PLAYER_DEAD" then
        if run and IsInInstance() then
            run.corpseRun = true
        elseif not IsInInstance() then
            SyncDungeonRun(event)
        end
    elseif event == "CHAT_MSG_SYSTEM" then
        ClearResetRun(...)
    elseif event == "PLAYER_REGEN_ENABLED" then
        ScanUnits()
        if CanRecordKills() then
            local activeRun = run
            C_Timer.After(0, function()
                if run == activeRun then ScanUnits(true) end
            end)
        end
    elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
        ScanLootWindow()
        if event == "LOOT_OPENED" then ScanUnits() end
    elseif event == "START_LOOT_ROLL" then
        local roll = GetPublicValue((...))
        if type(roll) == "number" and CanRecordKills() and GetLootRollItemLink then
            RecordKillFromDrop(GetLootRollItemLink(roll))
        end
    elseif event == "UNIT_TARGET" then
        local unit = GetPublicValue((...))
        if type(unit) == "string" and (unit:match("^party[1-4]$") or unit:match("^raid%d+$")) then
            ObserveUnit(unit .. "target", true, true, true)
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        ObserveUnit("target", true, true)
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        ObserveUnit("mouseover", true, true)
    elseif event == "PLAYER_FOCUS_CHANGED" then
        ObserveUnit("focus", true, true)
    elseif event == "PLAYER_SOFT_INTERACT_CHANGED" then
        ObserveUnit("softinteract", true, true)
    elseif event == "PLAYER_SOFT_ENEMY_CHANGED" then
        ObserveUnit("softenemy", true, true)
    elseif event == "NAME_PLATE_UNIT_ADDED" or event == "UNIT_NAME_UPDATE" then
        ObserveUnit((...), event == "NAME_PLATE_UNIT_ADDED", true)
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        local unit = GetPublicValue((...))
        ObserveUnit(unit, false, true)
        if type(unit) == "string" then
            livingNames[unit] = nil
            SetPossibleRares(unit)
        end
    elseif event == "UNIT_HEALTH" then
        ObserveUnit((...))
    else
        SyncDungeonRun(event)
        if event == "PLAYER_ENTERING_WORLD" then
            C_Timer.After(1, function()
                SyncDungeonRun()
                ScanUnits(true)
            end)
        end
    end
end)
C_Timer.NewTicker(1, function()
    if outsideRun and (pendingExit or aliveOutsideAt or ResumeExpired(outsideRun, GetServerTime())) then
        SyncDungeonRun()
    end
    if demoRun then
        UpdateDemo()
    else
        ScanUnits(true, true)
        local view = run or ghostRun
        if view and not (view.closed or view.completedAt) and field:HasVisibleRunStats() then
            field:UpdateRunStats(RunStats(view))
        end
    end
end)
if Questie.API and Questie.API.RegisterOnReady then Questie.API.RegisterOnReady(SyncDungeonRun) end
