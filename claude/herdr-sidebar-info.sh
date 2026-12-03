#!/usr/bin/env bash
# herdr のサイドバーの 2 行目に出す情報を送る（表示位置は ~/.config/herdr/config.toml）。
#
# - Agents 2 行目: 「done · 3m ago / RC」
#   状態の単語は状態ごとのトークン（$st_working / $st_done / $st_blocked / $st_idle）に入れて、
#   色は config.toml で単語にだけ付ける。残り（経過時間・RC）は $rest に入れて色なしで出す
# - Spaces 2 行目: 「3 sessions / 1 done / 1 working」（$summary）
#
# 呼ばれ方は 2 通り:
# - statusline-command.sh から、statusline の入力 JSON を stdin に渡して（引数なし）。
#   経過時間に使う transcript のパスと RC の有無を覚えて表示を更新し、見張り役が居なければ起動する。
#   statusline は頻繁に走るので 10 秒に 1 回まで
# - `--watch`: 見張り役。herdr の状態が変わるのを `herdr agent wait` で待って、すぐ表示を更新する。
#   statusline は承認待ちの画面などで再描画されないので、statusline だけだと状態の表示が遅れる。
#   ペインが閉じるか、ペインの Claude Code が終わったら抜ける
#
# herdr の外（HERDR_PANE_ID が無い）では何もしない。

[ -n "${HERDR_PANE_ID:-}" ] || exit 0
command -v herdr >/dev/null 2>&1 || exit 0
command -v jq >/dev/null 2>&1 || exit 0
export LC_ALL=C.UTF-8

source_id="claude-sidebar-info"
cache_dir="${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/herdr-sidebar-info"
mkdir -p "$cache_dir" 2>/dev/null || exit 0
key="${HERDR_PANE_ID//[^A-Za-z0-9]/_}"

# --- 表示を作って送る: render <status> <pane_id> ---
render() {
  local status="$1" pane_id="$2" now ago="" transcript rc mtime d state_key rest k
  now=$(date +%s)
  transcript=$(cat "$cache_dir/$key.transcript" 2>/dev/null)
  rc=$(cat "$cache_dir/$key.rc" 2>/dev/null)

  # 最後に動いてからの時間（処理中は出さない）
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

  case "$status" in
    working | done | blocked) state_key="$status" ;;
    *) state_key="idle"; status="${status:-idle}" ;;
  esac
  rest=$(printf '%s\n' "$ago" "$rc" | awk 'NF' | paste -sd '/' - | sed 's#/# / #g')

  local args=(
    # 以前の版が送っていた token と状態ラベルを消す
    --clear-token ago --clear-token ctx --clear-token rc --clear-token title --clear-token info
    --clear-state-labels
  )
  for k in working done blocked idle; do
    if [ "$k" = "$state_key" ]; then
      args+=(--token "st_$k=$status")
    else
      args+=(--clear-token "st_$k")
    fi
  done
  # token の値は空にできないので、空のときは消す
  if [ -n "$rest" ]; then
    args+=(--token "rest=$rest")
  else
    args+=(--clear-token rest)
  fi

  local cache="$cache_dir/$key.pane" sig
  sig=$(printf '%s\n' "${args[@]}")
  if [ "$(cat "$cache" 2>/dev/null)" != "$sig" ]; then
    herdr pane report-metadata "$pane_id" --source "$source_id" "${args[@]}" >/dev/null 2>&1 \
      && printf '%s' "$sig" >"$cache"
  fi
}

# --- スペースの集計を送る: summary <workspace_id> ---
summary() {
  local ws_id="$1" text cache
  [ -n "$ws_id" ] || return
  text=$(herdr agent list 2>/dev/null | jq -r --arg w "$ws_id" '
    [.result.agents[] | select(.workspace_id == $w) | .agent_status] as $s
    | def n(x): [$s[] | select(. == x)] | length;
    ["\($s | length) " + (if ($s | length) == 1 then "session" else "sessions" end)]
    + (if n("done") > 0 then ["\(n("done")) done"] else [] end)
    + (if n("blocked") > 0 then ["\(n("blocked")) blocked"] else [] end)
    + (if n("working") > 0 then ["\(n("working")) working"] else [] end)
    | join(" / ")
  ') || return
  [ -n "$text" ] || return
  cache="$cache_dir/ws_${ws_id//[^A-Za-z0-9]/_}"
  if [ "$(cat "$cache" 2>/dev/null)" != "$text" ]; then
    herdr workspace report-metadata "$ws_id" --source "$source_id" --token "summary=$text" >/dev/null 2>&1 \
      && printf '%s' "$text" >"$cache"
  fi
}

# --- 見張り役 ---
if [ "${1:-}" = "--watch" ]; then
  printf '%s' "$$" >"$cache_dir/$key.watch"
  while :; do
    pane_json=$(herdr pane get "$HERDR_PANE_ID" 2>/dev/null) || exit 0
    [ -n "$(printf '%s' "$pane_json" | jq -r '.result.pane.agent // empty')" ] || exit 0
    pane_id=$(printf '%s' "$pane_json" | jq -r '.result.pane.pane_id // empty')
    status=$(printf '%s' "$pane_json" | jq -r '.result.pane.agent_status // empty')
    ws_id=$(printf '%s' "$pane_json" | jq -r '.result.pane.workspace_id // empty')
    [ -n "$pane_id" ] || exit 0
    render "$status" "$pane_id"
    summary "$ws_id"

    # いまと違う状態になるまで待つ（5 分ごとに起きて経過時間も更新する）
    until_args=()
    for s in idle working blocked done unknown; do
      [ "$s" = "$status" ] || until_args+=(--until "$s")
    done
    started=$(date +%s)
    out=$(herdr agent wait "$pane_id" "${until_args[@]}" --timeout 300000 2>&1)
    # タイムアウト以外ですぐ失敗したとき（ペインが動いた直後など）に空回りしないよう、少し待つ
    if [ $(($(date +%s) - started)) -lt 1 ] && ! printf '%s' "$out" | grep -q '"agent_status"'; then
      sleep 2
    fi
  done
fi

# --- statusline から ---
input=$(cat)

now=$(date +%s)
stamp="$cache_dir/$key.time"
if [ -f "$stamp" ] && [ $((now - $(cat "$stamp" 2>/dev/null || echo 0))) -lt 10 ]; then
  exit 0
fi
lock="$cache_dir/$key.lock"
mkdir "$lock" 2>/dev/null || exit 0
trap 'rmdir "$lock" 2>/dev/null' EXIT
printf '%s' "$now" >"$stamp"

printf '%s' "$input" | jq -r '.transcript_path // empty' 2>/dev/null >"$cache_dir/$key.transcript"

# リモートコントロールにつながっているか。statusline の入力には無いので、
# Claude Code がプロセスごとに書く ~/.claude/sessions/<pid>.json を見る。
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
printf '%s' "$rc" >"$cache_dir/$key.rc"

pane_json=$(herdr pane get "$HERDR_PANE_ID" 2>/dev/null) || exit 0
pane_id=$(printf '%s' "$pane_json" | jq -r '.result.pane.pane_id // empty')
status=$(printf '%s' "$pane_json" | jq -r '.result.pane.agent_status // empty')
ws_id=$(printf '%s' "$pane_json" | jq -r '.result.pane.workspace_id // empty')
[ -n "$pane_id" ] || exit 0
render "$status" "$pane_id"
summary "$ws_id"

# 見張り役が居なければ起動する（statusline の終了に巻き込まれないよう、別セッションで切り離す）
watch_pid=$(cat "$cache_dir/$key.watch" 2>/dev/null)
if [ -z "$watch_pid" ] || ! kill -0 "$watch_pid" 2>/dev/null; then
  if command -v setsid >/dev/null 2>&1; then
    setsid nohup bash "$(readlink -f "$0")" --watch </dev/null >/dev/null 2>&1 &
  else
    # macOS には setsid が無い
    nohup bash "$(readlink -f "$0")" --watch </dev/null >/dev/null 2>&1 &
  fi
fi
exit 0
