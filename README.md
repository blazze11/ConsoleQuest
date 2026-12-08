# Console Quest

Console Quest brings Questie quests, map pins, and dungeon information into a controller-friendly Field Journal for **WoW Forever**. Open the journal with `/cq` to choose a quest, follow its chain, or check which bosses and quests are waiting in a dungeon.

![The Field Journal beside the on-screen quest tracker](docs/screenshots/tracker.png)

## Install

1. Install and enable **Questie** and **QuestieDB** for Forever.
2. On this repository’s main page, choose **Code → Download ZIP** and extract it.
3. Rename the extracted folder containing `ConsoleQuest.toc` to `ConsoleQuest`. Place it in the Forever client’s `Interface/AddOns` directory. The manifest should be at `_forever_/Interface/AddOns/ConsoleQuest/ConsoleQuest.toc`.
4. Start WoW and enable **Console Quest** in the AddOns list. Type `/cq` in game to open the Field Journal.

**ConsolePort**, **OpenMap**, **TomTom**, and **Immersion** are optional integrations. You can check which addons are loaded under **Settings → AddOns → Console Quest**.

### Upgrading from the QuestieControllerDetails folder

With WoW closed, move the old addon folder out of `Interface/AddOns` and install the new folder as described above. To carry over your settings, look under `_forever_/WTF/Account` in both account and character `SavedVariables` folders. Wherever you find `QuestieControllerDetails.lua`, copy it alongside the original as `ConsoleQuest.lua` before launching WoW. Keep the original as a backup. If you already have settings under the new name, keep the copy you want to use.

## Quest Log and tracker

Under **Key Bindings → Console Quest**, bind **Open Field Journal** to open the main menu and **Tracker** to go straight to Tracker Controls. The button hints at the bottom of each panel show the actions available for your selection.

| In the Quest Log | Action |
| --- | --- |
| D-pad up / down | Select the previous or next quest. |
| D-pad left / right | Jump to the first quest in the adjacent zone. The list wraps in both directions. |
| A | Open the selected quest’s details. |
| X | Focus or unfocus an eligible quest. Focusing a hidden quest also shows it in the tracker. |
| Y | Show or hide the quest in the tracker. |
| RB | Open actions for the selected quest. |
| B | Go back. |

The journal also lists **Quest Chains in Progress** and **Manually Tracked Chains**. Expand a chain to see its steps. From **Addon Settings**, you can change the tracker’s size, text, mouse bindings, and behavior in combat.

![Quest Log grouped by zone, with the selected quest and controller actions](docs/screenshots/quest_log.png)

## Quest object nameplates

When you target a quest object, its nameplate shows your objective progress. During a timed interaction, it also shows how much time is left.

![Gunther's Books with 0/1 collected and 1.9 seconds left on the interaction](docs/screenshots/quest_obj_nameplate.png)

## Map controls

With **OpenMap**, open the world map and press **R3** to enter pan mode. Move the reticle with the left stick, zoom with the right stick, and press **L3** to place a marker. Press **R3** again to leave pan mode. To clear markers across all zones, hold **LB** until **Release to clear** appears, then release it. This also removes saved OpenMap pins and TomTom waypoints.

![World map with a quest under the reticle and pan controls along the bottom](docs/screenshots/map_controls.png)

## Dungeons and attunements

Open **Dungeon Overview** from the journal, or type `/cq dungeon`. Choose a dungeon to browse its quests, prerequisites, bosses, and loot. During a run, the field tracker shows the timer and defeated bosses. **Raid Attunements** in the Field Journal lets you follow quest chains such as the Onyxia attunement.

| Dungeon Overview | Boss loot |
| --- | --- |
| ![Dungeon list with levels and quest progress](docs/screenshots/dungeon_overview.png) | ![Boss drops with an expanded item](docs/screenshots/boss_loot.png) |

[Browse all screenshots](docs/screenshots)
