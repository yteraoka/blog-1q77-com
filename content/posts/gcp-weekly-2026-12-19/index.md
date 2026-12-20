---
title: "Google Cloud 週間アップデートまとめ (2026-12-13〜12-19): Gemini Helium が GA、Cloud Scheduler や Model Armor の移行予告ほか"
date: 2026-12-20T09:10:00+09:00
draft: false
tags: ["Google Cloud", "Gemini", "GKE", "Cloud SQL"]
image: cover.png
author: "@yteraoka"
categories:
  - "Google Cloud 更新まとめ"
description: |
  Google Cloud の 2026-12-13〜12-19 のアップデートまとめ。新モデル Gemini Helium が GA になり、Cloud SQL for PostgreSQL 19 もプレビューに。
  Cloud Scheduler の Pub/Sub 認証や Model Armor のフィルターバージョンなど、年明けに期限がある移行や権限まわりの変更が多い週でした。
---

対象期間: 2026-12-13 〜 2026-12-19（日本時間。リリースノート上の日付では 12/12〜12/18）

Google Cloud の[リリースノート](https://docs.cloud.google.com/release-notes)をもとにまとめています。

## 今週のアップデートの特徴

- **AI の目玉は Gemini Helium。** Google の新しいフロンティアモデル Gemini Helium（`gemini-helium`）が、Agent Platform（旧 Vertex AI）と Gemini Enterprise で GA になりました（12/18）。BigQuery の生成 AI 関数や CodeMender（プレビュー）でも使えるようになっています。Agent Platform では、出力トークンなしで分類やルーティングを行う Decisions API（プレビュー）も登場しました。
- **年明けに期限がある移行が複数。** Cloud Scheduler の Pub/Sub ジョブの認証方式（2027-01-19 から）、Model Armor のフィルターバージョンの切り替え（2027-01-15 まで）、Google SecOps の旧 SOAR API の廃止（2027-03-31）などが予告されました。
- **権限チェックの強化が目立つ。** Cloud SQL for SQL Server の CMAD 操作で Secret Manager の権限が必須になり、App Engine フレキシブル環境の SSH で `iam.serviceAccounts.actAs` が必要になりました。Dialogflow でもセキュリティ強化に伴う挙動の変更が多数入っています。
- **データベースは次のメジャーバージョンの準備。** Cloud SQL for PostgreSQL 19 と AlloyDB の PostgreSQL 19 互換がプレビューになりました。Spanner ではデータベース全体のデフォルトの分離レベル設定や、グラフアルゴリズムの GA がありました。
- **GKE は今週は新しいセキュリティ情報なし。** 2026-R54 のバージョン更新、GKE 向け Agent Identity の GA、既知の問題（TCP パケットの破棄、CSI ドライバの OOM）の案内が中心です。既存のセキュリティ情報 GCP-2026-071 / 037 には Ubuntu ノード向けの修正バージョンが追記されています。

## ⚠️ 既存リソースへの影響・注意点

- **⚠️ Cloud Scheduler: Pub/Sub ターゲットのジョブの旧認証方式を非推奨化（12/15 発表、2027-01-19 から適用）**
  一部の Pub/Sub ターゲットのジョブが使っている旧来の認証方式が非推奨になりました。2027-01-19 から、リージョンごとに順次、Cloud Scheduler は **Cloud Scheduler サービスエージェント** だけを使って Pub/Sub に認証するようになります。サービスエージェントに `roles/cloudscheduler.serviceAgent` が付与されていれば対応は不要です。ロールを外している、あるいは組織ポリシーなどで付与されていない可能性があるプロジェクトは、期限前に確認しておきましょう。（[非推奨のお知らせ](https://docs.cloud.google.com/scheduler/docs/deprecations#legacy-pubsub-auth)）
- **⚠️ Model Armor: フィルターバージョン v1 / v2 を廃止、2027-01-15 までに v4 が Stable に（12/17）**
  v1 と v2 は Retired になり（asia-northeast3 のみ v1 が Stable のまま）、これらを指定していたテンプレートはそのリージョンの Stable にフォールバックします。2027-01-15 までに、asia-northeast3 以外では v4 が Stable のエイリアスになり、v3 は Legacy になります。Stable を指定している、またはバージョン未指定のテンプレートとフロア設定は自動で v4 に上がるので、**検出結果の傾向が変わる可能性があります。** v3 に固定したテンプレートは 90 日間は動き続けますが、移行が必要です。あわせて ExternalProcessor のデフォルトクォータが、プロジェクトあたり 600 QPM から 3,000 QPM に引き上げられました。（[リリースタイムライン](https://docs.cloud.google.com/model-armor/set-filter-version#release-timeline) / [クォータ](https://docs.cloud.google.com/model-armor/quotas#quotas)）
- **⚠️ Cloud SQL for SQL Server: CMAD の操作に Secret Manager の権限が必須に（12/16、Breaking）**
  顧客管理の Active Directory（CMAD）を使うインスタンスやリードレプリカの作成、クローン（PITR を含む）、新しいインスタンスへのバックアップ復元、CMAD の有効化や設定変更を行う際、AD 管理者の認証情報を保存したシークレットに対する `secretmanager.secrets.get` 権限が必要になりました。権限がないとリクエストは `notAuthorized` で失敗します。シークレットに `roles/secretmanager.viewer`（またはこの権限を含むカスタムロール）を付与しておきましょう。IaC や自動化で使っているサービスアカウントも対象です。（[ドキュメント](https://docs.cloud.google.com/sql/docs/sqlserver/cmad#caller-permissions)）
- **⚠️ App Engine フレキシブル環境: OS Login 経由の SSH に `iam.serviceAccounts.actAs` が必要に（12/14）**
  権限がないと「Permission denied (publickey)」で SSH に失敗します。インスタンスに紐づくサービスアカウントに対して `roles/iam.serviceAccountUser` を付与してください。Go、Java、Node.js、PHP、Python、Ruby、カスタムランタイムのすべてが対象です。（[ドキュメント](https://docs.cloud.google.com/appengine/docs/flexible/debugging-an-instance)）
- **⚠️ GKE: 既存のセキュリティ情報に Ubuntu ノード向けの修正版を追記**
  - **GCP-2026-071（High、12/15 更新）**: eMudhra emSign の下位 CA の秘密鍵が漏えいした件（CVE-2026-111943）で、Ubuntu の 1.33 / 1.36 / 1.37 の修正版が追加され、1.35 の修正版が 1.35.9-gke.1505000 に訂正されました。自動アップグレードが有効でもノードプールのアップグレードが必要で、外部の Webhook に明示的な `caBundle` を設定することと、アプリケーションのコンテナを再ビルドすることも求められています。
  - **GCP-2026-037（High、12/17 更新）**: containerd の脆弱性について、Ubuntu の修正版（1.32.13-gke.2231000、1.33.13-gke.1414000、1.34.10-gke.1079000、1.35.7-gke.1027000、1.36.3-gke.1244000）が追加されました。

  Ubuntu ノードを使っている場合は、ノードプールのバージョンを確認しておきましょう。（[セキュリティ情報](https://docs.cloud.google.com/kubernetes-engine/security-bulletins)）
- **⚠️ GKE: 1.37 の一部バージョンで TCP パケットが破棄される既知の問題（12/15）**
  1.37.1-gke.3011000〜1.37.3-gke.1214000 では、gVNIC を使う一部のマシンファミリーの COS ノードで、複数パケットにまたがる TCP 通信がチェックサム不正で黙って破棄されることがあります。1.37.3-gke.1303000 以降で修正されています。Standard の対象ノードでは、`ethtool -K eth0 rx-gro-hw off` で回避できます。
- **⚠️ Dialogflow: セキュリティ強化に伴う変更（12/14）**
  - CX のエクスポートに生の認証情報が含まれなくなり、ImportPlaybook でも生の認証情報が消去されます（12/14 以前にエクスポートしたプレイブックを含む）。OAuth の `client_id` は再入力が必要です。Secret Manager への移行と、露出した可能性のある認証情報のローテーションが推奨されています。
  - CX の Webhook、環境、mTLS の変更では `secretmanager.versions.access` がチェックされ、OpenAPI の非 HTTP(S) や相対パスの `$ref` は拒否されます。Messenger 連携でも、不正なリクエストは HTTP 400 になります。
  - ES の旧「Test In Slack」ボットはイベントを処理しなくなりました（自前の Slack アプリは影響なし）。

  （[ドキュメント](https://docs.cloud.google.com/dialogflow/cx/docs/concept/webhook#secret-manager-auth)）
- **⚠️ Google SecOps: 旧 SOAR API を 2027-03-31 に廃止（12/13）**
  カスタムの API 呼び出しを Chronicle API に移行するためのセルフサービスの手順が公開されました。（[移行ガイド](https://docs.cloud.google.com/chronicle/docs/soar/admin-tasks/advanced/api-migration-guide#migrate-custom-api-calls)）
- **⚠️ Cloud Shell / Cloud Workstations: minikube が既定で含まれなくなった（12/14）**
  gcloud のコンポーネントとしての minikube の非推奨化に伴うものです。必要な場合は自分でインストールするか、カスタムイメージに含めましょう。（[Cloud Shell](https://docs.cloud.google.com/shell/docs/configuring-cloud-shell#environment_customization) / [Workstations](https://docs.cloud.google.com/workstations/docs/preconfigured-base-images)）
- **⚠️ Google Distributed Cloud（ソフトウェアのみ）1.37.0: 暗号スイートの削除と etcd 3.6（12/17）**
  kube-apiserver と kubelet から `TLS_RSA_WITH_AES_*_GCM_SHA*` が削除され、再有効化はできません。etcd が 3.5 から 3.6 に上がり、バイナリを戻すだけではロールバックできないので、アップグレード前のバックアップが必須です。ベアメタルでは SELinux 有効の RHEL で `SELinuxMount` がデフォルトで有効になります。（[バックアップ手順](https://docs.cloud.google.com/kubernetes-engine/distributed-cloud/vmware/docs/how-to/back-up-and-restore-advanced-cluster-with-gkectl#back-cluster) / [SELinux](https://docs.cloud.google.com/kubernetes-engine/distributed-cloud/bare-metal/docs/installing/configure-selinux#selinux-mount-137)）
- **⚠️ その他のデフォルト変更・料金・名称変更**
  - BigQuery / Dataform のパイプラインとワークフローで、データリネージがデフォルトで無効になりました。使う場合は `workflow_settings.yaml` で `lineage.enabled: true` を設定します（12/18、[ドキュメント](https://docs.cloud.google.com/bigquery/docs/manage-pipelines#enable-data-lineage)）。
  - Apigee X で、プロキシや共有フローのアップロード時に OpenAPI 3.1 の検証が行われ、エラーや警告があると HTTP 400 で拒否されるようになりました。`treatResourceFileValidationErrorsAsWarnings=true` で警告扱いにできます（12/18、[ドキュメント](https://docs.cloud.google.com/apigee/docs/api-platform/develop/resource-files#oas-validation)）。
  - API Gateway のバックエンドへの TLS 1.3 接続で、ハイブリッド耐量子鍵交換（X25519MLKEM768）が自動で順次有効になります。大きくなったハンドシェイクを扱えないバックエンドは注意が必要です（12/14、[トラブルシューティング](https://docs.cloud.google.com/api-gateway/docs/troubleshoot#backend-tls)）。
  - Security Command Center の検出結果の更新が、検出結果 ID ごとに 15 秒に 1 回に制限されました（12/12、[ドキュメント](https://docs.cloud.google.com/security-command-center/docs/concepts-scan-latency-overview#finding-update-throttle)）。
  - 2027-01-12 から、Gemini Helium を使う CodeMender のセッションではキャッシュの書き込みも課金対象になります（12/18、[料金](https://cloud.google.com/model-garden/pricing#codemender)）。
  - Gemini Enterprise の Team や対象の Workspace プランで、Google Antigravity へのアクセスが管理者がオフにしない限りデフォルトで有効になりました（12/15）。Team プランではスキルの共有もデフォルトで有効です（12/17）。
  - Apigee API hub の「API insights」が「Insights」に名前を変え、API error analysis と Latency analysis のダッシュボードは API performance に統合されました（12/15、[ドキュメント](https://docs.cloud.google.com/apigee/docs/apihub/insights-dashboard)）。
  - Managed Service for Apache Spark（旧 Dataproc）のイメージ 2.2.91 / 2.2.92 / 2.3.40 / 2.3.41 がロールバックされ、2.2 / 2.3 のエイリアスは 2.2.90 / 2.3.39 を指すようになりました（12/13）。
  - Container-Optimized OS の dev 版（cos-dev-139）でカーネルの AF_ALG が無効になりました。AF_ALG を使うプログラムはユーザー空間の暗号ライブラリへの移行が必要です（12/17）。
  - Looker 26.24 / 26.18 ESR に必須のメンテナンス更新が出ており、セルフホストの場合はできるだけ早い更新が推奨されています（12/16、[ドキュメント](https://docs.cloud.google.com/looker/docs/updating-looker-instance)）。

## Gemini Enterprise Agent Platform（旧 Vertex AI）/ Gemini Enterprise

- **Gemini Helium が GA（12/18）**: Google のフロンティアモデルとして位置付けられた `gemini-helium` が、確認済みのエンタープライズ顧客向けに「一部のリージョン」で GA になりました（リリースノートには具体的なリージョン名なし）。Gemini Enterprise でも Web アプリ、モバイルアプリ、Workflow Builder で GA になりましたが、使えるのは `global` と `us` で、`eu` マルチリージョンでは使えず、デフォルトはオフです。BigQuery の生成 AI 関数（GA）や CodeMender（プレビュー）でも使えます。（[モデル](https://docs.cloud.google.com/gemini/platform/models/gemini/helium) / [ガイド](https://docs.cloud.google.com/gemini/platform/models/guides/gemini-helium) / [Gemini Enterprise のロケーション](https://docs.cloud.google.com/gemini/enterprise/docs/locations)）
- **Decisions API と Gemini Decision 2（プレビュー、12/15）**: 分類、ルーティング、ゲーティング、ルーブリックによる採点を、出力トークンなしで行う API です。モデルは `gemini-decision-2` で、`global` / `us` / `eu` のエンドポイントで使えます。エージェントの処理の振り分けなど、短い判定を大量に行う用途に向いていそうです。（[ドキュメント](https://docs.cloud.google.com/gemini/platform/models/capabilities/decisions)）
- **セマンティックガバナンスの強化**: MCP のツール呼び出しの引数を決定的にチェックする CEL ポリシー（プレビュー、12/18、[ドキュメント](https://docs.cloud.google.com/gemini/platform/govern/policies/configure-cel-policies)）と、ポリシー単位のドライラン（12/16、[ドキュメント](https://docs.cloud.google.com/gemini/platform/govern/policies/configure-semantic-governance#per-policy-dry-run)）が追加されました。ドライランでも、一致したレスポンスごとに判定の評価が 1 回分課金されます。
- **Harbor サンドボックスでの環境ベースのエージェント評価（プレビュー、12/15）**: リージョンエンドポイントのみで、CMEK と VPC-SC には未対応です。（[ドキュメント](https://docs.cloud.google.com/gemini-enterprise-agent-platform/optimize/evaluation/evaluate-harbor)）
- **Gemini Enterprise のその他の更新**:
  - GPT-6.2 Sol が許可リスト制で GA になりました（`global` のみ、トークン単位の従量課金、12/17、[ドキュメント](https://docs.cloud.google.com/gemini/enterprise/docs/manage-web-app-features#enable-third-party-models)）。
  - AlphaEvolve で Claude Opus 5.5 / Sonnet 5.5 を選べるようになりました（`global` のみ、デフォルトはオフ、12/17）。
  - Google Antigravity を Team・Enterprise などの各プランで使えるようになりました（12/15、[Team の管理](https://docs.cloud.google.com/gemini-enterprise/client/team/admin/manage-antigravity)）。
  - Workforce Identity Federation で外部 IdP を使う場合のモバイルのセッションを最大 90 日にできるようになりました（12/14、[ドキュメント](https://docs.cloud.google.com/gemini/enterprise/docs/configure-identity-provider#extended-mobile-sessions)）。
  - 画像生成の Nano Banana 3 が GA になりました（12/14）。
  - スキル共有と MCP アプリ（許可リスト制）が追加されました（12/17、[MCP アプリ](https://docs.cloud.google.com/gemini-enterprise/client/enterprise/web/mcp-apps)）。
- **その他**: US の管轄コンソールで Security ページが GA になりました（12/17）。CodeMender v0.28.0 も出ており、アップグレードが推奨されています（12/14）。

## Google Kubernetes Engine (GKE)

- **リリース 2026-R54（12/16）**: Rapid に 1.34.13-gke.1419000、1.35.12-gke.1052000、1.36.8-gke.1088000、1.37.4-gke.1117000 が追加され、アルファ版は 1.38.0-gke.6318000+preview になりました。Regular には 1.34.13-gke.1260000、1.35.11-gke.1059000、1.36.6-gke.1403000、1.37.3-gke.1094000、Extended には 1.32.13-gke.3519000 と 1.33.13-gke.2792000 が追加されています。Stable への追加はなく、デフォルトバージョンや自動アップグレードの対象の変更は書かれていません。（[バージョニング](https://cloud.google.com/kubernetes-engine/versioning)）
- **GKE 向け Agent Identity が GA（12/16）**: ワークロードに、自動でローテーションされる X.509 証明書と、証明書にバインドされたアクセストークン・ID トークンが発行されます。フル形式の ID トークンにはプロジェクト ID、Pod 名、Pod UID が含まれます。新規クラスタで 1.37.3-gke.1094000 以降（Rapid）または 1.37.2-gke.1803000 以降（Regular / Extended）が必要です。AI エージェントを GKE で動かす場合の ID 管理に使えます。（[ドキュメント](https://docs.cloud.google.com/kubernetes-engine/security/about-agent-identity)）
- **ServiceAttachment の `reconcileConnections` フィールドが GA（12/14）**: コンシューマーの許可・拒否リストの変更を既存の接続にも適用するかを制御できます（1.36.0-gke.2459000 以降）。（[ドキュメント](https://docs.cloud.google.com/kubernetes-engine/docs/how-to/internal-load-balancing-across-vpc-net#fields)）
- **既知の問題と修正（12/15）**:
  - 180 vCPU 以上のノードで、gcsfusecsi-node / pdcsi-node の DaemonSet の Go コンテナが GOMAXPROCS を制限せず、OOMKilled になることがあります。修正版は 1.37.2-gke.1325000 などで、回避策として MutatingAdmissionPolicy で `GOMAXPROCS=2` を設定する方法が案内されています（[既知の問題](https://docs.cloud.google.com/kubernetes-engine/docs/troubleshooting/known-issues#csi-node-oomkilled-high-vcpu)）。
  - 11/11 に報告された、auditd と Cloud Storage FUSE CSI のマウントのデッドロックは修正されました（[既知の問題](https://docs.cloud.google.com/kubernetes-engine/docs/troubleshooting/known-issues#gcsfuse-csi-auditd-mount-deadlock)）。
  - TCP パケットが破棄される問題は、上の注意点の節を参照してください。

## Compute Engine

- **既存のディスクやスナップショットに CMEK を後から追加（GA、12/17）**: Google 管理の暗号化を使っているディスク、標準スナップショット、アーカイブスナップショットに、停止なしでカスタマー管理の暗号鍵（CMEK）を追加できるようになりました。これまでは作り直しが必要だったので、コンプライアンス要件が後から CMEK 必須になった場合に助かります。（[ドキュメント](https://docs.cloud.google.com/compute/docs/disks/disk-encryption#add-cmek)）
- **Flex-start VM の GPU の空き状況と待ち時間の目安を確認（プレビュー、12/18）**: VM を作成する前に、GPU のリアルタイムの空き状況と推定待ち時間を確認できます。（[ドキュメント](https://docs.cloud.google.com/compute/docs/instances/view-vm-availability)）
- **C4D の強化（GA）**: Hyperdisk Balanced / Extreme / Balanced High Availability のマルチライターモードに対応しました（12/16、[ドキュメント](https://docs.cloud.google.com/compute/docs/disks/sharing-disks-between-vms)）。ベアメタルでは最大 10 NIC に対応し、12,000 GiB の Titanium SSD と最大 200 Gbps のネットワークを持つ c4d-standard-384-lssd-metal / c4d-highmem-384-lssd-metal が追加されました（12/15、[ドキュメント](https://docs.cloud.google.com/compute/docs/general-purpose-machines#c4d_series)）。
- HPN ツールキットで、Cloud RDMA のカーネルドライバと rdma-core を各 Linux ディストリビューションに配布できるようになりました（GA、12/15、[ドキュメント](https://docs.cloud.google.com/compute/docs/networking/install-hpn-toolkit)）。

## Cloud Run / Cloud Storage

- **Cloud Run のワーカープールがサーバーレス VPC アクセスコネクタでの下り通信に対応（GA、12/18）**: ワーカープールからコネクタ経由で VPC 内のリソースにアクセスできるようになりました。（[ドキュメント](https://docs.cloud.google.com/run/docs/configuring/vpc-connectors#configuring-workerpool)）また、Connectivity Tests でワーカープールを送信元・宛先に指定できるようになっています（12/15、[ドキュメント](https://docs.cloud.google.com/network-intelligence-center/docs/connectivity-tests/how-to/running-connectivity-tests#test-to-worker-pool)）。
- **Cloud Storage の Storage Insights データセットに `object_live_metadata_catalog_view`（12/18）**: 日次スナップショットより短い間隔でオブジェクトのメタデータが更新されるビューです。リリースノートにはリリース段階の記載がありません。（[ドキュメント](https://docs.cloud.google.com/storage/docs/insights/datasets#live-metadata-catalog)）

## BigQuery

- **生成 AI 関数が gemini-helium に対応（GA、12/18）**: SQL から Gemini Helium を呼び出せます。（[ドキュメント](https://docs.cloud.google.com/bigquery/docs/generative-ai-overview#locations)）
- **Pipelines & Connections ページ（GA、12/14）**: Data transfers、Scheduling、Scheduled queries の各ページを置き換える新しい画面です。いつもの画面が見当たらないときはこちらを探しましょう。（[ドキュメント](https://docs.cloud.google.com/bigquery/docs/pipeline-connection-page)）パイプラインのプロパティグラフも GA になりました（[ドキュメント](https://docs.cloud.google.com/bigquery/docs/pipeline-property-graphs)）。
- **コミットメントと予約のエディションをその場でアップグレード（プレビュー、12/15）**: 作り直さずに上位のエディションへ変更できます。（[ドキュメント](https://docs.cloud.google.com/bigquery/docs/reservations-tasks#upgrade_the_edition)）
- **VECTOR_SEARCH の単一クエリ構文が GA（12/16）**。（[ドキュメント](https://docs.cloud.google.com/bigquery/docs/reference/standard-sql/search_functions#vector_search)）
- **ルーティン、モデル、行アクセスポリシー、データポリシーのカスタム制約（GA、12/14）**: 組織ポリシーで BigQuery のリソースの作り方を制限できます（データポリシーは v1 API のみ）。（[ドキュメント](https://docs.cloud.google.com/bigquery/docs/custom-constraints)）
- **会話型分析**: AI.TRANSLATE への対応（GA、12/17）、エージェントエディタのレコメンデーションハブ（GA、12/16）、ML.METRICS（プレビュー、12/16）が追加されました。（[ドキュメント](https://docs.cloud.google.com/bigquery/docs/conversational-analytics)）
- BigQuery Studio で「Classic Explorer」タブが「Data」タブの代わりに戻りました（12/15）。データリネージのデフォルト無効化は上の注意点の節を参照してください。

## Cloud SQL / Spanner / AlloyDB

- **Cloud SQL for PostgreSQL 19 がプレビュー（12/17）**: autovacuum の並列ワーカーや eager aggregate などの新しいフラグと、`pg_plan_advice` / `pg_stash_advice` 拡張が使えます。一方、`io_workers` フラグは廃止され、`standard_conforming_strings` は読み取り専用で常にオンです。**oracle_fdw、orafce、pg_hint_plan、pg_partman、pgRouting、plv8 など、19 ではまだ使えない拡張が多い** ので、移行の検証では拡張の対応状況を先に確認しましょう。リージョンの記載はありません。（[フラグ](https://docs.cloud.google.com/sql/docs/postgres/flags) / [拡張](https://docs.cloud.google.com/sql/docs/postgres/extensions)）
- **Cloud SQL for SQL Server が MSDTC に対応（GA、12/15）**: リンクサーバー、クライアント調整、Java XA の分散トランザクションに使えます。（[ドキュメント](https://docs.cloud.google.com/sql/docs/sqlserver/about-msdtc)）CMAD の権限変更は上の注意点の節を参照してください。
- **Database Migration Service のクイックスタート移行（GA、12/17）**: PostgreSQL から Cloud SQL / AlloyDB への同種移行で、pgnative を使うため pglogical が不要です。（[ドキュメント](https://docs.cloud.google.com/database-migration/docs/about-quick-start-migrations)）
- **Spanner**: `ALTER DATABASE` でデータベース全体のデフォルトの分離レベルと読み取りロックモードを設定できるようになりました（12/16、[ドキュメント](https://docs.cloud.google.com/spanner/docs/use-repeatable-read-isolation#configure-database-wide-defaults)）。Spanner Graph のグラフアルゴリズムが GA になり、結果を Cloud Storage か Spanner に保存できます（12/15、[ドキュメント](https://docs.cloud.google.com/spanner/docs/graph/graph-algorithms-overview)）。ホットスポットのダッシュボードには、レイテンシへの影響の相関スコアが追加されました（12/14）。
- **AlloyDB for PostgreSQL**: PostgreSQL 19 互換がプレビューになりました（`gcloud beta` と v1beta API のみ、12/16、[ドキュメント](https://docs.cloud.google.com/alloydb/docs/cluster-create#create-cluster)）。Z4D マシンシリーズが us-central1 / us-east4 / us-east5 で GA になり（12/17）、カラムナエンジンの HNSW インデックスの増分リフレッシュも GA です（PostgreSQL 17 以降、12/14）。

## IAM / セキュリティ / ネットワーク

- **Workforce Identity Federation のセッション延長（GA、12/14）**: Access Context Manager のアプリケーションスコープで、セッションを最大 90 日まで延ばせます。OIDC プロバイダでは属性の同期間隔も設定できます。（[ドキュメント](https://docs.cloud.google.com/access-context-manager/docs/extended-session-length-for-workforce-identity-federation#supported-applications)）
- **VPC Service Controls の上り・下りルールでサービスエージェントの `principalSet` を指定（GA、12/18）**: プロジェクト、フォルダ、組織の単位で指定できます。（[ドキュメント](https://docs.cloud.google.com/vpc-service-controls/docs/supported-identities)）
- **Cloud NAT: Private NAT で宛先ベースの IPv4 NAT ルール（プレビュー、12/14）**。（[ドキュメント](https://docs.cloud.google.com/nat/docs/nat-rules-overview#private-nat-rules)）
- **VPC フローログの `encryption_details` フィールドが GA（12/14）**: 通信の暗号化に関する情報を確認できます。（[ドキュメント](https://docs.cloud.google.com/vpc/docs/about-flow-logs-records#encryption-details)）
- **Network Connectivity Center**: ハイブリッドスポークのフィルターで IPv6 の動的ルートを扱えるようになりました（GA、12/18、[ドキュメント](https://docs.cloud.google.com/network-connectivity/docs/network-connectivity-center/concepts/spoke-filters-overview)）。
- **Security Command Center**: Premium を組織レベルで有効にすると、Sensitive Data Protection の機密データ検出も自動で有効になるようになりました（12/14、[ドキュメント](https://docs.cloud.google.com/security-command-center/docs/activate-sensitive-data-discovery)）。
- **Cloud Service Mesh**: クラスタ内版のパッチ 1.32.1-asm.4 / 1.31.3-asm.39 / 1.30.7-asm.39 / 1.29.10-asm.35（12/18）と、1.32.1-asm.0 / 1.31.3-asm.35 / 1.30.7-asm.35 / 1.29.10-asm.31（12/14）が出ました。High の CVE を含むので、アップグレードを検討しましょう。（[アップグレード手順](https://docs.cloud.google.com/service-mesh/docs/upgrade/upgrade)）
- Access Approval と Access Transparency が Cluster Director に対応しました（GA、12/15）。

## その他のサービス

- Container-Optimized OS: cos-121 / 125 / 129 / 133 系で、カーネルの「Dirty Wrap」（CVE-2026-145930）や openssh、runc、glibc などの CVE 修正が出ました（12/15〜12/18）。
- Apigee X: 1 つのホスト名で複数の MCP サーバーをベースパスごとに公開できるようになりました（12/18、[ドキュメント](https://docs.cloud.google.com/apigee/docs/api-platform/apigee-mcp/multiple-mcp-servers)）。1-18-0-apigee-13 では、ストリーミングを使う XSLTransform ポリシーが Java のセキュリティサンドボックス内で動くようになっています。
- Apigee hybrid: v1.14.12 / v1.15.14 / v1.16.17 はセキュリティ修正を含むパッチです。v1.15.14 / v1.16.17 はランタイムが ApigeeValkey で、v1.15.11 / v1.16.14 より前からのアップグレードではレート制限のカウンターがリセットされます（[手順](https://docs.cloud.google.com/apigee/docs/hybrid/v1.16/upgrade#valkey-patch-sequence)）。Edge for Private Cloud 4.54.00.02 も出ています。
- Firestore Enterprise: ドキュメントの最大サイズが 16 MiB になり、Firestore API と MongoDB 互換 API を同じデータベースで使えるようになりました（12/14、[ドキュメント](https://docs.cloud.google.com/firestore/native/docs/manage-databases)）。
- Bigtable: 復元時に削除保護とバックアップポリシーを設定可能に（GA）、Bigtable Studio でクエリプランのグラフ表示と、フルスキャンになるクエリの実行前確認が追加されました（12/14・12/17）。
- Dataflow: Flex Template のランチャー VM で、ゾーンとマシンタイプを柔軟に選ぶようになりました（`zone` や `launcherMachineType` を指定した場合はその値のみ使用、12/15）。
- Managed Service for Apache Spark: ランタイム 2.2 / 2.3 でクエリ単位の自動チューニング（プレビュー、12/18）。
- Batch: インスタンスの柔軟性を使うジョブでディスクの上書き設定が可能に（12/18）。
- Knowledge Catalog: データリネージのリモート MCP サーバーが GA（12/17、[ドキュメント](https://docs.cloud.google.com/knowledge-catalog/docs/use-lineage-mcp)）。
- Dataform: ワークフローのプロパティグラフが GA（12/14）。
- Assured Workloads: MeitY 向けの India Data Boundary が GA（12/18）、ITAR / 米国ヘルスケア・ライフサイエンス / NATO の各データ境界で対応プロダクトが追加されました（12/14）。
- Agent Assist: ライブチャット翻訳が GA（12/18）、感情分析 v4 が GA（12/17）。
- Cluster Toolkit v1.111.0: A3 High の Slurm ベースイメージが公開版 Ubuntu 22.04 に戻り、デフォルトのまま再デプロイするとインスタンスが作り直されてブートディスクのデータが消えます。Python 3.12 以降が必須になりました（12/15、[リリース](https://github.com/GoogleCloudPlatform/cluster-toolkit/releases)）。
- Cortex Framework 7.1.1: SAP モデルの列削除やキーの変更があり、対象のモデルでは 1 回限りのフルリフレッシュが必要です（12/17、[ドキュメント](https://docs.cloud.google.com/cortex/docs/upgrade/v7-1#sap-copa-removal-7-1-1)）。
- Google Distributed Cloud（ソフトウェアのみ）: 1.35.800-gke.347（12/18）、1.36.400-gke.397（12/15）で containerd 2.3 などの更新。
- Google SecOps: Object RBAC（プレビュー）、Data Health Hub の「Debug with Logs」（プレビュー）。Marketplace では Wiz 14.0（Comments API への移行で `read:comments` / `write:comments` が必要）と EmailV2 45.0（HTML メールのリモート画像を取得しない）が互換性のない更新として案内されています。
- Network Intelligence Center: オフラインの Monitoring Point を、ホスト名と履歴を保ったまま作り直せるように（12/18）。
- reCAPTCHA: アカウント乗っ取りの分析が Enterprise で GA（12/16）。
- Cloud Healthcare API: FHIR の `_summary=true` が GA（12/15）。
- Config Connector 1.163.0、Cloud SDK 596.0.1、Agent for SAP 3.17、Agent Platform Workbench の更新、Carbon Footprint の対象サービスの一時的な除外（Web Risk、Chrome Enterprise Premium）など。
