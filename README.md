# Yanbox

**Working on an external monitor? Turn your MacBook's own screen into a live card panel.**
("Yan" is Turkish for "side".)

![Yanbox panel with demo data](docs/panel.png)

Yanbox is a small native menu bar app. When a second display is connected, it fills the MacBook's screen with
cards: clock, CPU, memory, network, Claude Code sessions, top processes, disk and battery. Unplug the monitor
and the panel goes away.

## Build and run

Needs macOS 14 or later and Xcode 15 or later. Keep the MacBook's lid open.

```sh
git clone https://github.com/cagriuckan/yanbox.git
cd yanbox
scripts/build-app.sh
open dist/Yanbox.app
```

No second display at hand? `swift run Yanbox --window` opens the panel in a normal window.

## Customize

Click the button at the top right of the panel:

- Click a card to set its width (¼, ½, ¾ or full) or double its height. The other cards fill the remaining space.
- Drag a card to move it.
- Click × on a card to remove it, and add it back from the bar at the top.

![Customizing the panel](docs/customize.png)

Use the menu bar icon to choose the display and cards, keep the panel above other windows, or open it at login.

## Privacy

Yanbox makes no network requests. The Claude Code card reads the logs in `~/.claude/projects` on your Mac and shows
only the project folder name and whether the session is working, waiting for you or idle.

## Roadmap

- Panel on phones, tablets and TVs through a virtual display
- Music, calendar and weather cards

## Development

```sh
swift test
swift run Yanbox --snapshot docs/panel.png
```

Inspired by [PhoneBox](https://github.com/ersinkoc/phonebox); shares no code with it. MIT licensed.
