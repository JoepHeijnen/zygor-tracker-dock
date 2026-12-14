# Zygor Tracker Dock

A small add-on for **WoW Forever** that puts Zygor's guide viewer in the place of Blizzard's objective tracker, at the same width, and hides that tracker.

The tracker stays hidden in combat too, and comes back in its place when you turn docking off. Zygor's own files are not changed.

## Commands

| Command | Effect |
|---|---|
| `/ztd` | Docking on or off |
| `/ztd tracker` | Show or hide Blizzard's objective tracker |
| `/ztd x N` | Horizontal offset in pixels (default 0) |
| `/ztd y N` | Vertical offset in pixels (default 0) |
| `/ztd arrow` | Zygor's waypoint arrow fixed at the top centre in tracker style, on or off |
| `/ztd debug` | Print where the tracker and Zygor are (for troubleshooting) |

If Blizzard's tracker has no usable position (for example in gamepad mode on an account that never used the tracker with mouse and keyboard), Zygor is placed under the minimap on the right instead, 260 wide.

## Requirements

- Zygor Guides Viewer (Forever): `ZygorGuidesViewerForever`

## Install

Copy the `ZygorTrackerDock` folder into `World of Warcraft\_forever_\Interface\AddOns\`, then restart the game.
