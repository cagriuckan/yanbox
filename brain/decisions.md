# Decisions

Keep the newest entries first. Mark replaced decisions as superseded and preserve the original reasoning.

## 2026-12-27 · Resize in finer steps and from the gaps between cards

The user wanted more flexible sizing. Widths now snap to twelfths of the panel and heights to thirds of a row.
Dragging the gap between two cards resizes both sides and leaves the rest alone. The corner still resizes one card
and lets the others flow. Cards always fill the panel, so a chosen size can give way when no arrangement fits it.
This supersedes measuring widths in quarters.

## 2026-12-27 · Click a card to customise it

**Superseded gesture.** A right-click or long press opens it now. The button stays removed.

The user asked to remove the Customize button and open editing by clicking a card. The clicked card starts selected.
**Done** appears only while editing, and clicking outside the cards also finishes. The menu bar entry remains.

## 2026-12-27 · Choose the Claude limits source per card

The user wants both the app and the terminal supported and selectable. Terminal shows its own account even when Desktop
uses another one. Automatic keeps the account check.

Reading the Claude sign-in token to query Anthropic was considered and dropped. The [Claude Code terms](https://code.claude.com/docs/en/legal-and-compliance)
do not allow other apps to collect or use those credentials.

## 2026-12-27 · Resize cards by their corner and keep the toolbar short

The user found size buttons poor UX and the toolbar too crowded. Pulling the bottom-right corner resizes with
a live preview. Double-clicking it restores the automatic size. The toolbar holds only frequent
actions. Pinning the bar, staying on top and reset moved under **…**. This supersedes setting widths in the toolbar.

## 2026-12-27 · Sort by dragging through the grid and group by dropping

The user wants a drop onto a card to group and never reorder. Dragging to a card’s edge takes that slot and shifts the
cards in between, live. Cards wait 250 ms before making room so a grouping target holds still while the pointer
approaches. This supersedes swapping in the centre and exact placement on any of the four sides.

## 2026-12-27 · Open Customize with a right-click or a long press

This supersedes opening it with a click. A plain click does nothing outside Customize. Inside it, a right-click opens
the card menu, which is how grouped members are reached.

## 2026-12-27 · Treat a group and its members as one for visibility

A review of nested cards found groups that could not be brought back after all members were removed. Showing such a
group now shows its members, and the card list ticks only cards that can appear on the panel. Moving a card out of a
nested group always lifts it one level, whatever the group’s size.

## 2026-12-26 · Write project memory in English

The user requested English project notes. Use English for the filenames, contents and future updates. Continue speaking Turkish with the user.

## 2026-12-26 · Choose Grid or Slider for each group

The user wants inactive slides to stop fetching data. The view and sampling plan use the same visible children.
Slides advance manually. The selected card ID stays the same when members change order.

## 2026-12-26 · Position cards by drop location

**Superseded.** Dropping onto a card groups again, and edges sort the grid (see 2026-12-27).

This supersedes grouping by dropping in the centre. The user wanted to swap cards by dropping one on another
and position a card on any of four sides. Use the menu to group cards.

## 2026-12-26 · Allow nested groups of core cards

The user wants related readings in a single card. Preserve each child’s size and style when a group is dissolved.

**Superseded gesture.** Dropping in the centre originally created a group. Dropping near an edge moved the card.

## 2026-12-26 · Centre the glass toolbar at the bottom

The toolbar replaces the Customize button in the top right. Its own Customize button was later removed (see 2026-12-27). The user wants to personalise each card independently.
Save the glass finish, name, icon, colour and background for each copy.

## 2026-12-26 · Sample only visible cards

Stop each source when its last consumer disappears so closed cards use no CPU. Apply the same rule to filters.

## 2026-12-26 · Default to English and allow separate AI cards per provider

Users can place copies of the same card side by side for different providers. Each copy keeps its own filter and size.
“AI replied” means a response is complete. “Waiting for you” means the assistant asked the user a question.

## 2026-12-26 · Show AI limits and individual chats

The user wants one limits card and a title and status for each chat. Chats in the same project can cover different tasks.
Remove the session count chart. Use an optional Claude Code `statusLine` integration for limits.

## 2026-12-26 · Prioritise AI tools for new cards

The user prioritised limit tracking, completed replies, pending actions, live graphs and a GitHub card.
The dashboard should make it clear which task needs attention next. See the [roadmap](roadmap.md).

## 2026-12-26 · Customise cards directly on the dashboard

The user found direct editing easier than using the menu. Select a card and set its width. The other cards fill
the remaining space. Users can remove cards directly or use the menu bar.

**Superseded control.** The bottom toolbar replaces the original button in the top right.

## 2026-12-26 · Measure widths in quarters of the panel

**Superseded.** Widths are in twelfths (see 2026-12-27).

Choosing a card size fixes the landscape grid at four columns. A half-width card should stay half width when
other cards are added or removed.

## 2026-12-26 · Focus on MacBook owners who use external monitors

Use the spare MacBook display for monitoring cards inspired by phonebox. A possible second path is to mirror
a virtual display to a phone, tablet or TV.

**Superseded direction.** A general-purpose second monitor for dragging windows. The user wants monitoring cards,
and [OpenDisplay](https://github.com/peetzweg/opendisplay) already handles the general display use case.

## 2026-12-26 · Write Swift from scratch with no external dependencies

The goal is a small native macOS app. Forking phonebox would involve maintaining a large .NET and JavaScript codebase.
We borrowed the idea and wrote all the code independently.

## 2026-12-26 · Use the MIT licence

OpenDisplay and BetterCast use GPL-3.0. Keep their code out of this MIT project.

## 2026-12-26 · Name the app Yanbox

“Yan” plus “box” follows the phonebox naming pattern. The English pronunciation is “yan-baks”.
We ruled out Macbox because of Apple’s brand and an existing npm package, and Deskbox because of a large Windows app.
Lidboard appeared available. We chose Yanbox. Domain availability and trademark registration remain unchecked.
