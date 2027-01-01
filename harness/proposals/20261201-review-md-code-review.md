---
title: リポジトリ直下に REVIEW.md を置き /code-review の既定観点を揃える
date: 2026-12-01
status: proposed
sources:
  - https://raw.githubusercontent.com/anthropics/claude-code/main/CHANGELOG.md（v2.1.333）
---

## 概要

v2.1.333 で `/code-review` がリポジトリのデフォルトブランチ直下の `REVIEW.md` を自動的に
参照するようになったため、本リポジトリ（dotfiles）固有のレビュー観点を明文化した
`REVIEW.md` を新規に置く。

## 動機

- 現状 `CLAUDE.md` にレビュー専用の観点は書かれておらず、`/code-review` 実行時に
  dotfiles 特有の注意点（Mac/WSL 両対応が必要、ハーネス本体（`claude/` 配下・`CLAUDE.md`）の
  変更は既存エージェント/スキルへの影響が大きい、個人用スクリプトなので過剰な一般化・
  汎用化は不要 等）が反映されない
- 公式機能がこの用途向けに新設されたため、既存の運用方針を転記するだけで活用できる

## 変更内容

- リポジトリ直下に `REVIEW.md` を新規作成。例:
  - 「Mac と WSL の両方で動作することを前提にした変更か（OS 依存のパス・コマンドがないか）」
  - 「`claude/` 配下・`CLAUDE.md`・install スクリプトなど、ハーネス本体の変更は後方互換性と
    既存エージェント/スキルへの影響を確認する」
  - 「個人用の設定リポジトリであり、本番サービスではない。過剰な抽象化・エラーハンドリング・
    将来の拡張性を指摘しない」
- `harness/README.md` に `REVIEW.md` の存在と役割を一言追記する

## リスク・影響

- `REVIEW.md` の内容が `CLAUDE.md` と重複・矛盾しないよう役割分担を明確にする必要がある
  （`CLAUDE.md` = 実装方針全般、`REVIEW.md` = レビュー観点に限定）
- 対象は `/code-review` 利用時のみで、実装そのものへの強制力はない（レビュー時の参考情報）
