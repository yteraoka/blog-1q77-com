---
title: "AWS 週間アップデートまとめ (2026-12-06〜12-12): Aurora DSQL の PITR、GPT-6.3 Astra が Bedrock で GA ほか"
date: 2026-12-13T09:10:00+09:00
draft: false
tags: ["AWS", "Bedrock", "Aurora DSQL", "S3"]
image: cover.png
author: "@yteraoka"
categories:
  - "AWS 更新まとめ"
description: |
  re:Invent 翌週の AWS アップデートまとめ。Aurora DSQL のポイントインタイムリカバリや PostgreSQL 18 ベースの新メジャーバージョン（プレビュー）、
  Bedrock の GPT-6.3 Astra GA と新コンソールなど、実運用寄りの地道な改善が中心の週でした。
---

対象期間: 2026-12-06 〜 2026-12-12（日本時間）

AWS の [What's New](https://aws.amazon.com/new/) に掲載された発表をもとにまとめています。

## 今週のアップデートの特徴

re:Invent の翌週で、発表数は 60 件弱と落ち着きました。実質的には 12/7（月）〜12/11（金）の 5 日間に集中しています。

- **派手な新サービスは少なく、既存サービスの「運用で困っていたところ」を埋める更新が中心。** Aurora DSQL のポイントインタイムリカバリ（PITR）、S3 Vectors のサーバーアクセスログ、RDS のクロスリージョン自動バックアップの対象拡大など、本番運用に効く改善が目立ちます。
- **Bedrock はモデル追加と使い勝手の改善。** OpenAI の GPT-6.3 Astra が GA になり、Bedrock のコンソールも作り直されました。日本のユーザーにとっては、Claude Sonnet 5.5 が日本国内（東京・大阪）で完結するクロスリージョン推論に対応したのが大きいです。
- **ネットワークとアイデンティティの細かい強化。** NLB の QUIC Connection ID 暗号化、CloudFront VPC オリジンの TLS リスナー対応、Direct Connect のメンテナンス通知用 BGP コミュニティ、STS の OIDC フェデレーション制御などが出ています。
- **データベースのメジャーバージョン関連。** Aurora DSQL が PostgreSQL 18 ベースの MVR 2026.1 を「無停止アップグレード」付きでプレビュー公開し、Aurora PostgreSQL 19.0 もプレビュー環境に登場しました。

## ⚠️ 既存リソースへの影響・注意点

今週は大きな破壊的変更はありません。ただし、次の項目は既存環境の運用や自動化に関係する可能性があります。

- **⚠️ AWS Organizations: 招待の承諾にワンタイムパスコード（OTP）が必要になる場合がある（12/8）**
  これまでは、招待されたアカウント側で `organizations:AcceptHandshake` 権限を持つ IAM プリンシパルなら、単独で招待を承諾できました。今後は OTP 検証が求められる招待の場合、招待先アカウントの **ルートユーザーのメールアドレス** にコードが届き、コンソールか AcceptHandshake API でそのコードを入力しないと承諾できません。発表では、どういう条件で OTP が必須になるのかは説明されていません。アカウント移行やアカウント作成の自動化で招待の承諾をスクリプト化している場合は、ルートユーザーのメールを受け取れる体制になっているか確認しておきましょう。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-orgs-one-time-passcode-verification/)）
- **⚠️ RDS for MySQL: Extended Support 向けマイナーバージョン 5.7.44-rds.20261202 / 8.0.46-rds.20261202（12/8）**
  有償の Extended Support 期間に入っている 5.7 / 8.0 系向けの、CVE やバグを修正したマイナーバージョンです。発表では個別の修正内容は挙げていません。これらのバージョンで運用を続けている場合は、マイナーバージョンを適用しつつ、新しいメジャーバージョンへの移行計画も進めておきましょう。発表ではアップグレード手段として Blue/Green Deployments、インプレースアップグレード、スナップショットからの復元が挙げられています。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-rds-mysql-extended-support-minor-5744-8046-rds/)）
- **IAM Access Analyzer の無料の未使用アクセスアナライザー: 対象拡大と期間延長（12/11）**
  ロールマネージャーを無効にしたアカウントでも、未使用アクセスアナライザーが 1 つ無料で提供されるようになり、無料期間も 90 日から 120 日に延びました。期間が終わるとアナライザーと検出結果は削除されます（ロールや権限には影響しません）。検出結果を見続けたい場合は、通常料金のアナライザーを自分で作成する必要がある点は覚えておきましょう。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/iam-extends-no-cost-analyzer/)）
- **参考: RDS for Oracle の 2026 年 10 月 Release Update が利用可能に**（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/rds-oracle-oct-2026-ru-spb/)）

## Amazon Bedrock

- **OpenAI GPT-6.3 Astra が GA（12/11）**: GPT-6.2 Astra の後継となる OpenAI のフラッグシップモデルです。大きなコードベースの調査や、文書・データの分析のような長い推論が必要な作業に向けたモデルとされ、トークン効率の改善もうたわれています。提供リージョンやエンドポイントは発表ページには書かれておらず、Bedrock のドキュメントを参照する形です。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/openai-gpt-6-3-astra-on-amazon-bedrock/)）
- **Bedrock のコンソールを刷新（12/7）**: `bedrock-runtime` エンドポイントを前提に作り直されたコンソールです。モデルカタログ、モデルを比較できる Workbench、アカウント全体の使用状況のダッシュボード、モデル呼び出しログの設定を 1 つの流れで扱えます。接続方法として、Anthropic 互換 API、OpenAI 互換 API、Converse API、InvokeModel API が案内されます。全商用リージョンで使えます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-bedrock-new-console-runtime/)）
- **Web Search が bedrock-runtime の OpenAI GPT モデルで利用可能に（12/7）**: これまで bedrock-mantle エンドポイントでのみ使えた Web 検索ツールを、bedrock-runtime の OpenAI Responses API リクエストでも使えるようになりました。サーバー側で検索を実行し、引用付きの回答を返します。Amazon が運用する Web インデックスを使い、日本語にも対応しています。提供は US と Global のクロスリージョン推論プロファイル経由です。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/bedrock-web-search-runtime/)）
- **Claude Sonnet 5.5 が日本のクロスリージョン推論に対応（12/7）**: 推論プロファイル `jp.anthropic.claude-sonnet-5-5` を使うと、リクエストは東京と大阪の間だけでルーティングされ、データが日本国内にとどまります。データレジデンシーの要件があって Global プロファイルを使えなかったワークロードでも使いやすくなりました。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/claude-sonnet-5-5-japan-cris/)）

## Amazon Aurora DSQL / Aurora / RDS

- **Aurora DSQL がポイントインタイムリカバリに対応（12/10）**: 保持期間を 1〜35 日で設定でき、その範囲内の任意の時刻（発表では「ナノ秒単位」）を指定して、新しいクラスターとして復元します。これまでの定期スナップショットでは、バックアップの間に書き込まれたデータを戻せないという隙間がありました。料金は、保持期間内のストレージ（平均クラスターサイズとジャーナル書き込み）と復元操作に対してかかります。DSQL が使える全リージョンで利用可能です。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aurora-dsql-point-in-time-recovery/)）
- **Aurora DSQL の MVR 2026.1（PostgreSQL 18 ベース）と無停止のメジャーアップグレード（プレビュー、12/8）**: アップグレード中は、同じデータに対して旧バージョンと新バージョンが並行して動き、読み書きは止まりません。接続文字列でバージョンを指定して新バージョンをテストし、問題なければデフォルトを切り替えます。旧バージョンを廃止するまでは切り戻しやキャンセルもできます。プレビューはコンソールで作る「エフェメラルクラスター」（単一リージョン、最長 7 日で自動削除）でのみ試せます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aurora-dsql-major-version-upgrades-preview/)）
- **Aurora PostgreSQL 19.0 が Database Preview Environment に登場（12/8）**: PostgreSQL 19 の `REPACK`（`REPACK CONCURRENTLY` でロックせずに肥大化したテーブルを再構築）や autovacuum の改善を試せます。BM25 による全文検索ランキングを提供する `pg_textsearch` 拡張と、テナントごとに KMS キーを分けられる data groups もプレビュー環境で試せます。プレビュー環境のクラスターは最大 60 日で削除され、スナップショットを本番環境にコピーすることはできません。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-aurora-postgresql-19-rds-database-preview/)）
- **RDS for SQL Server / Oracle: 追加ストレージボリューム使用時もクロスリージョン自動バックアップが可能に（12/11）**: 最大 3 つの追加ボリューム（合計最大 256 TiB）を使っている DB インスタンスでも、スナップショットとトランザクションログを別リージョンへ自動でコピーし、リージョン障害時にそちらでポイントインタイム復元できるようになりました。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-rds-additional-storage-volumes-cross-region-automated-backup/)）
- そのほか、Aurora DSQL の CDC ストリームが CloudFormation に対応しました（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aurora-dsql-cloudformation-cdc-streams/)）。RDS for SQL Server は、BYOM（ライセンス持ち込み）でのメジャーバージョンアップグレードと、Developer Edition のスナップショットからの復元に対応しています（[発表](https://aws.amazon.com/about-aws/whats-new/2026/11/rds-sql-server-byom-and-developer-edition-enhancements/)）。

## Amazon S3

- **S3 Vectors がサーバーアクセスログに対応（12/11）**: ベクトルバケットへのリクエスト（書き込みやクエリ）をログに残せるようになりました。リクエスト元、操作、インデックス、ステータス、処理時間などが記録され、形式は汎用バケットのサーバーアクセスログと同じです。クエリのログには、クエリベクトル・クエリテキスト・メタデータフィルタを使ったかどうかも含まれます。ログの配信は無料で、ログファイルの保存料金だけがかかります。GovCloud を除く全リージョンで使えます。セキュリティ監査やコストの按分に使えそうです。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-s3-vectors-server-access-logging/)）
- **S3 Tables: テーブルバケットあたりのテーブル数の上限が 1 万から 10 万に（12/8）**: すべてのアカウントに自動で適用され、追加料金はありません。リージョンあたり 100 バケットの上限と合わせると、最大 1,000 万テーブルになります。関連するテーブルを 1 つのバケットにまとめ、暗号化やアクセスポリシーをバケット単位で管理しやすくなります。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/s3-tables-100k-per-bucket/)）
- S3 Tables のテーブルレプリケーションについて、CloudWatch メトリクスが追加されました。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/s3-tables-cloudwatch-metrics/)）

## ネットワーク（ELB / CloudFront / Direct Connect）

- **NLB が QUIC Connection ID の暗号化に対応（12/11）**: NLB の QUIC パススルーで、ターゲットが IETF QUIC-LB 仕様に従って Connection ID を暗号化できるようになりました。ルーティングに必要な情報は NLB だけが復号できるため、外部の観測者が接続を追跡したり、バックエンドの構成を推測したりしにくくなります。鍵は ELB が管理する Secrets Manager のシークレットに保存され、デフォルトで 7 日ごとにローテーションされます。ターゲットグループ作成時に有効化します。機能自体は無料で、Secrets Manager の料金がかかります。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/nlb-supports-quic-cid-encryption/)）
- **CloudFront の VPC オリジンで TLS リスナーの NLB を使えるように（12/10）**: これまで VPC オリジンに指定できる NLB は TCP リスナーのものだけでした。今後は、L4 で TLS を終端するアプリケーションでも、NLB をプライベートサブネットに置いたまま CloudFront を唯一の入口にできます。追加料金はかかりません。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-cloudfront-vpc-origins-nlb-tls/)）
- **Direct Connect がメンテナンスを BGP コミュニティで通知（12/9）**: 計画メンテナンスの対象になったエンドポイントからの経路に、従来の AS パスのプリペンドに加えて、`7224:2200`（AWS 独自のメンテナンス用）と `65535:0`（RFC 8326 の GRACEFUL_SHUTDOWN）が付くようになりました。自前のルーターでこれらにマッチさせて local preference を下げるなどのポリシーを入れておけば、経路が取り下げられる前にトラフィックを逃がせます。プライベート VIF とトランジット VIF が対象です。冗長構成の Direct Connect を使っているなら設定しておく価値があります。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/direct-connect-maintenance-bgp/)）
- Direct Connect のロケーションとして、オハイオ州コロンバス近郊が新設され（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-direct-connect-edged-columbus/)）、パリ近郊では 100G 接続が拡充されました（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-direct-connect-digitalrealty-paris)）。

## IAM / セキュリティ

- **STS: OIDC フェデレーションで IdP 側から制御できる項目を追加（12/8）**: `AssumeRoleWithWebIdentity` で、IdP が OIDC トークンに AWS 名前空間のクレームを入れておくと、引き受け可能なロール、ロールセッション名、最大セッション時間を IdP 側から指定できるようになりました。STS は呼び出し時にこれらのクレームを検証します。クレームは任意で、既存の連携はそのまま動きます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/sts-oidc-federation-controls/)）
- **AWS Workload Credentials Provider がリージョンフェイルオーバーに対応（12/9）**: Secrets Manager からのシークレット取得や STS の認証情報取得で、プライマリリージョンがエラー・タイムアウト・スロットリングを返したときに、別のリージョンに切り替えて再試行します。フェイルオーバー先にも同じ名前と値のシークレットが必要なので、Secrets Manager のマルチリージョンシークレットと組み合わせて使う想定です。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-workload-credentials-provider-failover/)）
- Organizations の招待承諾の OTP と、IAM の無料アナライザーの拡大については、上の注意点の節を参照してください。

## Amazon EKS / ECS / EC2

- **EKS**: Cluster Insights で、CA ローテーション時のワーカーノードの状態を確認できるようになりました。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/eks-cluster-insights-ca-rotation-status/)）
- **ECS**: マネジメントコンソールに Quick Search が追加されました。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-ecs-console-quick-search/)）
- **EC2**: High Memory の U7i インスタンスが、アジアパシフィック（ニュージーランド）リージョンで使えるようになりました。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/ec2-u7i-instances-new-zealand/)）

## その他のサービス

- [Amazon SES Autonomous Replies: 受信メールに AgentCore や Lambda 上の AI エージェントが返信し、メールで双方向の会話ができるように](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-ses-autonomous-replies/)
- [Amazon Neptune が NeptuneMemory を公開（Neptune Analytics を使う、AI エージェント向けのオープンソースの長期記憶 MCP サーバー）](https://aws.amazon.com/about-aws/whats-new/2026/12/neptunememory-amazon-neptune/)
- [OpenSearch Service が S3 上の構造化データのインテリジェントな取り込みに対応](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-opensearch-intelligent-ingestion-domain-structured-data-s3)
- [Amazon MSK の Express ブローカーが Kafka の DeleteRecords API に対応](https://aws.amazon.com/about-aws/whats-new/2026/12/msk-express-deleterecords-api/)
- [Redshift で複数ウェアハウスにまたがるフェデレーテッド権限の設定を簡素化](https://aws.amazon.com/about-aws/whats-new/2026/12/redshift-federated-permissions-multi-warehouse)
- [CloudFormation のプライベートタイプを組織全体で共有可能に](https://aws.amazon.com/about-aws/whats-new/2026/11/cloudformation-registry-org-sharing/)
- [AWS Advanced Rust Driver Wrapper が GA](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-rust-driver-wrapper-ga/)
- AWS Quick: [音声での対話（プレビュー）](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-quick-talk-preview/)、[組織全体の利用状況データセット](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-quick-introduces-usage-datasets-organization-wide-observability/)、[サンパウロ](https://aws.amazon.com/about-aws/whats-new/2026/11/aws-quick-available-in-south-america-sao-paulo-region/)・[ムンバイ](https://aws.amazon.com/about-aws/whats-new/2026/11/aws-quick-asia-pacific-mumbai-region/)・[パリ](https://aws.amazon.com/about-aws/whats-new/2026/11/aws-quick-available-europe-paris-region/)リージョンへの拡大
- [AWS Transform が .NET のモダナイズ後のアプリケーションの検証に対応（プレビュー）](https://aws.amazon.com/about-aws/whats-new/2026/12/atx-dotnet-validation)
- [AWS Support に Account Resolution Center が登場](https://aws.amazon.com/about-aws/whats-new/2026/12/account-resolution-center/)
- [Amazon Location Service の Routes・Places・Maps API のデフォルトクォータを引き上げ](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-location-service-api-default-quota-increase/)
- [Route 53 Resolver エンドポイントが第 2 世代 Outposts で利用可能に](https://aws.amazon.com/about-aws/whats-new/2026/12/route-53-resolver-outpost-gen-2/)
- [AWS IoT Core の認証情報プロバイダーでカスタムドメインを使用可能に](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-iot-custom-domain-credentials/)
- [ElastiCache for Valkey の耐久性機能が AWS European Sovereign Cloud で利用可能に](https://aws.amazon.com/about-aws/whats-new/2026/12/elasticache-durability-european-sovereign-cloud/)
- [AWS Sign-In のインターフェイス VPC エンドポイントが GovCloud (US) で利用可能に](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-sign-in-vpc-govcloud-us/)
- [AWS Free Tier で Amplify と DynamoDB の利用によるクレジット獲得が可能に](https://aws.amazon.com/about-aws/whats-new/2026/12/free-tier-credits-amplify-dynamodb/)
- AWS HealthOmics: [G7 / G7e インスタンス](https://aws.amazon.com/about-aws/whats-new/2026/12/healthomics-g7-g7e-instances/)、[アクセラレーターの柔軟な選択](https://aws.amazon.com/about-aws/whats-new/2026/12/healthomics-flexible-accelerator-selection/)、[最大 6 万の実行パラメータ](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-healthomics-run-parameters-by-reference/)、[実行時の Nextflow 設定](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-healthomics-runtime-nextflow-configuration/)、[実行結果の S3 プレフィックス指定](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-healthomics-custom-output-prefixes/)に対応
- Amazon Connect Customer: [多言語の会話分析](https://aws.amazon.com/about-aws/whats-new/2026/12/connect-customer-multilingual-analytics/)、[セルフサービスのリアルタイム会話分析](https://aws.amazon.com/about-aws/whats-new/2026/12/connect-real-time-analytics-self-service/)、[顧客メールからの情報抽出](https://aws.amazon.com/about-aws/whats-new/2026/12/connect-email-extraction/)
- [AWS Marketplace がコロンビアの出品者向けに税金の徴収とセルフサービスの税務管理に対応](https://aws.amazon.com/about-aws/whats-new/2026/11/aws-marketplace-colombia-tax-collection/)
