---
title: "Google Cloud 週間アップデートまとめ (2026-11-29〜12-05): Spark 4.0 の TTL 短縮、Compute Engine HA コントローラほか"
date: 2026-12-05T23:00:00+09:00
draft: false
tags: ["Google Cloud", "GKE", "Compute Engine", "Spark"]
image: cover.png
author: "@yteraoka"
categories:
  - "Google Cloud 更新まとめ"
description: |
  Google Cloud の 2026-11-29〜12-05 のアップデートまとめ。大型発表は少なめでしたが、
  Spark ランタイムの既定 TTL 変更や Workbench イメージの整理など、既存環境に影響する変更が多めの週でした。
---

対象期間: 2026-11-29 〜 2026-12-05（日本時間。リリースノート上の日付では 11/30〜12/4）

Google Cloud の[リリースノート](https://docs.cloud.google.com/release-notes)をもとにまとめています。

## 今週のアップデートの特徴

AWS が re:Invent で盛り上がった週でしたが、Google Cloud 側は大型の新サービス発表はなく、地道な更新が中心でした。

- **既存環境に影響する変更が多い週。** Managed Service for Apache Spark（旧 Dataproc Serverless）の既定 TTL 変更とコネクタの破壊的変更、Agent Platform Workbench イメージからのツール削除、Dialogflow の Webhook 検証の厳格化など、「気づかないと困る」系の変更が目立ちます。
- **可用性とインフラの改善。** Compute Engine の単一 VM 向け HA コントローラ（プレビュー）、GKE のリソース予約の新しいデフォルト、C4N の `-lssd` マシンタイプの GA などがありました。
- **セキュリティ修正。** Agent Studio の App Builder で生成したアプリの SSRF 修正（再生成が必要）や、Apigee の各種パッチリリースが出ています。

## ⚠️ 既存リソースへの影響・注意点

- **⚠️ Managed Service for Apache Spark: Runtime 4.0 の既定 TTL が 1 時間に（12/1）**
  `ttl` を指定していない Runtime 4.0 のバッチワークロードとインタラクティブセッションは、**1 時間で終了する**ようになりました。以前のランタイムでは、バッチが 4 時間、インタラクティブが 24 時間でした。TTL はキュー待ちの時間も含めて送信時点から数えられます。1 時間を超えるジョブには `ttl` を明示してください。（[リリースノート](https://docs.cloud.google.com/dataproc-serverless/docs/release-notes)）
- **⚠️ Managed Service for Apache Spark: 新しいサブマイナーリリースの破壊的変更（12/3）**
  2.3.45 では Spark BigQuery コネクタが 0.46.2 に上がり、挙動がいくつか変わります。主な変更は次のとおりです。
  - repeated record は map ではなく struct の配列として読まれる。
  - フルクエリのプッシュダウンが廃止された。
  - ビューの読み取りに `bigquery.tables.create` 権限が必要になった。
  - 追記書き込みではテーブルのメタデータが更新されなくなった。

  あわせて、全ランタイム（1.2.92 / 2.2.92 / 2.3.45）で fastapi や gradio などの Python パッケージが削除され、pyarrow などのメジャー更新がありました。setuid に依存するカスタムコンテナは動かなくなります。ランタイムのバージョンを固定していない場合は注意が必要です。（[リリースノート](https://docs.cloud.google.com/dataproc-serverless/docs/release-notes)）
- **⚠️ Agent Studio: 2026-09-02 より前に App Builder で作ったアプリは再生成が必要（11/30）**
  自動生成される `/api-proxy` エンドポイントに、SSRF と confused deputy の脆弱性がありました。該当するアプリは Agent Studio で「Update app」を実行し、再生成と再デプロイをしてください。
- **⚠️ Knowledge Catalog: `roles/viewer` から `dataplex.entries.getData` を削除（11/30）**
  基本ロールの閲覧者（Viewer）に頼ってデータアスペクトを読んでいた場合は、必要なロールを個別に付与し直す必要があります。
- **⚠️ Agent Platform Workbench のイメージ変更（11/30〜12/2）**
  主な変更は次のとおりです。
  - 新しいイメージから旧 Gemini CLI と OpenCode が削除された。代わりに Antigravity CLI（Debian 12 以降のイメージで GA）を使う。
  - 12/1 のイメージでは、Emacs と OS レベルの pip / setuptools が削除され、Ray の Java ワーカーにも対応しなくなった。HAProxy のバイナリも同梱されなくなった。
  - **Python 3.10 のイメージは 2026-12-15 でサポートが終了する。**
- **⚠️ Dialogflow の Webhook・認証情報まわりの厳格化（12/2〜12/3）**
  主な変更は次のとおりです。
  - LINE と Workplace の連携で、署名の検証がデフォルトで必須になった。
  - SPLIT / SUBSTITUTE 関数が RE2 正規表現になり、先読みや後方参照が使えなくなった。
  - Webhook・ツール・環境を更新するときに、保存済みの認証情報を再指定するかクリアする必要がある。

  CX / ES で外部連携をしている場合は確認しておきましょう。
- **⚠️ Managed Airflow Gen 2 の新規作成停止（5 リージョン）**
  asia-south2（デリー）、me-central2（ダンマーム）、me-west1（テルアビブ）、northamerica-northeast2（トロント）、southamerica-west1（サンティアゴ）では、新しい Gen 2 環境を作れなくなり、Gen 3 のみになりました。既存の Gen 2 環境には影響しません。
- **GKE: ノードのリソース予約の新しいデフォルト（12/2）**
  1.36.6-gke.1146000 以降と 1.37.2-gke.1325000 以降では、Pod 密度を考慮した新しい予約計算がデフォルトになります。ノードをアップグレードすると、ワークロードが使えるメモリが 10〜15% ほど増える見込みです。悪い変更ではありませんが、ノードあたりの allocatable が変わるので、キャパシティの見積もりや bin packing の前提を見直すきっかけにはなります。（[リリースノート](https://docs.cloud.google.com/kubernetes-engine/docs/release-notes)）

## Compute Engine

- **High availability controller（プレビュー、12/2）**: 単一 VM で動くステートフルなワークロードを、ゾーン障害から守る仕組みです。障害が起きたとき、または手動でフェイルオーバーしたときに、次の処理を自動で行います。
  - セカンダリゾーンでリージョナルディスクを強制アタッチする。
  - 同じ構成で VM を起動する。
  - トラフィックをその VM に切り替える。

  「冗長化しにくいけれど止めたくない」単一 VM のワークロード（ライセンスの都合で 1 台構成の DB など）で使いどころがありそうです。（[リリースノート](https://docs.cloud.google.com/compute/docs/release-notes)）

## Google Kubernetes Engine (GKE)

- **2026-R50（12/3）**: Rapid に 1.37.2-gke.1803000 と 1.36.6-gke.1258000 が、Regular に 1.36.5-gke.2370000 などが追加されました。Rapid では 1.38.0 のアルファ版も使えます。Stable には新しいリリースはありません。
- **カスタム ComputeClass で Hyperdisk Balanced のストレージプールから起動ディスクを作成可能に（1.37.2-gke.1803000 以降）**: IOPS とスループットも指定できます。
- **C4N の `-lssd` マシンタイプが GKE ノードプールで GA（11/30）**: ネットワークと I/O の負荷が高いワークロード向けです。ノード自動プロビジョニングやカスタム ComputeClass から使う場合は、1.37.2-gke.1606000 以降が必要です。

（[GKE リリースノート](https://docs.cloud.google.com/kubernetes-engine/docs/release-notes)）

## データベース

- **Spanner**: Spanner Studio のビジュアルなグラフモデリングが GA になり、スキーマレスなプロパティグラフにも対応しました（12/1）。
- **AlloyDB for PostgreSQL**: パラメータ付きのセキュアビューが GA になりました（11/30）。
- **Cloud SQL for MySQL**: 9.7.2 が 9.7.4 に、8.4.11 が 8.4.13 に更新されました（12/1）。

## BigQuery

- Google ドライブのオブジェクトを ObjectRef として扱えるようになりました（`OBJ.LIST` など、プレビュー、要許可リスト登録）。
- Migration Service の SQL トランスレータが、クエリ最適化の提案を出せるようになりました（プレビュー）。
- Delta Sharing カタログで、SAP Business Data Cloud のデータプロダクトの閲覧と公開取り消しができるようになりました（GA）。

## ネットワーク

- **VPC**: サービスプロデューサーが、Private Service Connect インターフェース用に静的な内部 IPv4 / IPv6 アドレスを予約できるようになりました（GA）。
- **Cloud CDN**: 画像最適化が C2PA のコンテンツクレデンシャルに対応しました（GA）。
- **Cloud Service Mesh**: クラスタ内の 1.32.0-asm.20 が出ました。1.32 では、ポスト量子暗号の鍵交換（X25519MLKEM768）がデフォルトで有効です。1.29〜1.31 系には CVE の修正パッチが出ています。

## その他のサービス

- Apigee X 1-18-0-apigee-11 と、Apigee hybrid のパッチ（1.14.11 / 1.15.12 / 1.16.15 / 1.17.6）が出ました。OAuth の redirect_uri 検証回避の修正などが含まれます。
- Cloud Monitoring: 管理プロジェクトのメトリクススコープを、メンバープロジェクトと同期できるようになりました（プレビュー）。
- Dataform: カスタムの BigQuery ジョブラベルが GA になりました（Dataform core 3.1.3 以降）。
- Gemini Enterprise: Datadog、Mermaid Chart、Bitly、CourtListener、Notion のデータストアが GA になりました。
- API Gateway: OpenAPI 作成や MCP サーバー化（プレビュー）向けのエージェントスキルが、google/skills リポジトリで公開されました。
- Knowledge Catalog: エントリリンクの種類とエントリリンクが GA になりました。
- Document AI: カスタム抽出のグラウンディング設定（プレビュー）が追加されました。
- Cortex Framework 7.1.0: エージェントスキルが追加され、Salesforce / SAP BDC との連携が強化されました。
- NetApp Volumes: Flex Unified で大容量プールが使えるようになりました（許可リスト制の GA）。
- Bare Metal Solution: ファームウェア TS74 が出ました。
