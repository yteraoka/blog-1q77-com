---
title: "Lambda MicroVMs と AgentCore Runtime は何が違い、どう使い分けるのか"
date: 2026-12-25T21:00:00+09:00
draft: false
tags: ["AWS", "Lambda", "AgentCore", "microVM", "AI Agent"]
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  AWS Lambda MicroVMs と Amazon Bedrock AgentCore Runtime は、どちらもセッションごとに専用の microVM を用意するサービスで、違いが分かりにくい。
  公式ドキュメントと料金表をもとに、状態の残り方、認証、料金、リージョンなどの違いと、どちらを選べばよいかを図で整理する。
---

AWS には、セッションごとに専用の microVM を用意してくれるサービスが 2 つあります。
[AWS Lambda MicroVMs](https://docs.aws.amazon.com/lambda/latest/dg/lambda-microvms-guide.html) と [Amazon Bedrock AgentCore Runtime](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/agents-tools-runtime.html) です。
どちらも 1 台の microVM を最長 8 時間動かせて、AI エージェントの話題でよく名前が挙がります。

「何が違うのか」「どちらを使えばよいのか」が気になったので、次の 2 つの記事を出発点に、公式ドキュメントと料金表を調べました。

- [Lambda MicroVMs vs AgentCore Runtime: When to Use Each for Production Agents](https://gerardo.dev/en/lambda-microvms-vs-agentcore-runtime.html) (2026 年 7 月公開、11 月更新)
- [Lambda MicroVMs vs AgentCore Runtime: The Sandbox or the Agent Host](https://blogs.abhipanseriya.dev/blog/lambda-microvms-vs-agentcore-runtime) (2026 年 12 月公開)

先に結論を書いておきます。

- **AgentCore Runtime は「エージェントを動かす場所」**。セッションの振り分けや利用者の認証を AWS に任せられる
- **Lambda MicroVMs は「1 台ずつ貸し出せる隔離された VM」**。OS の中を自由に使え、メモリごと休止して再開できる。その代わり、どの利用者にどの VM を渡すかは自分で管理する
- 選ぶときは、**その環境で誰が書いたコードを動かすのか** を考える。自分が用意したエージェントなら AgentCore Runtime、利用者や AI が書いたコードなら Lambda MicroVMs
- エージェントが書いたコードを実行するなら、両方を組み合わせて **環境を分ける**
- 機能の差は 2026 年の後半にかなり縮まった。x86 対応やスナップショットからの起動は、もう違いではない

> この記事は、2026 年 12 月 25 日の時点の公式ドキュメントと料金表を読んでまとめたものです。
> 実際に環境を作って動作を確認したものではありません。
> どちらも変化が速いサービスなので、採用するときは最新のドキュメントを確認してください。

## 一番の違いは、AWS がどこまで面倒を見るか

{{< figure src="responsibility.svg" alt="Lambda MicroVMs と AgentCore Runtime の担当範囲の比較図。Lambda MicroVMs では、アプリケーション、セッションの振り分け、利用者の認証、起動・休止・終了、コンテナの中身を自分が担当し、microVM とホストだけを AWS が担当する。AgentCore Runtime では、アプリケーションとコンテナの中身を自分が担当し、セッションの振り分け、利用者の認証、起動と終了、microVM とホストを AWS が担当する。" >}}

AgentCore Runtime では、エージェントを一度デプロイすれば、あとはセッション ID を付けて呼び出すだけです。
初めて見る ID なら新しい microVM が起動し、同じ ID なら同じ microVM に届きます。
利用者の認証には IAM か OAuth を設定でき、MCP や A2A などのプロトコルにも対応しています。

Lambda MicroVMs にはこの仕組みがありません。
`run-microvm` を呼ぶたびに VM が 1 台起動し、その VM 専用の URL が返ってきます。
[ドキュメントにも](https://docs.aws.amazon.com/lambda/latest/dg/microvms-launching.html)、1 つの URL から複数の VM へ負荷分散する機能はないと書かれています。
どの VM が誰のものかを記録し、接続用のトークンを発行し、使い終わったら片付けるところまで、自分で作ります。

Yan Cui 氏は、この関係を [Fargate と EC2 に例えています](https://theburningmonk.com/2026/06/what-you-need-to-know-about-lambda-microvms)。
AgentCore Runtime が Fargate で、Lambda MicroVMs が EC2 です。

なお、名前に Lambda と付いていますが、Lambda 関数とは別物です。
イベントを受け取って動くハンドラーはなく、HTTP サーバーなどを入れた VM を起動して使います。

## 待っている間に、何が残るか

機能の面で一番大きな違いは、使っていない間の扱いです。

{{< figure src="lifecycle.svg" alt="セッションの続き方の比較図。Lambda MicroVMs は、実行と休止を繰り返しても同じ 1 台が続き、メモリとディスクが保持されるが、休止中も含めて最長 8 時間で終了し、すべて消える。AgentCore Runtime は、既定で 15 分待機が続くと microVM が停止してメモリは消えるが、同じセッション ID で呼び出すと新しい microVM が起動する。セッションストレージに置いたファイルは引き継がれる。" >}}

**Lambda MicroVMs は、メモリとディスクを丸ごと残して休止できます。**
再開すると、動いていたプロセスも開いていたファイルもそのままです。
休止中は計算の料金がかからず、スナップショットの保存料金だけになります。
ただし、寿命は休止中の時間も含めて最長 8 時間です。
8 時間を過ぎると、休止中でも消えます。

**AgentCore Runtime の microVM は、待機が続くと終了し、メモリの内容は消えます。**
待機時間の上限は既定で 15 分、設定すれば 8 時間まで延ばせます。
一方で、[セッション自体は有効なまま](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/runtime-sessions.html)です。
翌日に同じセッション ID で呼び出すと、新しい microVM が起動し、8 時間の上限も数え直しになります。
残したいものは、次のような場所に置きます。

- ファイル: [セッションストレージ](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/runtime-filesystem-configurations.html) (プレビュー、1 GB まで、14 日間使わないと消える)、S3、EFS など
- 会話の履歴など: AgentCore Memory

つまり、「昼休みから戻ったら、開発サーバーが動いたまま」を実現するのが Lambda MicroVMs です。
「数日後に会話の続きができる」は、AgentCore Runtime のほうが簡単です。

この差は、今後縮まる可能性があります。
AWS は [9 月のブログ](https://aws.amazon.com/jp/blogs/machine-learning/the-new-agentcore-runtime-elastic-optimized-and-consistently-fast-starts/)で、メモリのスナップショットを使ったセッションの休止と再開を、AgentCore Runtime の今後の機能として挙げています。

### 「使っていない」の判定も違う

バックグラウンドで処理を続けるときは、判定方法の違いに注意が必要です。

- **Lambda MicroVMs**: VM の URL への **通信がない** と、使っていないとみなす。中で重い処理をしていても、自動休止を設定していれば休止する。非同期の処理では、自動休止を切るか、時間を長めにする
- **AgentCore Runtime**: `/ping` への応答で判定する。処理中に `HealthyBusy` を返していれば、待機時間の上限を過ぎても終了しない

## 比較表

AgentCore Runtime には、EC2 で動かす [Instances](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/runtime-instances-how-it-works.html) という種類もあります。
この表では、標準の microVM で、新規作成時の既定になったプラットフォームバージョン V2 を比べています。

| | Lambda MicroVMs | AgentCore Runtime (microVM、V2) |
|---|---|---|
| 主な用途 | 利用者や AI が書いたコードの実行環境 | AI エージェントやツールの実行環境 |
| 1 台の寿命 | 最長 8 時間 (休止中も含む) | 最長 8 時間。セッションはその後も続く |
| 使っていないとき | 休止。メモリとディスクを保持 | 終了。メモリは消える |
| 接続方法 | VM ごとの URL。HTTP/2、WebSocket、gRPC、SSE | `InvokeAgentRuntime` API。セッションごとの URL も使える |
| 認証 | VM とポートを限定した、期限付きのトークン | IAM または OAuth (JWT) |
| 利用者とセッションの紐付け | 自分で管理 | JWT などで利用者を識別できれば、他人からのアクセスを拒否 |
| エージェント向けのプロトコル | なし | MCP、A2A、AG-UI |
| 1 台の大きさ | 基準 0.5〜8 GB。一時的に最大 16 vCPU / 32 GB | 既定 2 vCPU / 8 GB。設定すれば一時的に最大 8 vCPU / 32 GB |
| ディスク | 最大 128 GB | 最大 32 GB |
| OS の権限 | すべての Linux capabilities を付与できる | root での実行や FUSE などのマウントは可能 |
| 作れるペース (既定) | 毎秒 5 台 | 毎秒 25 セッション |
| CPU | Arm / x86 | Arm / x86 |

V2 の AgentCore Runtime は、Lambda MicroVMs と同じように、初期化済みのスナップショットから起動します。
そのため、共通の注意点もあります。
イメージを作るときに生成した乱数や ID は、すべての microVM で同じ値になります。
秘密の値や ID は、起動した後に作る必要があります。

### 半年前の記事との違い

Lambda MicroVMs は 2026 年 6 月に登場したサービスで、比較記事の多くはその直後に書かれています。
次の点は、すでに変わっています。

| よく見る説明 | 現在 |
|---|---|
| どちらも Arm だけ | どちらも 11 月に x86 に対応 |
| Lambda MicroVMs は 5 リージョンだけ | 21 リージョン |
| AgentCore Runtime は 2 vCPU / 8 GB まで | 最大 8 vCPU / 32 GB。Instances ならさらに大きくできる |
| AgentCore Runtime は 8 時間まで | Instances なら 14 日まで |
| AgentCore Runtime ではファイルシステムをマウントできない | V2 なら FUSE、ループバック、NFS をマウントできる |
| AgentCore Runtime ではエージェント以外のポートに接続できない | 10 月から、セッションごとの URL で接続できる (ポートは 8000〜12000) |

## 料金は、待ち時間の使い方で決まる

AgentCore Runtime には、2 つの料金体系があります。

- **従量** (既定): 実際に使った CPU とメモリの分だけ。LLM の応答を待っている間は、CPU の料金がほぼかからない
- **確約ベースライン**: 基準の大きさを決めて、セッションが終わるまで払う。単価は従量より安い

Lambda MicroVMs は後者に近く、動いている間は基準の大きさの分を払います。
確約ベースラインと Lambda MicroVMs では、基準を超えて使った分は、使った時間だけ追加になります。

東京リージョンの Arm の単価です。
[Lambda](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AWSLambda/current/ap-northeast-1/index.json) と [AgentCore](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AmazonBedrockAgentCore/current/ap-northeast-1/index.json) の料金データから、1 時間あたりに換算しました。

| | vCPU (1 時間) | メモリ (1 GB、1 時間) |
|---|---|---|
| Lambda MicroVMs | $0.1161 | $0.0154 |
| AgentCore Runtime 確約ベースライン | $0.0997 | $0.0132 |
| AgentCore Runtime 従量 | $0.1276 | $0.0169 |

バージニア北部では、Lambda MicroVMs と確約ベースラインの単価は同じです。
AgentCore Runtime は東京でも同じ単価なので、**東京では Lambda MicroVMs のほうが約 16% 高く** なります。

この単価で、2 つの使い方を試算しました。
どちらも、メモリを 2 GB、処理中は CPU を 1 vCPU 使う想定です。

| 使い方 | Lambda MicroVMs (基準 2 GB / 1 vCPU) | AgentCore Runtime (従量) |
|---|---|---|
| **ほぼ待ち時間のエージェント**<br>10 分のうち、CPU を使うのは 1 分 | $0.028 | **$0.008** |
| **長い休憩を挟む開発環境**<br>8 時間のうち 2 時間使い、6 回休止する | $0.38 | $0.34〜$0.53 |

Lambda MicroVMs の金額には、2 GB のスナップショットの読み書きと、休止中の保存料金を含めています。
イメージの保存料金やデータ転送、AgentCore のコンテナイメージの保存料金は含めていません。

1 つ目では、LLM を待つ時間が長いほど AgentCore Runtime が有利です。
数秒から数十秒の待ち時間のたびに VM を休止するのは現実的ではなく、待っている間も基準の分を払うことになります。
基準を最小の 0.5 GB にして、足りない分を追加で払う形にしても約 $0.015 で、従量の 2 倍ほどです。

2 つ目は、金額ではほとんど差がつきません。
AgentCore Runtime の金額に幅があるのは、使っていないメモリがどれだけ回収されるかで変わるためです。
V2 では、120 秒使われなかったメモリは自動で回収され、課金の対象から外れます。
なお、この使い方では、待機時間の上限を延ばして microVM を起動したままにしています。
この場合は料金より、必要な機能で選んでよさそうです。

## コードを動かす環境を分ける理由

「AgentCore Runtime も専用の microVM で動くなら、エージェントが書いたコードもそこで実行すればよいのでは」という疑問が浮かびます。
気をつけたいのは、**隔離されるのはセッションの間であって、microVM の中ではない** ことです。

[AgentCore Runtime のセキュリティの説明](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/runtime-security-best-practices.html)には、microVM の中で動くコードは、メタデータのエンドポイントから実行ロールの認証情報を取得できると書かれています。
エージェントにデータベースや S3 を使う権限を渡していれば、同じ microVM で動かしたコードも、その権限を使えてしまいます。
プロンプトインジェクションで悪意のあるコードを書かされた場合も同じです。

実行する環境を分ければ、渡す権限も分けられます。
Lambda MicroVMs では、実行ロールを付けずに VM を起動できます。
その VM から AWS のサービスは使えません (CloudWatch へのログの出力も止まります)。
ただし、外部への通信は標準で許可されています。
宛先を絞るには、VPC を経由させて自分で制御します。

## どちらを選ぶか

{{< figure src="how-to-choose.svg" alt="選び方のフローチャート。自分が用意したエージェントを動かすなら AgentCore Runtime の microVM、1 台を 8 時間より長く動かす場合や GPU、特権での Docker が必要な場合は AgentCore Runtime の Instances。利用者や AI が書いたコードを動かすなら、Python、JavaScript、TypeScript を実行できれば十分な場合は AgentCore Code Interpreter、それ以外は Lambda MicroVMs。両方あるなら組み合わせる。" >}}

### AgentCore Runtime が向いているもの

- 社内の問い合わせ対応など、利用者がエージェントと会話するサービス
- LLM や外部 API の応答を待つ時間が長い処理
- MCP サーバーや A2A エージェントの公開
- 既存の IdP でログインした利用者だけに使わせたいもの

VM の管理を自分でしたい理由がなければ、エージェントはこちらから始めるのがよいでしょう。

### Lambda MicroVMs が向いているもの

- ブラウザで使う開発環境やノートブックなど、利用者ごとに 1 台渡すサービス
- AI が書いたコードの build やテスト
- 利用者のコードを動かす CI/CD や脆弱性スキャン
- パッケージの追加や Docker の利用など、OS を自由に使いたいもの
- エージェントと関係のないもの

Docker については、公式ドキュメントに手順は見当たりませんでしたが、[公開当日に動かした人の報告](https://theburningmonk.com/2026/06/what-you-need-to-know-about-lambda-microvms)が紹介されています。
外向きの UDP が標準で塞がれていて、コンテナの中で名前解決に失敗するので、設定が必要だそうです。

### 両方を組み合わせる

コーディングエージェントのように、考える部分とコードを実行する部分の両方があるなら、組み合わせます。

1. AgentCore Runtime でエージェントを動かす
2. コードを実行するときに、エージェントのツールが Lambda MicroVM を起動する
3. VM の中でコードを実行し、結果だけをエージェントに返す
4. 続きがあれば休止、なければ終了する

エージェントを動かす場所は、AWS でなくてもかまいません。
[Claude Managed Agents](https://docs.aws.amazon.com/lambda/latest/dg/microvms-integrations-claude-managed-agents.html) や OpenAI Agents API、Cursor のエージェントから、Lambda MicroVMs を実行環境として使う手順が公式ドキュメントにあります。

短い Python を実行できれば十分なら、[AgentCore Code Interpreter](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/code-interpreter-tool.html) という選択肢もあります。
主要なライブラリが入った環境がすでに用意されていて、イメージを作る必要がありません。

## 日本で使うときのリージョン

東京リージョンでは、どちらも使えます。
大阪リージョンで使えるのは、**Lambda MicroVMs だけ** です。
[AgentCore の対応リージョンの表](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/agentcore-regions.html)に、大阪はありません。

Lambda MicroVMs は、[11 月 20 日の発表](https://aws.amazon.com/about-aws/whats-new/2026/11/aws-lambda-microvms-7-regions)で大阪を含む 7 リージョンが追加され、合計 21 になりました。
[8 月の発表](https://aws.amazon.com/about-aws/whats-new/2026/08/lambda-microvms-5-additional-regions)では合計 10 だったので、足すと 17 で、数が合いません。
Lambda の料金データを全リージョン分調べると、Lambda MicroVMs の料金が載っているのは、ちょうど 21 リージョンでした。
差の 4 つは、香港、スペイン、マレーシア、タイのようです。

## まとめ

- どちらもセッションごとに専用の microVM を使う。違うのは、AWS がどこまで管理するか
- 自分が用意したエージェントは AgentCore Runtime、利用者や AI が書いたコードは Lambda MicroVMs で動かす
- メモリごと休止して続きから再開できるのは Lambda MicroVMs。8 時間を超えてセッションを続けられるのは AgentCore Runtime
- LLM を待つ時間が長い処理では、AgentCore Runtime の従量課金が安い
- エージェントが書いたコードには、エージェントの権限を渡さない。そのために実行環境を分ける
- 半年で多くの仕様が変わったので、比較記事を読むときは書かれた日付を確認する
