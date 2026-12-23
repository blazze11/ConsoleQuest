# Console Quest

Console Quest brings Questie quests, map pins, and dungeon information into a controller-friendly Field Journal for **WoW Forever**. Open the journal with `/cq` to choose a quest, follow its chain, or check which bosses and quests are waiting in a dungeon.

[Read the changelog](CHANGELOG.md)

## Install

Console Quest requires the **WoW Forever** versions of [Questie](https://www.curseforge.com/wow/addons/questie) and [QuestieDB](https://www.curseforge.com/wow/addons/questiedb). QuestieDB must support **contract 6**. We tested QuestieDB **1.1.15** on Forever. If you see a contract mismatch, check for updates to both QuestieDB and Console Quest.

Install both addons, then choose one way to install Console Quest.

- **WowUp.** Select your WoW Forever installation, open **Get Addons → Install from URL**, and paste the repository URL `https://github.com/blazze11/ConsoleQuest`. Using the repository URL lets WowUp check for updates.
- **Manual install.** Open the [latest GitHub release](https://github.com/blazze11/ConsoleQuest/releases/latest). Under **Assets**, download the ZIP ending in `-forever.zip`. Extract it into `_forever_/Interface/AddOns/`. The ZIP already contains the `ConsoleQuest` folder. You should see `_forever_/Interface/AddOns/ConsoleQuest/ConsoleQuest.toc`.
- **CurseForge app.** Select WoW Forever and search for **Console Quest** by **blazze_tv**. If it does not appear yet, use WowUp or the GitHub release above.

Start WoW and enable **Console Quest**, **Questie**, and **QuestieDB** in the AddOns list. Type `/cq` in game to open the Field Journal. **ConsolePort**, **OpenMap**, **TomTom**, and **Immersion** are optional. You can check which addons are loaded under **Settings → AddOns → Console Quest**.

![The Field Journal beside the on-screen quest tracker](docs/screenshots/tracker.png)

## Quest Log and tracker

Under **Key Bindings → Console Quest**, bind **Open Field Journal** to open the main menu and **Tracker** to go straight to Tracker Controls. The button hints at the bottom of each panel show the actions available for your selection.

| In the Quest Log | Action |
| --- | --- |
| D-pad up / down | Select the previous or next quest. |
| D-pad left / right | Jump to the first quest in the adjacent zone. The list wraps in both directions. |
| A | Open the selected quest’s details. |
| X | Focus or unfocus an eligible quest. Focusing a hidden quest also shows it in the tracker. |
| Y | Show or hide the quest in the tracker. |
| LB | Share the selected quest with your group when eligible. |
| RB | Open actions for the selected quest. |
| B | Go back. |

In Quest Details, select **Follow-up quests** and press **A (Open)**. Highlight a quest and press **X** for its map location, **RB** for its actions or **Y** for its text when WoW provides it. Press **B** from actions or quest text to return to the same row.

In **Field Journal → Addon Settings → Tracker → Quest status text**, press **A** to cycle modes. The default **Compact** shows **Complete** or **Failed** when applicable. Otherwise it shows **Weekly**, **Repeatable** or **Event** for those quests. Choose **Completion only** for just **Complete** and **Failed**, **Off** for icons alone, or **All** for every applicable label, including **In Progress** and **Timed**.

By default the tracker shows category headings and disappears when nothing is tracked. Dungeon Run can stay visible on its own. In **Field Journal → Addon Settings → Tracker → Appearance & Layout → Headers**, turn off **Show header artwork** for plain headings. You can also toggle **All objectives**, the empty header, category headings, counts and expand/collapse icons separately.

Select a heading in **Tracker** and press **LB** to expand or collapse it, even with icons hidden. Hiding a heading opens its section. Showing it again restores its previous state. If you unlock the tracker in **Appearance & Layout → Position**, you can drag it by a heading or a quest row.

Expand a timed quest in the tracker to see the countdown below its title. A delivery can show **Complete** while the clock is still running. Hand it in before time runs out.

Open **Quest Chains** to see chains **In Progress**. Press Y to track or untrack the selected chain. D-pad left or right switches between **In Progress** and **Tracked**. In **Tracked**, Y removes the selected chain from the tracker. Expand a chain to see its steps. From **Addon Settings**, you can change the tracker’s size, text, mouse bindings, and behavior in combat.

![Quest Log grouped by zone, with the selected quest and controller actions](docs/screenshots/quest_log.png)

## Quest object nameplates

When you target a quest object, its nameplate shows your objective progress. During a timed interaction, it also shows how much time is left.

![Gunther's Books with 0/1 collected and 1.9 seconds left on the interaction](docs/screenshots/quest_obj_nameplate.png)

## NPC and map tooltips

Open **Field Journal → Addon Settings** and choose **NPC Tooltips** or **Map Tooltips**. Highlight a setting on either page to preview the tooltip. Each page has its own **Quest XP** setting. It adds XP to quest titles when you hover over an NPC or open the expanded map tooltip.

## Map controls

In Forever’s **Gamepad UI**, highlight a quest or header in the World Map quest list. Press **RB (Console Quest)** to open the Field Journal, then **B (Close)** from its main menu to return to the same selection. The RB prompt appears beside Blizzard’s footer. This works with or without OpenMap, outside combat.

On a quest, press **A (Open Quest Details)** to open Console Quest’s details. **B (Back)** returns to that quest. In combat or while Questie loads, Blizzard handles A.

On Blizzard’s map, move the Gamepad UI cursor over a quest pin for a quest in your log. Press **X (Toggle Quest Details)** to open Console Quest’s details and **B (Back)** to return to the map. **A (Toggle Focus on Quest)** stays with Blizzard. X keeps its usual action on waypoints and empty map space.

With **OpenMap** and Forever’s **Gamepad UI**, press **D-pad Left** from the quest list to move to the map. Outside combat, Console Quest uses its centered reticle whenever the map has focus. OpenMap’s duplicate gold crosshair stays hidden while the map is open, including in fullscreen and menus. Blizzard’s menu arrow still shows your selection.

Press **RB (Console Quest)** anywhere on the OpenMap controller map, even without a quest pin. Press **B (Close)** in the main journal menu to return to the reticle. On the map, **B** performs the game’s normal Back action.

For quest actions in OpenMap pan mode, center the reticle on a quest pin and press **A (Details)**. Select a quest if several overlap. In Quest Details, press **RB (Actions)** when available or **B (Back)** to go back.

In **Quest Details**, press **X (Show on map)** or **X (Show turn-in)**. Gamepad UI can center on the destination even without a Questie icon. A temporary quest marker appears if the location is known and the pin is missing. It disappears when you pan away. If only the zone is known, the map shows that zone. Your waypoints stay in place.

In Gamepad UI, the map holds its position and zoom while the Field Journal or map filters are open. After closing either, let both sticks return to center to resume panning and zooming. **Select** releases pan when you leave map focus.

With **ConsolePort**, press **R3** to switch between pan mode and the regular cursor. In pan mode, press **Y (Center pin)** to center the highlighted icon. Gamepad UI leaves **Y** to the game.

In either setup, use the left stick to move the map under the reticle, the right stick to zoom, and **L3** to place a marker.

Hold **LB** for one second to fill the gold ring around the **LB** icon. Release early to cancel. Releasing when the ring turns green and the prompt says **Release to clear** removes markers across all zones, including saved OpenMap pins and TomTom waypoints.

In pan mode, center the reticle on a quest pin. Press **LT (Tooltip)** for a quick look or **RT (Expanded tooltip)** for details such as quest descriptions and rewards. Press the same trigger again to hide the tooltip.

In Gamepad UI, **LT** also shows OpenMap tooltips for dungeon entrances, travel routes, waypoints, and other highlighted icons that have a tooltip.

In ConsolePort cursor mode, select an OpenMap dungeon entrance and press **Y (Dungeon Overview)**. If a quest pin overlaps the entrance, **Y** still opens the dungeon while **A (Details)** and **RB (Actions)** open the quest.

![World map with a quest under the reticle and pan controls along the bottom](docs/screenshots/map_controls.png)

## Dungeons and attunements

Open **Dungeon Overview** from the journal, or type `/cq dungeon`. Each dungeon shows available quests **!**, active quests **…**, quests ready to turn in **?**, and quests handed in **✓** out of the total.

Select a dungeon and press **A (Open)** for quests or **RB (Bosses)** for bosses and loot. Press **LT** to switch between the quest and boss lists.

On **Bosses**, press **Y** to cycle through **Default** (encounter order), **Quest priority**, **Name** and **Level**. The journal remembers your choice across dungeons and reloads. Quest priority puts unfinished objectives **…** first, then available quests **!**. It uses direct boss objectives and quest items with one known drop source. A missing marker can mean the source is uncertain.

Press **A (Loot)** for the selected boss or **RB (All dungeon loot)** for drops grouped by boss in the current order. In the full list, use D-pad left/right to jump between bosses and up/down to select an item. Press **A** to expand it and **LB** to compare eligible gear. Press **B** to collapse the item, then **B** again to return to the boss list.

In Dungeon Overview or the boss list, press **X (Show entrance)** to open the map. Press **LB (Looking for Group)** to search in WoW’s Group Browser. When WoW offers a matching activity, the browser keeps that dungeon or wing selected for **Refresh**. You still decide which group to contact or join.

Press **RT (Filter tracker)** to show only accepted quests with objectives in that dungeon. Press **RT (Clear filter)** to restore your tracker.

Automatic and manual filters also pick up Dungeon Set upgrades and selected crafting, class and seasonal quests. For example, **Saving the Best for Last** appears in Scholomance while you need the helm and in Upper Blackrock Spire while you need the chest. These extra objectives leave the Dungeon Overview quest counts unchanged.

During a run, the field tracker shows the timer and defeated bosses. Open **Keys & Attunements** in the Field Journal to follow quest chains for the Skeleton Key, the Seal of Ascension, or the Onyxia attunement.

| Dungeon Overview | Boss loot |
| --- | --- |
| ![Dungeon list with levels and quest progress](docs/screenshots/dungeon_overview.png) | ![Boss drops with an expanded item](docs/screenshots/boss_loot.png) |

[Browse all screenshots](docs/screenshots)

## License

Console Quest is licensed under the [GNU General Public License, version 3](LICENSE).
