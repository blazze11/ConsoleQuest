# Console Quest changelog

## 1.1.0 — Unreleased

### Quest Details and rewards

- **Browse quests with D-pad left and right.** Follow the order of the list you opened, wrapping at either end. Back returns to the last quest you viewed.
- **Objectives and rewards share one page.** Press **Y** for quest text or choose **Show chain** from the **RB** menu. The **Follow-up quests** row shows a count and opens a separate list.
- **Press A to expand a reward or boss drop in place.** One item opens at a time, framed by the gold selector. Use up and down to switch items.
- **LB compares stats only on expanded gear.** Otherwise, LB offers **Share quest** when you can share the quest with your group. The other button prompts stay in place.
- Reputation rewards appear alongside XP and money, with faction names and amounts aligned. Item rewards that load late now appear without reopening Details.
- Long quest titles have more room. Chain steps separate dungeon requirements from the title, and each eligible class gets its own line.
- Panels grow downward and shift up when they reach the bottom of the screen. Small gaps below the last reward no longer cause unnecessary scrolling.

### Party progress

- See each player’s progress under shared objectives in **Tracker Controls**, **Quest Details**, and tracker tooltips. Completed quests and players missing the quest appear separately.
- New party members appear after ten seconds, so brief invites no longer shift the layout.
- Turn off mouse-hover progress under **Addon Settings → Tracker → Show party progress tooltips**. The two controller views keep showing progress.

### Dungeon Run

- **Wipes preserve progress.** One current run per character survives death, release, `/reload`, and logout. Corpse runs have no timeout. Leave an unfinished dungeon alive and you have 90 minutes to return.
- Entering another tracked dungeon or difficulty starts a new run. A successful instance reset clears progress. If a reset goes undetected, defeating a previously cleared regular boss after re-entry starts a fresh run and keeps the new visit’s loot and kills.
- **Reset or stop a run** from **Field Journal → Dungeon Run**, even with the tracker hidden. In Tracker Controls, select the run header or dungeon name and press **RB**. Reset asks for confirmation. Both controls also work in `/cq rundemo`.
- The timer starts on the first pull and freezes when the last required boss dies. Optional kills and loot still count until you leave.
- The largest faction gain appears beside the loot value. Hover the dungeon name for every faction’s total.

### Bosses and dungeon selection

- Rare detection now checks nameplates and group targets. Confirmed rare portraits keep blinking until defeat, including after changing targets, releasing, returning, or reloading.
- Summoned bosses have blue rings. Defeated bosses get green rings and check marks, including Tier 0.5 summons.
- Crossing the Upper Blackrock Spire bridge no longer immediately switches the tracker to the lower wing. Group size helps resolve ambiguous locations. A regular boss unique to one wing confirms it for the tracker and quest list through release and reload.
- **Auto-select current dungeon** now works from the Field Journal and `/cq dungeon`.

### Keys, loot, and dungeon quests

- **Keys & Attunements** lists eight quest-based items, including the Skeleton Key and Seal of Ascension. Level ranges match Dungeon Overview. Open a chain to find your current step.
- The journal explains how to obtain 18 items for dungeon and raid access, shortcuts, and summons. On dungeon pages, select an item above the quest list and press **A** for its source or quest chain.
- Reviewed loot across 35 dungeons and wings. Bosses now show their listed drop counts. Added 12 drops, including Rattlegore’s Viewing Room Key and Baron Rivendare’s Deathcharger’s Reins.
- **Lower Blackrock Spire** lists **Hot Fiery Death** for both factions, including the Human Remains pickup, Blacksmithing 270 requirement, and Everlook hand-in.
- **Alcaz Prison** explains where to turn in **The Man in the Iron Chains** at the prison entrance after freeing Mason Connery.

### Map and settings

- The map reticle ignores fixed addon buttons such as HarvestMate’s settings icon when highlighting and centering on pins.
- Removed the Defaults button from the Console Quest settings page and retired the `/qct` alias. Use `/cq` to open the Field Journal.

## [1.0.0](https://github.com/blazze11/ConsoleQuest/releases/tag/v1.0.0) — December 9, 2026

Initial release for WoW Forever with the Field Journal, quest tracker, OpenMap controller support, and dungeon browsing.
