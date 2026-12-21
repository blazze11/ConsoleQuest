local _, addon = ...

-- WoW calls the Forever project Camelot. Check once before the UI modules load.
addon.isForever = type(WOW_PROJECT_ID) == "number" and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT

-- /tinspect UIParent lists the top-level frames. This directory also exposes
-- nested and parentless frames without changing their real parents or visibility.
local directory = CreateFrame("Frame", "ConsoleQuestFrames", UIParent)
local counts = {}
-- ForeverReadout looks up the three visible tooltips by their old globals.
-- Keep earlier frame references valid while GetName() reports the new names.
local legacy = {
    FieldTracker = "QuestieFieldJournalTracker",
    MapPanTooltip = "QuestieControllerDetailsPanTooltip",
    MapPanQuestLogTooltip = "QuestieControllerDetailsPanQuestLogTooltip",
    RewardTooltip = "QuestieControllerDetailsRewardTooltip",
    RewardTextSource = "QuestieControllerDetailsRewardTextSource",
    MapCursorBindings = "QuestieControllerDetailsMapCursorBindings",
}

function addon.CreateFrame(kind, role, parent, template)
    local base = "ConsoleQuest" .. role
    local n = (counts[base] or 0) + 1
    local name = n == 1 and base or base .. n
    local frame = CreateFrame(kind, name, parent, template)
    counts[base], directory[name] = n, frame
    if n == 1 and legacy[role] then _G[legacy[role]] = frame end
    return frame
end
