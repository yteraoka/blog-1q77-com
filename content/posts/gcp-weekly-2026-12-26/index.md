---
title: "Google Cloud 週間アップデートまとめ (2026-12-20〜12-26): Claude Opus 5.6 が GA、GKE に High の脆弱性 GCP-2026-102 ほか"
date: 2026-12-27T08:57:00+09:00
draft: false
tags: ["Google Cloud", "GKE", "Cloud Run", "Cloud Data Fusion"]
image: cover.png
author: "@yteraoka"
categories:
  - "Google Cloud 更新まとめ"
description: |
  Google Cloud の 2026-12-20〜12-26 のアップデートまとめ。Agent Platform で Claude Opus 5.6 が GA になった一方、GKE ではコンテナエスケープにつながるカーネルの脆弱性（GCP-2026-102）で手動アップグレードが求められています。
  Node.js 26 のセキュリティパッチや Cloud Data Fusion 6.11.2 の破壊的変更など、年末でも対応が必要な更新がある週でした。
---

対象期間: 2026-12-20 〜 2026-12-26（日本時間。リリースノート上の日付では 12/19〜12/25）

Google Cloud の[リリースノート](https://docs.cloud.google.com/release-notes)をもとにまとめています。

## 今週のアップデートの特徴

年末休暇に入り、リリースノートが出たのは 12/19・21・22・23 の 4 日分だけで、12/24・25 はありませんでした。件数は少ないものの、セキュリティ関連の対応が必要なものが目立ちます。

- **GKE に High の脆弱性。** Linux カーネルの `net/tls` サブシステムの脆弱性（CVE-2026-145930）で、権限昇格やコンテナエスケープにつながるとして、セキュリティ情報 GCP-2026-102 が出ました（12/23）。自動アップグレードを有効にしていても手動でのアップグレードが求められていて、Ubuntu ノードの修正版はまだありません。
- **Node.js 26 のセキュリティパッチ。** Cloud Run、Cloud Run functions、App Engine、Buildpacks で Node.js 26.15.1 が配布されました（12/21、GCP-2026-101）。自動のベースイメージ更新を使っていない場合は、再ビルド・再デプロイが必要です。
- **AI は Claude の新モデル。** Agent Platform（旧 Vertex AI）の Model Garden で Claude Opus 5.6 が GA（fast mode 付き）になり、Claude Sonnet 5.6 も使えるようになりました（12/21）。Gemini Helium のサイバーセキュリティ向けバリアントも許可リスト制で GA です（12/23）。
- **デフォルトや必須要件の変更。** GKE 1.38 以降で新しく作るクラスタはデフォルトで DNS ベースのコントロールプレーンエンドポイントになり、IP ベースのアクセスが無効になります。Resource Manager では、作成から 90 日を過ぎた組織とスタンドアロンのプロジェクトに Essential Contacts の設定が必須になりました（いずれも 12/22）。

## ⚠️ 既存リソースへの影響・注意点

- **⚠️ GKE: GCP-2026-102（High、12/23）— 手動アップグレードが必要**
  CVE-2026-145930 は、権限のないコンテナでコードを実行できる攻撃者が、読み取り専用ファイルのページキャッシュを書き換えられるというもので、コンテナ内の権限昇格、ほかのコンテナの侵害、ホストの root 取得につながるとされています。
  - 対象: Container-Optimized OS（COS）ノード（Standard / Autopilot、x86_64 / Arm64 の全バージョン）と、`tls` カーネルモジュールがロードされている Ubuntu ノード（Standard）。GKE Sandbox（gVisor）、Windows Server ノード、コントロールプレーンは影響を受けません。
  - COS の修正版: 1.32.13-gke.3586000、1.33.13-gke.2870000、1.34.13-gke.1521000、1.35.12-gke.1152000、1.36.8-gke.1202000、1.37.4-gke.1236000。
  - **Ubuntu ノードの修正版はまだ出ていません**（Canonical と準備中）。カーネル TLS を使っていなければ `tls` モジュールがロードされていないことを確認し、信頼できないワークロードは GKE Sandbox で動かす、Standard ではカスタムの seccomp プロファイルで `SOL_TCP` / `TCP_ULP` と `SOL_TLS` の `setsockopt` を塞ぐ、といった暫定策が案内されています。
  - **自動アップグレードが有効でも、`gcloud container clusters upgrade` で手動アップグレードするよう求められています。** Autopilot はコントロールプレーンを上げるとノードも上がり、Standard はコントロールプレーンの後にノードプールを上げます。

  （[セキュリティ情報](https://docs.cloud.google.com/kubernetes-engine/security-bulletins#gcp-2026-102)）
- **⚠️ Node.js 26.15.1 のセキュリティパッチ（12/21、GCP-2026-101）**
  - Cloud Run / Cloud Run functions: 自動のベースイメージ更新を有効にしていれば対応不要です（ウォームインスタンスを早く入れ替えたい場合は再デプロイ）。**カスタムコンテナ、Cloud Run jobs、ワーカープール、自動更新を使っていないデプロイは、修正版の Node.js やベースイメージで再ビルド・再デプロイが必要です。**
  - App Engine スタンダード環境は自動で適用されます。フレキシブル環境と Buildpacks を使うアプリは再ビルド・再デプロイが必要です。

  （[セキュリティ情報](https://docs.cloud.google.com/support/bulletins#gcp-2026-101) / [Cloud Run のランタイム](https://docs.cloud.google.com/run/docs/runtime-support#node.js) / [App Engine フレキシブル](https://docs.cloud.google.com/appengine/docs/flexible/lifecycle/support-schedule#nodejs) / [App Engine スタンダード](https://docs.cloud.google.com/appengine/docs/standard/lifecycle/support-schedule#nodejs)）
- **⚠️ Cloud Data Fusion 6.11.2: 破壊的変更を含むアップグレード（12/23）**
  重大な脆弱性の修正を含むバージョンですが、次の変更があります。
  - Basic / Developer / Enterprise で **RBAC がデフォルトで有効かつ必須**になります。アップグレード前にユーザーへロールを付与しておく必要があります。
  - Wrangler の JEXL に許可リストが適用されます。
  - EMR と Remote Hadoop のプロビジョナー、カスタムのデータセットモジュールのデプロイ、Managed Service for Apache Spark 2.0 以前はサポートされなくなります。
  - アップグレード前にパイプラインの停止、スケジュールの一時停止、上流のトリガーの無効化が必要です。

  （[アップグレード手順](https://docs.cloud.google.com/data-fusion/docs/how-to/upgrading) / [利用可能なアップグレード](https://docs.cloud.google.com/data-fusion/docs/concepts/available-upgrades) / [RBAC](https://docs.cloud.google.com/data-fusion/docs/concepts/rbac)）
- **⚠️ GKE 1.38 以降: 新規クラスタのデフォルトが DNS ベースのエンドポイントに（12/22）**
  IP エンドポイント関連のフラグを指定せずにクラスタを作ると、DNS ベースのコントロールプレーンエンドポイントが有効になり、IP ベースのアクセスは無効になります。エンドポイントは IPv4 アドレスではなく `*.gke.goog` のホスト名になり、接続には `container.clusters.connect` 権限が必要です。既存のクラスタには影響しません。**クラスタ作成を自動化していて IP エンドポイントを前提にしている場合は、フラグを明示するか、接続方法を見直しましょう。** Terraform で新しいデフォルトに合わせるには terraform-provider-google 8.13.0 以降が必要です。（[ネットワーク分離のカスタマイズ](https://docs.cloud.google.com/kubernetes-engine/docs/how-to/latest/network-isolation)）
- **⚠️ GKE: 1.38 の Ubuntu ノードで standby の capacity buffer が正しく動かない既知の問題（12/23）**
  1.38.0-gke.6567002 以降の Ubuntu ノードが対象です。修正までは 1.37 を使う、COS ノードを使う、active の capacity buffer を使う、のいずれかで回避します。（[既知の問題](https://docs.cloud.google.com/kubernetes-engine/docs/troubleshooting/known-issues#standby-capacity-buffers-ubuntu-1-38)）
- **⚠️ Resource Manager: Essential Contacts の Security / Technical カテゴリが必須に（12/22）**
  作成から 90 日を過ぎた組織とスタンドアロンのプロジェクト（組織に属さないプロジェクト）は、Security と Technical のカテゴリ（または All）の連絡先が必要になりました。設定がないとコンソールにバナーとダイアログが出て、閉じても 24 時間後にまた表示されます。連絡先は階層で継承されるので、組織レベルで設定しておけば配下のプロジェクトも条件を満たします。セキュリティ通知の受け取り漏れを防ぐためにも、組織の連絡先を確認しておきましょう。（[ドキュメント](https://docs.cloud.google.com/resource-manager/docs/managing-notification-contacts#required-contacts)）
- **⚠️ Dataproc Metastore: CVE-2026-85269 と公開コンテナイメージの削除（12/19）**
  2.3.6 と 3.1.2 にあった、認証なしでのリモートコード実行の脆弱性です。マネージドのインスタンスは 11/26 に修正済みで対応は不要ですが、**公開されていた `gcr.io/cloud-metastore-public/hive-metastore/*` のイメージは非推奨となり削除されました。** 自前の環境でこれらのイメージを使っている場合は使用をやめる必要があります。（[CVE](https://www.cve.org/CVERecord?id=CVE-2026-85269)）
- **⚠️ Apigee hybrid v1.17.9: 送信側 TLS のポスト量子鍵交換がデフォルトに（12/23）**
  Message Processor からターゲットへの TLS 1.3 で X25519MLKEM768 がデフォルトで使われるようになります（ターゲットが拒否した場合は従来の鍵交換にフォールバック）。無効化はグローバル設定またはターゲット単位で可能です。ターゲットのヘルスチェックはランタイムの HTTP クライアントを使うようになり、リダイレクトを追わず、User-Agent が `Apigee-HealthCheck/1.0` になります。v1.17.4 より前からのアップグレードではレート制限のカウンターがリセットされるので、トラフィックの少ない時間帯に行いましょう。（[アップグレード手順](https://docs.cloud.google.com/apigee/docs/hybrid/v1.17/upgrade)）
- **⚠️ その他の挙動の変更**
  - SAP 向け ABAP SDK 1.16 で URL エンコードが自動で行われるようになりました。二重エンコードを避けるため、自前の `cl_http_utility=>escape_url` の呼び出しを削除する必要があります（12/22、[ドキュメント](https://docs.cloud.google.com/sap/docs/abap-sdk/on-premises-or-any-cloud/whats-new#version-1-16)）。
  - Google SecOps Marketplace の HTTP Rest API v21.0 / HTTP V2 v19.0 に SSRF 対策が入り、クラウドのメタデータ、ループバック、リンクローカルなどへのリクエストがブロックされます（RFC 1918 のアドレスは引き続き許可）。HTTP V2 ではリダイレクトのたびに Restrict Domain がチェックされます（12/23）。
  - Google SecOps の TemplateEngine 27.0 で、Jinja2 テンプレートがサンドボックス内で描画されるようになり、プライベート属性や安全でない呼び出しが制限されます（12/23、[ドキュメント](https://docs.cloud.google.com/chronicle/docs/soar/marketplace-and-integrations/power-ups/templateengine)）。

## Gemini Enterprise Agent Platform（旧 Vertex AI）

- **Claude Opus 5.6 が GA、Claude Sonnet 5.6 も提供開始（12/21）**: Model Garden で `claude-opus-5-6` が GA になり、`"speed": "fast"` を指定する fast mode も使えます。`claude-sonnet-5-6` も追加されましたが、リリースノートには提供段階が書かれていません。（[Claude Opus 5.6](https://docs.cloud.google.com/gemini/platform/models/partner-models/claude/opus-5-6) / [Claude Sonnet 5.6](https://docs.cloud.google.com/gemini/platform/models/partner-models/claude/sonnet-5-6)）
- **Gemini Helium for cyber が GA（12/23）**: サイバーセキュリティ用途向けの `gemini-helium-cyber-permissive` が、Fairwind Program の許可リスト制で GA になりました。使えるのは `global` と `us` のエンドポイントだけで、ML の処理は us で行われます。保存データのデータレジデンシー、CodeMender、明示的なコンテキストキャッシュ、教師ありファインチューニング、Live API には対応していません。（[ドキュメント](https://docs.cloud.google.com/gemini/platform/models/gemini/helium#cyber)）
- **Vertex AI Search の `EXISTS` フィルタが GA（12/21）**: 指定したフィールドにデフォルト以外の値があるドキュメントだけを返せます。（[ドキュメント](https://docs.cloud.google.com/generative-ai-app-builder/docs/filter-search-metadata)）

## Google Kubernetes Engine (GKE)

- **リリース 2026-R55（12/22）**: Rapid に 1.34.13-gke.1527000、1.35.12-gke.1158000、1.36.8-gke.1215000、1.37.4-gke.1264002、1.38.0-gke.6567002 が追加され、1.38 のアルファ版プレビュー 3 つが削除されました。Rapid の 1.38 クラスタの自動アップグレードのパッチ対象は 1.38.0-gke.6567002 です。Regular には 1.34.13-gke.1334000、1.35.11-gke.1143000、1.36.6-gke.1558000、1.37.3-gke.1303000、Extended には 1.32.13-gke.3589000 と 1.33.13-gke.2873000 が追加されています。Stable への追加はありません。各バージョンには更新された COS イメージが含まれます。（[バージョニング](https://cloud.google.com/kubernetes-engine/versioning)）
- GCP-2026-102、DNS ベースのエンドポイントのデフォルト化、capacity buffer の既知の問題は、上の注意点の節を参照してください。

## Cloud Run / App Engine

- 今週は Node.js 26.15.1 のセキュリティパッチのみです。対応方法は上の注意点の節を参照してください。

## AlloyDB for PostgreSQL

- **最適化された AI 関数が GA（12/22）**: `ai.if()` などの AI 関数を高速化する機能で、オンライントレーニングがデフォルトで有効（`proxy_models_enable_online_training`）になります。`ai.if()` はデフォルトで最大 60 秒トレーニングを待ち（`proxy_models_training_wait_timeout`）、サンプリング方法を `proxy_models_sampling_strategy` フラグで auto / random / stratified / uncertainty から選べます。（[ドキュメント](https://docs.cloud.google.com/alloydb/docs/ai/accelerate-queries-optimized-functions) / [フラグ](https://docs.cloud.google.com/alloydb/docs/reference/model-endpoint#optimized-database-flags)）

## その他のサービス

- Backup and DR: バックアッププランの個々のバックアップルールにカスタムラベルを付けられるように（12/21、[ドキュメント](https://docs.cloud.google.com/backup-disaster-recovery/docs/cloud-console/backup-plan#backup-labels)）
- Knowledge Catalog: Palantir Foundry Ontology のメタデータを定期的に取り込むコネクタ（12/21、[ドキュメント](https://docs.cloud.google.com/knowledge-catalog/docs/palantir-foundry-transfer)）、メタデータの変更履歴の確認と差し戻し（プレビュー、12/21、[ドキュメント](https://docs.cloud.google.com/knowledge-catalog/docs/about-change-history)）
- Cloud Asset Inventory: `discoveryengine.googleapis.com/Agent` のリソースタイプに対応（12/22、[ドキュメント](https://docs.cloud.google.com/asset-inventory/docs/reference/rest/v1/TopLevel/exportAssets)）
- SAP on Google Cloud: ABAP SDK と BigQuery Connector がポスト量子 TLS に対応（SAP Kernel 793 以降、CommonCryptoLib 8.6.2 以降、TLS 1.3 が必要、12/22、[ドキュメント](https://docs.cloud.google.com/sap/docs/abap-sdk/on-premises-or-any-cloud/latest/install-config#pqc-support)）、ABAP SDK 1.16 が GA
- Apigee Edge for Public Cloud: Edge Microgateway 3.3.13-sec.2 の Docker イメージを Debian パッケージの脆弱性修正（CVE-2026-150246）のため再ビルド。npm で直接使っている場合は更新不要（12/22、[ドキュメント](https://docs.apigee.com/api-platform/microgateway/3.3.x/docker)）
- Cluster Toolkit v1.111.0: Cloud RDMA の最適なトランスポートを選ぶ libfabric プロバイダ `gprov` を追加（12/23、[ドキュメント](https://docs.cloud.google.com/cluster-toolkit/docs/setup/configure-mpi-application#use-gprov)）
- Cloud SDK 596.0.2: cloud-sql-proxy 2.28.4、gke-gcloud-auth-plugin 0.5.23、Spanner エミュレータ v1.5.63 などのコンポーネントを更新（12/23）
