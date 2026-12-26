# Yanbox roadmap

The [dashboard screenshot](../docs/panel.png) shows the SwiftUI design. The [early prototype](../docs/cards.html) uses simulated data.

## 1 · AI chats

Show the chat title, tool, status and time since the last event. Distinguish open questions, errors, work in progress,
replies and cancellations. Use a short ID when a chat has no title. A completed reply carries no information about
whether the user has read it.

Next, verify approval requests through [Claude hooks](https://code.claude.com/docs/en/hooks) and the
[Codex App Server](https://developers.openai.com/codex/app-server/).

## 2 · AI limits

Read the remaining percentage and reset time from local Codex records and the optional
[Claude status line](https://code.claude.com/docs/en/statusline). Leave missing data unknown.
Consider one alert per usage window at each threshold of 20% and 5% remaining. The activity chart is out of scope.

## 3 · GitHub

- For selected repositories, show [PRs awaiting my review](https://cli.github.com/manual/gh_search_prs), requested changes on my own PRs and [Actions results](https://cli.github.com/manual/gh_run_list). Match the latest run to the relevant commit. Open the PR or failed run on click.
- With sync enabled, use the existing GitHub CLI session for read-only queries. Start with a 60-second interval and back off when rate limited. Distinguish offline, sign-in required and empty results. Show the last sync time. Never copy credentials.

## 4 · Additional ideas

- **Your turn** combines approvals, replies and reviews across tools and counts each event once.
- **Local Git** shows the branch, changed file count and unpushed commits offline.
- **Context** shows context usage and the last compaction time for the active session when available.
- **Presentation mode** hides project and repository names. A developer preset could place these cards with one click.

See [Ideas](ideas.md) for other product directions.
