---
title: "AI エージェントの身分証明 WAG は既存の仕組みと何が違うのか"
date: 2026-12-23T21:00:00+09:00
draft: false
tags: ["OAuth", "security", "AI Agent", "MCP", "WAG"]
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  AI エージェントが API キーを共有せずに外部のサービスへアクセスするための仕組み、WAG (Workload Authorization Grant) を調べた。
  OAuth に詳しくない人にも分かるように、Client Credentials、Workload Identity Federation、SPIFFE、Token Exchange、ID-JAG、AWS Credential Daemon などとの違いを図で説明する。
---

この記事は [3-shake Advent Calendar 2026](https://qiita.com/advent-calendar/2026/3-shake) シリーズ 3 の 24 日目の記事です。

2026 年 12 月 8 日、Anthropic が [Workload Authorization Grant (WAG)](https://claude.com/ja/resources/articles/workload-authorization-grant) への対応を発表しました。
AI エージェントが外部のサービスを使うときに、「自分は誰か」を証明するための仕組みです。

OAuth の周辺には似たような仕組みがすでにたくさんあります。
「また新しいのが増えたのか」「今までのものと何が違うのか」が気になったので、仕様のドラフトを読んで整理しました。

先に結論を書いておきます。

- WAG は、「このリクエストはエージェント X のもの」と示す **短命な JWT**。エージェントを動かしているプラットフォーム (Claude Managed Agents や Claude Tag など) が署名する。接続先の認可サーバーに送ると、アクセストークンがもらえる
- 接続先で必要な登録は「このプラットフォームを信頼する」という **最初の 1 回だけ**。エージェントを増やしても、1 つずつ登録しなくてよい
- エージェントは **ユーザーの代理ではなく、自分自身として** アクセスする。ユーザーの代理なら ID-JAG などの別の仕組みを使う
- 暗号や通信の方法が新しいわけではない。既存の JWT Bearer Grant (RFC 7523) の **使い方をそろえたもの**
- まだ個人提案のドラフトで、内容は変わる可能性がある

つまり、すでに使われている次のような仕組みと同じ考え方です。

- AWS が GitHub を信頼し、GitHub Actions の Job のトークンと引き換えに、AWS の一時的な認証情報を発行する
- Google Cloud の Workforce Identity Federation が外部の IdP を信頼し、その IdP でログインした人に、Google Cloud のアクセストークンを発行する

WAG では、接続先のサービスがエージェントのプラットフォームを信頼し、そのプラットフォームが署名した JWT と引き換えに、アクセストークンを発行します。
Workforce Identity Federation の対象は人ですが、WAG の対象はエージェントなので、GitHub Actions の例のほうがより近い形です。

> 2026 年 12 月 23 日の時点で、ドラフトの GitHub リポジトリにある原稿 (2026-11-02 更新) と、Anthropic の公式ドキュメントを読んでまとめたものです。
> 実際に動かして確認したものではありません。

## 最初に: この記事に出てくる言葉

OAuth に慣れている人は飛ばしてください。

| 言葉 | 意味 |
|---|---|
| アクセストークン | API を呼ぶときに付けるトークン。何を許可されているかを表し、期限がある |
| 認可サーバー | 相手を確認して、アクセストークンを発行するサーバー |
| リソースサーバー | アクセストークンを確認して、データや機能を提供する側。API や MCP サーバーのこと |
| グラント (grant) | アクセストークンをもらうために、認可サーバーに送る「根拠」 |
| JWT | 署名付きの小さな JSON。公開鍵があれば、誰が作ったものか、書き換えられていないかを確認できる |
| IdP | ユーザーなどの身元を管理し、証明する側。Okta や Microsoft Entra ID など |
| ワークロード | 動いているプログラムのこと。サーバーの処理、CI のジョブ、AI エージェントなど |
| プラットフォーム | エージェントを作成し、実行し、終了まで管理するサービスや基盤。Claude Managed Agents、Slack で使う Claude Tag、自社で運用するエージェントの実行基盤など |

名前を分解すると、Workload Authorization Grant は「**ワークロードが、アクセストークンをもらうために送る根拠**」です。

## 何が困っていたのか

チームで AI エージェントを使うと、数がどんどん増えます。
Slack のチャンネルごと、リポジトリごと、作業ごとに作られ、用が済めば消えていきます。

たとえば、社内のチケット管理システムを MCP サーバーとして公開し、[Claude Managed Agents](https://platform.claude.com/docs/ja/managed-agents/overview) で動く次の 3 つのエージェントから使うとします。

- **振り分け**: 新しい問い合わせのチケットを読み、分類して担当チームを決める
- **重複調査**: 似たチケットを探して、関連付ける
- **週次レポート**: 1 週間分のチケットを集計する

この記事では、この場面を例に説明します。

人なら、サービスごとにアカウントを作ったり、画面で「許可する」を押したりできます。
しかし、次々に生まれるエージェントを接続先へ 1 つずつ登録するのは、現実的ではありません。
その結果、**1 つの API キーを全部のエージェントで使い回す** ことになりがちです。

{{< figure src="shared-key-vs-wag.svg" alt="共有の API キーと WAG の比較図。上段では 3 つのエージェント (振り分け・重複調査・週次レポート) が 1 つの API キーを共有し、接続先のログにはすべて API キー 1 と記録されるので、誰が何をしたのか区別できず、止めるには全員分のキーを交換する必要がある。下段では 3 つのエージェントがそれぞれ別の WAG を使い、接続先のログでエージェントを区別できるので、誰が何をしたのか分かり、1 つだけ止められる。" >}}

キーの共有には、次の問題があります。

- 接続先からは、どのエージェントがアクセスしてきたのか分からない
- 全員が使えるように、必要以上に強い権限を付けることになる。週次レポートは読むだけでよいのに、振り分けに合わせて書き込みもできてしまう
- 1 つのエージェントを止めたいだけなのに、全員分のキーを交換しなければならない
- キーは長期間使えるので、漏れたときの被害が大きい

「1 つずつ登録したくない」と「1 つずつ区別したい」を両立させるのが WAG です。

## WAG の仕組み

### 登場するもの

先ほどの例を、WAG の用語に当てはめると次のようになります。
ホスト名の `example.com` は、自社のドメインだと思ってください。

| WAG の用語 | この例では |
|---|---|
| プラットフォーム | Claude Managed Agents |
| Workload Identity Provider (この記事では「発行者」と書く) | Anthropic が運用する、自社専用の発行者 `https://identity.anthropic.com/issuers/iss_...` |
| エージェント | 振り分け、重複調査、週次レポート |
| 認可サーバー | 自社の `https://auth.example.com` |
| リソースサーバー | チケット管理の MCP サーバー `https://mcp.example.com/mcp` |

### 全体の流れ

{{< figure src="wag-sequence.svg" alt="振り分けエージェントがチケット管理の MCP サーバーを使うときの WAG のシーケンス図。準備として最初の 1 回だけ、管理者が認可サーバー auth.example.com に、自社専用の発行者を信頼すると登録する。エージェントを作るときは、認可サーバーに何も送らない。アクセス時は、発行者 identity.anthropic.com が振り分けエージェント用に署名付きで短命な WAG を作り、POST /token で認可サーバーに提示する。認可サーバーは署名、発行者、宛先、期限を確認し、初めて見るエージェントでも受け付けて権限を決め、短命なアクセストークンを返す。そのトークンを付けて MCP サーバー mcp.example.com のチケット検索を呼ぶ。" >}}

1. **準備 (最初の 1 回だけ)**: 認可サーバーの管理者が、自社専用の発行者の URL を「信頼する発行者」として登録し、許可する範囲のルールも決める
2. **エージェントを作るとき**: 振り分けエージェントを作っても、認可サーバーには何も登録しない
3. **アクセス時**: 振り分けエージェントがチケットを読もうとすると、「振り分けエージェントである」と書かれた WAG が発行される。それを認可サーバーに送り、返ってきたアクセストークンで MCP サーバーを呼ぶ

翌週に「週次レポート」を追加しても、1 の作業をやり直す必要はありません。
認可サーバーは初めて見るエージェントでも受け付け、ログには振り分けとは別のエージェントとして記録できます。

図ではエージェントが WAG を送っていますが、Managed Agents では、WAG の発行からトークンの取得や更新までを Anthropic 側が行います。
エージェントのプロンプトやコードに、トークンを取得する処理を書くわけではありません。

MCP サーバーから見ると、普通のアクセストークンが届くだけです。
変更が必要なのは、主に認可サーバーの側です。

### WAG の中身

WAG の実体は JWT です。
[Managed Agents のドキュメント](https://platform.claude.com/docs/ja/managed-agents/accept-workload-authorization-grants) にある、振り分けエージェント (Ticket triage) の例を、ヘッダーと中身に分けて示します。

```json
{
  "alg": "ES256",
  "typ": "oauth-wag+jwt",
  "kid": "key-..."
}
```

```json
{
  "iss": "https://identity.anthropic.com/issuers/iss_abcdefghijklmnopqrstuv",
  "sub": "wimse://identity.anthropic.com/issuers/iss_abcdefghijklmnopqrstuv/agent/agent_011CYm1BLqPXpQRk5khsSXrs",
  "aud": ["https://auth.example.com"],
  "iat": 1796745600,
  "nbf": 1796745585,
  "exp": 1796745645,
  "jti": "K7QZ3M2XVBN4WJ5RT6YHCD2PLE",
  "tenant": "iss_abcdefghijklmnopqrstuv",
  "workspace": "wrkspc_01JwQvzr7rXLA5AGx3HKfFUJ",
  "agent_id": "agent_011CYm1BLqPXpQRk5khsSXrs",
  "nickname": "Ticket triage",
  "platform": "managed_agents",
  "scope": "tickets:read"
}
```

「自社のワークスペースにある振り分けエージェントが、`auth.example.com` に対して、チケットを読む権限を求めている」という内容です。
`exp` は `iat` の 45 秒後なので、すぐに使えなくなります。

次の表の「必須」は、WAG のドラフトで必須とされている項目です。

| 項目 | 必須 | 意味 |
|---|---|---|
| `typ` | ○ | WAG であることを示す固定値。ほかの用途の JWT を WAG として使われるのを防ぐ |
| `iss` | ○ | 誰が発行したか |
| `sub` | ○ | **どのエージェントか**。別のエージェントに使い回してはいけない |
| `aud` | ○ | どの認可サーバーに送るためのものか |
| `exp` / `iat` | ○ | 有効期限と発行した時刻 |
| `jti` | ○ | この WAG だけの番号 |
| `scope` | | 欲しい権限。そのまま認められるとは限らない |
| `nickname` | | 人が読むための名前。**権限の判断に使ってはいけない** |
| `workspace`、`agent_id` など | | 発行者が追加できる情報。この例では Managed Agents が追加している |

`sub` は発行者の中でだけ重複しない値です。
認可サーバーは `sub` だけでなく、**発行者と `sub` の組み合わせ** でエージェントを区別します。

### アクセストークンとの交換

WAG は、`assertion` に入れて認可サーバーへ送ります。
`resource` には、使いたい MCP サーバーを指定します。

```http
POST /token HTTP/1.1
Host: auth.example.com
Content-Type: application/x-www-form-urlencoded

grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Ajwt-bearer
&assertion=eyJhbGciOiJFUzI1NiIs...
&resource=https%3A%2F%2Fmcp.example.com%2Fmcp
&scope=tickets%3Aread
```

`client_id` と `client_secret` は不要です。
長期間使える秘密の値を、エージェントに持たせなくて済みます。

認可サーバーは、おおよそ次の順で確認します。

1. `typ` が `oauth-wag+jwt` か
2. `iss` が、登録済みの発行者と完全に一致するか
3. **登録した発行者の公開鍵で** 署名を検証できるか。JWT の中に書かれた鍵や URL は使わない
4. `aud` が自分を指しているか。また、期限内か
5. 同じ `jti` をすでに受け付けていないか (ドラフトでは、必須にするかどうかを検討中)
6. 自分のルールに照らして、どの権限を与えるか

問題がなければ、短命なアクセストークンを返します。
次の例では、300 秒間、チケットを読むことだけができます。

```json
{
  "access_token": "eyJhbGciOiJSUzI1NiIs...",
  "token_type": "Bearer",
  "expires_in": 300,
  "scope": "tickets:read"
}
```

リフレッシュトークン (アクセストークンを更新するためのトークン) は発行しません。
期限が切れたら、新しい WAG をもらってやり直します。

### 「登録しなくてよい」は「何でもできる」ではない

ここは誤解しやすいところです。
省略できるのは **エージェントを 1 つずつ登録する作業** で、権限の設定ではありません。

何を許可するかは、接続先の認可サーバーが決めます。
チケット管理の例なら、`auth.example.com` で次のようなルールを設定しておきます。

| 条件 | 許可すること |
|---|---|
| `iss` が自社専用の発行者で、`workspace` がサポートチームのもの | チケットを読む (`tickets:read`) |
| 上の条件に加えて、`sub` が振り分けエージェントのもの | チケットを更新する (`tickets:write`) |
| それ以外 | 拒否する |

サポートチームが同じワークスペースで「週次レポート」を作ると、1 行目のルールですぐチケットを読めます。
接続先での追加の作業は要りません。
一方、更新まで許可したいエージェントは、2 行目のルールで個別に指定します。

## 既存の仕組みとの違い

ここからが本題です。
見分けるときは、次の 3 つに注目すると整理しやすくなります。

- **誰として** アクセスするのか (プログラム自身、またはユーザー)
- **誰が** 身元を保証するのか
- 接続先に **何を登録しておく** 必要があるのか

{{< figure src="comparison.svg" alt="4 つの仕組みの比較図。Client Credentials は、プログラム自身が保管する client_id と秘密情報を接続先の認可サーバーに渡し、登録したプログラムとしてアクセスする。プログラムごとの登録が必要。クラウドの WIF は、CI などが署名した JWT をクラウドのトークンサービスに渡し、CI のジョブなどとしてアクセスする。発行者と条件を登録する。WAG は、プラットフォームが署名した共通形式の JWT を接続先の認可サーバーに渡し、エージェント自身としてアクセスする。発行者を 1 回登録する。ID-JAG は、会社の IdP がユーザーのログインを元に署名した JWT を渡し、ログインしたユーザーの代理でアクセスする。IdP とクライアントを登録する。SPIFFE と WIMSE、Token Exchange、DPoP と mTLS、AWS Credential Daemon は、役割が違うもの。" >}}

| 仕組み | 誰としてアクセスするか | 身元を保証するもの | 接続先への登録 |
|---|---|---|---|
| API キーの共有 | 区別できない | キーを知っていること | キーを発行する |
| Client Credentials | 登録したプログラム | 自分で持つ秘密の値や秘密鍵 | プログラムごと |
| クラウドの WIF | CI のジョブなど | 実行環境が署名した JWT | 発行者と条件 |
| **WAG** | **エージェント自身** | **プラットフォームなどが署名した JWT** | **発行者ごとに 1 回** |
| ID-JAG | ログインしたユーザー | 会社の IdP が署名した JWT | IdP とクライアント |

### Client Credentials との違い: 1 つずつ登録するかどうか

Client Credentials は、プログラムが自分自身としてアクセストークンをもらうための、OAuth の定番の方法です。
「ユーザーの代理ではない」という点は WAG と同じです。

違うのは、プログラムを **OAuth クライアントとして前もって登録する** ことです。
登録すると `client_id` が決まり、プログラムは対応する秘密の値や秘密鍵を自分で保管します。

- 数が決まっているバッチ処理やサーバーどうしの連携なら、これで十分
- エージェントが毎日何十個も作られて消えるなら、登録と削除、鍵の管理が追いつかない

秘密の値を使わず、秘密鍵で署名した JWT で認証する方法 (`private_key_jwt`) もあります。
この場合も JWT を送りますが、意味が違います。

| JWT を入れる場所 | 伝えていること |
|---|---|
| `client_assertion` (クライアント認証) | 「私はクライアント X です」 |
| `assertion` (WAG はこちら) | 「この JWT に書かれた相手に、アクセストークンを発行してください」 |

前者で必要なクライアントの登録が、WAG では要りません。

### JWT Bearer Grant (RFC 7523) との違い: 土台と、その使い方

JWT Bearer Grant は、JWT を送ってアクセストークンをもらうための仕様です。
WAG は、これを **そのまま使っています**。
先ほどのリクエストの `grant_type` が `jwt-bearer` だったのはそのためです。

では、何が増えたのでしょうか。
RFC 7523 は送り方を決めていますが、「誰が署名するか」「`sub` は何を表すか」「知らない相手が来たらどうするか」は、使う側に任せています。
WAG は、そこを次のように決めました。

- `sub` は 1 つのエージェントを表す
- エージェントごとのクライアント登録を必須にしてはいけない
- 初めて見る `sub` だという理由では拒否しない
- `typ` は `oauth-wag+jwt` にする
- 対応している認可サーバーは、メタデータでそのことを知らせる

最後の項目は、次のようなメタデータです。

```json
{
  "issuer": "https://as.example.com",
  "token_endpoint": "https://as.example.com/token",
  "grant_types_supported": [
    "urn:ietf:params:oauth:grant-type:jwt-bearer"
  ],
  "authorization_grant_profiles_supported": [
    "urn:ietf:params:oauth:grant-profile:wag"
  ]
}
```

`jwt-bearer` に対応しているだけでは、登録していないエージェントを受け付けるかどうかは分かりません。
`grant-profile:wag` があれば、接続する側は WAG を使えると判断できます。

設計の記録によると、JWT Bearer Grant を選んだのは、主な認可サーバーがすでに実装していて普及させやすいからだそうです。

### Workload Identity Federation (WIF) との違い: 考え方は同じ、形式をそろえた

一番似ているのがこれです。
GitHub Actions から AWS や Google Cloud に、アクセスキーを置かずにデプロイしたことがある人は、もう使っています。

1. AWS 側に「GitHub が発行した JWT を信頼する」と、許可するリポジトリやブランチの条件を登録しておく
2. ジョブは、GitHub から自分の身元を示す JWT をもらう
3. それを AWS に渡して、一時的な認証情報と交換する

「発行者を一度信頼しておけば、秘密の値を置かずに済む」という **考え方は WAG と同じ** です。

違うのは、使う場面と形式です。

- WIF は考え方の名前で、交換の方法はサービスごとに違う。AWS は `AssumeRoleWithWebIdentity`、Google Cloud は Token Exchange を使った API というように、接続先に合わせた実装が必要になる
- WAG は、その交換を OAuth の **共通の形式** に決めた。SaaS や MCP サーバーがそれぞれ対応すれば、エージェント側は同じ方法で接続できる

つまり WAG は、クラウドの WIF を置き換えるものではなく、**WIF と同じことを SaaS や MCP サーバーで行うための共通ルール** です。
実際、MCP の拡張仕様では、WAG を使う方式に「Workload Identity Federation」という名前が付いています。

### SPIFFE / WIMSE との違い: 身元を与えるところと、使うところ

SPIFFE は、サーバーやコンテナで動くプログラムに身元を与えるための仕様です。
Kubernetes の Pod などに、`spiffe://example.org/billing` のような ID と、それを証明する短命な証明書や JWT を配ります。
WIMSE は、ワークロードの身元の扱い方を標準化している IETF のワーキンググループです。

これらが主に扱うのは「**プログラムにどうやって身元を与えるか**」です。
WAG が扱うのは「**その身元を見せて、別の組織のサービスからどうやってアクセストークンをもらうか**」です。

2 つは競合せず、つなげて使えます。
WAG のドラフトは、エージェントが WAG を手に入れる方法を決めていません。
MCP の拡張仕様は、SPIFFE の JWT や Kubernetes の ServiceAccount トークンを発行者に見せて、WAG をもらう例を挙げています。
SPIFFE の JWT をそのまま WAG として送ることはできません。

### Token Exchange (RFC 8693) との違い: 汎用の部品

Token Exchange は「手元のトークンを、別のトークンに交換する」ための仕様です。
用途を限定しない部品なので、どんなトークンを何に交換するかは、使う側で決めます。

WAG をアクセストークンに換えるところには、Token Exchange は使いません。
一方、その手前の「**発行者から WAG をもらう**」ところには使えます。
そのための識別子として、`urn:ietf:params:oauth:token-type:wag` が用意されています。

### ID-JAG との違い: エージェント自身か、ユーザーの代理か

ID-JAG (Identity Assertion JWT Authorization Grant) は、Cross App Access (XAA) とも呼ばれます。
見た目は WAG とよく似ていて、最後に `jwt-bearer` で JWT をアクセストークンに換えるところは同じです。

一番の違いは、**`sub` に誰が入るか** です。

| | WAG | ID-JAG |
|---|---|---|
| `sub` が表すもの | エージェント | **ログインしたユーザー** |
| 署名する人 | プラットフォームなどの発行者 | 会社の IdP |
| ユーザーのログイン | 不要 | 必要 |
| `client_id` | 意味を持たせない | 必須 |
| クライアント認証 | なしでもよい | 原則として必要 |
| `typ` | `oauth-wag+jwt` | `oauth-id-jag+jwt` |
| 向いている例 | 毎晩ログを調べてチケットを作るエージェント | 「私のカレンダーに予定を入れて」と頼まれたエージェント |

ID-JAG では、ユーザーが会社の IdP にログインしていることを元に、IdP が「この人の代理でアクセスしてよい」という JWT を発行します。
ユーザーは、サービスごとに許可の画面を操作しなくて済みます。
接続先では、そのユーザーの代理によるアクセスとして扱われます。

どちらか一方を選ぶというより、**動き方によって使い分ける** ものです。
夜中に自動で動くエージェントを特定の社員のアカウントで動かすと、その人が退職したときに止まりますし、記録上もその人がやったことになります。
反対に、個人のメールを読むような処理では、エージェント自身に全員分の権限を持たせるより、本人の権限の範囲で動かすほうが安全です。

### DPoP との違い: 盗まれたときの備え

DPoP は、トークンを鍵に紐づけて、盗まれても別の場所では使えないようにする仕組みです。
詳しくは [DPoP の記事]({{< ref "oauth-dpop" >}})に書きました。

WAG は「誰にトークンを発行するか」、DPoP は「発行したトークンを誰が使えるか」を扱うので、目的が違います。
今の WAG は、**持っている人なら誰でも使える** Bearer 方式です。
DPoP のような方法で守りを強くするかどうかは、ドラフトの未解決の課題に挙がっています。

### AWS Credential Daemon (credsd) との違い: 鍵を守るか、鍵を配らないか

AWS Credential Daemon (credsd) は、開発者の PC で動き、AWS などの認証情報を預かる常駐プロセスです。
詳しくは [credsd の記事]({{< ref "aws-credential-daemon" >}})に書きました。

「AI エージェントに長期間使える秘密情報を渡さず、短命なものだけを渡す」という目的は、WAG とよく似ています。
違うのは、秘密情報の扱い方と、動く場所です。

- **credsd** は、アクセスキーや SSO のセッションなど、**すでにある長期の秘密情報を安全に保管する**。必要なときに、期限付きの認証情報に交換して渡す
- **WAG** は、**接続先ごとの長期の秘密情報をなくす**。プラットフォームが署名した JWT で、エージェントの身元を接続先に示す

| | WAG | credsd |
|---|---|---|
| 種類 | 組織をまたぐやり取りの仕様 | 1 台のマシンの中で動くソフトウェア |
| 主な場面 | プラットフォーム上で動くエージェント | 開発者の PC で動く AWS CLI や AI コーディングエージェント |
| 主な接続先 | SaaS や MCP サーバー | AWS |
| 接続先の対応 | 認可サーバーの対応が必要 | AWS 側は今のまま使える |
| 接続先から見えるもの | どのエージェントか | どのロールやユーザーか |
| 長期の秘密情報 | エージェントは持たない | daemon が暗号化して持つ |

具体的には、次のように使い分けます。

- 自分の PC の Claude Code に、S3 のログを調べてもらう: **credsd**。`~/.aws/` に平文のキーを置かず、エージェント用に権限を絞った認証情報を渡せる
- Managed Agents の振り分けエージェントに、チケットを読んでもらう: **WAG**。そこに開発者の PC はなく、預ける長期のキーもない

エージェントを区別できるかどうかも違います。
credsd は、要求してきたプロセスを uid で確認しますが、同じユーザーで動くプロセスどうしは区別しません。
エージェントらしいプロセスからの要求は手元のログに残りますが、v0.4.0 のソースコードを見る限り、その判定結果を AWS に送る処理はありません。
AWS 側でも区別したければ、エージェント専用のロールを用意します。
WAG なら、どのエージェントなのかが `sub` で接続先に伝わります。

なお、credsd にも `jwt-bearer` という種類があり、名前だけ見ると WAG に使えそうに思えます。
v0.4.0 のドキュメントとソースコードを確認したところ、これは **手元にある JWT を預かって認可サーバーに送る** 実験的な機能でした。
配布されているビルドでは無効で、WAG を発行する機能はありません。
WAG は発行から短時間で切れるので、ファイルに保存して預ける使い方には向きません。

## どれを使えばよいのか

{{< figure src="how-to-choose.svg" alt="仕組みの選び方のフローチャート。ユーザーの権限でアクセスする場合、会社の IdP で SSO していて接続先も対応していれば ID-JAG、そうでなければ認可コードフロー。プログラム自身の権限でアクセスする場合、接続先が AWS や Google Cloud などのクラウドならクラウドの WIF。それ以外で、SaaS や MCP サーバーが WAG に対応していれば WAG、対応していなければ Client Credentials。" >}}

最初に考えるのは「誰の権限で動くべきか」です。
ここを決めれば、候補はかなり絞れます。

このフローチャートは、接続先とのやり取りの方式を選ぶためのものです。
手元の PC で長期の秘密情報をどう保管するかは別の話で、そこは credsd のようなツールの担当です。

WAG に対応した接続先は、まだ多くありません。
対応していなければ、エージェントごとに Client Credentials のクライアントを分けるだけでも、1 つの API キーを共有するよりは改善します。

## WAG を使えば安心、ではない

共有のキーをなくせるのは大きな改善ですが、気を付けることもあります。

- **発行者の署名鍵が漏れると影響が大きい**: 鍵を持つ人は、どのエージェントにもなりすませる。信頼する発行者は慎重に選ぶ
- **テナントの確認を忘れない**: 複数の顧客が同じ `iss` を共有する発行者もある。その場合は `tenant` などの項目も確認しないと、**他社のエージェントまで受け入れてしまう**。ドラフトは、顧客ごとに発行者を分けることを勧めている
- **盗まれた WAG は期限まで使える**: 有効期限を短くし、同じ `jti` を二度受け付けないことで被害を抑える
- **止めても、すぐに全部止まるとは限らない**: WAG の発行を止めても、発行済みのアクセストークンは期限まで使えることがある。アクセストークンも短命にしておく
- **`nickname` を信用しない**: 自由に付けられる名前なので、ほかのエージェントや人のふりもできる
- **正しいエージェントが、正しく動くとは限らない**: WAG が示すのは身元だけ。プロンプトインジェクションなどで、エージェントがだまされることは防げない

最後の点があるので、身元を確認できても、与える権限は必要な分だけにしておくことが大切です。

## 標準化と対応の状況

### 標準化

WAG は [IETF のインターネットドラフト](https://datatracker.ietf.org/doc/draft-carleton-workload-authz-grant/) として提案されています。
著者は、Anthropic、OpenAI、Okta、Defakto Security、Ping Identity の 5 社の技術者です。

ただし、**個人として提出されたドラフト** で、ワーキンググループが採用した文書でも、RFC でもありません。
文書にも「初期の探索的なドラフト」で、すべてが変更や取り下げの対象になると書かれています。
ID-JAG のほうは、OAuth ワーキンググループの文書として進んでいます。

MCP では、WAG を使う [Workload Identity Federation](https://github.com/modelcontextprotocol/ext-auth/blob/main/specification/experimental/workload-identity-federation.mdx) が拡張仕様になっています。
こちらも実験的 (experimental) な段階です。

### 対応している製品

Anthropic の発表によると、次のような状況です。

| 役割 | 製品やサービス | 状況 |
|---|---|---|
| エージェントのプラットフォーム | Claude Tag | 公開ベータ |
| エージェントのプラットフォーム | Claude Managed Agents | 非公開ベータ (申し込みが必要) |
| MCP サーバー | Datadog、PostHog | 対応 |
| IdP | Defakto | 対応 |
| IdP | Okta | 対応を開発中 |

IdP が入っているのは、エージェントのプラットフォームと接続先の間に、会社の IdP を置く使い方があるからです。
接続先は、プラットフォームを 1 つずつ信頼する代わりに、会社の IdP だけを信頼すれば済みます。

### Claude の実装で気を付けること

自分の認可サーバーで受け入れる場合、同じ Claude でも **製品によって形式が違います**。

| | Managed Agents | Claude Tag |
|---|---|---|
| `iss` | 顧客ごとに違う URL | 共通の URL |
| 組織の区別 | `iss` | `sub` に含まれる組織 ID、または `tenant` |
| `typ` | `oauth-wag+jwt` | `oauth-wag+jwt` と `JWT` の両方を受け入れるように書かれている |
| 有効期限 | 発行から最長 45 秒 | 発行から 10 分 |

Claude Tag の `iss` は共通なので、`iss` と署名だけを確認すると、ほかの組織のエージェントも通ってしまいます。
先ほどの「テナントの確認を忘れない」が、そのまま当てはまる例です。

Managed Agents 用の確認手順では、Claude Tag のトークンは通りません。
それぞれのドキュメントを見て設定する必要があります。

- [Managed Agents の WAG を受け入れる](https://platform.claude.com/docs/ja/managed-agents/accept-workload-authorization-grants)
- [Claude Tag を認可サーバーに接続する](https://claude.com/docs/claude-tag/admins/federated-access/authorization-server)

## まとめ

- WAG は、プラットフォームが「これはうちのエージェント X です」と保証する短命な JWT。接続先の認可サーバーで、アクセストークンに換えて使う
- エージェントを 1 つずつ登録しなくても、1 つずつ区別して権限を決められる
- 土台は JWT Bearer Grant、考え方はクラウドの WIF と同じ。それを SaaS や MCP サーバーでも使えるように、共通の形式にした
- ID-JAG との違いは「エージェント自身」か「ユーザーの代理」か
- credsd は開発者の PC で長期の秘密情報を守るもの、WAG は接続先ごとの長期の秘密情報をなくすもの
- 発行者を信頼する仕組みなので、テナントの確認と、必要な分だけの権限が重要
- まだドラフトとベータの段階。今すぐ全面的に頼るより、API キーを共有しているところを洗い出しておくのがよさそう

新しい暗号技術ではなく、すでにある部品の使い方をそろえた、というところが WAG の良さだと感じました。
MCP サーバーを公開している側にとっても、新しく対応する部分が認可サーバーにほぼ収まるのは取り組みやすそうです。

## 参考

- [Workload Authorization Grant: an open standard for secure agent access](https://claude.com/ja/resources/articles/workload-authorization-grant) (Anthropic の発表)
- [draft-carleton-workload-authz-grant](https://datatracker.ietf.org/doc/draft-carleton-workload-authz-grant/) / [GitHub](https://github.com/pcarleton/draft-carleton-workload-authz-grant) (設計の記録は `decision-log.md`)
- [draft-ietf-oauth-identity-assertion-authz-grant](https://datatracker.ietf.org/doc/draft-ietf-oauth-identity-assertion-authz-grant/) (ID-JAG)
- [MCP Authorization Extensions](https://github.com/modelcontextprotocol/ext-auth)
- [Claude Tag: Federated agent access](https://claude.com/docs/claude-tag/admins/federated-access/overview)
- [RFC 6749: The OAuth 2.0 Authorization Framework](https://www.rfc-editor.org/rfc/rfc6749) (Client Credentials は Section 4.4)
- [RFC 7523: JWT Profile for OAuth 2.0 Client Authentication and Authorization Grants](https://www.rfc-editor.org/rfc/rfc7523)
- [RFC 8693: OAuth 2.0 Token Exchange](https://www.rfc-editor.org/rfc/rfc8693)
- [SPIFFE](https://spiffe.io/) / [IETF WIMSE Working Group](https://datatracker.ietf.org/wg/wimse/about/)
- [aws/credential-daemon](https://github.com/aws/credential-daemon) ([Overview](https://github.com/aws/credential-daemon/blob/v0.4.0/docs/overview.md) / [Command reference](https://github.com/aws/credential-daemon/blob/v0.4.0/docs/reference/commands.md))
- [OpenID Connect in GitHub Actions](https://docs.github.com/actions/concepts/security/openid-connect)
