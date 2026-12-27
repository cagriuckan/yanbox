# Lessons learned

## Displays and windows

- macOS omits the built-in display when the MacBook lid is closed. Open the lid for panel testing.
- Display numbers can change on reconnection. Store the selected display’s UUID.
- The panel does not take keyboard focus. Enable `acceptsFirstMouse` so the first click works.
- `CGVirtualDisplay` is undocumented. The classes exist on macOS 27.2. Creating a display remains untested, and a macOS update could break this approach.

## Claude usage limits

- Desktop sessions may produce no terminal status line output.
- `claude-observation.json` is a manual import. Its percentages were already wrong 13 minutes later, so never treat it as live.
- In version 2 of the local `plan-usage-history.json`, `fh` and `sd` represent percentages used. Sample timestamps are in milliseconds. The file has no reset time.
- Desktop can stop adding samples to that file for a day while sessions keep running, and its sessions never call the status line. On 2026-12-27 no other live source was found in its session files, logs or the transcripts.
- Different accounts can share an organisation. Match both the account and organisation IDs in the desktop app’s `config.json`. Usage history may lag behind the live usage menu. Exclude readings from before an account switch.

## Claude Code sessions

- When the latest `assistant` entry has a `stop_reason` other than `tool_use`, it is the user’s turn.
- Long-running commands may write no log entries. After ten minutes of silence the task appears as “Unknown”.
- The log format is an internal implementation detail and may change between Claude Code releases.

## SwiftUI and builds

- A `.lazy` `compactMap` can run its closure more than once per element. With file reads or `Task.isCancelled` inside, the count changes between passes and indexing crashes. Use a loop.
- Put `.contentShape` before `.offset`. After it, the hit area stays at the position before the offset.
- `GlassSurface` ignores the pointer. Without `.contentShape`, a right-click on empty card space misses the card and can open the containing group’s menu.
- An editing overlay that accepts clicks blocks the buttons and menus below it.
- SwiftUI has no right-click gesture here. `SecondaryClick` overlays an `NSView` whose `hitTest` accepts only right-clicks and Control-clicks.
- Applying `.frame` directly to an `@ViewBuilder` property affects each child individually. Wrap the children in a `VStack` first.
- Long arithmetic expressions can trigger “unable to type-check” errors. Split them into smaller expressions.
- Import `CoreGraphics` for `CGRect(x:y:width:height:)`. Importing `Foundation` alone proved insufficient.

## Testing

- `ImageRenderer` produced an empty scrolling chat list. For PNG output, render only the rows that fit.
- Generate a PNG with `--snapshot` and inspect it. In this environment `screencapture` could not capture a window.
- For click and drag tests, copy the source to a temporary folder, use an isolated `UserDefaults` suite, send mouse events with `NSApp.postEvent` and inspect the settings. This preserves the user’s pointer position and layout.
- To test context menus, observe `NSMenu.didBeginTrackingNotification`, then read the items and call `cancelTracking()` from a timer in the common run loop modes.
- Layout changes can move buttons and change the row count. Recalculate click coordinates.
- The `BentoLayout` tests check thousands of size combinations for gaps and overlaps. Run them after changing the layout rules.
