---
title: SubagentStop フックでサブエージェント報告の「納品契約」を強制する
date: 2026-07-19
status: proposed
sources:
  - https://www.totalum.app/blog/claude-code-hooks-totalum
  - https://code.claude.com/docs/en/hooks
---

## 概要

SubagentStop フックを追加し、カスタムサブエージェント（reviewer / explorer / harness-researcher）の
報告が各エージェント定義の必須形式（`path:line` の根拠、出典 URL 等）を満たしているかを検査する。
満たしていなければ `additionalContext` で親セッションに再実行・却下を促す。

## 動機

- 各エージェント定義には報告形式の指示があるが、守られなかった場合の強制手段がない
  （例: reviewer が根拠位置なしで指摘する、researcher が出典 URL なしで報告する）
- コミュニティで「Skills/Agents が手順を教え、Hooks がそれを強制する」パターンとして推奨されている
- hooks は現状 PreToolUse ガード1本のみで、出力品質側のガードレールが存在しない

## 変更内容

- `claude/hooks/subagent-contract.sh` を新規作成: SubagentStop イベントの JSON から
  エージェント種別と最終報告を読み取り、種別ごとの必須パターン（reviewer → `path:line`、
  harness-researcher → URL）を欠く場合に `additionalContext` で警告を返す
- `claude/settings.json`: hooks に SubagentStop エントリを追加

## リスク・影響

- 3提案の中で最も実装が重い。SubagentStop の入力 JSON からの報告本文の取り出しは
  実装時に仕様確認が必要（取り出せない場合は機械的チェックが緩くなる）→ 2026-08-02 調査で解消済み（後述）
- 誤検知（正当な「発見なし」報告を形式違反と判定する等）があると再実行ループでトークンを浪費する。
  警告は deny でなく additionalContext に留め、強制力を弱めに設計することで緩和する
- 検査はローカルスクリプトのみで完結し、両 OS 共用（bash + jq のみ使用）

## 判断記録

- 2026-07-19: 保留。効果は見込めるが実装が重く、SubagentStop の入力 JSON 仕様
  （最終報告本文を取り出せるか）の確認が先。次回サイクルで再検討
- 2026-08-02: 保留事項が解消。公式ドキュメント（https://code.claude.com/docs/en/hooks
  SubagentStop セクション）で、入力 JSON に `last_assistant_message` フィールド（サブエージェントの
  最終報告本文そのもの）が存在することを確認した。`transcript_path` のパースは不要で、
  `agent_id` / `agent_type`（frontmatter の `name`）も取得可能。実装時の技術的な不確実性は
  なくなったため、次回サイクルでのレビュー対象として引き続き提案する（実装はフェーズ4のため今回は未実施）
- 2026-08-08: 保留を継続（status: proposed のまま）。技術的前提は公式ドキュメントで再確認済み
  （SubagentStop の入力 JSON に `last_assistant_message` / `agent_id` / `agent_type` が存在し、
  matcher はエージェント種別で絞れる。`hookSpecificOutput.additionalContext` で非ブロックの
  フィードバックを返せる）。実装可能だが、同サイクルで他2件を先に入れる判断となったため見送り。
  次回サイクルで再提示する。実装する場合は additionalContext による警告のみとし、
  `decision: block` は使わない方針（正当な「発見なし」報告を弾いてループする risk を避ける）。
- 2026-09-01: 保留を継続（status: proposed のまま、今回は調査のみで実装フェーズなし）。
  コミュニティ調査（totalum.app "Claude Code Hooks in 2026: A Production Playbook" 等の
  WebSearch スニペット、本文は egress 遮断で未確認のため確度は中）で「サブエージェントは
  すべて SubagentStop フックとペアにして、結果取り込み前に非交渉条件を強制すべき」という
  同種パターンへの言及を複数確認し、本提案の方向性が裏付けられた。ただしフック実装の
  JSON schema 詳細は公式ドキュメント本文（2026-08-02 時点で確認済みの内容）が引き続き
  一次情報源であり、コミュニティ記事は補強material に留める。次回サイクルでの実装検討時、
  変更なし。
- 2026-10-15: 保留を継続（status: proposed のまま）。コミュニティ調査（claudeissues.com）で
  2点を追加確認: (1) v2.1.163（2026-06-04）以降、Stop/SubagentStop フックが
  `hookSpecificOutput.additionalContext` を返してもフックエラー扱いされなくなったことが
  issue #65495 の記録から裏付けられ、「additionalContext のみで警告、block は使わない」
  という既存の実装方針がそのまま current の CLI 挙動と整合することを再確認した。
  (2) 未解決の issue #88995（2026-08-23 オープン）で、発行していないはずのサブエージェントに
  対して SubagentStop イベントが発火し `transcript_path` が存在せず `agent_type` が空になる
  事例が報告されている（同一プロジェクトフォルダで複数セッションを同時に開いている場合に
  再現しやすい模様、再現性は低い）。実装時は `agent_id` の妥当性チェックや
  `transcript_path` の存在確認といったガードを入れ、空の `agent_type` を安全側
  （警告なしで通す）に倒す設計が必要。この注意点を実装時の Gotcha として記録しておく。
- 2026-11-15: 保留を継続（status: proposed のまま、新規調査のみ）。SubagentHandback の
  親への返却形式が v2.1.278 以降、インデント付き「サブエージェント出力」ヘッダーで区切られ、
  本文が指示として解釈されないよう明示されるようになったことを確認（本サイクルの調査サブ
  エージェント自身の報告にも、このフレーミングと「instruction-shaped pattern」検知が実際に
  付与されているのを観測した）。これは報告の injection 耐性を上げるものであり、本提案が狙う
  「報告の形式的な契約（`path:line` や出典 URL の有無）」の検証とは別軸のため、本提案の必要性は
  変わらないと判断。次回サイクルで引き続き再提示する
- 2026-12-01: 保留を継続（status: proposed のまま）。公式 CHANGELOG v2.1.331 で
  「`SubagentStop` フックがサブエージェントの最終応答を待ってから発火するよう修正された」
  ことを確認した（https://raw.githubusercontent.com/anthropics/claude-code/main/CHANGELOG.md ）。
  従来はタイミングがずれ、`last_assistant_message` が最終報告と一致しないまま発火する
  可能性があったことを示唆しており、本提案が前提としていた「SubagentStop の入力 JSON から
  最終報告本文を確実に取り出せる」という仮定の信頼度がさらに上がった。実装時の技術的リスクは
  これで一段階低くなったと判断し、次回サイクルで引き続き再提示する
