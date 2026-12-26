# Handover · 2026-12-26

This is the original handover for a new contributor or session. [Status](status.md) takes precedence
where the project has changed since this note was written.

## Overview

Yanbox is a menu bar app that turns a MacBook’s built-in display into a live dashboard while an external
monitor is connected. It uses Swift, targets macOS 14+, has no external dependencies and uses the MIT
licence. Phonebox inspired the idea. All code was written from scratch. The first version (0.1.0) works,
and the [source is public](https://github.com/cagriuckan/yanbox). There is no prebuilt release yet.

## Completed at handover

- An eight-card dashboard, display detection and a menu bar interface.
- On-panel controls for card width, height, movement, removal and restoration.
- Project memory and the public repository.

## Verified at handover

- All ten tests passed and a clean clone from GitHub built successfully.
- With a Dell monitor connected, the panel appeared below the menu bar on the MacBook display. The user saw and liked the layout.
- The Customize button, card selection, half width, removal, restoration, dragging and saving were tested at full size.

See [untested items](status.md#untested) for outstanding checks.

## Known limitations at handover

- With eight cards visible, enlarging one added a third row and reduced the height of each card.
- Claude Code sessions appeared idle after ten minutes without log entries, even if work continued.
- The app was signed locally. Copying it to another Mac could trigger a macOS warning.
- The README used Turkish screenshots with English text.

## Options under consideration at handover

1. **Phones, tablets and TVs** were the largest and riskiest option. Start with a small prototype that creates and removes a virtual display. Warn the user first because the display layout may change briefly.
2. **New cards** included music, calendar and weather. Calendar requires permission and weather requires a network request. Update the README privacy section accordingly.
3. **English README screenshots** were a small task.

## Getting started

1. Read [CLAUDE.md](../CLAUDE.md), [Decisions](decisions.md) and [Architecture](architecture.md).
2. Run `swift test` and `scripts/build-app.sh` to verify the starting point.
3. To test the panel, open the MacBook lid and connect a second display. Otherwise run `swift run Yanbox --window`.
4. This checkout uses HTTPS with the existing `gh` session for pushes and a private GitHub email address for commits. Configure both again in a fresh clone.
