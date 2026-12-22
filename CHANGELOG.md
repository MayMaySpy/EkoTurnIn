# Changelog

## 1.0.4 (2026-12-23)

- New logo, and Eko Turn-In has its own icon in the addon list.

## 1.0.3 (2026-12-19)

- Fixed: turn-ins sometimes did nothing at NPCs that open a plain quest list
  instead of a chat (gossip) window. Both kinds are handled now.
- Fixed: a turn-in step could stall when quest or bag data arrived a moment
  after the window opened. Each step now retries briefly while the window is open.
- Items are now counted even when the game hasn't loaded their link yet.
- New `/eko debug` prints each turn-in step in chat, and why a step was skipped.

## 1.0.2 (skipped)

Not released. A 1.0.2 build went out by mistake with no changes from 1.0.1
and was withdrawn, so the next release is 1.0.3.

## 1.0.1 (2026-12-14)

- Added this changelog. It is shown on CurseForge with each release.
- Releases now upload to CurseForge automatically.
- The README now notes that the addon was made with AI.

## 1.0.0 (2026-12-14)

First release.

- Right-click an NPC and your repeatable item quests turn themselves in.
- Ships with all seven E'ko quests at Witch Doctor Mau'ari in Everlook.
- Add your own turn-ins from the quest window with **Fill from quest window**.
- Settings window with `/eko`, plus `/eko on`, `/eko off` and `/eko status`.
- Keybinding entry under **Options → Keybindings → Eko Turn-In**.
