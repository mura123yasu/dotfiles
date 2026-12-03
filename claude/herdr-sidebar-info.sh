#!/usr/bin/env bash
# herdr のサイドバーの 2 行目に出す情報を送る（表示位置は ~/.config/herdr/config.toml）。
#
# statusline-command.sh から、statusline の入力 JSON を stdin に渡して呼ばれる。
# herdr の外（HERDR_PANE_ID が無い）では何もしない。
#
# - Agents: 状態の文字（日本語）、最後に動いてからの時間（$ago）、context の使用率（$ctx）、
#           リモートコントロールにつながっていれば「RC」（$rc）
# - Spaces: そのスペースのセッション数と、完了・確認待ち・処理中の件数（$summary）
#
# statusline は頻繁に走るので、10 秒に 1 回まで・値が変わったときだけ送る。

[ -n "${HERDR_PANE_ID:-}" ] || exit 0
command -v herdr >/dev/null 2>&1 || exit 0
command -v jq >/dev/null 2>&1 || exit 0
export LC_ALL=C.UTF-8

input=$(cat)
source_id="claude-sidebar-info"

cache_dir="${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/herdr-sidebar-info"
mkdir -p "$cache_dir" 2>/dev/null || exit 0
key="${HERDR_PANE_ID//[^A-Za-z0-9]/_}"

now=$(date +%s)
stamp="$cache_dir/$key.time"
if [ -f "$stamp" ] && [ $((now - $(cat "$stamp" 2>/dev/null || echo 0))) -lt 10 ]; then
  exit 0
fi
lock="$cache_dir/$key.lock"
mkdir "$lock" 2>/dev/null || exit 0
trap 'rmdir "$lock" 2>/dev/null' EXIT
printf '%s' "$now" >"$stamp"

pane_json=$(herdr pane get "$HERDR_PANE_ID" 2>/dev/null) || exit 0
status=$(printf '%s' "$pane_json" | jq -r '.result.pane.agent_status // empty')
ws_id=$(printf '%s' "$pane_json" | jq -r '.result.pane.workspace_id // empty')

# --- 最後に動いてからの時間（処理中は出さない） ---
ago=""
transcript=$(printf '%s' "$input" | jq -r '.transcript_path // empty' 2>/dev/null)
if [ "$status" != "working" ] && [ -n "$transcript" ] && [ -f "$transcript" ]; then
  mtime=$(stat -c %Y "$transcript" 2>/dev/null || stat -f %m "$transcript" 2>/dev/null)
  if [ -n "$mtime" ]; then
    d=$((now - mtime))
    if [ "$d" -lt 60 ]; then
      ago="たった今"
    elif [ "$d" -lt 3600 ]; then
      ago="$((d / 60))分前"
    elif [ "$d" -lt 86400 ]; then
      ago="$((d / 3600))時間前"
    else
      ago="$((d / 86400))日前"
    fi
  fi
fi

# --- context の使用率 ---
ctx=""
used_pct=$(printf '%s' "$input" | jq -r '.context_window.used_percentage // empty' 2>/dev/null)
[ -n "$used_pct" ] && ctx="ctx $(printf '%.0f' "$used_pct")%"

# --- リモートコントロールにつながっているか ---
# statusline の入力には無いので、Claude Code がプロセスごとに書く ~/.claude/sessions/<pid>.json を見る。
# 同じ session_id のファイルが古いプロセスの分も残っているので、生きているプロセスのものだけ使う
rc=""
session_id=$(printf '%s' "$input" | jq -r '.session_id // empty' 2>/dev/null)
if [ -n "$session_id" ]; then
  for f in $(grep -lF "\"$session_id\"" "$HOME"/.claude/sessions/*.json 2>/dev/null); do
    pid=$(basename "$f" .json)
    kill -0 "$pid" 2>/dev/null || continue
    [ -n "$(jq -r '.bridgeSessionId // empty' "$f" 2>/dev/null)" ] && rc="RC"
  done
fi

# token の値は空にできないので、空のときは消す
token_arg() {
  if [ -n "$2" ]; then
    printf '%s\n' "--token" "$1=$2"
  else
    printf '%s\n' "--clear-token" "$1"
  fi
}

# 状態の文字。idle も目立たない文字で出す（何も出さないと記号だけが並んで落ち着かない）
pane_args=(
  --state-label "idle=待機" --state-label "working=処理中" --state-label "done=完了"
  --state-label "blocked=確認待ち" --state-label "unknown=?"
)
mapfile -t extra < <(token_arg ago "$ago"; token_arg ctx "$ctx"; token_arg rc "$rc")
pane_args+=("${extra[@]}")

pane_cache="$cache_dir/$key.pane"
pane_sig=$(printf '%s\n' "${pane_args[@]}")
if [ "$(cat "$pane_cache" 2>/dev/null)" != "$pane_sig" ]; then
  herdr pane report-metadata "$HERDR_PANE_ID" --source "$source_id" "${pane_args[@]}" >/dev/null 2>&1 \
    && printf '%s' "$pane_sig" >"$pane_cache"
fi

# --- スペースの集計 ---
[ -n "$ws_id" ] || exit 0
summary=$(herdr agent list 2>/dev/null | jq -r --arg w "$ws_id" '
  [.result.agents[] | select(.workspace_id == $w) | .agent_status] as $s
  | def n(x): [$s[] | select(. == x)] | length;
  ["\($s | length)件"]
  + (if n("done") > 0 then ["完了\(n("done"))"] else [] end)
  + (if n("blocked") > 0 then ["確認待ち\(n("blocked"))"] else [] end)
  + (if n("working") > 0 then ["処理中\(n("working"))"] else [] end)
  | join(" · ")
') || exit 0
[ -n "$summary" ] || exit 0

ws_cache="$cache_dir/ws_${ws_id//[^A-Za-z0-9]/_}"
if [ "$(cat "$ws_cache" 2>/dev/null)" != "$summary" ]; then
  herdr workspace report-metadata "$ws_id" --source "$source_id" --token "summary=$summary" >/dev/null 2>&1 \
    && printf '%s' "$summary" >"$ws_cache"
fi
exit 0
