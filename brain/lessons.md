# Lessons learned

## Displays and windows

- macOS omits the built-in display when the MacBook lid is closed. Open the lid for panel testing.
- Display numbers can change on reconnection. Store the selected display’s UUID.
- The panel does not take keyboard focus. Enable `acceptsFirstMouse` so the first click works.
- `CGVirtualDisplay` is undocumented. The classes exist on macOS 27.2. Creating a display remains untested, and a macOS update could break this approach.

## Claude usage limits

- Desktop sessions may produce no terminal status line output.
- In version 2 of the local `plan-usage-history.json`, `fh` and `sd` represent percentages used. Sample timestamps are in milliseconds. The file has no reset time.
- Different accounts can share an organisation. Match both the account and organisation IDs in the desktop app’s `config.json`. Usage history may lag behind the live usage menu. Exclude readings from before an account switch.

## Claude Code sessions

- When the latest `assistant` entry has a `stop_reason` other than `tool_use`, it is the user’s turn.
- Long-running commands may write no log entries. After ten minutes of silence the task appears as “Unknown”.
- The log format is an internal implementation detail and may change between Claude Code releases.

## SwiftUI and builds

- Applying `.frame` directly to an `@ViewBuilder` property affects each child individually. Wrap the children in a `VStack` first.
- Long arithmetic expressions can trigger “unable to type-check” errors. Split them into smaller expressions.
- Import `CoreGraphics` for `CGRect(x:y:width:height:)`. Importing `Foundation` alone proved insufficient.

## Testing

- `ImageRenderer` produced an empty scrolling chat list. For PNG output, render only the rows that fit.
- Generate a PNG with `--snapshot` and inspect it. In this environment `screencapture` could not capture a window.
- For click and drag tests, copy the source to a temporary folder, use an isolated `UserDefaults` suite, send mouse events with `NSApp.postEvent` and inspect the settings. This preserves the user’s pointer position and layout.
- Layout changes can move buttons and change the row count. Recalculate click coordinates.
- The `BentoLayout` tests check thousands of size combinations for gaps and overlaps. Run them after changing the layout rules.
