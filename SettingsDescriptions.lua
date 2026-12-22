local _, addon = ...

-- Keys are the row labels in the Field Journal settings. Mode tables use the
-- same values as the row, before any color codes or icons are applied.
local descriptions = {
    ["Tracker"] = "Choose how the field tracker looks and how your quests are organized.",
    ["Mouse Bindings"] = "Choose what clicks do on quests and tracker headers.",
    ["Dungeons"] = "Choose which dungeon quests and run details appear in your tracker.",
    ["Journal & Map"] = "Set how the journal, map cursor, and waypoints behave.",
    ["NPC Tooltips"] = "Choose what quest details appear on NPCs, clickable objects and items.",
    ["Map Tooltips"] = "Choose what quest pins show under the cursor and in pan mode. Hold Shift to expand a cursor tooltip.",
    ["Quest Object Nameplates"] = "Choose what appears above objects you need for quests.",
    ["XP Tracker"] = "Choose which XP estimates appear in the Field Journal.",
    ["Reset all window positions"] = "Return the tracker, journal, and detail windows to their default positions.",

    ["Appearance & Layout"] = "Adjust the tracker’s size, text, position, and background.",
    ["Sort quests by"] = {
        Zone = "Group tracked quests under their zone names.",
        Level = "List lower-level quests first.",
        Progress = "List quests closest to completion first.",
        Nearest = "List quests with the nearest known objective or turn-in first.",
    },
    ["Quest status text"] = {
        Off = "Keep the quest icons and hide status text.",
        ["Completion only"] = "Show Complete or Failed after the quest name.",
        Compact = "Show Complete or Failed first. Otherwise show Weekly, Repeatable or Event when applicable.",
        All = "Show every applicable label, including In Progress and Timed.",
    },
    ["Auto-focus on quest progress"] = "Focus a tracked quest when you make progress on it.",
    ["Auto-collapse completed quests"] = "Fold a quest’s objectives when it’s ready to turn in. Timed quests stay open.",
    ["Show party progress tooltips"] = "Show Questie party progress on mouse hover. Tracker Controls and Details are unaffected.",
    ["In combat"] = {
        ["Keep visible"] = "Keep the tracker open with its current sections.",
        Minimize = "Collapse the selected section during combat.",
        Hide = "Hide the tracker until combat ends.",
    },
    ["Minimize section"] = function(section) return "Collapse " .. section .. " when combat starts." end,
    ["Reset Tracker"] = "Restore tracker behavior, appearance, and position to their defaults.",

    ["Size & Text"] = "Adjust the tracker’s dimensions and the size of each kind of text.",
    ["Width"] = "Make the tracker wider or narrower.",
    ["Max height"] = "Set how tall the tracker can grow before you need to scroll.",
    ["Header"] = "Resize the “All objectives” heading at the top.",
    ["Category headings"] = "Resize section headings such as “Quests” and “Tracked Chains.”",
    ["Quest names"] = "Resize quest titles in the tracker.",
    ["Objectives"] = "Resize the objective text beneath each quest.",
    ["Position"] = "Choose where the tracker sits and whether you can drag it.",
    ["Lock tracker position"] = {
        [true] = "Keep the tracker in place when you drag its header.",
        [false] = "Drag the tracker by its header to move it.",
    },
    ["Anchor corner"] = function(corner) return "Position the tracker relative to the " .. corner:lower() .. " corner of your screen." end,
    ["Horizontal offset"] = "Set the gap between the tracker and the left or right screen edge.",
    ["Vertical offset"] = "Set the gap between the tracker and the top or bottom screen edge.",
    ["Background & Border"] = "Adjust the panel behind the tracker text.",
    ["Show background"] = "Show a shaded panel behind the tracker text.",
    ["Background opacity"] = "Set how much of the world shows through the panel and its border.",
    ["Show border"] = "Outline the tracker when its background is visible.",
    ["Reset Size & Text"] = "Restore the default tracker dimensions and text sizes.",
    ["Reset tracker position"] = "Return the tracker to the top right and lock it in place.",
    ["Reset Background & Border"] = "Restore the default background, opacity, and border.",
    ["Reset Appearance & Layout"] = "Restore the tracker’s size, text, position, background, and border.",

    ["Quest Rows"] = "Assign clicks to actions on individual quests.",
    ["Open Quest Details"] = "Read the selected quest’s objectives and rewards.",
    ["Open Quest Actions"] = "Open the list of actions available for this quest.",
    ["Toggle objectives"] = "Expand or collapse the objectives beneath this quest.",
    ["Show on map"] = "Open the map at this quest’s objective or turn-in.",
    ["Toggle quest focus"] = "Focus this quest, or clear focus if it’s already focused.",
    ["Hide quest"] = "Remove the quest from the tracker. It stays in your quest log.",
    ["Tracker Headers"] = "Assign clicks to tracker section headings.",
    ["Expand / collapse"] = "Show or hide the rows beneath this heading.",
    ["Open Field Journal"] = "Open the Field Journal from a tracker heading.",
    ["Reset Mouse Bindings"] = "Restore the default clicks for both quests and headers.",

    ["Auto-select current dungeon"] = "When you open Dungeon Overview, go straight to the dungeon you’re in.",
    ["Track current dungeon quests"] = "Filter the tracker to quests for your dungeon while you’re inside.",
    ["Hide completed dungeon quests"] = "Hide quests you’ve already turned in from the dungeon quest list.",
    ["Show dungeon run tracker"] = "Show the run timer and boss progress in the field tracker.",
    ["Reset Dungeons"] = "Restore the default dungeon quest and run tracker settings.",

    ["Reopen journal after combat"] = "If combat closes your journal, reopen it three seconds after combat ends.",
    ["Skip Questie objectives with map cursor"] = "Let the controller cursor move past Questie objective pins without stopping on them.",
    ["Start at"] = {
        Player = "Start pan mode at your character’s position.",
        ["Current view"] = "Start pan mode where you’re already looking.",
        ["Selected pin"] = "Start pan mode at the selected pin when one is available.",
    },
    ["Zone banner"] = "Show the banner at the top of the world map. Turning it off keeps your choices below.",
    ["Zone text"] = "Show the zone name and level range when available.",
    ["Quest counts"] = "Show how many quests in this zone are active or ready to turn in.",
    ["Player coordinates"] = "Show your position beside the arrow in the zone banner.",
    ["Cursor coordinates"] = "Show the crosshair position beside the diamond in pan mode.",
    ["Waypoint provider"] = {
        Blizzard = "Place quest waypoints on the Blizzard map.",
        TomTom = "Send quest waypoints to TomTom when it’s available.",
        Both = "Send quest waypoints to both Blizzard and TomTom when available.",
    },
    ["Reset Journal & Map"] = "Restore the default journal, map, and waypoint settings.",

    ["Quest XP"] = "Add XP to matching quest titles. Estimated rewards are marked.",
    ["Chain and dungeon tags"] = "Show the quest’s step in a chain or its dungeon abbreviation.",
    ["Show in combat"] = "Add details during combat when WoW makes the quest readable.",
    ["Show in instances"] = "Add details in instances when WoW makes the quest readable.",
    ["Quest offers"] = "Add details to quests offered by NPCs, objects and quest-starting items.",
    ["Turn-ins"] = "Add details to quests you can hand in to an NPC or object.",
    ["Active objectives"] = "Add details to your active quests on NPCs, objects and items.",
    ["Reset NPC Tooltips"] = "Restore XP and tags for all quest types, including in combat. Leave instances off.",

    ["Group nearby pins"] = "Group nearby quests on Questie pins. WoW and OpenMap pins group only when expanded with Shift or pan RT.",
    ["Quest giver names"] = "Show the name above quests offered or completed at the same location.",
    ["Objective progress"] = "Show progress on active quests, including available party counts.",
    ["Party progress"] = {
        Questie = "Follow Questie’s party objective setting when progress is visible.",
        On = "Include available party counts when progress is visible.",
        Off = "Show only your own progress.",
    },
    ["Quest descriptions"] = "Show objective text on pickups, turn-ins and WoW or OpenMap quest pins.",
    ["Targets and levels"] = "Show objective targets and known creature levels above your progress.",
    ["Money"] = "Show coin rewards for the quest and any follow-ups.",
    ["Reputation"] = "Show faction rewards on pickups, turn-ins and WoW or OpenMap quest pins.",
    ["Next in chain"] = {
        Questie = "Use Questie’s settings for follow-ups on offers, turn-ins and active quests.",
        On = "Show eligible follow-ups, including those for active quests.",
        Off = "Hide follow-up quests.",
    },
    ["Breadcrumb quests"] = {
        Questie = "Use Questie’s setting for quests that lead you to this quest.",
        On = "Show eligible quests that lead you to this offer or turn-in.",
        Off = "Hide breadcrumb quests.",
    },
    ["Reset Map Tooltips"] = "Restore grouping and all details. Let Questie choose party progress, follow-ups and breadcrumbs.",

    ["Show nameplates"] = "Show a label over the quest object you’re targeting.",
    ["Object name"] = "Show the object’s name above its quest details.",
    ["Object name size"] = "Resize the object’s name.",
    ["Quest details"] = {
        ["Title + progress"] = "Show the quest title and objective count when available.",
        ["Title only"] = "Show the quest title beneath the object’s name.",
        ["Progress only"] = "Show just the objective count, such as 2/5.",
        Off = "Hide the quest details line.",
    },
    ["Quest details size"] = "Resize the quest title and objective count.",
    ["Out-of-range opacity"] = "Set how visible the text is when the object is out of reach.",
    ["Show progress bar"] = "Show a filling bar during timed interactions with quest objects.",
    ["Show countdown"] = "Show the time left on the interaction, even if the bar is hidden.",
    ["Countdown text size"] = "Resize the time shown during a timed interaction.",
    ["Reset Quest Object Nameplates"] = "Restore the default nameplate text, opacity, bar, and countdown settings.",

    ["Show XP tracker"] = "Show your level and XP progress in the Field Journal.",
    ["Show rested XP"] = "Show how much rested XP you have left.",
    ["Show quest XP forecasts"] = "Compare XP from ready turn-ins with XP from all quests in your log.",
    ["Show XP/hour"] = "Show your average XP earned per hour this session.",
    ["Show time to level"] = "Estimate when you’ll level up at your current XP pace.",
    ["Reset XP Tracker"] = "Restore the default XP display. Your session totals stay intact.",
}

function addon.GetSettingDescription(choice, value)
    local text = choice.description or descriptions[choice[1]]
    if type(text) == "function" then return text(value) end
    if type(text) == "table" then return text[value] end
    return text
end
