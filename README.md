![Console Quest for World of Warcraft Forever — Built for Controller Gameplay](docs/screenshots/console-quest.png)

# Console Quest

Track quests, find objectives on the map and compare dungeon loot with your controller. Console Quest is built for **WoW Forever**.

[CurseForge](https://www.curseforge.com/wow/addons/console-quest) · [Latest release](https://github.com/blazze11/ConsoleQuest/releases/latest) · [Changelog](CHANGELOG.md) · [Gallery](https://www.curseforge.com/wow/addons/console-quest/gallery)

## Install

1. Select **WoW Forever** in CurseForge. Install [Console Quest](https://www.curseforge.com/wow/addons/console-quest), [Questie](https://www.curseforge.com/wow/addons/questie) and [QuestieDB](https://www.curseforge.com/wow/addons/questiedb).
2. Use **[ConsolePort](https://www.curseforge.com/wow/addons/console-port)** (recommended) or Blizzard’s built-in **Gamepad UI**.
3. Type `/cq` to open the Field Journal. Under **Key Bindings → Console Quest**, assign buttons to **Open Field Journal** and **Tracker**.

<details>
<summary>Install with WowUp or a ZIP</summary>

Enable **Console Quest**, **Questie** and **QuestieDB** in the AddOns list after installation.

- **WowUp.** Select your WoW Forever installation, open **Get Addons → Install from URL**, and paste the repository URL `https://github.com/blazze11/ConsoleQuest`. Using the repository URL lets WowUp check for updates.
- **Manual install.** Open the [latest GitHub release](https://github.com/blazze11/ConsoleQuest/releases/latest). Under **Assets**, download the ZIP ending in `-forever.zip`. Extract it into `_forever_/Interface/AddOns/`. The ZIP already contains the `ConsoleQuest` folder. You should see `_forever_/Interface/AddOns/ConsoleQuest/ConsoleQuest.toc`.

</details>

## Controls

Open the **Quest Log** and choose a quest with the D-pad. Press **Y** to show it on the tracker or **A** to open Quest Details. In **Quest Details**, press **X** to find the objective or turn-in on the map.

![Choose which quests appear on your tracker from the Quest Log.](https://media.forgecdn.net/attachments/description/1864077/description_c812c208-50ed-4976-a108-24fe3046a683.gif)

## Quest Log and tracker

Choose which quests appear on your tracker, share them with your group and follow a chain through its final turn-in. Expand a timed quest to see the countdown.

![Select a quest with the D-pad to highlight its objectives on the tracker.](https://media.forgecdn.net/attachments/description/1864077/description_90af50fb-a10b-4696-9b35-78836b7ef769.gif)

![Inspect the rewards for The New Plague before choosing an item.](https://media.forgecdn.net/attachments/description/1864077/description_cdeccf9d-eead-486d-9bef-2fa1cd883897.gif)

![Expand Escorting Erland to see completed quests and the next turn-in.](https://media.forgecdn.net/attachments/description/1864077/description_33128b8b-3f16-4db7-8c11-db861ecf838f.gif)

<details>
<summary>Quest Log buttons, tracker settings and quest chains</summary>

The **Tracker** binding opens Tracker Controls directly.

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

</details>

<details>
<summary>Quest object nameplates and tooltips</summary>

### Quest object nameplates

When you target a quest object, its nameplate shows your objective progress. During a timed interaction, it also shows how much time is left.

### NPC and map tooltips

Open **Field Journal → Addon Settings** and choose **NPC Tooltips** or **Map Tooltips**. Highlight a setting on either page to preview the tooltip. Each page has its own **Quest XP** setting. It adds XP to quest titles when you hover over an NPC or open the expanded map tooltip.

</details>

## Map controls

In pan mode, use the left stick to move and the right stick to zoom. With **ConsolePort**, press **R3** to switch between the cursor and pan mode. With **Gamepad UI**, press **RB** from the world map quest list to open the Field Journal.

![Center the reticle on a Questie marker in OpenMap to see its objectives.](https://media.forgecdn.net/attachments/description/1864077/description_5f702233-f6b1-4aa2-9c1b-77aa308110a6.gif)

<details>
<summary>Blizzard map, OpenMap, Questie markers and waypoints</summary>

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

</details>

## Dungeons and attunements

Open **Dungeon Overview** with `/cq dungeon` to find quests, look for a group or compare boss loot. During a run, the tracker shows defeated bosses, time, loot value and reputation gains.

![Jump to the current step of the Onyxia attunement.](https://media.forgecdn.net/attachments/description/1864077/description_3166a028-b40b-4c07-91d0-8fc78c76eeb1.gif)

![Check Blackmaw Hold quests and their prerequisites.](https://media.forgecdn.net/attachments/description/1864077/description_5b3d94cc-8218-4ea2-9f01-e3dbe8d1ffd2.gif)

![Compare a boss drop with your equipped shield.](https://media.forgecdn.net/attachments/description/1864077/description_cc0fc26b-dd91-433f-bc8d-00c5b2870646.gif)

![Track the timer, defeated bosses, loot value and reputation in The Drowned City.](https://media.forgecdn.net/attachments/description/1864077/description_5588f2ef-0c29-447e-8aee-b8ac0d4b2938.gif)

<details>
<summary>Dungeon shortcuts, boss sorting, loot and attunements</summary>

Open **Dungeon Overview** from the journal, or type `/cq dungeon`. Each dungeon shows available quests **!**, active quests **…**, quests ready to turn in **?**, and quests handed in **✓** out of the total.

Select a dungeon and press **A (Open)** for quests or **RB (Bosses)** for bosses and loot. Press **LT** to switch between the quest and boss lists.

On **Bosses**, press **Y** to cycle through **Default** (encounter order), **Quest priority**, **Name** and **Level**. The journal remembers your choice across dungeons and reloads. Quest priority puts unfinished objectives **…** first, then available quests **!**. It uses direct boss objectives and quest items with one known drop source. A missing marker can mean the source is uncertain.

Press **A (Loot)** for the selected boss or **RB (All dungeon loot)** for drops grouped by boss in the current order. In the full list, use D-pad left/right to jump between bosses and up/down to select an item. Press **A** to expand it and **LB** to compare eligible gear. Press **B** to collapse the item, then **B** again to return to the boss list.

In Dungeon Overview or the boss list, press **X (Show entrance)** to open the map. Press **LB (Looking for Group)** to search in WoW’s Group Browser. When WoW offers a matching activity, the browser keeps that dungeon or wing selected for **Refresh**. You still decide which group to contact or join.

Press **RT (Filter tracker)** to show only accepted quests with objectives in that dungeon. Press **RT (Clear filter)** to restore your tracker.

Automatic and manual filters also pick up Dungeon Set upgrades and selected crafting, class and seasonal quests. For example, **Saving the Best for Last** appears in Scholomance while you need the helm and in Upper Blackrock Spire while you need the chest. These extra objectives leave the Dungeon Overview quest counts unchanged.

During a run, the field tracker shows the timer and defeated bosses. Open **Keys & Attunements** in the Field Journal to follow quest chains for the Skeleton Key, the Seal of Ascension, or the Onyxia attunement.

</details>

## Required addons

- **[Questie](https://www.curseforge.com/wow/addons/questie)** — Adds quest markers and tracks objective progress.
- **[QuestieDB](https://www.curseforge.com/wow/addons/questiedb)** — Supplies quest requirements, chain steps and NPC locations.

## Controller support

- **[ConsolePort](https://www.curseforge.com/wow/addons/console-port)** (recommended) — Customize button bindings and switch between cursor and pan mode on the map.
- **Blizzard’s Gamepad UI** — Use WoW Forever’s built-in controls to open the journal and interact with quest markers without ConsolePort.

## Optional addons

- **[OpenMap](https://www.curseforge.com/wow/addons/openmap)** — Pan and zoom across zones and select Questie markers with the reticle.
- **[TomTom](https://www.curseforge.com/wow/addons/tomtom)** — Follow a directional arrow to your quest waypoint.
- **[Immersion](https://www.curseforge.com/wow/addons/immersion)** — See quest chain steps and dungeon abbreviations in NPC dialogue.

## Troubleshooting

<details>
<summary>The journal reports a QuestieDB contract mismatch</summary>

Console Quest requires **QuestieDB contract 6**. Update the WoW Forever versions of Questie, QuestieDB and Console Quest. Check which addons loaded under **Settings → AddOns → Console Quest**.

</details>

<details>
<summary>The map stutters while panning</summary>

In **Questie → Icons**, set **Objective Icon Theme** to **Blizzard**. Keep **Enable Map Icons** on for pickup and turn-in markers. If OpenMap pauses after you stop moving, try turning off **More → Moving about → Load the zone in view**. Some pins may then stay tied to the zone where you opened the map.

</details>

<details>
<summary>A waypoint is missing after Clear All</summary>

With OpenMap and Blizzard’s Gamepad UI, a new waypoint may show the TomTom arrow without a Blizzard pin after you use Clear All.

</details>

## License

Console Quest is licensed under the [GNU General Public License, version 3](LICENSE).

*Some previews use sample quests and encounters. Background screenshots © [Blizzard Entertainment](https://blizzard.gamespress.com/de/World-of-Warcraft-Forever-Classic).*
