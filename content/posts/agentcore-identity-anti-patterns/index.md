---
title: "AI エージェントの ID 管理で避けたい 6 つのアンチパターンと AgentCore での対策"
date: 2026-12-26T22:00:00+09:00
draft: false
tags: ["AWS", "AgentCore", "AI Agent", "OAuth", "security"]
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  AWS Builder Center の記事「Agentic AI Identity anti-patterns and how Amazon Bedrock AgentCore solves them」の紹介。
  AI エージェントの認証と認可で起きやすい 6 つの失敗と、Amazon Bedrock AgentCore での対策を、公式ドキュメントで確認した補足とあわせて整理する。
---

AWS Builder Center に、AI エージェントの ID 管理の失敗例をまとめた記事がありました。
[Agentic AI Identity anti-patterns and how Amazon Bedrock AgentCore solves them](https://builder.aws.com/content/3IPEPJj9vLc2E7mbjZql8w0eUwR/agentic-ai-identity-anti-patterns-and-how-amazon-bedrock-agentcore-solves-them) (2026 年 8 月 25 日公開、27 日更新) です。
AWS の社員である Talha 氏が、本番環境で見てきたという 6 つのアンチパターンと、Amazon Bedrock AgentCore での対策を説明しています。

AgentCore を使わない人にも参考になる内容なので、紹介します。
AgentCore の機能については公式ドキュメントも読み、元の記事と違っていた点や、注意したい点を「補足」として書き足しました。

先に要点です。

- エージェントには **ユーザーとは別の、専用の ID** を持たせる。ユーザーのトークンを使い回さない
- IAM ロールや OAuth クライアントの設定だけでは足りない。**リクエストのたびに** 「今、この条件で許可してよいか」を判定する
- 監視では、出ているログだけでなく **出ていないログ** にも注目する。拒否が 1 件もないなら、ポリシーが効いていないのかもしれない
- AgentCore を使っても、自動で解決するわけではない。トークンの期限や `act` の有無は IdP 次第で、設定によっては抜け道も残る

> 2026 年 12 月 26 日の時点の公式ドキュメントを読んでまとめたものです。
> 実際に環境を作って動作を確認したものではありません。

## エージェントの ID は「鎖」になっている

普通のアプリケーションでは、ユーザーがログインし、アプリケーションがその人のために動きます。
エージェントの場合は、ユーザーからツールまでの間に登場人物が増えます。
元の記事はこれを 5 つに分け、それぞれが自分の身元を持ち、信頼関係でつながっていると説明しています。

{{< figure src="overview.svg" alt="エージェントの ID の全体図。ユーザー、アプリ、エージェント、Gateway、ツールの 5 つが順につながり、それぞれが別の身元を持つ。6 つのアンチパターンは 3 つの場面に分けられる。受け取るときは、3 の権限を広く取りすぎる、5 のユーザー不在で使える常設の権限。保管するときは、2 の共有の資格情報と期限なしトークン、4 の保管庫が分離されず失効もできない。渡すときは、1 の委任ではなくなりすまし、6 のエージェント間の際限のない委任。" caption="6 つのアンチパターンの全体像。3 つの場面への分類は、元の記事にはなく、この記事で加えたもの" >}}

エージェントがトークンを手に入れる方法は、主に 3 つあります。

| 方法 | 誰としてアクセスするか | 向いている場面 |
|---|---|---|
| M2M (Client Credentials) | エージェント自身 | 定期実行のバッチ、サービス間の連携 |
| 3LO (認可コードフロー) | 同意したユーザー | メールやカレンダーに初めてアクセスするとき |
| OBO (On-Behalf-Of) | ユーザーの代理をするエージェント | ログイン済みのユーザーの代わりに API を呼ぶとき |

この鎖が正しくつながっているかは、次の 4 つの問いで確かめられます。
どれかに答えられないリクエストがあれば、そこに穴があります。

- **誰として** 動いているのか
- **誰が** 許可したのか
- **どんな条件で** 許可したのか
- **いつまで** 有効なのか

### 必要な対策は、エージェントの種類で変わる

すべてのエージェントに、すべての対策が必要なわけではありません。
元の記事は「何にアクセスできるか」と「人の確認が入るか」の 2 つで、L0 から L3 に分類しています。

| | 人の確認が入る | 自律的に動く |
|---|---|---|
| **アクセスできる範囲が狭い** | L0: 公開情報だけを扱う。入口の認証があればよい | L2: 決められた範囲で動く。M2M、トークンの保管庫、定期的な交換が必要 |
| **アクセスできる範囲が広い** | L1: ユーザーが同意した範囲で動く。3LO と、絞った権限が必要 | L3: 別のエージェントにも作業を任せる。OBO、ポリシー、委任の制御まですべて必要 |

まず自分のエージェントがどこに当たるかを決めてから、以下を読むと優先順位を付けやすくなります。

## 1. 委任ではなく、なりすまし

**ユーザーのアクセストークンを、エージェントがそのまま API に送ってしまう** パターンです。

元の記事の例では、AI アシスタントがユーザーの Entra ID のトークンで Microsoft Graph を呼びます。
監査ログには「ユーザーが 2 分間に 400 通のメールを送った」と残り、アカウントの乗っ取りを疑われます。
実際に送ったのはエージェントですが、ログからは区別できません。

{{< figure src="impersonation-vs-obo.svg" alt="なりすましと委任の比較図。上段のなりすましでは、ユーザーのトークンをエージェントがそのままメールの API に送るので、記録にはユーザーが 400 通送信したと残り、エージェントだけを止めることもできない。下段の委任では、エージェントが AgentCore Identity と IdP を通じて、sub がユーザー、act がエージェント、aud がメールの API の新しいトークンに交換してから API を呼ぶので、記録で操作した主体を区別でき、エージェントの権限だけを取り消せる。" >}}

対策は、Token Exchange (RFC 8693) による **OBO** です。
受け取ったトークンを、送り先の API 専用のトークンに交換します。
新しいトークンには、ユーザー (`sub`) と、実際に操作するエージェント (`act`) の両方が入ります。

```json
{
  "iss": "https://idp.example.com",
  "sub": "user-123",
  "act": { "sub": "mail-agent" },
  "aud": "https://mail.example.com",
  "scope": "mail.send"
}
```

AgentCore Identity では、次の 2 つの API を順に呼びます。

1. `GetWorkloadAccessTokenForJWT`: ユーザーの JWT とエージェントの ID を結び付けたトークンをもらう
2. `GetResourceOauth2Token`: `oauth2Flow` に `ON_BEHALF_OF_TOKEN_EXCHANGE` を指定し、送り先用のトークンに交換する

AgentCore Runtime で動かす場合、1 は [Runtime が自動で行います](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/get-workload-access-token.html)。

**補足: `act` が入るとは限りません。**
エージェントの身元がどのクレームに入るかは、トークンを発行する IdP で決まります。

- Okta では `act` ではなく `cid` に入ると、[AWS のブログ](https://aws.amazon.com/blogs/machine-learning/implement-on-behalf-of-token-exchange-for-multi-tenant-agents-with-amazon-bedrock-agentcore-gateway/)に書かれている
- 例に出てくる Entra ID の OBO は、RFC 8693 ではなく [JWT Bearer Grant (RFC 7523) を土台にした独自の方式](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/on-behalf-of-token-exchange.html)。[アクセストークンのクレームの説明](https://learn.microsoft.com/en-us/entra/identity-platform/access-token-claims-reference)に `act` はなく、呼び出したアプリケーションは `azp` か `appid` で分かる

監査ログを設計するときは、使っている IdP が発行したトークンの中身を実際に確かめておくのが確実です。

## 2. 資格情報の共有と、期限のないトークン

**複数のエージェントが 1 つのトークンを共有する**、または **トークンに期限がない** パターンです。
コードや環境変数に秘密の値を置いているケースも含みます。

元の記事の例では、12 個のエージェントが Salesforce の連携用ユーザーを 1 つ共有しています。
1 つのエージェントのデバッグログからトークンが漏れると、全顧客のデータが危険にさらされます。
どのエージェントが漏らしたかも分からず、交換すると 12 個すべてが止まります。

対策は、秘密の値をエージェントに持たせないことです。
`client_id` と `client_secret` は AgentCore Identity の **Credential Provider** に預けます。
エージェントは自分の ID を示して、短命なトークンだけを受け取ります。
漏れるとしてもそのトークンだけなので、被害は期限と権限の範囲に収まります。

さらに AgentCore Gateway を経由させれば、トークンの取得も付与も Gateway が行います。
エージェントが見るのはツールの実行結果だけで、**アクセス先のトークンに触れることがありません**。

**補足: どのエージェントがどの Credential Provider を使えるかは、IAM で絞る必要があります。**
[公式ドキュメント](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/scope-credential-provider-access.html)によると、同じアカウントの中では、サービス側で両者を結び付ける制限はかかりません。
IAM ポリシーの `Resource` を `*` にせず、エージェントの ID と Credential Provider の ARN を指定します。

## 3. 権限の取りすぎ

**`Mail.Read` で足りるのに、`Mail.ReadWrite` や `Files.ReadWrite.All` まで要求してしまう** パターンです。
「管理者の同意を取れば動くから」と広い権限を付けると、メールを要約するだけのエージェントが乗っ取られたときに、カレンダーや OneDrive まで被害が及びます。

対策は、ツールごとに必要最小限のスコープを宣言することです。
AgentCore の SDK では、次のように書きます。

```python
@requires_access_token(
    provider_name="microsoft-provider",
    scopes=["Mail.Read"],  # 読み取りだけ
    auth_flow="USER_FEDERATION",
    on_auth_url=send_auth_url_to_user,
    callback_url="https://app.example.com/oauth2/callback",
)
async def summarize_emails(*, access_token: str):
    ...
```

最初にまとめて同意を求めるのではなく、追加の権限が要るツールを使うときに、その分だけ同意を求めます。

**補足: この宣言だけでは、強制にはなりません。**
スコープを書いているのはエージェントのコードなので、コードを変えれば広い権限も要求できます。
OBO の説明にも、要求を認めるかは [認可サーバーが最終的に判断する](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/on-behalf-of-token-exchange.html)とあります。
IdP に登録したクライアントのほうでも、許可するスコープを絞っておきます。

## 4. 保管庫が分かれておらず、失効もできない

**全ユーザーのトークンを `user_id` だけをキーにした 1 つの表に入れ、期限も 24 時間と長い** パターンです。
ユーザーが退職して IT 部門が Okta のアカウントを止めても、エージェントは手元のトークンで最大 24 時間動き続けます。

元の記事が挙げている対策は次のとおりです。

- エージェント、ユーザー、アクセス先の組み合わせごとにトークンを分けて保管する (AgentCore では **Token Vault**)
- アクセストークンの期限を 5〜15 分にする
- すぐに止めたいときは、`GetResourceOauth2Token` を `forceAuthentication: true` で呼ぶ。保管されているリフレッシュトークンが消え、認証のやり直しになる

**補足: この項目は、設計するときに特に注意が必要です。**

- **期限を決めるのは IdP です。** AgentCore を使えば 5〜15 分になるわけではありません。[公式ドキュメント](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/identity-authentication.html)では、アクセストークンは 1〜2 時間のことが多く、リフレッシュトークンは約 30 日と説明されています
- **社内の IdP を止めても、SaaS のトークンは残ることがあります。** SaaS 自身が発行したリフレッシュトークンは、社内の IdP とは別に管理されているためです。アクセス先の側でも取り消します
- **発行済みのアクセストークンは、期限まで使えることがあります。** `forceAuthentication` で消えるのは、保管されているリフレッシュトークンです
- **テナントごとの KMS キー** も対策に挙がっていますが、[ドキュメント](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/identity-data-encryption.html)で確認できたのは、Token Vault に対してキーを設定する方法だけでした

元の記事は、退職のイベントを受けた Lambda から `forceAuthentication: true` で呼ぶ仕組みも勧めています。
ただし、この API には、そのユーザーと結び付いたトークンが必要です。
Runtime や Gateway が管理する ID では、そのトークンを [直接取得することはできません](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/get-workload-access-token.html)。
本人がいない状態で Lambda から呼べるかは、ドキュメントからは判断できなかったので、採用する前に検証が必要です。

## 5. ユーザーがいなくても使える、常設の権限

**ユーザーのデータに、エージェント自身の権限 (M2M) でいつでもアクセスできる** パターンです。

元の記事の例では、分析用のエージェントが `HR.Read.All` を常に持っていて、午前 3 時に給与データを読みます。
監査ログに残るのは「agent-xyz が人事 API を呼んだ」ことだけで、誰のための操作だったのかは分かりません。

対策は 2 つあります。

1. **M2M をやめて OBO にする**: ユーザーの JWT がなければ、アクセス先のトークンも手に入らない
2. **ポリシーで条件を付ける**: AgentCore の Policy を Gateway に付け、Cedar という言語で許可する条件を書く

次の例は、人事の分析担当者が、決まった時間帯に問い合わせることだけを許可します。
元の記事のポリシーに、公式ドキュメントの例にならって `hasTag` の確認を加えました。

```cedar
permit(
  principal is AgentCore::OAuthUser,
  action == AgentCore::Action::"HRTool___query_records",
  resource == AgentCore::Gateway::"arn:aws:bedrock-agentcore:us-east-1:123456789012:gateway/my-gateway"
)
when {
  principal.hasTag("role") &&
  principal.getTag("role") == "hr-analyst" &&
  duration("8h") <= context.system.now.toTime() &&
  context.system.now.toTime() <= duration("18h")
};
```

許可する条件に合わなければ、既定で拒否されます。
時刻は [UTC だけ](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/example-policies-time-based.html)なので、この例は日本時間では 17 時から翌 3 時になります。
日本の 9 時から 18 時にしたいなら、`0h` から `9h` と書きます。

「上司の承認が済んでいること」のように、それまでの操作を条件にしたいときは、[temporal policies](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/policy-temporal.html) という機能も使えます。

**補足: `OAuthUser` だけでは、M2M を締め出せないことがあります。**
元の記事は、M2M の呼び出しは `AgentCore::IamEntity` になるので拒否される、と説明しています。
しかし [公式ドキュメント](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/policy-scope.html)では、どちらになるかは **Gateway の認証方式** で決まります。

| Gateway の認証方式 | principal の種類 |
|---|---|
| IAM | `AgentCore::IamEntity` |
| OAuth (JWT) | `AgentCore::OAuthUser` |

そうすると、OAuth の Gateway に Client Credentials で取得した JWT を送った場合も、`OAuthUser` になると読めます。
この例で実際に効いているのは、`role` の確認のほうです。
ユーザーのトークンにしかないクレームを、必ず条件に入れておきます。

もう 1 つの抜け道は、`GetWorkloadAccessTokenForUserId` です。
JWT の代わりにユーザー ID の文字列を渡せる API で、その文字列が本人のものかは検証されません。
JWT を必ず使う構成なら、[IAM で明示的に拒否する](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/get-workload-access-token.html)ことが推奨されています。

なお、M2M が悪いわけではありません。
特定のユーザーに関係しない処理なら、エージェント自身としてアクセスするのが自然です。
その場合の身元の示し方は、[WAG の記事](/2026/12/workload-authorization-grant/)で整理しています。

## 6. エージェント間の、際限のない委任

**エージェント A が、自分の権限を丸ごとエージェント B に渡してしまう** パターンです。
委任が 2 回、3 回と続くと、S3 を読むだけのはずのエージェントが、本番データベースに書き込めるようになります。

対策は、委任の境目ごとに権限を確認し、減らすことです。

- **Policy**: Cedar のポリシーで、許可する操作を明示する
- **Gateway interceptors**: Gateway の前後で Lambda を動かし、エージェントごとに使えるツールを絞ったり、個人情報を伏せたりする

**補足: 効くのは Gateway を通る呼び出しだけです。**

- エージェントがツールや別のエージェントを直接呼べると、どちらの対策もすり抜けられる。[Gateway を迂回させない設定](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/gateway-target-http-runtime.html#gateway-target-http-runtime-source-validation)も必要になる
- interceptor は、1 つの Gateway につき [リクエスト用とレスポンス用を 1 つずつ](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/gateway-interceptors.html)しか設定できない。標準ではヘッダーが渡されないので、JWT を見て判断するなら `passRequestHeaders` を有効にし、トークンをログに出さないよう気を付ける
- temporal policies が複数のエージェントをまたいで働くのは、[同じアカウントの同じリージョンの中だけ](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/policy-session-based-temporal.html)

## 静的な設定だけでは半分

6 つに共通するのは、**静的な設定だけで終わらせている** ことだと元の記事は指摘しています。

| 静的な設定 | それだけでは分からないこと |
|---|---|
| IAM の実行ロール | 今それを使ってよい場面か |
| OAuth クライアントの登録 | このリクエストに、その権限が必要か |
| スコープの定義 | 委任した先で、権限を減らせているか |
| IdP との信頼関係 | そのトークンは、今のセッションのものか |

静的な設定が答えるのは「誰が何にアクセスできるか」です。
「**今、この条件で、アクセスしてよいか**」は、リクエストのたびに判定するしかありません。
AgentCore では、Policy、interceptor、トークンの交換がこの役割を受け持ちます。

どれも AWS だけの考え方ではありません。
別の基盤で動かす場合も、エージェントとツールの間に判定する場所を 1 つ置くという設計は、そのまま使えます。

## 監視: 「何も出ていない」ことの意味

監視で目指すのは、次の問いにログから答えられる状態です。

> どのエージェントが、誰のために、どのツールを、どんな引数で呼び、どのポリシーで判定され、結果はどうなったか

元の記事で一番参考になったのは、**ログに出ていないものを手がかりにする** という視点でした。

| ログにないもの | 考えられること |
|---|---|
| ポリシーによる拒否が 1 件もない | 許可が広すぎる。または、ポリシーが Gateway に付いていない |
| エージェントが複数あるのに、ID が 1 種類しか出てこない | 資格情報を共有している |
| ユーザーと結び付いたトークンの取得や、OBO の記録がない | ユーザーのデータに M2M でアクセスしている |
| 退職や異動のあとに、トークンを消した記録がない | 期限が切れるまで、アクセスが残っている |
| 委任が起きているのに、interceptor のログがない | 権限を減らせているか、確認できていない |

これに加えて、Policy が `ENFORCE` から `LOG_ONLY` に変わったのに通知がない状態も、危険な兆候として挙げられています。
`LOG_ONLY` では判定を記録するだけで、何も止めません。

拒否が 0 件でも、正常に動いているだけの可能性はあります。
拒否されるはずの呼び出しをわざと試し、記録が残ることを確かめておけば区別できます。

### 補足: どこを見ればよいか

元の記事では、ポリシーの判定は CloudWatch Logs に出ると説明されています。
ただし、**Gateway のアプリケーションログには出ません**。
[公式ドキュメント](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/observability-policy-metrics.html)で確認した場所は次のとおりです。

| 見たいもの | 場所 | 有効化 |
|---|---|---|
| 許可と拒否の件数 | CloudWatch メトリクスの `AllowDecisions` と `DenyDecisions` | 不要 |
| 1 件ごとの判定と、決め手になったポリシー | CloudWatch Logs の `aws/spans` | Gateway のトレースを有効にする |
| 誰のために、どのエージェントがトークンを取得したか | [同じく `aws/spans`](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/observability-identity-metrics.html) | ID または Credential Provider の observability を有効にする |
| `LOG_ONLY` への変更 (`UpdateGateway`) | CloudTrail の管理イベント | 不要 |

CloudTrail でトークンの取得まで追うなら、データイベントの設定も確認してください。
エージェントの ID や Token Vault は [データイベントの対象](https://docs.aws.amazon.com/awscloudtrail/latest/userguide/logging-data-events-with-cloudtrail.html)に含まれ、データイベントは標準では記録されません。

`UpdateGateway` の権限があれば、`LOG_ONLY` への変更だけでなく、[ポリシーを丸ごと外すこともできます](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/policy-enforcement-modes.html)。
通知を設定するだけでなく、権限を持つ人も絞っておきます。

## どこから手を付けるか

元の記事に、取り組む順番は書かれていません。
すでに動いているエージェントがあるなら、次の順が進めやすいと思います。

1. **分類する**: エージェントを一覧にして、L0 から L3 のどれかを決める
2. **ID を分ける**: エージェントごとに専用の ID を割り当てる。ここができていないと、ログを見ても誰の操作か分からない
3. **共有の秘密情報と、広すぎるスコープをなくす**: 漏れたときの被害を小さくできる
4. **ユーザーのデータへのアクセスを OBO か 3LO に変える**: IdP の対応を確認しながら進める
5. **`LOG_ONLY` でポリシーを試し、`ENFORCE` にする**: 業務を止めずに、想定外の拒否を見つけられる
6. **監視を作る**: 拒否の件数、ID の種類、`UpdateGateway` から始める

## まとめ

- エージェントは、ユーザーになりすますのではなく、自分の ID を持ってユーザーの代理をする
- 6 つのアンチパターンは、トークンを「受け取る」「保管する」「渡す」のどこかで起きる
- 静的な設定に加えて、リクエストのたびに判定する仕組みを置く
- 「拒否が 0 件」のような静けさも、異常の手がかりとして見る
- AgentCore は多くの部分を引き受けてくれるが、IdP の設定、IAM での絞り込み、Gateway を迂回させないことは、使う側の仕事として残る

元の記事には、OBO の流れや多層防御の図、監視のために自分で作る仕組みの一覧も載っています。
AgentCore を使う予定がある人は、あわせて読んでみてください。
