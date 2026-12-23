local _, addon = ...
local log = C_QuestLog or {}
local questInfo = addon.foreverQuestInfo or {}
local locale = GetLocale and GetLocale() or "enUS"
local suffixes = {Dungeon = "D", Elite = "+", Raid = "R", PvP = "", ["World Event"] = "W"}

local function IsSecret(value)
    return issecretvalue and issecretvalue(value)
end

local function IsReadableTable(value)
    return not IsSecret(value) and type(value) == "table" and not (issecrettable and issecrettable(value))
end

local function IsQuestID(id)
    return not IsSecret(id) and type(id) == "number" and id > 0
end

-- Actions require confirmed membership. A hovering display can distinguish
-- an unreadable log from a confirmed removal and retry on its next update.
function addon.IsQuestInLog(id, distinguishUnknown)
    if not IsQuestID(id) then return false end
    local readable
    if log.GetLogIndexForQuestID then
        local ok, index = pcall(log.GetLogIndexForQuestID, id)
        readable = ok and not IsSecret(index)
        if readable and type(index) == "number" and index > 0 then return true end
    end
    if log.IsOnQuest then
        local ok, active = pcall(log.IsOnQuest, id)
        if ok and not IsSecret(active) and type(active) == "boolean" then return active end
        readable = false
    end
    if distinguishUnknown and not readable then return nil end
    return false
end

local function HasEntries(rows)
    return IsReadableTable(rows) and next(rows) ~= nil
end

-- Map actions must use the original objects matched to the live tracker
-- rows. One known target is enough for X. Focus hides other quests, so
-- every ordinary objective must be matched before we offer it.
function addon.GetQuestMapActions(id, quest)
    if not IsReadableTable(quest) or not IsReadableTable(quest.enrichment) then return end
    local original = quest.enrichment
    if not IsQuestID(id) or IsSecret(quest.Id) or quest.Id ~= id
        or IsSecret(original.Id) or original.Id ~= id then return end
    local ok, state = pcall(quest.IsComplete, quest)
    if not ok or IsSecret(state) or type(state) ~= "number" or IsSecret(quest.isComplete) then return end
    local actions = {quest = original}
    if state ~= -1 and quest.isComplete == true then state = 1 end
    if addon.ResolveDeliveryState(id, quest, state) == 1 then
        local finish = original.Finisher
        local available = IsReadableTable(finish) and (HasEntries(finish.NPC) or HasEntries(finish.GameObject))
        actions.canShowFinisher = available
        actions.canNavigateQuest = available
        actions.canFocusQuest = available
        return actions
    end

    local matched, located = true, false
    if not IsReadableTable(quest.Objectives) then return actions end
    for _, row in pairs(quest.Objectives) do
        local target = IsReadableTable(row) and row.enrichment
        if not IsReadableTable(target) then
            matched = false
        elseif HasEntries(target.spawnList) then
            located = true
        end
    end
    if not located and IsReadableTable(quest.SpecialObjectives) then
        for _, target in pairs(quest.SpecialObjectives) do
            if IsReadableTable(target) and HasEntries(target.spawnList) then
                located = true
                break
            end
        end
    end
    actions.canNavigateQuest = located
    actions.canFocusQuest = matched and located
    return actions
end

-- Controller menus share the tracker's event-driven snapshot. Native
-- actions remain available during gaps in the matched objective data.
-- Never use the last display copy to authorize a map or focus command.
local function ReadTrackerActions(id, requireFresh)
    local rows, _, _, current = addon.GetTrackerQuestSnapshot(false, requireFresh)
    if IsSecret(current) or not current or not IsReadableTable(rows) then return end
    local quest = rows[id]
    if not IsReadableTable(quest) or IsSecret(quest.Id) or quest.Id ~= id then return end
    return quest, addon.GetQuestMapActions(id, quest)
end

function addon.GetQuestActionContext(id, requireFresh)
    if not addon.IsQuestInLog(id) then return nil, nil, false end
    -- Questie can deny a row or a nested field after a successful refresh.
    local ok, quest, actions = pcall(ReadTrackerActions, id, requireFresh)
    if not ok then return nil, nil, true end
    return quest, actions, true
end

local function ReadTitle(value)
    if not IsSecret(value) and type(value) == "string" and value ~= "" then return value end
end

local function LiveQuestEntry(id)
    if not (log.GetLogIndexForQuestID and log.GetInfo) then return end
    local index = log.GetLogIndexForQuestID(id)
    if IsSecret(index) or type(index) ~= "number" or index <= 0 then return end
    local row = log.GetInfo(index)
    -- The log may have shifted between finding the index and reading it.
    if IsReadableTable(row) and not IsSecret(row.isHeader) and not row.isHeader
        and not IsSecret(row.questID) and row.questID == id then return row end
end

local function LiveQuestTitle(id)
    local row = LiveQuestEntry(id)
    if row then return ReadTitle(row.title), row.level end
end

function addon.GetLiveQuestTitle(id)
    if not IsQuestID(id) then return end
    local ok, name = pcall(LiveQuestTitle, id)
    if ok then return name end
end

local function NativeQuestLink(id)
    if not log.GetQuestLink then return end
    local ok, link = pcall(log.GetQuestLink, id)
    if not ok or not ReadTitle(link) then return end
    local linkId, fields = link:match("|Hquest:(%d+)([^|]*)|h%[.-%]|h")
    if tonumber(linkId) == id and (fields == "" or fields:sub(1, 1) == ":") then return link end
end

-- RB keeps the client link when available. Shift-click uses a level-zero
-- quest link first, which Forever accepts in General and Trade too.
function addon.GetQuestChatLink(id, name, preferNative)
    if not IsQuestID(id) or id % 1 ~= 0 then return end
    if preferNative then
        local link = NativeQuestLink(id)
        if link then return link, true end
    end
    name = addon.GetLiveQuestTitle(id) or ReadTitle(name)
    if name and not name:find("|", 1, true) then
        return "|cffffff00|Hquest:" .. id .. ":0|h[" .. name .. "]|h|r"
    end
    if not preferNative then return NativeQuestLink(id) end
end

local function NativeTag(id)
    if C_QuestLog and C_QuestLog.GetQuestTagInfo then
        local info = C_QuestLog.GetQuestTagInfo(id)
        if IsSecret(info) or (info ~= nil and not IsReadableTable(info)) then return end
        if info then return info.tagID, info.tagName, true end
        return nil, nil, true
    elseif GetQuestTagInfo then
        local tag, name = GetQuestTagInfo(id)
        return tag, name, true
    end
end

-- A readable empty result can mean an ordinary quest. An unreadable ID
-- must still allow the dungeon tooltip's grouped retry, even after loading.
function addon.ReadNativeQuestTag(id)
    local ok, tag, name, readable = pcall(NativeTag, id)
    if not ok or not readable or IsSecret(tag) then return end
    if tag ~= nil and type(tag) ~= "number" then return end
    return tag, ReadTitle(name), true
end

function addon.GetMapQuestTag(id)
    local tag = questInfo[id] and questInfo[id].tag
    if tag then
        if locale == "enUS" or locale == "enGB" then return tag end
        return (addon.TranslateQuestLabel and addon.TranslateQuestLabel(tag)) or tag
    end
    local _, name = addon.ReadNativeQuestTag(id)
    return name
end

local function ReadLevel(value, levelUp)
    if IsSecret(value) or type(value) ~= "number" then return end
    if value == -1 then
        -- The level-up event can arrive before UnitLevel catches up.
        local player = UnitLevel and UnitLevel("player")
        if IsSecret(player) or type(player) ~= "number" then return levelUp end
        value = math.max(player, levelUp or 0)
    end
    if value >= 0 then return value end
end

-- The visible entry count can exclude collapsed rows. Walk to the first
-- absent entry and use the total only to detect an incomplete result.
-- Only the tracker and journal need the optional display fields.
local function ReadQuestIDs(labels, levelUp)
    local ids, count, index = {}, 0, 1
    local header, duplicate, ambiguousHeader
    while true do
        local row = log.GetInfo(index)
        if IsSecret(row) then return end
        if row == nil then break end
        if not IsReadableTable(row) then return end
        local isHeader = row.isHeader
        if IsSecret(isHeader) then return end
        if isHeader then
            if isHeader ~= true then ambiguousHeader = true end
            if labels then header = ReadTitle(row.title) end
        else
            local id = row.questID
            if not IsQuestID(id) or id % 1 ~= 0 then return end
            if not ids[id] then
                ids[id] = true
                count = count + 1
                if labels then
                    labels[id] = {name = ReadTitle(row.title), level = ReadLevel(row.level, levelUp), header = header}
                end
            else
                -- A repeated ID during a log rebuild has no unambiguous heading.
                duplicate = true
                if labels then labels[id] = nil end
            end
        end
        index = index + 1
    end
    if log.GetNumQuestLogEntries then
        local visible, total = log.GetNumQuestLogEntries()
        if IsSecret(total) then return end
        local validVisible = not IsSecret(visible) and type(visible) == "number" and visible >= 0 and visible % 1 == 0
        if type(total) == "number" and count < total then
            -- Only a clean, short scan can use candidate IDs for display.
            if labels and not duplicate and not ambiguousHeader and validVisible and total % 1 == 0 then
                return nil, false, total
            end
            return
        end
        -- Headers count as visible entries too. Matching the quest total
        -- alone cannot prove we reached the end of a rebuilding log.
        return ids, not duplicate and not ambiguousHeader and count == total and validVisible and visible < index
    end
    return ids
end

local function ReadStoredField(id, field)
    local read = addon.QuestData and addon.QuestData.Quest
    if not read then return end
    local ok, value = pcall(read, id, field)
    if ok then return value end
    return nil, true
end

local function TrackerField(row, key)
    return row[key]
end

-- A readable tracker table can still refuse individual fields, including
-- after the label has been cached. Never inherit private fields unchecked.
function addon.GetTrackerDisplayField(row, key)
    if not IsReadableTable(row) then return end
    local ok, value = pcall(TrackerField, row, key)
    if ok and not IsSecret(value) then return value end
end

-- Follow AceDB defaults and profile switches without retaining private tables.
-- A denied preference must not hide unrelated options or delay the quest log.
local function ReadDisplayOption(key)
    local db = Questie and Questie.db
    local profile = IsReadableTable(db) and db.profile
    if not IsReadableTable(profile) then return end
    if key == "tooltipQuestIDs" then
        local ids = profile.showQuestIDs
        if IsReadableTable(ids) then return ids.tooltip end
        return
    end
    local value = profile[key]
    -- Older readable profiles default to including nearby party pins.
    if key == "showPartyQuestObjectives" and not IsSecret(value) and value == nil then return true end
    return value
end

addon.QuestieDisplayOptions = setmetatable({}, {__index = function(_, key)
    local ok, value = pcall(ReadDisplayOption, key)
    if ok and not IsSecret(value) and (type(value) == "boolean" or type(value) == "string") then return value end
end})

local labelMeta = {__index = function(label, key)
    return addon.GetTrackerDisplayField(label.source, key)
end}

local function LabelSource(quests, id)
    local quest = quests[id]
    if not IsReadableTable(quest) then return end
    local original = quest.Id
    if not IsSecret(original) and (original == nil or original == id) then return quest end
end

-- Share the original record between location caches whenever possible.
-- For proxies or a missing Id the guarded label carries the log's own ID.
function addon.GetDisplayLocationSource(label, source)
    if IsReadableTable(source) and getmetatable(source) == nil
        and not IsSecret(source.Id) and source.Id == label.Id then return source end
    return label
end

-- Some Questie builds can list active IDs before WoW exposes every row.
-- Require agreement with both the readable rows and WoW's current membership.
local function ConfirmDisplayIDs(total, native)
    local api = IsReadableTable(Questie) and Questie.API
    local ready = IsReadableTable(api) and api.isReady
    if IsSecret(ready) or ready ~= true then return end
    local read, onQuest = api.GetActiveQuestIds, log.IsOnQuest
    if IsSecret(read) or type(read) ~= "function" or IsSecret(onQuest) or type(onQuest) ~= "function" then return end
    local candidates = read()
    if not IsReadableTable(candidates) then return end
    local ids, count = {}, 0
    for index, id in next, candidates do
        if not IsQuestID(index) or index % 1 ~= 0 or index > total
            or not IsQuestID(id) or id % 1 ~= 0 or ids[id] then return end
        ids[id], count = true, count + 1
    end
    if count ~= total then return end
    for id in pairs(native) do if not ids[id] then return end end
    for id in pairs(ids) do
        local active = onQuest(id)
        if IsSecret(active) or active ~= true then return end
    end
    return ids
end

-- Only a complete log can replace existing tracker rows or a verified cache.
function addon.ReadQuestLogLabels(quests, levelUp, hasVerifiedLabels)
    local native, labels, members, complete = {}, {}, quests
    if log.GetInfo then
        local ok, ids, verified, shortTotal = pcall(ReadQuestIDs, native, levelUp)
        if log.GetNumQuestLogEntries then complete = ok and verified == true end
        if shortTotal and not hasVerifiedLabels and not next(quests) then
            ok, ids = pcall(ConfirmDisplayIDs, shortTotal, native)
            if ok and ids then members = ids end
        end
        if not ok or not ids then native = {}
        elseif complete then members = ids end
    end
    for id in pairs(members) do
        local label = native[id] or {}
        local ok, quest = pcall(LabelSource, quests, id)
        if not ok then quest = nil end
        label.Id = id
        label.source = quest
        if quest then setmetatable(label, labelMeta) end
        label.name = ReadTitle(label.name)
            or ReadTitle(ReadStoredField(id, "name")) or ("Quest #" .. id)
        label.level = ReadLevel(label.level, levelUp)
            or ReadLevel(ReadStoredField(id, "questLevel"), levelUp) or 0
        -- English log rows use our corrected suffix even when Questie has
        -- a different UI language. Party tooltips use Questie's language.
        if (locale == "enUS" or locale == "enGB") and questInfo[id] then
            label.logSuffix = suffixes[questInfo[id].tag]
        end
        label.zoneName = rawget(label, "header") or ReadTitle(label.zoneName) or "Other quests"
        labels[id] = label
    end
    return labels, complete
end

local function ReadFlag(api, id)
    if not api then return end
    local ok, value = pcall(api, id)
    if ok and not IsSecret(value) and type(value) == "boolean" then return value end
end

-- Quests with no visibility override can still have seasonal title colors.
-- These four Darkmoon quests are always visible in the Forever data.
local seasonalTitles = {[7907] = true, [7927] = true, [7928] = true, [7929] = true}
local correctedTags = {Elite = 1, PvP = 41, Raid = 62, Dungeon = 81, ["World Event"] = 82}
local fixedSuffix = {[1] = "+", [21] = "", [41] = "", [83] = "++", [84] = ""}
local shortSuffix = {[62] = "R", [81] = "D", [82] = "W", [85] = "H", [88] = "R", [89] = "R",
    [98] = "S", [102] = "A", [294] = "C"}
local shortLocales = {zhCN = true, zhTW = true, koKR = true, ruRU = true}

local function TitleTag(id)
    local tag = questInfo[id] and questInfo[id].tag
    if tag then
        -- Questie's UI language can differ from the client's native tag language.
        return correctedTags[tag], (addon.TranslateQuestLabel and addon.TranslateQuestLabel(tag)) or tag
    end
    return addon.ReadNativeQuestTag(id)
end

function addon.IsRepeatableQuest(id)
    local flags = ReadStoredField(id, "specialFlags")
    return not IsSecret(flags) and type(flags) == "number" and flags % 2 == 1
end

local styleColors = {Weekly = "|cff50d5ff", Repeatable = "|cff50d5ff", Event = "|cff83e35c", PvP = "|cffff8165"}

-- Recurrence determines the shape, then events and PvP supply the marker tint.
-- Keep overlapping types for the longer subtitle on the quest page.
function addon.GetQuestDisplayType(id)
    local tag, text = TitleTag(id)
    local event = addon.IsQuestEventActive and addon.IsQuestEventActive(id) and "Event" or nil
    local frequency = addon.foreverDungeonWeeklies and addon.foreverDungeonWeeklies[id] and "Weekly"
        or addon.IsRepeatableQuest(id) and "Repeatable" or nil
    local kind = frequency or event or tag == correctedTags.PvP and "PvP" or tag == correctedTags.Dungeon and "Dungeon" or nil
    return kind, styleColors[kind], tag, text, event, frequency
end

local function TitleSuffix(tag, name)
    if tag and name then
        local language = addon.GetQuestLabelLocale and addon.GetQuestLabelLocale() or locale
        -- Never split a UTF-8 character, even in a Latin locale (e.g. Événement).
        return fixedSuffix[tag] or (shortLocales[language] and (shortSuffix[tag] or ""))
            or name:match("^.[\128-\191]*") or ""
    end
    return ""
end

local function TitlePrefix(level, tag, name)
    return "[" .. level .. TitleSuffix(tag, name) .. "]"
end

local function NumberFrom(api, ...)
    if not api then return end
    local ok, number = pcall(api, ...)
    if ok and not IsSecret(number) and type(number) == "number" then return number end
end

-- A quest can grant a tool as well as a delivery item. Infer a delivery
-- only when the loaded log and corrected database both have no objectives.
-- A nil state leaves the existing display fallback intact. Distinguish a
-- pending read from a confirmed non-delivery for cached map and chain views.
function addon.GetDeliveryState(id, native, readLog)
    if not readLog and (not IsReadableTable(native) or next(native)) then return end
    local item, pending = ReadStoredField(id, "sourceItemId")
    if pending or IsSecret(item) then return nil, nil, true end
    if type(item) ~= "number" or item <= 0 or item % 1 ~= 0 then return end
    local accepted = addon.IsQuestInLog(id, true)
    if accepted == false then return end
    if not accepted or ReadFlag(HaveQuestData or log.HaveQuestData, id) ~= true
        or ReadFlag(log.IsFailed, id) ~= false then return nil, nil, true end
    if IsQuestSequenced then
        local sequenced = ReadFlag(IsQuestSequenced, id)
        if sequenced == nil then return nil, nil, true end
        if sequenced then return end
    end
    local ok, targets = pcall(addon.QuestData.GetObjectiveTargets, id)
    if not ok or not IsReadableTable(targets) then return nil, nil, true end
    if next(targets) then return end
    if readLog then
        local loaded, rows = pcall(log.GetQuestObjectives, id)
        if not loaded or not IsReadableTable(rows) then return nil, nil, true end
        if next(rows) then return end
    end
    local complete, ready = ReadFlag(log.IsComplete, id), ReadFlag(log.ReadyForTurnIn, id)
    if complete or ready then return 1, item end
    if complete == nil or ready == nil then return nil, item end
    local count = NumberFrom(C_Item and C_Item.GetItemCount or GetItemCount, item)
    if count and count >= 0 and count % 1 == 0 then return count > 0 and 1 or 0, item end
    return nil, item
end

-- Bag changes can precede the tracker refresh in either direction.
function addon.ResolveDeliveryState(id, quest, state)
    if state == -1 or (quest and not IsReadableTable(quest.Objectives)) then return state end
    local first = quest and quest.Objectives[1]
    if IsReadableTable(first) and (IsSecret(first.NativeIndex) or first.NativeIndex) then return state end
    local delivery, item, pending = addon.GetDeliveryState(id, nil, true)
    return delivery or state, pending or (item ~= nil and delivery == nil)
end

-- PLAYER_LEVEL_UP can reach the tracker before UnitLevel catches up.
function addon.GetPlayerLevel()
    return math.max(addon.lastLevelUp or 0, NumberFrom(UnitLevel, "player") or 0)
end

function addon.GetEffectiveQuestLevel(id)
    local level = ReadStoredField(id, "questLevel")
    if IsSecret(level) or type(level) ~= "number" then return end
    if level ~= -1 then return level end
    local minimum = ReadStoredField(id, "requiredLevel")
    if IsSecret(minimum) or type(minimum) ~= "number" then minimum = 0 end
    return math.max(minimum, addon.GetPlayerLevel())
end

local difficultyColors = {Trivial = "|cFFC0C0C0", Easy = "|cFF40C040", Fair = "|cFFFFFF00",
    Difficult = "|cFFFF8040", Impossible = "|cFFFF1A1A"}
local nativeColors, difficultyRGB = {}, {}
for key, color in pairs(difficultyColors) do
    local value = Enum and Enum.RelativeContentDifficulty and Enum.RelativeContentDifficulty[key]
    if value then nativeColors[value] = color end
    local r, g, b = color:match("^|cFF(%x%x)(%x%x)(%x%x)$")
    difficultyRGB[color] = {tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255}
end

-- An uncached quest can report Fair regardless of its actual difficulty.
local function DifficultyColor(id, level)
    if id and C_PlayerInfo and C_PlayerInfo.GetContentDifficultyQuestForPlayer and ReadFlag(HaveQuestData, id) then
        local difficulty = NumberFrom(C_PlayerInfo.GetContentDifficultyQuestForPlayer, id)
        if nativeColors[difficulty] then return nativeColors[difficulty] end
    end
    local delta = level - addon.GetPlayerLevel()
    if delta >= 5 then return difficultyColors.Impossible end
    if delta >= 3 then return difficultyColors.Difficult end
    if delta >= -2 then return difficultyColors.Fair end
    local green = NumberFrom(log.GetTrivialRange) or NumberFrom(GetQuestGreenRange) or 10
    return -delta <= green and difficultyColors.Easy or difficultyColors.Trivial
end

-- Grouped steps color just the level, even for repeatable and event quests.
function addon.GetChainLevelPrefix(id, level, dungeon, outside)
    local prefix = dungeon and ("[%dD]"):format(level) or TitlePrefix(level, TitleTag(id))
    if outside then prefix = prefix:gsub("D%]", "]") end
    return DifficultyColor(id, level) .. prefix .. "|r"
end

local function QuestTypeColor(id, tag)
    if seasonalTitles[id] or (questInfo[id] and questInfo[id].status == "event") then return "|cFF6ce314" end
    if tag == 41 then return "|cFFE35639" end
    if addon.IsRepeatableQuest(id) then return "|cFF21CCE7" end
end

local function LabelText(key)
    return (addon.TranslateQuestLabel and addon.TranslateQuestLabel(key)) or key
end

local function Parentheses(text)
    return LabelText("(") .. text .. LabelText(")")
end

function addon.FormatQuestName(name, id)
    if id then return name .. " " .. Parentheses(id) end
    return name
end

function addon.FormatQuestStyleTitle(name, id, prefix, ink)
    name = addon.FormatQuestName(name, id)
    ink = ink or (addon.JournalColorCodes and addon.JournalColorCodes.questTitle)
    if ink then name = ink .. name .. "|r" end
    if prefix then return prefix .. "|r " .. name, true end
    return name, false
end

function addon.FormatCompactQuestLabel(text, tint)
    if text then return (tint or "|cffeac27a") .. Parentheses(text) .. "|r" end
end

-- Tracker labels are separate from the title used for actions and navigation.
function addon.GetTrackerQuestStatusText(mode, completion, timed, frequency, event)
    if mode == "off" then return end
    local status
    if completion == -1 then
        status = addon.FormatCompactQuestLabel(LabelText("Failed"), "|cFFff0000")
    elseif completion == 1 then
        status = addon.FormatCompactQuestLabel(LabelText("Complete"), "|cFF00ff00")
    end
    if mode == "completion" then return status end
    if mode ~= "all" then
        local kind = frequency or event
        return status or addon.FormatCompactQuestLabel(kind, styleColors[kind])
    end
    status = status or addon.FormatCompactQuestLabel("In Progress", "|cff8adeff")
    if timed and completion ~= -1 then status = status .. " " .. addon.FormatCompactQuestLabel("Timed") end
    if frequency then status = status .. " " .. addon.FormatCompactQuestLabel(frequency, styleColors[frequency]) end
    if event then status = status .. " " .. addon.FormatCompactQuestLabel(event, styleColors[event]) end
    return status
end

function addon.GetQuestStyleTitle(id, name, showLevel, showId, details, focused, level)
    if details then
        -- The tracker, chain list and map may pass a prefixed or bare title.
        local number, plain = name:match("^%[(%d+)[^%]]*%]%s+(.+)$")
        if number then name, level = plain, tonumber(number) end
    end
    local prefix
    if showLevel then
        level = level or addon.GetEffectiveQuestLevel(id)
        if level and level > 0 then
            prefix = DifficultyColor(nil, level) .. (details and TitlePrefix(level) or TitlePrefix(level, TitleTag(id)))
        end
    end
    local colors = addon.JournalColorCodes
    return addon.FormatQuestStyleTitle(name, showId and id, prefix, focused and colors and colors.active)
end

-- Tooltips use the tracker's level-based difficulty even when levels are hidden.
-- Party hovers already supply the log level. Offers fall back to QuestieDB.
function addon.GetQuestTooltipTitle(id, name, showLevel, showId, level)
    level = ReadLevel(level, addon.lastLevelUp)
    if not level then
        local ok, _, current = pcall(LiveQuestTitle, id)
        level = ok and ReadLevel(current, addon.lastLevelUp) or addon.GetEffectiveQuestLevel(id)
    end
    local color = level and level > 0 and DifficultyColor(nil, level)
    local prefix = color and showLevel and (color .. TitlePrefix(level, TitleTag(id)))
    return addon.FormatQuestStyleTitle(name, showId and id, prefix, color)
end

-- Actions can be opened from a plain pin, a colored journal row or the
-- tracker with levels disabled. Prefer the character's current log entry.
function addon.GetQuestActionTitle(entry)
    local id = entry.id
    local ok, name, level = pcall(LiveQuestTitle, id)
    if not ok then name, level = nil, nil end
    name = name or ReadTitle(entry.name) or ReadTitle(entry.text) or ("Quest #" .. id)
    name = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local prefix, plain = name:match("^%[(%d+)[^%]]*%]%s+(.+)$")
    local override = addon.foreverDungeonQuestOverrides[id]
    level = ReadLevel(level, addon.lastLevelUp) or ReadLevel(entry.level, addon.lastLevelUp)
        or (override and override.questLevel) or tonumber(prefix)
    return addon.GetQuestStyleTitle(id, plain or name, true, false, false, addon.displayedQuestFocus == id, level)
end

function addon.GetQuestStyleLabel(id, detail, forOffer, levelShown)
    local _, color, tag, text, event, frequency = addon.GetQuestDisplayType(id)
    local tint = color or "|cffeac27a"
    local token = detail and detail.tag
    local step = token and token:match("^%[(%u+ %d+/%d+)")
    local zone = token and (token:match(" · (.-)%]$") or not step and token:match("^%[(.-)%]$"))
    if detail and detail.optional then step = "Optional step" end
    if forOffer then
        local label = step
        if not label and (levelShown == false or TitleSuffix(tag, text) == "") then
            label = event or tag == correctedTags.PvP and LabelText("PvP") or frequency or zone or text
        end
        return addon.FormatCompactQuestLabel(label, tint)
    end
    local parts = {}
    local function Add(value, ink)
        if value and value ~= "" then parts[#parts + 1] = (ink or tint) .. value .. "|r" end
    end
    Add(text, tag == correctedTags.PvP and styleColors.PvP)
    Add(event, styleColors.Event)
    Add(frequency, styleColors[frequency])
    Add(zone)
    Add(step)
    if #parts > 0 then return table.concat(parts, " · ") end
end

local function FormatTitle(id, name, prefix, showId, state, color)
    if prefix then name = prefix .. " " .. name end
    name = addon.FormatQuestName(name, showId and id)
    if state == 1 then
        name = name .. " |cFF00ff00" .. Parentheses(LabelText("Complete")) .. "|r"
    elseif state == -1 then
        name = name .. " |cFFff0000" .. Parentheses(LabelText("Failed")) .. "|r"
    end
    return color .. name .. "|r"
end

function addon.GetDatabaseQuestTitle(id, showLevel, showId, state)
    local name = ReadTitle(ReadStoredField(id, "name")) or ("[Missing name: " .. id .. "]")
    local level = addon.GetEffectiveQuestLevel(id) or 0
    local tag, text = TitleTag(id)
    local prefix = showLevel and TitlePrefix(level, tag, text)
    local color = QuestTypeColor(id, tag) or DifficultyColor(id, level)
    return FormatTitle(id, name, prefix, showId, state, color)
end

-- Tracker difficulty follows the displayed level, even when WoW has cached
-- a different difficulty for the quest ID. Only enriched rows get type colors.
function addon.GetQuestLogTitle(label, showLevel, showId, compact)
    if not IsReadableTable(label) or not IsQuestID(label.Id) then return "" end
    local id = label.Id
    local name = ReadTitle(label.name) or ("Quest #" .. id)
    local level = ReadLevel(label.level, addon.lastLevelUp) or 0
    local enriched = IsReadableTable(label.enrichment)
    local tag, text
    local suffix = questInfo[id] and label.logSuffix
    if IsSecret(suffix) or type(suffix) ~= "string" then suffix = nil end
    if suffix then
        tag = correctedTags[questInfo[id].tag]
    elseif enriched or showLevel then
        tag, text = TitleTag(id)
    end
    local prefix
    if showLevel then
        prefix = suffix and ("[" .. level .. suffix .. "]") or TitlePrefix(level, tag, text)
    end
    if compact then
        -- Only the tracker uses the second result. Keep the name free of
        -- inline color so focus and hover can tint it separately from the level.
        local color = DifficultyColor(nil, level)
        return prefix and (color .. prefix .. "|r " .. name) or name, difficultyRGB[color]
    end
    local state = label.completionState
    if IsSecret(state) then state = nil end
    if state == nil and not IsSecret(label.IsComplete) then state = NumberFrom(label.IsComplete, label) end
    if state ~= -1 and not IsSecret(label.isComplete) and label.isComplete then state = 1 end
    local color = enriched and QuestTypeColor(id, tag) or DifficultyColor(nil, level)
    return FormatTitle(id, name, prefix, showId, state, color)
end

-- WoW can confirm failure or readiness before Questie refreshes the row.
-- False completion flags alone are inconclusive for deliveries, source items,
-- finished objectives and the first log update after a loading screen.
-- The second result is true only when WoW confirms a successful outcome.
-- The third indicates whether a summary can wait for the next log event.
local function ReadQuestState(id, quest)
    if not IsQuestID(id) then return 0 end
    local failed = ReadFlag(log.IsFailed, id)
    if failed then return -1, nil, true end
    local complete = ReadFlag(log.IsComplete, id)
    local turnIn = complete or ReadFlag(log.ReadyForTurnIn, id)
    if failed == false and turnIn then return 1, true, true end
    local verified = (not log.IsFailed or failed ~= nil) and
        (turnIn or ((not log.IsComplete or complete ~= nil) and (not log.ReadyForTurnIn or turnIn ~= nil)))

    local state = quest and quest.IsComplete and quest:IsComplete()
    if IsSecret(state) then state, verified = nil, false end
    if quest and (IsSecret(quest.isComplete) or (quest.IsComplete and state == nil)) then verified = false end
    if state == -1 then
        -- A reaccepted quest may still have the old failure in Questie.
        if failed == false and complete == false and turnIn == false then
            local loaded = HaveQuestData or log.HaveQuestData
            if not loaded or ReadFlag(loaded, id) then return 0, nil, true end
            verified = false
        end
        return -1, nil, verified
    end
    if turnIn then return 1, true, verified end
    local status = state == 1 or (quest and not IsSecret(quest.isComplete) and quest.isComplete)
    local resolved, pending = addon.ResolveDeliveryState(id, quest, status and 1 or 0)
    return resolved, nil, verified and not pending
end

-- The two lists can retry without a private record. The party tooltip
-- needs to detect a failed read and preserve Blizzard's existing heading.
function addon.GetQuestLogState(id, quest, allowNativeFallback)
    if quest and allowNativeFallback then
        local ok, state, ready = pcall(ReadQuestState, id, quest)
        if ok then return state, ready, quest end
        quest = nil
    end
    local state, ready = ReadQuestState(id, quest)
    return state, ready
end

function addon.GetAcceptedQuestState(id, source)
    local ok, state, _, verified = pcall(ReadQuestState, id, source)
    if not ok then return 0, false end
    return state, verified
end

-- Only the map can use a native target without Questie's matching record.
-- Recheck the index because a log rebuild can move another quest into it.
function addon.IsActiveQuestForMap(id, quest)
    if not log.IsFailed or not (log.IsComplete or log.ReadyForTurnIn) then return false end
    if quest then
        local original = quest.enrichment
        if IsSecret(original) or (original ~= nil and (not IsReadableTable(original)
            or IsSecret(original.Id) or original.Id ~= id)) then return false end
    end
    if log.GetLogIndexForQuestID and log.GetInfo then
        local ok, row = pcall(LiveQuestEntry, id)
        if not ok or not row then return false end
    end
    local state, verified = addon.GetAcceptedQuestState(id, quest)
    return verified and state == 0
end

-- The chain list and map must agree even if the tracker hasn't refreshed.
-- Only keep native observations for accepted quests we've actually visited.
local turnIns, recovering = {}, {}

function addon.ResetQuestTurnIn(id)
    if IsQuestID(id) then turnIns[id], recovering[id] = nil, nil end
end

function addon.ProtectQuestTurnIns()
    for id in pairs(turnIns) do recovering[id] = true end
end

local function ReadTurnIn(id, previous)
    local failed = ReadFlag(log.IsFailed, id)
    if failed then return {ready = false} end
    local complete = ReadFlag(log.ReadyForTurnIn, id) or ReadFlag(log.IsComplete, id)
    if complete then return {ready = true} end
    if failed == nil or complete == nil then return end
    local rows, hasRows, slots = addon.ReadLoadedObjectives(id, true)
    if not rows then return end
    -- A delivery can have no objectives. Blank rows are different (e.g.
    -- Test of Faith), and rows can disappear briefly during a zone change.
    -- A positive native flag may have skipped the row read. In that case
    -- an empty list alone cannot confirm recovery from a loading screen.
    if not hasRows then
        if previous and previous.hasRows then return end
        local delivery, item, pending = addon.GetDeliveryState(id, rows)
        if pending or (item and delivery == nil) then return end
        -- A confirmed delivery has independent evidence even after zoning.
        if delivery ~= nil then return {hasRows = false, ready = delivery == 1} end
        if recovering[id] and previous and previous.hasRows == nil then return end
    end
    local sequenced = IsQuestSequenced and IsQuestSequenced(id)
    if IsSecret(sequenced) then return end
    -- On Forever, visible rows may finish early or stay full after banking
    -- an item. Only infer readiness for deliveries and explicit blank slots.
    local state = {hasRows = hasRows, ready = not sequenced and not hasRows}
    local visible, finished = 0, true
    if hasRows then state.counts, state.finished = {}, {} end
    for index, row in pairs(rows) do
        local count = row.numFulfilled
        if IsSecret(count) or (count ~= nil and type(count) ~= "number")
            or IsSecret(row.finished) or type(row.finished) ~= "boolean" then return end
        state.counts[index] = count
        visible = visible + 1
        state.finished[index] = row.finished
        finished = finished and row.finished
    end
    if not sequenced and slots and visible > 0 and visible < slots then state.ready = finished end
    -- Reject stale counts and missing steps only while the zone reloads.
    if recovering[id] and previous.ready and not state.ready then return end
    if recovering[id] and previous.hasRows then
        for index, count in pairs(previous.counts) do
            if state.counts[index] and state.counts[index] < count then return end
        end
        if not sequenced then
            for index, wasFinished in pairs(previous.finished) do
                if not rows[index] and (not wasFinished or (slots and index <= slots)) then return end
            end
        end
    end
    return state
end

-- Call only for a quest already known to be in the character's log.
function addon.IsQuestReadyForTurnIn(id)
    if not IsQuestID(id) then return false end
    local previous = turnIns[id]
    local ok, state = pcall(ReadTurnIn, id, previous)
    if not ok or not state then return previous ~= nil and previous.ready end
    turnIns[id], recovering[id] = state, nil
    return state.ready
end

-- Finish recovery while the journal is closed, before the next genuine
-- decrease (for example, banking a quest item). No polling or full log scan.
function addon.RecoverQuestTurnIns()
    for id in pairs(recovering) do
        if addon.IsQuestInLog(id) then addon.IsQuestReadyForTurnIn(id) end
    end
end

local function LabelCompletion(label)
    return label.completionState
end

-- A hover can precede the tracker refresh. Read only the hovered log row,
-- then fill missing fields from the display snapshot and corrected database.
function addon.GetPartyQuestLabel(id, source, state)
    local ok, name, level = pcall(LiveQuestTitle, id)
    if not ok then name, level = nil, nil end
    return {
        Id = id, name = name or ReadTitle(addon.GetTrackerDisplayField(source, "name")) or ReadTitle(ReadStoredField(id, "name")),
        level = ReadLevel(level, addon.lastLevelUp) or ReadLevel(addon.GetTrackerDisplayField(source, "level"), addon.lastLevelUp)
            or addon.GetEffectiveQuestLevel(id),
        completionState = state, IsComplete = LabelCompletion, isComplete = state == 1,
        enrichment = addon.GetTrackerDisplayField(source, "enrichment"),
    }
end

-- Resolve once per displayed row. Keep the numeric and additional completion
-- flags in sync without changing the source record.
function addon.UpdateQuestLogLabelState(label)
    local state, _, source = addon.GetQuestLogState(label.Id, label.source, true)
    label.IsComplete, label.completionState, label.isComplete = LabelCompletion, state, state == 1
    return state, source
end

-- A saved filter needs proof that no quest is missing. Read-only callers
-- can still use the visible IDs when the client cannot report a total.
function addon.GetJournalQuestLogIDs(requireComplete)
    if log.GetInfo then
        local ok, ids, complete = pcall(ReadQuestIDs)
        if ok and (complete or not requireComplete) then return ids end
    end
end

-- Keep only native values needed to compare two observations. Questie can
-- normalize the displayed counters on completion, and the client reuses rows.
local function ReadProgress(id, previous)
    if HaveQuestData then
        local loaded = HaveQuestData(id)
        if IsSecret(loaded) or not loaded then return end
    end
    local failed = log.IsFailed(id)
    if IsSecret(failed) or type(failed) ~= "boolean" then return end
    if failed then return {failed = true} end

    local complete = log.IsComplete(id)
    if IsSecret(complete) or type(complete) ~= "boolean" then return end
    local rows = log.GetQuestObjectives(id)
    if not IsReadableTable(rows) then return end
    -- During a zone change the client can temporarily return no rows at all.
    if not complete and #rows == 0 and previous and previous.objectives and next(previous.objectives) then return end
    local objectives, allFinished = {}, true
    for index, row in ipairs(rows) do
        if not IsReadableTable(row) or IsSecret(row.text) or type(row.text) ~= "string" then return end
        -- Empty placeholder rows must not shift later objectives to a different index.
        if row.text ~= "" then
            local kind, finished, count = row.type, row.finished, row.numFulfilled
            if IsSecret(kind) or IsSecret(finished) or IsSecret(count) then return end
            if type(kind) ~= "string" or type(finished) ~= "boolean"
                or (count ~= nil and type(count) ~= "number") then return end
            if not finished then allFinished = false end
            objectives[index] = {type = kind, finished = finished, count = count}
        end
    end
    -- Some quests report completion a frame after the last row. Count that
    -- once, while letting sequenced quests advance to another objective stage.
    if not complete and allFinished and next(objectives) then
        local sequenced = IsQuestSequenced and IsQuestSequenced(id)
        if IsSecret(sequenced) then return end
        complete = not sequenced
    end
    return {complete = complete, objectives = objectives}
end

function addon.ReadQuestProgress(id, previous)
    local ok, progress = pcall(ReadProgress, id, previous)
    if ok then return progress end
end

function addon.HasQuestProgress(previous, current)
    if not previous or previous.failed or current.failed then return false end
    if current.complete and not previous.complete then return true end
    for index, row in pairs(current.objectives) do
        local old = previous.objectives[index]
        if old and old.type == row.type and not old.finished
            and (row.finished or (old.count and row.count and row.count > old.count)) then
            return true
        end
    end
    return false
end
