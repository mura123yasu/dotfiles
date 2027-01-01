---
title: 無人実行向けに github-push スキルを permissions.allow に追加する
date: 2026-11-15
status: proposed
sources:
  - https://raw.githubusercontent.com/anthropics/claude-code/main/CHANGELOG.md（v2.1.325）
---

## 概要

`claude/settings.json` の `permissions.allow` に `"Skill(github-push)"` を追加する。

## 動機

- 公式 CHANGELOG v2.1.325 で、`allowed-tools` や `hooks` を宣言するスキルをスケジュールタスク・
  `/loop` が無人実行する前に確認を求めるようになったと確認した。無人実行を継続するには
  `permissions.allow` に `Skill(<name>)` を追加する必要がある
- 本リポジトリの `claude/skills/github-push/SKILL.md` は frontmatter に `allowed-tools`
  （`Bash(git ...)`, `Bash(gh pr create:*)` 等）を宣言しており、この新しい確認ゲートの対象になる
- `github-push` は PR 作成を伴う作業の最終段で使われるため、`/loop` や将来のスケジュールタスクで
  無人実行される可能性がある。確認待ちで無人実行がブロックされると、タスクが完了できずに終わる
  （今回のサイクル自体もスケジュールタスクとして動いている）
- 他スキル（`harness-improve`, `dotfiles-drift-check`, `park`, `wip`）は現状 `allowed-tools` /
  `hooks` を宣言していないため、今回の変更の対象外と確認した

## 変更内容

- `claude/settings.json` の `permissions.allow` に `"Skill(github-push)"` を追加
- `claude/rules/model-routing.md` または `harness/README.md` に一文追記: 今後
  `allowed-tools` / `hooks` を宣言する新スキルを追加する際は、無人実行させる想定があれば
  同時に `permissions.allow` へ `Skill(<name>)` を追加すること

## リスク・影響

- `Skill(<name>)` 許可の正確な効果（スキル実行そのものの確認のみを免除するのか、内部で使う
  個々のコマンドの permissions まで拘束するのか）は settings-reference の記述を実装前に
  `claude-code-guide` エージェントで確認すること（SKILL.md Gotchas 準拠）。
  スキル内部の各 Bash コマンドは `allowed-tools` と既存の `permissions.allow/ask/deny` で
  別途制御されているため、過剰な権限付与にはならない見込みだが未確証
- 両 OS（macOS / WSL）で共通の `settings.json` のため、影響範囲は両端末

## 追記（2026-12-15）

公式 CHANGELOG v2.1.345 で「skill/command/agent が宣言するフックの承認確認は auto mode では無視される」
という変更を確認した（本サイクルの調査自体も auto mode の scheduled task として実行されている）。
「無視される」の具体的な意味（常に許可扱いで素通りするのか、常に拒否扱いで無人実行が止まるのか）が
調査報告の時点では確定できていない。もし「常に拒否」側であれば、本提案の `permissions.allow` への
`Skill(github-push)` 追加だけでは無人実行時の確認待ちを回避できず、別の対処（`denyInsteadOfPrompting`
の提案 `20261115-deny-instead-of-prompting.md` との組み合わせ等）が必要になる可能性がある。
実装前に `claude-code-guide` エージェントで v2.1.325（確認ゲート導入）と v2.1.345（auto mode での
扱い）の正確な挙動を合わせて確認すること（SKILL.md Gotchas 準拠）。

## 追記（2027-01-01）

今回の調査で2点、関連情報を確認した。

1. 公式ドキュメント（hooks 仕様）に、`PermissionRequest` フックイベントが存在することを確認した。
   プロンプト表示の**前**に発火し、`decision.behavior: allow/deny` に加え `updatedPermissions`
   （`addRules`/`setMode`/`addDirectories` 等）で権限設定自体を書き換えられる。本提案が前提とする
   「`permissions.allow` への静的な追記」とは別に、「フック側で動的に安全性判定して allow/deny
   を返す」という選択肢が公式に存在することが分かった
2. コミュニティ（GitHub `shanraisshan/claude-code-best-practice` README、2026-12-18 時点で
   GitHub Trending 入り、本文を実際に取得して確認済み）に「permission request を hook 経由で
   モデル（Opus 相当）にレビューさせ、安全なものは自動承認する（'do not babysit'）」という
   実践パターンの言及があった

ただし、この「モデルによる自動承認」路線は、本提案および `20261115-deny-instead-of-prompting.md`
が取っている「無人実行では安全側＝ deny に倒す」という方針とは**逆方向**（安全側＝ allow に倒す）
であり、確率的な分類器の判断に権限そのものを委ねることになる。採用するかどうかは別途の判断が
要る競合案として記録するに留め、本提案の方向性（`permissions.allow` への静的追記 → 必要なら
`denyInsteadOfPrompting` 提案と組み合わせて安全側に倒す）は変えない。
