#!/bin/sh
# Claude Code statusLine adapter. Persist only the two usage windows.
set -eu
# Claude invokes this command independently of the panel. Skip parsing and writes when unused.
flag="$HOME/Library/Caches/io.github.yanbox.Yanbox-claude.pid"
[ -r "$flag" ] && read -r pid < "$flag" || exit 0
case "$pid" in ""|*[!0-9]*) exit 0 ;; esac
kill -0 "$pid" 2>/dev/null || exit 0
umask 077
dir="$HOME/.claude/yanbox"
mkdir -p "$dir"
tmp=$(mktemp "$dir/limits.XXXXXX")
trap 'rm -f "$tmp"' EXIT
/usr/bin/jq -c '
  def window: select((.used_percentage | type) == "number" and
                      (.resets_at | type) == "number") | {used_percentage, resets_at};
  .rate_limits | {five_hour: (.five_hour | window // null), seven_day: (.seven_day | window // null)}
  | select(.five_hour != null or .seven_day != null)
' > "$tmp"
if [ -s "$tmp" ]; then
  /usr/bin/jq -r '[["5h",.five_hour],["7d",.seven_day]] |
    map(select(.[1] != null) | "\(.[0]) \(100 - .[1].used_percentage | round)%") |
    "Claude · " + join(" · ") + " left"' "$tmp"
  mv "$tmp" "$dir/limits.json"
fi
