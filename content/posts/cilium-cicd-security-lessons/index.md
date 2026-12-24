---
title: "Cilium に学ぶ GitHub Actions のサプライチェーン対策"
date: 2026-12-24T17:00:00+09:00
draft: false
tags: ["GitHub Actions", "Security", "サプライチェーン", "Cilium", "CI/CD"]
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  Cilium プロジェクトが公開した CI/CD の守り方の記事から、ほかのリポジトリでも使える考え方と対策を紹介する。
  公開から 7 か月で変わった GitHub Actions の機能と、Cilium の現在の設定も確認した。
---

2026 年 5 月、Cilium プロジェクトが、自分たちの CI/CD をどう守っているかを詳しく書いた記事を公開しました。

[Securing CI/CD for an open source project: lessons from Cilium](https://cilium.io/blog/2026/05/06/securing-cicd-open-source-lessons-from-cilium/)

Cilium は Kubernetes のネットワークを担うソフトウェアで、カーネルに近いところで動きます。
配布物に不正なコードが混ざれば、影響は広い範囲に及びます。
そのプロジェクトが、設定ファイルの中身だけでなく、**まだできていないこと** まで公開しているのが、この記事の面白いところです。

この記事から何を学べるのかを、先にまとめておきます。

- 目標は「侵害されないこと」だけではない。**どこかが侵害されても、被害がそこで止まる** ように層を重ねる
- 外から来たコードは、**秘密情報を持つ処理では実行しない**
- 依存は **固定** し、新しい版は **数日待ってから** 取り込む
- CI 用と本番リリース用の **認証情報を分け**、本番側には人の承認を挟む
- できていないことを **書き出しておく**

ただし、公開から 7 か月の間に、GitHub Actions 側の機能がかなり増えました。
**今から始めるなら、Cilium の設定をそのまま使うより、簡単な方法があります。**
この記事では、その差分も合わせて紹介します。

> 2026-12-24 時点の情報です。
> 「現在の Cilium」と書いた部分は、[cilium/cilium](https://github.com/cilium/cilium) の main ブランチ (12 月 21 日のコミット `7bd7b9b`) の `.github` 以下を読んで確認しました。

## 考え方: 信頼しているものが侵害されたらどうなるか

元の記事は、サプライチェーン対策とは「信頼しているこれが侵害されたらどうなるか」と問い続け、そのたびに被害を抑える層を足していくことだ、とまとめています。

この問いを CI/CD に当てはめると、次のようになります。

| 侵害されるもの | Cilium の備え |
|---|---|
| 外部の人が送ってきた PR | 権限のある処理では、PR のコードをスクリプトとして実行しない |
| 使っている Action のタグ | コミット SHA で固定しているので、タグを書き換えられても影響しない |
| 依存ライブラリの新しい版 | 公開から 5 日待つ。`vendor/` の差分もレビューする |
| CI のワークフロー | CI の認証情報では、開発用のイメージしか push できない |
| 配布先のレジストリ | 利用者が署名を検証できる |

どれか 1 つで守りきろうとしていないのがポイントです。

## 学び 1: 外から来たコードに秘密情報を渡さない

### pull_request_target は、使わずに済むなら使わない

`pull_request_target` は、fork からの PR でも、リポジトリの秘密情報や書き込み権限を使えるイベントです。
ここで PR のコードを実行すると、PR を送るだけで秘密情報を盗めてしまいます。
「pwn request」と呼ばれる、よく知られた攻撃です。

Cilium もできるだけ避けていますが、PR から CI 用のイメージを作る処理では使っています。
その代わり、チェックアウトを 2 段階に分けています。

1. 先に **マージ済みのブランチ** をチェックアウトし、使うスクリプトや Action はここから読み込む
2. 後から **PR のコード** をチェックアウトし、`docker build` の材料としてだけ使う

PR の Dockerfile は実行されますが、秘密情報を渡していない BuildKit の中に閉じ込められます。
最悪でも、開発用のレジストリに不正なイメージができるだけ、という設計です。

**この部分は、GitHub 側が大きく変わりました。**

- [`actions/checkout` の v7](https://github.blog/changelog/2026-06-18-safer-pull_request_target-defaults-for-github-actions-checkout/) は、`pull_request_target` で fork の PR のコードを取り出そうとすると失敗する。必要なら `allow-unsafe-pr-checkout: true` を明示する
- 12 月 2 日から、[公開リポジトリでは `pull_request_target` がデフォルトでブロックされる](https://github.blog/changelog/2026-11-02-pull_request_target-blocked-by-default-december-2/)。使うには、ポリシーで明示的に許可する

元の記事にある設定例を公開リポジトリにそのまま書いても、ポリシーで許可しない限り動きません。
現在の Cilium は `allow-unsafe-pr-checkout: true` を付けたうえで、PR のコードを `untrusted` という別のディレクトリに取り出しています。
信頼できないコードがどこにあるのか、名前だけで分かります。

とはいえ、多くのリポジトリでは `pull_request` で足ります。
まずは「なぜ `pull_request_target` が必要なのか」を説明できるか、確認してみてください。

### PR のタイトルも、外から来た入力

見落としやすいのが、`${{ }}` の展開です。

```yaml
# 危険: PR のタイトルがシェルのコードとして解釈される
- run: echo "${{ github.event.pull_request.title }}"

# 安全: 環境変数として渡す
- env:
    TITLE: ${{ github.event.pull_request.title }}
  run: echo "$TITLE"
```

`${{ }}` は、シェルが動く前に文字列として埋め込まれます。
そのため、PR のタイトルやブランチ名に `$(...)` などを書かれると、コマンドとして実行されます。

Cilium でも、GitHub のセキュリティチームから指摘を受けて、すべて修正したそうです。
レビューでは気付きにくいので、[actionlint](https://github.com/rhysd/actionlint) と CodeQL で機械的に検出しています。

### 誰が CI を動かし、誰が CI を変えられるか

Cilium は、PR のコメントから CI を動かす [Ariane](https://github.com/cilium/ariane) という bot を自作しています。
起動できるのは組織のメンバーだけで、動かせるワークフローも一覧で決めてあります。

今なら、bot を作らなくても近いことができます。
9 月に正式版となった [Workflow execution protections](https://github.blog/changelog/2026-09-17-workflow-execution-protections-in-github-actions-generally-available/) を使うと、ワークフローを起動できる人とイベントを、リポジトリや組織の設定で制限できます。

もう 1 つは CODEOWNERS です。
`.github/` 以下の変更には、CI のセキュリティを担当するチームのレビューを必須にしています。
CI の設定を変えられる人は、CI の持つ権限を使える人でもあるからです。

## 学び 2: 依存は固定し、更新は少し待つ

### タグではなくコミットで固定する

`uses: some/action@v3` の `v3` は、後から別のコミットに付け替えられます。
元の記事は、タグを信用するのをやめることが **一番効果の大きい対策** だとしています。
Cilium では、すべての Action を 40 桁のコミット SHA で指定しています。

```yaml
- uses: actions/checkout@de0fac2e4500dabe0009e67214ff5f5447ce83dd # v6.0.2
```

ただし、この方法には弱点があります。
指定した Action が、内部で別の Action をタグで呼んでいると、そこは固定されません。

元の記事では「GitHub の対応を待っている」とされていましたが、10 月に [ロックファイル](https://github.blog/changelog/2026-10-28-github-actions-workflow-lockfiles-are-generally-available/) として正式に使えるようになりました。

```bash
gh extension install github/gh-actions-lock
gh actions-lock
```

これで `.github/workflows/actions.lock` が作られ、間接的に使っている Action までコミットで固定されます。
ワークフローには `@v7.0.1` のような読みやすいタグを残せます。
GitHub のドキュメントでも、ロックファイルを使うなら、[ワークフローに SHA を書く必要はなくなった](https://docs.github.com/en/actions/concepts/security/workflow-dependency-lockfiles)とされています。
このブログのリポジトリでも、12 月 17 日から使っています。

注意点は 2 つあります。

- **再利用可能なワークフロー** の呼び出しは固定されない。こちらは今も SHA で指定する
- 固定しても、**その版が安全とは限らない**。最初に固定する版と、更新の差分は確認が必要

ちなみに、現在の Cilium にはまだロックファイルがなく、SHA での固定を続けています。

### 出たばかりの版には飛びつかない

固定したままでは古くなるので、更新は Renovate に任せています。
ここで真似しやすいのが、**公開から 5 日待つ** 設定です。

```json5
{
  "matchUpdateTypes": ["major", "minor", "patch"],
  "minimumReleaseAge": "5 days"
}
```

乗っ取られたパッケージの多くは、数日のうちに見つかって取り下げられます。
その間だけ待てば、自分で見抜けなくても避けられる、という考え方です。

Dependabot にも同じ `cooldown` という設定があり、今は [指定しなくても 3 日待ちます](https://docs.github.com/en/code-security/reference/supply-chain-security/dependabot-options-reference)。
セキュリティ更新は対象外なので、急ぐ修正が遅れることもありません。

現在の Cilium の設定を見ると、待たない例外も増えています。
設定ファイルのコメントによると、Docker Hub 以外のレジストリでは公開日時を取れず、待つ設定のままだと更新がまったく来なくなるそうです。
設定した後に、**更新が止まっていないか** を確認したほうがよさそうです。

自動マージは、GitHub 公式の Action や Kubernetes 関連など、信頼する提供元の一覧に限っています。
それ以外は人がレビューします。

### 何をしないかも決める

Cilium は「使っている Action を全部 fork すれば、もっと安全なのでは」という案も検討し、採用しませんでした。
何十もの fork を更新し続けるのは大変で、放置された古い fork はそれ自体が弱点になるためです。

代わりに力を入れているのが、依存を減らすことです。
小さな関数のためだけの依存なら、数行を自分のコードに写して外します。
**取り除いた依存は、侵害されようがありません。**

Go の依存は `vendor/` にコミットし、専任のチームが差分をレビューしています。
こちらは手間もかかるので、レビューする人を確保できるかどうかで判断するのがよさそうです。

## 学び 3: 侵害されても、本番には届かないようにする

個人的に、一番参考になると思ったのがこの部分です。

Cilium は、レジストリの認証情報を 2 つに分けています。

| | CI 用 | リリース用 |
|---|---|---|
| push できる先 | `*-ci` という開発用のイメージだけ | 利用者が使う本番のイメージ |
| 使える場面 | CI のビルド | メンテナーが承認したリリース |

リリース用の認証情報は、GitHub の [environment](https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments) に入っています。
承認されるまで、ワークフローからは読めません。
CI を乗っ取られても、本番用の認証情報はそこにないので盗めない、というわけです。

ほかにも、次の設定を全体に適用しています。

- `GITHUB_TOKEN` の権限は、デフォルトを読み取りだけにする。必要なワークフローだけが `permissions:` で追加する
- `permissions:` を書き忘れたワークフローは、CodeQL で検出して CI を失敗させる
- `actions/checkout` には `persist-credentials: false` を付け、後の処理からトークンを読めないようにする

現在の Cilium は、さらに進んでいます。
レジストリの固定のパスワードをやめ、**OIDC でその都度、短命なトークンを受け取る** 方式に変わっていました。

### 短命なトークンだけでは足りない

固定の鍵をなくしても、リリースの処理そのものを動かされたら防げません。

今週も、[Milvus の Python SDK に不正なコードを仕込まれる事件](/2026/12/security-weekly-2026-12-27/)がありました。
CI 用の bot アカウントから不正なコミットが入り、既存のワークフローがそのまま PyPI に公開してしまいました。
PyPI の Trusted Publishing、つまり固定の鍵を使わない方式でも起きています。

「鍵を盗まれないこと」と「勝手にリリースされないこと」は別の対策です。
後者には、Cilium のような **リリース前の人の承認** が効きます。

> 無料プランや Team プランでは、承認者を必須にする設定は公開リポジトリでしか使えません。

## 学び 4: 利用者が確かめられるようにする

Cilium は、リリースするイメージと Helm chart のすべてに [Cosign](https://github.com/sigstore/cosign) で署名しています。
GitHub Actions の OIDC を使う方式なので、署名用の鍵を保管する必要がなく、鍵を盗まれる心配もありません。
イメージに含まれるソフトウェアの一覧 (SBOM) も添付しています。

ただし、署名で分かるのは **誰が署名したか** までです。
「どのソースから、どうやってビルドしたか」を示す SLSA provenance は、まだないと元の記事でも認めています。

ソフトウェアやイメージを外部に配布していないなら、ここは後回しでも構いません。

## 学び 5: できていないことを書き出す

元の記事の後半には、自分たちの設定を点検して見つけた穴が並んでいます。
7 か月後の今どうなったのかを、リポジトリで確認してみました。

| 5 月の時点でできていなかったこと | 現在の様子 |
|---|---|
| SLSA provenance がない | 変わらず。イメージのビルドはすべて `provenance: false` のまま |
| PR の時点で依存の脆弱性を確認していない | `dependency-review-action` は見当たらない |
| Go の `govulncheck` を CI で実行していない | 見当たらない |
| `@main` で参照している内部の Action が 68 か所ある | **大きく減った**。よく使う Action を専用のリポジトリに移し、SHA で固定。残る `@main` は 8 か所 |
| `SECURITY-INSIGHTS.yml` の期限が 2025 年 1 月で切れている | 切れたまま |

CI の設定は `.github` 以下だけを見たので、別の場所で対応している可能性はあります。

進んだものもあれば、そのままのものもあります。
これだけ力を入れているプロジェクトでも、全部は終わっていません。
穴がないことより、**どこに穴があるかを把握していること** のほうが大事だと感じました。

ちなみに、期限切れの `SECURITY-INSIGHTS.yml` には、記事を書いている途中で気付いたそうです。
書き出すこと自体が点検になる、よい例です。

## 自分のリポジトリでは何から始めるか

Cilium の対策をすべて取り入れる必要はありません。
ここからは元の記事の内容ではなく、手間と効果を考えて私が並べた順番です。

| 順番 | やること | 対象 |
|---|---|---|
| 1 | `GITHUB_TOKEN` のデフォルトを読み取りだけにし、各ワークフローに `permissions:` を書く | すべて |
| 2 | `gh actions-lock` で Action を固定する | すべて |
| 3 | 依存の更新を数日待つ設定にする | Renovate などを使っている |
| 4 | `pull_request_target` と、`run:` の中の `${{ }}` を探して見直す | 外部から PR を受け付けている。`run:` のほうはすべて |
| 5 | リリースやデプロイの認証情報を environment に分け、承認を必須にする。できれば OIDC にする | 何かを公開、デプロイしている |
| 6 | `.github/` を CODEOWNERS に入れ、レビューを必須にする | 複数人で開発している |
| 7 | 署名、SBOM、provenance を付ける | ソフトウェアを配布している |

1 と 2 は、小さなリポジトリなら短い時間で終わります。
4 は、actionlint を実行するだけでも手がかりが得られます。

本番環境に触れるワークフローがあるなら、**5 を優先** してください。
ほかの対策をすり抜けられたときに、被害の大きさを決めるのはここだからです。

## まとめ

- Cilium の記事の価値は、設定例よりも「これが侵害されたらどうなるか」と考えて層を重ねる過程にある
- 5 月には自作や工夫が必要だったことの一部は、GitHub の標準機能になった。ロックファイル、`pull_request_target` のブロック、起動できる人の制限がそれに当たる
- 標準機能では決まらないのが、**認証情報をどう分け、どこに人の承認を挟むか**。ここは自分たちで設計する必要がある

元の記事には、設定ファイルへのリンクや、なぜその方法を選んだのかという理由がもっと詳しく書かれています。
公開リポジトリで開発しているなら、一度読んでみる価値があります。

## 参考

- [Securing CI/CD for an open source project: lessons from Cilium](https://cilium.io/blog/2026/05/06/securing-cicd-open-source-lessons-from-cilium/)
- [What's coming to our GitHub Actions 2026 security roadmap](https://github.blog/news-insights/product-news/whats-coming-to-our-github-actions-2026-security-roadmap/)
- [Secure use reference (GitHub Docs)](https://docs.github.com/en/actions/reference/security/secure-use)
- [Securely using pull_request_target (GitHub Docs)](https://docs.github.com/en/actions/reference/security/securely-using-pull_request_target)
- [Workflow dependency lockfiles (GitHub Docs)](https://docs.github.com/en/actions/concepts/security/workflow-dependency-lockfiles)
- [Preventing pwn requests (GitHub Security Lab)](https://securitylab.github.com/resources/github-actions-preventing-pwn-requests/)
