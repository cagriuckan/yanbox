# Status

Last updated 2026-12-27 · Version 0.1.0 · [Public source](https://github.com/cagriuckan/yanbox) · No downloadable app release yet

## Working

- The panel appears on the MacBook display when a second display connects and hides when it disconnects.
- The ten base cards are AI chats, AI limits for Claude Code and Codex, GitHub, clock, CPU, memory, network, top processes, disk and battery.
- Hidden cards and filtered providers stop collecting data. Copies share readings. CPU and network graphs refresh every second.
- Core cards support nested groups. Choose Grid or Slider in Group. Each slider remembers the last selection and samples only visible cards on the active slide.
- Right-click or press and hold a card to open Customize with it selected. Done or a click outside the cards closes it.
- Slide arrows, dots and right-click menus also work while customizing. Nested sliders swipe independently.
- Customize lets you resize cards by their corner or by the gap between them, move, remove, restore or reset them. Drag to an edge to sort while the other cards make room. Drop on the middle of a core card or group to group them.
- The glass toolbar appears at the bottom centre when the pointer reaches the lower edge. It offers cards, four themes and a menu for pinning, staying on top and reset. While customizing it offers grouping and style.
- Use Style or the context menu to change a card’s name, icon, colour and background.
- The menu bar offers display selection, card visibility, always on top and launch at login.
- English is the default. Pass `--tr` for Turkish.
- AI chats and limits support independent filters and copies. Codex, Claude and GitHub logos ship locally.
- Each limits card can read Claude limits automatically, from the app or from the terminal. The terminal source was verified with a real Claude Code 2.1.89 session.
- Each limits card remembers its choice of two rings or horizontal bars. Chat rows adapt to the card size.
- Chat titles were verified for both tools, as were Codex limits and account selection in Claude Desktop. Manually imported usage readings appear as cached data. GitHub sync is off by default and available from the menu.

## Untested

- Claude limits have no live source for Desktop sessions. An expired window stays on the card as “–”. An imported Desktop reading stays frozen until it is imported again, so it drifts from actual usage.
- Live GitHub queries, opening PRs and detecting Claude questions and errors in real sessions.
- Disconnecting and reconnecting a monitor while the app is running.
- Clicking every menu bar option and launching at login.
- Clicking the options in the toolbar’s **…** menu, including Reset.
- Choosing an AirPlay TV or Sidecar iPad from the display menu.

## Next

See the [roadmap](roadmap.md) for pending approval requests and GitHub review details.
