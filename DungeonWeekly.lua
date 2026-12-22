local _, addon = ...
local weeklies = addon.foreverDungeonWeeklies
local questData = addon.QuestData

local function CurrentWeekly()
    for id in pairs(weeklies) do
        local active = C_QuestLog.IsOnQuest(id)
        if not (issecretvalue and issecretvalue(active)) and active then return id end
    end
    local offer = QuestieControllerDetailsWeeklyOffer
    if type(offer) == "table" and weeklies[offer.id] and type(offer.expires) == "number"
        and GetServerTime() < offer.expires then
        return offer.id
    end
end

function addon.GetDungeonWeeklyQuests(dungeonId)
    local id = CurrentWeekly()
    local weekly = weeklies[id]
    local objective = weekly and weekly.objectives[dungeonId]
    if not objective then return {} end
    return {{
        id = id, text = questData.Quest(id, "name") or weekly.name, status = "Weekly", objective = objective,
    }}
end

local function IsWeekly(id)
    return not (issecretvalue and issecretvalue(id)) and weeklies[id] ~= nil
end

local function OfferedWeekly(event)
    if event == "QUEST_DETAIL" then
        return GetQuestID()
    elseif event == "QUEST_GREETING" then
        for index = 1, GetNumAvailableQuests() do
            local id = select(5, GetAvailableQuestInfo(index))
            if IsWeekly(id) then return id end
        end
    else
        for _, quest in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do
            if IsWeekly(quest.questID) then return quest.questID end
        end
    end
end

local events = addon.CreateFrame("Frame", "DungeonWeeklyEvents")
for _, event in ipairs({"GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL", "QUEST_ACCEPTED", "QUEST_TURNED_IN"}) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event, id, questId)
    if event == "QUEST_ACCEPTED" then
        -- Classic clients can pass a quest log index before the ID.
        id = questId or id
    elseif event ~= "QUEST_TURNED_IN" then
        id = OfferedWeekly(event)
    end
    if not IsWeekly(id) then return end

    if event == "QUEST_TURNED_IN" then
        QuestieControllerDetailsWeeklyOffer = nil
    else
        local remaining = C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset
            and C_DateAndTime.GetSecondsUntilWeeklyReset()
        if remaining and remaining > 0 then
            QuestieControllerDetailsWeeklyOffer = {id = id, expires = GetServerTime() + remaining}
        else
            QuestieControllerDetailsWeeklyOffer = nil
        end
    end

    local card = addon.QuestDetails
    if card and card:IsShown() and (card.dungeon or (card.bossRows and addon.GetBossSortMode() == "Quest priority")) then
        card:Refresh()
    end
end)
