---
title: "AWS 週間アップデートまとめ (2026-12-20〜12-26): Claude Opus 5.6 / Sonnet 5.6 が Bedrock に、セキュリティグループごとのルール上限設定ほか"
date: 2026-12-27T08:57:00+09:00
draft: false
tags: ["AWS", "Bedrock", "VPC", "RDS"]
image: cover.png
author: "@yteraoka"
categories:
  - "AWS 更新まとめ"
description: |
  2026-12-20〜12-26 の AWS アップデートまとめ。Claude Opus 5.6 / Sonnet 5.6 が Bedrock で使えるようになり、VPC ではセキュリティグループごとにルール数の上限を決められるようになりました。
  年末で発表は少なめですが、アカウントの自己再開や Organizations のマルチパーティ承認など、ガバナンスに関わる更新もありました。
---

対象期間: 2026-12-20 〜 2026-12-26（日本時間）

AWS の [What's New](https://aws.amazon.com/new/) に掲載された発表をもとにまとめています。日付は日本時間に換算したものです。

## 今週のアップデートの特徴

発表は 37 件で、12/21（月）夕方〜12/25（金）未明に集中しています。クリスマス休暇に入ったため、12/25 以降の発表はほとんどありません。

- **AI の目玉は Claude の新モデル。** Claude Opus 5.6 と Claude Sonnet 5.6 が Amazon Bedrock と Claude Platform on AWS で使えるようになりました（12/22）。GovCloud (US) でも Sonnet 5.6 が GA、Opus 5.6 が対象顧客向けに提供され、Claude Fable 5.2 / Mythos 5.2 は EU のクロスリージョン推論に対応しています。OpenAI の Daybreak Red: GPT-6.2 Cyber や、Voyager プログラムの GPT-Ada（ゲート付きプレビュー）も Bedrock に来ました。
- **地味に効くネットワーク・メッセージングの制限緩和。** VPC ではセキュリティグループごとにインバウンド / アウトバウンドのルール数の上限を設定できるようになり、SQS は 1 メッセージあたりのメッセージ属性が 10 個から 100 個に増えました。
- **アカウント管理・ガバナンス。** 閉鎖したアカウントを root ユーザーが自分で再開できるようになり、Organizations では管理アカウントのプライマリメールアドレスの変更をマルチパーティ承認（MPA）で保護できるようになりました。
- **ポスト量子暗号と FIPS。** SES の API・SMTP・受信エンドポイントがハイブリッドのポスト量子鍵交換（ML-KEM）に対応し、ECS Service Connect は FIPS モードに対応しました。
- **残りはリージョン拡大とパッチ。** Graviton5 の C9g / M9g をはじめとする EC2 インスタンスのヨーロッパなどへの拡大、Aurora PostgreSQL や RDS for SQL Server のマイナーバージョン・パッチが中心です。

## ⚠️ 既存リソースへの影響・注意点

- **⚠️ 閉鎖したアカウントを root ユーザーが自分で再開できるように（12/23）**
  自分で閉鎖したスタンドアロン・管理・メンバーアカウントは、閉鎖後の猶予期間（post-closure period）内であれば、root ユーザーでサインインしてコンソールの Account ページから再開できるようになりました（これまではサポートへの連絡が必要でした）。紐づく GovCloud (US) アカウントも一緒に再開されます。管理アカウントから閉鎖したメンバーアカウントは、引き続き管理アカウントからサポートに連絡する必要があります。**メンバーアカウントが勝手に再開されるのを防ぎたい組織は、SCP で再開を禁止できる**ので、アカウントの棚卸しや閉鎖の運用ルールと合わせて検討しておきましょう。GovCloud (US) と中国リージョンは対象外です。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-account-management-self-service-reopening/)）
- **⚠️ データベースのマイナーバージョン・パッチ**
  - Aurora PostgreSQL 18.7 / 17.12 / 16.16 / 15.20 / 14.25（12/24）: コミュニティのバグ修正と CVE 対応を含み、各メジャーバージョンの最新マイナーへの更新が推奨されています。自動マイナーバージョンアップグレード（AMVU）と Organizations の Upgrade Rollout Policy を使い、重要度の低い環境から段階的に適用する方法が案内されています。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-aurora-postgresql-18-7-17-12-16-16-15-20-14-25/)）
  - RDS for SQL Server（12/24）: 2017 CU31+GDR、2019 CU32+GDR、2022 CU28、2025 CU11 が使えるようになりました。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-rds-supports-latest-cumulative-update-gdr-microsoft-sql-server/)）RDS Custom for SQL Server でも最新の CU / GDR が出ています（12/22、[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-rds-custom-supports-latest-cumulative-update-gdr-microsoft-sql-server/)）。
  - RDS for PostgreSQL の Extended Support 向けマイナーバージョン 13.23 / 12.22 / 11.22（12/23）: 標準サポートが終わったメジャーバージョンで、重大な CVE とバグの修正を受けるためのものです。Blue/Green Deployments などで新しいメジャーバージョンへ移行する計画も合わせて立てておきましょう。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-rds-postgresql-extended-support/)）
- **参考: 新規サインアップ時の「プロジェクト」のホームリージョンに東京などが追加（12/24）**
  新しい AWS のサインアップ体験では、最初のプロジェクトのホームリージョンが連絡先住所の国から自動で決まります。これまでは オハイオ / ストックホルム / シドニーの 3 つでしたが、アイルランド、ロンドン、ムンバイ、東京が加わり、日本の住所なら東京に配置されるようになりました。既存のアカウントには関係ありませんが、新しく作ったアカウントでリソースがどこにできたかはプロジェクト設定の「Additional info」で確認できます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-experience-four-new-regions/)）

## Amazon Bedrock

- **Claude Opus 5.6 / Claude Sonnet 5.6（12/22）**: Opus 5.6 は Opus 5.5 からコーディング、ナレッジワーク、視覚的な成果物（アニメーション付きの解説や 3D、物理シミュレーションなど）が強化され、大規模なコードベースの監査や障害の原因追跡のような長時間の作業に向くとされています。Sonnet 5.6 は Sonnet 5.5 からコーディングやエージェント的なタスクが改善され、エージェントのワークフローで Opus や Fable から小さなタスクを引き受けてコストを抑える役割が想定されています。Bedrock（Guardrails や Knowledge Bases と組み合わせて使える）と、Anthropic のネイティブなプラットフォームを AWS の認証・請求で使える Claude Platform on AWS の 2 通りで使えます。発表ページには具体的なリージョンや料金は書かれていないので、Bedrock のリージョン別の提供状況を確認してください。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/claude-sonnet-opus-5-6-aws/)）
- **GovCloud (US) で Claude Sonnet 5.6 / Opus 5.6（12/22）**: GovCloud (US-West / US-East) で、Sonnet 5.6 は一般提供、Opus 5.6 は対象となる顧客向けに提供されます。データは GovCloud (US) の中にとどまります。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/claude-sonnet-opus-5-6-govcloud/)）
- **Claude Fable 5.2 / Mythos 5.2 が EU のクロスリージョン推論に対応（12/24）**: EU の推論プロファイルに送ったリクエストは EU のリージョンだけで処理されるので、欧州のデータレジデンシー要件がある金融・医療・公共向けに使いやすくなります。Mythos 5.2 は、Anthropic の Cyber / Life Sciences の検証プログラムで承認された組織だけが使えます。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/claude-fable-mythos-bedrock-eu/)）
- **OpenAI の Daybreak Red: GPT-6.2 Cyber（12/22）**: OpenAI のサイバー防御向けの取り組み Daybreak のモデルで、既知の脆弱性の悪用可能性の評価、ソースコードのないバイナリのリバースエンジニアリング、許可された範囲を守ったセキュリティレビューなどが強化されています。使うには OpenAI の Daybreak への登録と承認が必要で、そのうえで AWS のアカウントチームにアクセスを申請します。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/openai-daybreak-red-cyber-6-2-amazon-bedrock/)）
- **OpenAI Voyager プログラムの GPT-Ada（ゲート付きプレビュー、12/22）**: OpenAI の最先端の機能を、対象の組織に先行提供するプログラムで、その最初のモデルが Bedrock で使えるようになりました。参加者はすでに通知済みで、一般の申し込み方法は書かれていません。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/openai-voyager-program-gpt-ada-amazon-bedrock/)）

## Amazon VPC / ネットワーク

- **セキュリティグループごとにルール数の上限を設定可能に（12/22）**: これまでセキュリティグループのルール数の上限はアカウント単位で、すべてのセキュリティグループに同じ値が適用され、ネットワークインターフェイスあたりのセキュリティグループのルール数のクォータにも効いていました。そのため、一部のグループのためにアカウント全体の上限を上げると、1 つのネットワークインターフェイスに付けられるセキュリティグループの数が減るというトレードオフがありました。今後はセキュリティグループの作成時や後から、グループごとにインバウンド / アウトバウンドのルール数の上限を決められるので、ルールの多いグループだけを大きくしつつ、ネットワークインターフェイスあたり最大 16 個のセキュリティグループを付けられます。設定は CLI / SDK で行います。全リージョンで、追加料金はありません。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/custom-rule-limits/)）
- AWS Network Security Manager が GovCloud (US) で使えるようになりました。（12/22、[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/network-security-mgr-govcloud)）

## Amazon EC2

- **Graviton5 の C9g / M9g がヨーロッパなどに拡大（12/24）**: C9g がストックホルム、ロンドン、米国西部（北カリフォルニア）に（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-ec2-c9g-instances-additional-regions/)）、M9g がストックホルム、ロンドン、パリに拡大しました（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-ec2-m9g-instances-additional-regions/)）。Graviton4 の C8g / M8g と比べて最大 25% の性能向上がうたわれています。ローカル NVMe 付きの C9gd（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/c9gd-instances-europe-stockholm/)）と M9gd（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/ec2-m9gd-instances-europe-stockholm/)）もストックホルムで使えるようになりました（12/23）。
- **そのほかのリージョン拡大**: M8gd が大阪とテルアビブ（12/23、[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/m8gd-in-additional-regions/)）、C8id がアイルランドとロンドン（12/23、[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/ec2-c8id-instances-europe-regions/)）、C8gd がパリ（12/23、[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/ec2-c8gd-instances-europe-paris/)）、M8a がロンドン（12/25、[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-ec2-m8a-europe-london/)）で使えるようになりました。大阪で M8gd が使えるようになったのは、ローカル SSD を使う Graviton ワークロードを東京・大阪で揃えたい場合に便利です。

## Amazon S3 / ストレージ

- **S3 Tables の行の直接書き込みが 9 リージョンに拡大（12/23）**: `PutRows` API 1 回で Apache Iceberg テーブルに行をストリーミングで書き込める機能です。スキーマの検証、Parquet への書き込み、コンパクションが自動で行われ、約 1 分でクエリできるようになります。今回、北カリフォルニア、カナダ（中部）、香港、ハイデラバード、マレーシア、大阪、タイ、ミラノ、スペインが追加されました。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-s3-tables-direct-streaming-ingestion-additional-regions/)）
- S3 Files が AWS European Sovereign Cloud で使えるようになりました。（12/23、[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-s3-files-european-sovereign-cloud/)）
- **Storage Gateway の S3 File Gateway が Active Directory との LDAPS に対応（12/21）**: SMB ファイル共有で使う AD との通信を TLS で暗号化できます。指定した CA が署名した証明書を持つドメインコントローラーだけを信頼し、以後のドメイン参加で LDAPS を必須にすることもできます。CA 証明書の期限の 30 日前には通知が届きます。ゲートウェイのソフトウェアは 2.1.16 以降が必要です。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/storage-gateway-ldaps-s3-file-gateway/)）

## Amazon ECS

- **ECS Service Connect が FIPS モードに対応（12/24）**: FIPS が有効なコンピュートで Service Connect の TLS を使うと、サービス間の通信で FIPS 承認の AES-GCM 暗号スイートだけを受け付けます。Fargate はアカウント設定 `fargateFIPSMode`、ECS Managed Instances はキャパシティプロバイダー作成時の `fipsEnabled`、EC2 は最新の ECS 最適化 AMI の OS で FIPS モードを有効にします。タスクは起動時に FIPS モードを取り込むので、有効にした後は既存のサービスの再デプロイが必要です。EC2 は Service Connect の全リージョン、Fargate と Managed Instances は GovCloud (US) のみが対象です。追加料金はなく、Service Connect TLS が使う Private CA の料金だけがかかります。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/ecs-service-connect-fipsmode/)）

## Amazon SQS

- **メッセージ属性が最大 100 個に（12/21）**: 標準キュー・FIFO キューともに、1 メッセージあたりのメッセージ属性の上限が 10 個から 100 個になりました。属性はメッセージの最大サイズ 1 MiB の中に含まれます。raw message delivery を有効にした SNS から SQS へのサブスクリプションでも 100 個まで使えます。新しい API はなく、`SendMessage` / `SendMessageBatch` のまま使えます。1 つの属性に複数の値を詰め込んだり、メタデータを本文に入れたりしていた回避策が不要になります。全商用リージョンと GovCloud (US) が対象です。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-sqs-100-message-attributes/)）

## アカウント管理 / Organizations / Cognito

- **Organizations: 管理アカウントのプライマリメールアドレスの変更にマルチパーティ承認（12/22）**: これまでは root ユーザーだけで変更できたため、root の認証情報を持つ人が単独で変えられました。MPA を有効にすると、root ユーザーまたは権限を持つ IAM ロールが変更を申請し、新しいアドレスの確認後に IAM Identity Center のユーザーで構成した承認チームに通知が届きます。承認されれば自動で反映され、24 時間以内に承認されなければ変更されません。申請と承認の操作は監査証跡に残ります。全商用リージョンで、追加料金はありません。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/multi-party-approval-primary-email/)）
- アカウントの自己再開については、上の注意点の節を参照してください。
- **Cognito: マネージドログインのブランディングを複数のアプリクライアントで共有（12/23）**: 1 つのブランディングスタイルと利用規約・プライバシーポリシーのセットを、最大 100 のアプリクライアントに割り当てられるようになりました。スタイルを 1 回更新すれば全クライアントに反映され、既存のブランディングを消さずに別のスタイルへ切り替えることもできます。Web・モバイル・パートナー向けなど、アプリクライアントを分けている場合に設定のコピーが不要になります。（[発表](https://aws.amazon.com/about-aws/whats-new/2026/12/cognito-shared-branding/)）

## その他のサービス

- [Amazon SES: API・SMTP・受信・フィードバック・Mail Manager の各エンドポイントがハイブリッドのポスト量子鍵交換（ML-KEM、TLS 1.3）に対応。対応クライアントは設定不要で自動的に使い、非対応クライアントは従来どおり接続できる](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-ses-supports-post-quantum-tls/)（12/22）
- [AWS Systems Manager Quick Setup が台北、ニュージーランド、ミラノ、メキシコ（中部）など 15 リージョンに拡大](https://aws.amazon.com/about-aws/whats-new/2026/12/systems-manager-quick-setup-15-regions/)（12/23）
- [Amazon WorkSpaces: Windows 11 の BYOL WorkSpaces をインプレースでアップグレード可能に（24H2 以降は Windows Update / SCCM / ISO など通常の方法で更新でき、ユーザープロファイルと D ドライブは保持）](https://aws.amazon.com/about-aws/whats-new/2026/12/upgrade-windows-11-byol-workspaces/)（12/24）
- [Amazon WorkSpaces Applications: BYOL の Windows デスクトップ OS で AWS PrivateLink に対応し、ストリーミングの通信を AWS ネットワーク内に閉じられるように](https://aws.amazon.com/about-aws/whats-new/2026/12/workspaces-apps-privatelink-windows-byol/)（12/21）
- [AWS Deadline Cloud: Usage Explorer と Budget Manager にアイドル状態のワーカーのコストを含めるように](https://aws.amazon.com/about-aws/whats-new/2026/12/deadline-cloud-idle-worker-costs/)（12/22）
- Amazon Connect Customer（12/22）: [エージェンティックなセルフサービス向けに 50 の音声を追加](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-connect-customer-50-new-voices/)、[音声体験に 4 つのロケールを追加](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-connect-customer-4-new-locales/)、[Customer Profiles が Global Resiliency に対応](https://aws.amazon.com/about-aws/whats-new/2026/12/connect-profiles-global-resiliency/)、[Cases API の簡素化](https://aws.amazon.com/about-aws/whats-new/2026/12/amazon-connect-simplifies-cases-apis)
