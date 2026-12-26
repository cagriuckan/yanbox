# Status

Last updated 2026-12-26 · Version 0.1.0 · [Public source](https://github.com/cagriuckan/yanbox) · No downloadable app release yet

## Working

- The panel appears on the MacBook display when a second display connects and hides when it disconnects.
- The ten base cards are AI chats, AI limits for Claude Code and Codex, GitHub, clock, CPU, memory, network, top processes, disk and battery.
- Hidden cards and filtered providers stop collecting data. Copies share readings. CPU and network graphs refresh every second.
- Core cards support nested groups. Choose Grid or Slider in Group. Each slider remembers the last selection and samples only visible cards on the active slide.
- Customize lets you set width, double the height, move, remove, restore or reset cards. Drop in the centre to swap or near one of four edges to position a card. A dashed outline previews the result.
- The glass toolbar appears at the bottom centre when the pointer reaches the lower edge. Pin it from the toolbar or menu bar. It offers cards, four themes and layout controls.
- Use Style or the context menu to change a card’s name, icon, colour and background.
- The menu bar offers display selection, card visibility, always on top and launch at login.
- English is the default. Pass `--tr` for Turkish.
- AI chats and limits support independent filters and copies. Codex, Claude and GitHub logos ship locally.
- Each limits card remembers its choice of two rings or horizontal bars. Chat rows adapt to the card size.
- Chat titles were verified for both tools, as were Codex limits and account selection in Claude Desktop. Manually imported usage readings appear as cached data. GitHub sync is off by default and available from the menu.

## Untested

- Live Claude limits from the terminal status line. Desktop readings can lag.
- Live GitHub queries, opening PRs and detecting Claude questions and errors in real sessions.
- Disconnecting and reconnecting a monitor while the app is running.
- Clicking every menu bar option and launching at login.
- Clicking the double-height and Reset buttons.
- Choosing an AirPlay TV or Sidecar iPad from the display menu.

## Next

See the [roadmap](roadmap.md) for pending approval requests and GitHub review details.
