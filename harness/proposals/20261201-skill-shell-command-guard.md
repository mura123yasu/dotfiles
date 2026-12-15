---
title: PreSkillShellCommand フックでスキルのインラインシェルコマンドを監査する
date: 2026-12-01
status: proposed
sources:
  - https://raw.githubusercontent.com/anthropics/claude-code/main/CHANGELOG.md（v2.1.332）
  - https://code.claude.com/docs/en/hooks
---

## 概要

v2.1.332 で追加された `PreSkillShellCommand` フックを使い、SKILL.md の Context 節などで
スキル読み込み時に自動実行されるインラインシェルコマンド（`` !`...` `` 構文）を、既存の
`guard.sh`（PreToolUse/Bash 用）と同等の拒否ポリシーで検査する。

## 動機

- `claude/skills/harness-improve/SKILL.md` 自身が Context 節で
  `` !`ls -R ~/ghq/.../claude` `` ・`` !`head -40 ~/ghq/.../research-log.md` `` ・
  `` !`grep -H '^status:' ~/ghq/.../proposals/*.md` `` という3本のインラインシェルコマンドを
  実行している。他のスキルも同様のパターンを採用する可能性がある
- これらはスキル読み込み時に自動実行され、Bash tool call ではないため、既存の
  `guard.sh`（matcher: `Bash` の PreToolUse フック）の対象外になっており、現状無監査
- v2.1.332 でこの隙間を塞ぐ公式フックイベントが新設された

## 変更内容

- `claude/hooks/skill-shell-guard.sh` を新規作成し、`PreSkillShellCommand` イベントの入力 JSON
  からコマンド文字列を読み取り、`guard.sh` が持つ拒否パターン（`rm` / `curl` / `sudo` 等の
  破壊的・ネットワーク系コマンド）と同趣旨のチェックを行う
- `claude/settings.json` の `hooks` に `PreSkillShellCommand` エントリを追加
- 新規スクリプトのため `install.sh` / `install.wsl.sh` にリンク行を追加

## リスク・影響

- v2.1.331 以前の Claude Code では、settings.json にこのフック名があると起動時にダイアログが
  出る（後方互換の警告）。両 PC（Mac / WSL）が v2.1.332 以降であることを確認してから実装すべき
- 実装時は `PreSkillShellCommand` の入力 JSON の正確なフィールド名を `claude-code-guide` 等で
  確認する必要がある（既存の Gotchas: 「settings.json に新しい設定キーを追加する提案は実装前に
  正確なキー名・値形式を確認すること」に合致）
- 誤検知で正当なインラインコマンドをブロックすると、既存スキル（`harness-improve` 含む）の
  Context 節が動かなくなるリスクがある。警告止まり（block しない）で始めるのが安全
