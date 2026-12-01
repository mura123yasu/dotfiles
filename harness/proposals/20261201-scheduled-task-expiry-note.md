---
title: 定期 scheduled task の30日失効をハーネス運用ルールに明記する
date: 2026-12-01
status: proposed
sources:
  - https://raw.githubusercontent.com/anthropics/claude-code/main/CHANGELOG.md（v2.1.330）
  - https://code.claude.com/docs/en/scheduled-tasks
---

## 概要

v2.1.330 で scheduled task（および `/loop`）の自動失効が7日から30日に延長された
（既存タスクは旧制限の7日のまま）。この定期調査サイクル自体が scheduled task 経由の
無人実行であるため、`harness/README.md` にスケジュールの有効期限と定期確認を促す
運用注記を追記する。

## 動機

- `/harness-improve` の定期実行は月1〜2回想定（`harness/README.md` 記載）で、scheduled task
  経由で動いている。作成後30日（移行前のタスクは7日）で自動失効する制約を認識せず放置すると、
  次回以降のサイクルが無言で止まり、ハーネスが陳腐化したまま気づかれないリスクがある
- 延長自体は有利な変更（7日→30日）だが、既存タスクには遡及適用されない点が罠になりうる

## 変更内容

- `harness/README.md` の「実行方法」節に、scheduled task は作成後30日（旧7日からの変更。
  移行前に作成済みのタスクは旧制限のまま）で失効する旨と、`/harness-improve` 実行時など
  定期的にスケジュールの有効性を確認する運用注記を追加する

## リスク・影響

- ドキュメント追記のみで実装リスクはゼロ
- 「定期的に確認」の具体的な確認手順（claude.ai の設定画面操作等）はこのリポジトリの管理範囲外
  のため、手順そのものまでは書き切れない点を注記内で明示する
