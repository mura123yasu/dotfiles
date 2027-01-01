---
description: dotfiles と実環境のドリフトを検出し、要変更ならリポジトリを更新して PR を作成する
argument-hint: なし（オプションで「レポートのみ」等の指示）
---

## Context

- ドリフト検出結果: !`zsh ~/ghq/github.com/mura123yasu/dotfiles/scripts/drift-check.sh; true`

## Your task

dotfiles リポジトリ（`~/ghq/github.com/mura123yasu/dotfiles`）を実環境に追従させる。
上記の検出結果を起点に、以下を実施すること。

**大原則: 変更するのは自端末 OS のファイルだけ。**
- WSL で実行中なら: install.wsl.sh / home/.zshrc.wsl / apt ベースライン等のみ
- Mac で実行中なら: install.sh / home/.zshrc / home/.zprofile / Brewfile / config/ghostty 等のみ
- 共用ファイル（config/starship.toml 等）の取り込み自体は可。ただしリンク行の追加は自 OS の install スクリプトだけに行う
- 他 OS のファイルは検証できない環境で触らない。必要な追従は「当該 OS で本スキルを実行したときに対応」として PR 本文に記載する

### 1. 決定的チェックの結果を分類する

検出された各項目を次の4つに分類する:

| 分類 | 対処 |
|---|---|
| (a) リポジトリに取り込むべき | install スクリプト / Brewfile / リポジトリ内ファイルを更新する |
| (b) 環境側を直すべき | リポジトリは変更せず、修正コマンドをユーザーに提示する（実行はしない） |
| (c) 環境固有のノイズ | `scripts/drift-ignore.txt` にパターンを追記する |
| (d) 判断がつかない | PR 本文・最終報告に記載してユーザーに委ねる |

分類の目安:
- 汎用 CLI ツールの新規インストール（例: htop, tree）→ (a) install スクリプトへ追加
- 特定マシン・特定業務でしか使わないもの → (c) ignore へ
- リンクの実ファイル化で内容差分あり → 差分を読み、意図的な設定変更なら (a) リポジトリ側へ反映、事故なら (b)
- 大掛かりなセットアップを伴うもの（例: docker）→ 追加手順の妥当性を確認した上で (a)、自信がなければ (d)

### 2. 判断スイープ（決定的チェックが拾えないドリフト）

スクリプトは既知の管理対象しか見ない。以下も確認すること:

- `~/.config` 配下に dotfiles 管理する価値のある未追跡設定がないか（例: `~/.config/mise/config.toml`）
- install スクリプトに記載のないセットアップ手順が必要になっていないか（新しいツールの初期化コマンド等）
- `claude/` 配下（settings.json, hooks, rules, agents, skills）と `~/.claude` の実体に乖離がないか
- リポジトリ管理下の共用ファイルのうち、自 OS の install スクリプトにリンク行がないものがないか（他 OS 側で先に取り込まれたファイルの追従漏れ検出）

### 3. リポジトリを更新して PR を作成する

- **main への直接 commit は禁止**。`chore/drift-sync-YYYYMMDD` 等のブランチを切ること
- (a)(c) の変更を適用する。apt パッケージを install.wsl.sh に追加・削除した場合や新規パッケージを取り込み済みにする場合は `zsh scripts/drift-check.sh --update-baseline` でベースラインを更新して一緒にコミットする
- 大原則の通り、他 OS 用ファイル（WSL 実行時の install.sh / Brewfile 等）には触らないこと（OS 別ファイル管理方針は README 参照）
- 変更後に `zsh scripts/drift-check.sh` を再実行し、(a)(c) 対象の検出が消えたことを確認する
- PR を作成し、本文に「取り込んだもの / ignore にしたもの / (b)(d) でユーザー判断待ちのもの」を明記する

### 4. 最終報告

ドリフトがなかった場合はその旨だけ報告する。あった場合は分類結果と PR の URL、ユーザーに残された判断・作業を簡潔にまとめる。

## Gotchas

- `~/.claude` 配下への書き込み（skills リンク作成等）と `git push` はサンドボックスに拒否される。サンドボックス外で再実行すること
- `git add -A` はリポジトリ直下の `.bash_profile` で「can only add regular files」エラーになる。対象ファイルを明示して `git add` すること
- Mac の `brew` 系コマンド（`bundle check` / `bundle dump` / `outdated`）はサンドボックスだと Cellar とキャッシュへの書き込みを拒否されて誤った結果を返す。パッケージ判定は必ずサンドボックス外で実行すること
- `brew bundle check` は「未インストール」と「インストール済みだが古い」を区別しない。`brew list --versions` で実際に入っているか確認してから (a)(b) を分類すること（古いだけなら (b) `brew upgrade`）
- `scripts/drift-ignore.txt` はリテラルの部分一致で、`*` などの glob は効かない。ホームパスが OS で違う項目は `/.claude/skills/xxx` のようにパスの途中から書く
- 作業中ブランチを崩さないために `git worktree` で別ディレクトリから `drift-check.sh` を再実行すると、リポジトリのパスが変わって LINK / CLAUDE が全件誤検出される。再チェックでは PKG 行だけを見ればよい
