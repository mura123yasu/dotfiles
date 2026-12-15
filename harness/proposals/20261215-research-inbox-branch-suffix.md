---
title: research-inbox 固定ブランチ運用を「同一ブランチ名の再利用」前提から「パターン一致での継続」に直す
date: 2026-12-15
status: proposed
sources:
  - 本リポジトリの実際のブランチ・PR 状態（origin/harness/research-inbox-a8rjtr, origin/harness/research-inbox-wgqpf7, PR #68, PR #69）
  - https://code.claude.com/docs/en/routines（scheduled task の仕様本体。本文一部のみ確認）
---

## 概要

`claude/skills/harness-improve/SKILL.md` の「定期実行は固定ブランチ `harness/research-inbox` を使う」という
フェーズ5の指示を、「ブランチ名が毎回同じである」という前提から「`harness/research-inbox` で始まるブランチの
うち未マージのものを探して継続する」という指示に直す。CLAUDE.md の運用ルール（PR を溜めない）自体は変えない。

## 動機

2026-12-01 サイクル（PR #68「未マージの定期調査 PR 7本を統合」）で、今後は固定ブランチ
`harness/research-inbox` に積み続け、新しい PR を作らない運用に切り替える判断がされた。
research-log.md にも「次回サイクルも同じ固定ブランチ名を使うこと」と明記されている。

ところが今回（2026-12-15）実際にサイクルを回すと、このリポジトリを動かす実行環境は
セッションごとに `harness/research-inbox-<ランダムサフィックス>`（例: 前回は `-a8rjtr`、今回は
`-wgqpf7`）という形でブランチ名を自動生成しており、セッション側から任意のブランチ名
（`harness/research-inbox` そのもの）を指定してチェックアウト・push することができない
（別ブランチへの push は明示的な許可なしに行わないという運用上の制約がある）。

その結果、「固定ブランチ名を再利用する」という前提そのものが成立せず、このままだと
毎回サフィックス違いの新しいブランチ・PR が生成され続け、PR #68 が解決しようとした
「未レビューの PR が溜まる」問題がそのまま再発する。今回は a8rjtr ブランチの内容を
手動で `wgqpf7` にマージしてから続行する回避策を取ったが、次回以降も同じ手間が必要になる。

今回の調査で公式ドキュメント（`code.claude.com/docs/en/routines`）も確認した。
「Claude creates `claude/`-prefixed branches for its changes」「Claude Code doesn't reuse
sessions across events」との記載があり、セッション間でブランチ名を固定で再利用する仕組みは
公式には見当たらない。サフィックス付与の具体的な規則（ランダム文字列の生成方法等）も
ドキュメントに記載がなく、挙動は環境依存・無保証と見るべきという裏付けが取れた
（プロンプト側でブランチ名を明示指定した場合の挙動は未検証）。

## 変更内容

- `claude/skills/harness-improve/SKILL.md` フェーズ5の記述を変更:
  - 「ブランチ `harness/research-inbox` があれば」ではなく「`harness/research-inbox-*`
    （ワイルドカード）に一致する未マージブランチ・PR があれば、その中から最新のものを選び、
    `git merge` でその内容を今回の作業ブランチに取り込んでから続行する」という手順に直す
  - 新しい PR を作らざるを得ない場合（＝前回ブランチへの直接 push が環境上できない場合）は、
    PR 本文に「直前の未マージ inbox PR（#番号）の内容を引き継いで作成した。レビュー後はそちらを
    close してよい」と明記する運用を追加する
  - 併せて `harness/research-log.md` のテンプレート注記にも、確認範囲の起点は「main の
    research-log.md」ではなく「その時点で開いている最新の inbox 系ブランチの research-log.md」
    である旨を一言添える
- 実装自体は次回 `/harness-improve` 実行時にユーザーがレビューした上で行う（本提案はフェーズ4を含まない）

## リスク・影響

- ブランチ名のパターンマッチングは `gh api` でのブランチ一覧・PR 一覧取得が前提になり、
  調査フェーズの手順がわずかに増える（ただし今回すでに同等の調査を手動で行っており、
  手順化するだけで追加のリスクは小さい）
- 実行環境のブランチ自動命名仕様が将来変わればこの前提も崩れる。もし環境側で「同一セッション
  内の再実行なら同じブランチ名を維持する」等の挙動が確認できれば、この提案は不要になる
  （次回サイクルで環境の挙動を再確認してから実装判断するのが安全）
- 他 OS（Mac / WSL）側のローカル実行では元々 `harness/research-inbox` を文字通り使えるため、
  クラウド実行環境（本件のような自動サフィックス付与環境）向けの分岐が必要になる可能性がある
