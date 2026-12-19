---
title: "AWS 週間アップデートまとめ (2026-11-29〜12-05): re:Invent 週、EBS Adaptive Volumes や IAM for agents ほか"
date: 2026-12-05T23:00:00+09:00
draft: false
tags: ["AWS", "re:Invent", "EBS", "Bedrock"]
image: cover.png
author: "@yteraoka"
categories:
  - "AWS 更新まとめ"
description: |
  re:Invent 2026 の週の AWS アップデートまとめ。エージェント運用のための ID・コスト・ガードレール機能と、
  使用量課金の EBS Adaptive Volumes や Graviton5 インスタンスなど基盤側の発表が目立つ週でした。
---

対象期間: 2026-11-29 〜 2026-12-05（日本時間）

AWS の [What's New](https://aws.amazon.com/new/) に掲載された発表をもとにまとめています。

## 今週のアップデートの特徴

今週はラスベガスで re:Invent 2026（11/30〜12/4）が開催され、発表の大半が 11/29〜12/2 に集中しました。全体の傾向は次のとおりです。

- **AI エージェントを「本番で安全に動かす」ための機能が中心。** エージェント用の ID（IAM for agents）、モデル利用の予算と遮断（AI cost governance、Bedrock Gateway）、ルール逸脱を防ぐ仕組み（AWS Greenlight、ステートフルな Guardrails）など、統制側の発表が多く出ました。
- **既存サービスのリネームと統合。** AWS DevOps Agent は AWS Ops Agent に、AWS Security Agent は AWS Continuum（ペネトレーションテスト機能）に名前が変わりました。
- **ストレージとコンピュートも大型の発表が多い。** EBS は「使った容量だけ課金」の Adaptive Volumes とマルチ AZ ボリュームを発表しました。EC2 では Graviton5 を搭載したインスタンスファミリーが一気に増えています。
- **プレビューが多い。** 目玉発表の多くはプレビューかゲーテッドプレビューで、東京リージョンで使えないものも少なくありません。

## ⚠️ 既存リソースへの影響・注意点

今週は大きな破壊的変更はありません。ただし、次の項目は既存環境の運用や IaC、ドキュメント類に影響する可能性があります。

- **⚠️ サービス名の変更（DevOps Agent / FinOps Agent / Security Agent）**
  AWS DevOps Agent は **AWS Ops Agent** に、AWS FinOps Agent は **AWS Ops Agent for FinOps** に、AWS Security Agent は **AWS Continuum for penetration testing** になりました。発表では API や IAM の変更には触れていません。社内手順書やダッシュボード、IaC のコメントなどにある旧名称は、必要に応じて更新しておくとよいでしょう。Continuum の新コンソールは現時点ではバージニア北部とオレゴンでのみ使えます。（[Ops Agent](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-ops-agent-adds-domain-expertise/) / [Continuum](https://aws.amazon.com/about-aws/whats-new/2026/12/continuum-continuous-pentest-ga/)）
- **⚠️ AWS Glue 6.1 はデフォルトで Graviton（Arm）ワーカーで動作**
  Glue 6.1 に上げると、ジョブはデフォルトで Graviton ワーカーで動きます。発表ではジョブロジックの変更は不要としていますが、x86 向けのネイティブライブラリを同梱しているジョブは、移行ガイドを見て事前に動作確認しておくのが安全です。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/11/aws-glue-61-lower-costs-lineage-iceberg/)）
- **⚠️ Amazon SES Global Shared Delivery**
  SES が運用する共有 IP を、送信元以外のリージョンのものも含めて使えるようにする機能です。2026-11-19 以降にそのリージョンで SES を使い始めたアカウントでは **デフォルトで有効** です。既存のアカウントは自分で有効化しない限り変わりません。送信元 IP のリージョンに制約がある場合は、設定を確認しておきましょう。設定セット単位でも制御できます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-ses-global-shared-delivery/)）
- **料金改定（値下げ）**
  ACM のパブリック証明書は、エクスポート可能なものも含めて追加料金なしになりました（[発表](https://aws.amazon.com/about-aws/whats-new/2026/11/aws-certificate-manager-essentials-pro-plans/)）。S3 Metadata の live inventory テーブルの月額料金も廃止されています（[発表](https://aws.amazon.com/about-aws/whats-new/2026/11/amazon-s3-metadata-removes-monthly-fee-live-inventory-tables/)）。
- **参考: 既存 Amplify アプリはそのまま動作**
  Amplify は「再紹介」と称して大きく作り直されました。既存のアプリとバックエンドは、コード変更なしでこれまでどおりデプロイできるとされています。

## Amazon EC2

re:Invent 恒例の新インスタンス発表です。今年は Graviton5 ベースのものが目立ちます。

- **X9g / X9gd（GA）**: Graviton5 を搭載したメモリ最適化インスタンスです。vCPU あたり 16 GiB、最大 3 TiB のメモリを持ち、X8g と比べて計算性能が最大 25%、ネットワーク帯域が最大 2 倍になっています。X9gd はローカル NVMe（最大 11.4 TB）付きです。提供リージョンは現時点でバージニア北部とオレゴンです。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/memory-optimized-ec2-x9g-x9gd-instances/)）
- **I9g / I9ge**: Graviton5 と第 3 世代 Nitro SSD を組み合わせたストレージ最適化インスタンスです。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-ec2-i9g-and-i9ge-instances/)）
- **X9gdz**: 高クロックの Graviton5 を搭載したメモリ最適化インスタンスです。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/high-frequency-graviton5-ec2-x9gdz/)）
- **C9gn（プレビュー）**: Graviton5 を搭載したネットワーク最適化インスタンスで、最大 600 Gbps の帯域を持ちます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/ec2-c9gn-instances-preview/)）
- **M9i / C9a（プレビュー）**: Intel と AMD の新世代です。（[M9i](https://aws.amazon.com/about-aws/whats-new/2026/11/ec2-m9i-instances-preview/) / [C9a](https://aws.amazon.com/about-aws/whats-new/2026/11/ec2-c9a-instances-preview/)）
- **P7-VeraRubin UltraServers / P7-Rubin（GA）**: NVIDIA Rubin GPU を搭載したインスタンスです。UltraServer は 72 GPU を 1 つの NVLink ドメインにまとめた構成です。Capacity Blocks for ML 経由で提供されます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-ec2-p7-verarubin-rubin-available/)）
- **U8inh**: 最大 2,064 vCPU、48 TB メモリの High Memory インスタンスです。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/11/amazon-ec2-high-memory-u8inh-instances/)）
- **M6 / M5 Pro Mac（ゲーテッドプレビュー）**: Apple シリコンの Mac インスタンスです。CI/CD や AI コーディングエージェントでの利用を想定しています。同じ週に CodeDeploy エージェントも macOS に対応しました。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/ec2-m6-m5-pro-mac-preview/)）
- **EC2 at the edge（ゲーテッドプレビュー）**（[発表](https://aws.amazon.com/about-aws/whats-new/2026/11/announces-amazon-ec2-at-the-edge-preview/)）

## Amazon EBS

ストレージで個人的に一番インパクトが大きいのは EBS です。

- **Adaptive Volumes（gp3a / io2a）**: プロビジョンしたサイズではなく、**実際に保存しているデータ量で課金**される新しいボリュームタイプです。性能（IOPS / スループット）は別にプロビジョンして課金します。gp3a には gp3 のようなベースライン IOPS がありません。500 GB を超える分には自動で割引が適用されます。Elastic Volumes を使えば、gp3 から gp3a、io2 から io2a へダウンタイムなしで変換できます。発表のガイダンスでは、250 GB 未満のボリューム（ブートボリュームなど）は gp3 のままを推奨しています。使用量は CloudWatch の `VolumeConsumedBytes` で確認できます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/11/ebs-adaptive-volumes)）
- **マルチ AZ ボリューム**: 2 つの AZ に同期的にレプリケーションするボリュームです。フェイルオーバーは API 1 回で実行でき、RPO はゼロとされています。gp3 と io2 に対応しています。Elastic Disaster Recovery もこれに対応しました。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/11/ebs-multi-az-volumes)）
- **全ボリュームタイプで TRIM に対応**: TRIM を有効にすると、削除済みブロックがスナップショットから除外され、スナップショットの保存コストが下がります。Adaptive Volumes ではデフォルトで有効で、それ以外のタイプではデフォルトで無効です。既存ボリュームで設定を切り替えた場合は、デタッチと再アタッチをして初めて反映されます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/11/ebs-trim-command-all-volume-types/)）

## Amazon S3

- **デフォルトのストレージクラスに Intelligent-Tiering を指定できるように**: バケット単位のオプトイン設定です。ストレージクラスを指定せずに PUT したオブジェクトが Intelligent-Tiering に入ります。全リージョンで使えます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/11/amazon-s3-intelligent-tiering-default-storage-class/)）
- **アップロード中のマルチパートを読めるように**: 新しい GetPart API と `s3:MultipartUpload:PartUploaded` イベントで、アップロード完了前に届いたパートから後続処理を始められます。メディアの取り込みや文字起こしなどのパイプラインで効いてきそうです。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/11/amazon-s3-supports-reading-parts-multipart-uploads/)）
- **S3 Tables に行を直接書き込める PutRows API**: Iceberg テーブルへのストリーミング取り込みを、独自に実装するより安く行えるとされています。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/11/amazon-s3-tables-direct-streaming-ingestion/)）
- S3 Files は、VPC 外のエージェント（AgentCore Runtime など）からもマウントできるようになりました。Storage Lens は S3 Tables のメトリクスに対応しています。

## Amazon Aurora

- **Aurora PostgreSQL のデータベースブランチ（プレビュー）**: 本番 DB から copy-on-write で分離されたブランチを作れます。ブランチは 0 までスケールするサーバーレスのコンピュートで動き、TTL が切れると自動で削除されます。PR ごとにマイグレーションを試す、といった使い方が想定されています。ブランチ機能自体に追加料金はかかりません。対象は PostgreSQL 17 以上で、提供リージョンはオハイオ、フランクフルト、ムンバイです。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aurora-postgresql-branching-preview/)）
- **Aurora PostgreSQL と S3 Tables の連携（プレビュー）**: 運用データを Iceberg テーブルへ継続的に複製します。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aurora-postgresql-s3-tables-preview/)）
- Aurora MySQL の database cluster groups（プレビュー）と、マルチテナント向けの data groups（プレビュー）も発表されました。（[cluster groups](https://aws.amazon.com/about-aws/whats-new/2026/12/announcing-database-cluster-groups-amazon-aurora-mysql-preview/) / [data groups](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-aurora-data-groups/)）

## IAM / セキュリティ

- **IAM for agents（プレビュー）**: AI エージェントやワークロードそれぞれに、検証可能な ID を発行する仕組みです。権限はこれまでどおり IAM ロールで決まり、「どのエージェントがリクエストしたか」を ID で区別できます。この ID は IAM ポリシーでの参照や CloudTrail での追跡に使えます。ID は SPIFFE 準拠で、短命な JWT や X.509 証明書が自動で更新されます。全商用リージョンで使え、EKS や AgentCore Runtime と連携します。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-iam-agent-workload-identity/) / [EKS](https://aws.amazon.com/about-aws/whats-new/2026/12/eks-supports-iam-for-agents-preview/)）
- **IAM Credential Broker（プレビュー）**: アプリやエージェントが、既存の IdP を通じて外部システムの認証情報を受け取れるようにするサービスです。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/11/aws-iam-credential-broker-preview/)）
- **Trusted identity propagation が IAM フェデレーションに対応**: Identity Center を使わずに Okta や Entra ID でフェデレーションしている環境でも、共有ロール越しに利用者個人の単位でデータアクセスを制御・監査できるようになりました。既存の設定はそのまま動作します。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/11/aws-simplifies-tip-iam-analytics-and-storage/)）
- **AWS Continuum**: AWS Security Agent から改名されました。継続的なペネトレーションテストと脅威モデリングが GA になり、ソフトウェアサプライチェーン保護（プレビュー）や脅威検知（ゲーテッドプレビュー）も追加されています。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/continuum-continuous-pentest-ga/)）
- **ACM Essentials / Pro プラン**: Organizations 全体の証明書を一元管理できるプランです。Pro では Private CA の証明書も対象になります。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/11/aws-certificate-manager-essentials-pro-plans/)）

## Amazon Bedrock / AgentCore

- **Amazon Ergo（GA）**: Amazon のオープンウェイトモデルです。ソフトウェア開発とエージェント的なワークフローに向けて作られています。Bedrock のほか、AgentCore harness や Kiro からも使えます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/11/amazon-ergo-open-weight-foundation-model-amazon-bedrock/)）
- **Bedrock Gateway とスマートルーティング（ゲーテッドプレビュー）**: モデルへのアクセス制御、ユーザーやグループ単位の金額上限、フォールバック先モデルの指定、リクエストログの S3 保存をまとめて提供します。スマートルーティングは、タスクの難しさに応じて上位モデルと安価なモデルを使い分けます。シャドーモードで、切り替え前に削減効果を試算することもできます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-bedrock-gateway-smart-routing-gated-preview/)）
- **Claude Managed Agents for Amazon Bedrock（プレビュー）**: Anthropic が作ったエージェント実行基盤を、AWS がマネージドで運用するものです。ツールやコードは自分のアカウント内で実行され、IAM と CloudTrail で制御・監査できます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/claude-managed-agents-amazon-bedrock-preview/)）
- OpenAI のサイバー防御向けモデル（Daybreak Red / Blue）と Z.ai の GLM 5.4 が Bedrock に追加されました。Bedrock Guardrails には、会話履歴を踏まえて判定するステートフルなガードレール（ゲーテッドプレビュー）が加わっています。
- AgentCore は、エージェントやフリート単位のコスト可視化、x86 ランタイム、決済連携（Stripe / PayPal / Amazon Pay）、サードパーティ製ガードレールなどに対応しました。

## 分析系（Athena / Redshift / Glue）

- **Athena powered by DuckDB（プレビュー）**: ワークグループ単位で DuckDB エンジンに切り替えられます。Athena v3 と比べて、大規模データで最大 2 倍速く、最大 50% 安いとされています。東京リージョンでも使えます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-athena-now-powered-by-duckdb)）
- **Redshift**: Serverless がセットアップなしで数秒で SQL を実行できるようになりました。DuckDB 用の Redshift 拡張も発表されています。（[Serverless](https://aws.amazon.com/about-aws/whats-new/2026/12/redshift-serverless-express-configuration/) / [DuckDB 拡張](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-redshift-duckdb-extension/)）
- **Glue**: Glue 6.1 が出ました（Spark 4.1.3、Python 3.14、リネージの標準対応）。Data Catalog はセマンティック検索や Snowflake / Databricks との連携に対応しています。
- **AWS Context（GA）**: 業務用語やメトリクスの定義、ルールをコンテキストグラフにまとめ、MCP 経由でエージェントに提供する新サービスです。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-context-is-now-generally-available/)）

## 運用・コスト管理

- **AI cost governance**: Billing and Cost Management に AI 支出専用のダッシュボードと予算機能が加わりました。Bedrock については、新たな支出をアカウント単位で止めることもできます。追加料金はかかりません。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/ai-cost-governance/)）
- **AWS Ops Agent**: ネットワーク（プレビュー）、AI ワークロード運用、FinOps（プレビュー）、Well-Architected と連携したアーキテクチャ評価の機能が追加されました。コード変更のリスク分析は GA になっています。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-ops-agent-adds-domain-expertise/)）
- **CloudWatch**: OpenTelemetry ベースのプロファイリング機能 profiles（プレビュー）と、テレメトリから問題を検知する observations（プレビュー）が追加されました。（[profiles](https://aws.amazon.com/about-aws/whats-new/2026/11/amazon-cloudwatch-profiles-preview/) / [observations](https://aws.amazon.com/about-aws/whats-new/2026/11/amazon-cloudwatch-observations-preview/)）

## その他のサービス

- [AWS Amplify が作り直され、ホスティング・PostgreSQL・認証・Data API を 1 つのサービスで提供](https://aws.amazon.com/about-aws/whats-new/2026/11/reintroducing-aws-amplify-for-web-apps/)
- [VPC SSE connect でネットワークアクセスを保護](https://aws.amazon.com/about-aws/whats-new/2026/11/amazon-vpc-sse-connect-ga/)
- [Cloud WAN でポリシーのドライランが可能に](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-cloud-wan-policy-dry-run/)
- AWS Interconnect - last mile が [AT&T](https://aws.amazon.com/about-aws/whats-new/2026/11/interconnect-last-mile-ga-att/) と [Megaport](https://aws.amazon.com/about-aws/whats-new/2026/12/interconnect-last-mile-ga-megaport/) で GA
- [Private CA の service-affiliated モードが GA](https://aws.amazon.com/about-aws/whats-new/2026/12/private-ca-service-affiliated-mode/)
- [AWS Credential Daemon（ホスト上の認証情報管理、プレビュー）](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-credential-daemon/)
- [AWS Backup がオンプレミスやセルフマネージドのワークロードに対応](https://aws.amazon.com/about-aws/whats-new/2026/11/aws-backup-on-premises-self-managed-workloads/)
- [AWS Assurance（AI によるコンプライアンス証跡収集）が GA](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-assurance-ga/)
- [AWS Greenlight（自動推論でエージェントをルール内に収める、プレビュー）](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-greenlight-preview)
- [AWS AI Factories で Anthropic・OpenAI のモデルを自社データセンターで利用可能に](https://aws.amazon.com/about-aws/whats-new/2026/12/ai-factories-frontiermodels-on-premises/)
- [システムテーブルが 20 サービスに拡大](https://aws.amazon.com/about-aws/whats-new/2026/11/aws-expands-system-tables-20-services/)（EMR、SageMaker Unified Studio にも追加）
- [OpenSearch Service が兆単位のベクトル検索に対応](https://aws.amazon.com/about-aws/whats-new/2026/11/opensearch-trillion-scale-vectors/)
- [ECR Public でプレミアムなコンテナコンテンツの購入と pull が可能に](https://aws.amazon.com/about-aws/whats-new/2026/11/amazon-ecr-public-premium-content)
- [CloudFormation / CDK の AWS マネージドなプロアクティブコントロールを拡充](https://aws.amazon.com/about-aws/whats-new/2026/11/cloudformation-cdk-proactive-controls/)
- [Systems Manager Cloud Extensions が GA](https://aws.amazon.com/about-aws/whats-new/2026/11/systems-manager-cloud-extensions-ga/)
- [WorkSpaces にエージェント機能（プレビュー）](https://aws.amazon.com/about-aws/whats-new/2026/11/amazon-workspaces-agentic-preview/)
- AWS Quick に Quick Docs（プレビュー）、Kiro 連携、業界別プラグインなどが追加
- SageMaker AI optimizer と、AI 資産の Glue Data Catalog への自動登録
- Amazon Connect Customer の各種機能追加（シミュレーション顧客による検証、ガイドの埋め込み、AI ケースアシストなど）
- [Multicloud Placement Advisor](https://aws.amazon.com/about-aws/whats-new/2026/11/multicloud-placement-advisor/) と [Payments Manager](https://aws.amazon.com/about-aws/whats-new/2026/11/aws-payments-manager/) の発表
- [AWS Transform for mainframe にビルドエージェント（プレビュー）](https://aws.amazon.com/about-aws/whats-new/2026/11/aws-transform-mainframe-build-agent/)
