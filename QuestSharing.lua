local _, addon = ...
local log = C_QuestLog or {}

local activeBatch
local events = addon.CreateFrame("Frame", "QuestSharingEvents")

local function RefreshSharePrompt()
    local details = addon.QuestDetails
    if details:IsShown() and (details.questList == true or details:IsQuestPage()) then details:UpdateKeyHint() end
end

local function IsSecret(value)
    return issecretvalue and issecretvalue(value)
end

local function SelectedQuest()
    local ok, id = pcall(log.GetSelectedQuest)
    if not ok or IsSecret(id) then return end
    if id == nil then return 0 end
    if type(id) == "number" and id >= 0 then return id end
end

local function HasLiveRow(id)
    local index = log.GetLogIndexForQuestID(id)
    if IsSecret(index) or type(index) ~= "number" or index <= 0 or index % 1 ~= 0 then return false end
    local row = log.GetInfo(index)
    return not IsSecret(row) and type(row) == "table" and not (issecrettable and issecrettable(row))
        and not IsSecret(row.isHeader) and not row.isHeader and not IsSecret(row.questID) and row.questID == id
end

-- Sharing and abandonment both act on the selected log entry. Never
-- restore over a newer selection made by another callback.
local function WithSelectedQuest(id, action, batch)
    local previous = SelectedQuest()
    if previous == nil then return false end
    local ok, result = pcall(function()
        if not HasLiveRow(id) or InCombatLockdown() then return false end
        if previous ~= id then
            local changed = log.SetSelectedQuest(id)
            if IsSecret(changed) or changed == false then return false end
        end
        if SelectedQuest() ~= id or not HasLiveRow(id) or InCombatLockdown() then return false end
        return action(id, batch)
    end)
    if previous ~= id and not InCombatLockdown() and SelectedQuest() == id then
        pcall(log.SetSelectedQuest, previous)
    end
    return ok and result
end

local function CheckOrShareQuest(id, batch)
    local eligible
    if log.IsPushableQuest then
        eligible = log.IsPushableQuest(id)
    else
        eligible = GetQuestLogPushable()
    end
    if IsSecret(eligible) or not eligible or (log.IsPushableQuest and eligible ~= true) then return false end
    if not batch then return true end
    if not HasLiveRow(id) or SelectedQuest() ~= id or activeBatch ~= batch
        or InCombatLockdown() or not IsInGroup() then return false end
    local sent = QuestLogPushQuest()
    return not IsSecret(sent) and sent ~= false
end

function addon.CanRequestAbandon(id)
    if not (addon.IsQuestInLog(id) and not InCombatLockdown() and log.CanAbandonQuest
        and log.GetSelectedQuest and log.SetSelectedQuest and log.GetInfo and log.GetLogIndexForQuestID
        and log.SetAbandonQuest and log.GetAbandonQuest and log.GetAbandonQuestItems
        and StaticPopup_Show and StaticPopup_Visible) then return false end
    local ok, allowed = pcall(log.CanAbandonQuest, id)
    return ok and not IsSecret(allowed) and allowed == true
end

local function AbandonPopupOpen()
    return StaticPopup_Visible("ABANDON_QUEST") or StaticPopup_Visible("ABANDON_QUEST_WITH_ITEMS")
end

local function PrepareAbandonConfirmation(id)
    local title = addon.GetLiveQuestTitle(id)
    if not title or not addon.CanRequestAbandon(id) or AbandonPopupOpen() or SelectedQuest() ~= id then return false end
    -- WoW remembers this ID independently of the visible log selection.
    -- Only Blizzard's confirmation dialog can actually remove the quest.
    local marked = log.SetAbandonQuest()
    if IsSecret(marked) or marked == false then return false end
    local target = log.GetAbandonQuest()
    if IsSecret(target) or target ~= id then return false end
    local items = log.GetAbandonQuestItems()
    if IsSecret(items) or (items ~= nil and (type(items) ~= "table"
        or (issecrettable and issecrettable(items)))) then return false end
    local names = {}
    local getItem = C_Item and C_Item.GetItemInfo or GetItemInfo
    for _, item in ipairs(items or {}) do
        if IsSecret(item) or type(item) ~= "number" or item <= 0 then return false end
        local name = getItem and getItem(item)
        if IsSecret(name) then return false end
        -- A cold item cache must never turn an item warning into a plain prompt.
        names[#names + 1] = type(name) == "string" and name ~= "" and name or ("Item #" .. item)
    end
    -- Refuse incomplete warnings if the returned list has gaps.
    for index in pairs(items or {}) do
        if IsSecret(index) or not names[index] then return false end
    end
    if SelectedQuest() ~= id then return false end
    return {title = title, items = #names > 0 and table.concat(names, ", ") or nil}
end

function addon.RequestQuestAbandon(id)
    if not addon.CanRequestAbandon(id) or AbandonPopupOpen() then return false end
    local prompt = WithSelectedQuest(id, PrepareAbandonConfirmation)
    local frame = QuestLogExFrame or ClassicQuestLog or QuestLogFrame
    if not InCombatLockdown() and frame and frame:IsShown() and QuestLog_Update then QuestLog_Update() end
    -- Restoring the previous selection and refreshing an open log can both
    -- run callbacks. Verify the pending ID only after those have finished.
    if not prompt or not addon.CanRequestAbandon(id) or addon.GetLiveQuestTitle(id) ~= prompt.title
        or AbandonPopupOpen() then return false end
    local ok, target = pcall(log.GetAbandonQuest)
    if not ok or IsSecret(target) or target ~= id then return false end
    if prompt.items then
        return StaticPopup_Show("ABANDON_QUEST_WITH_ITEMS", prompt.title, prompt.items) ~= nil
    end
    return StaticPopup_Show("ABANDON_QUEST", prompt.title) ~= nil
end

function addon.CanShareQuest(id)
    if not (addon.IsQuestInLog(id) and not InCombatLockdown() and IsInGroup()
        and log.GetSelectedQuest and log.SetSelectedQuest and log.GetInfo
        and log.GetLogIndexForQuestID and QuestLogPushQuest) then return false end
    if log.IsPushableQuest then
        local ok, eligible = pcall(log.IsPushableQuest, id)
        return ok and not IsSecret(eligible) and eligible == true
    end
    return GetQuestLogPushable and WithSelectedQuest(id, CheckOrShareQuest)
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
    if not WithSelectedQuest(id, CheckOrShareQuest, batch) then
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
