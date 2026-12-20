---
title: "AWS 週間アップデートまとめ (2026-12-13〜12-19): Security Hub のコア機能が無料に、IAM Identity Center が複数 IdP に対応ほか"
date: 2026-12-20T09:10:00+09:00
draft: false
tags: ["AWS", "Security Hub", "IAM", "Aurora DSQL"]
image: cover.png
author: "@yteraoka"
categories:
  - "AWS 更新まとめ"
description: |
  2026-12-13〜12-19 の AWS アップデートまとめ。Security Hub のコア機能が追加料金なしになり、IAM Identity Center の複数 IdP 対応や
  組織をまたぐアクセス委任（CODA）、Aurora DSQL のトリガーと 3 リージョンのアクティブ構成など、ガバナンスとデータベースの更新が目立つ週でした。
---

対象期間: 2026-12-13 〜 2026-12-19（日本時間）

AWS の [What's New](https://aws.amazon.com/new/) に掲載された発表をもとにまとめています。日付は日本時間に換算したものです。

## 今週のアップデートの特徴

発表は約 100 件で、12/14（月）〜12/19（土）の朝にかけて出ています。年末らしく大型の新サービスは少ないものの、既存サービスの使い勝手に効く更新が多い週でした。

- **セキュリティとアイデンティティの「管理のしやすさ」が前進。** Security Hub のコア機能（検出結果の集約、ダッシュボード、自動化ルールなど）が追加料金なしになりました。IAM Identity Center は 1 つのインスタンスに外部 IdP を最大 3 つつなげるようになり、IAM には MSP や中央の IT チーム向けに、組織をまたいでアクセスを委任する CODA（Cross Organization Delegation and Access）が登場しています。
- **Aurora DSQL の機能追加が続く。** PostgreSQL のトリガー、セーブポイント、3 リージョンすべてで読み書きできるマルチリージョン構成、メルボルン・シドニーでのマルチリージョン対応が出ました。PostgreSQL 互換としての機能の穴が着実に埋まってきています。
- **データベース運用の手間を減らす変更。** RDS ではスナップショットからの復元やリードレプリカの作成時に暗号化の有無や KMS キーを変更できるようになり、他アカウントから共有されたスナップショットをコピーせずに直接復元できるようになりました。DynamoDB は、データの入った既存のテーブルをマルチリージョン強整合性（MRSC）のグローバルテーブルに変換できるようになっています。
- **コンテナ・サーバーレスの細かな改善。** EKS のクラスタイベントの EventBridge 連携、EKS Auto Mode のカスタム CoreDNS、ECS Managed Instances の EBS 設定、Lambda レイヤーのタグによるアクセス制御などが出ています。
- **Bedrock はリージョン内推論の拡大。** Claude Opus 5.5 がソウル、Claude Sonnet 5.5 / Haiku 5.5 がロンドンでリージョン内推論に対応し、Claude Haiku 5.5 はインドのクロスリージョン推論でも使えるようになりました。

## ⚠️ 既存リソースへの影響・注意点

- **⚠️ AWS のサービス提供終了・新規受付終了の予告（12/15）**
  「AWS Service Availability Updates」として、次の機能の終了スケジュールが発表されました。利用している場合は、リンク先のページで推奨される移行先を確認して計画を立てましょう。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-service-availability-updates/)）
  - **Amazon Data Firehose の配信先としての Snowflake**: 新規の利用受付は 2027-01-14 まで、2027-12-15 にすべての利用者が使えなくなります。Firehose 自体は引き続き提供されます。（[ドキュメント](https://docs.aws.amazon.com/firehose/latest/dev/firehose-snowflake-end-of-support.html)）
  - **AWS Data Exchange**: 2028-02-28 にすべての利用者が使えなくなります。（[ドキュメント](https://docs.aws.amazon.com/data-exchange/latest/userguide/data-exchange-end-of-support.html)）
  - **Amazon Chime SDK Voice Connector の発信者名表示（CNAM）**: 新規の利用受付は 2027-01-14 まで、2028-01-15 に提供終了です。（[ドキュメント](https://docs.aws.amazon.com/chime-sdk/latest/ag/optimize-outbound-calling.html)）
  - **AWS Transform MGN のエージェントレスレプリケーション**: 2027-12-15 に提供終了です。MGN 自体は引き続き提供されます。（[ドキュメント](https://docs.aws.amazon.com/mgn/latest/ug/mgn-agentless-replication-end-of-support.html)）
  - **Amazon Chime SDK Voice Analytics**: 2026-12-15 でサポートが終了し、すでに使えなくなっています。
- **⚠️ Payment Threshold: クレジット / デビットカード払いのアカウントでカードの仮押さえが入るように（12/18）**
  カード払いの対象アカウントごとに、AWS がその月に利用できる金額の上限（Payment Threshold）を設定します。利用額がこの上限に達するとメールで通知があり、数日後に上限額と同じ金額でカードに一時的なオーソリ（仮押さえ）が入ります。請求ではなく、確認が済めば解除されますが、銀行側で利用可能額が戻るまで数日かかることがあります。**確認が繰り返し失敗すると、新しいリソースの起動や利用量の拡大、新しいアカウントの紐付けがブロックされる**ので、カード払いの検証用アカウントなどでは、Billing コンソールの Payments ページで上限額を確認しておくと安心です。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/11/aws-payment-threshold/)）
- **AWS Security Hub: コア機能が追加料金なしに（12/16）**
  料金面ではプラスの変更です。これまで Essentials プランが必要だった Security Hub の基本機能が無料で使えるようになりました。すでに Essentials を使っている場合はプランがそのまま維持されます。詳しくは下の Security Hub の節を参照してください。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/security-hub-core-capabilities-no-cost/)）
- **参考: コストデータの配信タイミングを選べるように（12/15）**
  Billing and Cost Management の設定に「Prioritize timeliness」が追加され、CUR と FOCUS エクスポートへのデータ配信を早められるようになりました（コストの 95% が利用から 14 時間以内に届き、ブレンドレートやコスト配分タグなどは通常 24 時間以内に後追いで届く）。従来の挙動は「Prioritize consistency」として残ります。**2026-12-11 以降に初めて Cost Explorer を有効にした新しい支払いアカウント・スタンドアロンアカウントは、Prioritize timeliness が初期設定になります。** タグやコストカテゴリが揃っている前提で集計している場合は、この設定を確認しておきましょう。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/14/cost-data-delivery-preference/)）
- **参考: データベースのマイナーバージョン・パッチ**
  RDS for MariaDB で 10.11.20 / 11.4.14 / 11.8.10 / 12.3.4 が使えるようになりました（12/17）。AWS は CVE 修正を取り込むためにアップグレードを推奨しています（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-rds-mariadb-community-versions/)）。RDS for Oracle の 2026 年 12 月の Monthly Recommended Patch も出ています（12/18、[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/rds-oracle-december-2026-mrp/)）。

## AWS Security Hub / IAM

- **Security Hub のコア機能が追加料金なしに（12/16）**: GuardDuty、Inspector、Security Hub CSPM、Macie の検出結果を OCSF 形式で集める機能、アカウントやリージョンをまたいだ集約、サマリーダッシュボード、自動化ルール、Jira Cloud / ServiceNow へのチケット作成が、Essentials プランなしで使えるようになりました。検出結果を生成する各セキュリティサービスの料金は引き続きかかります。攻撃経路を相関させた露出の検出結果、修復プラン、リソースや AI のインベントリ、SBOM、ネットワークスキャン、未使用アクセスの検出結果、Azure・Google Cloud 連携は引き続き Essentials の機能です（アカウント・リージョンごとに 30 日の無料トライアルあり）。Security Hub が使える全商用リージョンが対象です。とりあえず検出結果を 1 か所に集めたいだけなら、コストを気にせず有効化しやすくなりました。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/security-hub-core-capabilities-no-cost/)）
- **IAM Identity Center が外部 IdP を最大 3 つまで接続可能に（12/16）**: これまで 1 インスタンスにつき外部 IdP は 1 つだけでした。今後は SAML 2.0 の IdP（Okta、Microsoft Entra ID、Ping Identity など）を最大 3 つつなげ、それぞれの IdP が自分のユーザーとグループを SCIM でプロビジョニングします。IdP を追加しても既存の IdP のユーザーのサインイン方法は変わりません。前提として、ID ソースが SCIM プロビジョニング付きの外部 IdP になっている必要があります。子会社や買収した会社の IdP を統合したい場合や、パートナー企業に自社の IdP 経由でアクセスしてもらいたい場合に使えます。デフォルトで有効な 17 の商用リージョンで、追加料金はありません。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/iam-identity-center-multiple-idps/)）
- **IAM: Cross Organization Delegation and Access（CODA）（12/17）**: AWS パートナーや MSP、中央の IT チームが、顧客の複数アカウントを管理するための仕組みです。提供側がアカウント・OU・組織単位でアクセスを申請し、顧客は要求された権限と終了日を 1 画面で確認して承認します。IAM ロールは CODA が展開し、エンジニアやエージェントは個人の ID に紐づいた短期の認証情報を受け取ります。顧客側の CloudTrail には、提供者・委任・セッションごとの人またはエージェントが記録され、顧客はいつでも自分のコンソールからアクセスを取り消せます。オプトイン制で、使うには AWS サポートへの連絡が必要です。Business Support+、Enterprise Support などに含まれ、追加料金はかかりません（オプトインリージョンを除く全商用リージョン）。各アカウントにクロスアカウントロールを手作業で作っていた運用を置き換えられそうです。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-iam-crossorgdelegationaccess/)）
- **AWS Private CA が同期的な証明書発行に対応（12/16）**: `IssueCertificate` で `ReturnValues` に `CERTIFICATE` を指定すると、発行された証明書とチェーンが 1 回のレスポンスで返り、`GetCertificate` でのポーリングが不要になります。指定しなければ従来どおり ARN が返ります。デフォルトのクォータは変わりませんが、引き上げを申請してより高いリクエストレートを使えるようになりました。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/private-ca-synchronous-issuance/)）
- **AWS WAF が匿名化された接続元の IP カテゴリラベルを付与（12/18）**: レジデンシャルプロキシ、オープンプロキシ、VPN、Tor ノードからのリクエストに自動でラベルが付き、提供事業者が分かる場合は事業者名のラベルも付きます。Anonymous IP マネージドルールグループより細かく、対象も広いとされています。ラベル自体はリクエストの扱いを変えないので、ログイン画面ではレジデンシャルプロキシをレート制限する、といったカスタムルールと組み合わせて使います。中東（バーレーン）を除くリージョンで、追加料金はありません。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-waf-ip-category-labels/)）
- そのほか、WAF（12/17、[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-waf-detects-agentic-frameworks/)）と Network Firewall（12/15、[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-network-firewall-agentic-offensive-frameworks)）が、AI エージェントを使った攻撃フレームワーク（Agentic Offensive Framework）のインフラを検出できるようになりました。

## Amazon Aurora DSQL / Aurora / RDS

- **Aurora DSQL が 3 リージョンのアクティブ構成に対応（12/19）**: これまでのマルチリージョン構成は、ピアの 2 リージョンと、暗号化されたトランザクションログだけを持つ「ウィットネス」リージョンの組み合わせでした。新しい構成では 3 リージョンそれぞれがエンドポイントとデータの完全なコピーを持ち、どのリージョンからでも強整合性で読み書きできます。構成はマルチリージョンクラスターの作成時に選びます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aurora-dsql-three-active-multi-region-cluster-peering/)）
- **Aurora DSQL が PostgreSQL のトリガーに対応（12/19）**: INSERT / UPDATE / DELETE の前後、行単位・文単位のトリガー、ビューに対する INSTEAD OF トリガー、WHEN 条件、`UPDATE OF` の列指定、遷移テーブル、トランザクション終了まで遅延できる制約トリガーが使えます。トリガー関数は PL/pgSQL で書きます。監査ログ用のテーブルへの記録など、アプリ側で書いていた処理を DB に寄せられます。追加料金はありません。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aurora-dsql-triggers/)）
- **Aurora DSQL がセーブポイントに対応（12/17）**: `SAVEPOINT`、`RELEASE SAVEPOINT`、`ROLLBACK TO SAVEPOINT` が使えるようになり、トランザクション内で一部の処理だけを取り消して続行できます。ORM がセーブポイントを使うケースでも助かりそうです。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aurora-dsql-savepoints/)）
- **Aurora DSQL のマルチリージョン構成がメルボルンとシドニーに対応（12/14）**: どちらもピアまたはウィットネスとして選べます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aurora-dsql-expands-to-two-regions/)）
- **RDS: 復元時に暗号化を変更、共有スナップショットから直接復元（12/17）**: スナップショットからの復元、ポイントインタイム復元、リードレプリカの作成で `KmsKeyId` を指定すると、暗号化されていない DB インスタンスを暗号化したり、KMS キーを変えたりできるようになりました。Blue/Green Deployments で `TargetKmsKeyId` を指定すれば、新しいキーで作ったグリーン環境に切り替えることで停止時間を短くできます。これまでは「スナップショット取得 → 新しいキーでコピー → 復元」の手順が必要でした。また、他のアカウントから共有された暗号化スナップショットを、自分のアカウントにコピーせずに直接復元できます（手動スナップショットで、カスタマーマネージドキーで暗号化され、そのキーへのアクセスが許可されていることが条件）。全エンジン、全商用リージョンと GovCloud (US) が対象です。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-rds-simplifies-encryption-changes-cross-account-snapshot-restores/)）
- **Aurora PostgreSQL のデータベースクラスターグループ（プレビュー、12/18）**: 複数のクラスターを独立させたまま 1 つのグループとして扱い、マイナーバージョンアップグレードやメンテナンス、バックアップ（グループ全体で一貫した時点への復元を含む）をまとめて行えます。サーバーレスのルーティング層が単一のエンドポイントを提供し、スキーマ・ハッシュ・剰余・プレフィックスなどのルールで、データを持つクラスターへクエリを振り分けます。テーブルやデータベースをクラスター間で移動する機能もあります。プレビューは Aurora PostgreSQL 19.0 のみで、米国東部（オハイオ）の Database Preview Environment でだけ試せます。先に Aurora MySQL 版もプレビュー公開されています。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/database-cluster-groups-aurora-postgresql-preview)）
- **RDS for Db2 が 12.1 へのメジャーバージョンアップグレードに対応（12/18）**: 11.5 から 12.1.5 以降へ、インスタンスの変更でインプレースにアップグレードできます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-rds-db2-major-version-upgrade)）
- そのほか、RDS for Db2 が CloudWatch Database Insights に対応し（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-rds-db2-cloudwatch-database-insights)）、RDS がイスタンブールとハノイの Local Zones で使えるようになりました（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-rds-local-zones-istanbul-hanoi/)）。

## Amazon DynamoDB / ElastiCache

- **DynamoDB: データ入りの単一リージョンテーブルを MRSC のグローバルテーブルに変換（12/15）**: 既存のテーブルが読み書きを続けたまま、DynamoDB が新しいレプリカにデータをコピーします。テーブルの作り直しや移行パイプライン、トラフィックの切り替えは不要です。変換後は、リージョンをまたいだ強整合性の読み込みと、確定済みの書き込みについて RPO ゼロが得られます。ただし、**変換を始めた時点から MRSC の書き込みレイテンシと強整合性読み込みのレイテンシになる**ので、変換前にアプリケーションへの影響を確かめておく必要があります。東京・大阪を含む、MRSC に対応した 15 リージョンで使えます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/dynamodb-mrsc-convert-tables-data/)）
- **ElastiCache が Valkey 9.2 に対応（12/17）**: パスの完全一致や最長プレフィックス一致に使える新しいデータ型 Path Hash、キースペースをスキャンせずにホットキーを見つける `HOTKEYS` コマンド、テキストとベクトルのランキングを融合する `FT.HYBRID` や BM25 を含む Valkey Search 1.3、条件付きで操作できる `DELEX` などが入りました。破壊的変更のないマイナーリリースで、既存の Valkey / Redis OSS クラスターをエンドポイントを変えずにインプレースでアップグレードできます。ノードベースのクラスターが対象です。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-elasticache-valkey-9-2/)）
- DynamoDB のキャッシュ機能が AWS European Sovereign Cloud で使えるようになりました。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/dynamodb-caching-eusc/)）

## Amazon EKS / ECS / AWS Lambda

- **EKS がクラスタのライフサイクルイベントを EventBridge に発行（12/15）**: クラスタの作成・更新・削除に加えて、プラットフォームバージョンの更新や Kubernetes バージョンの自動アップグレードもイベントとして届きます。EventBridge のルールを作るだけで受け取れ、追加料金はありません。自動アップグレードを Slack に通知する、といった用途で API のポーリングが不要になります。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-eks-event-notifications-eventbridge/)）
- **EKS Auto Mode がカスタム CoreDNS 設定に対応（12/14）**: ConfigMap に Corefile を書いて NodeClass から参照すると、その NodeClass のノードの CoreDNS に適用されます。オンプレミスの DNS への条件付きフォワード、キャッシュ TTL の変更、hosts エントリの追加などができます。各ノードは適用前に Corefile を検証し、不正な場合は現在の設定を維持するので、設定ミスで名前解決が止まることはありません。変更はノードを入れ替えずに反映されます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/eks-auto-mode-custom-coredns/)）
- **ECS Managed Instances で EBS データボリュームのタイプ・IOPS・スループットを設定可能に（12/17）**: キャパシティプロバイダーごとに gp2 / gp3 / io1 / io2 を選べ、IOPS は gp3 / io1 / io2、スループットは gp3 で指定できます。コンテナイメージや書き込みレイヤー、バインドマウントを置くボリュームで、指定しなければ gp3 です。インスタンスタイプを変えずに I/O 性能だけを上げたいときに使えます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/ecs-managed-instance-ebs-configuration/)）
- **Lambda レイヤーがタグによるアクセス制御に対応（12/17）**: レイヤーがレイヤーバージョンをまとめる親リソースになり、レイヤー単位でタグを付けて ABAC を含む IAM ポリシーで制御したり、全バージョンをまとめて共有・削除したりできるようになりました。既存のレイヤーバージョンや公開の手順はそのまま使えます。タグベースのポリシーを使うには、先にレイヤーを作成する必要があります。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-lambda-layers-resource-tags-abac/)）
- **Lambda durable functions の実行を一括停止（12/19）**: 新しい `StopDurableExecutionsByFunction` API で、関数のすべての実行、または関数バージョンや開始時刻、実行中か一時停止中かで絞り込んだ実行を、バックグラウンドジョブでまとめて止められます。ドライランで対象を事前に確認できます。障害や不具合のあるデプロイの後に残った実行を片付けるのに使えます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/lambda-bulk-stop-executions/)）
- **CodeBuild が Lambda MicroVM のコンピュートに対応（12/15）**: ビルドごとに専用の MicroVM で実行され、起動が速く Docker も使えます。最大 8 時間のビルド、最大 16 vCPU / 32 GB メモリ / 128 GB ディスクで、既存の buildspec はそのまま使えます。東京・大阪を含む多数のリージョンで利用できます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/codebuild-lambda-microvm-support/)）

## Amazon EC2

- **G7 インスタンスが東京・ソウルなどに拡大（12/19）**: NVIDIA RTX PRO 4500 Blackwell Server Edition を最大 8 基積んだ GPU インスタンスで、G6 と比べて AI 推論で最大 4.6 倍、グラフィックスで最大 2.1 倍の性能とされています。今回、イスラエル（テルアビブ）、アジアパシフィック（ソウル、東京）、カナダ（中部）が加わりました（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-g7-additional-regions/)）。GovCloud (US-West) でも使えるようになっています（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-g7-govcloud-west/)）。
- そのほかのリージョン拡大として、C9g / C9gd / M9g / M9gd がムンバイ（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/ec2-c9g-m9g-instances-aws-asia-pacific-mumbai/)）、High Memory の U7i がタイ（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/ec2-u7i-instances-thailand/)）、M8a がストックホルム（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-ec2-m8a-europe-stockholm/)）で使えるようになりました。

## Amazon S3

- **S3 Express One Zone が 6 リージョンに拡大（12/14）**: 大阪、ミラノ、テルアビブ、ハイデラバード、メルボルン、タイで使えるようになり、合計 25 リージョンになりました。大阪で使えるようになったので、東京・大阪の両方でレイテンシが重要なワークロードを組みやすくなります。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/s3-express-one-zone-6-additional-regions/)）
- **S3 サーバーアクセスログを CloudWatch 経由で配信する際にフィールドを選択可能に（12/18）**: 不要なフィールドを落としてログのサイズと取り込み・保存のコストを抑えられます。今後数週間で全リージョンに展開されます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-s3-server-access-logs-field-selection-cloudwatch)）

## ネットワーク（VPC / Transit Gateway）

- **Transit Gateway のポリシーベースルーティング（PBR）が GA（12/15）**: 宛先 IP だけでなく、送信元・宛先 IP、ポート、プロトコルでルートテーブルを選べます。アタッチメントにポリシーテーブルを関連付け、順序付きのルールの最初に一致したものが使われます。特定の通信だけ Network Firewall や検査アプライアンスを通す、送信元やポートで Direct Connect と VPN を使い分ける、といった用途です。追加料金はありません。今回の発表は GovCloud (US-East / US-West) が対象として書かれています。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-transit-gateway-policy-based-routing/)）
- **VPC フローログが Transit Gateway の NAT・ルーティングポリシー・ファイアウォールの情報に対応（12/15）**: 1:1 NAT の変換後アドレス（2 フィールド）、PBR のルールに一致せず破棄されたパケット数、ファイアウォールに渡されたサブネットやセキュリティグループなどの送信元コンテキストの 4 フィールドが追加されました。商用、GovCloud (US)、中国の全リージョンで使えます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/vpc-flow-logs-tgw-nat-routing-firewall/)）
- そのほか、VPC IPAM のポリシーが NLB に対応し（12/18、[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/vpc-ipam-policies-support-nlb/)）、AWS Interconnect - last mile にパートナーを探す機能が追加され（12/18、[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/interconnect-last-mile-discovery/)）、Direct Connect のロケーションがチリのサンティアゴ近郊に新設されました（12/16、[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-direct-connect-santiago-scala/)）。

## Amazon CloudWatch

- **CloudWatch Logs のサブスクリプションフィルターが OTLP での配信に対応（12/16）**: Kinesis Data Streams、Firehose、Lambda に加えて、OpenTelemetry Protocol（HTTP）のエンドポイントへ数秒以内にログとトレースを直接送れるようになりました。OpenTelemetry 形式でないログは OTLP のログレコードに変換され、ロググループとログストリームの情報が付与されます。OpenTelemetry Collector を挟まずに外部の可観測性ツールへ送れます。中東（バーレーン、UAE）を除く商用リージョンで使えます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/cloudwatch-logs-otlp-delivery/)）
- CloudWatch が AWS Config の設定項目（configuration items）を扱えるようになりました。（12/18、[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/cloudwatch-aws-config-items/)）

## Amazon Bedrock / SageMaker AI

- **Claude のリージョン内推論の拡大**: Claude Opus 5.5 がソウルでリージョン内推論に対応し（12/18、[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/bedrock-claude-opus-5-5-seoul/)）、Claude Sonnet 5.5 と Claude Haiku 5.5 がロンドンで対応しました（12/14、[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/bedrock-claude-55-uk-london/)）。Claude Haiku 5.5 はインドのクロスリージョン推論でも使えるようになっています（12/15、[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/bedrock-claude-haiku-india-cris/)）。いずれも、推論やデータを国内にとどめたい規制業種向けの更新です。
- **AWS Cost Categories が Bedrock の製品属性に対応（12/15）**: Bedrock の利用料をコストカテゴリのルールで分類しやすくなりました。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-cost-categories-amazon-bedrock/)）
- **SageMaker の Flexible Training Plans**: 1 つのプランで予約したキャパシティを、トレーニングジョブ、HyperPod、推論エンドポイント、Studio アプリで使い回せるようになりました（作成時に対象タイプを選び、後から追加・削除できます。変更時は対象タイプの完全なリストを渡す必要があります）（12/17、[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/sagemaker-training-plans-fungibility/)）。AWS RAM でのアカウント間共有にも対応しています（12/17、[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/sagemaker-training-plans-ram-sharing/)）。
- SageMaker AI の Inference Recommendations で、数値の性能目標を指定できるようになりました。（12/18、[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/sagemaker-ai-performance-targets/)）

## その他のサービス

- [AWS Glue / EMR の Apache Iceberg マテリアライズドビュー: SQL だけで多段のデータパイプラインを組め、変更分だけを増分リフレッシュ（Glue 6.1 / EMR 8.2）](https://aws.amazon.com/about-aws/whats-new/2026/12/iceberg-materialized-views-for-data-pipelines/)
- [CloudFormation のスタックエイリアス: スタックを作り直さずに別名を付けて実質的にリネーム（作成以外の操作で元の名前と別名の両方が使える）](https://aws.amazon.com/about-aws/whats-new/2026/12/cloudformation-stack-aliases/)
- [Amazon Cognito の JavaScript 向け Identity SDK v10（パスキー、メール OTP、マルチリージョンレプリカ間のフェイルオーバー、クライアントシークレットを使うサーバー側での利用に対応）](https://aws.amazon.com/about-aws/whats-new/2026/12/cognito-js-sdk-v10/)
- [Amazon Managed Service for Apache Flink: アプリケーションの更新・メンテナンス・スケーリング時のダウンタイムを 70% 削減](https://aws.amazon.com/about-aws/whats-new/2026/12/managed-flink-reduces-downtime/)
- [Amazon FSx for OpenZFS: ファイルシステムあたりのボリューム数が最大 16 倍、ボリュームあたりのユーザー / グループクォータが最大 20 倍に](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-fsx-openzfs-higher-volumes-and-user-group-quotas/)
- [Amazon FSx for Lustre: 自動エクスポート・インポートの CloudWatch メトリクスを追加](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-fsx-lustre-cloudwatch-metrics/)
- AWS Control Tower: [AFT 1.25.0 が AWS European Sovereign Cloud に対応し、セキュリティコントロールを追加](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-control-tower-aft/)
- AWS Resilience Hub: [3 つの新機能を追加](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-resilience-hub-adds-three-new-capabilities/)
- [AWS assistant が IAM 権限のないコンソールユーザーにも一般的なガイダンスを提供](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-assistant-without-iam-permissions/)
- [AWS User Experience Customization が GovCloud (US) で利用可能に](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-uxc-aws-regions-aws-govcloud-us)
- Amazon SES: [Domain Connect による自動ドメイン検証](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-ses-supports-domain-connect/)、[Virtual Deliverability Manager のヘルスページ](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-ses-adds-vdm-healthpage/)、[イベント通知での自動返信の識別](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-ses-adds-autoreply-event/)、[Mail Manager の SMTP リレー拒否のログ](https://aws.amazon.com/about-aws/whats-new/2026/12/ses-mail-manager-smtp-relay-logs/)
- AWS Network Firewall: [コンテナ属性フィルターで論理演算子を使用可能に](https://aws.amazon.com/about-aws/whats-new/2026/12/network-firewall-logical-operators/)
- AWS Quick: [自然言語で既存の分析を編集](https://aws.amazon.com/about-aws/whats-new/2026/12/quick-edit-analysis/)、[Tableau / Power BI のダッシュボード移行スキル](https://aws.amazon.com/about-aws/whats-new/2026/12/quick-bi-migration-skill/)、[IAM フェデレーションユーザーへの信頼された ID 伝播](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-quick-extends-trusted-identity-propagation-iam-federated-users/)
- Amazon Connect Customer: [AI エージェントのトレースとフローログの可視化](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-connect-customer-visibility-ai-agents-self-service-chat-traces-flow-logs/)、[留守番電話検出をすべての発信に拡大](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-connect-answering-machine-detection/)、[フロー属性の永続化](https://aws.amazon.com/about-aws/whats-new/2026/12/connect-customer-persist-flow-attributes/)、[休暇申請の API](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-connect-customer-time-off-api/)と[イベントストリーム](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-connect-customer-time-off-event-stream/)、[自動評価の 2 リージョン追加](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-connect-customer-automated-evaluations-new-aws-regions/)、[エージェンティック CX デザイナーでの OAuth 認証](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-connect-customer-agentic-cx-oauth/)、[リージョン切り替え時のコールバック移行](https://aws.amazon.com/about-aws/whats-new/2026/12/connect-customer-global-resiliency-customer-first-callback)
- Amazon WorkSpaces Applications: [ネットワーク最適化](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-workspaces-applications-network-optimization/)、[ストレージコネクタの再認証](https://aws.amazon.com/about-aws/whats-new/2026/12/appstream-2-0-storage-re-authentication/)
- [Amazon EVS が i7ie.metal-24xl に対応し、サイジングツール EVS Sizer を提供](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-evs-i7ie-metal-24xl-sizer/)
- [Amazon Polly の生成エンジンに 6 言語・11 音声を追加](https://aws.amazon.com/about-aws/whats-new/2026/12/polly-adds-six-languages-voices/)
- AWS Deadline Cloud: [ComfyUI に対応](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-deadline-cloud-now-supports-comfyui/)、[マルチリージョンのフリート](https://aws.amazon.com/about-aws/whats-new/2026/12/deadline-cloud-multi-region-fleets/)
- [AWS Clean Rooms の PySpark で最大 32 vCPU のワーカーを使用可能に](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-clean-rooms-32-vcpu-worker-types-pyspark/)
- [AWS HealthOmics のプライベートワークフローが S3 のリクエスタ支払いバケットに対応](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-healthomics-s3-requester-pays/)
- リージョン拡大: [EMR on EC2 がサウジアラビアとチリ](https://aws.amazon.com/about-aws/whats-new/2026/12/emr-ec2-saudi-arabia-chile/)、[MWAA Provisioned が GovCloud (US)](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-mwaa-provisioned-aws-govcloud/)、[OpenSearch Service のマルチリージョンフェイルオーバーが GovCloud (US)](https://aws.amazon.com/about-aws/whats-new/2026/12/opensearch-multi-region-failover-us/)、[MSK Replicator](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-msk-replicator-additional-aws-region-european-sovereign-cloud) と [MSK Express ブローカー](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-msk-express-streaming-tables-for-apache-iceberg-additional-regions)が AWS European Sovereign Cloud（ドイツ）
- AWS Marketplace / Partner Central: [出品者による支払い頻度の設定](https://aws.amazon.com/about-aws/whats-new/2026/12/marketplace-disbursement-frequency/)、[Partner Central での支払い設定](https://aws.amazon.com/about-aws/whats-new/2026/12/partner-central-disbursement-settings/)と[税務管理](https://aws.amazon.com/about-aws/whats-new/2026/11/marketplace-tax-mgmt-partner-central/)
