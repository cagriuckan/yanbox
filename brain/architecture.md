# Architecture

SwiftPM package for macOS 14+ with no external dependencies.

## Core logic

`Sources/YanboxCore` contains the logic that runs independently of the UI.

| File | Responsibility |
|---|---|
| `DisplayPicker.swift` | Select the panel display and decide when to hide it |
| `BentoLayout.swift` | Place cards and fill gaps |
| `GridDrop.swift` | Decide whether a drag groups or sorts, and calculate the sorted layout |
| `Metrics.swift` | Read CPU, memory, disk, network, battery and process metrics |
| `ClaudeSessions.swift` | Infer session status from logs in `~/.claude/projects` |
| `ChatIndex.swift` | Read Codex chat titles from SQLite in read-only mode |
| `ClaudeLimits.swift` | Choose the latest reading from the terminal status line and Claude Desktop usage history |
| `Codex.swift` | Read turn status and usage windows from local Codex logs |

## Application

`Sources/Yanbox` contains the app and its SwiftUI views.

| File | Responsibility |
|---|---|
| `App.swift` | Launch, panel window, menu bar and `--snapshot` |
| `Model.swift` | Card types, sampling loop, displayed data and `AppSettings` |
| `Sampling.swift` | Source selection by visible cards and filters, polling intervals and `Sampler` |
| `GitHub.swift` | Optional `gh` queries for review requests and check status |
| `CardID.swift` | Preserve the original card key and append a UUID to distinguish copies |
| `ProviderControls.swift` | Provider filters, duplication and local SVG logos |
| `LimitView.swift` | Adapt rings and bars to the provider and available space |
| `BarVisibility.swift` | Handle local pointer entry and exit at the bottom edge of the panel |
| `DashboardBar.swift` | Bottom toolbar, card list, theme and the **…** menu |
| `Appearance.swift` | Card style, glass surfaces, theme and local background images |
| `StyleWindow.swift` | Separate panel with keyboard focus for name, icon and colour settings |
| `NestedGrid.swift` | Nested grid and slider views, group editor and context menu actions |
| `DashboardView.swift` | Cards, grid, dragging and resizing in Customize mode |

## Data flow

`Sampler` sends readings to `DashboardModel`, which updates the SwiftUI cards. Most sources refresh every second.
Charts retain 60 samples. Chats and limits refresh every two seconds, disk and processes every six seconds.

Only visible cards request sources. Copies share readings. Changing a card, slide or filter recomputes the source set.
The clock uses its own timer. The Claude limits script checks a cached process ID to determine demand.
Hiding the panel stops polling. Settings live in `UserDefaults`.

Groups have UUIDs. `coreGroups` stores ordered children and `groupSlides` stores the selected child of each slider.
The top-level grid displays roots. The sampling plan visits visible leaves. Loading saved groups prevents cycles
and multiple parents.

## Layout rules

1. Place each card in order in the first free space that fits.
2. Grow automatically sized cards into gaps first, then cards with explicit sizes if necessary.
3. If a gap remains, return the last card with an uneven height to a normal row.
4. Move the lines between cards until chosen sizes are as close as possible to the request. Adjacent automatic cards share their space equally.

Widths are in twelfths of the panel and heights in thirds of a normal row. `cardSpans` stores them. The older
`cardSizes` key, in quarters and whole rows, is only read to convert earlier layouts.

## Adding a card

Add a case, title and symbol to `CardKind`. Connect its data to `Sample` and `DashboardModel`, register its source
in `SamplingPlan`, implement the view in `CardView.content` and add sample data to `DashboardModel.demo()`.
Existing saved layouts automatically append new cards.

## Privacy

The default configuration runs locally. Yanbox does not store message bodies from Claude Code or Codex logs.
When the GitHub card is visible and sync is enabled, a separate task uses `gh` to read review requests from
github.com once a minute. Hiding the panel stops new queries. Keep live screenshots out of the repository.
