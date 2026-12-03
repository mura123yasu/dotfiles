#!/usr/bin/env bash
# herdr のサイドバーの 2 行目に出す情報を送る（表示位置は ~/.config/herdr/config.toml）。
#
# statusline-command.sh から、statusline の入力 JSON を stdin に渡して呼ばれる。
# herdr の外（HERDR_PANE_ID が無い）では何もしない。
#
# - Agents 1 行目: 「セッション名 / スペース名」（$title）
# - Agents 2 行目: 「idle / 49m ago / RC」（$info）。working / done / blocked は state_text で色付きに出す
# - Spaces 2 行目: 「3 sessions / 1 done / 1 working」（$summary）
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
      ago="just now"
    elif [ "$d" -lt 3600 ]; then
      ago="$((d / 60))m ago"
    elif [ "$d" -lt 86400 ]; then
      ago="$((d / 3600))h ago"
    else
      ago="$((d / 86400))d ago"
    fi
  fi
fi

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

# --- 1 行目: 「セッション名 / スペース名」 ---
name=$(printf '%s' "$input" | jq -r '.session_name // empty' 2>/dev/null)
ws_label=""
[ -n "$ws_id" ] && ws_label=$(herdr workspace get "$ws_id" 2>/dev/null | jq -r '.result.workspace.label // empty')
title=$(printf '%s\n' "$name" "$ws_label" | awk 'NF' | paste -sd '/' - | sed 's#/# / #g')

# --- 2 行目: 「idle / 49m ago / RC」 ---
# working / done / blocked は herdr の state_text（状態ごとの色）で出す。
# idle は色を付けずに、ほかの情報と同じ色で出したいので、state_text では見えない文字にして $info の先頭に入れる
# （state_text は空にできない。空文字や半角スペースは受け付けられないので U+2800 点字の空白を使う）
idle_word=""
[ "$status" = "idle" ] && idle_word="idle"
info=$(printf '%s\n' "$idle_word" "$ago" "$rc" | awk 'NF' | paste -sd '/' - | sed 's#/# / #g')

# token の値は空にできないので、空のときは消す
token_arg() {
  if [ -n "$2" ]; then
    printf '%s\n' "--token" "$1=$2"
  else
    printf '%s\n' "--clear-token" "$1"
  fi
}

pane_args=(
  --state-label "idle=⠀" --state-label "working=working" --state-label "done=done"
  --state-label "blocked=blocked" --state-label "unknown=?"
  # 以前の版が送っていた token を消す
  --clear-token ago --clear-token ctx --clear-token rc
)
mapfile -t extra < <(token_arg title "$title"; token_arg info "$info")
pane_args+=("${extra[@]}")

pane_cache="$cache_dir/$key.pane"
pane_sig=$(printf '%s\n' "${pane_args[@]}")
if [ "$(cat "$pane_cache" 2>/dev/null)" != "$pane_sig" ]; then
  herdr pane report-metadata "$HERDR_PANE_ID" --source "$source_id" "${pane_args[@]}" >/dev/null 2>&1 \
    && printf '%s' "$pane_sig" >"$pane_cache"
fi

# --- スペースの集計: 「3 sessions / 1 done / 1 working」 ---
[ -n "$ws_id" ] || exit 0
summary=$(herdr agent list 2>/dev/null | jq -r --arg w "$ws_id" '
  [.result.agents[] | select(.workspace_id == $w) | .agent_status] as $s
  | def n(x): [$s[] | select(. == x)] | length;
  ["\($s | length) " + (if ($s | length) == 1 then "session" else "sessions" end)]
  + (if n("done") > 0 then ["\(n("done")) done"] else [] end)
  + (if n("blocked") > 0 then ["\(n("blocked")) blocked"] else [] end)
  + (if n("working") > 0 then ["\(n("working")) working"] else [] end)
  | join(" / ")
') || exit 0
[ -n "$summary" ] || exit 0

ws_cache="$cache_dir/ws_${ws_id//[^A-Za-z0-9]/_}"
if [ "$(cat "$ws_cache" 2>/dev/null)" != "$summary" ]; then
  herdr workspace report-metadata "$ws_id" --source "$source_id" --token "summary=$summary" >/dev/null 2>&1 \
    && printf '%s' "$summary" >"$ws_cache"
fi
exit 0
