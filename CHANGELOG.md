# Console Quest changelog

## 1.2.0 for WoW Forever

**Every Console Quest menu has been redesigned.** The Field Journal, Quest Log, Tracker Controls, dungeon guides and settings now share a consistent layout, with new icons, clearer selections and more room for long quest chains.

### What’s new since 1.1.1

- **Controller support** — ConsolePort remains the recommended setup. Blizzard’s Gamepad UI now lets you open the Field Journal and Quest Details directly from the world map.
- **Dungeon Overview** — Press **X** to find the entrance. **Looking for Group** moved from **X** to **LB**. The Group Browser remembers the selected dungeon or wing when you refresh.
- **Bosses and loot** — Put bosses needed for your quests first, or sort by name, level or encounter order. Browse the entire dungeon’s loot in one list and compare drops with your gear.
- **Dungeon tracking** — The tracker now checks which Dungeon Set pieces you still need in each wing. It also recognizes more class, crafting and seasonal objectives.
- **World Map** — Customize the zone banner and preview what appears on Questie markers. See quest rewards, follow-ups and party progress as you pan.
- **Quest Tracker** — Follow timed quests with a live countdown. Choose which headings, counts and status labels to show. Expanded sections and quest chains stay open after a reload.
- **Keys & Attunements** — Start with a compact overview, expand the chain and jump to your current step.

**Quest data** — The journal and tracker can now show accepted quests while Questie’s tracker is loading. Seasonal quest suggestions follow the in-game calendar.

**Updating from 1.1.1** — Install or update both Questie and QuestieDB for WoW Forever. Console Quest now checks for both addons at startup and requires QuestieDB contract 6.

**Known issue** — With OpenMap and Blizzard’s Gamepad UI, placing a waypoint after Clear All may show the TomTom arrow without a Blizzard pin.

### Menus and navigation

- The Field Journal, Tracker Controls and Addon Settings use updated Blizzard artwork. Quest titles, difficulty colors and status icons match across the journal, tracker and tooltips.
- Long dungeon lists scroll with their artwork. Quest and boss panels adjust to shorter screens, and expanded steps keep the current selection visible.
- The journal stays in place when the tracker empties. Reward tooltips move to the other side of the item when space is tight.
- Keys & Attunements separates access instructions from quest steps and distinguishes consecutive quests with the same name.

### Quest Log and tracker

- **Quest Details** shows a gold question mark when a quest is ready to turn in and a green check after you hand it in. Completed instructions stay green instead of showing reset counters.
- Select a follow-up quest to see its location, open its actions or read its text when available. Back returns to the selected row.
- **Show on map** skips completed objectives when WoW confirms them. **Nearest** sorts ready quests by distance to their turn-in.
- **Quest Actions** lets you choose where to post a quest link. The **Share Dungeon Quests** option has been removed. **Share Quest** offers only the selected quest to eligible party members.
- Pick **Compact**, **Completion only**, **All** or **Off** for quest status text. Toggle header artwork, category counts and expand icons separately.
- The tracker hides when empty by default. Unlock it to move it by a heading or quest row.

### World Map and tooltips

- In the **Gamepad UI** world map quest list, press **RB** for the Field Journal or **A** on a quest for Quest Details. **B** returns to the same selection.
- On Blizzard’s map, press **X** over a quest pin for a quest in your log to open its details. With **OpenMap**, move from the quest list to the map to use a single reticle. The map holds its position while you browse the journal or filters.
- On OpenMap, **LT** shows a quick tooltip and **RT** expands it. Nearby quest markers can share a tooltip. Progress updates while the tooltip is open.
- Open **NPC Tooltips** or **Map Tooltips** in Addon Settings to preview changes. Choose where to show XP, objectives, party counts, reputation and follow-up quests.
- Toggle zone information, quest counts, player coordinates and cursor coordinates separately. A ring shows how long to hold **LB** before clearing markers.
- Fixed controller trigger taps activating gameplay actions behind the map. With ConsolePort, you can still open Dungeon Overview when a quest marker overlaps an OpenMap entrance.

### Dungeon quests, bosses and runs

- **Dungeon Overview** separates quests you can pick up, active quests, ready turn-ins and quests already handed in. **RB** opens the boss list. **RT** filters the tracker to the selected dungeon.
- In **Bosses**, press **Y** to change the sort order. **Quest priority** lists unfinished boss objectives before available quests. Your choice carries across dungeons and reloads.
- Press **RB** in the boss list for **All dungeon loot**. Move left or right between bosses, expand an item with **A** and compare eligible gear with **LB**.
- Dungeon filters now cover 72 Dungeon Set upgrade quests. For **Saving the Best for Last**, the tracker shows the quest in Scholomance while you need the helm and in Upper Blackrock Spire while you need the chest.
- Improved Dungeon Run kill detection for Izha’Rel and Tor’Rel, Deathless Marrow and Min’loth the Serpent. Corrected Ragglesnout’s level and added the Frozen Heart of the Mountain formula to Mor Grayhoof’s loot list.

### Quest data and compatibility

- The tracker and Field Journal can read accepted quests from WoW while Questie’s tracker is loading. Party progress can update even when some party members’ counts are missing.
- Quest locations, prerequisites, rewards and chain steps now use WoW’s quest log and the public QuestieDB interface. Console Quest relies less on Questie’s internal modules.
- Updated Forever quest data. Quest chains handle missing links and repeated quest names, and turn-ins wait for WoW to confirm completion.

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
