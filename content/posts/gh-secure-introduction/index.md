---
title: "gh secure で GitHub リポジトリのセキュリティ設定をまとめて有効にする"
date: 2026-12-24T21:30:00+09:00
draft: false
tags: ["GitHub", "Security", "gh-secure", "CodeQL", "Dependabot"]
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  GitHub Security Lab が公開した GitHub CLI の拡張機能 gh secure の使い方と、何が変更されるのかを調べた。
  「有効にした」と表示されても有効になっていない場合があるなど、動かして分かった注意点と、使うべきかどうかをまとめる。
---

GitHub Security Lab が、リポジトリのセキュリティ設定をまとめて有効にする [gh secure](https://github.com/GitHubSecurityLab/gh-secure) を公開しました。
[公式ブログの記事](https://blog.github.com/security/secure-your-repository-in-two-minutes-gh-secure/) (12 月 8 日) では「2 分でリポジトリを安全に」と紹介されています。

使い方と、実際に何が変更されるのか、使うべきかどうかを調べました。
先に結論を書いておきます。

- **公開リポジトリの設定を確認し、足りないものを有効にする** ツール。設定画面を回らずに、コマンド 1 つで済む
- 個人や小さなチームの公開リポジトリには便利。ただし `--yes` で全部を有効にするのではなく、**機能を選んで使う** のがよい
- 今インストールされる版は、**設定に失敗しても「有効にした」と表示することがある**。実行した後の確認は欠かせない
- 設定をコードで管理している場合や、組織のたくさんのリポジトリを揃えたい場合には向かない

> 2026-12-24 時点の情報です。`gh extension install` で入る Bash 版 (1.0.0) と、プレリリースの Go 版 (2.0.0-rc.2) を調べました。
> 設定を変更する動作は、実在のリポジトリではなく、GitHub の API をまねた手元のサーバーに対して実行し、送られたリクエストを確認しています。

## どんなツールなのか

GitHub CLI (`gh`) の拡張機能です。
次の 5 つの機能について、今の状態を調べ、無効なら GitHub の API で有効にします。

| 機能 | 短縮名 | 有効になるもの |
|---|---|---|
| `branch-protection` | `bp` | デフォルトブランチの保護 |
| `vulnerability-reporting` | `vr` | 脆弱性を非公開で報告してもらう窓口 |
| `secret-scanning` | `ss` | シークレットを含む push を止める push protection |
| `dependabot` | `dep` | 脆弱な依存パッケージの通知と、更新する PR の自動作成 |
| `code-scanning` | `cs` | CodeQL によるコードの検査 (default setup) |

変更されるのはリポジトリの設定だけで、コードには手を加えません。
裏側では API を呼んでいるだけなので、できることは GitHub の設定画面と同じです。

次のことはやってくれません。

- `SECURITY.md` の作成
- ruleset の作成や変更
- Dependabot の version updates (脆弱性に関係なく、依存パッケージを新しくする機能) の設定
- GitHub Actions の権限の見直しや、アクションのバージョンの固定
- 複数のリポジトリへの一括適用

公式ブログも「出発点であり、完全なセキュリティ対策ではない」と書いています。

## 使い方

### インストール

`gh` にログインした状態で、次のコマンドを実行します。

```bash
gh extension install GitHubSecurityLab/gh-secure
```

設定を変更するには、対象のリポジトリの admin か maintain の権限が必要です。

### 今の状態を調べる

```bash
gh secure status --repo OWNER/REPO
```

`--repo` を省略すると、今いるディレクトリのリポジトリが対象になります。
`status` は読み取りだけで、設定は変更しません。

```text
  ✗ Branch Protection — not enabled
  ℹ 1 active ruleset(s) found: main-rules
  ✓ Private Vulnerability Reporting
  ✗ Secret Scanning Push Protection — not enabled
  ✗ Dependabot Alerts — not enabled
  ✗ Dependabot Security Updates — not enabled
  ✗ Code Scanning (CodeQL) — not enabled

  1/6 features enabled
```

Dependabot が通知と更新に分かれるので、項目は 6 つです。

### 変更内容を確認する

```bash
gh secure --yes --dry-run
```

`--dry-run` を付けると、何を有効にするのかを表示するだけで終わります。
`--yes` は確認の質問を省くオプションです。
両方を付けて実行し、変更のリクエストが送られないことを確認しました。

最後のまとめには `Newly enabled:` (新しく有効になった) と出ますが、実際には何も変わっていません。

### 有効にする

```bash
# 対話形式。まとめて有効にするか、1 つずつ確認するかを選べる
gh secure

# 機能を選んで有効にする
gh secure vr ss dep

# すべてを確認なしで有効にする
gh secure --yes
```

すでに有効な機能は飛ばされるので、何度実行しても構いません。

## 何が変更されるのか

「有効にする」の中身を、送られたリクエストとソースコードで確認しました。

### ブランチ保護

次の内容で固定されていて、変更できません。

- PR を必須にし、**1 人以上の承認** を求める
- 新しいコミットが push されたら、それまでの承認を取り消す
- PR のコメントでの議論がすべて解決済みになるまで、マージできない
- force push とブランチの削除を禁止する
- CI の成功 (ステータスチェック) は **必須にしない**
- 管理者には **適用しない**

1 人で開発しているリポジトリでは、少し中途半端な設定です。
自分の PR は自分では承認できないので、マージするたびに管理者の権限で保護を迂回することになります。
管理者権限のない GitHub Actions や bot がデフォルトブランチに直接 push しているなら、その処理は失敗するようになります。

設定されるのは従来のブランチ保護で、GitHub が後から導入した ruleset ではありません。
有効な ruleset がすでにあると、`--yes` を付けていても、重ねて設定してよいかを質問されます。

### push protection

有効にするのは push protection だけです。
公開リポジトリでは、土台になる secret scanning が自動的に有効になっている、という前提で作られています。
この前提が崩れると問題が起きます (後で説明します)。

### CodeQL

default setup という、ワークフローのファイルを書かなくてよい方式が、標準の検査項目で有効になります。

すでに自分でワークフローを書いて CodeQL を動かしている (advanced setup) なら、`cs` は選ばないでください。
gh secure は default setup しか調べないので、advanced setup で動いていても「無効」と表示します。
[GitHub のドキュメント](https://docs.github.com/en/code-security/how-tos/find-and-fix-code-vulnerabilities/configure-code-scanning/configure-code-scanning)によると、default setup に切り替えると **既存のワークフローは無効になります**。

## 使う前に知っておきたいこと

### 失敗しても「有効にした」と表示することがある

一番気を付けたいのがこれです。
Bash 版では、次の 2 つの場合に、有効になっていなくても成功と表示されました。

**1 つ目は、secret scanning が無効な公開リポジトリです。**

```text
  ℹ Secret scanning is automatically enabled for public repositories
  ✓ Secret scanning push protection enabled
```

実際には push protection は無効のままです。
API が成功を返しながら設定を変えないのに、gh secure が結果を確かめていないためです。

この問題は [Issue #21](https://github.com/GitHubSecurityLab/gh-secure/issues/21) と [#25](https://github.com/GitHubSecurityLab/gh-secure/issues/25) で報告されています。
上の表示は、Issue に書かれている API の動作を手元のサーバーで再現して確かめたものです。
#21 の報告者は、11 個のリポジトリのうち 6 個で起きたそうです。
#25 によると、非公開から公開に変えたリポジトリで起きます。

**2 つ目は、Dependabot を有効にする権限が足りない場合です。**

```text
  ⚠ Failed to enable Dependabot alerts
  ⚠ Failed to enable Dependabot security updates
...
  Newly enabled:
    ✓ Dependabot
```

途中で警告が出ているのに、まとめでは成功になっています。

ほかの機能の失敗は、まとめに `Skipped / failed` と表示されます。
ただし、その場合も **終了コードは 0** なので、スクリプトからは失敗したことが分かりません。

### 「not enabled」は「無効」とは限らない

`status` は、権限不足や通信エラーで調べられなかった項目も `not enabled` と表示します。
使っているトークンの権限が足りないと、有効な機能まで無効に見えます。

また、ブランチを ruleset で守っていても、`Branch Protection` は `not enabled` のままです。
従来のブランチ保護だけを見ているためです。
すべてを `✓` にすることを目標にしないほうがよさそうです。

### Go 版はまだ簡単には入らない

README には、`immutable-releases` や `provenance` という機能も載っています。
これらは、Go で書き直された 2.0.0 からの機能で、今インストールされる Bash 版では使えません。

Go 版は 2.0.0-rc.2 がプレリリースとして公開されていますが、`gh extension install` に `--pin v2.0.0-rc.2` を付けても、**入るのは Bash 版の 1.0.0** でした (`gh` のソースコードを読み、手元のサーバーを使って確認)。
`gh` は、正式なリリースにバイナリがあるかどうかで入れ方を決めます。
今はプレリリースしかないので、タグを指定しても、リポジトリにある Bash スクリプトのほうが使われます。

どちらが入っているのかは `gh secure --version` で分かります。

## Go 版で何が変わるのか

rc.2 を同じ条件で動かして比べました。

| | Bash 版 1.0.0 | Go 版 2.0.0-rc.2 |
|---|---|---|
| secret scanning が無効なとき | 成功と表示 | 失敗と表示 |
| Dependabot の設定に失敗したとき | まとめでは成功 | 失敗と表示 |
| 状態を調べられなかったとき | `not enabled` | `unknown` と理由を表示し、変更もしない |
| 失敗したときの終了コード | 0 | 1 |
| immutable releases | 非対応 | 対応 |
| ビルドの来歴 (provenance) の確認 | 非対応 | 対応 |

先ほどの注意点の多くが直っています。
ただし、secret scanning が無効なときに、それを有効にしてくれるわけではありません。

**immutable releases** は、公開したリリースのタグと添付ファイルを、後から変更できなくする機能です。
rc.2 では、機能を選ばずに `--yes` を付けると、これも有効になります。
リリースを公開した後にファイルを添付するワークフローは失敗するようになるので、先に下書きを作り、ファイルを添付してから公開するように直しておきます。

**provenance** は、ワークフローに、成果物がどこでどうビルドされたかの証明を付ける設定があるかを調べます。
調べるのはワークフローの書き方だけで、公開済みの成果物は検証しません。

試すなら、リリースページからバイナリをダウンロードして直接実行します。
次は Linux (amd64) の例です。

```bash
gh release download v2.0.0-rc.2 -R GitHubSecurityLab/gh-secure -p '*_linux-amd64'
gh attestation verify gh-secure_v2.0.0-rc.2_linux-amd64 -R GitHubSecurityLab/gh-secure
chmod +x gh-secure_v2.0.0-rc.2_linux-amd64
./gh-secure_v2.0.0-rc.2_linux-amd64 status --repo OWNER/REPO
```

状態を調べる `status` だけなら設定は変わらないので、プレリリースでも試しやすいはずです。

## 使うべきか

| 状況 | お勧め |
|---|---|
| 公開リポジトリを個人や少人数で管理している | **使う**。機能を選び、結果を確かめる |
| 設定の漏れがないかを調べたい | **`status` だけ使う** |
| Terraform などで設定を管理している | 使わない。コードと実際の設定がずれる |
| 組織のたくさんのリポジトリを揃えたい | 使わない。組織の security configurations でまとめて適用する |
| 非公開リポジトリ | 基本的に使わない。公開リポジトリ向けのツールで、プランによっては使えない機能がある |

同じことは、自分で API を呼んだり設定画面を操作したりしてもできます。
それでも、**何を有効にすべきかを GitHub のセキュリティチームが選んでくれている** ことと、足りないものがすぐに分かることには価値があります。

### お勧めの手順

使うなら、次の順番がお勧めです。

まず、今の状態を調べます。

```bash
gh secure status --repo OWNER/REPO
```

次に、secret scanning が有効かどうかを確かめます。

```bash
gh api repos/OWNER/REPO --jq '.security_and_analysis.secret_scanning.status'
```

`disabled` なら、push protection も合わせて有効化します。
gh secure ではできないので、API を直接呼びます。

```bash
gh api -X PATCH repos/OWNER/REPO --silent \
  -f 'security_and_analysis[secret_scanning][status]=enabled' \
  -f 'security_and_analysis[secret_scanning_push_protection][status]=enabled'
```

残りは、ブランチ保護を除いて有効にします。
CodeQL を自分のワークフローで動かしている場合は、`cs` も外します。

```bash
gh secure --repo OWNER/REPO vr ss dep cs
```

最後に、もう一度 `status` を実行して、本当に有効になったかを確かめます。

```bash
gh secure status --repo OWNER/REPO
```

ブランチ保護を外したのは、承認の人数や必須にする CI が、リポジトリによって違うからです。
gh secure の固定の設定を使うより、自分に合わせた ruleset を作るほうが確実です。

### 複数のリポジトリを調べる

一括で処理する機能はありませんが、`status` を繰り返せば、自分の公開リポジトリの状態を一覧できます。

```bash
gh repo list --visibility public --source --no-archived --limit 100 \
  --json nameWithOwner --jq '.[].nameWithOwner' |
while read -r repo; do
  gh secure status --repo "$repo"
done
```

## まとめ

- gh secure は、公開リポジトリのセキュリティ設定を調べて、足りないものを有効にするツール
- `gh secure --yes` で全部を有効にするより、`vr ss dep cs` のように選んで使い、ブランチは ruleset で守るのがお勧め
- Bash 版の「成功」は当てにせず、`status` をもう一度実行して確かめる
- Go 版の 2.0.0 で、結果の表示はかなり信頼できるようになる。スクリプトに組み込むなら、正式リリースを待つ

まずは `gh secure status` で、自分のリポジトリに設定の漏れがないかを見てみるのがよさそうです。

## 参考

- [GitHubSecurityLab/gh-secure](https://github.com/GitHubSecurityLab/gh-secure)
- [Secure your repository in two minutes with gh secure](https://blog.github.com/security/secure-your-repository-in-two-minutes-gh-secure/) (GitHub Blog、2026 年 12 月 8 日)
- [Immutable releases](https://docs.github.com/en/code-security/concepts/supply-chain-security/immutable-releases) (GitHub Docs)
