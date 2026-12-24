---
title: "AWS Lambda Web Adapter から Web Functions に移行するべきか"
date: 2026-12-24T19:30:00+09:00
draft: false
tags: ["AWS", "Lambda", "CloudFront", "Serverless"]
image: cover.png
author: "@yteraoka"
categories:
  - Cloud
description: |
  2026 年 10 月に登場した AWS Lambda Web Functions と Lambda Web Adapter の違い、移行のメリットとデメリット、
  料金が逆に高くなるケースや同時処理の落とし穴を、公式ドキュメントと公開されている実測記事をもとにまとめた。
---

2025 年 1 月に、[Lambda Web Adapter を使って普通の Web サービスを Lambda で動かす記事](/2025/01/aws-lambda-web-adapter/)と、[それを CloudFront 経由で公開する記事](/2025/01/aws-lambda-web-adapter-with-cloudfront/)を書きました。
その後、2026 年 10 月 12 日に [AWS Lambda Web Functions](https://aws.amazon.com/about-aws/whats-new/2026/10/aws-lambda-web-functions/) が登場し、アダプターなしで HTTP サーバーを Lambda で動かせるようになりました。
では、Web Adapter から移行するべきなのでしょうか。

先に結論を書いておきます。

- **正式に使えるのは Node.js だけ**。Python はプレビューで、Go や Java などのランタイムとコンテナイメージには対応していない。該当するなら Web Adapter のままでよい
- Node.js で、DB や外部 API、LLM の **応答を待つ時間が長く、アクセスがある程度続く** アプリなら、移行する価値がある
- **たまにしかアクセスがないアプリと CPU を使い続ける処理は、逆に高くなる**。リクエストが終わっても、実行環境が消えるまで数分間はメモリの料金がかかる
- 1 つの環境で複数のリクエストを同時に処理するようになる。グローバル変数にリクエストごとの情報を入れていると、**ほかの利用者の情報が混ざる**
- Web Adapter は廃止されていない。困っていなければ、急いで移行する必要はない

> 2026-12-24 時点の公式ドキュメントと料金データ、公開されている実測記事を調べた結果です。Web Functions を自分の AWS 環境で動かしたわけではありません。

## Web Functions とは

Express や Hono、Next.js などの HTTP サーバーを、そのまま動かせる Lambda の新しい種類です。
HTTPS のエンドポイントも付いてくるので、API Gateway や Function URL は要りません。

同時に、これまでの Lambda 関数は **Lambda Event Functions** という名前になりました。
名前が変わっただけで、既存の関数に変更は必要ありません。
Web Adapter は、この Event Functions の上で動く拡張機能 (Extension) です。

つまり、比べるのは次の 2 つです。

- **Web Adapter**: Event Functions のイベントを HTTP リクエストに変換して、アプリに渡す
- **Web Functions**: Lambda が HTTP リクエストをそのままアプリに渡す

アダプターが不要になることよりも、**同時処理と課金の仕組みが変わる** ことのほうが重要です。

{{< figure src="billing.svg" alt="同じ 3 件のリクエストを処理したときの比較図。Web Adapter では 3 つの実行環境が 1 件ずつ処理し、処理中だけ、割り当てたメモリの分が課金される。Web Functions では 1 つの実行環境が 3 件を同時に処理し、CPU は使った時間だけ、メモリは最後のリクエストのあと環境が消えるまで課金される。" >}}

## 何が違うのか

| | Web Adapter (Event Functions) | Web Functions |
|---|---|---|
| 言語 | HTTP サーバーが動けば何でも | Node.js 24 / 26。Python 3.15 はプレビュー |
| コードの形式 | zip、コンテナイメージ (10 GB まで) | zip だけ (展開後 512 MB まで) |
| CPU の種類 | x86_64 / Arm64 | Arm64 だけ |
| メモリと CPU | 128 MB〜10 GB で選ぶ。CPU はメモリに比例 | 2 GB、2 vCPU で固定 |
| 1 環境の同時処理 | 1 件 | 最大 128 件 (デフォルトの上限は 64 件) |
| 最大実行時間 | 30 分 | 15 分 (デフォルトは 30 秒) |
| 起動の制限時間 | 非同期の初期化で延ばせる | 10 秒以内に待ち受けを始める |
| `/tmp` | 512 MB〜10 GB | 512 MB |
| コールドスタート対策 | Provisioned Concurrency、SnapStart (対応言語のみ) | 最小環境数の設定はない |
| リクエストのサイズ | 6 MB まで | ドキュメントに上限の記載は見つからない |
| ストリーミング | 設定すれば可能 | 設定なしで可能 |
| HTTP 以外の呼び出し | SQS などのイベントも受けられる | HTTP だけ |
| 入口 | Function URL、API Gateway、ALB など | 専用のエンドポイント |
| 段階的なリリース | バージョンとエイリアスで可能 | リビジョンの重みで可能 |
| 複数リージョン | 自分で組む | 1 つのドメインで複数リージョンに振り分けられる |

表の Web Adapter の列は、通常の Event Functions で使う場合です。
Web Adapter は Lambda Managed Instances にも対応していて、その場合は 1 環境で複数のリクエストを処理できます。

WebSocket は Web Functions でも使えません。
サーバーから送るだけなら、Server-Sent Events を使えます。

## 移行するメリット

### 待ち時間が長い処理は安くなる

Event Functions では、DB や API の応答を待っているだけの時間も、割り当てたメモリの分だけ課金されます。
Web Functions の CPU 料金は、実際に使った時間だけです。
メモリは環境が存在する間ずっと課金されますが、1 つの環境を多くのリクエストで分け合えます。

LLM の応答を中継するような、CPU をほとんど使わずに数秒待つ処理で特に効果があります。

### コールドスタートの回数が減る

1 回のコールドスタートが速くなるわけではありません。
同時に来たリクエストを少ない環境で処理できるので、**回数が減ります**。

[東京リージョンでの実測](https://zenn.dev/aws_japan/articles/lambda-web-functions-vs-event-functions)では、3 秒待つリクエストを 300 件同時に送ると、Event Functions では 299 回、Web Functions では 19 回でした。

### CloudFront の後ろに置きやすい

[前の記事](/2025/01/aws-lambda-web-adapter-with-cloudfront/)では、CloudFront の OAC (Origin Access Control) で Function URL への直接アクセスを防ぎました。
この構成には、POST と PUT で困る点がありました。
リクエスト本文の SHA-256 を計算して、`x-amz-content-sha256` ヘッダーに入れる処理が、クライアント側に必要だったのです。

Web Functions 用の OAC では、これが **不要** になりました。
[Web Adapter から移行した事例](https://zenn.dev/uniformnext/articles/2e456aa52ba0ff)では、ハッシュを計算するためだけに置いていた Lambda@Edge を廃止できたそうです。
利用者が送った `Authorization` ヘッダーも、キャッシュポリシーに加えればアプリに渡せます。

### 構成が単純になる

アダプターのほか、コンテナをやめられるなら ECR も不要になります。
エンドポイントに毎秒のリクエスト数と環境数の上限を設定できるので、API Gateway を流量制限のためだけに置いているなら、それも省けます。

## 料金はどう変わるか

東京リージョンの Arm64 の単価は次のとおりです。

| | Event Functions | Web Functions |
|---|---|---|
| リクエスト | 0.20 ドル / 100 万件 | 0.30 ドル / 100 万件 |
| CPU | メモリの料金に含まれる | 0.0000322421 ドル / vCPU 秒 |
| メモリ | 0.0000133334 ドル / GB 秒 (割り当て量 × 処理時間) | 0.0000042688 ドル / GB 秒 (使用量 × 環境の稼働時間) |

この単価で、1 か月の料金を試算してみました。

| 処理 | Web Adapter (256 MB) | Web Adapter (512 MB) | Web Functions |
|---|---|---|---|
| 1 日 1,000 件、1 件 200 ms (うち CPU 20 ms) | 0.03 ドル | 0.05 ドル | **約 2.8 ドル** |
| 月 1,000 万件、1 件 200 ms (うち CPU 20 ms) | 約 8.7 ドル | 約 15 ドル | 約 15 ドル |
| 月 100 万件、1 件 5 秒 (うち CPU 50 ms) | 約 17 ドル | 約 34 ドル | **約 7.5 ドル** |

- 1 か月は 730 時間。無料利用枠、ログ、データ転送、CloudFront の料金は含まない
- Web Functions は、250 MB を使う環境が常に動いていると仮定。環境の数は 1 行目が 1 つで、ほかの行は 2 つ
- Web Adapter の処理時間は、メモリの量によらず同じと仮定

環境の数はアクセスの来方で変わるので、おおまかな目安です。
それでも、傾向は読み取れます。

- **メモリを小さくして動かしているなら、あまり安くならない**。256 MB で足りているなら、2 行目のように逆に高くなることもある
- 差がはっきり出るのは、3 行目のような待ち時間の長い処理
- 1 行目は倍率で見ると大きいが、金額は月に数ドル。無視できる額か、同じようなアプリがいくつもあるかで判断が変わる

## 安易に選ぶと困ること

### アクセスがなくても、しばらく課金される

Event Functions の環境は、処理が終わると凍結され、その間は課金されません。
Web Functions の環境は動き続け、消えるまでメモリの料金がかかります。
消えるまでの時間は公式には決まっておらず、短くする設定も見つかりませんでした。

公開されている実測では、最後のリクエストから [約 6 分](https://zenn.dev/aws_japan/articles/lambda-web-functions-vs-event-functions)、[約 5〜7 分](https://qiita.com/asahide/items/5a7588552e5ffeef25b8) でした。
前者では、3 件だけリクエストを送ったときの料金が、256 MB の Event Functions の約 260 倍になっています。

つまり、**数分おきにアクセスがあるだけで、環境はほぼ 1 か月動き続けます**。
外形監視やボットのアクセスでも同じです。
「使った分だけ」のつもりで小さなアプリをたくさん載せると、数だけ料金が積み上がります。

### CPU を使い続ける処理は高くなる

画像の変換や大きな集計など、待ち時間がほとんどない処理では、CPU 課金の利点がありません。
Event Functions で 1 vCPU にあたる 1,769 MB を割り当てた場合と比べると、CPU を 1 秒使う料金は、Web Functions のほうが約 1.4 倍です。
この比較では、Web Functions のメモリの料金を除いています。

遅くなることもあります。Node.js は 1 つのスレッドで処理するため、CPU を使う処理が重なると順番待ちになります。
先ほどの[実測](https://zenn.dev/aws_japan/articles/lambda-web-functions-vs-event-functions)では、CPU を 1 秒使うリクエストを同時に 20 件送ると、最も遅いものは 20.6 秒かかりました。Event Functions では 1.73 秒です。

### 利用者の情報が混ざる

私が一番怖いと思ったのは、これです。
通常の Event Functions では 1 つの環境が同時に 1 件しか処理しないため、次のようなコードでも問題が表に出ませんでした。

```js
let currentUser;

app.get('/me', async (req, res) => {
  currentUser = req.query.user;
  await new Promise((r) => setTimeout(r, 100)); // DB などの応答待ち
  res.send(`Hello, ${currentUser}`);
});
```

手元の Node.js で、`alice` と `bob` のリクエストを少しだけずらして送ると、**どちらにも `Hello, bob` が返りました**。
Web Functions に載せれば、同じことが起こり得ます。
エラーは出ないので、1 人で動作確認をしていても気付けません。

移行する前に、次の点を確認しておきたいところです。

- ログイン中の利用者やテナントの情報を、グローバル変数やシングルトンに入れていないか
- DB の 1 本の接続を使い回して、トランザクションが混ざらないか。接続プールを使っているか
- `/tmp` に固定の名前でファイルを書いていないか

すぐに直せなければ、`maxConcurrencyPerEnvironment` を 1 にすると、1 環境で同時に処理するのは 1 件になります。ただし、環境を分け合う利点もなくなります。

### 最初から 64 件を同時には処理しない

64 件や 128 件というのは上限で、実際の数は Lambda が負荷を見ながら調整します。
新しい関数では、控えめな値から始まります。

[デプロイ直後に試した記事](https://zenn.dev/genda_jp/articles/619c1e10aa7b94)では、環境数の上限を 2 にして 60 件を同時に送ると、成功したのは 4 件だけで、残りは 429 エラーでした。
費用を抑えようと `maxEnvironments` を小さくしすぎると、本番のアクセスを受けられません。

逆に、設定しなければアカウントの上限まで増えます。
負荷をかけて確かめてから決めるのがよさそうです。

### 監視ツールが動かないことがある

Lambda Extension として動く監視ツールは、そのままでは使えないようです。
[移行事例](https://zenn.dev/uniformnext/articles/2e456aa52ba0ff)では Datadog の Extension が使えず、ログを経由してトレースを送る方法に変えています。
X-Ray のトレースも自動では作られず、アプリから送る必要があります。

ログは、`/aws/lambda/web/<関数名>` と、末尾に `.local` が付いたロググループの 2 つに書かれます。
保存料金は両方にかかるので、**それぞれに保持期間を設定** しておきましょう。

### エンドポイントは必ずインターネットに公開される

PrivateLink には対応しておらず、VPC の中だけには公開できません。
VPC の設定は、アプリから DB などに接続するためのもので、入口には影響しません。
内部向けの ALB や API Gateway で社内だけに公開しているなら、移行には向きません。

また、`aws lambda-web deploy` で作ると、デフォルトは **認証なし** (`ApplicationManaged`) です。
CloudFront や WAF を前に置いても、このままではエンドポイントに直接アクセスされます。
CloudFront と組み合わせるときは `IamAuth` にして、OAC を設定します。

### そのほかの細かい違い

- **リクエストを読み切る前にレスポンスを返し始めない**: 大きなアップロードで止まることがある
- **S3 に置いた zip を消さない**: リビジョンは S3 のオブジェクトを参照し続ける。ライフサイクルルールで消えると動かなくなる
- **`Active` でも動いているとは限らない**: デプロイ時に、サーバーが起動するかどうかまでは確認されない。リクエストを送って確かめる
- **複数リージョンと VPC 接続は同時に使えない**: VPC 内の DB に接続するなら、エンドポイントは 1 つのリージョンだけになる
- **CORS はアプリで設定する**: Function URL のような CORS の設定はない
- **Savings Plans の対象か確認する**: Compute Savings Plans の東京リージョンの料金データには、Web Functions の項目が見つからなかった

## 移行するべきか

| 状況 | おすすめ |
|---|---|
| Go、Java、Ruby、PHP などで書いている | Web Adapter のまま |
| コンテナイメージで配布したい | Web Adapter のまま |
| 2 GB を超えるメモリ、15 分を超える処理が必要 | Web Adapter のまま |
| VPC の中だけに公開している | Web Adapter のまま |
| アクセスがたまにしかない社内ツール | Web Adapter のまま。月に数ドルを許容できるなら、どちらでもよい |
| CPU を使う処理が中心 | Web Adapter のまま |
| Python | Web Adapter のまま。プレビューは本番での利用が推奨されていない |
| Node.js で、API や LLM の応答待ちが長い | Web Functions を試す |
| Node.js で、アクセスの急増時にコールドスタートが多い | Web Functions を試す |
| Node.js で新しく作る | Web Functions から検討する |

前の記事で動かしたのは、Go で書いた HTTP サーバーのコンテナでした。
表に当てはめると、言語とコンテナの両方で対象外なので、**移行せず Web Adapter のまま** です。

[Web Adapter の README](https://github.com/aws/aws-lambda-web-adapter) も、新しい Node.js の Web アプリには Web Functions を勧めつつ、ほかのランタイムとコンテナイメージでは Web Adapter を使い続けるよう案内しています。
2026 年 9 月には SnapStart に対応したバージョン 1.1.0 が出ており、開発も続いています。

使い続ける場合は、バージョンを上げておくとよいでしょう。
前の記事の 0.9.0 から 1.x に上げるときは、一部の環境変数の名前に注意が必要です。
たとえば `READINESS_CHECK_PATH` は `AWS_LWA_READINESS_CHECK_PATH` に変わり、古い名前は 2.0 でなくなる予定です。`PORT` はそのまま使えます。

## 移行するときの手順

Web Functions は、既存の関数とは別のリソースとして作ります。
そのため、並べて動かして、問題があれば戻せます。

まず、アプリが待ち受けるアドレスを、環境変数 `AWS_LAMBDA_HTTP_ENDPOINT` から読むようにします。
次のように書けば、同じコードを Web Adapter でも Web Functions でも使えます。

```js
const express = require('express');
const app = express();

// Web Functions では AWS_LAMBDA_HTTP_ENDPOINT、Web Adapter では PORT を使う
const [host, port] = (
  process.env.AWS_LAMBDA_HTTP_ENDPOINT || `0.0.0.0:${process.env.PORT || 8080}`
).split(':');

app.get('/', (req, res) => res.send('Hello!'));
app.listen(Number(port), host);
```

どちらの環境変数でも起動して応答することは、手元の Node.js で確認しました。

このファイルを `index.js` として `node_modules` と一緒に置き、デプロイします。
ネイティブモジュールを使っているなら、Linux の Arm64 用にビルドしておきます。

```bash
aws lambda-web deploy \
  --name my-web-app \
  --code ./my-web-app \
  --auth-type IamAuth \
  --max-environments 20
```

`20` は例なので、負荷試験の結果に合わせて決めてください。
Terraform では、AWS Provider 6.72.0 以降の `aws_lambdaweb_function` などのリソースで管理できます。

CloudFront から使う場合、Function URL 用の設定は使い回せません。

| 設定 | Function URL | Web Functions |
|---|---|---|
| OAC の署名動作 | `always` | `always-amz-auth` だけ |
| CloudFront に許可する操作 | `lambda:InvokeFunctionUrl` と `lambda:InvokeFunction` | `lambda:InvokeWebFunctionEndpoint` |
| 許可を付けるコマンド | `aws lambda add-permission` | `aws lambda-web put-resource-policy` |

オリジンリクエストポリシーは `AllViewerExceptHostHeader` にします。
`Host` ヘッダーをそのまま転送すると、404 エラーになります。

あとは次の順に進めるのが安全です。

1. 同時処理で困るコードがないか確認する
2. Web Functions を作り、同時アクセスの負荷試験をする
3. CloudFront のオリジンを切り替える。元の関数は残しておく
4. 数日間の実際の料金を比べる
5. 問題がなければ、元の関数を削除する

料金は、CloudWatch の `EnvironmentActiveTime`、`EnvironmentMaxMemoryUsage`、`EnvironmentCPUTime` を見ると見積もれます。

## まとめ

- Web Functions は、Web Adapter の単純な後継ではない。**同時処理と課金の仕組みが違う、別の選択肢**
- Node.js で待ち時間が長く、アクセスが続くアプリなら、料金とコールドスタートの両方で有利になりやすい
- アクセスが少ないアプリや CPU 中心の処理では、Web Adapter のほうが安い
- 移行前に必ず確かめたいのは、**同時処理をしても安全なコードか** と、**実際のアクセスでの料金** の 2 つ

「AWS にも Cloud Run が欲しい」と思って Web Adapter を試したのが 2 年近く前です。
1 つの環境で複数のリクエストを処理する点では、Web Functions でかなり近づきました。
コンテナと好きな言語で使えるようになったら、また検討します。

## 参考

### 公式

- [Announcing AWS Lambda Web Functions](https://aws.amazon.com/blogs/aws/announcing-aws-lambda-web-functions-for-fast-consistent-web-app-performance-anywhere/)
- [AWS Lambda Web Functions (開発者ガイド)](https://docs.aws.amazon.com/lambda/latest/dg/web-functions.html)
- [Lambda quotas](https://docs.aws.amazon.com/lambda/latest/dg/gettingstarted-limits.html)
- [Scaling behavior for Lambda Web Functions](https://docs.aws.amazon.com/lambda/latest/dg/web-functions-scaling.html)
- [Configuring networking for AWS Lambda Web Functions](https://docs.aws.amazon.com/lambda/latest/dg/web-functions-networking.html)
- [Restrict access to an AWS Lambda Web Function origin (CloudFront)](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/private-content-restricting-access-to-lambda-web.html)
- [AWS Lambda の料金](https://aws.amazon.com/lambda/pricing/)
- [AWS Lambda adds support for Python 3.15](https://aws.amazon.com/about-aws/whats-new/2026/11/aws-lambda-python-315/)
- [aws/aws-lambda-web-adapter](https://github.com/aws/aws-lambda-web-adapter)

### 実測と移行の記事

- [Lambda Web Functions と従来の Lambda の実行環境と課金の違いを実測から確かめてみた](https://zenn.dev/aws_japan/articles/lambda-web-functions-vs-event-functions)
- [Lambda Web Functions にアプリを載せ替えて料金と速さを比べてみた](https://qiita.com/asahide/items/5a7588552e5ffeef25b8)
- [Lambda Web Functions を試してわかった、得意なことと注意点](https://zenn.dev/genda_jp/articles/619c1e10aa7b94)
- [Next.js を Lambda Web Adapter から Lambda Web Functions へ移行した話](https://zenn.dev/uniformnext/articles/2e456aa52ba0ff)
