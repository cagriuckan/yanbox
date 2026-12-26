# Yanbox

**Working on an external monitor? Turn your MacBook's own screen into a live card panel.**
("Yan" is Turkish for "side".)

![Yanbox panel with demo data](docs/panel.png)

Yanbox is a small native menu bar app. When a second display is connected, it fills the MacBook's screen with
cards for Claude Code and Codex chats, remaining AI limits, GitHub reviews, the clock, CPU, memory, network, top processes, disk and battery. Unplug the monitor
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

Move the pointer to the bottom edge of the panel to reveal the floating bar. Click the rectangle icon
next to the pin to keep the bar visible, or toggle **Auto-hide bottom bar** in the menu bar.
The panel remembers this preference. The bar stays open while customizing or using its popovers.

- **Cards** shows or hides cards. **Theme** changes the panel backdrop. The pin keeps the panel above other windows.
- **Customize** lets you select a card, change its width or height in the bar, drag it to move it or click × to remove it.
- Select **Style** after choosing a card, or right-click a card and choose **Card appearance**.
  Enter a name, choose an icon and tint, then pick Glass, Gradient, Solid or Image. Save applies the preview.
  Each copy has its own style. Reset style affects only the selected card.
- Image backgrounds use the original local file. Keep it in place. Yanbox stores its path in local preferences.

![Customizing the panel](docs/customize.png)

Use the menu bar icon to choose the display and cards, keep the panel above other windows, or open it at login.

## Moving cards

In **Customize**, drop on the centre of a card to swap places. Drop near its left, right,
top or bottom edge to place the dragged card on that side. The dashed outline previews
the final position. If **No space** appears, resize a card or choose another edge.

## Nested core cards

Choose **Customize**, select a core card, then **Group**. You can also use **Group with**
from the card’s context menu. Clock, CPU, memory, network, top processes, disk and battery
can be grouped. Select an existing group as a member to nest it.

Use **Group** to add, reorder or detach members, or **Ungroup** to dissolve the container.
Choose **Grid** to show all members or **Slider** to show one at a time. Switch slides
with the header arrows or dots, or drag a single card horizontally outside Customize.
Nested groups have their own controls. Each slider remembers its selection across launches.
Only the visible slide and its visible descendants collect data.

Group styles and sizes are independent of the original card settings. Hiding a group stops polling its contents.

![Nested system cards with demo data](docs/nested.png)

## Provider filters

Use the filter button on **AI limits** or **AI chats** to select All, Codex or Claude Code.
On AI limits, use the chart button to switch between two rings and horizontal progress bars. Each card remembers its own style.
The adjacent plus button duplicates the card with its current settings. Each copy keeps its own filter,
position and size. Removing a copy deletes it. Reset restores the original cards with all providers.
Only visible cards request data. Copies share readings, and provider filters also control which logs are read.
Hiding the last consumer stops its polling. With only the clock visible, the system sampler is off.
English is the default. Launch with `--tr` for Turkish.

![Separate provider cards with demo data](docs/providers.png)

## Developer cards

- AI chats shows individual chat names and inferred turn states. Scroll to see more. Unnamed chats use a short ID.
  “AI replied” marks a completed reply, even if already read. “Waiting for you” indicates a question. Silent tasks can show an unknown state. The panel checks up to
  five Claude Code and eight Codex logs every two seconds.
- AI limits shows remaining percentages and time until reset. The last update comes from the local provider data.
  Expired windows disappear. Codex usage comes from its local logs. For Claude, the newest available
  eligible reading wins. When Desktop is configured, Yanbox checks its active account and organization.
  It ignores terminal readings from other accounts and ignores history from before an observed account switch.
  Claude Desktop's local plan usage history is shown as **Cached** with the age of the
  observation. It has no reset times and may lag behind actual usage. A cached reading is dropped
  once its age reaches the window length. For Claude Code in the terminal, the optional
  [status line adapter](scripts/claude-limits.sh) requires /usr/bin/jq. Set the Claude Code statusLine command
  to the absolute path of the executable script if you have no existing status line. While a visible card requests Claude limits, it displays remaining
  usage in the terminal and saves only percentages and reset times to ~/.claude/yanbox/limits.json.
  Data availability depends on the plan and may require a new response.
- GitHub shows incoming review requests and the latest commit's combined checks. To opt in, install GitHub CLI,
  sign in with `gh auth login` and enable **Sync GitHub via gh** in the menu bar. Click a row to open the PR.

## Privacy

By default the panel works locally. It reads recent logs in `~/.claude/projects` and `~/.codex/sessions`.
While Claude limits are visible, Yanbox reads account and organization IDs from Desktop config.json and
~/.claude.json and checks plan-usage-history.json. It stores the observed account scope and timestamp under
~/Library/Caches/io.github.yanbox.Yanbox. A manually recorded Desktop usage snapshot in this directory
is marked Cached. Yanbox does not automate the Claude interface or read authentication tokens.
It reads chat names from Claude metadata and the local Codex thread index in read-only mode.
Chat names can be visible to others. Yanbox does not store or display message bodies. Log formats are internal and may change.
If enabled, GitHub sync uses your existing GitHub CLI session to query github.com once a minute while the GitHub card
is visible. It requests up to five review rows, including repository names, PR numbers, links and checks.
The panel does not upload local session data or copy credentials.

## Roadmap

- Explicit approval requests and optional alerts
- Changes requested on your own PRs, local Git status, context usage and a unified inbox
- Presentation mode, phones, tablets and TVs
- Music, calendar and weather cards

## Development

```sh
swift test
swift run Yanbox --snapshot docs/panel.png
```

Codex, Claude and GitHub logos from [Lobe Icons](https://github.com/lobehub/lobe-icons) are bundled locally under the [MIT license](Sources/Yanbox/Logos/LICENSE).

Inspired by [PhoneBox](https://github.com/ersinkoc/phonebox); shares no code with it. MIT licensed.
