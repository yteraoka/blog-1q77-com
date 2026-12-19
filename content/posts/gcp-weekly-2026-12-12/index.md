---
title: "Google Cloud 週間アップデートまとめ (2026-12-06〜12-12): GKE の脆弱性 3 件と HTTP/2 Cookie 上限の導入ほか"
date: 2026-12-13T09:10:00+09:00
draft: false
tags: ["Google Cloud", "GKE", "Cloud Load Balancing", "Gemini"]
image: cover.png
author: "@yteraoka"
categories:
  - "Google Cloud 更新まとめ"
description: |
  Google Cloud の 2026-12-06〜12-12 のアップデートまとめ。GKE のコントロールプレーンに関わるセキュリティ情報が 3 件続き、
  リージョナル ALB の HTTP/2 Cookie ヘッダー上限や IAM ロールの権限削除など、既存環境の確認が必要な変更が多い週でした。
---

対象期間: 2026-12-06 〜 2026-12-12（日本時間。リリースノート上の日付では 12/5〜12/11）

Google Cloud の[リリースノート](https://docs.cloud.google.com/release-notes)をもとにまとめています。

## 今週のアップデートの特徴

- **GKE のセキュリティ対応が続いた週。** 12/8・12/10・12/11 と、GKE のコントロールプレーンや権限に関わるセキュリティ情報（GCP-2026-094 / 095 / 097）が 3 件出ました。094 は Critical で、パッチ未適用のコントロールプレーンのバージョンは削除されています。多くのクラスタは Google が自動でアップグレードしますが、メンテナンスの除外設定をしている場合やバージョンを固定している場合は、自分で対応する必要があります。
- **「気づかないと困る」系の変更が多い。** リージョナル ALB と Secure Web Proxy の HTTP/2 Cookie ヘッダー上限（180 KiB）、Agent Platform の IAM ロールからの Memory Bank / Sessions 権限の削除、Windows ドメインコントローラー上でのゲストエージェントの挙動変更、Text-to-Speech の Long Audio Synthesis の提供終了予告などがあります。
- **AI・エージェント関連は統制寄り。** Agent Gateway のトークン管理ポリシー（プレビュー）、ALB を Agent Gateway として使う機能（プレビュー）、セマンティックガバナンスポリシーの GA などが出ています。モデルでは、画像生成モデル Gemini Nano Banana 3 が GA になりました。
- **データ系の機能追加も堅実。** Bigtable のインメモリ階層が GA になったほか、BigQuery の継続クエリでストリームとテーブルの結合（プレビュー）、Spanner の SQL UDF などが追加されました。

## ⚠️ 既存リソースへの影響・注意点

- **⚠️ GKE: GCP-2026-094（Critical、12/8）— パッチ未適用のコントロールプレーンのバージョンを削除**
  CRD を作成・更新できるユーザーが、kube-apiserver 上でのリモートコード実行やサービス拒否を引き起こせる可能性がある脆弱性（CVE-2026-124275）です。Standard と Autopilot の両方のコントロールプレーンが対象で、ワーカーノードは影響を受けません。修正済みのバージョンは 1.32.13-gke.3169000、1.33.13-gke.2480000、1.34.13-gke.1051000、1.35.10-gke.1122000、1.36.6-gke.1146000、1.37.2-gke.1606000 以降です。
  - 未修正のバージョンでは、新しくクラスタを作ることも、手動でそのバージョンにアップグレードすることもできなくなりました。
  - **パッチバージョンを固定してクラスタを作る IaC は失敗する可能性があります。** リリースチャンネルを使うか、`get-server-config` で利用可能なバージョンを動的に選ぶようにしましょう。
  - メンテナンスウィンドウや除外設定で自動アップグレードが止まっているクラスタは、コントロールプレーンを手動でアップグレードしてください（ノードプールは不要です）。

  （[GKE リリースノート](https://docs.cloud.google.com/kubernetes-engine/docs/release-notes) / [GKE セキュリティ情報のフィード](https://docs.cloud.google.com/feeds/gke-security-bulletins.xml)）
- **⚠️ GKE: GCP-2026-095（High、12/10）— kube-controller-manager の権限昇格**
  CVE-2026-126533 の修正です。名前空間内でオブジェクトを作成・更新でき、Pod や Service の HTTP エンドポイントを制御できる攻撃者が、ガベージコレクタのサービスアカウントのトークンを奪える可能性があります。Standard ではクラスタ全体の読み書き（Secret や ClusterRoleBinding を含む）、Autopilot ではノードの root 取得につながりうるとされています。修正版は 1.32.13-gke.3483000、1.33.13-gke.2754000、1.34.13-gke.1358000、1.35.11-gke.1181000、1.36.7-gke.1045000、1.37.3-gke.1354000 以降です。コントロールプレーンのアップグレードだけで対応できます。すぐにアップグレードできない場合の緩和策として、ValidatingAdmissionPolicy で proxy サブリソースへの CONNECT を拒否する方法などが案内されています。（[セキュリティ情報](https://docs.cloud.google.com/kubernetes-engine/security-bulletins#gcp-2026-095)）
- **⚠️ GKE: GCP-2026-097（High、12/11）— 自動作成ノードプールへのサービスアカウント割り当て**
  GKE は、自動作成されるノードプールにサービスアカウントを割り当てるとき、呼び出し元が `iam.serviceAccounts.actAs` を持っているかを確認していませんでした。そのため、`container.clusters.update` や ComputeClass の作成・更新ができるプリンシパルが、同じプロジェクト内の任意のサービスアカウントの権限を得られる可能性があります。対象は Autopilot と、ノード自動プロビジョニングや ComputeClass を管理者以外も操作できる Standard クラスタです。対応は次のとおりです。
  - ノードのサービスアカウントを、Editor 権限を持つ Compute Engine のデフォルトサービスアカウントから、最小権限のカスタムサービスアカウントに切り替える。
  - 1.34.13-gke.1051000 / 1.35.10-gke.1122000 / 1.36.5-gke.2262000 / 1.37.2-gke.1042000 以降にアップグレードする。
  - オプトインの権限チェックを有効にする。

  （[セキュリティ情報](https://docs.cloud.google.com/kubernetes-engine/security-bulletins#gcp-2026-097)）
- **⚠️ Cloud Load Balancing / Secure Web Proxy: HTTP/2 の Cookie ヘッダーの合計サイズを 180 KiB に制限（12/8、Breaking）**
  リージョナル外部 ALB、リージョナル内部 ALB、クロスリージョン内部 ALB、Secure Web Proxy が対象です。HTTP/2 リクエストの `Cookie` ヘッダーの合計が 180 KiB を超えると、`RST_STREAM` か HTTP 431 で拒否されます。グローバル外部 ALB、従来の ALB、HTTP/1.1 のトラフィックには影響しません。SSO や OIDC の state Cookie、JWT などで Cookie が肥大化しがちなアプリは、大きな状態をサーバー側に移し、Cookie には参照 ID だけを入れる形に見直しておきましょう。（[リリースノート](https://docs.cloud.google.com/load-balancing/docs/release-notes) / [ヘッダーサイズの上限](https://docs.cloud.google.com/load-balancing/docs/quotas#https-lb-header-limits)）
- **⚠️ Gemini Enterprise Agent Platform: Memory Bank / Sessions の権限を汎用ロールから削除（12/7、Breaking）**
  Agent Platform User（`roles/aiplatform.user`）、Editor、Viewer、Express User、Express Admin の各ロールから、Memory Bank と Sessions の権限が合わせて 17 個削除されました。Administrator（`roles/aiplatform.admin`）には残っています。これらのロールで Memory Bank や Sessions を使っていた場合は、`roles/aiplatform.memoryUser` / `memoryEditor` / `memoryViewer`、`roles/aiplatform.sessionUser` / `sessionEditor` / `sessionViewer` などの専用ロールを付与し直す必要があります。（[IAM ロール](https://docs.cloud.google.com/iam/docs/roles-permissions/aiplatform)）
- **⚠️ Application Integration: 閲覧系ロールからテンプレート操作の権限を削除（12/7）**
  2026-12-07 から、Viewer、Reader、Integrations Viewer、Support User の各ロールでは、テンプレートの共有・共有解除・利用ができなくなり、`PERMISSION_DENIED` になります。これらの操作には Editor 相当のロールが必要です。
- **⚠️ Compute Engine: ゲストエージェント 20261204.00 で、Windows ドメインコントローラー上のアカウント変更をデフォルトで禁止（12/7、Breaking）**
  ドメインコントローラー（読み取り専用を含む）では、パスワードのリセットや、メタデータ経由の SSH ユーザー作成などのアカウント変更が、デフォルトで行われなくなりました。再び有効にするには、`instance_configs.cfg` の `[Accounts]` セクションに `allow_on_domain_controller = true` を設定して、エージェントを再起動します。この設定はメタデータからは変更できません。（[ドキュメント](https://docs.cloud.google.com/compute/docs/images/manage-guest-agent#accounts)）
- **⚠️ Text-to-Speech: Long Audio Synthesis を 2027-01-28 に提供終了**
  `synthesizeLongAudio`（v1 / v1beta1）は 2026-11-25 に非推奨になっており、2027-01-28 以降は HTTP 404 を返します。テキストを 5,000 バイト未満に分割して通常の合成 API を呼ぶ形に移行してください。（[ドキュメント](https://docs.cloud.google.com/text-to-speech/docs/create-audio-text-long-audio-synthesis)）
- **⚠️ Managed Service for Apache Airflow: Gen 3 の新規環境のデフォルトが Airflow 3 に（12 月中）**
  新しく作る Managed Airflow（Gen 3）環境のデフォルトが、`composer-3-airflow-2` から `composer-3-airflow-3` に変わります。Airflow 2 の DAG をそのまま使い続けたい場合は、環境を作成するときにイメージのバージョンを明示しましょう。
- **⚠️ Dialogflow: CX の ImportFlow で Webhook を完全に検証 / ES の WeChat 連携で署名検証を必須化（12/7）**
  CX の `Flows.ImportFlow` では、HTTPS でない Webhook URL や OAuth の `token_endpoint`、不正な Secret Manager のパス、リージョンをまたぐ Service Directory の設定などがあると、インポートが失敗するようになりました。ES の WeChat 連携では、署名やタイムスタンプ（5 分以内）が不正なリクエストは HTTP 400 になります。間にプロキシを挟んでいる場合は、クエリパラメータをそのまま転送する必要があります。（[Webhook](https://docs.cloud.google.com/dialogflow/cx/docs/concept/webhook)）
- **⚠️ Cloud Service Mesh: GCP-2026-093 などの修正版（12/7）**
  クラスタ内の Cloud Service Mesh 向けに、1.32.0-asm.26、1.31.3-asm.26、1.30.7-asm.26、1.29.10-asm.23 が出ました。マネージド Cloud Service Mesh では、12 月のサイドカープロキシ更新（GCP-2026-080 などの修正）が配信されます。ただし配信は受動的で、**Pod を再起動するまで既存の Pod には修正が反映されません。**（[セキュリティ情報](https://cloud.google.com/service-mesh/docs/security-bulletins#gcp-2026-093)）
- **⚠️ Google SecOps: 既存のプレイブック承認リンクが無効に（2026-12-13 から順次）**
  変更が適用される前に生成された承認リンクは使えなくなります。手動アクションは SecOps 上で処理するか、プレイブックを再実行してください。
- **料金・名称などの変更**
  - Agent Platform のセマンティックガバナンスポリシーが GA になり、ポリシーエンジンの利用に課金が始まりました（12/11）。（[料金](https://cloud.google.com/products/gemini-enterprise-agent-platform/pricing)）
  - Gemini Enterprise のモバイルアプリが「Google Gemini Business」に名前を変えました。パッケージ ID は変わらないので、MDM の設定はそのまま使えます（12/8）。
  - Apigee hybrid v1.17.7（12/8）には、JavaCallout から外向きの HTTPS 通信が `AccessControlException` で失敗する既知の問題があります。該当する場合は、v1.17.6 にとどまるか ServiceCallout を使うよう案内されています。（[既知の問題](https://docs.cloud.google.com/apigee/docs/release/known-issues#594238478)）
  - BigQuery Studio / Colab Enterprise / Dataform の Git ブランチ処理にあったパストラバーサルの脆弱性（GCP-2026-092）と、Cloud Build の認可の脆弱性（CVE-2026-126056）が修正されました。いずれも利用者側の対応は求められていません。

## Google Kubernetes Engine (GKE)

- **リリース 2026-R52（12/8）/ 2026-R53（12/10）**: R53 では、各チャンネルのデフォルトバージョンが次のようになりました。Rapid では 1.38.0 のアルファ版（1.38.0-gke.6087000+preview）も使えます。
  - Rapid: 1.37.3-gke.1094000
  - Regular / Extended / チャンネルなし: 1.36.6-gke.1146000
  - Stable: 1.35.9-gke.1673001
- **HPA の Pod レベルのリソースリクエストに対応（GA、1.37.2-gke.1325000 以降）**: Pod 単位で指定したリソースリクエストを基準にスケールできます。（[ドキュメント](https://cloud.google.com/kubernetes-engine/docs/concepts/horizontalpodautoscaler#per-pod_resources)）
- **NEG の事前プロビジョニングが GA（1.36.2-gke.3104000 以降、12/9）**: `cloud.google.com/neg` アノテーションの `zones` パラメータで、空のゾーン NEG を先に作っておけます。ロードバランサの設定を Pod のスケジュールより先に固めたいときに便利です。（[ドキュメント](https://docs.cloud.google.com/kubernetes-engine/docs/how-to/standalone-neg#pre-provisioning)）
- **カスタム ComputeClass でネストされた仮想化を宣言的に有効化（1.37.0-gke.4713000 以降、12/9）**: Pod 単位の課金は 1.37.2-gke.1803000 以降で使えます。（[ドキュメント](https://docs.cloud.google.com/kubernetes-engine/docs/how-to/nested-virtualization)）
- **Cloud Storage FUSE CSI ドライバで gRPC がデフォルトに（1.37.3-gke.1094000 以降、12/10）**: 新規クラスタと、新しくドライバを有効にした場合は gRPC がデフォルトになります。アップグレードしたクラスタでは、高性能マシンタイプのみが対象です。小さいマシンタイプで多数のバケットをマウントしている場合は、OOM に注意するよう案内されています。（[ドキュメント](https://docs.cloud.google.com/kubernetes-engine/docs/how-to/cloud-storage-fuse-csi-driver-perf#configure-client-protocol)）

（[GKE リリースノート](https://docs.cloud.google.com/kubernetes-engine/docs/release-notes)）

## Compute Engine / Cloud TPU

- **TPU v5e に対応（12/10）**: Compute Engine から TPU v5e を使えるようになりました。Flex-start、カレンダー予約、カスタム OS イメージ、Hyperdisk ML にも対応しています。（[ドキュメント](https://docs.cloud.google.com/compute/docs/tpus/tpu-machines)）
- **A4 マシンで Hyperdisk Throughput が GA（12/10）**: 最大 10,000 MiB/s、40,000 IOPS まで出せます。（[ドキュメント](https://docs.cloud.google.com/compute/docs/disks/hd-types/hyperdisk-throughput)）
- ゲストエージェント 20261204.00 の Windows ドメインコントローラーでの挙動変更は、上の注意点の節を参照してください。12/11 には、Linux 向けパッケージにネットワークテレメトリのプラグインが含まれていなかったという訂正も出ています。

## ネットワーク

- **ALB を Agent Gateway として使う（プレビュー、12/7）**: リージョナル外部 ALB とリージョナル内部 ALB を、AI エージェントや MCP サーバーへのアクセスを統制する Agent Gateway として使えるようになりました。認証・認可、ポリシー、認証情報の管理、ガードレール、可観測性をまとめて提供します。転送先は Cloud Run（サーバーレス NEG 経由）か Agent Runtime（PSC NEG 経由）です。提供リージョンは europe-west1 と us-central1 のみです。（[ドキュメント](https://docs.cloud.google.com/load-balancing/docs/agent-gateway)）
- **Network Connectivity Center**: ハイブリッドスポークを、ハブとは別のプロジェクトに置けるようになりました（プレビュー）。（[ドキュメント](https://docs.cloud.google.com/network-connectivity/docs/network-connectivity-center/concepts/overview#hybrid_spokes)）
- **VPC**: サービスプロデューサーが、Private Service Connect インターフェースで VPC スコープの DNS 解決を有効にできるようになりました（GA）。（[ドキュメント](https://docs.cloud.google.com/vpc/docs/about-private-service-connect-interfaces#dns)）
- **Secure Web Proxy**: Agent Gateway として使う場合のトークン管理ポリシー（プレビュー）と、組織ポリシーのカスタム制約（GA）に対応しました。（[カスタム制約](https://docs.cloud.google.com/secure-web-proxy/docs/custom-constraints)）

## BigQuery

- **継続クエリでストリームとテーブルの結合が可能に（プレビュー、12/9）**: ストリーミングで流れてくるデータを、マスタテーブルなどと結合しながら処理できます。複数の TUMBLE 集計を UNION ALL でまとめることもできるようになりました。（[ドキュメント](https://docs.cloud.google.com/bigquery/docs/continuous-query-stream-to-table-joins)）
- **形式保持暗号化（FPE）関数が GA（12/9）**: 元のデータと同じ形式を保ったまま値を暗号化できます。（[ドキュメント](https://docs.cloud.google.com/bigquery/docs/reference/standard-sql/fpe_functions)）
- **条件付きの予約割り当て（プレビュー、12/9）**: ジョブのラベルや ID に対する CEL 式で、どの予約を使うかを振り分けられます。（[ドキュメント](https://docs.cloud.google.com/bigquery/docs/reservations-assignments#conditional-assignments)）
- **Iceberg V3 テーブルが GEOGRAPHY 型に対応（プレビュー、12/10）**: Lakehouse ランタイムカタログの Iceberg V3 テーブルで、GEOGRAPHY 型を読み書きでき、`ST_DISTANCE` などの地理関数も使えます。（[ドキュメント](https://docs.cloud.google.com/lakehouse/docs/use-iceberg-v3-geography-datatype)）

## データベース

- **Bigtable**: インメモリ階層が GA になりました（Enterprise Plus エディションのみ）。ミリ秒未満の読み取りレイテンシが得られます（12/11、[ドキュメント](https://docs.cloud.google.com/bigtable/docs/in-memory-overview)）。テーブルあたりの継続的マテリアライズドビューの上限も、5 から 25 に増えました（12/7）。
- **Spanner**: リモート関数が PostgreSQL 言語でも使えるようになり、GA になりました（[ドキュメント](https://docs.cloud.google.com/spanner/docs/cloud-run-remote-function)）。GoogleSQL と PostgreSQL の SQL UDF にも対応しています（[ドキュメント](https://docs.cloud.google.com/spanner/docs/user-defined-functions)）。（12/9）
- **AlloyDB for PostgreSQL**: ScaNN インデックスまわりの改善がありました（12/10）。インデックス構築に必要なメモリの見積もり関数、空のテーブルでのインデックス作成の遅延（GA、デフォルトで有効）、安定したリコール（プレビュー）です。12/8 からは、新しいプロジェクトでコンソールからクラスタを作ると、プライベート IP の既定が Private Service Connect になります。（[ドキュメント](https://docs.cloud.google.com/alloydb/docs/ai/create-scann-index#estimate-scann-index-build-memory)）
- **Memorystore for Valkey**: IPv6 でのクライアント接続に対応しました（プレビュー、12/8）。
- **Firestore**: Knowledge Catalog でリソースを検索・管理できるようになりました（GA、12/9）。（[ドキュメント](https://docs.cloud.google.com/firestore/native/docs/knowledge-catalog)）

## Gemini Enterprise Agent Platform（旧 Vertex AI）

- **Gemini Nano Banana 3 が GA（12/8）**: `global` エンドポイントで使える画像生成モデルです。最大 8K 出力、マスクによる部分編集、RGBA の透過、レイヤー付き SVG 出力などに対応しています。（[ドキュメント](https://docs.cloud.google.com/gemini/platform/models/gemini/nano-banana-3)）
- **パートナーモデルと新モデルのプレビュー（12/8）**: Meta の Muse Ember 1.1 がプレビューで使えるようになりました（Responses API 経由、100 万トークンのコンテキスト）。ストリーミング対応の Gemini Robotics ER 2 も Live API でプレビュー公開されています。（[Muse Ember 1.1](https://docs.cloud.google.com/gemini-enterprise-agent-platform/models/partner-models/meta/muse-ember-1-1)）
- **Agent Gateway のトークン管理ポリシー（プレビュー、12/8）**: LLM のトークン使用量を監視し、チームなどで共有する予算を強制できます。（[ドキュメント](https://docs.cloud.google.com/gemini-enterprise-agent-platform/govern/policies/token-management-overview)）
- **Provisioned Throughput（12/11）**: 次の 3 点が GA になりました。
  - コンテキストキャッシュへの対応。
  - 変更注文の履歴。
  - 埋め込みモデル（gemini-embedding-2 / gemini-embedding-001）への対応。リクエストあたり最低 256 トークンという条件付きです。

  （[ドキュメント](https://docs.cloud.google.com/gemini/platform/models/consumption-options/provisioned-throughput/supported-models)）
- **その他**: 次の更新がありました。
  - Verify AI（画像が AI で生成されたものかを判定、C2PA 検証を含む）が GA になりました。許可リストへの登録が必要です（12/9）。
  - Interactions API で、会話の途中でシステム指示やツールを更新できるようになりました（プレビュー、12/7）。
  - セマンティックガバナンスポリシーが GA になりました（12/11）。

## IAM / セキュリティ

- **Agent Identity のリージョン / マルチリージョンエンドポイントが GA（12/8）**: 米国の対応リージョンと、`us` / `eu` のマルチリージョンで使えます。データレジデンシーの要件がある環境向けです。
- **Privileged Access Manager**: プレビュー中の多段階・複数人承認とスコープのカスタマイズが、Security Command Center の Premium / Enterprise ティアなしで使えるようになりました（12/8）。
- **Security Command Center**: Premium と Enterprise で External Exposure（外部からの露出の検出）が GA になりました。新規に有効化した場合はデフォルトでオンです（12/10）。（[ドキュメント](https://docs.cloud.google.com/security-command-center/docs/detect-external-exposure)）
- **Model Armor**: プロジェクトレベルのフロア設定で、データレジデンシーの強制が GA になりました（12/7）。

## その他のサービス

- Artifact Registry: コネクタリポジトリが GA になりました（12/8）。（[ドキュメント](https://docs.cloud.google.com/artifact-registry/docs/repositories/connector-overview)）
- Cloud Workstations: ブースト構成で容量が不足したときの自動フェイルオーバーが GA になりました（12/8）。公開ゲートウェイのクラスタを禁止するマネージド制約 `disablePublicClusters` も GA です（12/9）。
- Dataflow: Auto VM Selection で、使うマシンファミリーと優先順位を指定できるようになりました（12/8）。
- Gemini Enterprise: 次の更新がありました。
  - Team（1〜200 ユーザー）、Enterprise、Enterprise Plus、従量課金の各プランが GA になりました（12/9）。
  - Microsoft 365 のデータストアに 37 のアクションが追加されました。
  - Oracle NetSuite のデータストアが GA になりました（12/5）。
- Agent Registry: スタンドアロンのスキルで CMEK が使えるようになりました（GA、`us` / `eu`）。
- Config Sync: `nomos status --poll-until` フラグが追加され、同梱の Kustomize が v5.8.2 に上がりました。Config Controller は Config Connector v1.162.0 を使うようになっています。
- Apigee X: MCP ツール数の上限（固定の 1,000 個）がなくなりました。1-18-0-apigee-12 も出ています。Apigee hybrid の v1.15.13 / v1.16.16 / v1.17.7 は、セキュリティ修正を含むパッチリリースです。
- Backup and DR: 11.0.17.520 でセキュリティ強化と修正が入り、Linux の CBT 対応カーネルが拡大しました。
- Container-Optimized OS: cos-121 / 125 / 129 / 133 系で、カーネルや containerd の更新と CVE の修正が出ました。
- Knowledge Catalog: データプロダクトのアセットに、カスタムエントリグループのエントリ（Databricks のコネクタなど）を含められるようになりました。Gemini Enterprise での Data Cloud のパーソナライズ（プレビュー）も追加されています。
- Network Intelligence Center: Cloud Network Insights の Azure / AWS 向け監視ポイントを、Terraform でデプロイできるようになりました。
- Cloud Logging / Monitoring / Trace: ログ・メトリクス・トレースを一元化するためのベストプラクティスのドキュメントが公開されました。
- Vertex AI Search: 一方向の同義語のサービング制御が GA になり、Knowledge Graph によるクエリ拡張（プレビュー）も追加されました。
- Google SecOps: Cases の画面の改善、Content Hub の Log Types and Parsers ページ（プレビュー）、調査機能向けのきめ細かい IAM 権限（プレビュー）などが追加されました。
- Developer Connect: GitLab や Bitbucket の既存の接続に、コンソールから新しいアクセストークンを追加できるようになりました。
- Google Distributed Cloud（VMware / ベアメタル）1.34.1200-gke.219、Contact Center as a Service 6.40 / 7.0、NetApp Volumes の AD 接続テスト（GA）、Elastic on Google Cloud（プレビュー）
