# Eko Turn-In

**Right-click an NPC and your repeatable item quests turn themselves in.**

Made for **WoW: Forever**. Out of the box it handles all seven E'ko quests at
**Witch Doctor Mau'ari** in Everlook (Wildkin, Frostmaul, Ice Thistle, Chillwind,
Shardtooth, Winterfall and Frostsaber E'ko), and you can add any other repeatable
"bring me X items" quest yourself.

> **Made with AI:** this addon was written with the help of an AI coding
> assistant (Claude). If something behaves oddly, please open an issue on
> GitHub.

## How it works

1. Turn it on with `/eko` (it starts switched **off**).
2. Right-click the NPC while you carry enough items.
3. The addon picks the quest, hands in the items and takes the reward.
   Right-click again for the next turn-in.

Prefer the keyboard? Target the NPC and press your **interact key** (default `.`).
The key only does this while a listed NPC is targeted and you have enough items,
and it is set in **Options → Keybindings → Eko Turn-In** like any other key.

Hold **Shift** while talking to an NPC to skip the automation once.

## Adding your own turn-ins

1. Talk to the NPC and click the quest, so the window with **Required items** is open.
2. Type `/eko` (the settings open in their own window, the quest window stays open).
3. Click **Fill from quest window**, then **Add turn-in**.

The list is worked from top to bottom: on each visit the first ticked quest you
have enough items for is turned in. Untick a quest to skip it.

## Commands

| Command | What it does |
| --- | --- |
| `/eko` | Open or close the settings window |
| `/eko on` / `/eko off` | Switch the automation on or off |
| `/eko status` | Print your settings and item counts in chat |

## Good to know

- Quests that let you **choose a reward** are never auto-completed.
- Nothing happens in combat, and the addon never talks to an NPC by itself:
  you always start the conversation (a game rule for all addons).
- Item and NPC names are matched ignoring capitals, spaces and apostrophes.

## License

MIT. Made by Maylane.
