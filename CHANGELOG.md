# Console Quest changelog

## 1.2.0 — Unreleased

- The tracker and Field Journal can show quests from WoW’s quest log while Questie’s tracker is still loading. Console Quest requires **Questie** and a version of **QuestieDB** that supports **contract 6**.
- Under **Addon Settings**, preview **NPC Tooltips** and **Map Tooltips**. Choose where to show quest XP and which details to include on map pins.
- In **R3** pan mode, aim at a quest pin and press **LT** for a quick look or **RT** for an expanded tooltip. Depending on your settings, it can show quest descriptions, rewards, and eligible follow-up quests.
- Fixed **LT** and **RT** taps triggering gameplay actions behind the world map in controller cursor mode.
- **Quest Details** marks quests ready to turn in with a gold question mark and handed-in quests with a green check. Completed instructions appear in green without reset counters.
- **Show on map** skips markers for finished objectives when the quest log confirms the targets. **Nearest** sorts ready quests by distance to the turn-in.
- Expanded timed quests show a live countdown. The tracker remembers expanded sections and quest chains across reloads.

## [1.1.1](https://github.com/blazze11/ConsoleQuest/releases/tag/v1.1.1) — December 17, 2026

- **R3 pan mode** can select individual Questie icons again on OpenMap, including in its controller view.
- The reticle checks nearby Questie and OpenMap icons first, reducing how many icons it scans as you pan across crowded maps.
- The highlight stays on the quest marker when you press **X** to focus or unfocus it.

### Recommended settings for smoother panning

- **Questie → Icons** — Set **Objective Icon Theme** to **Blizzard**. This replaces Questie’s individual enemy and item icons with Blizzard’s quest markers. Leave **Enable Map Icons** on to keep Questie’s pickup and turn-in markers.
- **OpenMap → More → Moving about** — Turn off **Load the zone in view** if the map hitches just after you stop panning. This skips the automatic refresh of map pins when you cross a zone boundary. Some quest areas and addon pins may stay tied to the zone where you opened the map.

To have Questie follow the quest you select in Blizzard’s map or quest log, turn on **Questie → Tracker → Follow Blizzard Super Tracking**. This controls quest focus separately from the icon theme.

### Performance findings

With 2,000 Questie icons in an offline test, the reticle chose the same target as a full scan on all 120 pan and zoom updates. On the busiest update, it checked **80 icons** for position and size, down from **2,000**.

In Winterspring at 2.5× zoom, OpenMap’s benchmark averaged **8.8 ms per frame** while panning with Blizzard quest markers, down from **25.3 ms** in an earlier run on the same system. Several settings changed between runs, so the results don’t isolate the effect of the icon theme. The benchmark skips automatic zone switching and doesn’t exercise R3 controls.

## [1.1.0](https://github.com/blazze11/ConsoleQuest/releases/tag/v1.1.0) — December 12, 2026

- **Quest Details** shows objectives, rewards, and reputation together. Use D-pad left or right to switch quests and **Y** to read the quest text.
- See your party’s progress in the tracker and Quest Details. Press **LB** in the Quest Log or Details to share an eligible quest.
- Press **A** to expand a reward or boss drop. While gear is expanded, **LB** compares stats.
- Button prompts stay in place as you browse. Unavailable actions are dimmed.
- **Dungeon Run** tracks reputation and remembers progress through wipes, reloads, and logout. Reset or stop a run from the Field Journal, even when the tracker is hidden.
- **Keys & Attunements** guides you through quest chains. Dungeon pages show where to find keys and list each boss’s drops.
- Improved rare detection and Blackrock Spire wing selection. The map reticle now ignores fixed addon buttons.
- Use `/cq` to open the journal. The `/qct` shortcut has been removed.

## [1.0.0](https://github.com/blazze11/ConsoleQuest/releases/tag/v1.0.0) — December 9, 2026

Initial release for WoW Forever with the Field Journal, quest tracker, OpenMap controller support, and dungeon browsing.
