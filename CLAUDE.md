# Yanbox

Yanbox is a native macOS app that turns the MacBook display into a live dashboard while an external monitor is connected.
It uses Swift and the MIT licence. Speak Turkish with the user. Write code, comments, the README and `brain/` notes in English.

## Commands

- `swift test` runs the tests.
- `scripts/build-app.sh` builds `dist/Yanbox.app`.
- `swift run Yanbox --window` opens the dashboard in a regular window.
- `swift run Yanbox --snapshot <file.png>` renders demo data. Add `--edit` for Customize or `--live` for real readings.

Live snapshots contain real project names. Keep them out of the repository.

## Project memory

The current status loads automatically below. Read the other notes as needed.

- Read `brain/decisions.md` before changing or revisiting a decision.
- Read `brain/architecture.md` before editing code.
- Read `brain/lessons.md` before building, testing or working on displays.
- See `brain/ideas.md` for open ideas and rejected directions.

After meaningful work, maintain these notes without waiting for a request.

1. Rewrite `brain/status.md` to describe the current state. Keep history in other notes.
2. Record user decisions in `brain/decisions.md` and unexpected findings in `brain/lessons.md`.
3. Update `brain/architecture.md` when the structure changes and remove completed items from `brain/ideas.md`.

Keep notes brief and explain why. Distinguish verified results from assumptions. Update existing entries first,
remove incorrect information and avoid repeating details available in the code or Git history.
This repository is public. Keep personal information, secrets and names of unrelated projects out of it.

@brain/status.md
