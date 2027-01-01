---
title: model-routing.md の2軸判断表に Fork（`/subtask`）を「移送コストほぼゼロ」の委譲選択肢として追記する
date: 2027-01-01
status: proposed
sources:
  - https://code.claude.com/docs/en/sub-agents（Fork / `/subtask` セクション）
  - https://raw.githubusercontent.com/anthropics/claude-code/main/CHANGELOG.md（v2.1.302 前後、Fork のデフォルトON化）
---

## 概要

`claude/rules/model-routing.md` の「判断は2軸で行う」節に、Fork（`Agent(fork)` / `/subtask`）を
「会話全体を継承するため移送コストがほぼゼロの委譲」という第三の選択肢として追記する。
2軸表（コンテキスト移送コスト × 必要な推論能力）の「移送コスト小」列の扱いを、
Fork の存在を踏まえて補足する。

## 動機

- 現行ルールは委譲を「explorer/mechanic（fresh context、低コスト低推論）」と
  「strategist（fresh context、高コスト高推論）」の2系統で説明しており、
  委譲先は常に fresh context で起動する前提になっている
  （「サブエージェントは fresh context で起動する」と明記）
- 公式ドキュメント（sub-agents リファレンス）によれば、Fork（`Agent(fork)` もしくは
  スラッシュコマンド `/subtask`）は会話全体・system prompt・tools・model・prompt cache を
  親セッションと共有して起動するサブエージェントであり、fresh context を前提とする
  既存の2系統とは性質が異なる。呼び出し元の事実を依頼文に書き下ろす手間（「main が既に
  把握している事実を依頼文に書き下ろす」という strategist 委譲時の作業）がそもそも不要になる
- 本リポジトリの Agent ツール説明（システムプロンプト側）でも「フォークは自分自身をフォークする。
  中間ツール出力が自分の context に残したくないほど大きい research や多段実装に向く」と
  案内されており、既存の explorer 委譲（「広域探索・大量ログ読解」）の一部は、探索結果を
  要約して持ち帰らせたいのか、それとも親の文脈そのものを使わせたいのかで Fork と
  explorer(haiku) のどちらが適切か使い分けが必要になる
- 現行ルールのまま運用すると、「指示は短いが親の文脈に依存する調査」を誤って
  explorer（haiku, fresh context）に投げてしまい、文脈を依頼文に書き起こす手間が
  かえって増える、または文脈不足で的外れな結果になるリスクがある

## 変更内容

- `claude/rules/model-routing.md` の2軸表の直後に、Fork の位置づけを一文で追記:
  「親の会話文脈をそのまま使わせたい調査・多段実装で、かつ中間ツール出力を親の context に
  残したくない場合は `Agent(fork)` を使う。委譲先を新しい視点（文脈なし）にしたい場合は
  explorer/mechanic/strategist の fresh-context 委譲を使う」という使い分けの基準を明記する
- 「委譲後の運用」節に、Fork はプロンプトキャッシュを共有するため並列起動のコストが
  通常のサブエージェント起動よりさらに低い旨を一言追記する

## リスク・影響

- ドキュメント追記のみで、スクリプト・設定ファイルの動作変更はなし
- Fork は「文脈を継承する」特性上、親セッションの誤り・古い前提もそのまま引き継ぐため、
  「fresh context で第三者視点の検証をさせたい」場面（例: reviewer によるレビュー）には
  そもそも不向きである旨もルールに明記し、誤用を防ぐ
- Fork のデフォルト ON/OFF・`Agent(fork)` を無効化する deny rule の具体的な設定方法は
  実装前に `claude-code-guide` エージェントで再確認すること（SKILL.md Gotchas 準拠）
