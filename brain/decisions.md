# Decisions

Keep the newest entries first. Mark replaced decisions as superseded and preserve the original reasoning.

## 2026-12-26 · Write project memory in English

The user requested English project notes. Use English for the filenames, contents and future updates. Continue speaking Turkish with the user.

## 2026-12-26 · Choose Grid or Slider for each group

The user wants inactive slides to stop fetching data. The view and sampling plan use the same visible children.
Slides advance manually. The selected card ID stays the same when members change order.

## 2026-12-26 · Position cards by drop location

This supersedes grouping by dropping in the centre. The user wanted to swap cards by dropping one on another
and position a card on any of four sides. Use the menu to group cards.

## 2026-12-26 · Allow nested groups of core cards

The user wants related readings in a single card. Preserve each child’s size and style when a group is dissolved.

**Superseded gesture.** Dropping in the centre originally created a group. Dropping near an edge moved the card.

## 2026-12-26 · Centre the glass toolbar at the bottom

The toolbar replaces the Customize button in the top right. The user wants to personalise each card independently.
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
