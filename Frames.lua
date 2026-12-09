local _, addon = ...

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
