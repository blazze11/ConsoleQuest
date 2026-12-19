local _, addon = ...
local trackerUtils = QuestieLoader:ImportModule("TrackerUtils")

local activeBatch
local events = addon.CreateFrame("Frame", "QuestSharingEvents")

local function RefreshSharePrompt()
    local details = addon.QuestDetails
    if details:IsShown() and (details.questList == true or details:IsQuestPage()) then details:UpdateKeyHint() end
end

function addon.CanShareQuest(id)
    return id and addon.IsQuestInLog(id) and not InCombatLockdown()
        and trackerUtils.CanShareQuest and trackerUtils.ShareQuest and trackerUtils.CanShareQuest(id)
end

function addon.GetDungeonShareQuests(route)
    local ids, seen = {}, {}
    for _, id in ipairs(route or {}) do
        if not seen[id] and addon.CanShareQuest(id) then
            seen[id] = true
            ids[#ids + 1] = id
        end
    end
    return ids
end

function addon.CancelQuestSharing(reason)
    if not activeBatch then return end
    activeBatch = nil
    RefreshSharePrompt()
    print("Console Quest: Sharing stopped. " .. reason)
end

local function GetShareRecipients()
    local members = {}
    local raid = IsInRaid()
    local count = raid and GetNumGroupMembers() or GetNumSubgroupMembers()
    for index = 1, count do
        local unit = (raid and "raid" or "party") .. index
        if not UnitIsUnit(unit, "player") then
            local name = GetUnitName(unit, true)
            if name then members[name] = true end
        end
    end
    return members
end

function addon.CanStartQuestShare(id)
    return not activeBatch and addon.CanShareQuest(id) and next(GetShareRecipients()) ~= nil
end

local function SelectedQuest()
    if not (C_QuestLog and C_QuestLog.GetSelectedQuest and C_QuestLog.SetSelectedQuest) then return end
    local ok, id = pcall(C_QuestLog.GetSelectedQuest)
    if not ok or (issecretvalue and issecretvalue(id)) then return end
    if id == nil then return 0 end
    if type(id) == "number" then return id end
end

local function ShareNextQuest(batch)
    if activeBatch ~= batch then return end
    if InCombatLockdown() or not IsInGroup() then
        addon.CancelQuestSharing("Join a group and share again out of combat.")
        return
    end
    local id
    repeat
        batch.index = batch.index + 1
        id = batch.ids[batch.index]
    until not id or addon.CanShareQuest(id)
    if not id then
        activeBatch = nil
        RefreshSharePrompt()
        print(("Console Quest: Sharing finished. %d quests offered."):format(batch.sent))
        return
    end
    local pending = GetShareRecipients()
    if not next(pending) then
        addon.CancelQuestSharing("No party members are available.")
        return
    end
    local request = {pending = pending}
    batch.request = request
    -- Questie temporarily selects the offered quest. A failed push can
    -- interrupt its restore step, and no response will advance our queue.
    local previous = SelectedQuest()
    local ok, result = pcall(trackerUtils.ShareQuest, id)
    if not ok or result == false then
        if previous and previous ~= id and not InCombatLockdown() and SelectedQuest() == id then
            pcall(C_QuestLog.SetSelectedQuest, previous)
        end
        if activeBatch == batch then addon.CancelQuestSharing("Could not share the quest. Try again.") end
        return
    end
    if activeBatch ~= batch then return end
    batch.sent = batch.sent + 1
    -- Stop on a missing response so the next quest cannot overwrite an outstanding offer.
    C_Timer.After(65, function()
        if activeBatch == batch and batch.request == request then
            addon.CancelQuestSharing("Timed out waiting for party responses.")
        end
    end)
end

function addon.ShareQuests(ids)
    if activeBatch then
        print("Console Quest: Quest sharing is already in progress.")
        return
    end
    local eligible, seen = {}, {}
    for _, id in ipairs(ids or {}) do
        if not seen[id] and addon.CanShareQuest(id) then
            seen[id] = true
            eligible[#eligible + 1] = id
        end
    end
    if #eligible == 0 then
        print("Console Quest: No shareable quests in your log.")
        return
    end
    activeBatch = {ids = eligible, index = 0, sent = 0}
    RefreshSharePrompt()
    ShareNextQuest(activeBatch)
end

local function MatchResponse(message, key)
    local template = _G[key]
    if type(template) ~= "string" then return end
    local marker = template:find("%s", 1, true)
    if not marker then return message == template and true or nil end
    local prefix, suffix = template:sub(1, marker - 1), template:sub(marker + 2)
    if message:sub(1, #prefix) ~= prefix then return end
    if #suffix > 0 and message:sub(-#suffix) ~= suffix then return end
    local name = message:sub(#prefix + 1, #message - #suffix)
    return name
end

local function ResolveRecipient(pending, name)
    if pending[name] then return name end
    local found
    for member in pairs(pending) do
        local shortName = Ambiguate and Ambiguate(member, "short") or member:match("^[^-]+")
        if shortName == name then
            if found then return end
            found = member
        end
    end
    return found
end

events:RegisterEvent("CHAT_MSG_SYSTEM")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:SetScript("OnEvent", function(_, event, message)
    local batch = activeBatch
    if not batch then
        if event == "GROUP_ROSTER_UPDATE" then RefreshSharePrompt() end
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then
        addon.CancelQuestSharing("Combat started.")
    elseif event == "GROUP_ROSTER_UPDATE" then
        addon.CancelQuestSharing("The group changed. Share again when everyone is ready.")
    elseif event == "CHAT_MSG_SYSTEM" and type(message) == "string"
        and not (issecretvalue and issecretvalue(message)) then
        if MatchResponse(message, "ERR_QUEST_PUSH_BUSY_S") then
            addon.CancelQuestSharing("A party member is busy. Share again when everyone is ready.")
            return
        end
        for key in pairs(_G) do
            if type(key) == "string" and key:match("^ERR_QUEST_PUSH_")
                and key ~= "ERR_QUEST_PUSH_SUCCESS_S" and key ~= "ERR_QUEST_PUSH_SHARING_S" then
                local name = MatchResponse(message, key)
                if name then
                    local request = batch.request
                    local member = request and ResolveRecipient(request.pending, name)
                    if member then
                        request.pending[member] = nil
                        if not next(request.pending) then
                            batch.request = nil
                            C_Timer.After(1, function() ShareNextQuest(batch) end)
                        end
                    end
                    return
                end
            end
        end
    end
end)
